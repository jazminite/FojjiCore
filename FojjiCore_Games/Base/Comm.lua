local Addon = FojjiCoreNS
local FDJ = Addon and Addon.GamesBase
if not FDJ then return end

local Comm = {}
FDJ.Comm = Comm

local PREFIX = "FojjiGames2"
-- A second lane, with its own queue, for bulk data (a drawing as it is drawn), so that it neither
-- waits behind nor holds up everything else. The game client gives every prefix an allowance of its
-- own (ten messages, and one more each second), so this lane has several prefixes and takes turns
-- with them. What it sends in all is kept under BYTES_RATE a second, as too much at once on many
-- prefixes can get a player disconnected.
local BULK = { "FojjiGames2b", "FojjiGames2c", "FojjiGames2d", "FojjiGames2e" }
local SLICE, MAX_PARTS = 236, 400
local GAP = 0.35
local BULK_GAP = 0.1
local LANE_CAP, LANE_EVERY = 9, 1.05
local BYTES_RATE, BYTES_CAP, OVERHEAD = 620, 3200, 40
local GIVE_UP = 12

local queue = {}
local serial = 0
local ours = { [PREFIX] = true }
local bulk = { q = {}, ticking = false, lanes = {}, turn = 0 }
for i, prefix in ipairs(BULK) do
    ours[prefix] = true
    bulk.lanes[i] = { prefix = prefix, n = LANE_CAP, every = LANE_EVERY, at = 0 }
end
local lanes = { [false] = { q = queue, ticking = false, prefix = PREFIX, n = LANE_CAP, every = LANE_EVERY, at = 0 } }
local bytes = { n = BYTES_CAP, at = 0 }

local function now() return GetTime and GetTime() or 0 end
local function bytesLeft()
    local t = now()
    if t > bytes.at then bytes.n = math.min(BYTES_CAP, bytes.n + (t - bytes.at) * BYTES_RATE) end
    bytes.at = t
    return bytes.n
end
local function laneLeft(lane)
    local t = now()
    if t > lane.at then lane.n = math.min(LANE_CAP, lane.n + (t - lane.at) / lane.every) end
    lane.at = t
    return lane.n
end
local function costOf(item, prefix) return #item.text + #prefix + OVERHEAD end

-- A terminal failure also leaves the queue. Invites need to know which outcome it was.
local function send(item, prefix)
    local api = C_ChatInfo
    if not api or not api.SendAddonMessage then return true, false end
    local ok, result = pcall(api.SendAddonMessage, prefix, item.text, item.channel, item.target)
    if not ok or FDJ.Secret(result) then return true, false end
    if result == false then return false end
    if type(result) == "number" and Enum and Enum.SendAddonMessageResult then
        local r = Enum.SendAddonMessageResult
        if result == r.AddonMessageThrottle then return "full" end
        if result == r.ChannelThrottle or result == r.GeneralError then return false end
        if result ~= (r.Success or 0) then return true, false end
    elseif type(result) == "number" and result ~= 0 then
        return true, false
    end
    bytes.n = math.max(-BYTES_CAP, bytesLeft() - costOf(item, prefix))
    return true, true
end

local function pumpLane(lane)
    local q = lane.q
    if #q == 0 then
        lane.ticking = false
        return
    end
    local item = q[1]
    if item.invite and not item.invite.valid() then
        table.remove(q, 1)
    elseif not FDJ.ChatLocked() and laneLeft(lane) >= 1 and bytesLeft() >= costOf(item, lane.prefix) then
        item.tries = (item.tries or 0) + 1
        local done, accepted = send(item, lane.prefix)
        if accepted then
            lane.n = lane.n - 1
        elseif done == "full" then
            lane.n, lane.every = 0, math.min(4, lane.every * 1.25)
        end
        if done == true or item.tries >= 20 then
            table.remove(q, 1)
            if item.invite and not accepted then pcall(item.invite.failed) end
        end
    end
    C_Timer.After(GAP, function() pumpLane(lane) end)
end

-- the bulk prefix with the most allowance left; of equals, the one whose turn is next
local function bestLane()
    local best, most = nil, 0
    local count = #bulk.lanes
    for i = 1, count do
        local lane = bulk.lanes[(bulk.turn + i - 1) % count + 1]
        local left = math.floor(laneLeft(lane))
        if left > most then best, most = lane, left end
    end
    return best
end
local function pumpBulk()
    local q = bulk.q
    if q[1] and q[1].failed and now() - q[1].failed >= GIVE_UP then table.remove(q, 1) end
    if #q == 0 then
        bulk.ticking = false
        return
    end
    if not FDJ.ChatLocked() then
        -- as many as there is allowance for; a piece nothing will take for GIVE_UP seconds is let go
        for _ = 1, 8 do
            local item = q[1]
            if not item then break end
            local lane = bestLane()
            local front = queue[1]
            local reserve = front and costOf(front, PREFIX) or 0
            if not lane or bytesLeft() < costOf(item, lane.prefix) + reserve then break end
            local went = send(item, lane.prefix)
            if went == true then
                lane.n = lane.n - 1
                bulk.turn = bulk.turn % #bulk.lanes + 1
                table.remove(q, 1)
            elseif went == "full" then
                item.failed = item.failed or now()
                -- the game client knows better than this count: wait, and count more slowly from now on
                lane.n, lane.every = 0, math.min(4, lane.every * 1.25)
            else
                item.failed = item.failed or now()
                break
            end
        end
    end
    if #q == 0 then
        bulk.ticking = false
        return
    end
    C_Timer.After(BULK_GAP, pumpBulk)
