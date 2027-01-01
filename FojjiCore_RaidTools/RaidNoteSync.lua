local Addon = FojjiCoreNS
local RN = Addon and Addon.RaidNote
if not RN then return end

local readable, nameKey = RN.Readable, RN.NameKey
local sub, find, match = string.sub, string.find, string.match

local PREFIXES = { "EXRTADD", "MRTADDA", "MRTADDB", "MRTADDC", "MRTADDD", "MRTADDE", "MRTADDF", "MRTADDG", "MRTADDH", "MRTADDI" }
local OURS = {}
for _, p in ipairs(PREFIXES) do OURS[p] = true end
local PIECE, USE, BURST = 220, 3, 10
local WAIT_CLOSE, WAIT_ECHO = 10, 5
local MAX_PIECES, MAX_BOXES = 90, 12

local function channel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if RN.InRaid() then return "RAID" end
    if RN.InGroup() then return "PARTY" end
end
RN.Channel = channel

local function locked()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() == true then return true end
    local fight = RN.Fight()
    if fight and not fight.test then return true end
    return IsEncounterInProgress and readable(IsEncounterInProgress()) == true or false
end
RN.Locked = locked

function RN.Members()
    local n = 0
    if RN.InRaid() then
        for i = 1, GetNumGroupMembers() do if readable(select(8, GetRaidRosterInfo(i))) then n = n + 1 end end
    elseif RN.InGroup() then
        for i = 0, GetNumSubgroupMembers() do if readable(UnitIsConnected(i == 0 and "player" or "party" .. i)) then n = n + 1 end end
    else
        n = 1
    end
    return n
end

function RN.CanSend()
    if Addon.Hidden and Addon.Hidden.raidnote then return false, "The raid note is switched off" end
    local ch = channel()
    if not ch then return false, "You are not in a group" end
    if FojjiCore.Messages and FojjiCore.Messages.InBattleground and FojjiCore.Messages.InBattleground() then return false, "Not available in battlegrounds" end
    if RN.InRaid() and not RN.CanLead() then return false, "Only the raid leader and assistants can send it" end
    return true
end

local job, pending
local proof, published
local serial = 0
local ownIds = {}
local function transfer()
    serial = serial + 1
    return ("%d.%03d%04d"):format(math.floor(GetTime()) % 10000000, serial % 1000, math.random(0, 9999))
end

local function post(prefix, text, ch)
    local api = C_ChatInfo
    local send = api and (api.SendAddonMessage or api.SendAddonMessageLogged)
    if not send then return 9 end
    local ok, result = pcall(send, prefix, text, ch)
    if not ok then return 9 end
    if result == nil or result == true then return 0 end
    if result == false then return 3 end
    return tonumber(result) or 0
end

function RN.CanResend()
    local main = RN.DB().main
    return main.text ~= "" and RN.Live() and not main.mineOnly and not main.partial or false
end

local function stop(reason)
    job = nil
    RN.sendError = reason
    RN.Fire("send")
end

local startJob
local waitFrame
local waitDue = false
local flush
local function flushLater(sec)
    if waitDue then return end
    waitDue = true
    C_Timer.After(sec, flush)
end
flush = function()
    waitDue = false
    if not pending and not (published and published.due) then return end
    if locked() then
        if not RN.Fight() then flushLater(3) end
        return
    end
    if not pending then
        published.due = nil
        if RN.DB().main == published.main and channel() == published.channel and not published.main.old then RN.AskHashes(published.id) end
        return
    end
    local p = pending
    pending = nil
    if waitFrame then waitFrame:UnregisterAllEvents() end
    startJob(p, p.again)
end
local function hold(p)
    pending = p
    job = nil
    if not waitFrame then
        waitFrame = CreateFrame("Frame")
        waitFrame:SetScript("OnEvent", function() flushLater(0) end)
    end
    pcall(waitFrame.RegisterEvent, waitFrame, "ADDON_RESTRICTION_STATE_CHANGED")
    waitFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    if not locked() then
        p.holds = (p.holds or 0) + 1
        if p.holds > 5 then
            pending = nil
            stop("The game did not accept the note. It is still here.")
            return
        end
        flushLater(5)
    end
    RN.Fire("send")
end
local answerLater
function RN.AfterFight()
    if pending or (published and published.due) then flushLater(2) end
    if answerLater then answerLater() end
    if RN.askLater then RN.AskSoon() end
