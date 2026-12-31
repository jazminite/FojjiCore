local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end
if not Addon.AuraAPI then return end
local AuraAPI = Addon.AuraAPI or ForeverAuras or WeakAuras or {}

FojjiCore = FojjiCore or {}
local RP = FojjiCore.RaidPacks or {}
FojjiCore.RaidPacks = RP

RP.API_VERSION = 1
RP.packs = RP.packs or {}
RP.callbacks = RP.callbacks or {}
RP.demo = RP.demo or {}

RP.FIELDS = {
    label = "",
    timer = true,
    emphasize = false,
    emphasizeAt = 10,
    ttsCountdown = false,
    countdownFrom = 5,
    barColor = false,
    emphColor = false,
    prewarn = false,
    pwStyle = "text",
    pwt = 4,
    pwAudioAt = 4,
    pwText = "",
    ttsPrewarn = false,
    pwAudio = 1,
    pwSoundFile = "",
    ttsPrewarnText = "",
    alert = false,
    style = "special",
    alertText = "",
    tts = false,
    castAudio = 1,
    castSoundFile = "",
    ttsText = "",
    roleOnly = true,
    loadRole = "",
    loadClass = "",
    loadSpec = "",
    icon = "",
    textColor = false,
    ringColor = false,
    ringBg = true,
    pwTextColor = false,
    pwRingColor = false,
    pwRingBg = true,
    soundDelay = 0,
    tauntText = "",
    circle = false,
    active = false,
    cast = false,
    castStyle = "bar",
    castText = "",
    castColor = false,
    alpha = 1,
    pwAlpha = 1,
    timerAlpha = 1,
    displayTime = 0,
    sounds = {},
    who = true,
    endAudio = false,
    endAudioMode = 1,
    endSoundFile = "",
    endTtsText = "",
}

local LOOK_SET = {
    { key = "text", name = "Text", anchor = "Fojji Anchors - Text [Vertical]" },
    { key = "icon", name = "Icon", anchor = "Fojji Anchors - Icons" },
    { key = "largeicon", name = "Large icon", anchor = "Fojji Anchors - Large Icons" },
    { key = "barlarge", name = "Large bar", anchor = "Fojji Anchors - Progress Bars [Center]" },
    { key = "bar", name = "Bar", anchor = "Fojji Anchors - Progress Bars [Center]" },
    { key = "barsmall", name = "Small bar", anchor = "Fojji Anchors - Progress Bars [Center]" },
    { key = "special", name = "Special bar", anchor = "Fojji Anchors - Special Alerts" },
    { key = "circle", name = "Circle", anchor = "Fojji Anchors - Circles" },
    { key = "list", name = "List", anchor = "Fojji Anchors - Lists" },
}
local function lookSet()
    local t = {}
    for i, look in ipairs(LOOK_SET) do t[i] = { key = look.key, name = look.name, anchor = look.anchor } end
    return t
end
RP.LOOKS = { alert = lookSet(), prewarn = lookSet(), cast = lookSet() }
RP.LOOKS.prewarn[1].anchor = "Fojji Anchors - Special Warnings"
table.insert(RP.LOOKS.prewarn, 2, { key = "soon", name = "Text, no countdown", anchor = "Fojji Anchors - Special Warnings" })
table.insert(RP.LOOKS.prewarn, 3, { key = "countdown", name = "Countdown", anchor = "Fojji Anchors - Special Warnings" })

RP.LOOK_FIELDS = {
    style = "alert",
    pwStyle = "prewarn",
    castStyle = "cast",
}

RP.OLD_LOOKS = {
    alert = { "special", "text", "special,text" },
    prewarn = { "text", "circle", "text,circle", "special" },
    cast = { "special", "bar" },
}
RP.RENAMED_LOOKS = {
    alert = { bar = "special" },
    prewarn = { bar = "special" },
    cast = { bar = "special", castbar = "bar" },
}
local LEGACY_NUMBERS = {
    alert = { "bar", "text", "bar,text" },
    prewarn = { "text", "circle", "text,circle", "bar" },
    cast = { "bar", "castbar" },
}
RP.LEGACY_LOOKS = {
    alert = { special = true, text = true, icon = true, largeicon = true },
    prewarn = { text = true, circle = true, special = true, icon = true, largeicon = true },
    cast = { bar = true, special = true, icon = true, largeicon = true },
}
local TO_LEGACY = {
    alert = { special = "bar" },
    prewarn = { special = "bar" },
    cast = { special = "bar", bar = "castbar" },
}

RP.GLOBAL_FIELDS = {
    emphasizeAll = false,
    emphasizeAllAt = 10,
    timerShowFrom = 0,
    simpleTimers = false,
    debuffSounds = true,
    soundChannel = "Master",
    barColorMode = 1,
    barColor = { 0.247, 0.565, 1.00 },
    typeColors = false,
    emphColorMode = 2,
    emphColor = { 1.00, 0.275, 0.333 },
    autoGossip = true,
    skipCinematics = true,
    showDebuffs = true,
    showImportantDebuffs = true,
    showTankDebuffs = true,
    showCoTankDebuffs = true,
}
RP.DEBUFF_SWITCHES = {
    { field = "showDebuffs", name = "Show debuffs", id = "DB:[%s][All] Debuffs" },
    { field = "showImportantDebuffs", name = "Show important debuffs", id = "DB:[%s][All] Important Debuffs" },
    { field = "showTankDebuffs", name = "Show tank debuffs", id = "DB:[%s][Tank] Tank Debuffs" },
    { field = "showCoTankDebuffs", name = "Show co-tank debuffs", id = "DB:[%s][Tank] Co-Tank Debuffs" },
}

RP.TYPES = {
    { key = "TANK", name = "Tank", color = { 0.30, 0.52, 0.95 } },
    { key = "DAMAGE", name = "Raid damage", color = { 0.92, 0.30, 0.30 } },
    { key = "MOVEMENT", name = "Movement", color = { 0.92, 0.72, 0.22 } },
    { key = "SOAK", name = "Soak", color = { 0.45, 0.88, 0.45 } },
    { key = "ADDS", name = "Adds", color = { 0.72, 0.42, 0.95 } },
    { key = "PHASE", name = "Phase", color = { 0.30, 0.85, 0.90 } },
    { key = "MECHANIC", name = "Mechanic", color = { 0.95, 0.52, 0.22 } },
    { key = "UNKNOWN", name = "Unknown", color = { 0.62, 0.64, 0.68 } },
}

RP.DEBUFF_FIELDS = {
    enabled = true,
    sound = "cue:Debuff",
    text = "",
    when = "apply",
}