end

-- bulk = true sends on the second lane
function Comm.Send(kind, payload, channel, target, asBulk, invite)
    channel = channel or FDJ.GroupChannel()
    if not channel then return false end
    if channel == "GUILD" and FDJ.Quiet() and not (kind == "DR" and type(payload) == "string" and payload:match("^[WVTZ]~")) then return false end
    if target and FDJ.WhisperTarget then target = FDJ.WhisperTarget(target) end
    if channel == "WHISPER" and (type(target) ~= "string" or target == "") then return false end
    payload = payload or ""
    serial = (serial % 4095) + 1
    local total = math.max(1, math.ceil(#payload / SLICE))
    if total > MAX_PARTS then return false end
    local lane = asBulk and bulk or lanes[false]
    for i = 1, total do
        local slice = payload:sub((i - 1) * SLICE + 1, i * SLICE)
        lane.q[#lane.q + 1] = {
            text = ("%s~%x~%x~%x~%s"):format(kind, serial, i, total, slice),
            channel = channel,
            target = target, invite = invite,
        }
    end
    if not lane.ticking then
        lane.ticking = true
        if asBulk then pumpBulk() else pumpLane(lane) end
    end
    return true
end

function Comm.Busy()
    return #queue + #bulk.q
end

-- how many bulk messages with a payload of this size could go right now, with nothing waiting
function Comm.Room(size)
    if FDJ.ChatLocked() then return 0 end
    local count = 0
    for i = 1, #bulk.lanes do count = count + math.floor(laneLeft(bulk.lanes[i])) end
    local cost = math.min(size or SLICE, SLICE) + 16 + #BULK[1] + OVERHEAD
    return math.max(0, math.min(count, math.floor(bytesLeft() / cost)) - #bulk.q)
end

local CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true, GUILD = true, WHISPER = true }
local receivePart, clearGroup = Addon.NewMessageInbox(50, 120)
local function removeGroup(q)
    for i = #q, 1, -1 do
        local ch = q[i].channel
        if ch == "PARTY" or ch == "INSTANCE_CHAT" or ch == "RAID" then table.remove(q, i) end
    end
end
FDJ:On("GROUP_LEFT", function()
    clearGroup()
    removeGroup(queue)
    removeGroup(bulk.q)
end)

local function readable(value)
    if not FDJ.Secret(value) then return value end
end

local guild, compact = {}, {}
local function readGuild()
    wipe(guild)
    wipe(compact)
    if not (IsInGuild and readable(IsInGuild())) or not GetNumGuildMembers or not GetGuildRosterInfo then return end
    for i = 1, readable(GetNumGuildMembers()) or 0 do
        local name = GetGuildRosterInfo(i)
        if type(name) == "string" and not FDJ.Secret(name) then
            if FDJ.CrossRealm and FDJ.RealmName then
                guild[(FDJ.RealmName(name) or name):lower()] = true
            else
                local full = FDJ.Short(name)
                guild[full:lower()] = full
                if Addon.ForeverClient then
                    -- A compact name is usable only if the full guild name is unique.
                    local flat = full:gsub("%s", ""):lower()
                    if compact[flat] == nil then compact[flat] = full
                    elseif compact[flat] ~= full then compact[flat] = false end
                end
            end
        end
    end
end
local function askRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif GuildRoster then GuildRoster() end
end
local guildDirty = true
function Comm.GuildMember(who, cachedOnly)
    if FDJ.Secret(who) or type(who) ~= "string" then return end
    if cachedOnly and guildDirty then return end
    -- the guild list is only read when a whisper actually needs checking, not on every roster update
    if guildDirty then
        guildDirty = false
        readGuild()
    end
    local member = guild[who:lower()]
    if not member and Addon.ForeverClient and not who:find("%s") then member = compact[who:lower()] end
    return member and (type(member) == "string" and member or who) or nil
end
function Comm.InGroup(who)
    return (UnitInParty and readable(UnitInParty(who))) or (UnitInRaid and readable(UnitInRaid(who)))
end
local function trusted(sender, who, circleOnly)
    local member = Comm.GuildMember(who)
    if member then return true, member end
    if Comm.InGroup(sender) or (who ~= sender and Comm.InGroup(who)) then return true end
    if circleOnly then return false end
    -- friends, and people you've played games with before
    if FDJ.TrustAlso and FDJ.TrustAlso(sender, who) then return true end
    return false
end

local receive
local waiting, nextRequest = nil, 0
local function recheck(batch, final)
    if waiting ~= batch then return end
    if not final and (batch.checks >= 3 or not GetNumGuildMembers or (readable(GetNumGuildMembers()) or 0) < 1) then return end
    batch.checks, guildDirty = batch.checks + 1, true
    local kept = 0
    for _, m in ipairs(batch) do
        if now() - m.t < 7 and receive(m.prefix, m.text, "WHISPER", m.sender, m.t) == false and not final then
            kept = kept + 1
            batch[kept] = m
        end
    end
    for i = #batch, kept + 1, -1 do batch[i] = nil end
    if kept == 0 then waiting = nil end
end
local function waitForGuild(prefix, text, sender)
    if #text > 96 or not (IsInGuild and readable(IsInGuild())) then return end
    local kind, payload = text:match("^(%w+)~%x+~1~1~(.*)$")
    if not kind then return end
    local id
    local lobby = FDJ.IsLobbyPacket and FDJ.IsLobbyPacket(text)
    if lobby then
        id = payload:match("^O~(%x+)")
    elseif kind == "DR" or kind == "CH" then
        id = payload:match("^C~(%d+)~%d+~")
        if not id then return end
    elseif FDJ.IsDuelKind and FDJ.IsDuelKind(kind) then
        id = payload:match("^C~(%d+)~") or payload:match("^W~%d+~(%d+)~")
        if not id then return end
    else return end
    if not waiting then
        waiting = { checks = 0 }
        local batch = waiting
        C_Timer.After(1, function() recheck(batch) end)
        C_Timer.After(6, function() recheck(batch, true) end)
    end
    for _, m in ipairs(waiting) do
        if m.sender == sender and (m.text == text or (not lobby and m.kind == kind and m.id == id)) then return end
    end
    if #waiting < 16 then
        waiting[#waiting + 1] = { prefix = prefix, text = text, sender = sender, kind = kind, id = id, cancel = lobby and "Z" or "X", t = now() }
    end
    if now() >= nextRequest then
        nextRequest = now() + 15
        pcall(askRoster)
    end
end

receive = function(prefix, text, channel, sender, received)
    if FDJ.Secret(prefix) or not ours[prefix] or FDJ.Secret(text) or FDJ.Secret(sender) or FDJ.Secret(channel) then return end
    if type(text) ~= "string" or type(sender) ~= "string" or not CHANNELS[channel] then return end
    if channel == "GUILD" and FDJ.Quiet() then return end
    local who = FDJ.Short(sender)
    if not who or who == "" then return end
    if channel == "WHISPER" then
        if waiting and not received then
            local kind, op, id = text:match("^(%w+)~%x+~1~1~([XZ])~(%x+)$")
            if kind then
                for i = #waiting, 1, -1 do
                    local m = waiting[i]
                    if m.cancel == op and m.sender == sender and m.kind == kind and m.id == id then table.remove(waiting, i) end
                end
                if #waiting == 0 then waiting = nil end
            end
        end
        local ok, full = trusted(sender, who, text:match("^CH~%x+~1~1~C~"))
        if not ok then
            if not received then waitForGuild(prefix, text, sender) end
            return false
        end
        who = full or who
    end
    if FDJ.CrossRealm and FDJ.RealmName then
        if who == readable(UnitName("player")) then return end
    else
        local me = readable(FDJ.PlayerName())
        if me and (who == me or sender == me or sender:gsub("%-.*$", "") == me) then return end
        if UnitIsUnit and UnitExists and readable(UnitExists(sender)) and readable(UnitIsUnit(sender, "player")) then return end
        local full = GetUnitName and readable(GetUnitName("player", true))
        if full and (sender == full or who == full or sender:gsub("%-.*$", "") == full:gsub("%-.*$", "")) then return end
    end
    local kind, id, index, total, slice = text:match("^(%w+)~(%x+)~(%x+)~(%x+)~(.*)$")
    if not kind then return end
    index, total = tonumber(index, 16), tonumber(total, 16)
    if not index or not total or total < 1 or total > MAX_PARTS or index < 1 or index > total then return end
    if total == 1 then
        FDJ:Emit("FDJ_COMM", kind, slice, who, channel, prefix ~= PREFIX, received)
        return
    end
    local key = sender .. ":" .. channel .. ":" .. kind .. ":" .. id
    local body = receivePart(key, index, total, slice, nil, channel == "GUILD" or channel == "WHISPER")
    if body then FDJ:Emit("FDJ_COMM", kind, body, who, channel, prefix ~= PREFIX) end
end

FDJ:On("PLAYER_LOGIN", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
        for _, prefix in ipairs(BULK) do C_ChatInfo.RegisterAddonMessagePrefix(prefix) end
    end
    askRoster()
end)
FDJ:On("GUILD_ROSTER_UPDATE", function()
    guildDirty = true
    if waiting then recheck(waiting) end
end)
FDJ:On("PLAYER_GUILD_UPDATE", function() askRoster(); guildDirty = true end)

FDJ:On("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
    receive(prefix, text, channel, sender)
end)