end

local function done(j)
    job = nil
    RN.sendError = nil
    RN.sentAt = GetTime()
    local main = RN.DB().main
    if main.text == j.text then main.sent, main.unsent = true, nil end
    RN.StaleHashes()
    proof = { id = j.id, text = j.text, note = j.note, again = j.again, at = GetTime() }
    local mine = proof
    published = { id = j.id, main = main, channel = j.channel }
    local sent = published
    C_Timer.After(4, function()
        if published == sent and main.text == mine.text then
            sent.due = true
            flushLater(0)
        end
    end)
    C_Timer.After(WAIT_ECHO, function()
        if proof ~= mine then return end
        proof = nil
        if mine.good or mine.again or not channel() or RN.DB().main ~= main or main.text ~= mine.text then return end
        startJob(mine.note, true)
    end)
    RN.Fire("send")
end

local function step(j)
    if job ~= j then return end
    if locked() then hold(j.note) return end
    if channel() ~= j.channel then stop("The group changed while sending") return end
    local count = 0
    while count < BURST do
        local at = j.at + 1
        local text
        if at <= j.pieces then text = "multiline\t" .. j.id .. "\t" .. sub(j.raw, (at - 1) * PIECE + 1, at * PIECE)
        else text = "multiline_add\t" .. j.id .. "\t" .. j.boss .. "\t" .. j.name end
        local result = post(PREFIXES[j.lane], text, j.channel)
        if result == 0 then
            j.at, j.full, j.tries = at, 0, 0
            count = count + 1
            if at > j.pieces then done(j) return end
        elseif result == 3 and j.full < USE - 1 then
            j.full = j.full + 1
            j.lane = j.lane % USE + 1
        elseif result == 3 or result == 8 then
            j.full = 0
            j.tries = j.tries + 1
            if j.tries > 60 then stop("The game did not accept the note. It is still here.") return end
            RN.Fire("send")
            C_Timer.After(1, function() step(j) end)
            return
        elseif result == 9 or result == 11 then
            hold(j.note)
            return
        else
            stop("The game refused the note (code " .. result .. ")")
            return
        end
    end
    RN.Fire("send")
    C_Timer.After(0.1, function() step(j) end)
end