local function store(pack)
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.raidPacks = FojjiCoreDB.raidPacks or {}
    local s = FojjiCoreDB.raidPacks[pack]
    if not s then
        s = {}
        FojjiCoreDB.raidPacks[pack] = s
    end
    s.overrides = s.overrides or {}
    s.global = s.global or {}
    if (s.looks or 0) < 2 then
        local function parts(v)
            local t = {}
            if type(v) == "string" then for part in v:gmatch("[^,%s]+") do t[#t + 1] = part end end
            return t
        end
        for _, o in pairs(s.overrides) do
            if type(o) == "table" then
                for field, moment in pairs(RP.LOOK_FIELDS) do
                    if type(o[field]) == "number" then o[field] = LEGACY_NUMBERS[moment][o[field]] or LEGACY_NUMBERS[moment][1] end
                end
                if (s.looks or 0) >= 1 then
                    for field in pairs(RP.LOOK_FIELDS) do
                        if type(o[field]) == "string" then
                            local t = parts(o[field])
                            for i, part in ipairs(t) do if part == "icon" then t[i] = "largeicon" end end
                            o[field] = table.concat(t, ",")
                        end
                    end
                end
                if o.pwt ~= nil and o.pwAudioAt == nil then o.pwAudioAt = o.pwt end
            end
        end
        s.looks = 2
    end
    if s.looks < 3 then
        local function rename(moment, v)
            if type(v) == "number" then v = LEGACY_NUMBERS[moment][v] end
            if type(v) ~= "string" then return v end
            local out, seen = {}, {}
            for part in v:gmatch("[^,%s]+") do
                part = RP.RENAMED_LOOKS[moment][part] or part
                if not seen[part] then seen[part] = true; out[#out + 1] = part end
            end
            return table.concat(out, ",")
        end
        for _, o in pairs(s.overrides) do
            if type(o) == "table" then
                for field, moment in pairs(RP.LOOK_FIELDS) do
                    if o[field] ~= nil then o[field] = rename(moment, o[field]) end
                end
                for _, v in ipairs(type(o.variants) == "table" and o.variants or {}) do
                    for field, moment in pairs(RP.LOOK_FIELDS) do
                        if type(v.set) == "table" and v.set[field] ~= nil then v.set[field] = rename(moment, v.set[field]) end
                    end
                end
            end
        end
        s.looks = 3
    end
    return s
end

local function notify(reason, pack)
    for _, fn in ipairs(RP.callbacks) do
        local ok, err = pcall(fn, reason, pack)
        if not ok and Addon.Print then Addon.Print("Raid pack callback error: " .. tostring(err)) end
    end
end

function RP:RegisterCallback(fn)
    self.callbacks[#self.callbacks + 1] = fn
end

local function deepEqual(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not deepEqual(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end

local function ensurePack(pack, info)
    local p = RP.packs[pack]
    if not p then
        p = { key = pack, bosses = {}, bossOrder = {}, abilities = {}, debuffs = {} }
        RP.packs[pack] = p
    end
    if info then
        p.name = info.packName or p.name or pack
        p.version = info.packVersion or p.version
        p.root = info.root or p.root
        p.eventPrefix = info.eventPrefix or p.eventPrefix or "WA_FJI"
        p.instance = info.instance or p.instance
        if info.loadLeadership ~= nil then p.loadLeadership = info.loadLeadership == true end
        if info.globals then p.globalDefaults = info.globals end
        if info.gossip then p.gossip = info.gossip end
        if info.packIcon then p.icon = info.packIcon end
        if type(info.ownLayout) == "table" then
            p.ownLayout = {}
            for _, id in ipairs(info.ownLayout) do if type(id) == "string" then p.ownLayout[id] = true end end
        end
        if type(info.looks) == "table" then
            local sets = {}
            for _, moment in ipairs({ "alert", "prewarn", "cast" }) do
                local list = info.looks[moment] or info.looks
                local set = {}
                for _, key in ipairs(list) do if type(key) == "string" then set[key] = true end end
                sets[moment] = set
            end
            p.looks = sets
        end
        if type(info.renames) == "table" then
            local s = store(pack)
            for old, new in pairs(info.renames) do
                if type(old) == "string" and type(new) == "string" and old ~= new then
                    if s.overrides[old] ~= nil and s.overrides[new] == nil then
                        s.overrides[new] = s.overrides[old]
                        s.overrides[old] = nil
                    end
                    if s.castTimes and s.castTimes[old] ~= nil and s.castTimes[new] == nil then
                        s.castTimes[new] = s.castTimes[old]
                        s.castTimes[old] = nil
                    end
                    for _, map in pairs(s.durationMap or {}) do
                        for seconds, key in pairs(map) do
                            if key == old then map[seconds] = new end
                        end
                    end
                end
            end
        end
        p.customScan = nil
        if RP.QueueLoadSwitches then RP:QueueLoadSwitches() end
    end
    return p
end

function RP:GetLooks(moment, pack)
    local all = self.LOOKS[moment] or {}
    local p = pack and self.packs[pack]
    if not p then return all end
    local can = p.looks and p.looks[moment] or (not p.looks and self.LEGACY_LOOKS[moment])
    if not can then return all end
    local out = {}
    for _, look in ipairs(all) do
        if can[look.key] or look.custom then out[#out + 1] = look end
    end
    return out
end

function RP:IsLegacyLooks(pack)
    local p = self.packs[pack]
    return p ~= nil and p.looks == nil
end

function RP:OfferedLook(pack, moment, value)
    local p = self.packs[pack]
    local can = p and p.looks and p.looks[moment]
    if type(value) ~= "string" then return value end
    if not can then
        if not p or moment ~= "prewarn" or not value:find("countdown", 1, true) then return value end
        local keep = {}
        for part in value:gmatch("[^,%s]+") do
            if part ~= "countdown" then keep[#keep + 1] = part end
        end
        return #keep > 0 and table.concat(keep, ",") or nil
    end
    local custom = {}
    for _, look in ipairs(self.LOOKS[moment] or {}) do if look.custom then custom[look.key] = true end end
    local out = {}
    for part in value:gmatch("[^,%s]+") do
        if can[part] or custom[part] then out[#out + 1] = part end
    end
    if #out == 0 then return nil end
    return table.concat(out, ",")
end

local function toLegacy(moment, value)
    if type(value) ~= "string" then return value end
    local map = TO_LEGACY[moment]
    local out = {}
    for part in value:gmatch("[^,%s]+") do out[#out + 1] = map[part] or part end
    return table.concat(out, ",")
end

local function fromLegacy(moment, value)
    if type(value) == "number" then value = LEGACY_NUMBERS[moment][value] end
    if type(value) ~= "string" then return value end
    local out = {}
    for part in value:gmatch("[^,%s]+") do out[#out + 1] = RP.RENAMED_LOOKS[moment][part] or part end
    return table.concat(out, ",")
end

function RP:RegisterLook(moment, key, name)
    local list = self.LOOKS[moment]
    if not list or type(key) ~= "string" or key == "" or key:find("[,%s]") then return false end
    for _, look in ipairs(list) do
        if look.key == key then
            look.name = name or look.name
            return true
        end
    end
    list[#list + 1] = { key = key, name = name or key, custom = true }
    return true
end

function RP:NormalizeLook(moment, value)
    if type(value) == "number" then
        value = self.OLD_LOOKS[moment] and self.OLD_LOOKS[moment][value]
    end
    if type(value) == "string" and value:find("castbar", 1, true) then
        value = value:gsub("castbar", "bar")
    end
    if type(value) ~= "string" or value == "" then
        return self.FIELDS[(moment == "alert" and "style") or (moment == "prewarn" and "pwStyle") or "castStyle"]
    end
    local wanted, order = {}, {}
    for part in value:gmatch("[^,%s]+") do
        if not wanted[part] then
            wanted[part] = true
            order[#order + 1] = part
        end
    end
    local out = {}
    for _, look in ipairs(self.LOOKS[moment] or {}) do
        if wanted[look.key] then
            out[#out + 1] = look.key
            wanted[look.key] = nil
        end
    end
    for _, part in ipairs(order) do
        if wanted[part] then out[#out + 1] = part end
    end
    return table.concat(out, ",")
end

function RP:LookName(moment, value)
    local names = {}
    for part in self:NormalizeLook(moment, value):gmatch("[^,]+") do
        local name = part
        for _, look in ipairs(self.LOOKS[moment] or {}) do
            if look.key == part then name = look.name end
        end
        names[#names + 1] = name
    end
    return table.concat(names, " + ")
end

local function normalizeDefaults(defaults, legacy)
    local d = {}
    for field, fallback in pairs(RP.FIELDS) do
        local v = defaults and defaults[field]
        if v == nil then v = fallback end
        d[field] = copy(v)
    end
    for field, moment in pairs(RP.LOOK_FIELDS) do
        if legacy and defaults and defaults[field] ~= nil then d[field] = fromLegacy(moment, defaults[field]) end
        d[field] = RP:NormalizeLook(moment, d[field])
    end
    return d
end

function RP:RegisterPack(pack, info)
    local p = ensurePack(pack, info)
    p.dynamic = true
    local s = store(pack)
    s.knownBosses = s.knownBosses or {}
    local list = {}
    for key, b in pairs(s.knownBosses) do list[#list + 1] = { key = key, b = b } end
    table.sort(list, function(a, b) return (a.b.order or 99) < (b.b.order or 99) end)
    for _, e in ipairs(list) do
        if not p.bosses[e.key] then
            self:RegisterBoss(pack, { boss = e.key, bossName = e.b.name, encounterID = e.b.encounterID, order = e.b.order,
                abilities = {}, dynamic = true, restoring = true })
        end
    end
    notify("register", pack)
end

function RP:IsEncounterClaimed(encounterID, exceptPack, encounterName)
    for key, p in pairs(self.packs) do
        for _, b in pairs(p.bosses) do
            if not b.dynamic and (key ~= exceptPack or b.matchName) then
                if b.encounterID == encounterID and encounterID and encounterID > 0 then return true end
                if encounterName and b.matchName and b.matchName == encounterName then return true end
            end
        end
    end
    return false
end

local function bakedMap(pack, bossKey)
    local p = RP.packs[pack]
    local b = p and p.bosses[bossKey]
    return b and b.durationMap
end

function RP:SetDurationMap(pack, bossKey, seconds, abilityKey)
    if not bossKey or not seconds then return end
    local s = store(pack)
    s.durationMap = s.durationMap or {}
    s.durationMap[bossKey] = s.durationMap[bossKey] or {}
    local baked = bakedMap(pack, bossKey)
    baked = baked and baked[seconds]
    if abilityKey == baked then
        s.durationMap[bossKey][seconds] = nil
    elseif abilityKey == nil and baked then
        s.durationMap[bossKey][seconds] = false
    else
        s.durationMap[bossKey][seconds] = abilityKey
    end
    notify("set", pack)
end

function RP:GetDurationMap(pack, bossKey, seconds)
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    local m = s and s.durationMap and s.durationMap[bossKey]
    local v = m and m[seconds]
    if v ~= nil then return v or nil end
    local baked = bakedMap(pack, bossKey)
    return baked and baked[seconds]
end

local barrowDisplayOrder = {
    CHILLHOWL = 1, TANGLECLAW = 2, KHALITH = 3, WELL = 4, AMETHRAX = 5,
    DELLYNAR = 6, RAVUS = 7, SONYA = 8, UMBRINOTH = 9,
}

function RP:RegisterBoss(pack, info)
    if type(pack) ~= "string" or type(info) ~= "table" or not info.boss then return false end
    local p = ensurePack(pack, info)
    local s = store(pack)
    local boss = p.bosses[info.boss]
    if not boss then
        boss = { key = info.boss }
        p.bosses[info.boss] = boss
        p.bossOrder[#p.bossOrder + 1] = info.boss
    end
    if info.dynamic then
        s.knownBosses = s.knownBosses or {}
        local known = s.knownBosses[info.boss]
        if not known then
            local n = 0
            for _ in pairs(s.knownBosses) do n = n + 1 end
            known = { order = 100 + n }
            s.knownBosses[info.boss] = known
        end
        known.name = info.bossName or known.name
        known.encounterID = info.encounterID or known.encounterID
        info.order = known.order
        p.dynamic = true
    end
    boss.name = info.bossName or info.boss
    boss.encounterID = info.encounterID
    boss.order = info.order or 99
    boss.icon = info.bossIcon or boss.icon
    boss.matchName = info.matchName
    boss.dynamic = info.dynamic
    boss.hasDemo = info.hasDemo
    boss.durationMap = info.durationMap
    boss.mapID = info.mapID or boss.mapID
    boss.mapX, boss.mapY = info.mapX or boss.mapX, info.mapY or boss.mapY
    boss.debuffs = boss.debuffs or {}
    boss.abilities = {}
    for _, slot in ipairs(info.assignments or {}) do
        if RP.RegisterRaidSlot and type(slot) == "table" then
            local s = copy(slot)
            s.boss = s.boss or info.boss
            RP:RegisterRaidSlot(pack, s)
        end
    end
    local route = Addon.IsForever and pack == "BD" and p.instance == 3052 and barrowDisplayOrder
    table.sort(p.bossOrder, function(a, b)
        if route and route[a] ~= route[b] then return (route[a] or 99) < (route[b] or 99) end
        return (p.bosses[a].order or 99) < (p.bosses[b].order or 99)
    end)

    local reset = 0
    for _, ab in ipairs(info.abilities or {}) do
        local entry = {
            key = ab.key, boss = info.boss, name = ab.name, spellID = ab.spellID, icon = ab.icon,
            rev = ab.rev or 1, mythic = ab.mythic, role = ab.role,
            fields = ab.fields,
            packCastTime = ab.castTime, castTime = ab.castTime or (s.castTimes and s.castTimes[ab.key]),
            kind = ab.kind, discovered = ab.discovered, duration = ab.duration,
            channel = ab.channel and true or nil,
            alertDur = tonumber(ab.alertDur),
            defaults = normalizeDefaults(ab.defaults, p.looks == nil),
        }
        for _, field in ipairs({ "castColor", "pwTextColor", "pwRingColor" }) do
            local own = ab[field]
            if type(own) == "table" and own[1] and not (ab.defaults and ab.defaults[field] ~= nil) then entry.defaults[field] = copy(own) end
        end
        if type(ab.pwRingBg) == "boolean" and not (ab.defaults and ab.defaults.pwRingBg ~= nil) then entry.defaults.pwRingBg = ab.pwRingBg end
        if p.loadLeadership == nil and type(entry.defaults.loadRole) == "string" then
            for role in entry.defaults.loadRole:gmatch("[^,]+") do
                if role == "LEADER" or role == "ASSIST" then p.loadLeadership = true break end
            end
        end
        p.abilities[ab.key] = entry
        boss.abilities[#boss.abilities + 1] = ab.key
        local o = s.overrides[ab.key]
        if o and (o.rev or 1) < entry.rev then
            s.overrides[ab.key] = nil
            reset = reset + 1
        elseif o then
            for field, v in pairs(o) do
                if field ~= "rev" and deepEqual(entry.defaults[field], v) then o[field] = nil end
            end
            local left = false
            for field in pairs(o) do if field ~= "rev" then left = true break end end
            if not left then s.overrides[ab.key] = nil end
        end
    end

    if reset > 0 and Addon.Print then
        Addon.Print(("%s updated: %d ability setting%s reset to the new defaults."):format(p.name or pack, reset, reset == 1 and "" or "s"))
    end
    -- aura sounds that arrived before this boss was known are attached now
    local held = p.auraSounds and p.auraSounds[info.boss]
    if held and not boss.soundsAttached then RP:RegisterDebuffs(pack, info.boss, held) end
    if not info.restoring then notify("register", pack) end
    return true
end

local function entryOf(p, key)
    if not p then return nil end
    return p.abilities[key] or (p.debuffs and p.debuffs[key])
end

RP.MASTER_FIELDS = { timer = true, emphasize = true, ttsCountdown = true, active = true, prewarn = true, ttsPrewarn = true,
    alert = true, cast = true, tts = true, endAudio = true, circle = true }

function RP:IsOff(pack, key)
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    local o = s and s.overrides and s.overrides[key]
    return o ~= nil and o.off == true
end

function RP:SetOff(pack, key, off)
    self:Set(pack, key, "off", off and true or nil)
end

function RP:Get(pack, key, field, raw, stored)
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    local o = s and s.overrides and s.overrides[key]
    if not stored and o and o.off == true and RP.MASTER_FIELDS[field] then return false end
    if field == "emphasizeAt" and not raw and not stored and self:GetGlobal(pack, "emphasizeAll") and not self:Get(pack, key, "emphasize") then
        return self:GetGlobal(pack, "emphasizeAllAt")
    end
    local v
    if o and o[field] ~= nil then
        v = o[field]
        local moment = RP.LOOK_FIELDS[field]
        if moment and type(v) == "number" then v = RP:NormalizeLook(moment, v) end
    else
        local ab = entryOf(self.packs[pack], key)
        if ab then v = ab.defaults[field] end
    end
    local moment = RP.LOOK_FIELDS[field]
    if moment and type(v) == "string" then
        local kept = self:OfferedLook(pack, moment, v)
        if kept == nil then
            local ab = entryOf(self.packs[pack], key)
            kept = ab and self:OfferedLook(pack, moment, ab.defaults[field]) or nil
        end
        v = kept or ""
    end
    if moment and not raw and self:IsLegacyLooks(pack) then v = toLegacy(moment, v) end
    return v
end

function RP:SetCastTime(pack, key, seconds)
    if not seconds or seconds <= 0 then return end
    local s = store(pack)
    s.castTimes = s.castTimes or {}
    seconds = math.floor(seconds * 10 + 0.5) / 10
    local ab = entryOf(self.packs[pack], key)
    if s.castTimes[key] == seconds and (not ab or ab.castTime) then return end
    s.castTimes[key] = seconds
    if ab then ab.castTime = ab.castTime or seconds end
    notify("cast", pack)
end

function RP:GetCastTime(pack, key)
    local ab = entryOf(self.packs[pack], key)
    if ab and ab.castTime then return ab.castTime end
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    return s and s.castTimes and s.castTimes[key]
end

function RP:SetIcon(pack, key, icon)
    local ab = entryOf(self.packs[pack], key)
    if ab and icon and ab.icon ~= icon then
        ab.icon = icon
        notify("icon", pack)
    end
end

function RP:GetGlobalDefault(pack, field)
    local p = self.packs[pack]
    local d = p and p.globalDefaults
    if d and d[field] ~= nil then return d[field] end
    return RP.GLOBAL_FIELDS[field]
end

local function allValue(field)
    local all = FojjiCoreDB and FojjiCoreDB.raidPacksAll
    if type(all) ~= "table" then return nil end
    return all[field]
end

function RP:GetAllGlobal(field)
    local v = allValue(field)
    if v ~= nil then return v, true end
    return RP.GLOBAL_FIELDS[field], false
end

function RP:GetGlobal(pack, field)
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    local v = s and s.global and s.global[field]
    if v ~= nil then return v end
    v = allValue(field)
    if v ~= nil then return v end
    return self:GetGlobalDefault(pack, field)
end

function RP:IsGlobalSet(pack, field)
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    return s ~= nil and s.global ~= nil and s.global[field] ~= nil
end

function RP:GetName(pack, key)
    local l = self:Get(pack, key, "label")
    if type(l) == "string" and l ~= "" then return l end
    local ab = entryOf(self.packs[pack], key)
    return ab and ab.name or key
end

function RP:GetKind(pack, key)
    local ab = entryOf(self.packs[pack], key)
    if ab and ab.kind then return ab.kind end
    if ab and ab.discovered then return "UNKNOWN" end
    return ab and "MECHANIC" or "UNKNOWN"
end

function RP:GetTypeColor(pack, kind)
    local t = self:GetGlobal(pack, "typeColors")
    if type(t) == "table" and t[kind] then return t[kind] end
    for _, d in ipairs(RP.TYPES) do if d.key == kind then return d.color end end
    return RP.TYPES[#RP.TYPES].color
end

function RP:SetTypeColor(pack, kind, rgb)
    local cur = self:GetGlobal(pack, "typeColors")
    local t = {}
    if type(cur) == "table" then for k, v in pairs(cur) do t[k] = v end end
    t[kind] = rgb
    self:SetGlobal(pack, "typeColors", t)
end

function RP:GetBarColor(pack, key, emphasized)
    local own = self:Get(pack, key, emphasized and "emphColor" or "barColor")
    if type(own) == "table" then return own end
    if emphasized and self:GetGlobal(pack, "emphColorMode") == 2 then return self:GetGlobal(pack, "emphColor") end
    if emphasized then
        local base = self:Get(pack, key, "barColor")
        if type(base) == "table" then return base end
    end
    local mode = self:GetGlobal(pack, "barColorMode")
    if mode == 2 then return self:GetGlobal(pack, "barColor") end
    if mode == 3 then return self:GetTypeColor(pack, self:GetKind(pack, key)) end
    return nil
end

function RP:GetDefault(pack, key, field)
    local ab = entryOf(self.packs[pack], key)
    return ab and ab.defaults[field]
end

function RP:Set(pack, key, field, value)
    if RP.LOOK_FIELDS[field] then value = RP:NormalizeLook(RP.LOOK_FIELDS[field], value) end
    local s = store(pack)
    local ab = entryOf(self.packs[pack], key)
    local o = s.overrides[key]
    if ab and deepEqual(ab.defaults[field], value) then
        if o then
            o[field] = nil
            local empty = true
            for k in pairs(o) do if k ~= "rev" then empty = false break end end
            if empty then s.overrides[key] = nil end
        end
    else
        if not o then
            o = { rev = ab and ab.rev or 1 }
            s.overrides[key] = o
        end
        o[field] = copy(value)
    end
    notify(ab and ab.isDebuff and "debuff" or "set", pack)
end

function RP:CastsMatch(spec, count)
    if type(spec) ~= "string" or not count then return false end
    for part in spec:gmatch("[^,%s]+") do
        part = part:lower()
        local a, b = part:match("^(%d+)%-(%d+)$")
        local from = part:match("^(%d+)%+$")
        if part == "odd" and count % 2 == 1 then return true end
        if part == "even" and count % 2 == 0 then return true end
        if a and count >= tonumber(a) and count <= tonumber(b) then return true end
        if from and count >= tonumber(from) then return true end
        if tonumber(part) == count then return true end
    end
    return false
end

function RP:CleanCasts(text)
    local parts = {}
    for part in tostring(text or ""):lower():gmatch("[^,%s]+") do
        local ok = part:match("^%d+$") or part:match("^%d+%-%d+$") or part:match("^%d+%+$") or part == "odd" or part == "even"
        if not ok then return nil end
        parts[#parts + 1] = part
    end
    if #parts == 0 then return nil end
    return table.concat(parts, ",")
end

function RP:CastsLabel(spec)
    spec = tostring(spec or ""):gsub("%s+", "")
    if spec == "odd" then return "Odd casts" end
    if spec == "even" then return "Even casts" end
    if spec:match("^%d+$") then return "Cast " .. spec end
    return Addon.Tr("Casts %s"):format((spec:gsub(",", ", ")))
end

function RP:CastsExample(spec)
    spec = tostring(spec or "")
    if spec:find("even") then return 2 end
    if spec:find("odd") then return 1 end
    return tonumber(spec:match("%d+")) or 1
end

function RP:GetVariants(pack, key)
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    local o = s and s.overrides and s.overrides[key]
    return o and o.variants or {}
end

function RP:AddVariant(pack, key, casts)
    local s = store(pack)
    local ab = entryOf(self.packs[pack], key)
    local o = s.overrides[key]
    if not o then
        o = { rev = ab and ab.rev or 1 }
        s.overrides[key] = o
    end
    o.variants = o.variants or {}
    for i, v in ipairs(o.variants) do
        if v.casts == casts then return i end
    end
    o.variants[#o.variants + 1] = { casts = casts, set = {} }
    notify("set", pack)
    return #o.variants
end

function RP:RemoveVariant(pack, key, index)
    local list = self:GetVariants(pack, key)
    if not list[index] then return end
    table.remove(list, index)
    local o = store(pack).overrides[key]
    if o and #list == 0 then o.variants = nil end
    if o then
        local empty = true
        for k in pairs(o) do if k ~= "rev" then empty = false break end end
        if empty then store(pack).overrides[key] = nil end
    end
    notify("set", pack)
end

function RP:GetVariantValue(pack, key, index, field)
    local v = self:GetVariants(pack, key)[index]
    if v and v.set[field] ~= nil then
        local moment = RP.LOOK_FIELDS[field]
        if moment then
            local look = RP:OfferedLook(pack, moment, RP:NormalizeLook(moment, v.set[field]))
            if look ~= nil then return look end
            return self:Get(pack, key, field, true, true)
        end
        return v.set[field]
    end
    return self:Get(pack, key, field, true, true)
end

function RP:IsVariantSet(pack, key, index, field)
    local v = self:GetVariants(pack, key)[index]
    if not v then return false end
    if field then return v.set[field] ~= nil end
    return next(v.set) ~= nil
end

function RP:SetVariantField(pack, key, index, field, value)
    local v = self:GetVariants(pack, key)[index]
    if not v then return end
    if value ~= nil and RP.LOOK_FIELDS[field] then value = RP:NormalizeLook(RP.LOOK_FIELDS[field], value) end
    if value == nil or deepEqual(value, self:Get(pack, key, field, true, true)) then
        v.set[field] = nil
    else
        v.set[field] = copy(value)
    end
    notify("set", pack)
end

function RP:GetFor(pack, key, field, count, raw)
    if not count then return nil end
    if RP.MASTER_FIELDS[field] and self:IsOff(pack, key) then return false end
    for _, v in ipairs(self:GetVariants(pack, key)) do
        if v.set[field] ~= nil and self:CastsMatch(v.casts, count) then
            local moment = RP.LOOK_FIELDS[field]
            if moment then
                local look = RP:OfferedLook(pack, moment, RP:NormalizeLook(moment, v.set[field]))
                if look == nil then return nil end
                if not raw and self:IsLegacyLooks(pack) then look = toLegacy(moment, look) end
                return look
            end
            return v.set[field]
        end
    end
    return nil
end

function RP:SetGlobal(pack, field, value)
    local s = store(pack)
    local inherited = allValue(field)
    if inherited == nil then inherited = self:GetGlobalDefault(pack, field) end
    if deepEqual(inherited, value) then s.global[field] = nil else s.global[field] = copy(value) end
    for _, sw in ipairs(RP.DEBUFF_SWITCHES) do
        if sw.field == field then self:SetAuraNever(sw.id:format(pack), not value) end
    end
    notify("set", pack)
end

function RP:ApplyDebuffSwitches(pack)
    for _, sw in ipairs(RP.DEBUFF_SWITCHES) do
        self:SetAuraNever(sw.id:format(pack), self:GetGlobal(pack, sw.field) == false)
    end
end

function RP:SetAllGlobal(field, value)
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.raidPacksAll = type(FojjiCoreDB.raidPacksAll) == "table" and FojjiCoreDB.raidPacksAll or {}
    if value == nil then FojjiCoreDB.raidPacksAll[field] = nil else FojjiCoreDB.raidPacksAll[field] = copy(value) end
    for _, sw in ipairs(RP.DEBUFF_SWITCHES) do
        if sw.field == field then
            for pack in pairs(self.packs) do self:SetAuraNever(sw.id:format(pack), self:GetGlobal(pack, field) == false) end
        end
    end
    notify("set")
end

function RP:ResetAllGlobals()
    if FojjiCoreDB then FojjiCoreDB.raidPacksAll = {} end
    for pack in pairs(self.packs) do self:ApplyDebuffSwitches(pack) end
    notify("set")
end

function RP:IsCustomized(pack, key, field)
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    local o = s and s.overrides and s.overrides[key]
    if not o then return false end
    if field then return o[field] ~= nil end
    local p = self.packs[pack]
    local debuff = p and p.debuffs and p.debuffs[key]
    for k in pairs(o) do
        if k ~= "rev" and (not debuff or RP.DEBUFF_FIELDS[k] ~= nil) then return true end
    end
    return false
end

function RP:CountCustomized(pack, bossKey)
    local p = self.packs[pack]
    local n = 0
    if not p then return 0 end
    for key, ab in pairs(p.abilities) do
        if (not bossKey or ab.boss == bossKey) and self:IsCustomized(pack, key) then n = n + 1 end
    end
    return n
end

function RP:ResetAbility(pack, key)
    store(pack).overrides[key] = nil
    notify("reset", pack)
end

function RP:ResetBoss(pack, bossKey, debuffs)
    local p = self.packs[pack]
    if not p then return end
    local s = store(pack)
    for key, ab in pairs(debuffs and p.debuffs or p.abilities) do
        if ab.boss == bossKey then s.overrides[key] = nil end
    end
    notify(debuffs and "debuff" or "reset", pack)
end

function RP:ResetPack(pack)
    local s = store(pack)
    for id in pairs(s.customOff or {}) do self:SetAuraNever(id, false) end
    s.customOff = nil
    s.overrides = {}
    s.global = {}
    self:ApplyDebuffSwitches(pack)
    notify("reset", pack)
    notify("debuff", pack)
end

function RP:ForgetDiscovered(pack, bossKey)
    local s = store(pack)
    local p = self.packs[pack]
    if p and p.bosses[bossKey] then
        local keep = {}
        for _, key in ipairs(p.bosses[bossKey].abilities) do
            if p.abilities[key] then keep[#keep + 1] = key end
        end
        p.bosses[bossKey].abilities = keep
    end
    notify("reset", pack)
end

function RP:ForgetBoss(pack, bossKey)
    local p = self.packs[pack]
    if not p or not p.dynamic then return end
    self:ForgetDiscovered(pack, bossKey)
    local s = store(pack)
    if s.knownBosses then s.knownBosses[bossKey] = nil end
    p.bosses[bossKey] = nil
    for i, k in ipairs(p.bossOrder) do if k == bossKey then table.remove(p.bossOrder, i) break end end
    notify("reset", pack)
end

function RP:GetPacks()
    local list = {}
    for key, p in pairs(self.packs) do list[#list + 1] = p end
    table.sort(list, function(a, b) return (a.name or a.key) < (b.name or b.key) end)
    return list
end

function RP:GetBosses(pack)
    local p = self.packs[pack]
    local list = {}
    if not p then return list end
    for _, key in ipairs(p.bossOrder) do
        local boss = p.bosses[key]
        if boss and not (#p.bossOrder > 1 and (boss.name or ""):find("Training Dummy", 1, true)) then list[#list + 1] = boss end
    end
    return list
end

function RP:GetAbilities(pack, bossKey)
    local p = self.packs[pack]
    local list = {}
    local boss = p and p.bosses[bossKey]
    if not boss then return list end
    for _, key in ipairs(boss.abilities) do
        if p.abilities[key] then list[#list + 1] = p.abilities[key] end
    end
    return list
end

local MARKER = "rp:RegisterBoss(PACK"
local SOUNDS_MARKER = "rp:RegisterAuraSounds(PACK"

-- Pack discovery still runs each pack's setup code. This limits what that code can reach (Lua
-- libraries, game query functions, read-only C_ tables, constants and FojjiCore's registration
-- calls; no other globals, saved variables or aura API). It is not a security sandbox: a query
-- function can still do work and the code isn't time-limited. Declarative pack metadata replaces it.
local QUERY = { "^Get%u", "^Is%u", "^Has%u", "^Can%u", "^Unit%u", "^Find%u", "^Does%u" }
local function isQuery(name)
    if type(name) ~= "string" then return false end
    for _, pat in ipairs(QUERY) do if name:find(pat) then return true end end
    return false
end
local readOnlyCache = {}
local function readOnly(ns, anyFunction)
    if readOnlyCache[ns] then return readOnlyCache[ns] end
    local proxy = setmetatable({}, {
        __index = function(_, k)
            local v = ns[k]
            if type(v) == "function" then return (anyFunction or isQuery(k)) and v or nil end
            if type(v) == "table" then return readOnly(v, anyFunction) end
            return v
        end,
        __newindex = function() end,
    })
    readOnlyCache[ns] = proxy
    return proxy
end
local SAFE = {
    "pairs", "ipairs", "next", "select", "type", "tostring", "tonumber", "unpack", "error", "pcall", "xpcall", "assert",
    "rawget", "rawequal", "rawlen", "setmetatable", "getmetatable", "string", "table", "math", "bit",
    "format", "strsplit", "strtrim", "strjoin", "strlower", "strupper", "strfind", "strmatch", "strsub", "strlen", "gsub", "tinsert",
    "tremove", "wipe", "floor", "ceil", "max", "min", "abs", "sqrt", "random", "time", "date", "debugprofilestop", "issecretvalue",
    "tContains", "CopyTable", "Mixin", "CreateFromMixins", "tInvert", "strrep", "strbyte", "strchar", "strrev", "tostringall",
}
local safeLibs = {}
for _, k in ipairs(SAFE) do
    local v = _G[k]
    -- the Lua libraries (string, table, math, bit) keep all their functions
    if type(v) == "table" then safeLibs[k] = readOnly(v, true) else safeLibs[k] = v end
end

local function sandboxEnv(id, data)
    local rpProxy = {
        Get = function(_, ...) return RP:Get(...) end,
        RegisterPack = function(_, ...) return RP:RegisterPack(...) end,
        RegisterBoss = function(_, ...) return RP:RegisterBoss(...) end,
        RegisterDebuffs = function(_, ...) return RP:RegisterDebuffs(...) end,
        RegisterAuraSounds = function(_, ...) return RP:RegisterAuraSounds(...) end,
    }
    local noop = function() end
    local auraStub = { ScanEvents = noop, IsOptionsOpen = function() return false end, GetData = function() return nil end }
    local env = setmetatable({}, { __index = function(_, k)
        local v = safeLibs[k]
        if v ~= nil then return v end
        v = _G[k]
        -- game info only: query functions, read-only C_ namespaces and constants
        if type(v) == "function" then return isQuery(k) and v or nil end
        if type(v) == "table" and type(k) == "string" and (k:find("^C_%u") or k == "Enum") then return readOnly(v) end
        if (type(v) == "string" or type(v) == "number") and type(k) == "string" and k:find("^[%u_%d]+$") then return v end
        return nil
    end })
    env._G = env
    env.aura_env = { id = id, config = data.config or {}, cloneId = nil }
    env.FojjiCore = { RaidPacks = rpProxy }
    env.WeakAuras, env.ForeverAuras = auraStub, auraStub
    env.print = noop
    env.FojjiCoreDB, env.ForeverAurasSaved, env.WeakAurasSaved = {}, {}, {}
    env.C_Timer = { After = noop, NewTimer = function() return { Cancel = noop } end,
        NewTicker = function() return { Cancel = noop } end }
    env.hooksecurefunc = noop
    env.CreateFrame = function() return setmetatable({}, { __index = function() return noop end }) end
    env.GetTime = GetTime
    return env
end

-- an old pack build spoke "Interrupt" on every cast bar. Only that exact code is cleared, only in a
-- Fojji raid pack aura, and the old code is kept so it can be put back.
local function inFojjiPack(displays, data)
    local seen, parent = 0, data and data.parent
    while type(parent) == "string" and seen < 10 do
        if parent:find("^Fojji %- ") then return true end
        local up = displays[parent]
        parent = type(up) == "table" and up.parent or nil
        seen = seen + 1
    end
    return false
end
local function onlyStraySpeech(code)
    local rest = code:gsub("%-%-[^\n]*", "")
    rest = rest:gsub("[%w_%.:]*SpeakText%b()", "")
    rest = rest:gsub("^%s*function%s*%(%s*%)", ""):gsub("end%s*$", "")
    return not rest:find("%S")
end
local function repairStrayInterrupt(displays)
    local fixed = 0
    for id, data in pairs(displays) do
        local st = type(id) == "string" and type(data) == "table" and data.actions and data.actions.start
        if st and st.do_custom and type(st.custom) == "string"
            and (id:find("^%a+:%[%u+%]%[All%] Cast Bars$") or id:find("^%a+:%[%u+%]%[All%] Active Abilities$"))
            and st.custom:find("SpeakText") and st.custom:find('"Interrupt"', 1, true)
            and inFojjiPack(displays, data) and onlyStraySpeech(st.custom) then
            FojjiCoreDB.rpRepairBackup = FojjiCoreDB.rpRepairBackup or {}
            FojjiCoreDB.rpRepairBackup[id] = st.custom
            st.do_custom = false
            st.custom = ""
            fixed = fixed + 1
            if AuraAPI.Add and AuraAPI.IsAuraLoaded and AuraAPI.IsAuraLoaded(id) then pcall(AuraAPI.Add, data) end
        end
    end
    if fixed > 0 and Addon.Print then
        Addon.Print(("Fixed %d raid pack bar%s that said \"Interrupt\" on every cast."):format(fixed, fixed == 1 and "" or "s"))
    end
    return fixed
end

function RP:ScanInstalledPacks()
    if Addon.Hidden and Addon.Hidden.raidpacks then return 0 end
    local saved = Addon.AuraSaved or ForeverAurasSaved
    local displays = saved and saved.displays
    if not displays then return 0 end
    pcall(repairStrayInterrupt, displays)
    local n = 0
    local report = { auras = 0, found = 0, never = 0, failed = 0, fojji = 0 }
    self.lastScan = report
    for id, data in pairs(displays) do
        report.auras = report.auras + 1
        if type(id) == "string" and id:find("^Fojji %- ") then report.fojji = report.fojji + 1 end
        local init = type(data) == "table" and data.actions and data.actions.init
        local code = init and init.do_custom and init.custom
        local never = type(data) == "table" and type(data.load) == "table" and data.load.use_never
        local isPack = type(code) == "string" and ((code:find(MARKER, 1, true)
            and code:find("\n%s*[%w_.:]*rp:RegisterBoss%(PACK")) or (code:find(SOUNDS_MARKER, 1, true)
            and code:find("\n%s*[%w_.:]*rp:RegisterAuraSounds%(PACK")))
        if isPack then report.found = report.found + 1 end
        if isPack and never then report.never = report.never + 1 end
        if not never and isPack then
            local name, env, fn = "FojjiCore scan: " .. tostring(id), sandboxEnv(id, data), nil
            if setfenv and loadstring then
                fn = loadstring(code, name)
                if fn then setfenv(fn, env) end
            else
                fn = load(code, name, "t", env)
            end
            local ok = fn and pcall(fn)
            if ok then n = n + 1 else report.failed = report.failed + 1 end
        end
    end
    self.scanned = true
    return n
end

local scanFrame = CreateFrame("Frame")
scanFrame:RegisterEvent("PLAYER_LOGIN")
scanFrame:SetScript("OnEvent", function()
    if Addon.Hidden and Addon.Hidden.raidpacks then return end
    C_Timer.After(1, function() RP:ScanInstalledPacks() end)
end)

local SOUND_DIR = "Interface\\AddOns\\FojjiCore\\sound\\"
local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)

local function debuffKey(spellID) return "DEBUFF_" .. tostring(spellID) end
local function debuffOf(p, spellID)
    if not p then return nil end
    local key = p.debuffAlias and p.debuffAlias[spellID] or debuffKey(spellID)
    return p.debuffs[key], key
end
local function aliasDebuffs(p)
    local alias = {}
    for key, d in pairs(p.debuffs) do
        for _, id in ipairs(d.also or {}) do
            if not p.debuffs[debuffKey(id)] then alias[id] = key end
        end
    end
    p.debuffAlias = alias
end

local function normalizeSound(v)
    if type(v) ~= "string" or v == "" then return "none" end
    if v == "tts" or v == "none" or v:find("^cue:") or v:find("^lsm:") then return v end
    return "cue:" .. v
end

local function normalizeDebuffDefaults(d)
    local out = {}
    for field, fallback in pairs(RP.DEBUFF_FIELDS) do
        local v = d and d[field]
        if v == nil then v = fallback end
        out[field] = copy(v)
    end
    out.sound = normalizeSound(out.sound)
    return out
end

function RP:RegisterDebuffs(pack, bossKey, list)
    local p = ensurePack(pack)
    local boss = p.bosses[bossKey]
    if not boss or type(list) ~= "table" then return end
    local s = store(pack)
    for _, old in ipairs(boss.debuffs or {}) do
        if p.debuffs[old] and p.debuffs[old].boss == bossKey then p.debuffs[old] = nil end
    end
    boss.debuffs = {}
    boss.soundsAttached = p.auraSounds ~= nil and p.auraSounds[bossKey] == list or nil
    local reset = 0
    for _, d in ipairs(list) do
        if d.spellID then
            local key = debuffKey(d.spellID)
            local also
            if type(d.alsoSpellIDs) == "table" then
                also = {}
                for _, id in ipairs(d.alsoSpellIDs) do
                    if type(id) == "number" and id ~= d.spellID then also[#also + 1] = id end
                end
                if #also == 0 then also = nil end
            end
            p.debuffs[key] = {
                key = key, boss = bossKey, name = d.name or ("Spell " .. d.spellID), spellID = d.spellID, also = also,
                icon = d.icon, rev = d.rev or 1, note = d.note, mythic = d.mythic, role = d.role,
                row = (d.row == "important" or (d.defaults and d.defaults.group == "important")) and "important" or "debuffs",
                isDebuff = true, defaults = normalizeDebuffDefaults(d.defaults),
            }
            boss.debuffs[#boss.debuffs + 1] = key
            local o = s.overrides[key]
            if o and (o.rev or 1) < (d.rev or 1) then s.overrides[key] = nil; reset = reset + 1 end
        end
    end
    if reset > 0 and Addon.Print then
        Addon.Print(("%s updated: %d debuff sound%s reset to the new defaults."):format(p.name or pack, reset, reset == 1 and "" or "s"))
    end
    aliasDebuffs(p)
    RP:QueueAuraSoundRebuild()
    notify("debuffs", pack)
end

-- One list for the whole pack: every aura sound preset, each entry naming its boss. Entries for a
-- boss that isn't registered yet are held and attached when it registers. Keys stay "DEBUFF_<spellID>",
-- so settings saved through RegisterDebuffs carry over.
function RP:RegisterAuraSounds(pack, list)
    if type(pack) ~= "string" or type(list) ~= "table" then return false end
    local p = ensurePack(pack)
    local byBoss, order = {}, {}
    for _, d in ipairs(list) do
        if type(d) == "table" and d.spellID and type(d.boss) == "string" then
            if not byBoss[d.boss] then byBoss[d.boss] = {}; order[#order + 1] = d.boss end
            local t = byBoss[d.boss]
            t[#t + 1] = d
        end
    end
    p.auraSounds = byBoss
    for _, bossKey in ipairs(order) do
        if p.bosses[bossKey] then self:RegisterDebuffs(pack, bossKey, byBoss[bossKey]) end
    end
    return true
end

function RP:GetDebuffRow(pack, spellID)
    local d = debuffOf(self.packs[pack], spellID)
    return d and d.row or "debuffs"
end

function RP:GetDebuffs(pack, bossKey)
    local p = self.packs[pack]
    local list = {}
    local boss = p and p.bosses[bossKey]
    if not boss or not boss.debuffs then return list end
    for _, key in ipairs(boss.debuffs) do
        if p.debuffs[key] then list[#list + 1] = p.debuffs[key] end
    end
    return list
end

function RP:HasDebuff(pack, spellID)
    return debuffOf(self.packs[pack], spellID) ~= nil
end

function RP:CountCustomizedDebuffs(pack, bossKey)
    local p = self.packs[pack]
    local n = 0
    if not p then return 0 end
    for key, d in pairs(p.debuffs) do
        if (not bossKey or d.boss == bossKey) and self:IsCustomized(pack, key) then n = n + 1 end
    end
    return n
end

function RP:SoundPath(value)
    value = normalizeSound(value)
    local cue = value:match("^cue:(.+)$")
    if cue then return SOUND_DIR .. cue .. ".ogg" end
    local name = value:match("^lsm:(.+)$")
    if not (name and LSM) then return nil end
    local path = LSM:Fetch("sound", name, true)
    if path then return path end
    local plain = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    for _, known in ipairs(LSM:List("sound") or {}) do
        if known:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") == plain then return LSM:Fetch("sound", known, true) end
    end
    return nil
end

-- what a debuff's sound plays as a game aura sound: its sound file, or for a spoken word the voice
-- pack line, else a FojjiCore sound file of the same name. nil means it can't play that way.
local soundByName
function RP:VoiceLinePath(text)
    if type(text) ~= "string" or text == "" then return nil end
    local line = FojjiCore.GetVoiceLineFile and FojjiCore:GetVoiceLineFile(text)
    if line then return line end
    if not soundByName then
        soundByName = {}
        for _, name in ipairs(FojjiCore.SoundFiles or {}) do soundByName[name:lower()] = name end
    end
    local file = soundByName[text:lower()]
    return file and (SOUND_DIR .. file .. ".ogg") or nil
end

function RP:NativeSoundPath(pack, key)
    local value = normalizeSound(self:Get(pack, key, "sound"))
    if value ~= "tts" then return self:SoundPath(value) end
    return self:VoiceLinePath(self:Get(pack, key, "text"))
end

local NOT_VOICE = { ["alert5"] = true, ["cashregister"] = true, ["clicktts"] = true, ["fbiopenup"] = true, ["hallelujah"] = true,
    ["hothothot"] = true, ["leeroy"] = true, ["loudnoises"] = true, ["marioslide"] = true, ["newb"] = true, ["snooploot"] = true,
    ["snooplootman"] = true, ["theyaskmeme"] = true, ["uwu"] = true, ["zeldachest"] = true }

function RP:VoiceLines()
    local skip = {}
    if LSM then
        for name, path in pairs(LSM.HashTable and LSM:HashTable("sound") or {}) do
            if type(path) == "string" and (name:find("^fojjiMeme ") or (name:find("^fojji ") and not name:find("^fojji |c"))) then
                local file = path:match("([^\\/]+)%.ogg$")
                if file then skip[file:lower()] = true end
            end
        end
    end
    local seen, list = {}, {}
    local function offer(name)
        local low = name:lower()
        if seen[low] then return end
        seen[low] = true
        local path = self:VoiceLinePath(name)
        if path then list[#list + 1] = { name = name, path = path } end
    end
    for _, name in ipairs(FojjiCore.SoundFiles or {}) do
        local low = name:lower()
        if not (skip[low] or NOT_VOICE[low] or low:find("^ragnaros") or low:find("^0%d$")) then offer(name) end
    end
    for name in pairs(FojjiCore.voicePhraseFiles or {}) do offer(name) end
    table.sort(list, function(x, y) return x.name:lower() < y.name:lower() end)
    return list
end

function RP:SoundLabel(value, text)
    value = normalizeSound(value)
    if value == "none" then return "No sound" end
    if value == "tts" then return Addon.Tr("Speak: %s"):format((text and text ~= "") and text or "...") end
    return value:match("^cue:(.+)$") or value:match("^lsm:(.+)$") or value
end

function RP:PlaySoundValue(value, text, channel)
    value = normalizeSound(value)
    if value == "none" then return false end
    if value == "tts" then
        if text and text ~= "" and FojjiCore.Speak then return FojjiCore:Speak(text) end
        return false
    end
    local path = self:SoundPath(value)
    if path then return PlaySoundFile(path, channel or "Master") end
    return false
end

local lastPlayed = {}
function RP:PlayDebuffSound(pack, spellID, phase)
    if not self:GetGlobal(pack, "debuffSounds") then return end
    local d, key = debuffOf(self.packs[pack], spellID)
    if not key or not self:Get(pack, key, "enabled") then return end
    if (self:Get(pack, key, "when") or "apply") ~= (phase or "apply") then return end
    local own = tostring(pack) .. ":" .. key
    local mine = (d and d.spellID ~= spellID) and (own .. ":" .. tostring(spellID)) or own
    if self.auraSoundHandled and self.auraSoundHandled[mine] then return end
    local now = GetTime()
    if lastPlayed[own] and now - lastPlayed[own] < 1.5 then return end
    lastPlayed[own] = now
    local path = self:NativeSoundPath(pack, key)
    if not path then return false end
    return PlaySoundFile(path, self:GetGlobal(pack, "soundChannel") or "Master")
end

function RP:PreviewDebuffSound(pack, key)
    local path = self:NativeSoundPath(pack, key)
    local ok
    if path then
        local channel = self:GetGlobal(pack, "soundChannel") or "Master"
        ok = PlaySoundFile(path, channel)
        -- say so when the channel it plays on can't be heard
        local CV = { SFX = { "Sound_EnableSFX", "Sound_SFXVolume" }, Dialog = { "Sound_EnableDialog", "Sound_DialogVolume" },
            Music = { "Sound_EnableMusic", "Sound_MusicVolume" }, Ambience = { "Sound_EnableAmbience", "Sound_AmbienceVolume" } }
        local why
        if GetCVar then
            local c = CV[channel]
            local name = Addon.Translated and Addon.Tr(channel == "SFX" and "Sound Effects" or channel == "Dialog" and "Dialogue" or channel) or channel
            if GetCVar("Sound_EnableAllSound") == "0" then why = "Game sound is off"
            elseif (tonumber(GetCVar("Sound_MasterVolume")) or 1) <= 0 then why = "Master volume is at zero"
            elseif c and GetCVar(c[1]) == "0" then why = Addon.Tr("%s sound is off in your sound settings"):format(name)
            elseif c and (tonumber(GetCVar(c[2])) or 1) <= 0 then why = Addon.Tr("%s volume is at zero"):format(name) end
        end
        if Addon.Print then
            if why then Addon.Print(Addon.Tr("%s, so this sound can't be heard."):format(Addon.Tr(why)))
            elseif not ok then Addon.Print(Addon.Tr("Couldn't play %s."):format(tostring(path))) end
        end
        return ok
    end
    if Addon.Print then
        if self:Get(pack, key, "sound") == "none" then Addon.Print("This aura is set to No sound.")
        else Addon.Print("Nothing to play for this aura: pick a sound.") end
    end
    return false
end

local AddAuraSound = C_UnitAuras and C_UnitAuras.AddAuraSound
local RemoveAuraSound = C_UnitAuras and (C_UnitAuras.RemoveAuraSound or C_UnitAuras.RemovePrivateAuraAppliedSound)
local AddPrivateSound = C_UnitAuras and C_UnitAuras.AddPrivateAuraAppliedSound
RP.auraSoundIDs = RP.auraSoundIDs or {}
RP.auraSoundHandled = RP.auraSoundHandled or {}

local function restricted()
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then return true end
    if InCombatLockdown and InCombatLockdown() then return true end
    return false
end

function RP:RebuildAuraSounds()
    if not (AddAuraSound or AddPrivateSound) then return end
    if restricted() then self.auraSoundDirty = true return end
    self.auraSoundDirty = nil
    self.auraSoundSig = self.auraSoundSig or {}
    local want = {}
    -- a pack that names its instance only has its sounds registered while you're inside it
    local here = select(8, GetInstanceInfo())
    if issecretvalue and issecretvalue(here) then here = nil end
    for packKey, p in pairs(self.packs) do
        if self:GetGlobal(packKey, "debuffSounds") and (not p.instance or p.instance == here) then
            local channel = self:GetGlobal(packKey, "soundChannel") or "Master"
            for key, d in pairs(p.debuffs) do
                if self:Get(packKey, key, "enabled") then
                    local path = self:NativeSoundPath(packKey, key)
                    if path then
                        local remove = self:Get(packKey, key, "when") == "remove"
                        local own = tostring(packKey) .. ":" .. key
                        want[own] = { spellID = d.spellID, path = path, channel = channel, remove = remove,
                            sig = table.concat({ tostring(d.spellID), tostring(path), channel, remove and "r" or "a" }, "|") }
                        for _, id in ipairs(d.also or {}) do
                            if p.debuffAlias and p.debuffAlias[id] == key then
                                want[own .. ":" .. tostring(id)] = { spellID = id, path = path, channel = channel, remove = remove,
                                    sig = table.concat({ tostring(id), tostring(path), channel, remove and "r" or "a" }, "|") }
                            end
                        end
                    end
                end
            end
        end
    end
    for own, id in pairs(self.auraSoundIDs) do
        local w = want[own]
        if not w or w.sig ~= self.auraSoundSig[own] then
            if RemoveAuraSound then pcall(RemoveAuraSound, id) end
            self.auraSoundIDs[own], self.auraSoundSig[own], self.auraSoundHandled[own] = nil, nil, nil
        end
    end
    local trig = Enum and Enum.UnitAuraSoundTrigger
    for own, w in pairs(want) do
        if not self.auraSoundIDs[own] then
            local info = { spellID = w.spellID, unitToken = "player", soundFileName = w.path, outputChannel = w.channel }
            local ok, id
            if AddAuraSound then
                ok, id = pcall(AddAuraSound, w.remove and (trig and trig.Removed or 2) or (trig and trig.Added or 0), info)
                if ok and id then self.auraSoundHandled[own] = true end
            elseif not w.remove then
                ok, id = pcall(AddPrivateSound, info)
            end
            if ok and id then
                self.auraSoundIDs[own], self.auraSoundSig[own] = id, w.sig
            end
        end
    end
end

function RP:QueueAuraSoundRebuild()
    if self.auraSoundTimer then return end
    self.auraSoundTimer = C_Timer.NewTimer(0.5, function()
        self.auraSoundTimer = nil
        self:RebuildAuraSounds()
    end)
end

RP:RegisterCallback(function(reason, pack)
    if reason == "debuff" or reason == "reset" or reason == "set" then RP:QueueAuraSoundRebuild() end
end)

local soundFrame = CreateFrame("Frame")
soundFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
soundFrame:RegisterEvent("ENCOUNTER_END")
soundFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
soundFrame:SetScript("OnEvent", function(_, event)
    if Addon.Hidden and Addon.Hidden.raidpacks then return end
    if event == "PLAYER_REGEN_ENABLED" then
        if RP.auraSoundDirty then C_Timer.After(5.4, function() if RP.auraSoundDirty and not InCombatLockdown() then RP:QueueAuraSoundRebuild() end end) end
    elseif event == "PLAYER_ENTERING_WORLD" or RP.auraSoundDirty then RP:QueueAuraSoundRebuild() end
end)

local function updateLoad(d)
    if AuraAPI.UpdateLoadConditions then
        AuraAPI.UpdateLoadConditions(d)
    elseif AuraAPI.Add then
        AuraAPI.Add(d)
    end
end

local function packLeaves(pack)
    local p = RP.packs[pack]
    local out = {}
    if not (p and p.root and AuraAPI.GetData) then return out end
    local function walk(id, depth)
        local d = AuraAPI.GetData(id)
        if not d or depth > 8 then return end
        if d.controlledChildren then
            for _, cid in ipairs(d.controlledChildren) do walk(cid, depth + 1) end
        else
            out[#out + 1] = d
        end
    end
    walk(p.root, 0)
    return out
end

function RP:RestoreDemoLoads()
    if self.restoreTimer then self.restoreTimer:Cancel(); self.restoreTimer = nil end
    local bk = FojjiCoreDB and FojjiCoreDB.demoLoadBackup
    if not bk or not next(bk) then self.forcedPack = nil return end
    for id, load in pairs(bk) do
        local d = AuraAPI.GetData and AuraAPI.GetData(id)
        if d then
            if type(d.load) == "table" and type(load) == "table" then
                d.load.use_size = load.use_size
                d.load.use_zoneIds = load.use_zoneIds
                d.load.use_never = load.use_never
            else
                d.load = load
            end
            pcall(updateLoad, d)
        end
        bk[id] = nil
    end
    self.forcedPack = nil
end

function RP:RestoreLater(seconds)
    if self.restoreTimer then self.restoreTimer:Cancel() end
    self.restoreTimer = C_Timer.NewTimer(seconds or 1, function()
        self.restoreTimer = nil
        local pack = self.forcedPack
        if not pack then return end
        if self:IsDemoRunning(pack) or (self.IsViewing and self:IsViewing()) then return end
        local untilT = self.demoActive and self.demoActive[pack]
        if untilT and GetTime() < untilT then self:RestoreLater(untilT - GetTime() + 1) return end
        if InCombatLockdown and InCombatLockdown() then return end
        self:RestoreDemoLoads()
    end)
end

function RP:ForceDemoLoads(pack)
    if not FojjiCoreDB then return end
    if InCombatLockdown and InCombatLockdown() then return end
    if IsInInstance then
        local inside, kind = IsInInstance()
        if inside and kind == "raid" then return end
    end
    FojjiCoreDB.demoLoadBackup = FojjiCoreDB.demoLoadBackup or {}
    local bk = FojjiCoreDB.demoLoadBackup
    for _, d in ipairs(packLeaves(pack)) do
        if type(d.load) == "table" and (d.load.use_size == false or d.load.use_zoneIds == true) and bk[d.id] == nil then
            bk[d.id] = copy(d.load)
            d.load.use_size = nil
            d.load.use_zoneIds = nil
            pcall(updateLoad, d)
        end
    end
    if next(bk) then self.forcedPack = pack end
end

function RP:SetAuraNever(id, off)
    if InCombatLockdown and InCombatLockdown() then
        self.switchPending = self.switchPending or {}
        self.switchPending[id] = off and true or false
        self.switchDirty = true
        return false
    end
    local d = AuraAPI.GetData and AuraAPI.GetData(id)
    if not d or type(d.load) ~= "table" then return false end
    local want = off and true or nil
    if (d.load.use_never == true) ~= (off and true or false) then
        d.load.use_never = want
        pcall(updateLoad, d)
    end
    local bk = FojjiCoreDB and FojjiCoreDB.demoLoadBackup
    if bk and bk[id] then bk[id].use_never = want end
    return true
end

function RP:AuraExists(id)
    return (AuraAPI.GetData and AuraAPI.GetData(id)) ~= nil
end

function RP:CustomAlerts(pack, bossKey)
    local p = self.packs[pack]
    if not p then return {} end
    if not p.customScan then
        local list, locked = {}, {}
        p.customLocked = locked
        local tagPattern = "%[" .. pack:gsub("%p", "%%%0") .. "%]%[([^%]]+)%]"
        for _, d in ipairs(packLeaves(pack)) do
            local id = d.id
            if type(id) == "string" and id:sub(1, 3) ~= "CT:" then
                local tag = id:match(tagPattern)
                local boss = tag and tag ~= "All" and tag ~= "Tank" and tag:upper() or nil
                if boss and p.bosses[boss] then
                    local code = d.actions and d.actions.init and d.actions.init.custom or ""
                    local flag = type(code) == "string" and code:match("aura_env%.allowToggle%s*=%s*(%a+)") or nil
                    if flag ~= "false" then
                        local info = type(code) == "string" and code:match('aura_env%.alertInfo%s*=%s*"([^"]*)"') or nil
                        local parent = d.parent and AuraAPI.GetData(d.parent)
                        local anchor = parent and parent.anchorFrameType == "SELECTFRAME" and type(parent.anchorFrameFrame) == "string"
                            and parent.anchorFrameFrame:match("^WeakAuras:(.+)$") or nil
                        local where
                        for _, def in ipairs(RP.LAYOUT_ANCHORS or {}) do if def.id == anchor then where = def.name end end
                        list[#list + 1] = { id = id, boss = boss, name = id:match("%[[^%]]+%]%[[^%]]+%]%s*(.+)$") or id,
                            info = (info and info ~= "") and info or nil, where = where }
                    else
                        locked[id] = true
                    end
                end
            end
        end
        table.sort(list, function(a, b) return a.name < b.name end)
        p.customScan = list
    end
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    local off = s and s.customOff or {}
    local out = {}
    for _, it in ipairs(p.customScan) do
        if not bossKey or it.boss == bossKey then
            out[#out + 1] = { id = it.id, boss = it.boss, name = it.name, on = not off[it.id], info = it.info, where = it.where }
        end
    end
    return out
end

function RP:SetCustomAlert(pack, id, on)
    local listed = false
    for _, it in ipairs(self:CustomAlerts(pack)) do if it.id == id then listed = true end end
    if not listed then return false end
    local s = store(pack)
    s.customOff = s.customOff or {}
    s.customOff[id] = (not on) and true or nil
    self:SetAuraNever(id, not on)
    notify("set", pack)
    return true
end

function RP:ApplyLoadSwitches()
    if InCombatLockdown and InCombatLockdown() then self.switchDirty = true return end
    self.switchDirty = nil
    local pending = self.switchPending
    self.switchPending = nil
    for id, off in pairs(pending or {}) do self:SetAuraNever(id, off) end
    for pack, p in pairs(self.packs) do
        p.customScan = nil
        local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
        if s then
            for _, it in ipairs(self:CustomAlerts(pack)) do
                if not it.on then self:SetAuraNever(it.id, true) end
            end
            for id in pairs(s.customOff or {}) do
                if p.customLocked and p.customLocked[id] then
                    self:SetAuraNever(id, false)
                    s.customOff[id] = nil
                end
            end
        end
        for _, sw in ipairs(RP.DEBUFF_SWITCHES) do
            if self:GetGlobal(pack, sw.field) == false then self:SetAuraNever(sw.id:format(pack), true) end
        end
    end
end

function RP:QueueLoadSwitches()
    if self.switchTimer then self.switchTimer:Cancel() end
    self.switchTimer = C_Timer.NewTimer(2, function()
        self.switchTimer = nil
        if InCombatLockdown and InCombatLockdown() then self.switchDirty = true return end
        if self.ReapplyLayout then pcall(self.ReapplyLayout, self) end
        if self.ReapplyStyle then pcall(self.ReapplyStyle, self) end
        self:ApplyLoadSwitches()
        notify("set")
    end)
end

function RP:SetDemoState(pack, bossKey, running, source)
    self.demo[pack] = self.demo[pack] or {}
    self.demo[pack][bossKey] = running and (source or "pack") or nil
    if running then
        if self.restoreTimer then self.restoreTimer:Cancel(); self.restoreTimer = nil end
    elseif self.forcedPack then
        self:RestoreLater(2)
    end
    notify("demo", pack)
end

function RP:IsDemoRunning(pack, bossKey)
    local d = self.demo[pack]
    if not d then return false end
    if bossKey then return d[bossKey] and true or false end
    return next(d) ~= nil or (self.demoQueue and self.demoQueue[pack] ~= nil)
end

function RP:IsControllerDemo(pack, bossKey)
    local d = self.demo[pack]
    return d and d[bossKey] == "pack" or false
end

RP.DEMO_AURA = "Fojji - Raid Pack Anchors [Forever]"

function RP:DemoAura()
    local demo = FojjiCore.RaidDemo
    if type(demo) ~= "table" or type(demo.raids) ~= "table" then return nil end
    if AuraAPI and AuraAPI.IsAuraLoaded and not AuraAPI.IsAuraLoaded(demo.id or RP.DEMO_AURA) then return nil end
    return demo
end

function RP:DemoBosses(pack, includePreviewOnly)
    local demo = self:DemoAura()
    local p = self.packs[pack]
    local keys, seen = {}, {}
    for _, raid in ipairs(demo and demo.raids or {}) do
        if raid.pack == pack then
            for _, boss in ipairs(raid.bosses or {}) do
                local b = p and p.bosses and p.bosses[boss.key]
                local own = b and b.hasDemo
                local ok = includePreviewOnly or own == true or (own == nil and boss.demo ~= false)
                if ok and not seen[boss.key] then
                    seen[boss.key] = true
                    keys[#keys + 1] = boss.key
                end
            end
        end
    end
    for _, b in ipairs(p and self:GetBosses(pack) or {}) do
        if b.hasDemo == true and not seen[b.key] then
            seen[b.key] = true
            keys[#keys + 1] = b.key
        end
    end
    return keys
end

function RP:IconFor(pack, key, count)
    local p = self.packs[pack]
    local ab = p and p.abilities[key]
    local v = count and self:GetFor(pack, key, "icon", count, true)
    if v == nil then v = self:Get(pack, key, "icon", true) end
    if type(v) == "string" and v ~= "" then
        local n = tonumber(v)
        if n then
            local t = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(n)
            return t or n
        end
        return v
    end
    if ab and ab.icon and ab.icon ~= "" then return ab.icon end
    local id = ab and tonumber(ab.spellID)
    return id and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) or 134400
end

function RP:PreviewAbility(pack, key, count, quiet)
    local p = self.packs[pack]
    local ab = p and p.abilities[key]
    if not ab or not AuraAPI or not AuraAPI.ScanEvents then return false end
    local say = quiet and function() end or Addon.Print or print
    if (IsEncounterInProgress and IsEncounterInProgress()) or (InCombatLockdown and InCombatLockdown()) then
        say("Preview is not available in combat.")
        return false
    end
    if not self:DemoAura() then
        say(Addon.Tr("Previews are played by the %s aura. Import it (or enable it) and try again - it can stay loaded everywhere."):format("|cFFfbff6d" .. RP.DEMO_AURA .. "|r"))
        return false
    end
    local found = false
    for _, bossKey in ipairs(self:DemoBosses(pack, true)) do
        if bossKey == ab.boss then found = true end
    end
    if not found then
        say(Addon.Tr("%s isn't in your %s aura - import its latest version."):format((p.bosses[ab.boss] and p.bosses[ab.boss].name) or ab.boss, RP.DEMO_AURA))
        return false
    end
    local mapped = ab.duration and self:GetDurationMap(pack, ab.boss, ab.duration)
    if mapped then key = mapped end
    if self.StopTimerPreview then self:StopTimerPreview() end
    self:StopDemo(pack)
    self:ForceDemoLoads(pack)
    self:RestoreLater(32)
    self.demoQueue = self.demoQueue or {}
    self.demoQueue[pack] = {
        C_Timer.NewTimer(0.2, function()
            if self.demoQueue then self.demoQueue[pack] = nil end
            self.demoActive = self.demoActive or {}
            self.demoActive[pack] = GetTime() + 30
            AuraAPI.ScanEvents("WA_FJI_DEMO", ab.boss, 0, key, count or 1)
        end),
    }
    notify("demo", pack)
    return true
end

function RP:StopDemo(pack)
    if self.demoActive then self.demoActive[pack] = nil end
    if self.demoQueue and self.demoQueue[pack] then
        for _, t in ipairs(self.demoQueue[pack]) do t:Cancel() end
        self.demoQueue[pack] = nil
    end
    if AuraAPI and AuraAPI.ScanEvents then
        AuraAPI.ScanEvents("WA_FJI_DEMO_STOP")
    end
    if self.forcedPack then self:RestoreLater(1) end
    notify("demo", pack)
end

function RP:StartDemo(pack, bossKey, length)
    local p = self.packs[pack]
    if not p or not AuraAPI or not AuraAPI.ScanEvents then return false end
    local say = Addon.Print or print
    if IsEncounterInProgress and IsEncounterInProgress() then
        say("Demo is not available during an encounter.")
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        say("Demo is not available in combat.")
        return false
    end
    if not self:DemoAura() then
        say(Addon.Tr("Demos are played by the %s aura. Import it (or enable it) and try again - it can stay loaded everywhere."):format("|cFFfbff6d" .. RP.DEMO_AURA .. "|r"))
        return false
    end
    local keys = self:DemoBosses(pack)
    if #keys == 0 then
        say(Addon.Tr("%s has no demo timings in your %s aura - import its latest version."):format(p.name or pack, RP.DEMO_AURA))
        return false
    end
    if bossKey and bossKey ~= "ALL" then
        local found = false
        for _, key in ipairs(keys) do if key == bossKey then found = true end end
        if not found then
            local b = p.bosses and p.bosses[bossKey]
            say(Addon.Tr("%s has no demo timings yet."):format((b and b.name) or bossKey))
            return false
        end
        keys = { bossKey }
    end
    self:StopDemo(pack)
    if self.StopTimerPreview then self:StopTimerPreview() end
    length = length or 90
    self:ForceDemoLoads(pack)
    self:RestoreLater(#keys * (length + 3) + 6)
    self.demoQueue = self.demoQueue or {}
    local queue = {}
    self.demoQueue[pack] = queue
    for i, key in ipairs(keys) do
        queue[#queue + 1] = C_Timer.NewTimer((i - 1) * (length + 3) + 0.2, function()
            if (InCombatLockdown and InCombatLockdown()) or (IsEncounterInProgress and IsEncounterInProgress()) then
                self:StopDemo(pack)
                return
            end
            self.demoActive = self.demoActive or {}
            self.demoActive[pack] = GetTime() + length + 5
            AuraAPI.ScanEvents("WA_FJI_DEMO", key, length)
        end)
    end
    queue[#queue + 1] = C_Timer.NewTimer((#keys - 1) * (length + 3) + 0.5, function()
        if self.demoQueue then self.demoQueue[pack] = nil end
        notify("demo", pack)
    end)
    notify("demo", pack)
    return true
end

local restoreFrame = CreateFrame("Frame")
restoreFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
restoreFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
restoreFrame:RegisterEvent("ENCOUNTER_START")
restoreFrame:RegisterEvent("LOADING_SCREEN_ENABLED")
restoreFrame:RegisterEvent("PLAYER_LEAVING_WORLD")
restoreFrame:SetScript("OnEvent", function(self, event)
    if event ~= "PLAYER_ENTERING_WORLD" and ((RP.demoQueue and next(RP.demoQueue))
        or (RP.demoActive and next(RP.demoActive)) or (RP.demo and next(RP.demo))) then
        local stop = {}
        for pack in pairs(RP.demoQueue or {}) do stop[pack] = true end
        for pack, untilT in pairs(RP.demoActive or {}) do if GetTime() < untilT then stop[pack] = true end end
        for pack, d in pairs(RP.demo or {}) do if type(d) == "table" and next(d) then stop[pack] = true end end
        for pack in pairs(stop) do RP:StopDemo(pack) end
    end
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        C_Timer.After(3, function() RP:RestoreDemoLoads() end)
    elseif RP.forcedPack and not RP:IsDemoRunning(RP.forcedPack) then
        RP:RestoreDemoLoads()
    end
end)

local switchFrame = CreateFrame("Frame")
switchFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
switchFrame:RegisterEvent("PLAYER_LOGIN")
switchFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        for _, saved in pairs(FojjiCoreDB and FojjiCoreDB.raidPacks or {}) do
            if type(saved) == "table" then
                saved.discovered = nil
                if type(saved.knownBosses) == "table" then saved.knownBosses.LEARN = nil end
                if type(saved.global) == "table" then saved.global.showUnknown, saved.global.autoDiscover, saved.global.demoLength, saved.global.liveTimers, saved.global.liveAlerts = nil, nil, nil, nil, nil end
            end
            for _, o in pairs(type(saved) == "table" and saved.overrides or {}) do
                if type(o) == "table" then
                    o.ringSize = nil
                    for _, v in ipairs(type(o.variants) == "table" and o.variants or {}) do
                        if type(v.set) == "table" then v.set.ringSize = nil end
                    end
                end
            end
        end
        if FojjiCoreDB and type(FojjiCoreDB.raidPacksAll) == "table" then
            local all = FojjiCoreDB.raidPacksAll
            all.liveTimers, all.liveAlerts = nil, nil
        end
        if FojjiCoreDB and type(FojjiCoreDB.raidPacks) == "table" and not FojjiCoreDB.raidKeysCleared then
            for _, old in ipairs({ "FH", "MH", "VA", "fojji.forever.hyjal" }) do FojjiCoreDB.raidPacks[old] = nil end
            FojjiCoreDB.raidKeysCleared = true
        end
        RP:QueueLoadSwitches()
    else
        if RP.switchDirty then RP:QueueLoadSwitches() end
        if RP.forcedPack and not RP:IsDemoRunning(RP.forcedPack) then RP:RestoreLater(1) end
    end
end)

RP.HandlesGossip = true

local function instanceID()
    local id = select(8, GetInstanceInfo())
    if issecretvalue and issecretvalue(id) then return nil end
    return id
end

function RP:PackForInstance(id)
    if not id then return nil end
    for key, p in pairs(self.packs) do
        if p.instance and p.instance == id then return key, p end
    end
end

local function npcID()
    local guid = UnitGUID and UnitGUID("npc")
    if not guid or (issecretvalue and issecretvalue(guid)) then return nil end
    local id = select(6, strsplit("-", guid))
    return tonumber(id)
end

function RP:CountLearnedGossip(pack)
    local s = FojjiCoreDB and FojjiCoreDB.raidPacks and FojjiCoreDB.raidPacks[pack]
    local n = 0
    for _ in pairs(s and s.gossipLearned or {}) do n = n + 1 end
    return n
end

function RP:ForgetGossip(pack)
    store(pack).gossipLearned = nil
    notify("set", pack)
end

local gossipFrame = CreateFrame("Frame")
gossipFrame:RegisterEvent("GOSSIP_SHOW")
gossipFrame:SetScript("OnEvent", function()
    if Addon.Hidden and Addon.Hidden.raidpacks then return end
    if not C_GossipInfo or not C_GossipInfo.GetOptions then return end
    if IsShiftKeyDown() then return end
    local pack, p = RP:PackForInstance(instanceID())
    if not pack or not RP:GetGlobal(pack, "autoGossip") then return end
    if C_GossipInfo.GetNumAvailableQuests and (C_GossipInfo.GetNumAvailableQuests() or 0) > 0 then return end
    if C_GossipInfo.GetNumActiveQuests and (C_GossipInfo.GetNumActiveQuests() or 0) > 0 then return end
    local options = C_GossipInfo.GetOptions()
    if not options or #options == 0 then return end
    local blocked = {}
    for _, id in ipairs(p.gossip and p.gossip.blocked or {}) do blocked[id] = true end
    for _, o in ipairs(options) do
        if blocked[o.gossipOptionID] then return end
    end
    local s = store(pack)
    local npc = npcID()
    local pick = options[1].gossipOptionID
    local learned = npc and s.gossipLearned and s.gossipLearned[npc]
    if learned then
        for _, o in ipairs(options) do if o.gossipOptionID == learned then pick = learned end end
    end
    RP.autoPicking = true
    C_GossipInfo.SelectOption(pick)
    RP.autoPicking = false
    if Addon.Print and not RP.gossipHinted then
        RP.gossipHinted = true
        Addon.Print("Auto gossip picked an option for you (hold SHIFT to skip it, /fc -> Raid Packs -> Pack settings).")
    end
end)

if C_GossipInfo and C_GossipInfo.SelectOption and hooksecurefunc and not (Addon.GamepadUI and Addon.GamepadUI()) then
    hooksecurefunc(C_GossipInfo, "SelectOption", function(optionID)
        if RP.autoPicking then return end
        local pack = RP:PackForInstance(instanceID())
        local npc = npcID()
        if not pack or not npc or type(optionID) ~= "number" then return end
        local s = store(pack)
        s.gossipLearned = s.gossipLearned or {}
        s.gossipLearned[npc] = optionID
    end)
end

RP.HandlesCinematics = true

local cinematicFrame = CreateFrame("Frame")
cinematicFrame:RegisterEvent("CINEMATIC_START")
cinematicFrame:RegisterEvent("PLAY_MOVIE")
cinematicFrame:SetScript("OnEvent", function(_, event)
    if Addon.Hidden and Addon.Hidden.raidpacks then return end
    local pack = RP:PackForInstance(instanceID())
    if not pack or not RP:GetGlobal(pack, "skipCinematics") then return end
    if event == "CINEMATIC_START" then
        if CinematicFrame_CancelCinematic then CinematicFrame_CancelCinematic() end
    elseif MovieFrame then
        if MovieFrame_StopMovie then MovieFrame_StopMovie(MovieFrame) else MovieFrame:Hide() end
    end
end)

local function serialize(v)
    local t = type(v)
    if t == "string" then return (string.format("%q", v):gsub("\\\n", "\\n")) end
    if t == "number" then
        if v == math.floor(v) then return tostring(v) end
        return (string.format("%.3f", v):gsub("0+$", ""):gsub("%.$", ""))
    end
    if t ~= "table" then return tostring(v) end
    local keys = {}
    for k in pairs(v) do keys[#keys + 1] = k end
    table.sort(keys, function(a, b)
        if type(a) ~= type(b) then return type(a) == "number" end
        return a < b
    end)
    local out = {}
    if #v == #keys then
        for i = 1, #v do out[i] = serialize(v[i]) end
    else
        for _, k in ipairs(keys) do
            local ks = (type(k) == "string" and k:match("^[%a_][%w_]*$")) and k or ("[" .. serialize(k) .. "]")
            out[#out + 1] = ks .. "=" .. serialize(v[k])
        end
    end
    return "{" .. table.concat(out, ",") .. "}"
end

function RP:ExportDefaults(pack)
    local p = self.packs[pack]
    if not p then return nil end
    local s = store(pack)
    local overrides = {}
    for key, o in pairs(s.overrides) do
        local t = {}
        for field, v in pairs(o) do if field ~= "rev" then t[field] = copy(v) end end
        if next(t) then overrides[key] = t end
    end
    local data = {
        pack = pack, packVersion = p.version,
        exported = date and date("%Y-%m-%d %H:%M") or nil,
        global = copy(s.global), overrides = overrides, durationMap = copy(s.durationMap or {}),
        castTimes = copy(s.castTimes or {}),
    }
    local text = "return" .. serialize(data)
    FojjiCoreDB.exports = FojjiCoreDB.exports or {}
    FojjiCoreDB.exports[pack] = text
    return text
end

-- Read only the literal data written by ExportDefaults. Never run pasted Lua.
do
    local function decode(text)
        local i, remaining = 1, 30000
        local function peek()
            i = text:match("^%s*()", i)
            return text:sub(i, i)
        end
        local function take(c)
            if peek() ~= c then return false end
            i = i + 1
            return true
        end
        local escapes = { n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\" }
        local function quoted()
            local buf = {}
            i = i + 1
            while true do
                local j = assert(text:find('["\\]', i))
                buf[#buf + 1] = text:sub(i, j - 1)
                i = j + 1
                if text:sub(j, j) == '"' then break end
                local digits = text:match("^%d%d?%d?", i)
                if digits then
                    buf[#buf + 1] = string.char(tonumber(digits))
                    i = i + #digits
                else
                    buf[#buf + 1] = assert(escapes[text:sub(i, i)])
                    i = i + 1
                end
            end
            local s = table.concat(buf)
            assert(#s <= 4096 and not s:find("%z"))
            return s
        end
        local function value(depth)
            remaining = remaining - 1
            assert(remaining >= 0 and depth <= 12)
            local c = peek()
            if c == '"' then return quoted() end
            if c == "{" then
                i = i + 1
                local t, index = {}, 0
                while not take("}") do
                    local key, after = text:match("^([%a_][%w_]*)%s*=()", i)
                    if key then
                        i = after
                    elseif take("[") then
                        key = value(depth + 1)
                        assert((type(key) == "number" or type(key) == "string") and take("]") and take("="))
                    else
                        index = index + 1
                        key = index
                    end
                    assert(t[key] == nil)
                    t[key] = value(depth + 1)
                    if not take(",") then assert(take("}")); break end
                end
                return t
            end
            if text:sub(i, i + 3) == "true" then i = i + 4; return true end
            if text:sub(i, i + 4) == "false" then i = i + 5; return false end
            local token = assert(text:match("^[%d.eE+%-]+", i))
            local n = tonumber(token)
            assert(n and math.abs(n) < 1e15)
            i = i + #token
            return n
        end
        i = assert(text:match("^%s*return%s*()", i))
        local data = value(0)
        assert(type(data) == "table" and peek() == "")
        return data
    end

    local function array(t, limit)
        assert(type(t) == "table")
        local n = 0
        for k in pairs(t) do
            assert(type(k) == "number" and k >= 1 and k <= limit and k == math.floor(k))
            n = n + 1
        end
        assert(#t == n)
        for j = 1, n do assert(t[j] ~= nil) end
        return n
    end

    local function range(v, lo, hi)
        return type(v) == "number" and v >= lo and v <= hi
    end
    local function colour(v)
        local n = array(v, 4)
        assert(n >= 3)
        for i = 1, n do assert(range(v[i], 0, 1)) end
    end
    local function sounds(list)
        for i = 1, array(list, 6) do
            local e = list[i]
            assert(type(e) == "table" and (e.mode == "file" or e.mode == "voice"))
            assert((e.from == "start" or e.from == "end") and range(e.at, 0, 30))
            assert((e.text == nil or type(e.text) == "string") and (e.file == nil or type(e.file) == "string"))
            for k in pairs(e) do assert(k == "from" or k == "mode" or k == "at" or k == "text" or k == "file") end
        end
    end
    local ranges = {
        alpha = {0,1}, pwAlpha = {0,1}, timerAlpha = {0,1}, displayTime = {0,60}, soundDelay = {0,10},
        emphasizeAt = {3,30}, emphasizeAllAt = {3,30}, timerShowFrom = {0,120}, countdownFrom = {3,10},
        pwt = {1,30}, pwAudioAt = {0.5,30},
    }
    local modes = { barColorMode = 3, emphColorMode = 2, pwAudio = 2, castAudio = 2, endAudioMode = 2 }
    local channels = { Master = true, SFX = true, Dialog = true, Music = true, Ambience = true }
    local colours = { barColor = true, emphColor = true, ringColor = true, pwRingColor = true,
        textColor = true, pwTextColor = true, castColor = true }
    local function fields(t, defaults)
        for k, v in pairs(t) do
            local limit = ranges[k]
            assert(defaults[k] ~= nil)
            if colours[k] then
                if v ~= false or defaults[k] ~= false then colour(v) end
            elseif k == "typeColors" and v ~= false then
                assert(type(v) == "table")
                for kind, rgb in pairs(v) do assert(type(kind) == "string"); colour(rgb) end
            elseif k == "sounds" then sounds(v)
            elseif k == "soundChannel" then assert(channels[v])
            elseif k == "when" then assert(v == "apply" or v == "remove")
            elseif modes[k] then assert(range(v, 1, modes[k]) and v == math.floor(v))
            elseif limit then assert(range(v, limit[1], limit[2]))
            elseif k == "icon" and type(v) == "number" then assert(range(v, 1, 2147483647))
            else assert(type(v) == type(defaults[k])) end
        end
    end

    local function checkOverride(o, entry)
        assert(type(o) == "table")
        local off, variants = o.off, o.variants
        o.off, o.variants = nil, nil
        fields(o, entry.isDebuff and RP.DEBUFF_FIELDS or RP.FIELDS)
        if off ~= nil then
            assert(not entry.isDebuff and type(off) == "boolean")
            o.off = off
        end
        if variants ~= nil then
            assert(not entry.isDebuff)
            for i = 1, array(variants, 256) do
                local v = variants[i]
                assert(type(v) == "table" and type(v.casts) == "string" and type(v.set) == "table")
                for k in pairs(v) do assert(k == "casts" or k == "set") end
                v.casts = assert(RP:CleanCasts(v.casts))
                fields(v.set, RP.FIELDS)
            end
            o.variants = variants
        end
        o.rev = entry.rev or 1
    end


    local allowed = { pack = true, packVersion = true, exported = true, global = true, overrides = true,
        durationMap = true, castTimes = true, discovered = true }
    local function checkPack(p, data)
        for k in pairs(data) do assert(allowed[k]) end
        assert(data.exported == nil or type(data.exported) == "string")
        assert(data.packVersion == nil or type(data.packVersion) == "string" or type(data.packVersion) == "number")
        -- Older exports included discovery history. It is local to the player.
        assert(data.discovered == nil or type(data.discovered) == "table")
        fields(data.global, RP.GLOBAL_FIELDS)
        local options, alerts, debuffs, times = 0, 0, 0, 0
        for _ in pairs(data.global) do options = options + 1 end
        for key, o in pairs(data.overrides) do
            local entry = entryOf(p, key)
            if not entry then return nil, "An ability is missing. Check that both players have the same pack version." end
            checkOverride(o, entry)
            if entry.isDebuff then debuffs = debuffs + 1 else alerts = alerts + 1 end
        end
        for key, seconds in pairs(data.castTimes) do
            assert((type(key) == "string" or type(key) == "number") and range(seconds, 0, 86400))
            times = times + 1
        end
        for boss, map in pairs(data.durationMap) do
            assert(type(boss) == "string" or type(boss) == "number")
            for seconds, key in pairs(map) do
                assert(range(tonumber(seconds), 0, 86400))
                assert(key == false or type(key) == "string" or type(key) == "number")
                times = times + 1
            end
        end
        local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end
        local summary = Addon.Tr("Replace saved settings for %s?"):format(p.name or data.pack) .. "\n\n"
        if options + alerts + debuffs + times == 0 then
            summary = summary .. Addon.Tr("This export is empty. Importing it clears this pack's saved options, alerts, debuff sounds and timings.")
        else
            summary = summary .. table.concat({ count(options, "option", "options"), count(alerts, "ability", "abilities"),
                count(debuffs, "debuff", "debuffs"), count(times, "timing", "timings") }, "  ·  ")
                .. "\nSettings missing from the export will be cleared."
        end
        if p.version and data.packVersion and tostring(data.packVersion) ~= tostring(p.version) then
            summary = summary .. "\nThis export is from a different pack version."
        end
        return data, summary
    end

    local function readImport(pack, text)
        local p = RP.packs[pack]
        if not p then return nil, "Select an installed raid pack first." end
        if restricted() then return nil, "Import pack settings after combat ends." end
        if type(text) ~= "string" or #text > 524288 then return nil, "This export is too large." end
        local ok, data = pcall(decode, text)
        if not ok or type(data.pack) ~= "string" then return nil, "Paste the full export from Raid Packs > Pack settings." end
        if data.pack ~= pack then return nil, "These settings belong to a different raid pack." end
        local valid, result, summary = pcall(checkPack, p, data)
        if not valid then return nil, "Invalid or incomplete pack settings. Copy the full export and try again." end
        return result, summary
    end

    function RP:ReviewImport(pack, text)
        local data, message = readImport(pack, text)
        if data then return message end
        return nil, message
    end

    function RP:ImportDefaults(pack, text)
        -- Recheck the installed pack and combat state after confirmation.
        local data, err = readImport(pack, text)
        if not data then return nil, err end
        local s = store(pack)
        s.global, s.overrides = data.global, data.overrides
        s.durationMap, s.castTimes = data.durationMap, data.castTimes
        for key, ab in pairs(self.packs[pack].abilities) do
            ab.castTime = ab.packCastTime or s.castTimes[key]
        end
        self:ApplyDebuffSwitches(pack)
        notify("reset", pack)
        notify("debuff", pack)
        return true
    end
end

function RP:TimelineOff()
    local v = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("encounterTimelineEnabled")
    return v == "0"
end
