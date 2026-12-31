local Addon = FojjiCoreNS
local RN = Addon and Addon.RaidNote
if not RN then return end

local fold, nameKey = RN.Fold, RN.NameKey
local floor, min, max = math.floor, math.min, math.max
local STATE = RN.STATE
local RUN, HOT, UP = STATE.RUN, STATE.HOT, STATE.UP

local DEFAULTS = {
    on = true, timers = true, acceptAll = false, show = "group", combat = "always", locked = true, personalAt = "below",
    size = 13, outline = false, back = 0.55, w = 300, h = 200, pw = 240, ph = 90,
    hidePassed = false, onlyMine = false, glow = "note", flash = true, say = true, keep = false, role = "auto",
}
RN.DEFAULTS = DEFAULTS

local function readable(v) if issecretvalue and issecretvalue(v) then return nil end return v end
RN.Readable = readable

local store
local function db()
    if store and FojjiCoreDB and FojjiCoreDB.raidNote == store then return store end
    if not FojjiCoreDB then _G.FojjiCoreDB = {} end
    local d = FojjiCoreDB.raidNote
    if type(d) ~= "table" then d = {} FojjiCoreDB.raidNote = d end
    for k, v in pairs(DEFAULTS) do if type(d[k]) ~= type(v) then d[k] = v end end
    for _, k in ipairs({ "main", "drafts", "history", "work", "phases" }) do if type(d[k]) ~= "table" then d[k] = {} end end
    if type(d.personal) ~= "string" then d.personal = "" end
    if type(d.main.text) ~= "string" then d.main.text = "" end
    store = d
    return d
end
RN.DB = db