startJob = function(note, again)
    local ch = channel()
    if not ch then stop("You are not in a group") return end
    if RN.InRaid() and not RN.CanLead() then stop("Only the raid leader and assistants can send it") return end
    local raw = note.text ~= "" and note.text or " "
    local j = { note = note, text = note.text, raw = raw, pieces = math.max(1, math.ceil(#raw / PIECE)), at = 0, lane = 1, full = 0, tries = 0, channel = ch,
        id = transfer(), boss = note.boss and tostring(note.boss) or "-", name = (RN.Cut((note.name or ""):gsub("[\t\n|]", " "), 60)), again = again }
    job, published = j, nil
    ownIds[j.id] = true
    RN.sendError = nil
    step(j)
end

function RN.Sending()
    if job then return "sending", job.at / (job.pieces + 1) end
    if pending then return "waiting" end
end

function RN.Send(note)
    local ok, why = RN.CanSend()
    if not ok then return false, why end
    local text = RN.Clean(note.text)
    if #text > RN.MAX_SEND then return false, Addon.Tr("The note is too long: %d of %d bytes"):format(#text, RN.MAX_SEND) end
    local out = { text = text, name = note.name ~= "" and note.name or nil, boss = tonumber(note.boss), bossName = note.bossName, raid = note.raid }
    proof, published = nil, nil
    RN.SetMain(text, { name = out.name, boss = out.boss, bossName = out.bossName, raid = out.raid, by = RN.MyName(), mine = true, unsent = true })
    RN.Callback("Note_SendText", text)
    if locked() then
        hold(out)
        return true, "waiting"
    end
    pending = nil
    startJob(out)
    return true
end
function RN.CancelWaiting()
    if pending then pending = nil RN.Fire("send") end
end

function RN.SendNamed(name)
    name = RN.Fold(RN.Trim(name or ""))
    local list = RN.Drafts()
    local hit = tonumber(name) and list[tonumber(name)]
    for _, e in ipairs(list) do if RN.Fold(RN.DraftTitle(e)) == name then hit = e end end
    if not hit then RN.Say("No draft with that name.") return end
    local ok, why = RN.Send(hit)
    if not ok then RN.Say(why .. ".") elseif why == "waiting" then RN.Say("The note will be sent after the fight.") end
end

function RN.SyncClock(name)
    name = RN.Fold(RN.Trim(tostring(name or ""))):gsub("[\t\n|]", "")
    if name == "" then return end
    local ok = RN.CanSend()
    if ok and #name <= 40 and not locked() then
        post(PREFIXES[1], "multiline_timer_sync\t" .. name, channel())
    else
        RN.StartClock(name)
    end
end

local GROUP = { RAID = true, PARTY = true, INSTANCE_CHAT = true }
local boxes = {}
local watching = false

local function trusted(sender)
    local rank = RN.RankOf(sender)
    if not rank then return nil end
    if not RN.InRaid() then return true end
    return rank > 0 or RN.DB().acceptAll
end
local function isMe(sender) return nameKey(sender) == nameKey(RN.MyName()) end

local receipt, retrying
local function arrived(sender, text, info)
    text = RN.Clean(text, RN.MAX_READ)
    RN.FreshGroup()
    local by = RN.SafeName(sender)
    for _, m in ipairs(RN.Group.members) do if m.key == nameKey(sender) then by = m.name break end end
    local boss = info.boss
    local b = boss and RN.FindBoss(boss)
    local d = RN.DB()
    local name = info.name and info.name ~= "" and info.name or nil
    local fresh = RN.SetMain(text, { name = name, boss = boss, bossName = b and b.name, raid = b and b.raid, by = by, at = info.at, partial = info.partial, sent = true, mine = isMe(sender) })
    retrying = nil
    receipt = info.id and { id = info.id, sender = nameKey(sender), main = d.main } or nil
    RN.KeepReceived({ text = text, name = name, boss = boss, bossName = b and b.name, raid = b and b.raid, by = by, at = d.main.at })
    if not fresh then return end
    RN.StaleHashes()
    RN.Callback("Note_ReceivedText", text)
    if not RN.Active() then return end
    if d.flash and RN.Flash then RN.Flash() end
    if d.say and not RN.Fight() and text ~= "" then
        RN.Say(name and Addon.Tr("Raid note \"%s\" from %s."):format(name, by) or Addon.Tr("Raid note from %s."):format(by))
    end
end

local function watch()
    local now, busy = GetTime(), false
    for key, box in pairs(boxes) do
        if now - box.at >= WAIT_CLOSE then
            boxes[key] = nil
            if box.n > 0 and not box.me and box.base == RN.DB().main and trusted(box.sender) then
                arrived(box.sender, table.concat(box.parts, "", 1, box.n), { partial = true, id = box.id })
                if RN.AskSoon then RN.AskSoon() end
            end
        else
            busy = true
        end
    end
    watching = busy
    if busy then C_Timer.After(1, watch) end
end

function RN.SafeName(s)
    s = RN.Clean(s or ""):gsub("|", ""):gsub("\n", " ")
    return RN.Trim((RN.Cut(s, 60)))
end

function RN.Receive(prefix, text, ch, sender)
    if readable(prefix) == nil or not OURS[prefix] then return end
    text, ch, sender = readable(text), readable(ch), readable(sender)
    if type(text) ~= "string" or not find(text, "^multiline") or not GROUP[ch] or type(sender) ~= "string" then return end
    local kind, rest = match(text, "^(multiline[%w_]*)\t(.*)$")
    if kind == "multiline_timer_sync" then
        local name = match(rest, "^([^\t]*)")
        if #name <= 40 and (isMe(sender) or (RN.RankOf(sender) or 0) > 0) then RN.StartClock(name) end
        return
    end
    if kind ~= "multiline" and kind ~= "multiline_add" then return end
    local id, body = match(rest, "^([^\t]*)\t(.*)$")
    if not id or id == "" or #id > 40 then return end
    local key = nameKey(sender)
    if not key then return end
    local box = boxes[key]
    if kind == "multiline" then
        body = match(body, "^([^\t]*)")
        if not box or box.id ~= id then
            local me = isMe(sender)
            if me and ownIds[id] and not (proof and proof.id == id) and not (job and job.id == id) then return end
            me = me and ownIds[id] or false
            if not me and not trusted(sender) then return end
            local n = 0
            for _ in pairs(boxes) do n = n + 1 end
            if not box and n >= MAX_BOXES then return end
            box = { id = id, sender = sender, parts = {}, n = 0, me = me, base = RN.DB().main }
            boxes[key] = box
        end
        box.at = GetTime()
        if box.n < MAX_PIECES then
            box.n = box.n + 1
            box.parts[box.n] = body
        end
        if not watching then
            watching = true
            C_Timer.After(1, watch)
        end
        return
    end
    if not box or box.id ~= id then return end
    boxes[key] = nil
    local whole = table.concat(box.parts, "", 1, box.n)
    if box.me then
        if proof and proof.id == id then
            proof.good = whole == (proof.text ~= "" and proof.text or " ")
        end
        return
    end
    if not trusted(sender) then return end
    local boss, name = match(body, "^([^\t]*)\t?([^\t]*)")
    boss = tonumber(match(boss or "", "^%d+$"))
    if boss and (boss < 1 or boss > 9999999) then boss = nil end
    arrived(sender, whole, { id = id, boss = boss, name = RN.SafeName(name) })
end

local ASK, NOTE, WHO, HASH = "FNQ", "FNT", "FNW", "FNH"
local CHUNK, MAX_CHUNKS = 3600, 5
local asking = false
local quietUntil = -100
local askers
local roster, answered = 0, {}
RN.hashes = {}

local function messages() return FojjiCore and FojjiCore.Messages end

local function keepsOwn()
    local d = RN.DB()
    local main = d.main
    return main.mineOnly and not main.old and main.text ~= "" and (main.at or 0) >= (d.raidSince or 0)
end

local function completeHash()
    return RN.DB().main.partial and "0" or RN.LiveHash()
end

local function partyRepair()
    return receipt and receipt.main.partial and not receipt.main.old and RN.DB().main == receipt.main
        and match(receipt.id, "^%d+%.%d+$") and RN.InGroup()
end
local function ask()
    asking = false
    if keepsOwn() or not (RN.InRaid() or partyRepair()) then return end
    if locked() then
        if RN.Fight() then RN.askLater = true else RN.AskSoon() end
        return
    end
    RN.askLater = nil
    messages().Send(ASK, RN.InRaid() and completeHash() or "?" .. receipt.id, channel())
    local main = RN.DB().main
    if main.partial and retrying ~= main then
        retrying = main
        C_Timer.After(68, function()
            if retrying == main and RN.DB().main == main and main.partial and not main.old then RN.AskSoon() end
        end)
    end
end
function RN.AskSoon()
    if asking or not messages() or not (RN.InRaid() or partyRepair()) or not RN.Active() then return end
    asking = true
    C_Timer.After(2 + math.random() * 4, ask)
end

local function inGroupNow(name) return RN.RankOf(name) ~= nil end
local function answers()
    local main = RN.DB().main
    if main.text == "" or main.mineOnly or main.old or main.partial or not main.sent then return false end
    if main.mine then return RN.CanLead() or not RN.InRaid() end
    if not (UnitIsGroupLeader and readable(UnitIsGroupLeader("player"))) then return false end
    if not main.by or not inGroupNow(main.by) then return true end
    RN.FreshGroup()
    for _, m in ipairs(RN.Group.members) do if m.key == nameKey(main.by) and not m.online then return true end end
    local M = messages()
    return not (M.VersionOf and M.VersionOf(main.by))
end

local reply
reply = function()
    if askers and locked() then
        if not RN.Fight() then C_Timer.After(5, reply) end
        return
    end
    local who = askers
    askers = nil
    if not who or not answers() or not channel() then return end
    local M, main = messages(), RN.DB().main
    local route, version = channel(), roster
    local target = "WHISPER"
    local n, one = 0, nil
    for _, request in pairs(who) do
        if request.main == main and request.channel == route and inGroupNow(request.name) then n, one = n + 1, request.name end
    end
    if n == 0 then return end
    if n > 1 then
        if GetTime() < quietUntil then
            askers = who
            C_Timer.After(quietUntil - GetTime() + 0.1, reply)
            return
        end
        quietUntil = GetTime() + 30
        target, one = channel(), nil
    end
    local left
    local function valid()
        if left or RN.DB().main ~= main or main.old or channel() ~= route then return false end
        if one and version ~= roster then
            if not inGroupNow(one) then left = true return false end
            version = roster
        end
        return true
    end
    local parts = math.max(1, math.ceil(#main.text / CHUNK))
    if parts > MAX_CHUNKS then return end
    local by = (main.by or ""):gsub("[~\n|]", "")
    local name = (main.name or ""):gsub("[~\n|]", " ")
    for i = 1, parts do
        local head = ("%s~%d~%d~%d~%s~%s~%s\n"):format(RN.Hash(), i, parts, main.at or 0, main.boss or "-", by, name)
        M.Send(NOTE, head .. sub(main.text, (i - 1) * CHUNK + 1, i * CHUNK), target, one, { queue = true, group = true, valid = valid })
    end
end

answerLater = function() if askers then C_Timer.After(2 + math.random() * 3, reply) end end

local got = {}
local function noteReply(message, _, ch, sender)
    if not find(message, "\n", 1, true) then return end
    if not trusted(sender) or keepsOwn() then return end
    if not RN.InRaid() and (not partyRepair() or receipt.sender ~= nameKey(sender)) then return end
    local hash, i, n, at, boss, by, name, body = match(message, "^(%x+)~(%d+)~(%d+)~(%d+)~([%d%-]+)~([^~\n]*)~([^~\n]*)\n(.*)$")
    i, n, at = tonumber(i), tonumber(n), tonumber(at)
    if not hash or n < 1 or n > MAX_CHUNKS or i < 1 or i > n or hash == completeHash() then return end
    local key = nameKey(sender)
    local box = got[key]
    if not box or box.hash ~= hash or box.n ~= n then
        box = { hash = hash, n = n, count = 0, parts = {} }
        got[key] = box
        C_Timer.After(60, function() if got[key] == box then got[key] = nil end end)
    end
    if box.parts[i] then return end
    box.parts[i], box.count = body, box.count + 1
    if box.count < n then return end
    got[key] = nil
    local text = table.concat(box.parts)
    if RN.Checksum(text) ~= hash then return end
    local main = RN.DB().main
    if main.text ~= "" and not main.mineOnly and not main.old and not main.partial and (main.at or 0) >= at then return end
    arrived((RN.RankOf(by) or 0) > 0 and by or sender, text, { boss = tonumber(boss), name = RN.SafeName(name), at = math.min(at, GetServerTime()) })
end

local hashDue, lastSaid = false, -100
function RN.HashOf(name)
    if nameKey(name) == nameKey(RN.MyName()) then return RN.LiveHash() end
    local e = RN.hashes[nameKey(name) or ""]
    return e
end
local lastWho = -100
function RN.StaleHashes()
    wipe(answered)
    for k in pairs(RN.hashes) do RN.hashes[k] = nil end
    lastWho, lastSaid = -100, -100
    RN.Fire("hashes")
end
function RN.AskHashes(id)
    if not RN.InRaid() and not RN.InGroup() or not messages() or locked() then return false end
    if not id and GetTime() - lastWho < 20 then return true end
    lastWho = GetTime()
    local check = type(id) == "string" and ("?" .. id .. "~" .. RN.Hash()) or "?"
    return messages().Send(WHO, check, channel())
end
local function sayHash()
    hashDue = false
    if locked() or not channel() then return end
    messages().Send(HASH, completeHash(), channel())
end

local wasRaid
function RN.StartSync()
    local reg = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
    if reg then for _, p in ipairs(PREFIXES) do reg(p) end end
    local f = CreateFrame("Frame")
    f:RegisterEvent("CHAT_MSG_ADDON")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:RegisterEvent("GROUP_LEFT")
    f:SetScript("OnEvent", function(_, event, ...)
        if event == "CHAT_MSG_ADDON" then RN.Receive(...) return end
        roster = roster + 1
        if event == "GROUP_LEFT" then
            if LE_PARTY_CATEGORY_INSTANCE and (...) == LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_HOME) then return end
            receipt, proof, published, askers, retrying = nil, nil, nil, nil, nil
            wipe(answered)
            wipe(boxes)
            wipe(got)
            if pending or job then
                pending = nil
                if waitFrame then waitFrame:UnregisterAllEvents() end
                stop("The group changed while sending")
            end
            return
        end
        local raid = RN.InRaid()
        if raid and wasRaid == false then RN.DB().raidSince = GetServerTime() end
        if raid and not wasRaid then RN.AskSoon()
        elseif not RN.InGroup() then for k in pairs(RN.hashes) do RN.hashes[k] = nil end end
        wasRaid = raid
    end)
    C_Timer.After(8, function() if wasRaid == nil then wasRaid = RN.InRaid() end end)
    local M = messages()
    if not M then return end
    M.Listen(RN, ASK, function(message, _, ch, sender, fromMe)
        if fromMe or #message > 41 or not inGroupNow(sender) then return end
        local key, main = nameKey(sender), RN.DB().main
        if RN.InRaid() then
            if #message > 12 or not match(message, "^%x+$") then return end
            RN.hashes[key] = message
            if message == RN.Hash() then return end
        elseif not published or published.channel ~= ch or published.main ~= main or message ~= "?" .. published.id then
            return
        end
        local last = answered[key]
        if last and last.main == main and GetTime() - last.at < 30 then return end
        if not answers() then return end
        local request = { name = sender, main = main, channel = ch, at = GetTime() }
        answered[key] = request
        if not askers then
            askers = {}
            C_Timer.After(3, reply)
        end
        askers[key] = request
    end)
    M.Listen(RN, NOTE, noteReply, { whisper = true })
    M.Listen(RN, WHO, function(message, _, _, sender, fromMe)
        local id, hash = match(message, "^%?([%d.]+)~(%x+)$")
        if message ~= "?" and (not id or #id > 40 or #hash > 12) then return end
        if receipt and not fromMe and receipt.sender == nameKey(sender) and receipt.main == RN.DB().main then
            if id == receipt.id and not receipt.main.partial and hash ~= RN.Hash() and trusted(sender) then
                receipt.main.partial = true
                RN.Fire("note")
                RN.AskSoon()
            end
        end
        if hashDue or (not fromMe and GetTime() - lastSaid < 10) then return end
        hashDue, lastSaid = true, GetTime()
        C_Timer.After(fromMe and 0 or 0.5 + math.random() * 5, sayHash)
    end)
    M.Listen(RN, HASH, function(message, _, _, sender)
        if not match(message, "^%x+$") or #message > 12 or not inGroupNow(sender) then return end
        RN.hashes[nameKey(sender)] = message
        RN.Fire("hashes")
    end)
end

local chat
function RN.StopChat() chat = nil RN.Fire("send") end
function RN.ChatRunning() return chat ~= nil end
local function strip(text)
    text = text:gsub("{0}.-{/0}", "")
    text = text:gsub("|?|c%x%x%x%x%x%x%x%x", ""):gsub("|?|r", "")
    text = text:gsub("{([^{}\n]*)}", function(tag)
        local word = RN.Fold(tag)
        for i, mark in ipairs(RN.MARKS) do if word == mark or word == "rt" .. i then return "{" .. mark .. "}" end end
        local min, sec = tag:match("^time:(%d+):(%d+)")
        if min then return min .. ":" .. sec .. " " end
        local id = tag:match("^spell:(%d+)")
        if id then
            local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(tonumber(id))
            return type(name) == "string" and name or ""
        end
        return ""
    end)
    return text:gsub("|", "")
end
function RN.WriteChat(text)
    local ch = channel()
    if not ch or locked() then return false end
    local lines = {}
    for line in (strip(text) .. "\n"):gmatch("([^\n]*)\n") do
        line = RN.Trim(line:gsub("  +", " "))
        while #line > 250 do
            local cut = 250
            while cut > 200 and line:sub(cut, cut) ~= " " do cut = cut - 1 end
            if cut == 200 then
                cut = 250
                while cut > 1 and find(line:sub(cut + 1, cut + 1), "[\128-\191]") do cut = cut - 1 end
            end
            lines[#lines + 1] = RN.Trim(line:sub(1, cut))
            line = RN.Trim(line:sub(cut + 1))
        end
        if line ~= "" then lines[#lines + 1] = line end
    end
    if #lines == 0 then return false end
    local mine, i = {}, 0
    chat = mine
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    local function next_()
        if chat ~= mine then return end
        i = i + 1
        if i > #lines or locked() or channel() ~= ch then RN.StopChat() return end
        pcall(send, lines[i], ch)
        C_Timer.After(0.5, next_)
    end
    next_()
    RN.Fire("send")
    return true
end
