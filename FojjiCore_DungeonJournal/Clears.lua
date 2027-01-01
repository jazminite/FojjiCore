local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

-- The guild leaderboard of dungeon clear times.
--
-- A time is only kept when the speedrun timer started the run by itself, on entering the dungeon
-- or on the first fight, ended it on the last boss, and every boss the route needs was killed
-- (or, where the dungeon has a set end boss, that boss was). Each player keeps one best time per
-- dungeon, saved in FDJ.db.clears[route][player] = { t, at, n, full, name, class, party }:
-- seconds, when, bosses killed, the recorder and the rest of the group. The route is the speedrun
-- timer's own number for the dungeon or wing.
--
-- On the guild channel, through FDJ.Comm:
--   R;<record>             a new best
--   A;<record>/<record>    all my bests; the owner's list replaces what was held for them
--   Q;<mine>;<who>=<sum>,  sent once after login: a check sum of my own bests ("-" when not
--                          sharing) and of those held for guildmates who are online
--   N;<who>=<sum>          asks one player for their bests
-- A player answers Q or N with A only when the sum held for them is not their own, so a guild
-- that is already in step sends nothing more than the Q.
-- <record> is route;seconds;when;bosses;full;class;Name:class,Name:class (full is the record's version, RECORD below)
--
-- The board was emptied once, when the run timer stopped starting over after a wipe: times from
-- before that could be far too short. Only records of the current version are kept, sent or taken
-- from anyone, so a copy of FojjiCore from before the change can't bring its old times back.
local Clears = {}
FDJ.Clears = Clears

local RECORD = 5
local KIND = "clr" .. RECORD
local MIN_TIME, MAX_TIME = 60, 6 * 3600
local PER_BOSS = 15
local MAX_PARTY = 14
local EARLIEST = 1700000000
local ASK_GAP, ANSWER_GAP = 600, 120
local SAME_RUN = 120
local ASK_LIST = 80
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID" }
local classIndex = {}
for i, class in ipairs(CLASSES) do classIndex[class] = i end

local function data()
    return Addon.SRData
end

function Clears.Ready()
    return data() ~= nil
end

-- one key per player whatever form the name comes in: WoW Forever gives addons no realm, so it is left out
local function key(name)
    if FDJ.Secret(name) or type(name) ~= "string" then return nil end
    local bare = name:gsub("%-.*$", ""):gsub("%s", ""):lower()
    return bare ~= "" and bare or nil
end
Clears.Key = key

local function clean(name)
    if FDJ.Secret(name) or type(name) ~= "string" then return nil end
    name = name:gsub("%-.*$", ""):gsub("[%c;:,/|~=]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or #name > 48 then return nil end
    return name
end

local function myKey()
    return key(FDJ.PlayerName())
end

local function whole(v)
    return type(v) == "number" and v == math.floor(v)
end

-- Each time is kept as one line of text ("seconds;when;bosses;v;class;name;Name:class,Name:class"),
-- on disk and in memory: about an eighth of the memory its table took. A line is read into a table
-- only when its time is shown or sent. Saves from before this hold tables; those are turned into
-- lines the first time the times are needed. A record that doesn't fit a line stays a table.
local PLAIN = "^[^%c;:,]*$"
local FIELDS = { t = true, at = true, n = true, full = true, v = true, name = true, class = true, party = true }
local function packRecord(rec)
    if type(rec) ~= "table" or rec.full ~= true then return nil end
    for k in pairs(rec) do if not FIELDS[k] then return nil end end
    if rec.t == nil or rec.at == nil or rec.n == nil then return nil end
    for _, v in ipairs({ rec.t, rec.at, rec.n, rec.v or 0 }) do
        if not (whole(v) and v >= 0 and v < 2 ^ 31) then return nil end
    end
    if rec.name ~= nil and not (type(rec.name) == "string" and rec.name ~= "" and rec.name:find(PLAIN)) then return nil end
    if rec.class ~= nil and not (type(rec.class) == "string" and rec.class:find("^%u+$")) then return nil end
    local party = {}
    if rec.party ~= nil then
        if type(rec.party) ~= "table" then return nil end
        local count = 0
        for _ in pairs(rec.party) do count = count + 1 end
        if count ~= #rec.party then return nil end
        for i, m in ipairs(rec.party) do
            if type(m) ~= "table" or type(m.name) ~= "string" or m.name == "" or not m.name:find(PLAIN) then return nil end
            if m.class ~= nil and not (type(m.class) == "string" and m.class:find("^%u+$")) then return nil end
            for k in pairs(m) do if k ~= "name" and k ~= "class" then return nil end end
            party[i] = m.name .. ":" .. (m.class or "")
        end
    end
    return ("%d;%d;%d;%s;%s;%s;%s%s"):format(rec.t, rec.at, rec.n, rec.v and ("%d"):format(rec.v) or "", rec.class or "",
        rec.name or "", rec.party and "" or "-", table.concat(party, ","))
end
local function unpackRecord(line)
    local t, at, n, v, class, name, party = line:match("^(%d+);(%d+);(%d+);(%d*);(%u*);([^;]*);(.*)$")
    if not t then return nil end
    local rec = { t = tonumber(t), at = tonumber(at), n = tonumber(n), full = true, v = tonumber(v),
        class = class ~= "" and class or nil, name = name ~= "" and name or nil }
    if party ~= "-" then
        rec.party = {}
        for who, c in party:gmatch("([^,:]+):(%u*)") do
            rec.party[#rec.party + 1] = { name = who, class = c ~= "" and c or nil }
        end
    end
    return rec
end
Clears.PackRecord, Clears.UnpackRecord = packRecord, unpackRecord

-- a held time as a table (a fresh one for a line: changing it doesn't change what is held)
local function read(held)
    if type(held) == "string" then return unpackRecord(held) end
    if type(held) == "table" then return held end
end
-- just its numbers: seconds, when, bosses and version, whether the record is whole
local function numbers(held)
    if type(held) == "string" then
        local t, at, n, v = held:match("^(%d+);(%d+);(%d+);(%d*);")
        return tonumber(t), tonumber(at), tonumber(n), tonumber(v), t ~= nil
    elseif type(held) == "table" then
        return held.t, held.at, held.n, held.v, held.full
    end
end

local opened
local function store()
    local db = FDJ.db
    if type(db.clears) ~= "table" then db.clears = {} end
    if db.clearsVersion ~= RECORD then
        db.clears = {}
        db.clearsVersion = RECORD
    end
    local all = db.clears
    if opened ~= all then
        opened = all
        for _, list in pairs(all) do
            if type(list) == "table" then
                for who, rec in pairs(list) do
                    if type(rec) == "table" then list[who] = packRecord(rec) or rec end
                end
            end
        end
    end
    return all
end

local function sharing()
    return FDJ:Option("clearShare") and IsInGuild and IsInGuild() and FDJ.Comm ~= nil and not FDJ.Quiet()
end

function Clears.Route(k)
    local D = data()
    local src = D and type(k) == "number" and D.raids[k]
    if src and src.expansion == "Dungeon" and not src.dynamic then return src end
end

function Clears.Required(k)
    local src, n = Clears.Route(k), 0
    for _, boss in ipairs(src and src.bosses or {}) do
        if not boss.optional then n = n + 1 end
    end
    return n
end

-- Times recorded before 4.0.73 couldn't tell a run you joined part way from a whole one. Those are
-- kept only when their clock saw enough of the bosses: the ones the last boss needs, where it needs
-- some, otherwise half of the main bosses (three on the full-clear routes).
local GATES = {
    [289] = { "Instructor Malicia", "Doctor Theolen Krastinov", "Lorekeeper Polkelt", "The Ravenian",
        "Lord Alexei Barov", "Lady Illucia Barov" },
    [-32902] = { "Baroness Anastari", "Nerub'enkan", "Maleki the Pallid", "Ramstein the Gorger" },
    [-22902] = { "Pyroguard Emberseer", "Warchief Rend Blackhand" },
}
function Clears.MinKills(k)
    local need = Clears.Required(k)
    if GATES[k] then return math.min(need, #GATES[k] + 1) end
    local src = Clears.Route(k)
    if src and src.name and src.name:find("full clear", 1, true) then return math.min(need, 3) end
    return math.ceil(need / 2)
end
local function trustedRun(k, v, n)
    return v == RECORD
end
local function trusted(k, rec)
    return trustedRun(k, rec.v, rec.n)
end
Clears.Gates = GATES

-- the timer's routes for a journal dungeon: one as a rule, two where the timer splits it (Stratholme)
function Clears.RoutesFor(d)
    local D, list = data(), {}
    if not D or not d then return list end
    local wings = #(FDJ.ByInstance[d.instance] or {}) > 1
    local names = {}
    for _, boss in ipairs(d.bosses) do names[D.Norm(boss.n)] = true end
    for _, k in ipairs(D.order) do
        local src = Clears.Route(k)
        if src and D.PhysicalKey(k) == d.instance then
            local last
            for _, boss in ipairs(src.bosses) do if boss.id == src.final then last = boss end end
            if not wings or (last and names[D.Norm(last.name)]) then list[#list + 1] = { key = k, name = src.name } end
        end
    end
    return list
end

local function valid(k, t, at, n)
    local src = Clears.Route(k)
    if not src or not (whole(t) and whole(at) and whole(n)) then return false end
    if n < 1 or n > #src.bosses then return false end
    if t < math.max(MIN_TIME, PER_BOSS * n) or t > MAX_TIME then return false end
    return at >= EARLIEST and at <= time() + 86400
end

local function encode(k, rec)
    local party = {}
    for i, m in ipairs(rec.party or {}) do party[i] = m.name .. ":" .. (classIndex[m.class] or 0) end
    return ("%d;%d;%d;%d;%d;%d;%s"):format(k, rec.t, rec.at, rec.n, rec.full and rec.v == RECORD and RECORD or 0, classIndex[rec.class] or 0, table.concat(party, ","))
end

local function decode(text, sender)
    local k, t, at, n, full, class, party = text:match("^(%-?%d+);(%d+);(%d+);(%d+);(%d);(%d+);(.*)$")
    k, t, at, n = tonumber(k), tonumber(t), tonumber(at), tonumber(n)
    if not k or tonumber(full) ~= RECORD or not valid(k, t, at, n) then return nil end
    local rec = { t = t, at = at, n = n, full = true, v = tonumber(full), name = clean(sender), class = CLASSES[tonumber(class)], party = {} }
    if not rec.name or not trusted(k, rec) then return nil end
    local seen = { [key(sender)] = true }
    for name, c in party:gmatch("([^,:]+):(%d+)") do
        name = clean(name)
        local who = key(name)
        if who and not seen[who] and #rec.party < MAX_PARTY then
            seen[who] = true
            rec.party[#rec.party + 1] = { name = name, class = CLASSES[tonumber(c)] }
        end
    end
    return k, rec
end

-- a check sum of the bests held for one player, the same on every client that holds the same times
local function sum(who)
    local total, count = 0, 0
    for k, list in pairs(store()) do
        local t, at = numbers(list[who])
        if t and at then
            total = (total + t * 31 + (k % 9973) * 7 + at % 9973) % 1048573
            count = count + 1
        end
    end
    return count > 0 and ("%x"):format(total) or nil
end

-- who is in the guild and whether they are online, or nil while the game hides the roster
local function roster()
    if not (IsInGuild and IsInGuild()) or not GetNumGuildMembers or not GetGuildRosterInfo then return nil end
    local total = GetNumGuildMembers()
    if FDJ.Secret(total) or type(total) ~= "number" then return nil end
    local list = {}
    for i = 1, total do
        local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
        if FDJ.Secret(name) or FDJ.Secret(online) then return nil end
        local who = key(name)
        if who then list[who] = online and true or false end
    end
    return next(list) and list or nil
end

function Clears.Best(k, who)
    local list = store()[k]
    return list and read(list[who or myKey() or ""])
end

-- the board for one route, best first. A run recorded by several of its players is listed once, at the
-- longest of their times: a clock that started late (someone who joined part way) only runs short.
local function sameRun(a, b)
    if math.abs(a.rec.at - b.rec.at) > SAME_RUN then return false end
    local shared, size = 0, math.min(#a.members, #b.members)
    for _, x in ipairs(a.members) do
        for _, y in ipairs(b.members) do if x == y then shared = shared + 1 break end end
    end
    return shared >= math.min(3, size)
end
function Clears.Rows(k)
    local rows, me = {}, myKey()
    local guild = roster()
    local inGuild = IsInGuild and IsInGuild()
    for who, held in pairs(store()[k] or {}) do
        local rec = read(held)
        if rec and rec.full and trusted(k, rec) and (who == me or (inGuild and (not guild or guild[who] ~= nil))) then
            local members = { who }
            for _, m in ipairs(rec.party or {}) do members[#members + 1] = key(m.name) or "?" end
            table.sort(members)
            rows[#rows + 1] = { who = who, rec = rec, me = who == me, members = members, group = table.concat(members, ",") }
        end
    end
    local function faster(a, b)
        if a.rec.t ~= b.rec.t then return a.rec.t < b.rec.t end
        if a.rec.at ~= b.rec.at then return a.rec.at < b.rec.at end
        return a.who < b.who
    end
    -- longest first, so each run keeps its longest clock
    table.sort(rows, function(a, b) return faster(b, a) end)
    local kept = {}
    for _, row in ipairs(rows) do
        local twin
        for _, other in ipairs(kept) do
            if sameRun(other, row) then twin = other break end
        end
        if twin then
            twin.me = twin.me or row.me
        else
            kept[#kept + 1] = row
        end
    end
    table.sort(kept, faster)
    return kept
end

local shareEpoch = 0
FDJ:On("FDJ_OPTION", function(option, value)
    if option == "clearShare" and not value then shareEpoch = shareEpoch + 1 end
end)

local function permission(personal)
    local epoch, guild = shareEpoch, GetGuildInfo and GetGuildInfo("player")
    if FDJ.Secret(guild) or type(guild) ~= "string" or guild == "" then return end
    return function()
        if personal and (epoch ~= shareEpoch or not sharing()) then return false end
        local current = GetGuildInfo("player")
        return not FDJ.Secret(current) and current == guild
    end
end

local function send(text, valid)
    if valid then FDJ.Comm.Send(KIND, text, "GUILD", nil, valid) end
end

local owed
function Clears.Share(k)
    if FDJ.Quiet() then owed = true return end
    local rec = Clears.Best(k)
    if rec and sharing() then send("R;" .. encode(k, rec), permission(true)) end
end

local lastAnswer
-- spread: nobody asked for us by name, so many may be answering; take longer over it
local function answer(spread)
    local me = myKey()
    if not me or not sharing() then return end
    if lastAnswer and GetTime() - lastAnswer < ANSWER_GAP then return end
    local allowed = permission(true)
    if not allowed then return end
    lastAnswer = GetTime()
    C_Timer.After(2 + math.random() * (spread and 58 or 8), function()
        if not allowed() then return end
        local bits = {}
        for k, list in pairs(store()) do
            local rec = read(list[me])
            if rec then bits[#bits + 1] = encode(k, rec) end
        end
        if #bits > 0 then send("A;" .. table.concat(bits, "/"), allowed) end
    end)
end

-- times from people no longer in the guild go, and each dungeon keeps only its fastest
local KEEP = 100
local function prune(members)
    local me = myKey()
    if not members or not me then return end
    -- with offline members hidden the roster only lists who's online
    if GetGuildRosterShowOffline and not GetGuildRosterShowOffline() then return end
    local count = 0
    for _ in pairs(members) do count = count + 1 end
    -- a roster that's still loading would drop everyone
    if count < 2 then return end
    for _, list in pairs(store()) do
        local times = {}
        for who, held in pairs(list) do
            local t = numbers(held)
            if who ~= me and members[who] == nil then list[who] = nil
            elseif type(t) == "number" then times[#times + 1] = { who, t } end
        end
        if #times > KEEP then
            table.sort(times, function(a, b) return a[2] < b[2] end)
            for i = KEEP + 1, #times do if times[i][1] ~= me then list[times[i][1]] = nil end end
        end
    end
end
Clears.Prune = prune

function Clears.Ask(force)
    if not (IsInGuild and IsInGuild()) or not FDJ.Comm then return end
    if FDJ.Quiet() then owed = true return end
    local me = myKey()
    if not me or not FDJ.char or (force ~= true and time() - (FDJ.char.clearsAsked or 0) < ASK_GAP) then return end
    FDJ.char.clearsAsked = time()
    local online, held, bits = roster(), {}, {}
    prune(online)
    for _, list in pairs(store()) do
        for who in pairs(list) do held[who] = true end
    end
    for who in pairs(held) do
        if who ~= me and online and online[who] then bits[#bits + 1] = who .. "=" .. sum(who) end
    end
    -- a big guild is checked a different part at a time
    while #bits > ASK_LIST do table.remove(bits, math.random(#bits)) end
    local personal = FDJ:Option("clearShare")
    send(("Q;%s;%s"):format(personal and (sum(me) or "0") or "-", table.concat(bits, ",")), permission(personal))
end

local function accept(k, who, rec)
    local s = store()
    s[k] = s[k] or {}
    s[k][who] = packRecord(rec) or rec
end

local wanted = {}
local function hear(payload, sender)
    local me, from = myKey(), key(sender)
    if not me or not from or from == me or #payload > 8000 then return end
    local kind, body = payload:match("^(%u);(.*)$")
    if kind == "R" then
        local k, rec = decode(body, sender)
        if not k then return end
        local old = Clears.Best(k, from)
        if old and old.full and trusted(k, old) and valid(k, old.t, old.at, old.n) and old.t <= rec.t then return end
        accept(k, from, rec)
        FDJ:Emit("FDJ_CLEARS")
    elseif kind == "A" then
        local records = {}
        for part in (body .. "/"):gmatch("(.-)/") do
            local k, rec = decode(part, sender)
            if not k or records[k] then return end
            records[k] = rec
        end
        for k, rec in pairs(records) do accept(k, from, rec) end
        for k, list in pairs(store()) do
            if not records[k] then list[from] = nil end
        end
        FDJ:Emit("FDJ_CLEARS")
    elseif kind == "Q" then
        local theirs, rest = body:match("^([%x%-]+);(.*)$")
        if not theirs then return end
        local mine, listed, count = sum(me), nil, 0
        for who, value in rest:gmatch("([^,=]+)=(%x+)") do
            count = count + 1
            if who == me then listed = value end
        end
        -- left off a full list says nothing about what they hold for us: our turn comes another time
        if mine and listed ~= mine and (listed or count < ASK_LIST) then answer(not listed) end
        -- their own bests have changed since they were last heard: ask, unless someone else does first
        if theirs ~= "-" and theirs ~= (sum(from) or "0") and not wanted[from] then
            local allowed = permission(false)
            wanted[from] = true
            C_Timer.After(3 + math.random() * 9, function()
                if not wanted[from] then return end
                wanted[from] = nil
                if theirs ~= (sum(from) or "0") then send(("N;%s=%s"):format(from, sum(from) or "0"), allowed) end
            end)
        end
    elseif kind == "N" then
        local who, value = body:match("^([^,=]+)=(%x+)$")
        if not who then return end
        if who == me then
            if sum(me) and value ~= sum(me) then answer() end
        else
            wanted[who] = nil
        end
    end
end

FDJ:On("GROUP_ROSTER_UPDATE", function()
    if not owed or FDJ.Quiet() then return end
    owed = nil
    C_Timer.After(5 + math.random() * 55, function() Clears.Ask(true) end)
end)

FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if kind ~= KIND or channel ~= "GUILD" or type(payload) ~= "string" or type(who) ~= "string" then return end
    if not Clears.Ready() or not (IsInGuild and IsInGuild()) then return end
    hear(payload, who)
end)

local function member(unit)
    local name = clean(Addon.FullName and Addon.FullName(unit) or UnitName(unit))
    if not name then return nil end
    local _, class = UnitClass(unit)
    return { name = name, class = not FDJ.Secret(class) and classIndex[class] and class or nil }
end

-- the rest of the group, and whether the game hid any of their names
local function group()
    local list, hidden = {}, false
    local raid = IsInRaid()
    for i = 1, raid and GetNumGroupMembers() or 4 do
        local unit = (raid and "raid" or "party") .. i
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then
            local m = member(unit)
            if not m then hidden = true elseif #list < MAX_PARTY then list[#list + 1] = m end
        end
    end
    return list, hidden
end

local function finished(k, elapsed)
    local SR = FojjiCore and FojjiCore.Speedrun
    local run, route = SR and SR.run, SR and SR.route
    local me = myKey()
    if not me or not run or not route or run.demo or run.key ~= k or type(elapsed) ~= "number" then return end
    -- a run started by hand, by the raid leader or on a boss pull has no fixed starting line
    if run.mode ~= "combat" and run.mode ~= "instance" then return end
    local n, need = 0, 0
    for _, boss in ipairs(route.bosses) do
        if not boss.optional and not boss.extra then
            need = need + 1
            if run.splits[boss.id] then n = n + 1 end
        end
    end
    -- complete: every boss the route needs, or the last boss
    local ended = route.endEarly and route.final and run.splits[route.final]
    if n < need and not ended then return end
    -- a run joined part way, or one whose clock started after others in the group had begun
    if run.late then return end
    local t, at = math.floor(elapsed), time()
    if not valid(k, t, at, n) then return end
    local old = Clears.Best(k, me)
    if old and old.t <= t then return end
    local _, class = UnitClass("player")
    local rec = { t = t, at = at, n = n, full = true, v = RECORD, name = clean(FDJ.PlayerName()) or me, class = class, party = {} }
    accept(k, me, rec)
    -- names can be hidden while the fight winds down: look again shortly before sending
    local function fill(tries)
        local list, hidden = group()
        if hidden and tries < 5 then
            C_Timer.After(2, function() fill(tries + 1) end)
            return
        end
        rec.party = list
        -- still the best held: a faster run, or a guild sync, may have replaced it while the names were hidden
        local held = Clears.Best(k, me)
        local mine = held and held.t == rec.t and held.at == rec.at
        if mine then accept(k, me, rec) end
        FDJ:Emit("FDJ_CLEARS")
        if not mine then return end
        Clears.Share(k)
        -- where it puts you on the guild's board
        local rank
        for i, row in ipairs(Clears.Rows(k)) do if row.me then rank = i break end end
        local src = Clears.Route(k)
        local clock = FDJ.ClearBoard and FDJ.ClearBoard.Clock
        if rank and src and clock and IsInGuild and IsInGuild() then
            FDJ.Print(Addon.Tr("New best for %s: %s, #%d on the guild leaderboard."):format(src.name or "?", clock(t), rank))
        end
    end
    fill(0)
end

local function dropPartial()
    for k, list in pairs(store()) do
        local gone = {}
        for who, held in pairs(list) do
            local _, _, n, v, full = numbers(held)
            if not full or type(n) ~= "number" or not trustedRun(k, v, n) then gone[#gone + 1] = who end
        end
        for _, who in ipairs(gone) do list[who] = nil end
    end
end
Clears.DropPartial = dropPartial

-- A run joined part way doesn't count. Two ways to tell:
--   * the group: when your clock starts, anyone else in the same dungeon running FojjiCore says when
--     their clock started and when it saw its first kill. A kill from before your clock began means
--     you came in part way. Only players in the same copy are compared, once both copies are known.
--   * the bosses: in the first minutes of a run, a dead boss your clock never saw die.
local LATE_PREFIX = "FojjiClr2"
local LATE_LOOK = 300
local function srRun()
    local SR = FojjiCore and FojjiCore.Speedrun
    local run = SR and SR.run
    if not run or run.demo or SR.state ~= "running" then return nil end
    return run, SR
end
local function hereID()
    local _, kind, _, _, _, _, _, id = GetInstanceInfo()
    if (kind == "party" or kind == "raid") and type(id) == "number" and not (issecretvalue and issecretvalue(id)) then return id end
end
local function copyOf(run)
    local only
    for copy in pairs(run.copies or {}) do
        if only then return nil end
        only = copy
    end
    return only
end
local function firstKill(run)
    local first
    for _, at in pairs(run.splits or {}) do
        if type(at) == "number" and (not first or at < first) then first = at end
    end
    return first and math.floor(run.startEpoch + first) or 0
end
local function groupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end
local function groupSend(text)
    if FDJ.Quiet() then return end
    local channel = groupChannel()
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if channel and send then pcall(send, LATE_PREFIX, text, channel) end
end
function Clears.MarkLate(why)
    local run = srRun()
    if run and not run.late then
        run.late = why or true
        local SR = FojjiCore.Speedrun
        if SR.Persist then SR:Persist() end
    end
end
-- someone else's clock: late if it saw a kill before ours began
function Clears.HearPeer(inst, start, first, copy)
    local run = srRun()
    if not run or run.late or inst ~= hereID() then return end
    local D = data()
    if D and D.PhysicalKey and D.PhysicalKey(run.key) ~= inst then return end
    local mine = copyOf(run)
    if mine and copy and copy ~= "0" and tostring(mine) ~= copy then return end
    if first and first > 0 and first < (run.startEpoch or 0) - 5 then Clears.MarkLate("group") end
end
local lateFrame = CreateFrame("Frame")
local function answer()
    local run = srRun()
    local inst = hereID()
    if not run or not inst then return end
    groupSend(("A;%d;%d;%d;%s"):format(inst, run.startEpoch or 0, firstKill(run), tostring(copyOf(run) or 0)))
end
local function ask()
    local inst = srRun() and hereID()
    if inst then groupSend("Q;" .. inst) end
end
-- a dead boss in the first minutes that this clock never saw die
local function bossLooked(unit)
    local run, SR = srRun()
    if not run or run.late or time() - (run.startEpoch or 0) > LATE_LOOK then return end
    local dead = UnitIsDead and UnitIsDead(unit)
    if (issecretvalue and issecretvalue(dead)) or not dead then return end
    local guid = UnitGUID(unit)
    if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return end
    local npc = tonumber((select(6, strsplit("-", guid))))
    local boss = npc and FDJ.NpcBoss[npc]
    local D, route = data(), SR.route
    if not (boss and D and D.Norm and route) then return end
    local want = D.Norm(boss.n)
    for _, b in ipairs(route.bosses or {}) do
        if D.Norm(b.name) == want then
            if not run.splits[b.id] then Clears.MarkLate("corpse") end
            return
        end
    end
end
local LOOK_EVENTS = { "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }
local function watchBosses(on)
    for _, ev in ipairs(LOOK_EVENTS) do
        if on then pcall(lateFrame.RegisterEvent, lateFrame, ev) else lateFrame:UnregisterEvent(ev) end
    end
    if on then C_Timer.After(LATE_LOOK + 5, function() watchBosses(false) end) end
end
lateFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_ADDON" then
        if FDJ.Quiet() then return end
        local prefix, text, _, sender = ...
        if issecretvalue and (issecretvalue(prefix) or issecretvalue(text) or issecretvalue(sender)) then return end
        if prefix ~= LATE_PREFIX or type(text) ~= "string" or #text > 80 then return end
        if key(sender) == myKey() then return end
        local kind, rest = text:match("^(%u);(.*)$")
        if kind == "Q" and tonumber(rest) == hereID() then
            C_Timer.After(math.random() * 2, answer)
        elseif kind == "A" then
            local inst, start, first, copy = rest:match("^(%d+);(%d+);(%d+);(%d+)$")
            if inst then Clears.HearPeer(tonumber(inst), tonumber(start), tonumber(first), copy) end
        end
        return
    end
    local unit = event == "PLAYER_TARGET_CHANGED" and "target" or event == "UPDATE_MOUSEOVER_UNIT" and "mouseover" or ...
    if type(unit) == "string" then bossLooked(unit) end
end)
lateFrame:RegisterEvent("CHAT_MSG_ADDON")
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(LATE_PREFIX) end
Clears._lateLook, Clears._lateAsk = bossLooked, ask
local function started()
    local run = srRun()
    if not run or (run.mode ~= "combat" and run.mode ~= "instance") then return end
    watchBosses(true)
    -- now, and again once the copy is known and everyone has loaded in
    C_Timer.After(3, ask)
    C_Timer.After(25, ask)
end

FDJ:On("PLAYER_LOGIN", function()
    dropPartial()
    local SR = FojjiCore and FojjiCore.Speedrun
    if not (SR and SR.Subscribe and Clears.Ready()) then return end
    SR:Subscribe(function(event, k, elapsed)
        if event == "FOJJI_CORE_SPEEDRUN_FINISH" then finished(k, elapsed)
        elseif event == "FOJJI_CORE_SPEEDRUN_START" then started() end
    end)
    C_Timer.After(20 + math.random() * 20, Clears.Ask)
end)
