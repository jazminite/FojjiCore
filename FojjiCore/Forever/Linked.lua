local _, Addon = ...
local M = FojjiCore and FojjiCore.Messages
if not (M and M.Listen and bit and bit.bxor) then return end

local Linked = {}
Addon.Linked = Linked

local TOPIC = "LNK"
local NOBODY = ("0"):rep(12)
local FRESH = 10 * 60
local PAGE = 3400
local MAX_CHARS, MAX_ACCOUNTS = 40, 5
local WEEK, MONTH = 7 * 86400, 30 * 86400

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local function text(v) return not secret(v) and type(v) == "string" and v ~= "" and v or nil end
local function flat(name) return (tostring(name):gsub("%-.*$", ""):gsub("%s", ""):lower()) end
local function myName() return Addon.FullName and Addon.FullName("player") or UnitName("player") end
local function clean(v) return (tostring(v or ""):gsub("[%c|;]", " ")) end

local listeners = {}
function Linked.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end
local settled, settlers = {}, {}
function Linked.Settled(id) return settled[id] == true end
function Linked.OnSettled(fn) settlers[#settlers + 1] = fn end
local function settle(id)
    if settled[id] then return end
    settled[id] = true
    for _, fn in ipairs(settlers) do pcall(fn) end
end

local function random(n)
    local out = {}
    for i = 1, n do out[i] = ("%x"):format(math.random(0, 15)) end
    return table.concat(out)
end
local function store()
    FojjiCoreDB = FojjiCoreDB or {}
    local s = FojjiCoreDB.linked
    if type(s) ~= "table" then
        s = {}
        FojjiCoreDB.linked = s
    end
    if type(s.id) ~= "string" then s.id = random(12) end
    if type(s.accounts) ~= "table" then s.accounts = {} end
    return s
end
local function saved()
    local s = FojjiCoreDB and FojjiCoreDB.linked
    return type(s) == "table" and type(s.accounts) == "table" and s.accounts or nil
end

local WORD = 4294967296
local function mul(a, b)
    local lo, hi = b % 65536, math.floor(b / 65536)
    return (a * lo + (a * hi % 65536) * 65536) % WORD
end
local function lane(s, h)
    for i = 1, #s do h = mul(bit.bxor(h, s:byte(i)) % WORD, 16777619) end
    h = mul(bit.bxor(h, math.floor(h / 65536)) % WORD, 2246822507)
    h = mul(bit.bxor(h, math.floor(h / 8192)) % WORD, 3266489909)
    return bit.bxor(h, math.floor(h / 65536)) % WORD
end
local function hex(v) return ("%04x%04x"):format(math.floor(v / 65536), v % 65536) end
local function digest(key, s)
    local whole = key .. "\1" .. s .. "\1" .. key
    local a = lane(whole, 2166136261)
    local b = lane(whole .. hex(a), 3339675911)
    return hex(a) .. hex(b) .. hex(lane(b .. whole, 374761393))
end
Linked._digest = digest

local function battleTag()
    if not BNGetInfo then return end
    local ok, _, tag = pcall(BNGetInfo)
    tag = ok and text(tag)
    return tag and tag:find("#", 1, true) and tag:lower() or nil
end
local function sameByGame(guid)
    if not (text(guid) and C_BattleNet and C_BattleNet.GetAccountInfoByGUID) then return false end
    local ok, info = pcall(C_BattleNet.GetAccountInfoByGUID, guid)
    local tag = ok and not secret(info) and type(info) == "table" and text(info.battleTag)
    return tag and tag:lower() == battleTag() or false
end

local function calm()
    if InCombatLockdown and InCombatLockdown() then return false end
    if IsInInstance then
        local inside, kind = IsInInstance()
        if inside == true and (kind == "raid" or kind == "pvp" or kind == "arena") then return false end
    end
    return true
end
local waiting, order, flushing = {}, {}, nil
local function hold(name, fn)
    if not waiting[name] then
        if #order >= 60 then return end
        order[#order + 1] = name
    end
    waiting[name] = fn
end
local function whenCalm(name, fn)
    if calm() then fn() else hold(name, fn) end
end
local function flush()
    if flushing or not order[1] or not calm() then return end
    local name = table.remove(order, 1)
    local fn = waiting[name]
    waiting[name], flushing = nil, true
    C_Timer.After(0.1, function() flushing = nil flush() end)
    fn()
end

local live = {}
local function online(id)
    local l = live[id]
    return l and GetTime() - l.at < FRESH and l or nil
end
function Linked.Online(id)
    local l = online(id)
    return l and l.name or nil
end

local hushed, hushing, ear = {}, false, nil
local function filterApi(add)
    if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
        return add and ChatFrameUtil.AddMessageEventFilter or ChatFrameUtil.RemoveMessageEventFilter
    end
    return add and ChatFrame_AddMessageEventFilter or ChatFrame_RemoveMessageEventFilter
end
local function squash(v) return (v:gsub("%s", ""):lower()) end
local function whoIn(form, msg)
    if not (text(form) and text(msg)) then return end
    local head, tail = squash(form):gsub("%%1%$s", "%%s"):match("^(.-)%%s(.*)$")
    if not head then return end
    local said = squash(msg)
    if #said <= #head + #tail or said:sub(1, #head) ~= head or said:sub(#said - #tail + 1) ~= tail then return end
    return (said:sub(#head + 1, #said - #tail):gsub("%-.*$", ""))
end
local function missing(msg)
    local who = next(hushed) and whoIn(ERR_CHAT_PLAYER_NOT_FOUND_S, msg)
    if not who then return end
    for name in pairs(hushed) do if flat(name) == who then return name end end
end
local function notHere(_, _, msg) return missing(msg) ~= nil end
local function hush(name)
    local mark = {}
    hushed[name] = mark
    local add = not hushing and filterApi(true)
    if add then
        pcall(add, "CHAT_MSG_SYSTEM", notHere)
        hushing = true
    end
    ear:Listen()
    C_Timer.After(8, function()
        if hushed[name] == mark then hushed[name] = nil end
        if hushing and not next(hushed) then
            local drop = filterApi(false)
            if drop then pcall(drop, "CHAT_MSG_SYSTEM", notHere) end
            hushing = false
        end
    end)
end
local function whisper(name, message)
    hush(name)
    return M.Send(TOPIC, message, "WHISPER", name, { queue = true })
end

local function own()
    local DJ, CD, out, seen = Addon.DJ, Addon.ProfCooldowns, {}, {}
    local function char(key)
        local c = seen[key]
        if not c then
            c = { key = key }
            seen[key] = c
            out[#out + 1] = c
        end
        return c
    end
    for key, c in pairs(DJ and DJ.db and DJ.db.chars or {}) do
        local s = type(c) == "table" and c.alt
        if type(key) == "string" and type(s) == "table" and type(s.level) == "number" and type(s.last) == "number" and text(c.name) and not s.hidden then
            local e = char(key)
            e.who, e.class, e.alt = c.name, c.class, s
        end
    end
    for _, card in ipairs(CD and CD.Cards and CD.Cards(true) or {}) do
        local e = char(card.key)
        e.who, e.class = e.who or card.who, e.class or card.class
        e.profs, e.rows = card.profs, card.rows
    end
    table.sort(out, function(a, b)
        local x, y = a.alt and a.alt.last or 0, b.alt and b.alt.last or 0
        if x ~= y then return x > y end
        return a.key < b.key
    end)
    while #out > MAX_CHARS do table.remove(out) end
    return out
end

local function whole(v) return type(v) == "number" and ("%.0f"):format(math.floor(v)) or "" end
local function pack(e, now)
    local s, profs, cds = e.alt or {}, {}, {}
    for _, p in ipairs(e.profs or {}) do profs[#profs + 1] = clean(p.name) .. "=" .. whole(p.rank) end
    for _, r in ipairs(e.rows or {}) do
        local slot = r.item and "i" .. r.item or r.spell
        if slot and r.name then
            cds[#cds + 1] = ("%s:%s:%s:%s:%s"):format(slot, r.ready and whole(r.ready - now) or "", whole(r.dur),
                type(r.icon) == "number" and whole(r.icon) or "", clean(r.name))
        end
    end
    return table.concat({ e.key, clean(e.who), e.class or "", whole(s.level), s.last and whole(now - s.last) or "", whole(s.money),
        clean(s.zone), whole(s.xpMax), whole(s.rested), s.resting == nil and "" or s.resting and "1" or "0", s.locked and "1" or "",
        whole(s.rank), table.concat(profs, ";"), table.concat(cds, ";") }, "\t")
end
local function revision(list)
    local parts = {}
    for _, e in ipairs(list) do parts[#parts + 1] = pack(e, 0) end
    return hex(lane(table.concat(parts, "\n"), 5381))
end
local list, rev, madeAt
local function current()
    if not madeAt or GetTime() - madeAt > 5 then
        list = own()
        rev, madeAt = revision(list), GetTime()
    end
    return list, rev
end

local function within(v, low, high)
    local n = tonumber(v)
    if n and n == math.floor(n) and n >= low and n <= high then return n end
end
local function read(line, now)
    local f = {}
    for part in (line .. "\t"):gmatch("(.-)\t") do f[#f + 1] = part end
    if #f < 14 then return end
    local key, who = f[1], f[2]
    if #key > 90 or not key:find("%-%x+$") or key:find("|", 1, true) or #who < 2 or #who > 48 or who:find("|", 1, true) then return end
    local e = { who = who, class = RAID_CLASS_COLORS and RAID_CLASS_COLORS[f[3]] and f[3] or nil, cds = {}, profs = {} }
    local level, ago = within(f[4], 1, 90), within(f[5], -60, 10 * 365 * 86400)
    if level and ago then
        e.alt = { level = level, last = now - ago, money = within(f[6], 0, 1e12), zone = #f[7] > 0 and #f[7] < 60 and f[7]:gsub("|", "") or nil,
            xpMax = within(f[8], 1, 1e9), rested = within(f[9], 0, 1e9), locked = f[11] == "1" or nil, rank = within(f[12], 0, 5) }
        if f[10] ~= "" then e.alt.resting = f[10] == "1" end
    end
    for name, rank in f[13]:gmatch("([^=;]+)=(%d+)") do
        if #e.profs < 8 and #name < 40 then e.profs[#e.profs + 1] = { name = name, rank = tonumber(rank) } end
    end
    local count = 0
    for part in f[14]:gmatch("[^;]+") do
        local slot, left, dur, icon, name = part:match("^(i?%d+):(%-?%d*):(%d*):(%d*):(.+)$")
        left = left and left ~= "" and within(left, -10 * 365 * 86400, 60 * 86400) or nil
        if slot and #name < 80 and count < 30 then
            count = count + 1
            local spell = tonumber(slot)
            local local_ = spell and C_Spell and C_Spell.GetSpellName and text(C_Spell.GetSpellName(spell))
            e.cds[spell or slot] = { n = local_ or name:gsub("|", ""), icon = tonumber(icon), spell = spell, dur = within(dur, 1, 60 * 86400), ready = left and now + left or nil }
        end
    end
    return key, e
end
local function keep(acc, key, e)
    acc.chars = type(acc.chars) == "table" and acc.chars or {}
    local old = acc.chars[key]
    if type(old) == "table" then
        e.alerts = old.alerts
        if e.alt and type(old.alt) == "table" then e.alt.hidden = old.alt.hidden end
        for slot, c in pairs(e.cds) do
            local was = type(old.cds) == "table" and old.cds[slot]
            if type(was) == "table" then
                if c.ready and was.ready and math.abs(c.ready - was.ready) <= 5 then c.ready = was.ready end
                c.told, c.loud = was.told, was.loud
            end
        end
    end
    acc.chars[key] = e
end

local function find(id)
    local all = saved()
    local acc = all and type(id) == "string" and all[id]
    return type(acc) == "table" and acc or nil
end
local function heard(id, name)
    local acc = find(id)
    if not acc then return end
    acc.name, acc.seen, acc.fresh = name, time(), nil
    live[id] = { name = name, at = GetTime() }
    return acc
end

local function sendData(id, name)
    local acc = find(id)
    if not acc then return end
    local list, rev = current()
    local now, pages, page, size = time(), {}, {}, 0
    for _, e in ipairs(list) do
        local line = pack(e, now)
        if size + #line > PAGE and #page > 0 then
            pages[#pages + 1] = table.concat(page, "\n")
            page, size = {}, 0
        end
        page[#page + 1] = line
        size = size + #line + 1
    end
    pages[#pages + 1] = table.concat(page, "\n")
    for i, body in ipairs(pages) do
        local head = ("%s~%s~%d~%d"):format(store().id, rev, i, #pages)
        whisper(name, "D~" .. head .. "~" .. digest(acc.key, head .. body) .. "~" .. body)
    end
end
local greeted = {}
local function hello(kind, id, name, need)
    local acc = find(id)
    if not acc then return end
    local _, rev = current()
    local nonce = random(8)
    local head = ("%s~%s~%s~%s"):format(store().id, rev, nonce, need and "1" or "0")
    greeted[flat(name)] = { id = id, nonce = nonce }
    whisper(name, kind .. "~" .. head .. "~" .. digest(acc.key, kind .. head))
end

local function newest(acc)
    local list = {}
    for _, e in pairs(type(acc.chars) == "table" and acc.chars or {}) do
        if type(e) == "table" and text(e.who) then
            local last = type(e.alt) == "table" and e.alt.last or 0
            if time() - last < MONTH then list[#list + 1] = { who = e.who, last = last } end
        end
    end
    table.sort(list, function(a, b) return a.last > b.last end)
    local out, seen = {}, {}
    if text(acc.name) then out[1] = acc.name seen[flat(acc.name)] = true end
    for _, c in ipairs(list) do
        if not seen[flat(c.who)] and #out < 8 then
            seen[flat(c.who)] = true
            out[#out + 1] = c.who
        end
    end
    return out
end
local searching, bounced, pushed, lookedAt = {}, {}, {}, -math.huge
local function search(id)
    if searching[id] or online(id) then return end
    local acc = find(id)
    if not acc then return end
    local names, i, run = newest(acc), 0, {}
    searching[id] = run
    local function step()
        i = i + 1
        while names[i] and (flat(names[i]) == flat(myName()) or GetTime() - (bounced[flat(names[i])] or -math.huge) < 20) do i = i + 1 end
        run.name, run.mark = nil, nil
        if online(id) then
            searching[id] = nil
            C_Timer.After(15, function() settle(id) end)
        elseif not calm() then
            searching[id], lookedAt = nil, -math.huge
            hold("look", Linked.Look)
        elseif not names[i] then
            searching[id] = nil
            settle(id)
        else
            local mark = {}
            run.name, run.mark = names[i], mark
            hello("H", id, names[i])
            C_Timer.After(names[i + 1] and 1.5 or 3, function() if run.mark == mark then step() end end)
        end
    end
    run.next = step
    step()
end
local function away(name)
    local who = flat(name)
    bounced[who] = GetTime()
    for id, l in pairs(live) do
        if flat(l.name) == who then
            live[id] = nil
            changed()
        end
    end
    for _, run in pairs(searching) do if run.name and flat(run.name) == who then run.next() end end
    for id, to in pairs(pushed) do
        if flat(to) == who then
            pushed[id] = nil
            search(id)
        end
    end
end
function Linked.Check(id, fn)
    local l = online(id)
    if not l then fn(false) return end
    if GetTime() - l.at < 5 then fn(true) return end
    if not calm() then fn(false) return end
    local before = l.at
    hello("H", id, l.name)
    C_Timer.After(7, function()
        local there = live[id] ~= nil and (live[id] ~= l or l.at > before)
        if not there and live[id] then
            live[id] = nil
            changed()
        end
        fn(there)
    end)
end
function Linked.Look()
    if not calm() then hold("look", Linked.Look) return end
    if GetTime() - lookedAt < 45 then return end
    lookedAt = GetTime()
    for id, acc in pairs(saved() or {}) do
        local l = online(id)
        if type(acc) == "table" and acc.fresh and time() - acc.fresh > WEEK then
            store().accounts[id], live[id] = nil, nil
            Addon.Print(Addon.Tr("The account of %s is no longer linked."):format(acc.name))
            changed()
        elseif not l then
            search(id)
        elseif GetTime() - l.at > 60 then
            Linked.Check(id, function(there) if not there then search(id) end end)
        end
    end
end

local function belongs(acc, name)
    if flat(acc.name or "") == flat(name) then return true end
    for _, e in pairs(type(acc.chars) == "table" and acc.chars or {}) do
        if type(e) == "table" and flat(e.who or "") == flat(name) then return true end
    end
    return false
end
local function arrived(msg)
    local tail = text(ERR_FRIEND_ONLINE_SS) and ERR_FRIEND_ONLINE_SS:match("|h([^|]*)$")
    local name = tail and tail ~= "" and msg:sub(-#tail) == tail and msg:match("|Hplayer:([^|:]+)")
    if not name then return end
    name = name:gsub("%-.*$", "")
    for id, acc in pairs(saved() or {}) do
        if type(acc) == "table" and not online(id) and belongs(acc, name) then
            C_Timer.After(10, function()
                whenCalm("hi" .. id, function()
                    if find(id) and not online(id) and not searching[id] then hello("H", id, name) end
                end)
            end)
        end
    end
end
local function left(msg)
    local who = next(live) and whoIn(ERR_FRIEND_OFFLINE_S, msg)
    if not who then return end
    for id, l in pairs(live) do
        if flat(l.name) == who then
            live[id] = nil
            changed()
        end
    end
end
ear = CreateFrame("Frame")
ear:SetScript("OnEvent", function(_, _, msg)
    if not text(msg) then return end
    local name = missing(msg)
    if name then away(name) elseif msg:find("|Hplayer:", 1, true) then arrived(msg) else left(msg) end
end)
function ear:Listen()
    if self.on then return end
    self.on = true
    self:RegisterEvent("CHAT_MSG_SYSTEM")
end

local function room(id, name)
    local n = 0
    for old, acc in pairs(saved() or {}) do if old ~= id and not belongs(acc, name) then n = n + 1 end end
    return n < MAX_ACCOUNTS
end
local FULL = Addon.Tr("No more than %d accounts can be linked."):format(MAX_ACCOUNTS)
local function accept(id, name, key)
    if not room(id, name) then Addon.Print(FULL) return false end
    local s = store()
    for old, acc in pairs(s.accounts) do
        if old ~= id and belongs(acc, name) then s.accounts[old], live[old] = nil, nil end
    end
    local was = s.accounts[id]
    s.accounts[id] = { key = key, before = type(was) == "table" and was.key ~= key and was.key or nil, name = name, since = time(), seen = time(),
        chars = type(was) == "table" and type(was.chars) == "table" and was.chars or {} }
    if type(s.gone) == "table" then s.gone[id] = nil end
    heard(id, name)
    changed()
    return true
end
local function drop(id, name)
    local s = store()
    if not s.accounts[id] then return end
    s.accounts[id], live[id] = nil, nil
    s.off = true
    Addon.Print(Addon.Tr("The account of %s is no longer linked."):format(name))
    changed()
end

local asked, offers, boxes, refused = {}, {}, {}, {}
local LONG, SHORT = 300, 15
local function pending(name)
    local a = asked[flat(name)]
    return a and GetTime() - a.at < LONG and a or nil
end
function Linked.Ask(name, auto)
    name = text(name) and name:gsub("^%s+", ""):gsub("%s+$", "")
    if not name or name == "" or flat(name) == flat(myName()) then return false, "Enter a character on your other account." end
    local tag = battleTag()
    if not tag then return false, "Battle.net is not connected." end
    if not calm() then return false, "Not in combat, a raid or a battleground." end
    if not room("", name) then return false, FULL end
    local nonce = random(12)
    local mark = { nonce = nonce, at = GetTime() }
    asked[flat(name)] = mark
    if not auto then store().off = nil end
    whisper(name, ("A~%s~%s~%s"):format(store().id, nonce, digest(tag, "A" .. store().id .. nonce)))
    C_Timer.After(SHORT, function()
        if asked[flat(name)] ~= mark or mark.heard then return end
        if auto then asked[flat(name)] = nil else Addon.Print(Addon.Tr("No answer from %s yet. Both accounts need FojjiCore and the same Battle.net account."):format(name)) end
    end)
    C_Timer.After(LONG, function()
        if asked[flat(name)] ~= mark then return end
        asked[flat(name)] = nil
        if mark.heard and not auto then Addon.Print(Addon.Tr("No answer from %s."):format(name)) end
    end)
    return true
end
function Linked.Unlink(id)
    local acc = find(id)
    if not acc then return end
    local who = online(id)
    if who then
        local n = random(8)
        whisper(who.name, ("U~%s~%s~%s"):format(store().id, n, digest(acc.key, "U" .. store().id .. n)))
    end
    local s = store()
    s.accounts[id], live[id] = nil, nil
    s.gone = type(s.gone) == "table" and s.gone or {}
    s.gone[id] = { key = acc.key, at = time() }
    local n, oldest = 0, nil
    for old, g in pairs(s.gone) do
        n = n + 1
        if not oldest or g.at < s.gone[oldest].at then oldest = old end
    end
    if n > 10 then s.gone[oldest] = nil end
    s.off = true
    changed()
end

local function guidOf(name)
    local function match(unit)
        if UnitExists(unit) and flat(Addon.FullName and Addon.FullName(unit) or "") == flat(name) then return UnitGUID(unit) end
    end
    for i = 1, 4 do local g = match("party" .. i) if g then return g end end
    local g = match("target") if g then return g end
    if IsInGuild and IsInGuild() and GetGuildRosterInfo then
        for i = 1, tonumber(GetNumGuildMembers and GetNumGuildMembers()) or 0 do
            local info = { GetGuildRosterInfo(i) }
            if text(info[1]) and flat(info[1]) == flat(name) then return info[17] end
        end
    end
end

local function refuse(name, nonce)
    local tag = battleTag()
    if tag then whisper(name, ("R~%s~%s~%s"):format(NOBODY, nonce, digest(tag, "R" .. NOBODY .. nonce))) end
end
local function answer(name, id, nonce)
    local tag, s = battleTag(), store()
    if not tag then return end
    if not room(id, name) then Addon.Print(FULL) refuse(name, nonce) return end
    if id == s.id then s.id = random(12) end
    local offer = { key = random(24), nonce = nonce, name = name }
    offers[id] = offer
    whisper(name, ("Y~%s~%s~%s~%s"):format(s.id, nonce, offer.key, digest(tag, "Y" .. s.id .. nonce .. offer.key)))
    C_Timer.After(SHORT, function() if offers[id] == offer then Addon.Print(Addon.Tr("No answer from %s yet."):format(name)) end end)
    local function expire()
        if offers[id] ~= offer then return end
        for held in pairs(waiting) do
            if held:find(id, 1, true) then C_Timer.After(30, expire) return end
        end
        offers[id] = nil
    end
    C_Timer.After(LONG, expire)
end
local function linked(name, id, key)
    if not accept(id, name, key) then return end
    boxes[flat(name)], offers[id] = nil, nil
    Addon.Print(Addon.Tr("Linked with the account of %s."):format(name))
    whenCalm("data" .. id, function() sendData(id, name) end)
end
local function signed(id, name, mac, body)
    local acc = find(id)
    if acc and mac == digest(acc.key, body) then return acc end
    if acc and acc.twin and mac == digest(acc.twin, body) then
        if acc.twin < acc.key then acc.key, acc.twin = acc.twin, acc.key end
        return acc
    end
    if not acc and id ~= store().id then
        for old, other in pairs(saved() or {}) do
            if type(other) == "table" and mac == digest(other.key, body) then
                local all = store().accounts
                all[old], live[old] = nil, nil
                all[id] = other
                return other
            end
        end
    end
    if acc and acc.before and mac == digest(acc.before, body) then
        acc.key, acc.before = acc.before, acc.key
        return acc
    end
    local offer = offers[id]
    if offer and flat(offer.name) == flat(name) and mac == digest(offer.key, body) then
        linked(name, id, offer.key)
        return find(id)
    end
end
local strangers = {}
local function unknown(name, id, nonce, mac, body)
    local acc = find(id)
    if acc and flat(acc.name or "") ~= flat(name) or offers[id] or GetTime() - (strangers[flat(name)] or -LONG) < 60 then return end
    strangers[flat(name)] = GetTime()
    local gone = store().gone
    local was = type(gone) == "table" and gone[id]
    whisper(name, ("N~%s~%s~%s"):format(NOBODY, nonce, was and mac == digest(was.key, body) and digest(was.key, "N" .. nonce) or "0"))
end

local handle = {}
function handle.A(name, id, rest)
    local nonce, mac = rest:match("^(%x+)~(%x+)$")
    local tag = battleTag()
    if not (nonce and tag) or mac ~= digest(tag, "A" .. id .. nonce) then return end
    local who, mine = flat(name), pending(name)
    if mine and GetTime() - mine.at < SHORT and mine.nonce < nonce then return end
    if not store().off and sameByGame(guidOf(name)) then answer(name, id, nonce) return end
    local K = Addon.UIKit
    if (refused[who] or 0) >= 3 or not (K and K.AskBox) or next(boxes) and not boxes[who] then return end
    whisper(name, ("B~%s~%s~%s"):format(NOBODY, nonce, digest(tag, "B" .. NOBODY .. nonce)))
    if boxes[who] then
        boxes[who].id, boxes[who].nonce = id, nonce
        return
    end
    local box = { id = id, nonce = nonce }
    boxes[who] = box
    K.AskBox("Link accounts", Addon.Tr("%s asks to be linked as your other account. You would see each other's characters, gold and cooldowns. The game cannot confirm that it is yours."):format(name), "Link", function()
        if boxes[who] ~= box then return end
        boxes[who], store().off = nil, nil
        answer(name, box.id, box.nonce)
    end, function(replaced)
        if boxes[who] ~= box then return end
        boxes[who] = nil
        if replaced then return end
        refused[who] = (refused[who] or 0) + 1
        refuse(name, box.nonce)
    end)
end
local function reply(kind, name, id, rest)
    local nonce, mac = rest:match("^(%x+)~(%x+)$")
    local a, tag = pending(name), battleTag()
    if nonce and a and tag and a.nonce == nonce and mac == digest(tag, kind .. id .. nonce) then return a end
end
function handle.B(...)
    local a = reply("B", ...)
    if a then a.heard = true end
end
function handle.R(name, ...)
    if not reply("R", name, ...) then return end
    asked[flat(name)] = nil
    Addon.Print(Addon.Tr("%s did not link the accounts."):format(name))
end
function handle.Y(name, id, rest)
    local nonce, key, mac = rest:match("^(%x+)~(%x+)~(%x+)$")
    local a, tag = pending(name), battleTag()
    if not (nonce and a and tag) or a.nonce ~= nonce or #key ~= 24 or mac ~= digest(tag, "Y" .. id .. nonce .. key) then return end
    asked[flat(name)] = nil
    if not room(id, name) then Addon.Print(FULL) return end
    local mine = offers[id]
    whisper(name, ("K~%s~%s~%s"):format(store().id, nonce, digest(key, "K" .. store().id .. nonce)))
    linked(name, id, key)
    local acc = find(id)
    if not acc then return end
    acc.twin = mine and mine.key or nil
    if not acc.before then acc.fresh = time() end
end
function handle.K(name, id, rest)
    local nonce, mac = rest:match("^(%x+)~(%x+)$")
    if not nonce or not offers[id] then return end
    asked[flat(name)] = nil
    signed(id, name, mac, "K" .. id .. nonce)
end
function handle.N(name, _, rest)
    local nonce, mac = rest:match("^(%x+)~(%x+)$")
    local last = greeted[flat(name)]
    local acc = last and nonce == last.nonce and find(last.id)
    if not acc then return end
    local function by(key) return key and mac == digest(key, "N" .. nonce) end
    if by(acc.key) or by(acc.before) or by(acc.twin) then drop(last.id, name) return end
    if mac ~= "0" or flat(acc.name or "") ~= flat(name) then return end
    local older = acc.before or acc.twin
    if not older then drop(last.id, name) return end
    acc.key, acc.before, acc.twin = older, nil, nil
    hello("H", last.id, name)
end
local function greet(kind, name, id, rest)
    local rev, nonce, need, mac = rest:match("^(%x+)~(%x+)~([01])~(%x+)$")
    if not rev then return end
    local body = kind .. id .. "~" .. rev .. "~" .. nonce .. "~" .. need
    local acc = signed(id, name, mac, body)
    if not acc then unknown(name, id, nonce, mac, body) return end
    heard(id, name)
    if kind ~= "W" and acc.rev == rev then settle(id) end
    if kind == "H" then hello("G", id, name, acc.rev ~= rev)
    elseif kind == "G" and acc.rev ~= rev then hello("W", id, name, true) end
    if kind == "W" or need == "1" then whenCalm("data" .. id, function() sendData(id, name) end) end
    changed()
end
function handle.H(...) greet("H", ...) end
function handle.G(...) greet("G", ...) end
function handle.W(...) greet("W", ...) end
local parcels = {}
function handle.D(name, id, rest, at)
    local rev, i, n, mac, body = rest:match("^(%x+)~(%d+)~(%d+)~(%x+)~(.*)$")
    local acc = rev and signed(id, name, mac, ("%s~%s~%s~%s"):format(id, rev, i, n) .. body)
    if not acc then return end
    heard(id, name)
    i, n = tonumber(i), tonumber(n)
    if n > 12 or i < 1 or i > n then return end
    local box = parcels[id]
    if not box or box.rev ~= rev or box.n ~= n then
        box = { rev = rev, n = n, got = 0, pages = {}, at = {} }
        parcels[id] = box
    end
    if box.pages[i] then return end
    box.pages[i], box.at[i] = body, at
    box.got = box.got + 1
    if box.got < n then return end
    parcels[id] = nil
    local seen, count = {}, 0
    for p = 1, n do
        for line in box.pages[p]:gmatch("[^\n]+") do
            local key, e = read(line, box.at[p])
            if key and count < MAX_CHARS then
                count = count + 1
                seen[key] = true
                keep(acc, key, e)
            end
        end
    end
    for key in pairs(acc.chars) do if not seen[key] then acc.chars[key] = nil end end
    acc.rev = rev
    changed()
    settle(id)
end
function handle.C(name, id, rest, at)
    local mac, line = rest:match("^(%x+)~(.*)$")
    local acc = mac and signed(id, name, mac, "C" .. id .. line)
    if not acc then return end
    heard(id, name)
    local key, e = read(line, at)
    if key then keep(acc, key, e) changed() end
end
function handle.U(name, id, rest)
    local nonce, mac = rest:match("^(%x+)~(%x+)$")
    if nonce and find(id) and signed(id, name, mac, "U" .. id .. nonce) then drop(id, name) end
end
M.Listen(Linked, TOPIC, function(message, _, channel, sender, fromMe)
    if channel ~= "WHISPER" or fromMe then return end
    local kind, id, rest = message:match("^(%u)~(%x+)~(.*)$")
    local name = text(sender) and sender:gsub("%-.*$", "")
    if not (kind and handle[kind] and #id == 12 and name) then return end
    local at = time()
    if calm() then handle[kind](name, id, rest, at) return end
    if kind ~= "A" and not find(id) and not offers[id] and not pending(name) and not (kind == "N" and greeted[flat(name)]) then return end
    hold(kind .. (id == NOBODY and flat(name) or id) .. (kind == "D" and rest:match("^%x+~%d+") or ""), function() handle[kind](name, id, rest, at) end)
end, { whisper = true })

function Linked.Accounts()
    local out = {}
    for id, acc in pairs(saved() or {}) do
        local n = 0
        for _ in pairs(type(acc.chars) == "table" and acc.chars or {}) do n = n + 1 end
        out[#out + 1] = { id = id, name = acc.name, seen = acc.seen, chars = n, online = Linked.Online(id) }
    end
    table.sort(out, function(a, b) return (a.seen or 0) > (b.seen or 0) end)
    return out
end
function Linked.Any() return next(saved() or {}) ~= nil end
function Linked.Seen(id)
    local acc = find(id)
    return acc and tonumber(acc.seen) or nil
end
function Linked.Char(key)
    for id, acc in pairs(saved() or {}) do
        local e = type(acc.chars) == "table" and acc.chars[key]
        if type(e) == "table" then return e, id end
    end
end
function Linked.Newer(key)
    local e, id = Linked.Char(key)
    local DJ, R = Addon.DJ, Addon.Recipes
    if not e or key == (DJ and DJ.charKey) or key == (R and R.CharKey and R.CharKey()) then return end
    local mine = DJ and DJ.db and DJ.db.chars and DJ.db.chars[key]
    local here = type(mine) == "table" and type(mine.alt) == "table" and mine.alt.last
    local there = type(e.alt) == "table" and e.alt.last
    if type(here) == "number" and type(there) == "number" and there > here then return e, id end
end
function Linked.Each()
    local list = {}
    for id, acc in pairs(saved() or {}) do
        for key, e in pairs(type(acc.chars) == "table" and acc.chars or {}) do
            if type(e) == "table" and type(e.cds) == "table" then list[#list + 1] = { key, e, id } end
        end
    end
    local i = 0
    return function()
        i = i + 1
        if list[i] then return list[i][1], list[i][2], list[i][3] end
    end
end

local pushing, sent
local function news(me)
    local e = FojjiCoreDB and FojjiCoreDB.profCD and FojjiCoreDB.profCD[me]
    local now, new = {}, sent == nil
    for slot, c in pairs(type(e) == "table" and type(e.cds) == "table" and e.cds or {}) do now[slot] = type(c) == "table" and c.ready or 0 end
    for slot, at in pairs(now) do if not (sent and sent[slot] and math.abs(sent[slot] - at) <= 120) then new = true end end
    for slot in pairs(sent or {}) do if not now[slot] then new = true end end
    sent = now
    return new
end
function Linked.Push()
    if pushing or not Linked.Any() then return end
    pushing = true
    C_Timer.After(3, function()
        pushing = nil
        whenCalm("push", function()
            local R = Addon.Recipes
            local me = R and R.CharKey and R.CharKey()
            local first, mine = sent == nil, nil
            if not news(me) then return end
            madeAt = nil
            for _, e in ipairs((current())) do if e.key == me then mine = e end end
            if not mine then return end
            local line = pack(mine, time())
            for id, acc in pairs(saved() or {}) do
                local l = online(id)
                if l then
                    pushed[id] = l.name
                    whisper(l.name, ("C~%s~%s~%s"):format(store().id, digest(acc.key, "C" .. store().id .. line), line))
                    C_Timer.After(8, function() if pushed[id] == l.name then pushed[id] = nil end end)
                elseif not first then search(id) end
            end
        end)
    end)
end

local function sweep()
    local s = FojjiCoreDB and FojjiCoreDB.linked
    if type(s) == "table" and s.off or not (C_BattleNet and C_BattleNet.GetAccountInfoByGUID and battleTag()) then return end
    local function try(name, guid)
        if text(name) and not asked[flat(name)] and flat(name) ~= flat(myName()) and sameByGame(guid) then
            for _, acc in pairs(saved() or {}) do if flat(acc.name or "") == flat(name) then return end end
            for _, e in Linked.Each() do if flat(e.who or "") == flat(name) then return end end
            Linked.Ask(name, true)
        end
    end
    if not (IsInRaid and IsInRaid()) then
        for i = 1, 4 do if UnitExists("party" .. i) then try(Addon.FullName and Addon.FullName("party" .. i), UnitGUID("party" .. i)) end end
    end
    if not (IsInGuild and IsInGuild() and GetGuildRosterInfo) then return end
    local i, n = 0, tonumber(GetNumGuildMembers and GetNumGuildMembers()) or 0
    local function step()
        for _ = 1, 25 do
            i = i + 1
            if i > n then return end
            local name, _, _, _, _, _, _, _, on, _, _, _, _, _, _, _, guid = GetGuildRosterInfo(i)
            if on and not secret(on) then try(name, guid) end
        end
        C_Timer.After(0.1, step)
    end
    step()
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event, isLogin, isReload)
    if event == "PLAYER_REGEN_ENABLED" then
        if order[1] then C_Timer.After(2, flush) end
        return
    end
    if isLogin or isReload then
        if Linked.Any() then ear:Listen() end
        C_Timer.After(5, Linked.Look)
        if isLogin then C_Timer.After(25, function() whenCalm("sweep", sweep) end) end
    elseif order[1] then
        C_Timer.After(5, flush)
    end
end)