local listeners = {}
function RN.OnChange(fn)
    if type(fn) == "function" then listeners[#listeners + 1] = fn end
end
local function fire(what)
    for i = 1, #listeners do
        local ok, err = pcall(listeners[i], what)
        if not ok and Addon.Report then Addon.Report(err) end
    end
end
RN.Fire = fire

function RN.Say(text)
    if Addon.Print then Addon.Print(text) else print(text) end
end

local function auras(event, ...)
    local api = Addon.AuraAPI
    if api and api.ScanEvents then pcall(api.ScanEvents, event, ...) end
end

function RN.Text() return db().main.text end
function RN.Personal() return db().personal end

local hashed, hash
function RN.Hash()
    local text = db().main.text
    if text ~= hashed then hashed, hash = text, RN.Checksum(text) end
    return hash
end

function RN.LiveHash() return RN.Live() and RN.Hash() or "0" end

function RN.InGroup() return (IsInGroup and IsInGroup()) or (IsInRaid and IsInRaid()) or false end
function RN.InRaid() return IsInRaid and IsInRaid() or false end
function RN.CanLead()
    if UnitIsGroupLeader and readable(UnitIsGroupLeader("player")) then return true end
    return UnitIsGroupAssistant and readable(UnitIsGroupAssistant("player")) and true or false
end
function RN.MyName() return (Addon.FullName and Addon.FullName("player")) or readable(UnitName("player")) or "" end

local function whole(unit, listed)
    local a = Addon.FullName and Addon.FullName(unit) or readable(UnitName(unit))
    local b = readable(listed)
    b = type(b) == "string" and b:gsub("%-.*$", "") or nil
    if type(a) == "string" then a = a:gsub("%-.*$", "") end
    if a and b then return #b > #a and b or a end
    return a or b
end

local function hexOf(class)
    local set = type(CUSTOM_CLASS_COLORS) == "table" and CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = class and type(set) == "table" and set[class]
    if type(c) ~= "table" or type(c.r) ~= "number" then return nil end
    return ("%02x%02x%02x"):format(floor(c.r * 255 + 0.5), floor(c.g * 255 + 0.5), floor(c.b * 255 + 0.5))
end
RN.ClassHex = hexOf

local function member(name, class, group, rank, role, online)
    local key = nameKey(name)
    if not key then return nil end
    return { name = name, key = key, first = nameKey(name:match("^%S+")), class = class, hex = hexOf(class), group = group or 1, rank = rank or 0,
        tank = role == "MAINTANK" or nil, online = online ~= false }
end

local group = { members = {}, sign = "" }
RN.Group = group
local groupDirty = true

local function indexNames(members)
    local names, firsts, classes = {}, {}, {}
    local function add(text, m)
        local head = text:match("^[%w\128-\255]+")
        if not head then return end
        local set = names[head]
        if not set then set = {} names[head] = set end
        set[#set + 1] = { text = text, member = m }
    end
    for _, m in ipairs(members) do
        firsts[m.first] = (firsts[m.first] or 0) + 1
        if m.class then classes[m.class] = true end
    end
    for _, m in ipairs(members) do
        local low = fold(m.name)
        add(low, m)
        if m.key ~= low then add(m.key, m) end
        if m.first ~= m.key and firsts[m.first] == 1 then add(fold(m.name:match("^%S+")), m) end
    end
    for _, set in pairs(names) do table.sort(set, function(a, b) return #a.text > #b.text end) end
    return names, firsts, classes
end
RN.IndexNames = indexNames

function RN.ReadGroup()
    groupDirty = false
    local members, me = {}, nil
    local myName = RN.MyName()
    local _, myClass = UnitClass("player")
    myClass = readable(myClass)
    if RN.InRaid() then
        local top = 8
        local _, kind, _, _, size = GetInstanceInfo()
        if readable(kind) == "raid" and type(size) == "number" and size > 0 then top = math.ceil(size / 5) end
        for i = 1, GetNumGroupMembers() do
            local listed, rank, sub, _, _, class, _, online, _, role = GetRaidRosterInfo(i)
            local m = member(whole("raid" .. i, listed), readable(class), readable(sub), readable(rank), readable(role), readable(online))
            if m then
                members[#members + 1] = m
                m.out = m.group > top or nil
                if not me and (readable(UnitIsUnit("raid" .. i, "player")) or m.key == nameKey(myName)) then me = m end
            end
        end
    elseif RN.InGroup() then
        for i = 0, GetNumSubgroupMembers() do
            local unit = i == 0 and "player" or "party" .. i
            local _, class = UnitClass(unit)
            local rank = UnitIsGroupLeader and readable(UnitIsGroupLeader(unit)) and 2 or 0
            local m = member(whole(unit), readable(class), 1, rank, nil, readable(UnitIsConnected and UnitIsConnected(unit)))
            if m then
                members[#members + 1] = m
                if i == 0 then me = m end
            end
        end
    end
    if not me then
        me = member(myName, myClass, 1)
        members[#members + 1] = me
    end
    local parts = {}
    for i, m in ipairs(members) do parts[i] = m.key .. (m.class or "") .. m.group .. m.rank .. (m.tank and "t" or "") .. (m.online and "" or "x") .. (m.out and "o" or "") end
    table.sort(parts)
    local sign = table.concat(parts, " ")
    if sign == group.sign then return false end
    group.members, group.me, group.sign = members, me, sign
    group.names, group.firsts = indexNames(members)
    group.classes = {}
    for _, m in ipairs(members) do if m.class and not m.out then group.classes[m.class] = true end end
    return true
end

function RN.FreshGroup()
    if groupDirty and not (RN.Fight() and not RN.Fight().test) then RN.ReadGroup() end
end

function RN.RankOf(sender)
    local key = nameKey(readable(sender))
    if not key then return nil end
    local raid = RN.InRaid()
    if not raid and not RN.InGroup() then return nil end
    local hit, count, firstRank = nil, 0, nil
    for i = raid and 1 or 0, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
        local unit, listed, rank
        if raid then
            unit = "raid" .. i
            listed, rank = GetRaidRosterInfo(i)
        else
            unit = i == 0 and "player" or "party" .. i
            rank = UnitIsGroupLeader and readable(UnitIsGroupLeader(unit)) and 2 or 0
        end
        local name = whole(unit, listed)
        rank = tonumber(readable(rank)) or 0
        if name then
            if nameKey(name) == key then hit = rank break end
            if nameKey(name:match("^%S+")) == key then count, firstRank = count + 1, rank end
        end
    end
    if hit then return hit end
    if count == 1 then return firstRank end
end

local ROLE = { protection = "t", guardian = "t", discipline = "h", holy = "h", restoration = "h", mistweaver = "h", preservation = "h" }
function RN.RolesFor(spec, tank)
    if type(spec) ~= "table" or spec.guess or type(spec.key) ~= "string" then return nil end
    local roles = {}
    if spec.key:find("^feral") then roles.t, roles.d = true, true
    else roles[ROLE[spec.key] or "d"] = true end
    if tank then roles.t = true end
    return roles
end
local function myRoles()
    local pick = db().role
    if pick == "tank" then return { t = true } elseif pick == "healer" then return { h = true } elseif pick == "damage" then return { d = true } end
    local spec = FojjiCore.GetCachedSpec and FojjiCore.GetCachedSpec()
    return RN.RolesFor(spec, group.me and group.me.tank)
end

local place = {}
local function readPlace()
    local name, kind, _, _, _, _, _, id = GetInstanceInfo()
    name, kind, id = readable(name), readable(kind), readable(id)
    place.kind = kind
    place.zone = type(name) == "string" and fold(name) or nil
    place.zoneID = id and tostring(id) or nil
end

local race
local function readRace()
    local name, file = UnitRace("player")
    name, file = readable(name), readable(file)
    race = { type(file) == "string" and fold(file) or nil, type(name) == "string" and fold(name):gsub("%s", "") or nil }
end

local fight
function RN.Fight() return fight end

function RN.Context()
    if not group.me or (groupDirty and not (fight and not fight.test)) then RN.ReadGroup() end
    if not race then readRace() end
    if not place.kind then readPlace() end
    local d = db()
    return { me = group.me, names = group.names, firsts = group.firsts, classes = group.classes, roles = myRoles(), race = race[1], raceName = race[2],
        zone = place.zone, zoneID = place.zoneID, fight = fight, preview = not d.timers or nil, alone = not RN.InGroup() or nil }
end

local docs = {}
local views = {}
RN.Views = views
RN.Panes = {}
local waLines = {}
local opt = {}

function RN.Live()
    local d = db()
    return d.main.text ~= "" and not (d.main.old and d.show ~= "always")
end

local function parse()
    local d = db()
    local where = d.personalAt
    docs.main = RN.Parse((where == "only" or not RN.Live()) and "" or d.main.text, d.personal, where == "window")
    docs.personal = where == "window" and RN.Parse(d.personal) or nil
end
function RN.Doc() if not docs.main then parse() end return docs.main end
local function anyDoc(key)
    return (docs.main and docs.main[key]) or (docs.personal and docs.personal[key]) or false
end

function RN.Options()
    local d = db()
    opt.onlyMine, opt.onlyMyNames, opt.glowMine = d.onlyMine, true, d.glow == "mine"
    return opt
end

function RN.Active()
    local d = db()
    return d.on and (not RN.other or d.anyway) or false
end

local inCombat = false
function RN.Wanted(view)
    if not RN.Active() or not view or #view.lines == 0 then return false end
    if RN.editing then return true end
    local d = db()
    if d.combat == "out" and inCombat then return false end
    if d.combat == "in" and not inCombat then return false end
    local show = d.show
    if show == "always" then return true end
    if show == "mine" and not view.forMe then return false end
    if d.main.mineOnly then return true end
    if show == "raid" then return RN.InRaid() or place.kind == "raid" end
    return RN.InGroup()
end

local armed
local tick
local function fired()
    if armed and GetTime() < armed - 0.0005 then return end
    armed = nil
    tick()
end
local function arm(delay)
    local at = GetTime() + delay
    if armed and armed <= at + 0.001 and armed > GetTime() then return end
    armed = at
    C_Timer.After(delay, fired)
end

local said = {}
local WA = { 20, 15, 10, 5, 4, 3, 2, 1, 0 }
local function tell(line, left)
    local now = max(0, math.ceil(left - 0.0005))
    local last = line.said or now + 1
    if now >= last then return end
    line.said, said[line.timer] = now, now
    for i = 1, #WA do
        local v = WA[i]
        if v < last and v >= now and v - now <= 1 then
            local text = v <= 10 and line.hot or line.right
            for _, name in ipairs(line.timer.wa) do
                auras("MRT_NOTE_TIME_EVENT", name, v, text)
                auras("EXRT_NOTE_TIME_EVENT", name, v, text)
            end
        end
    end
end

tick = function()
    if not fight then return end
    local now, wait = GetTime(), nil
    RN.ticks = (RN.ticks or 0) + 1
    for i = 1, #waLines do
        local line = waLines[i]
        if not line.done then
            local state, _, left = RN.TimerState(line.timer, fight, now)
            if left then
                tell(line, max(0, left))
                if state == UP then line.done = true
                else
                    local step = left - floor(left) + 0.004
                    if not wait or step < wait then wait = step end
                end
            end
        end
    end
    for i = 1, #RN.Panes do
        local pane = RN.Panes[i]
        local timers = pane.view and pane.view.timers
        if timers and pane:IsVisible() then
            local changed, glow = false, false
            for j = 1, #timers do
                local line = timers[j]
                if line.state ~= UP then
                    local state, sec, left = RN.TimerState(line.timer, fight, now)
                    if state ~= line.state or sec ~= line.sec then
                        if state ~= line.state then line.moved = true end
                        line.state, line.sec, line.fresh = state, sec, true
                        changed = true
                    end
                    if left and state ~= UP then
                        if line.glow and left <= 5 then glow = true end
                        local step = left - floor(left) + 0.004
                        if not wait or step < wait then wait = step end
                    end
                end
            end
            if changed then pane:Refresh() end
            pane:Glow(glow and db().glow ~= "off")
        end
    end
    if wait then arm(max(0.05, wait)) end
end

local function run()
    if not fight then return end
    if armed and armed > GetTime() + 0.05 then armed = nil end
    tick()
end
RN.Run = run

function RN.Prime(view)
    local now = GetTime()
    for _, line in ipairs(view.timers or {}) do
        line.state, line.sec = RN.TimerState(line.timer, fight, now)
    end
    return view
end

function RN.Build()
    if not RN.Active() then
        views.main, views.personal = nil, nil
        for i = #waLines, 1, -1 do waLines[i] = nil end
        if RN.ShowWindows then RN.ShowWindows() end
        return
    end
    if not docs.main then parse() end
    local ctx = RN.Context()
    local o = RN.Options()
    local d = db()
    local showsMain = RN.Live() and d.personalAt ~= "only" or (d.personal ~= "" and d.personalAt ~= "window")
    views.main = showsMain and RN.Prime(RN.Layout(docs.main, ctx, o)) or nil
    views.personal = docs.personal and d.personal ~= "" and RN.Prime(RN.Layout(docs.personal, ctx, o)) or nil
    for i = #waLines, 1, -1 do waLines[i] = nil end
    if not RN.other then
        for _, view in pairs(views) do
            for _, line in ipairs(view.timers or {}) do
                if line.timer.wa then
                    line.said = said[line.timer]
                    waLines[#waLines + 1] = line
                    if not fight then said[line.timer] = nil end
                end
            end
        end
    end
    if RN.ShowWindows then RN.ShowWindows() end
    fire("view")
    run()
end

local soon
local function later()
    soon = false
    RN.Build()
end
function RN.BuildSoon(delay)
    if soon then return end
    soon = true
    C_Timer.After(delay or 0, later)
end

function RN.Set(key, value)
    db()[key] = value
    if key == "personalAt" or key == "show" then docs.main = nil end
    if key == "timers" and not value and fight then RN.EndFight() end
    if key == "on" or key == "anyway" or key == "combat" or key == "timers" then RN.Events() end
    RN.Build()
    fire("settings")
end

local mirror
local function changed(what)
    docs.main = nil
    if mirror then mirror() end
    RN.Build()
    if what ~= "quiet" and not RN.other then
        auras("MRT_NOTE_UPDATE")
        auras("EXRT_NOTE_UPDATE")
    end
    auras("FOJJI_RAID_NOTE", RN.Hash())
    fire(what == "personal" and "personal" or "note")
end

local KEEP = 10
local history
function RN.History()
    if not history then
        history = {}
        for i, e in ipairs(db().history) do history[i] = e end
    end
    return history
end
local function remember(m)
    if not m or m.text == "" then return end
    local list = RN.History()
    for i = #list, 1, -1 do if list[i].text == m.text then table.remove(list, i) end end
    table.insert(list, 1, { text = m.text, name = m.name, boss = m.boss, bossName = m.bossName, raid = m.raid, by = m.by, at = m.at })
    while #list > KEEP do list[#list] = nil end
    local saved = {}
    for i = 1, min(5, #list) do saved[i] = list[i] end
    db().history = saved
end

function RN.SetMain(text, info)
    info = info or {}
    text = RN.Clean(text, RN.MAX_READ)
    local d = db()
    local same = d.main.text == text
    if not same and not info.restore then remember(d.main) end
    d.main = { text = text, name = info.name, boss = info.boss, bossName = info.bossName, raid = info.raid, by = info.by, at = info.at or GetServerTime(),
        sent = info.sent or nil, mine = info.mine or nil, mineOnly = info.mineOnly or nil, partial = info.partial or nil, unsent = info.unsent or nil }
    changed("note")
    return not same
end

function RN.Restore(i)
    local e = RN.History()[i]
    if not e then return end
    RN.SetMain(e.text, { restore = true, name = e.name, boss = e.boss, bossName = e.bossName, raid = e.raid, by = e.by, at = e.at, mineOnly = true })
end

function RN.SetPersonal(text)
    text = RN.Clean(text, RN.MAX_READ)
    local d = db()
    if d.personal == text then return end
    d.personal = text
    changed("personal")
end

function RN.Drafts() return db().drafts end
function RN.Draft(id)
    for i, e in ipairs(db().drafts) do if e.id == id then return e, i end end
end
function RN.NewDraft(from)
    local d = db()
    d.serial = (d.serial or 0) + 1
    from = from or {}
    local e = { id = d.serial, text = RN.Clean(from.text or "", RN.MAX_READ), name = from.name, boss = from.boss, bossName = from.bossName, raid = from.raid,
        by = from.by or RN.MyName(), at = GetServerTime(), got = from.got }
    d.drafts[#d.drafts + 1] = e
    fire("drafts")
    return e
end
function RN.DeleteDraft(id)
    local _, i = RN.Draft(id)
    if not i then return end
    table.remove(db().drafts, i)
    fire("drafts")
end
function RN.DraftTitle(e)
    if e.name and e.name ~= "" then return e.name end
    if e.bossName then return e.bossName end
    local line = (e.text or ""):gsub("||c%x%x%x%x%x%x%x%x", ""):gsub("||r", ""):gsub("{[^{}\n]*}", ""):gsub("|", ""):match("%S[^\n]*")
    if not line then return "Empty note" end
    line = RN.Trim(line)
    local short, cut = RN.Cut(line, 48)
    if cut then short = short:gsub("%s+%S*$", "") end
    return short
end

function RN.KeepReceived(note)
    if not db().keep or note.text == "" then return end
    local hit
    for _, e in ipairs(db().drafts) do
        if e.got then
            if note.name and note.name ~= "" then
                if e.name == note.name .. "*" and e.boss == note.boss then hit = e break end
            elseif note.boss then
                if not e.name and e.boss == note.boss then hit = e break end
            elseif e.name == "Last received" and not e.boss then hit = e break end
        end
    end
    if hit then
        hit.text, hit.by, hit.at = note.text, note.by, note.at
        fire("drafts")
        return
    end
    local name
    if note.name and note.name ~= "" then name = note.name .. "*" elseif not note.boss then name = "Last received" end
    RN.NewDraft({ text = note.text, name = name, boss = note.boss, bossName = note.bossName, raid = note.raid, by = note.by, got = true })
    local list, kept = db().drafts, 0
    for i = #list, 1, -1 do
        if list[i].got then
            kept = kept + 1
            if kept > 20 then table.remove(list, i) end
        end
    end
end

local function letters(s) return (tostring(s or ""):lower():gsub("[^%w]", "")) end
local pictured = {
    [2981] = {
        bandalar = 3337, ancientofdecay = 3344, timelostbattalion = 3339, sylvestrisdusksong = 3340,
        oldgloomlurker = 3338, gharalistheabyssal = 3345, kathristhehaunted = 3346,
        anarachillwind = 3341, elderminderel = 3342, trackerstillwind = 3343,
        councilofthorns = 3347, nythusthedreambound = 3348, thewildking = 3349,
    },
    [3052] = {
        chillhowl = 3491, eldertangleclaw = 3486, khaliththedreadspinner = 3489, wellofsorrow = 3483,
        amethrax = 3484, dellynarsongwood = 3487, ravusanddarlissa = 3485, sonyadarkhallow = 3490, umbrinoth = 3488,
    },
    [249] = { onyxia = 1084 },
}
local function encounterID(raid, boss)
    local data = Addon.SRData and Addon.SRData.raids
    local key = letters(raid.name)
    local map = key == "hyjalsummit" and 2981 or key == "mounthyjal" and 2981
        or key == "barrowdeeps" and 3052 or key == "onyxiaslair" and 249
    local source = data and data[map]
    local name = letters(boss.name)
    if not source then return pictured[map] and pictured[map][name] end
    for _, b in ipairs(source.bosses) do
        local encounter = b.encounter or b.id
        if encounter and encounter > 0 then
            if letters(b.name) == name then return encounter end
            for _, alias in ipairs(b.alias or {}) do
                if letters(alias) == name then return encounter end
            end
        end
    end
end
local raids
function RN.Raids(refresh)
    if raids and not refresh then return raids end
    raids = {}
    local AM = Addon.Assignments
    if not (AM and AM.Raids) then return raids end
    local seen = {}
    for _, r in ipairs(AM:Raids()) do
        local key = letters(r.name)
        if r.key ~= "custom" and not seen[key] then
            local full = AM:Raid(r.key) or r
            if full.bosses and #full.bosses > 0 then
                seen[key] = true
                local out = { name = full.name, bosses = {} }
                for i, b in ipairs(full.bosses) do
                    local id = tonumber(b.encounterID)
                    if id and id <= 0 then id = nil end
                    out.bosses[i] = { name = b.name, id = id, encounter = id or encounterID(full, b),
                        raid = full.name, source = full, boss = b }
                end
                raids[#raids + 1] = out
            end
        end
    end
    return raids
end
function RN.FindBoss(id, name)
    for ri, r in ipairs(RN.Raids()) do
        for bi, b in ipairs(r.bosses) do
            if (id and b.encounter == id) or (not id and name and letters(b.name) == letters(name)) then return b, ri * 100 + bi end
        end
    end
end
function RN.BossLabel(e)
    if e.bossName then return e.bossName end
    if e.boss then
        local b = RN.FindBoss(e.boss)
        return b and b.name or nil
    end
end

local listening
local stageOwner = {}
local function stage(value, total)
    value = readable(value)
    if value == nil or not fight or fight.test then return end
    if type(value) == "number" then value = ("%g"):format(value) end
    if type(value) ~= "string" or value == "" or #value > 40 then return end
    local d = db()
    if fight.id and not d.phases[fight.id] then d.phases[fight.id] = true end
    local wasKnown = fight.known
    fight.known = true
    if total == false then
        if not wasKnown then RN.Build() end
        return
    end
    RN.SetPhase(value, total)
end
local function listen()
    if listening or not anyDoc("phases") then return end
    local bw = rawget(_G, "BigWigsLoader")
    if type(bw) == "table" and type(bw.RegisterMessage) == "function" then
        listening = true
        pcall(bw.RegisterMessage, stageOwner, "BigWigs_SetStage", function(_, _, value)
            if not fight or not anyDoc("phases") then return end
            if GetTime() - fight.start < 2 then stage(value, false) else stage(value) end
        end)
        return
    end
    local dbm = rawget(_G, "DBM")
    if type(dbm) == "table" and type(dbm.RegisterCallback) == "function" then
        listening = true
        pcall(dbm.RegisterCallback, dbm, "DBM_SetStage", function(_, _, _, value, _, total)
            if not fight or not anyDoc("phases") then return end
            stage(value, tonumber(readable(total)))
        end)
    end
end

function RN.SetPhase(value, total)
    if not fight then return end
    local key = fold(tostring(value))
    local n = type(total) == "number" and total or fight.stage + 1
    if key == fight.phase and n == fight.stage then return end
    if key == fight.phase and type(total) ~= "number" then return end
    local now = GetTime()
    fight.phase, fight.phaseAt[key] = key, now
    fight.stage, fight.stageAt[n] = n, now
    for i = 1, #waLines do
        local s = waLines[i].timer.start
        if s and ((s.kind == "p" and s.key == key) or (s.kind == "pg" and s.key == n)) then said[waLines[i].timer] = nil end
    end
    if anyDoc("phases") or RN.preview then RN.Build() end
end

local function counts()
    if not docs.main then parse() end
    return anyDoc("phases") or anyDoc("log") or anyDoc("fights") or (docs.main.clocks > 0) or (docs.personal and docs.personal.clocks > 0) or false
end

local serial = 0
local function begin(id, name, test)
    local now = GetTime()
    serial = serial + 1
    fight = { start = now, id = id and tostring(id) or nil, name = name and fold(name) or nil, phase = "1", stage = 1, phaseAt = { ["1"] = now },
        stageAt = { now }, named = {}, test = test, serial = serial }
    fight.known = test or (fight.id and db().phases[fight.id]) or false
    for k in pairs(said) do said[k] = nil end
end

function RN.StartFight(id, name)
    if not RN.Active() or not db().timers then return end
    begin(readable(id), readable(name))
    listen()
    if counts() then RN.Build() end
end

function RN.EndFight()
    if not fight then return end
    fight, armed = nil, nil
    if counts() then RN.Build() end
    for i = 1, #RN.Panes do RN.Panes[i]:Glow(false) end
    fire("fight")
end

function RN.Test(on)
    if fight and not fight.test then return false, "The test is not available in a boss fight." end
    if on == nil then on = not fight end
    if on then
        if not RN.Active() then return false, "The raid note is off." end
        if not db().timers then return false, "Timers are off." end
        begin(db().main.boss, nil, true)
        RN.Build()
        fire("fight")
    else
        RN.EndFight()
    end
    return true
end

function RN.StartClock(name)
    name = type(name) == "string" and fold(RN.Trim(name)) or ""
    if name == "" or not RN.Active() or not db().timers then return false end
    if not fight then
        begin(nil, nil, true)
        local mine = serial
        C_Timer.After(600, function() if fight and fight.test and fight.serial == mine then RN.EndFight() end end)
    end
    fight.named[name] = GetTime()
    for i = 1, #waLines do
        local s = waLines[i].timer.start
        if s and s.kind == "e" and s.key == name then said[waLines[i].timer] = nil end
    end
    RN.Build()
    fire("fight")
    return true
end

local calls = {}
function mirror()
    local v = RN.standIn
    if not v then return end
    if rawget(_G, "VMRT") ~= v then RN.standIn = nil return end
    v.Note.Text1, v.Note.SelfText = db().main.text, db().personal
end
function RN.Callback(name, value)
    for _, c in ipairs(calls) do if c.name == name then pcall(c.fn, name, value) end end
end
local function standIn()
    local function loaded(name) return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name) end
    if loaded("MRT") or loaded("ExRT") or rawget(_G, "VMRT") ~= nil or rawget(_G, "GMRT") ~= nil then
        RN.other = true
        return
    end
    local v = { Note = {} }
    RN.standIn = v
    _G.VMRT, _G.VExRT = v, v
    local F = {}
    function F:GetNote(plain, tidy)
        local text = db().main.text
        if plain then text = text:gsub("|?|c%x%x%x%x%x%x%x%x", ""):gsub("|?|r", "") end
        if tidy then text = text:gsub(" +\n", "\n"):gsub(" +$", ""):gsub("  +", " ") end
        return text
    end
    function F.Note_Timer(name) RN.StartClock(name) end
    function F.Note_SyncTimer(name) if RN.SyncClock then RN.SyncClock(name) end end
    function F:RegisterCallback(name, fn, key)
        if type(fn) == "function" then calls[#calls + 1] = { name = name, fn = fn, key = key } end
    end
    function F:UnregisterCallback(name, fn, key)
        for i = #calls, 1, -1 do
            local c = calls[i]
            if c.name == name and (c.fn == fn or (key ~= nil and c.key == key)) then table.remove(calls, i) end
        end
    end
    _G.GMRT = { F = F }
    if rawget(_G, "GExRT") == nil then _G.GExRT = _G.GMRT end
    mirror()
end

local rosterDue = false
local function rosterNow()
    rosterDue = false
    if inCombat or (fight and not fight.test) then groupDirty = true return end
    if not RN.editing and not RN.Live() and db().personal == "" then return end
    if RN.ReadGroup() then
        RN.Build()
        fire("group")
    end
end
local function rosterSoon()
    if rosterDue then return end
    rosterDue = true
    C_Timer.After(0.6, rosterNow)
end

local handlers = {}
local function placeNow()
    local before, zone = place.kind, place.zoneID
    readPlace()
    if fight and not fight.test and not (IsEncounterInProgress and readable(IsEncounterInProgress()) == true) then handlers.ENCOUNTER_END() end
    if before ~= place.kind or zone ~= place.zoneID then RN.Build() end
end

local f = CreateFrame("Frame")
RN.frame = f
function handlers.ENCOUNTER_START(id, name) RN.StartFight(id, name) end
function handlers.ENCOUNTER_END()
    RN.EndFight()
    if RN.AfterFight then RN.AfterFight() end
    if groupDirty then rosterSoon() end
end
function handlers.GROUP_ROSTER_UPDATE() groupDirty = true rosterSoon() end
function handlers.GROUP_LEFT(category)
    if LE_PARTY_CATEGORY_INSTANCE and category == LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_HOME) then return end
    db().main.old, docs.main = true, nil
    RN.BuildSoon(0.2)
end
function handlers.PLAYER_REGEN_DISABLED()
    inCombat = true
    if db().combat ~= "always" and RN.ShowWindows then RN.ShowWindows() end
end
function handlers.PLAYER_REGEN_ENABLED()
    inCombat = false
    if db().combat ~= "always" and RN.ShowWindows then RN.ShowWindows() end
    if groupDirty then rosterSoon() end
end
function handlers.PLAYER_ENTERING_WORLD(login, reload)
    C_Timer.After(1, placeNow)
    if (login or reload) and RN.AskSoon then RN.AskSoon() end
end
function handlers.ZONE_CHANGED_NEW_AREA() if anyDoc("zones") then placeNow() end end
function handlers.ADDON_LOADED(name)
    if (name == "MRT" or name == "ExRT") and RN.ready then
        RN.other, RN.standIn = true, nil
        RN.Build()
        fire("settings")
    end
end
function handlers.PLAYER_LOGIN()
    f:UnregisterEvent("PLAYER_LOGIN")
    db()
    standIn()
    RN.ready = true
    RN.Events()
    if RN.StartSync then RN.StartSync() end
    if FojjiCore.RegisterCallback then
        pcall(FojjiCore.RegisterCallback, "SpecChanged", function() RN.BuildSoon(0.3) end)
    end
    RN.Commands()
    C_Timer.After(2, function() RN.Build() end)
    C_Timer.After(12, function()
        if not RN.InGroup() and not db().main.mineOnly and not db().main.old then
            db().main.old, docs.main = true, nil
            RN.Build()
        end
    end)
end
f:SetScript("OnEvent", function(_, event, ...)
    local h = handlers[event]
    if h then h(...) end
end)
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ADDON_LOADED")

function RN.Events()
    local on = RN.Active()
    for _, e in ipairs({ "ENCOUNTER_START", "ENCOUNTER_END", "GROUP_ROSTER_UPDATE", "GROUP_LEFT", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        if on then f:RegisterEvent(e) else f:UnregisterEvent(e) end
    end
    if not on then fight = nil end
    inCombat = InCombatLockdown and InCombatLockdown() or false
end

function RN.Slash(rest)
    local cmd, arg = (rest or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" or cmd == "edit" then RN.Open()
    elseif cmd == "show" or cmd == "on" or cmd == "off" then
        local on = cmd == "on" or (cmd == "show" and not db().on)
        RN.Set("on", on)
        RN.Say(on and "Raid note is on." or "Raid note is off.")
    elseif cmd == "send" or cmd == "set" then RN.SendNamed(arg)
    elseif cmd == "test" or cmd == "timer" then
        local ok, why = RN.Test()
        if not ok then RN.Say(why) end
    elseif cmd == "phase" then
        if fight and fight.test and arg ~= "" then RN.SetPhase(arg) else RN.Say("Start a test first: /fc note test") end
    elseif cmd == "start" or cmd == "starttimer" then RN.StartClock(arg)
    elseif cmd == "sync" or cmd == "synctimer" then RN.SyncClock(arg)
    else RN.Say("/fc note  ·  show  ·  send <draft>  ·  test  ·  phase <number>  ·  start <clock>  ·  sync <clock>") end
end

local function taken()
    local used = {}
    for key in pairs(SlashCmdList) do
        local i = 1
        while type(key) == "string" and i < 20 do
            local word = _G["SLASH_" .. key .. i]
            if type(word) ~= "string" then break end
            used[word:lower()] = true
            i = i + 1
        end
    end
    return used
end
function RN.Commands()
    if RN.other or not SlashCmdList or SlashCmdList.FOJJIRAIDNOTE then return end
    local used, n = taken(), 0
    for _, word in ipairs({ "/rt", "/mrt" }) do
        if not used[word] then
            n = n + 1
            _G["SLASH_FOJJIRAIDNOTE" .. n] = word
        end
    end
    if n == 0 then return end
    SlashCmdList.FOJJIRAIDNOTE = function(msg)
        local cmd, rest = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
        if cmd == "note" or cmd == "n" then
            if rest == "" then rest = "show" end
            local x = rest:match("^show%s+(.+)$")
            RN.Slash(x and "" or rest)
        elseif cmd == "editnote" or (cmd == "edit" and rest == "note") then RN.Slash("")
        else RN.Say("MRT is not installed. /rt note works with FojjiCore's raid note.") end
    end
end
