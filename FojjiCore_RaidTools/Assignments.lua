local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local AM = {}
Addon.Assignments = AM
FojjiCore = FojjiCore or {}
FojjiCore.Assignments = AM

local K
local function kit() K = K or Addon.UIKit; return K end
local function say(msg) if Addon.Print then Addon.Print(msg) else print("FojjiCore: " .. msg) end end
local function trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function readable(v) if issecretvalue and issecretvalue(v) then return nil end return v end

local TEX = "Interface\\AddOns\\FojjiCore\\textures\\DungeonJournal\\"
local MARK = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local PREFIX = "FJAM"

local function db()
    FojjiCoreDB = FojjiCoreDB or {}
    local d = FojjiCoreDB.assignments
    if type(d) ~= "table" then d = {}; FojjiCoreDB.assignments = d end
    d.plans = d.plans or {}
    d.accept = d.accept or "lead"
    if d.autoShow == nil then d.autoShow = true end
    d.win = d.win or {}
    return d
end
AM.DB = db

local callbacks = {}
function AM:OnChange(fn) callbacks[#callbacks + 1] = fn end

local function fireAuras(event, encounterID, key)
    local api = Addon.AuraAPI or _G.WeakAuras
    if api and api.ScanEvents then pcall(api.ScanEvents, event, encounterID, key) end
end

local function changed(plan)
    for i = 1, #callbacks do pcall(callbacks[i], plan) end
    if plan then fireAuras("FOJJI_ASSIGNMENTS", plan.encounterID, plan.key) end
end
AM.Changed = changed

local function me() return (UnitName("player")) end

AM.COLORS = {
    { 1.00, 0.30, 0.30 }, { 1.00, 0.62, 0.20 }, { 1.00, 0.90, 0.25 }, { 0.35, 0.90, 0.40 },
    { 0.30, 0.75, 1.00 }, { 0.70, 0.45, 1.00 }, { 1.00, 0.45, 0.80 }, { 0.95, 0.95, 0.95 },
}
AM.STAMPS = {
    { 1, "Star" }, { 2, "Circle" }, { 3, "Diamond" }, { 4, "Triangle" }, { 5, "Moon" }, { 6, "Square" }, { 7, "Cross" }, { 8, "Skull" },
    { "aoe", "Area" }, { "warn", "Warning" }, { "heal", "Healer" }, { "shield", "Tank" }, { "swords", "Melee" },
    { "eye", "Watch" }, { "flag", "Flag" }, { "arrow", "Arrow" }, { "question", "Question" },
    { "w1", "World marker: Star" }, { "w2", "World marker: Circle" }, { "w3", "World marker: Diamond" }, { "w4", "World marker: Triangle" },
    { "w5", "World marker: Moon" }, { "w6", "World marker: Square" }, { "w7", "World marker: Cross" }, { "w8", "World marker: Skull" },
}
local function worldMark(i)
    return type(i) == "string" and tonumber(i:match("^w([1-8])$")) or nil
end
AM.WorldMark = worldMark
AM.WORLD_COLOR = {
    { 1.00, 0.92, 0.30 }, { 1.00, 0.58, 0.15 }, { 0.75, 0.35, 1.00 }, { 0.25, 0.95, 0.35 },
    { 0.80, 0.88, 1.00 }, { 0.25, 0.65, 1.00 }, { 1.00, 0.25, 0.20 }, { 0.95, 0.95, 0.95 },
}
local function stampTexture(i)
    if type(i) == "number" then return MARK .. i end
    local world = worldMark(i)
    if world then return MARK .. world end
    return TEX .. "mark-" .. tostring(i)
end
AM.StampTexture = stampTexture

local ROLE_TOKENS = { Tank = { 0.45, 0.65, 1 }, Healer = { 0.35, 0.95, 0.45 }, Melee = { 1, 0.45, 0.35 }, Ranged = { 1, 0.8, 0.3 } }
AM.ROLE_TOKENS = ROLE_TOKENS

local raidCache

local function mapName(mapID)
    local info = mapID and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    return info and info.name
end

local function floorsOf(mapID)
    local floors = {}
    if not mapID or not C_Map then return floors end
    local gid = C_Map.GetMapGroupID and C_Map.GetMapGroupID(mapID)
    local members = gid and C_Map.GetMapGroupMembersInfo and C_Map.GetMapGroupMembersInfo(gid)
    if type(members) == "table" and #members > 0 then
        for _, m in ipairs(members) do floors[#floors + 1] = { mapID = m.mapID, name = m.name } end
    else
        floors[1] = { mapID = mapID, name = mapName(mapID) }
    end
    return floors
end
AM.FloorsOf = floorsOf

local ROOMS = "Interface\\AddOns\\FojjiCore\\textures\\RaidMaps\\"
local PICTURES = {
    bandalar = { { "HyjalBandalar", "Boss room" } },
    oldgloomlurker = { { "HyjalOldGloomlurker", "Boss room" } },
    timelostbattalion = { { "HyjalTimeLostBattalion", "Boss room" } },
    sylvestrisdusksong = { { "HyjalSylvestrisDusksong", "Boss room" } },
    anarachillwind = { { "HyjalAnaraChillwind", "Boss room" } },
    elderminderel = { { "HyjalElderMinderel", "Boss room" } },
    trackerstillwind = { { "HyjalTrackerStillwind", "Boss room" } },
    ancientofdecay = { { "HyjalAncientOfDecay", "Boss room" }, { "HyjalAncientOfDecayArena", "Full arena" } },
    gharalistheabyssal = { { "HyjalGharalisTheAbyssal", "Boss room" } },
    kathristhehaunted = { { "HyjalKathrisTheHaunted", "Boss room" }, { "HyjalKathrisTheHauntedArena", "Full arena" } },
    councilofthorns = { { "HyjalCouncilOfThorns", "Boss room" } },
    nythusthedreambound = { { "HyjalNythusTheDreambound", "Boss room" } },
    thewildking = { { "HyjalTheWildKing", "Boss room" } },
    onyxia = { { "OnyxiaFront", "Front view" }, { "OnyxiaSide", "Side view" } },
    chillhowl = { { "BarrowChillhowl", "Boss room" } },
    wellofsorrow = { { "BarrowWellOfSorrow", "Boss room" } },
    amethrax = { { "BarrowAmethrax", "Boss room" } },
    khaliththedreadspinner = { { "BarrowKhalith", "Boss room" } },
    eldertangleclaw = { { "BarrowElderTangleclaw", "Boss room" }, { "BarrowElderTangleclawUpper", "Upper" } },
    ravusanddarlissa = { { "BarrowRavusAndDarlissa", "Boss room" } },
    dellynarsongwood = { { "BarrowDellynarSongwood", "Boss room" } },
    sonyadarkhallow = { { "BarrowSonyaDarkhallow", "Boss room" } },
    umbrinoth = { { "BarrowUmbrinoth", "Boss room" } },
}
PICTURES.khalith = PICTURES.khaliththedreadspinner
PICTURES.tangleclaw = PICTURES.eldertangleclaw
PICTURES.dellynar = PICTURES.dellynarsongwood
PICTURES.sonya = PICTURES.sonyadarkhallow
local pictureCache = {}

local function picturesNamed(name)
    local key = (tostring(name or ""):lower():gsub("[^a-z]", ""))
    local defs = PICTURES[key]
    if not defs then return end
    local list = pictureCache[defs]
    if not list then
        list = {}
        for i, def in ipairs(defs) do list[i] = { file = ROOMS .. def[1], name = def[2], w = 1024, h = 576, bottom = 576 / 1024 } end
        pictureCache[defs] = list
    end
    return list
end

function AM.PicturesFor(plan, boss)
    if not plan or plan.custom then return end
    return picturesNamed(boss and not boss.custom and boss.name) or picturesNamed(plan.name)
end

function AM.PictureFor(plan, boss)
    local list = AM.PicturesFor(plan, boss)
    return list and (list[plan.pic or 1] or list[1])
end

function AM.MapFor(plan, boss)
    if not plan then return end
    if plan.mapID then return plan.mapID end
    return nil, AM.PictureFor(plan, boss)
end

function AM.PlanFloors(plan, boss)
    local floors = floorsOf(plan and (plan.mapID or plan.zone))
    local list = AM.PicturesFor(plan, boss)
    if list and (#floors > 0 or #list > 1) then
        for i = #list, 1, -1 do table.insert(floors, 1, { picture = true, pic = i, name = list[i].name }) end
    end
    return floors
end

function AM.FloorIndex(plan, floors, boss)
    local list = not plan.mapID and AM.PicturesFor(plan, boss)
    local pic = list and (list[plan.pic or 1] and (plan.pic or 1) or 1)
    for i, fl in ipairs(floors) do
        if plan.mapID then
            if fl.mapID == plan.mapID then return i end
        elseif fl.picture and fl.pic == pic then
            return i
        end
    end
end

local function hasEJ() return EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex and EJ_GetEncounterInfoByIndex end

local function ejRaids(out)
    if not hasEJ() then return end
    local prev = EJ_GetCurrentTier and EJ_GetCurrentTier()
    local ok = pcall(function()
        for tier = EJ_GetNumTiers(), 1, -1 do
            EJ_SelectTier(tier)
            local tierName = EJ_GetTierInfo and EJ_GetTierInfo(tier) or ("Tier " .. tier)
            local i = 1
            while i < 60 do
                local jid, name, _, _, _, _, _, areaMap = EJ_GetInstanceByIndex(i, true)
                if not jid then break end
                out[#out + 1] = { key = "ej" .. jid, name = name, group = tierName, ej = jid, areaMap = areaMap }
                i = i + 1
            end
        end
    end)
    if prev then pcall(EJ_SelectTier, prev) end
    return ok
end

local function ejBosses(raid)
    raid.bosses, raid.floors = {}, floorsOf(raid.areaMap)
    local i = 1
    while i < 40 do
        local name, _, jEnc, _, _, _, dungeonEncID = EJ_GetEncounterInfoByIndex(i, raid.ej)
        if not name then break end
        raid.bosses[#raid.bosses + 1] = { name = name, jid = jEnc, encounterID = dungeonEncID }
        i = i + 1
    end
    if C_EncounterJournal and C_EncounterJournal.GetEncountersOnMap then
        for _, f in ipairs(raid.floors) do
            local ok, list = pcall(C_EncounterJournal.GetEncountersOnMap, f.mapID)
            for _, e in ipairs(ok and list or {}) do
                for _, b in ipairs(raid.bosses) do
                    if b.jid == e.encounterID and not b.mapID then b.mapID, b.x, b.y = f.mapID, e.mapX, e.mapY end
                end
            end
        end
    end
    for _, b in ipairs(raid.bosses) do b.mapID = b.mapID or (raid.floors[1] and raid.floors[1].mapID) end
end

local ejByEncounter
local function ejPlace(encounterID)
    if not encounterID or not hasEJ() then return end
    if not ejByEncounter then
        ejByEncounter = {}
        local list = {}
        ejRaids(list)
        for _, r in ipairs(list) do
            pcall(ejBosses, r)
            for _, b in ipairs(r.bosses or {}) do if b.encounterID then ejByEncounter[b.encounterID] = b end end
        end
    end
    return ejByEncounter[encounterID]
end

local function packRaids(out)
    local RP = FojjiCore.RaidPacks
    if not (RP and RP.packs) then return end
    local keys = {}
    for k in pairs(RP.packs) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, pk in ipairs(keys) do
        local p = RP.packs[pk]
        local raid = { key = "pack:" .. pk, name = ((p.name or pk):gsub("%s*%(Forever%)", "")), group = "Raids", pack = pk, bosses = {} }
        for _, bk in ipairs(p.bossOrder or {}) do
            local b = p.bosses[bk]
            if b and bk ~= "DUMMY" and not tostring(b.name or ""):find("(demo)", 1, true) then
                local e = { name = b.name or bk, encounterID = b.encounterID, packBoss = bk, mapID = b.mapID, x = b.mapX, y = b.mapY }
                if not e.mapID then
                    local hit = ejPlace(b.encounterID)
                    if hit then e.mapID, e.x, e.y = hit.mapID, hit.x, hit.y end
                end
                raid.bosses[#raid.bosses + 1] = e
            end
        end
        local first = raid.bosses[1] and raid.bosses[1].mapID
        raid.floors = floorsOf(first)
        if #raid.bosses > 0 then out[#out + 1] = raid end
    end
end

local PICTURED = {
    { match = "hyjal", name = "Hyjal Summit", bosses = { "Bandalar", "Ancient of Decay", "Time-Lost Battalion", "Sylvestris Dusksong", "Old Gloomlurker",
        "Gharalis the Abyssal", "Kathris the Haunted", "Anara Chillwind", "Elder Minderel", "Tracker Stillwind", "Council of Thorns",
        "Nythus the Dreambound", "The Wild King" } },
    { match = "barrow", name = "Barrow Deeps", bosses = { "Chillhowl", "Elder Tangleclaw", "Khalith the Dreadspinner", "Well of Sorrow", "Amethrax",
        "Del'lynar Songwood", "Ravus and Darlissa", "Sonya Darkhallow", "Umbrinoth" } },
    { match = "onyxia", name = "Onyxia's Lair", bosses = { "Onyxia" } },
}

local function picturedRaids(out, journal)
    local function letters(text) return (tostring(text or ""):lower():gsub("[^a-z]", "")) end
    for _, set in ipairs(PICTURED) do
        local found = false
        for _, raid in ipairs(out) do
            if raid.pack and letters(raid.name):find(set.match, 1, true) then
                found = true
                local have = {}
                for _, b in ipairs(raid.bosses) do have[letters(b.name)] = true end
                for _, name in ipairs(set.bosses) do
                    local key = letters(name)
                    local short = key:match("^(.-)the") or key
                    if not have[key] and not have[short] then raid.bosses[#raid.bosses + 1] = { name = name } end
                end
            end
        end
        for _, raid in ipairs(journal) do
            if letters(raid.name):find(set.match, 1, true) then found = true end
        end
        if not found then
            local raid = { key = "maps:" .. set.match, name = set.name, group = "Raids", bosses = {}, floors = {} }
            for _, name in ipairs(set.bosses) do raid.bosses[#raid.bosses + 1] = { name = name } end
            out[#out + 1] = raid
        end
    end
end

function AM:Raids(refresh)
    if raidCache and not refresh then return raidCache end
    local out = {}
    packRaids(out)
    local journal = {}
    ejRaids(journal)
    picturedRaids(out, journal)
    for _, raid in ipairs(journal) do out[#out + 1] = raid end
    local custom = { key = "custom", name = "My maps", group = "Other", bosses = {}, floors = {} }
    for key, plan in pairs(db().plans) do
        if plan.custom then custom.bosses[#custom.bosses + 1] = { name = plan.name or "Map", custom = key, mapID = plan.mapID } end
    end
    table.sort(custom.bosses, function(a, b) return a.name < b.name end)
    if #custom.bosses > 0 then out[#out + 1] = custom end
    raidCache = out
    return out
end

function AM:Raid(key)
    for _, r in ipairs(self:Raids()) do
        if r.key == key then
            if r.ej and not r.bosses then pcall(ejBosses, r) end
            return r
        end
    end
end

function AM:PlanKey(raid, boss)
    if boss.custom then return boss.custom end
    if boss.encounterID and boss.encounterID > 0 then return "e" .. boss.encounterID end
    return "b" .. raid.key .. ":" .. (boss.packBoss or boss.name)
end

function AM:Plan(raid, boss, create)
    local key = self:PlanKey(raid, boss)
    local plans = db().plans
    local p = plans[key]
    if not p and create then
        p = { key = key, name = boss.name, raid = raid.name, encounterID = boss.encounterID, items = {}, note = "", rev = 0 }
        plans[key] = p
    end
    if p and not p.mapID then
        if AM.PictureFor(p, boss) then p.zone = p.zone or boss.mapID
        else p.mapID = boss.mapID end
    end
    return p, key
end

function AM:GetPlan(encounterID)
    return encounterID and db().plans["e" .. encounterID]
end

function AM:CurrentRaid()
    if not (IsInInstance and select(2, IsInInstance()) == "raid") then return end
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    if EJ_GetInstanceForMap and mapID then
        local jid = EJ_GetInstanceForMap(mapID)
        if jid and jid > 0 then return "ej" .. jid end
    end
    local instName = GetInstanceInfo()
    for _, r in ipairs(self:Raids()) do
        if r.pack then
            local RP = FojjiCore.RaidPacks
            local p = RP and RP.packs[r.pack]
            if p and (p.instance == instName or p.name == instName or r.name == instName) then return r.key end
        end
    end
end

local function myTokens(name)
    name = name or me()
    local t = { [(name or ""):lower()] = true }
    local GS = Addon.GroupSetups
    if GS and GS.KnownFull then
        local full = GS.KnownFull(name)
        t[full:lower()] = true
    end
    local _, class = UnitClass("player")
    if class then t[class:lower()] = true; t[(class:sub(1, 1) .. class:sub(2):lower()):lower()] = true end
    local role = UnitGroupRolesAssigned and UnitGroupRolesAssigned("player")
    if role == "TANK" then t.tank = true elseif role == "HEALER" then t.healer = true end
    local r = GS and GS.Roster_Keys and GS:Roster_Keys()
    for key, n in pairs(r and r.keys or {}) do
        local nl = n:lower()
        if nl == (name or ""):lower() or nl:match("^(%S+)") == (name or ""):lower() then t[key:lower()] = true end
    end
    return t
end

function AM:GetMine(encounterID, name)
    local plan = type(encounterID) == "table" and encounterID or self:GetPlan(encounterID)
    local res = { lines = {}, tokens = {} }
    if not plan then return res end
    local mine = myTokens(name)
    for line in ((plan.note or "") .. "\n"):gmatch("([^\n]*)\n") do
        local l = line:lower()
        for word in l:gmatch("[%w_]+") do
            if mine[word] then res.lines[#res.lines + 1] = trim(line) break end
        end
    end
    for _, it in ipairs(plan.items or {}) do
        if it.t == "P" and mine[(it.s or ""):lower()] then
            res.tokens[#res.tokens + 1] = { value = it.s, label = it.l, x = it.x, y = it.y }
        end
    end
    return res
end

local pullFrame = CreateFrame("Frame")
pullFrame:RegisterEvent("ENCOUNTER_START")
pullFrame:SetScript("OnEvent", function(_, _, encounterID)
    if Addon.Hidden and Addon.Hidden.raiddata then return end
    encounterID = readable(encounterID)
    local plan = encounterID and AM:GetPlan(encounterID)
    if plan then fireAuras("FOJJI_ASSIGNMENTS_PULL", encounterID, plan.key) end
end)

local function n3(v) return tostring(math.floor((v or 0) * 1000 + 0.5)) end
local function d3(s) return (tonumber(s) or 0) / 1000 end
local function clean(s) return (tostring(s or ""):gsub("[~%^]", ""):gsub("\n", "{nl}")) end
local function unclean(s) return (tostring(s or ""):gsub("{nl}", "\n")) end

local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b2(v)
    local n = math.floor(math.max(0, math.min(1, v or 0)) * 1295 + 0.5)
    local hi = math.floor(n / 36)
    return DIGITS:sub(hi + 1, hi + 1) .. DIGITS:sub(n - hi * 36 + 1, n - hi * 36 + 1)
end
local function u2(text, at)
    return (tonumber(text:sub(at, at + 1), 36) or 0) / 1295
end

function AM:Serialize(plan)
    local parts = { table.concat({ "2", clean(plan.key), tostring(plan.mapID or 0), tostring(plan.encounterID or 0), tostring(plan.rev or 0),
        clean(plan.name), clean(plan.raid), clean(plan.note), plan.custom and "1" or "0", (plan.pic or 1) > 1 and tostring(plan.pic) or nil }, "~") }
    for _, it in ipairs(plan.items or {}) do
        local s
        if it.t == "L" then
            local pts = {}
            for i = 1, #it.p do pts[i] = b2(it.p[i]) end
            s = "L" .. (it.c or 1) .. "," .. (it.w or 3) .. "," .. table.concat(pts)
        elseif it.t == "A" then
            s = "A" .. (it.c or 1) .. "," .. b2(it.p[1]) .. b2(it.p[2]) .. b2(it.p[3]) .. b2(it.p[4])
        elseif it.t == "C" then
            s = "C" .. (it.c or 1) .. "," .. b2(it.x) .. b2(it.y) .. b2(it.r)
        elseif it.t == "M" then
            s = "M" .. tostring(it.i) .. "," .. b2(it.x) .. b2(it.y)
        elseif it.t == "T" then
            s = "T" .. (it.c or 8) .. "," .. b2(it.x) .. b2(it.y) .. clean(it.s)
        elseif it.t == "P" then
            s = "P" .. b2(it.x) .. b2(it.y) .. clean((it.s or ""):gsub(",", "")) .. ((it.l and it.l ~= "") and ("," .. clean(it.l)) or "")
        end
        if s then parts[#parts + 1] = s end
    end
    for i, it in ipairs(plan.items or {}) do
        local z = tonumber(it.z)
        if z and math.abs(z - 1) > 0.004 then parts[#parts + 1] = "Z" .. i .. "," .. math.floor(z * 100 + 0.5) end
    end
    return table.concat(parts, "^")
end

local function itemV1(chunk)
    local t = chunk:sub(1, 1)
    if t == "L" then
        local nums = {}
        for n in chunk:sub(3):gmatch("[^,]+") do nums[#nums + 1] = tonumber(n) or 0 end
        local it = { t = "L", c = nums[1], w = nums[2], p = {} }
        for i = 3, #nums do it.p[#it.p + 1] = nums[i] / 1000 end
        if #it.p >= 4 then return it end
    elseif t == "A" then
        local c, a, b, x, y = chunk:match("^A,(%d+),(%d+),(%d+),(%d+),(%d+)$")
        if c then return { t = "A", c = tonumber(c), p = { d3(a), d3(b), d3(x), d3(y) } } end
    elseif t == "C" then
        local c, x, y, r = chunk:match("^C,(%d+),(%d+),(%d+),(%d+)$")
        if c then return { t = "C", c = tonumber(c), x = d3(x), y = d3(y), r = d3(r) } end
    elseif t == "M" then
        local i, x, y = chunk:match("^M,([%w]+),(%d+),(%d+)$")
        if i then return { t = "M", i = tonumber(i) or i, x = d3(x), y = d3(y) } end
    elseif t == "T" then
        local c, x, y, text = chunk:match("^T,(%d+),(%d+),(%d+),(.*)$")
        if c then return { t = "T", c = tonumber(c), x = d3(x), y = d3(y), s = unclean(text) } end
    elseif t == "P" then
        local x, y, who, l = chunk:match("^P,(%d+),(%d+),([^,]*),?(.*)$")
        if x then return { t = "P", x = d3(x), y = d3(y), s = unclean(who), l = l ~= "" and unclean(l) or nil } end
    end
end

local function itemV2(chunk)
    local t = chunk:sub(1, 1)
    if t == "L" then
        local c, w, pts = chunk:match("^L(%d+),(%d+),(%w*)$")
        if not c or #pts < 8 or #pts % 4 ~= 0 then return end
        local it = { t = "L", c = tonumber(c), w = tonumber(w), p = {} }
        for at = 1, #pts, 2 do it.p[#it.p + 1] = u2(pts, at) end
        return it
    elseif t == "A" then
        local c, pts = chunk:match("^A(%d+),(%w%w%w%w%w%w%w%w)$")
        if c then return { t = "A", c = tonumber(c), p = { u2(pts, 1), u2(pts, 3), u2(pts, 5), u2(pts, 7) } } end
    elseif t == "C" then
        local c, pts = chunk:match("^C(%d+),(%w%w%w%w%w%w)$")
        if c then return { t = "C", c = tonumber(c), x = u2(pts, 1), y = u2(pts, 3), r = u2(pts, 5) } end
    elseif t == "M" then
        local i, pts = chunk:match("^M(%w+),(%w%w%w%w)$")
        if i then return { t = "M", i = tonumber(i) or i, x = u2(pts, 1), y = u2(pts, 3) } end
    elseif t == "T" then
        local c, pts, text = chunk:match("^T(%d+),(%w%w%w%w)(.*)$")
        if c then return { t = "T", c = tonumber(c), x = u2(pts, 1), y = u2(pts, 3), s = unclean(text) } end
    elseif t == "P" then
        local pts, who, l = chunk:match("^P(%w%w%w%w)([^,]*),?(.*)$")
        if pts then return { t = "P", x = u2(pts, 1), y = u2(pts, 3), s = unclean(who), l = l ~= "" and unclean(l) or nil } end
    end
end

function AM:Deserialize(text)
    text = trim(text or ""):gsub("^FJAM1:", "")
    local first = true
    local plan, item
    for chunk in (text .. "^"):gmatch("([^%^]*)%^") do
        if first then
            first = false
            local v, key, mapID, enc, rev, name, raid, note, custom, pic = strsplit("~", chunk)
            if (v ~= "1" and v ~= "2") or not key or key == "" then return nil end
            item = v == "1" and itemV1 or itemV2
            plan = { key = key, mapID = tonumber(mapID) ~= 0 and tonumber(mapID) or nil, encounterID = tonumber(enc) ~= 0 and tonumber(enc) or nil,
                rev = tonumber(rev) or 0, name = unclean(name), raid = unclean(raid), note = unclean(note), custom = custom == "1" or nil, pic = tonumber(pic), items = {} }
        elseif chunk ~= "" then
            local zi, zz = chunk:match("^Z(%d+),(%d+)$")
            if zi then
                local it = plan.items[tonumber(zi)]
                if it then it.z = math.max(0.4, math.min(4, tonumber(zz) / 100)) end
            else
                local it = item(chunk)
                if it then plan.items[#plan.items + 1] = it end
            end
        end
    end
    return plan
end

function AM.Simplify(p, tolerance)
    local n = #p / 2
    if n <= 2 then return p end
    local keep = { [1] = true, [n] = true }
    local stack = { { 1, n } }
    local tol2 = tolerance * tolerance
    while #stack > 0 do
        local span = table.remove(stack)
        local a, b = span[1], span[2]
        local ax, ay, bx, by = p[a * 2 - 1], p[a * 2], p[b * 2 - 1], p[b * 2]
        local dx, dy = bx - ax, by - ay
        local len = dx * dx + dy * dy
        local worst, at = 0, nil
        for i = a + 1, b - 1 do
            local px, py = p[i * 2 - 1], p[i * 2]
            local t = len > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len)) or 0
            local ex, ey = px - (ax + t * dx), py - (ay + t * dy)
            local d = ex * ex + ey * ey
            if d > worst then worst, at = d, i end
        end
        if at and worst > tol2 then
            keep[at] = true
            stack[#stack + 1] = { a, at }
            stack[#stack + 1] = { at, b }
        end
    end
    local out = {}
    for i = 1, n do
        if keep[i] then out[#out + 1], out[#out + 2] = p[i * 2 - 1], p[i * 2] end
    end
    return out
end

function AM:Localise(plan)
    if not plan or plan.custom then return plan end
    local function letters(text) return (tostring(text or ""):lower():gsub("[^a-z]", "")) end
    local want = letters(plan.name)
    if want == "" then return plan end
    for _, raid in ipairs(self:Raids()) do
        if not raid.ej and raid.key ~= "custom" then
            for _, b in ipairs(raid.bosses or {}) do
                if letters(b.name) == want then
                    plan.key = self:PlanKey(raid, b)
                    plan.encounterID = b.encounterID or plan.encounterID
                    plan.raid = raid.name
                    return plan
                end
            end
        end
    end
    return plan
end

function AM:Export(plan) return "FJAM1:" .. self:Serialize(plan) end

AM.TEXT_SIZE = 15
AM.MAX_SAVES = 20

function AM:Saves(key)
    local d = db()
    d.saves = d.saves or {}
    if not key then return {} end
    d.saves[key] = d.saves[key] or {}
    return d.saves[key]
end

function AM:SaveAs(plan, name)
    if not (plan and plan.key) then return end
    name = trim(name)
    if name == "" then return end
    local list = self:Saves(plan.key)
    for i = #list, 1, -1 do if list[i].name == name then table.remove(list, i) end end
    table.insert(list, 1, { name = name, t = time(), data = self:Serialize(plan) })
    while #list > AM.MAX_SAVES do table.remove(list) end
    return list[1]
end

function AM:SavedItems(save)
    local copy = save and self:Deserialize(save.data)
    return copy and copy.items or nil
end

function AM:DeleteSave(key, save)
    local list = self:Saves(key)
    for i = #list, 1, -1 do if list[i] == save then table.remove(list, i) end end
end

function AM:Import(text)
    local plan = self:Deserialize(text)
    if not plan then say("That isn't an assignments export.") return end
    self:Localise(plan)
    plan.by = me()
    db().plans[plan.key] = plan
    raidCache = nil
    say(Addon.Tr("Imported assignments for %s."):format(plan.name or "a boss"))
    changed(plan)
    return plan
end

function AM:Delete(key)
    db().plans[key] = nil
    raidCache = nil
    changed()
end

function AM:NewCustom(mapID, name)
    mapID = mapID or (C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    if not mapID then say("No map here.") return end
    local key = "m" .. mapID .. "-" .. time()
    local plan = { key = key, name = name or mapName(mapID) or ("Map " .. mapID), raid = "My maps", mapID = mapID, items = {}, note = "", rev = 0, custom = true }
    db().plans[key] = plan
    raidCache = nil
    changed(plan)
    return plan
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end

local function channel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end

local outbox, pumping = {}, false
local function pump()
    local msg = outbox[1]
    if not msg then pumping = false return end
    local send = (C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    local throttled = false
    if send then
        local ok, r = pcall(send, PREFIX, msg[1], msg[2], msg[3])
        local E = Enum and Enum.SendAddonMessageResult
        -- the game holds back bursts: send the same chunk again a moment later instead of losing it
        throttled = ok and (r == false or (E and (r == E.AddonMessageThrottle or r == E.ChannelThrottle))) and true or false
    end
    msg.tries = (msg.tries or 0) + 1
    if not throttled or msg.tries > 20 then table.remove(outbox, 1) end
    C_Timer.After(throttled and 1 or 0.12, pump)
end
local function queue(text, ch)
    outbox[#outbox + 1] = { text, ch }
    if not pumping then pumping = true; pump() end
end

AM.CanShare = function() return channel() ~= nil end

function AM:Share(plan, show)
    local ch = channel()
    if not ch then say("Join a group to share assignments.") return end
    local body = self:Serialize(plan)
    local id = tostring(math.random(1000, 9999))
    local size = 236
    local n = math.ceil(#body / size)
    if n > 200 then say("Too many assignments to send. Split the plan and try again.") return end
    for i = 1, n do
        queue(("D%s:%d:%d:%s%s"):format(id, i, n, (i == n and show) and "!" or "", body:sub((i - 1) * size + 1, i * size)), ch)
    end
    say(("Shared assignments for %s with the %s."):format(plan.name or "boss", ch == "PARTY" and "party" or "raid"))
end

local function senderAllowed(sender)
    local mode = db().accept
    if mode == "all" then return true end
    if mode == "none" then return false end
    return Addon.RaidData.IsOfficer(sender, mode == "leader")
end

local receivePart = Addon.NewMessageInbox(20, 60)
local toast
local function showToast(plan, sender)
    kit()
    if not toast then
        toast = CreateFrame("Frame", "FojjiCoreAssignToast", UIParent)
        toast:SetSize(300, 64)
        toast:SetPoint("TOP", 0, -120)
        toast:SetFrameStrata("DIALOG")
        toast:SetFrameLevel(300)
        K.Surface(toast, "frame", 0.96, "accent", 0.8)
        toast.t = K.T(toast, 13, "white"); toast.t:SetPoint("TOPLEFT", 12, -10); toast.t:SetPoint("RIGHT", -12, 0)
        toast.open = K.Button(toast, "Open", 80, 22, "primary"); toast.open:SetPoint("BOTTOMRIGHT", -10, 8)
        toast.close = K.Button(toast, "Later", 70, 22); toast.close:SetPoint("RIGHT", toast.open, "LEFT", -6, 0)
        toast.close:SetScript("OnClick", function() toast:Hide() end)
    end
    toast.t:SetText(Addon.Tr("%s shared assignments:\n|cffffcc66%s|r"):format(sender, plan.name or "boss"))
    toast.open:SetScript("OnClick", function() toast:Hide(); AM:Open(plan.key) end)
    toast:Show()
    if toast.timer then toast.timer:Cancel() end
    toast.timer = C_Timer.NewTimer(20, function() toast:Hide() end)
end

local pendingShow
local function receive(sender, body, show)
    local plan = AM:Deserialize(body)
    if not plan then return end
    AM:Localise(plan)
    plan.by = sender
    plan.t = time()
    db().plans[plan.key] = plan
    raidCache = nil
    changed(plan)
    if show and db().autoShow then
        if InCombatLockdown() then pendingShow = plan.key else AM:Open(plan.key) end
    else
        showToast(plan, sender)
    end
end

local comm = CreateFrame("Frame")
comm:RegisterEvent("CHAT_MSG_ADDON")
comm:RegisterEvent("PLAYER_REGEN_ENABLED")
comm:SetScript("OnEvent", function(_, event, prefix, msg, channel, sender)
    if Addon.Hidden and Addon.Hidden.raiddata then return end
    if event == "PLAYER_REGEN_ENABLED" then
        if pendingShow then
            C_Timer.After(3, function()
                if pendingShow and not InCombatLockdown() then local k = pendingShow; pendingShow = nil; AM:Open(k) end
            end)
        end
        return
    end
    if (issecretvalue and issecretvalue(prefix)) or prefix ~= PREFIX then return end
    msg, sender, channel = readable(msg), readable(sender), readable(channel)
    if type(msg) ~= "string" or type(sender) ~= "string" then return end
    if not (channel == "RAID" or channel == "PARTY" or channel == "INSTANCE_CHAT") then return end
    local short = (strsplit("-", sender))
    local myName = Addon.IsForever and Addon.FullName("player") or readable(me())
    if myName and short:gsub("%s", ""):lower() == myName:gsub("%s", ""):lower() then return end
    local id, i, n, rest = msg:match("^D(%d+):(%d+):(%d+):(.*)$")
    if not id then return end
    if not senderAllowed(sender) then return end
    i, n = tonumber(i), tonumber(n)
    if not (i and n) or n < 1 or n > 200 or i < 1 or i > n then return end
    local key = channel .. ":" .. sender .. ":" .. id
    local show = i == n and rest:sub(1, 1) == "!"
    if show then rest = rest:sub(2) end
    local body, open = receivePart(key, i, n, rest, show)
    if body then receive(short, body, open) end
end)
