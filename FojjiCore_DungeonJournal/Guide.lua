local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Routes = FDJ.Routes
local Pins = FDJ.Pins

local Guide = {}
FDJ.Guide = Guide

Guide.STARTS = {
    { "Human", "Human", "Alliance", "Elwynn Forest", 48.2, 42.0 },
    { "Dwarf", "Dwarf", "Alliance", "Dun Morogh", 29.9, 71.2 },
    { "Gnome", "Gnome", "Alliance", "Dun Morogh", 29.9, 71.2 },
    { "NightElf", "Night Elf", "Alliance", "Teldrassil", 58.6, 44.7 },
    { "Orc", "Orc", "Horde", "Durotar", 43.3, 68.5 },
    { "Troll", "Troll", "Horde", "Durotar", 43.3, 68.5 },
    { "Tauren", "Tauren", "Horde", "Mulgore", 44.2, 76.1 },
    { "Scourge", "Undead", "Horde", "Tirisfal Glades", 30.2, 71.7 },
}
local startByKey = {}
for _, st in ipairs(Guide.STARTS) do startByKey[st[1]] = st end

Guide.HERE = { "HERE", "My location", nil }
function Guide.Start(g)
    FDJ.char.guideStart = FDJ.char.guideStart or {}
    local key = FDJ.char.guideStart[g.key]
    if key == "HERE" then
        local st = Guide.HERE
        st[3] = FDJ.Faction() == "Horde" and "Horde" or "Alliance"
        return st, true
    end
    if key and startByKey[key] then return startByKey[key], true end
    local _, race = UnitRace and UnitRace("player")
    if race and startByKey[race] then return startByKey[race], false end
    return startByKey[FDJ.Faction() == "Horde" and "Orc" or "Human"], false
end

function Guide.SetStart(g, key)
    FDJ.char.guideStart = FDJ.char.guideStart or {}
    FDJ.char.guideStart[g.key] = key
    g.order = nil
    if Guide.IsShown(g) then FDJ.WorldLayer.ShowRoute(Guide.Route(g), false) else Guide.Route(g) end
    FDJ:Emit("FDJ_GUIDE")
end

local RACE_TC = { Human = { 0, 0.125, 0, 0.25 }, Dwarf = { 0.125, 0.25, 0, 0.25 }, Gnome = { 0.25, 0.375, 0, 0.25 }, NightElf = { 0.375, 0.5, 0, 0.25 },
    Tauren = { 0, 0.125, 0.25, 0.5 }, Scourge = { 0.125, 0.25, 0.25, 0.5 }, Troll = { 0.25, 0.375, 0.25, 0.5 }, Orc = { 0.375, 0.5, 0.25, 0.5 } }
local RACE_ATLAS = { Human = "human", Dwarf = "dwarf", Gnome = "gnome", NightElf = "nightelf", Tauren = "tauren", Scourge = "undead", Troll = "troll", Orc = "orc" }
function Guide.RaceIcon(key, size)
    size = size or 16
    -- your own gender, so the icons look like you
    local female = UnitSex and UnitSex("player") == 3
    local atlas = RACE_ATLAS[key] and ("raceicon-" .. RACE_ATLAS[key] .. (female and "-female" or "-male"))
    if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then
        return ("|A:%s:%d:%d|a"):format(atlas, size, size)
    end
    local tc = RACE_TC[key]
    if not tc then return "" end
    local v = female and 0.5 or 0
    return ("|TInterface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races:%d:%d:0:0:512:256:%d:%d:%d:%d|t"):format(size, size, tc[1] * 512, tc[2] * 512, (tc[3] + v) * 256, (tc[4] + v) * 256)
end
-- "where I stand": the addon's own navigation arrow, from the sharp icon strip, in the accent colour
function Guide.HereIcon(size)
    size = size or 16
    local r, g, b = 0.43, 0.72, 1
    if FDJ.Colors and FDJ.Colors.accent then r, g, b = FDJ.Colors.accent[1], FDJ.Colors.accent[2], FDJ.Colors.accent[3] end
    return ("|TInterface\\AddOns\\FojjiCore\\textures\\UI\\crisp\\crisp-16:%d:%d:0:0:528:16:240:256:0:16:%d:%d:%d|t"):format(size, size,
        math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end
function Guide.FactionIcon(side, size)
    size = size or 14
    if side ~= "Alliance" and side ~= "Horde" then return "" end
    -- the game's own faction crest (the same ones the journal uses), drawn from a large source so it stays sharp
    local atlases = side == "Alliance" and { "MountJournalIcons-Alliance", "QuestPortraitIcon-Alliance-small", "honorsystem-portrait-alliance" }
        or { "MountJournalIcons-Horde", "QuestPortraitIcon-Horde-small", "honorsystem-portrait-horde" }
    if C_Texture and C_Texture.GetAtlasInfo then
        for _, name in ipairs(atlases) do
            if C_Texture.GetAtlasInfo(name) then return ("|A:%s:%d:%d|a"):format(name, size, size) end
        end
    end
    return ("|TInterface\\TargetingFrame\\UI-PVP-%s:%d:%d:0:0:64:64:6:35:3:32|t"):format(side, size, size)
end

local function playerWorld()
    if not (C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition and C_Map.GetWorldPosFromMapPos) then return nil end
    local m = C_Map.GetBestMapForUnit("player")
    local p = m and C_Map.GetPlayerMapPosition(m, "player")
    if not p then return nil end
    local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, m, p)
    if not (ok and inst and pos) then return nil end
    local px, py = pos.x, pos.y
    if pos.GetXY then px, py = pos:GetXY() end
    return { inst = inst, x = px, y = py }
end

local function worldAt(zone, x, y)
    local m = FDJ.ZoneMap(zone)
    if not (m and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
    local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, m, CreateVector2D(x / 100, y / 100))
    if not (ok and inst and pos) then return nil end
    local px, py = pos.x, pos.y
    if pos.GetXY then px, py = pos:GetXY() end
    return { inst = inst, x = px, y = py }
end

local KALIMDOR = { ["The Barrens"] = true, ["Darkshore"] = true, ["Stonetalon Mountains"] = true, ["Orgrimmar"] = true, ["Durotar"] = true,
    ["Mulgore"] = true, ["Teldrassil"] = true, ["Thousand Needles"] = true, ["Dustwallow Marsh"] = true, ["Desolace"] = true,
    ["Felwood"] = true, ["Feralas"] = true, ["Winterspring"] = true, ["Azshara"] = true, ["Tanaris"] = true, ["Ashenvale"] = true,
    ["Thunder Bluff"] = true, ["Darnassus"] = true, ["Un'Goro Crater"] = true, ["Silithus"] = true, ["Moonglade"] = true }
local ZONE_SIDE = { ["Elwynn Forest"] = "Alliance", ["Westfall"] = "Alliance", ["Loch Modan"] = "Alliance", ["Dun Morogh"] = "Alliance",
    ["Ironforge"] = "Alliance", ["Stormwind City"] = "Alliance", ["Darkshore"] = "Alliance", ["Teldrassil"] = "Alliance", ["Darnassus"] = "Alliance",
    ["Tirisfal Glades"] = "Horde", ["Silverpine Forest"] = "Horde", ["The Barrens"] = "Horde", ["Durotar"] = "Horde", ["Mulgore"] = "Horde",
    ["Orgrimmar"] = "Horde", ["Undercity"] = "Horde", ["Thunder Bluff"] = "Horde" }
function Guide.Continent(zone) return KALIMDOR[zone] and "kal" or "ek" end
function Guide.ZoneSide(zone) return ZONE_SIDE[zone] or "Contested" end

function Guide.Filter(g)
    FDJ.char.guideFilter = FDJ.char.guideFilter or {}
    local f = FDJ.char.guideFilter[g.key]
    if not f then f = { cont = "all", side = "all" } FDJ.char.guideFilter[g.key] = f end
    if f.byLevel == nil then f.byLevel = f.order ~= "short" end
    if f.nearest == nil then f.nearest = true end
    f.order = nil
    return f
end
function Guide.Level(g)
    local f = Guide.Filter(g)
    return f.level or (UnitLevel and UnitLevel("player")) or 1
end
function Guide.SetFilter(g, key, value)
    Guide.Filter(g)[key] = value
    g.order = nil
    if Guide.IsShown(g) then FDJ.WorldLayer.ShowRoute(Guide.Route(g), false) else Guide.Route(g) end
    FDJ:Emit("FDJ_GUIDE")
end
local function passes(g, step)
    local f = Guide.Filter(g)
    if f.cont ~= "all" and Guide.Continent(step.zone) ~= f.cont then return false end
    if f.side ~= "all" and Guide.ZoneSide(step.zone) ~= f.side then return false end
    return true
end

local SEA = 6000
local function buildOrder(g)
    local st = Guide.Start(g)
    local side = st[3]
    local f = Guide.Filter(g)
    local byLevel, nearest = f.byLevel, f.nearest
    local mine = Guide.Level(g)
    local function effLevel(step)
        local lvl = step.lvl or 1
        local enemy = (step.city and step.city ~= side) or Guide.ZoneSide(step.zone) == (side == "Horde" and "Alliance" or "Horde")
        if enemy then lvl = math.max(lvl + 10, 30) end
        return lvl
    end
    if not nearest then
        local order = {}
        for i, step in ipairs(g.steps) do if passes(g, step) then order[#order + 1] = i end end
        if byLevel then
            table.sort(order, function(a, b)
                local la, lb = effLevel(g.steps[a]), effLevel(g.steps[b])
                if la ~= lb then return la < lb end
                return a < b
            end)
        end
        return order
    end
    local at
    if st[1] == "HERE" then at = playerWorld() else at = worldAt(st[4], st[5], st[6]) end
    if not at then return nil end
    local bands, keys = {}, {}
    for i, step in ipairs(g.steps) do
        if passes(g, step) then
            local lvl = effLevel(step)
            local enemy = lvl ~= (step.lvl or 1)
            local b = 0
            if byLevel and lvl > mine + 2 then b = 1 + math.floor((lvl - mine - 3) / 10) end
            if not bands[b] then bands[b] = {} keys[#keys + 1] = b end
            bands[b][#bands[b] + 1] = { index = i, step = step, enemy = enemy, pos = worldAt(step.zone, step.x, step.y) }
        end
    end
    table.sort(keys)
    local order = {}
    for _, b in ipairs(keys) do
        local left, hostile = {}, {}
        for _, e in ipairs(bands[b]) do
            if e.step.city and e.step.city ~= side then hostile[#hostile + 1] = e else left[#left + 1] = e end
        end
        for pass = 1, 2 do
            local pool = pass == 1 and left or hostile
            while #pool > 0 do
                local best, bestD
                for k, e in ipairs(pool) do
                    local d
                    if e.pos and at then
                        d = math.sqrt((e.pos.x - at.x) ^ 2 + (e.pos.y - at.y) ^ 2) + (e.pos.inst ~= at.inst and SEA or 0)
                    else
                        d = 1e9 + k
                    end
                    if not bestD or d < bestD then best, bestD = k, d end
                end
                local e = table.remove(pool, best)
                order[#order + 1] = e.index
                if e.pos then at = e.pos end
            end
        end
    end
    return order
end

function Guide.Steps(g)
    local list = {}
    if g.optimize then
        if not g.order then g.order = buildOrder(g) or false end
        if g.order then
            for n, i in ipairs(g.order) do list[n] = { index = i, step = g.steps[i] } end
            return list
        end
        for i, step in ipairs(g.steps) do if passes(g, step) then list[#list + 1] = { index = i, step = step } end end
        return list
    end
    for i, step in ipairs(g.steps) do list[i] = { index = i, step = step } end
    if FDJ.Faction() == "Horde" and list[1] and list[2] and list[1].step.side == "Alliance" and list[2].step.side == "Horde" then
        list[1], list[2] = list[2], list[1]
    end
    return list
end

-- a step can read differently for each side (the chain starts on the other continent for Horde)
function Guide.StepText(step)
    local horde = FDJ.Faction() == "Horde"
    return (horde and step.textH) or (not horde and step.textA) or step.text or ""
end

function Guide.Library(g)
    return g.library and g.library[FDJ.Faction() == "Horde" and "Horde" or "Alliance"]
end
function Guide.PinLibrary(g)
    local lib = Guide.Library(g)
    if not lib then return end
    Guide.PinStep(lib)
end

function Guide.Done(g)
    if g.account then
        FDJ.db.guideAccount = FDJ.db.guideAccount or {}
        local acc = FDJ.db.guideAccount[g.key]
        if not acc then
            acc = {}
            for _, data in pairs(FDJ.db.chars or {}) do
                local old = type(data) == "table" and data.guides and data.guides[g.key]
                if type(old) == "table" then for i, v in pairs(old) do if v then acc[i] = true end end end
            end
            FDJ.db.guideAccount[g.key] = acc
        end
        return acc
    end
    FDJ.char.guides = FDJ.char.guides or {}
    if not FDJ.char.guides[g.key] then
        local old = FDJ.db.guides and FDJ.db.guides[g.key]
        FDJ.char.guides[g.key] = old and FDJ.Copy(old) or {}
    end
    return FDJ.char.guides[g.key]
end

function Guide.Progress(g)
    local done, n = Guide.Done(g), 0
    for i in ipairs(g.steps) do if done[i] then n = n + 1 end end
    return n, #g.steps
end

function Guide.Next(g)
    local done = Guide.Done(g)
    for n, entry in ipairs(Guide.Steps(g)) do
        if not done[entry.index] then return entry, n end
    end
    return nil
end

local function spotOf(step)
    local m = FDJ.ZoneMap(step.zone)
    if not m then return nil end
    return m, step.x / 100, step.y / 100
end

function Guide.Route(g)
    FDJ.db.guideRoutes = FDJ.db.guideRoutes or {}
    local route = Routes.Get(FDJ.db.guideRoutes[g.key])
    if not route then
        route = Routes.Create("world", nil, L.GUIDE_ROUTE:format(g.name))
        FDJ.db.guideRoutes[g.key] = route.id
    end
    route.points = {}
    local done = Guide.Done(g)
    for n, entry in ipairs(Guide.Steps(g)) do
        local m, x, y = spotOf(entry.step)
        if m and not done[entry.index] then
            route.points[#route.points + 1] = { m = m, x = x, y = y, label = n .. ". " .. entry.step.title }
        end
    end
    FDJ:Emit("FDJ_ROUTES")
    return route
end

function Guide.IsShown(g)
    local id = FDJ.db.guideRoutes and FDJ.db.guideRoutes[g.key]
    local shown = FDJ.WorldLayer and FDJ.WorldLayer.route
    return id ~= nil and shown ~= nil and shown.id == id
end

local function continentOf(mapID)
    local info = mapID and C_Map.GetMapInfo(mapID)
    while info and Enum and Enum.UIMapType and info.mapType and info.mapType > Enum.UIMapType.Continent and info.parentMapID and info.parentMapID > 0 do
        info = C_Map.GetMapInfo(info.parentMapID)
    end
    return info and info.mapID or mapID
end

function Guide.Show(g)
    local route = Guide.Route(g)
    local entry = Guide.Next(g)
    local m = entry and spotOf(entry.step)
    local core = _G.FojjiCoreOptionsFrame
    if core and core:IsShown() then core:Hide() end
    FDJ:Emit("FDJ_SHOW_WORLD_ROUTE", route, false, continentOf(m) or m)
    FDJ:Emit("FDJ_GUIDE")
end

function Guide.Hide(g)
    if Guide.IsShown(g) then FDJ.WorldLayer.ShowRoute(nil, false) end
    FDJ:Emit("FDJ_GUIDE")
end

function Guide.SetDone(g, index, on)
    if not on and g.itemSteps and Guide.Status(g, index) then return end
    Guide.Done(g)[index] = on and true or nil
    if Guide.IsShown(g) then
        FDJ.WorldLayer.ShowRoute(Guide.Route(g), false)
    else
        Guide.Route(g)
    end
    FDJ:Emit("FDJ_GUIDE")
end

local function pinnedAt(step)
    local m, x, y = spotOf(step)
    local pm, px, py = Pins.Native()
    return m and pm == m and math.abs(px - x) < 0.0005 and math.abs(py - y) < 0.0005
end

function Guide.PinStep(step)
    local m, x, y = spotOf(step)
    if m then Pins.WaypointAt(m, x, y) end
    FDJ:Emit("FDJ_GUIDE")
end

local function bagNames(idsOnly)
    local names = {}
    local C = C_Container
    -- the link alone where the game offers it: the full item info makes a table for every slot
    local linkOf = C and C.GetContainerItemLink
    local idOf = idsOnly and ((C and C.GetContainerItemID) or GetContainerItemID)
    for bag = 0, 4 do
        local slots = (C and C.GetContainerNumSlots and C.GetContainerNumSlots(bag)) or (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
        for slot = 1, slots do
            local link
            if idOf then
                local item = idOf(bag, slot)
                if not FDJ.Secret(item) and type(item) == "number" then names[item] = true end
            elseif linkOf then
                link = linkOf(bag, slot)
            elseif C and C.GetContainerItemInfo then
                local info = C.GetContainerItemInfo(bag, slot)
                link = info and info.hyperlink
            elseif GetContainerItemLink then
                link = GetContainerItemLink(bag, slot)
            end
            if type(link) == "string" and not FDJ.Secret(link) then
                local id = idsOnly and tonumber(link:match("item:(%d+)"))
                if id then
                    names[id] = true
                else
                    local name = link:match("%[(.-)%]")
                    if name then names[name:lower()] = true end
                end
            end
        end
    end
    return names
end

local function norm(t) return (t or ""):lower():gsub("[^%w]", "") end

local function handed(g)
    local owner = g.account and FDJ.db or FDJ.char
    owner.guideHanded = owner.guideHanded or {}
    owner.guideHanded[g.key] = owner.guideHanded[g.key] or {}
    return owner.guideHanded[g.key]
end
local function completed(id)
    local check = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    if not id or not check then return false end
    local done = check(id)
    return not FDJ.Secret(done) and done == true
end

local inBags = {}
local activeSteps = {}
function Guide.Status(g, i)
    if g.questSteps then
        if Guide.Done(g)[i] then return "done" end
        if activeSteps[g.key] and activeSteps[g.key][i] then return "active" end
        return nil
    end
    if handed(g)[i] then return "handed" end
    if inBags[g.key] and inBags[g.key][i] then return "bags" end
    return nil
end

-- A bag change only affects possession. Read past hand-ins on login and on opening the guide.
function Guide.CheckBags(bagsOnly)
    local names
    for _, g in ipairs(FDJ.Guides or {}) do
        local left = false
        if g.itemSteps then
            local given = handed(g)
            for i = 1, #g.steps do if not given[i] then left = true break end end
        end
        if left then
            names = names or bagNames(true)
            local done, hand, any = Guide.Done(g), handed(g), false
            local now = {}
            for i, step in ipairs(g.steps) do
                if not bagsOnly and not hand[i] and completed(step.handIn) then
                    hand[i], any = true, true
                end
                if not hand[i] and (names[step.item] or names[step.title:lower()]) then
                    now[i] = true
                end
                if (hand[i] or now[i]) and not done[i] then
                    done[i], any = true, true
                end
            end
            local before = inBags[g.key] or {}
            for i in pairs(now) do if not before[i] then any = true end end
            for i in pairs(before) do if not now[i] then any = true end end
            inBags[g.key] = now
            if any then
                if Guide.IsShown(g) then FDJ.WorldLayer.ShowRoute(Guide.Route(g), false) end
                FDJ:Emit("FDJ_GUIDE")
            end
        end
    end
end
local historyDue = true
local function bagsChanged()
    if FDJ.char and pcall(Guide.CheckBags, not historyDue) then historyDue = false end
end
local checkBags = FDJ.BackgroundScan("guidebags", 0.7, 2.5, bagsChanged)
FDJ:On("BAG_UPDATE_DELAYED", checkBags)
FDJ:On("PLAYER_ENTERING_WORLD", function()
    historyDue = true
    C_Timer.After(2.3, checkBags)
end)

local function questIds()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.guideQuests = FojjiCoreDB.guideQuests or {}
    return FojjiCoreDB.guideQuests
end

local function logTitles()
    local out = {}
    local QL = C_QuestLog
    if QL and QL.GetNumQuestLogEntries and QL.GetInfo then
        for i = 1, QL.GetNumQuestLogEntries() or 0 do
            local info = QL.GetInfo(i)
            if info and not info.isHeader and type(info.title) == "string" and not FDJ.Secret(info.title) then out[norm(info.title)] = info.questID or true end
        end
    elseif GetNumQuestLogEntries and GetQuestLogTitle then
        for i = 1, GetNumQuestLogEntries() or 0 do
            local title, _, _, isHeader, _, _, _, id = GetQuestLogTitle(i)
            if title and not isHeader then out[norm(title)] = id or true end
        end
    end
    return out
end

function Guide.CheckQuests(turnedTitle)
    local log
    for _, g in ipairs(FDJ.Guides or {}) do
        if g.questSteps then
            log = log or logTitles()
            local ids = questIds()
            local done, any = Guide.Done(g), false
            local active, last = {}, 0
            for i, step in ipairs(g.steps) do
                if step.quest then
                    local key = norm(step.quest)
                    local inLog = log[key]
                    if type(inLog) == "number" then ids[key] = inLog end
                    local id = ids[key]
                    local finished = (turnedTitle and norm(turnedTitle) == key)
                        or (id and C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id))
                    if finished then
                        if not done[i] then done[i] = true any = true end
                        last = math.max(last, i)
                    elseif inLog then
                        active[i] = true
                        last = math.max(last, i - 1)
                    end
                end
            end
            local reward = g.rewards and g.rewards[1]
            local rname = reward and ((C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(reward)) or (GetItemInfo and GetItemInfo(reward)))
            if type(rname) == "string" and bagNames()[rname:lower()] then last = #g.steps end
            for i = 1, last do if not done[i] then done[i] = true any = true end end
            local before = activeSteps[g.key] or {}
            for i in pairs(active) do if not before[i] then any = true end end
            for i in pairs(before) do if not active[i] then any = true end end
            activeSteps[g.key] = active
            if any then
                if Guide.IsShown(g) then FDJ.WorldLayer.ShowRoute(Guide.Route(g), false) end
                FDJ:Emit("FDJ_GUIDE")
            end
        end
    end
end
-- guide steps only change when a quest is picked up, dropped or handed in, not on objective progress
local function questsChanged() if FDJ.char then pcall(Guide.CheckQuests) end end
FDJ:On("QUEST_REMOVED", function() FDJ.Calm("guidequests", 0.5, questsChanged) end)
FDJ:On("QUEST_ACCEPTED", function() FDJ.Calm("guidequests", 0.3, questsChanged) end)
FDJ:On("PLAYER_ENTERING_WORLD", function() C_Timer.After(4, function() if FDJ.char then pcall(Guide.CheckQuests) end end) end)

local handTitle
local function snapshot()
    handTitle = GetTitleText and GetTitleText() or nil
end
FDJ:On("QUEST_PROGRESS", function() pcall(snapshot) end)
FDJ:On("QUEST_COMPLETE", function() pcall(snapshot) end)
FDJ:On("QUEST_TURNED_IN", function(questID)
    local title = handTitle
    handTitle = nil
    if not FDJ.char or FDJ.Secret(questID) or not questID then return end
    for _, g in ipairs(FDJ.Guides or {}) do
        if g.itemSteps then
            for i, step in ipairs(g.steps) do
                if step.handIn == questID then
                    handed(g)[i], Guide.Done(g)[i] = true, true
                    if inBags[g.key] then inBags[g.key][i] = nil end
                    if Guide.IsShown(g) then FDJ.WorldLayer.ShowRoute(Guide.Route(g), false) end
                    FDJ:Emit("FDJ_GUIDE")
                    return
                end
            end
            for _, tier in ipairs(g.tiers or {}) do
                if tier.quest == questID then
                    FDJ.Calm("guideReward", 0.3, function() FDJ:Emit("FDJ_GUIDE") end)
                    return
                end
            end
        end
    end
    local qtitle = (C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID)) or title
    if type(qtitle) == "string" and not FDJ.Secret(qtitle) and FDJ.char then
        for _, g in ipairs(FDJ.Guides or {}) do
            if g.questSteps then
                for _, step in ipairs(g.steps) do
                    if step.quest and norm(step.quest) == norm(qtitle) then questIds()[norm(step.quest)] = questID end
                end
            end
        end
        pcall(Guide.CheckQuests, qtitle)
    end
end)

function Guide.PinNext(g)
    local entry = Guide.Next(g)
    if entry then Guide.PinStep(entry.step) else FDJ.Print(g.allDone or L.GUIDE_ALL_DONE) end
end

local function stepRow(parent, g, view)
    local row = CreateFrame("Frame", nil, parent)
    row.bg = Kit.Fill(row, C.white, 0)
    row.edge = row:CreateTexture(nil, "ARTWORK")
    row.edge:SetPoint("TOPLEFT")
    row.edge:SetPoint("BOTTOMLEFT")
    row.edge:SetWidth(2)
    row.rule = Kit.Line(row, "BOTTOM", C.borderDim, 0.6)
    row.num = CreateFrame("Frame", nil, row)
    row.num:SetSize(28, 28)
    row.num:SetPoint("TOPLEFT", 12, -12)
    row.num.dot = row.num:CreateTexture(nil, "ARTWORK")
    row.num.dot:SetAllPoints()
    row.num.dot:SetTexture(FDJ.Glyph("ui-dot"))
    row.num.text = Kit.Text(row.num, "small", C.shadow, "CENTER")
    row.num.text:SetShadowOffset(0, 0)
    row.num.text:SetPoint("CENTER")
    row.num.check = row.num:CreateTexture(nil, "OVERLAY")
    row.num.check:SetSize(16, 16)
    row.num.check:SetPoint("CENTER")
    row.num.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    row.num.badge = CreateFrame("Frame", nil, row.num)
    row.num.badge:SetSize(16, 14)
    row.num.badge:SetPoint("BOTTOMRIGHT", 5, -4)
    row.num.badge:SetFrameLevel(row.num:GetFrameLevel() + 2)
    Kit.Fill(row.num.badge, C.shadow, 0.9)
    row.num.badge.edge = Kit.Edge(row.num.badge, C.borderDim)
    row.num.badge.text = Kit.Text(row.num.badge, "tiny", C.white, "CENTER")
    row.num.badge.text:SetPoint("CENTER", 0, 0)
    row.num.badge:Hide()

    row.pin = CreateFrame("Button", nil, row)
    row.pin:SetSize(30, 28)
    row.pin:SetPoint("TOPRIGHT", -8, -10)
    row.pin.hl = Kit.Fill(row.pin, C.buttonHover, 0, "BACKGROUND", 2)
    row.pin.icon = Kit.PinIcon(row.pin, 20)
    row.pin.icon:SetPoint("CENTER")
    row.pin:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(RGB(C.buttonHover, 1))
        Kit.CancelHover(self, true)
        Kit.Tip(self, pinnedAt(row.step) and L.PINNED or L.PIN_ON_MAP, L.GUIDE_PIN_TIP)
    end)
    row.pin:SetScript("OnLeave", function(self)
        self.hl:SetColorTexture(RGB(C.buttonHover, 0))
        Kit.CancelHover(self, false)
        Kit.HideTip()
    end)
    row.pin:SetScript("OnClick", function()
        if pinnedAt(row.step) then
            Pins.ClearOwn()
            FDJ:Emit("FDJ_GUIDE")
        else
            Guide.PinStep(row.step)
        end
    end)
    row.way = Kit.WaypointButton(row, 28, function()
        local m, x, y = spotOf(row.step)
        return m, x, y, row.step and row.step.title
    end)
    row.way:SetPoint("RIGHT", row.pin, "LEFT", -2, 0)
    row.share = Kit.IconButton(row, "fc:icon-gossip", 28, L.SHARE_PIN, function() Pins.Share(nil, IsShiftKeyDown()) end)
    row.share.tipBody = L.SHARE_PIN_TIP
    row.share:SetPoint("RIGHT", row.way, "LEFT", -2, 0)

    row.check = Kit.Check(row, L.GUIDE_DONE, function() return Guide.Done(g)[row.index] end, function(v)
        Guide.SetDone(g, row.index, v)
    end)
    row.check:SetPoint("RIGHT", row.share, "LEFT", -12, 0)

    row.status = CreateFrame("Frame", nil, row)
    row.status:SetSize(110, 22)
    row.status:SetPoint("RIGHT", row.share, "LEFT", -12, 0)
    row.status.text = Kit.Text(row.status, "small", C.muted, "RIGHT")
    row.status.text:SetPoint("RIGHT")
    row.status:SetScript("OnEnter", function(self)
        Kit.Tip(self, L.GUIDE_DONE, g.questSteps and "Ticks itself off from your quest log: done once the step's quest is handed in (or a later one started). Right-click the row to mark it yourself."
            or "Ticks itself off when the book is in your bags or you hand it in. Right-click the row to mark it yourself.")
    end)
    row.status:SetScript("OnLeave", Kit.HideTip)
    row.status:Hide()
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" and (g.itemSteps or g.questSteps) and self.index then
            Guide.SetDone(g, self.index, not Guide.Done(g)[self.index])
        end
    end)

    row.title = Kit.Text(row, "normal", C.white)
    row.title:SetPoint("TOPLEFT", row.num, "TOPRIGHT", 12, 0)
    row.title:SetPoint("RIGHT", row.check, "LEFT", -12, 0)
    row.where = Kit.Text(row, "small", C.accent)
    row.where:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
    row.flag = Kit.Text(row, "small", C.amber)
    row.flag:SetPoint("LEFT", row.where, "RIGHT", 10, 0)
    row.text = Kit.Text(row, "small", C.text)
    row.text:SetPoint("TOPLEFT", row.where, "BOTTOMLEFT", 0, -6)
    row.text:SetWordWrap(true)
    row.text:SetJustifyV("TOP")
    row.text:SetSpacing(2)
    return row
end

function Addon.CreateGuidePage(page, g)
    g = g or FDJ.Guides[1]
    if not g then return end
    FDJ.SyncTheme()
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", 0, -54)
    view:SetPoint("BOTTOMRIGHT", 0, 0)

    local top = CreateFrame("Frame", nil, view)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(204)
    local topFill = Kit.Fill(top, C.panel, 0.9)
    Kit.Edge(top, C.borderDim)
    if Addon.Skin and Addon.Skin.Group(top) then
        topFill:Hide()
        for _, t in ipairs(top.edges or {}) do t:Hide() end
    end
    local headH = 92
    local wash = Kit.Gradient(top, "HORIZONTAL", C.accent, 0.10, 0, "BACKGROUND", 2)
    wash:SetPoint("TOPLEFT", 1, -1)
    wash:SetPoint("BOTTOMLEFT", top, "TOPLEFT", 1, -headH)
    wash:SetWidth(420)

    local tiles = {}
    local main = g.rewards and g.rewards[1]
    local card = CreateFrame("Frame", nil, top)
    card:SetPoint("TOPLEFT", 16, -16)
    card:SetSize(340, 60)
    local big = Kit.ItemIcon(card, 56)
    big:SetPoint("LEFT")
    tiles[#tiles + 1] = big
    local rewardLabel = Kit.Text(card, "small", C.accent)
    rewardLabel:SetPoint("TOPLEFT", big, "TOPRIGHT", 12, -4)
    rewardLabel:SetText(L.GUIDE_REWARD)
    local rewardName = Kit.Text(card, "large", C.white)
    rewardName:SetPoint("TOPLEFT", rewardLabel, "BOTTOMLEFT", 0, -4)
    rewardName:SetPoint("RIGHT", card, "RIGHT")
    rewardName:SetWordWrap(false)
    local facts = Kit.Text(card, "small", C.muted)
    facts:SetPoint("TOPLEFT", rewardName, "BOTTOMLEFT", 0, -5)
    local _, stepTotal = Guide.Progress(g)
    local dot = FDJ.Paint("dim", "   ·   ")
    local sideText = L.GUIDE_BOTH_SIDES
    for _, st in ipairs(g.steps or {}) do
        if st.textA or st.textH then
            local me = FDJ.Faction() == "Horde" and "Horde" or "Alliance"
            sideText = Guide.FactionIcon(me) .. " " .. me .. " route"
            break
        end
    end
    facts:SetText(L.LEVEL .. " " .. FDJ.Paint("good", g.level .. "+") .. dot .. L.GUIDE_STEP_COUNT:format(stepTotal)  .. dot .. sideText)

    local function paintReward()
        if not main then return end
        big:SetItem(main)
        local name, _, quality = C_Item.GetItemInfo(main)
        local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        rewardName:SetText(name or g.reward or "")
        if qc then rewardName:SetTextColor(qc.r, qc.g, qc.b) end
    end
    if main and C_Item.GetItemInfo(main) == nil then C_Item.RequestLoadItemDataByID(main) end
    paintReward()

    local tierCards = {}
    if g.tiers then
        card:Hide()
        for i, tier in ipairs(g.tiers) do
            local t = CreateFrame("Frame", nil, top)
            t:SetHeight(104)
            Kit.Fill(t, C.field, 0.8)
            t.edge = Kit.Edge(t, C.borderDim)
            t.count = Kit.Text(t, "large", C.white)
            t.count:SetPoint("TOPLEFT", 12, -10)
            t.count:SetText(tier.books .. " books")
            t.level = Kit.Text(t, "small", C.accent)
            t.level:SetPoint("BOTTOMRIGHT", -10, 22)
            t.level:SetText(L.LEVEL .. " " .. tier.level .. "+")
            t.state = Kit.Text(t, "small", C.muted, "RIGHT")
            t.state:SetPoint("TOPRIGHT", -12, -12)
            t.name = Kit.Text(t, "small", C.muted)
            t.name:SetPoint("TOPLEFT", t.count, "BOTTOMLEFT", 0, -5)
            t.name:SetPoint("RIGHT", t, "RIGHT", -12, 0)
            t.name:SetText(tier.name)
            local last
            for _, itemID in ipairs(tier.items) do
                local b = Kit.ItemIcon(t, 34)
                if last then b:SetPoint("LEFT", last, "RIGHT", 6, 0) else b:SetPoint("BOTTOMLEFT", 12, 12) end
                if C_Item.GetItemInfo(itemID) == nil then C_Item.RequestLoadItemDataByID(itemID) end
                b:SetItem(itemID)
                tiles[#tiles + 1] = b
                last = b
            end
            t.tier = tier
            tierCards[i] = t
        end
    end
    local function layTiers(width)
        if #tierCards == 0 then return end
        local w = math.max(200, (width or top:GetWidth() or 700) - 32)
        local cols = math.max(1, math.min(#tierCards, math.floor((w + 10) / 218)))
        if cols == 3 and #tierCards == 4 then cols = 2 end
        local cw = math.floor((w - (cols - 1) * 10) / cols)
        for i, t in ipairs(tierCards) do
            local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", 16 + c * (cw + 10), -16 - r * 114)
            t:SetWidth(cw)
        end
        headH = 16 + math.ceil(#tierCards / cols) * 114 + 6
        wash:SetPoint("BOTTOMLEFT", top, "TOPLEFT", 1, -headH)
    end
    local function paintTiers()
        local hand, found = handed(g), 0
        for i in ipairs(g.steps) do if hand[i] then found = found + 1 end end
        for _, t in ipairs(tierCards) do
            local tier = t.tier
            local turned = completed(tier.quest)
            if turned then
                t.state:SetText(FDJ.Paint("good", "Done"))
                Kit.EdgeColor(t, C.good, 0.6)
            else
                local have = math.min(found, tier.books)
                t.state:SetText(FDJ.Paint(have >= tier.books and "good" or "dim", have .. " / " .. tier.books))
                Kit.EdgeColor(t, have >= tier.books and C.accent or C.borderDim, have >= tier.books and 0.8 or 1)
            end
        end
    end

    if g.extras and #g.extras > 0 then
        local divider = top:CreateTexture(nil, "ARTWORK")
        divider:SetPoint("TOPLEFT", card, "TOPRIGHT", 14, 2)
        divider:SetHeight(64)
        Addon.UIKit.PixelLine(divider, true)
        divider:SetColorTexture(RGB(C.borderDim))
        local along = Kit.Text(top, "small", C.accent)
        along:SetPoint("TOPLEFT", divider, "TOPRIGHT", 18, -2)
        along:SetText(L.GUIDE_ALONG)
        local alongSub = Kit.Text(top, "tiny", C.dim)
        alongSub:SetPoint("LEFT", along, "RIGHT", 8, 0)
        alongSub:SetText(L.GUIDE_ALONG_SUB)
        local last
        for i, itemID in ipairs(g.extras) do
            local b = Kit.ItemIcon(top, 36)
            if last then b:SetPoint("LEFT", last, "RIGHT", 6, 0) else b:SetPoint("TOPLEFT", along, "BOTTOMLEFT", 0, -8) end
            if C_Item.GetItemInfo(itemID) == nil then C_Item.RequestLoadItemDataByID(itemID) end
            b:SetItem(itemID)
            tiles[#tiles + 1] = b
            last = b
        end
    end
    FDJ:On("GET_ITEM_INFO_RECEIVED", function(_, ok)
        if ok == false or not view:IsVisible() then return end
        FDJ.Debounce("guidetiles", 0.2, function()
            if not view:IsVisible() then return end
            for _, b in ipairs(tiles) do if b.itemID then b:SetItem(b.itemID) end end
            paintReward()
        end)
    end)

    local rule = top:CreateTexture(nil, "ARTWORK")
    layTiers()
    rule:SetPoint("TOPLEFT", 16, -headH)
    rule:SetPoint("TOPRIGHT", -16, -headH)
    Addon.UIKit.PixelLine(rule)
    rule:SetColorTexture(RGB(C.borderDim))
    local intro
    local startPick, libraryBtn
    if g.optimize or g.library then
        intro = CreateFrame("Frame", nil, top)
        intro:SetPoint("TOPLEFT", rule, "BOTTOMLEFT", 0, -10)
        intro:SetPoint("RIGHT", -16, 0)
        -- the route settings read as one filter bar: a small caption over each part
        local barH = g.optimize and 50 or 28
        intro:SetHeight(barH)
        intro.GetStringHeight = function() return barH end
        local CY = g.optimize and -11 or 0
        local function caption(over, text)
            local c = Kit.Text(intro, "small", C.muted)
            c:SetPoint("BOTTOMLEFT", over, "TOPLEFT", 1, 5)
            c:SetText(text)
            return c
        end
        local function divider(after)
            local d = intro:CreateTexture(nil, "ARTWORK")
            Addon.UIKit.PixelLine(d, true)
            d:SetHeight(40)
            d:SetPoint("LEFT", after, "RIGHT", 10, 6)
            d:SetColorTexture(RGB(C.borderDim))
            return d
        end
        local K = Addon.UIKit
        if g.optimize and K and K.Dropdown then
            startPick = K.Dropdown(intro, 190, function(self)
                local items = {}
                local _, chosen = Guide.Start(g)
                local mine = Guide.Start(g)
                local _, myRace = UnitRace and UnitRace("player")
                items[#items + 1] = { text = Guide.RaceIcon(myRace) .. "  My race", selected = not chosen, onClick = function() Guide.SetStart(g, nil) end }
                items[#items + 1] = { text = Guide.HereIcon() .. "  My location  |cff8a8f98where I stand now|r", selected = mine[1] == "HERE",
                    onClick = function() Guide.SetStart(g, "HERE") end }
                for _, side in ipairs({ "Alliance", "Horde" }) do
                    items[#items + 1] = { text = Guide.FactionIcon(side) .. " " .. side, header = true, isTitle = true, disabled = true }
                    for _, st in ipairs(Guide.STARTS) do
                        if st[3] == side then
                            items[#items + 1] = { text = "   " .. Guide.RaceIcon(st[1]) .. "  " .. st[2] .. "  |cff8a8f98" .. st[4] .. "|r", selected = chosen and mine == st,
                                onClick = function() Guide.SetStart(g, st[1]) end }
                        end
                    end
                end
                K.openMenu(self, items)
            end)
            startPick:SetHeight(26)
            startPick:SetPoint("LEFT", 0, CY)
            caption(startPick, "Start from")
            startPick.tipBody = "Books can be found and handed in in any order. The list is a route from this start: nearest book next, the low-level books first."
        end
        if g.optimize and K and K.Segmented and K.Dropdown then
            local function toggle(label, key, tip)
                local b = K.Button(intro, label, 84, 26)
                function b:Sync() self:SetKind(Guide.Filter(g)[key] and "primary" or "ghost") end
                b:SetScript("OnClick", function(self) Guide.SetFilter(g, key, not Guide.Filter(g)[key]) self:Sync() end)
                K.Tip(b, label, tip)
                return b
            end
            local lvlBtn = toggle("By level", "byLevel", "Books you can get at your level first, then the rest ten levels at a time.")
            local d1 = divider(startPick)
            lvlBtn:SetPoint("LEFT", startPick, "RIGHT", 21, 0)
            caption(lvlBtn, "Order")
            local nearBtn = toggle("Nearest", "nearest", "Always the nearest book next, from your start. With By level on too: nearest within each level group.")
            nearBtn:SetPoint("LEFT", lvlBtn, "RIGHT", 4, 0)
            intro.lvlBtn, intro.nearBtn = lvlBtn, nearBtn
            local order = nearBtn
            if K.Stepper then
                local lv = K.Stepper(intro, 1, 60, 1, function(v) Guide.SetFilter(g, "level", v) end, "")
                lv.format = function(v) return "Lvl " .. v end
                lv:SetWidth(96)
                divider(order)
                lv:SetPoint("LEFT", order, "RIGHT", 21, 0)
                caption(lv, "Plan for level")
                K.Tip(lv, "Level", "The level the route plans for (with By level on). Starts at yours; right-click to follow your level again.")
                lv:EnableMouse(true)
                lv:SetScript("OnMouseUp", function(_, b) if b == "RightButton" then Guide.SetFilter(g, "level", nil) end end)
                intro.level = lv
                order = lv
            end
            local CONT = { { "all", "All continents" }, { "ek", "Eastern Kingdoms" }, { "kal", "Kalimdor" } }
            local SIDE = { { "all", "All zones" }, { "Alliance", Guide.FactionIcon("Alliance") .. " Alliance zones" }, { "Horde", Guide.FactionIcon("Horde") .. " Horde zones" }, { "Contested", "Contested zones" } }
            local function pickFrom(list, key)
                local d = K.Dropdown(intro, 150, function(self)
                    local items = {}
                    for _, it in ipairs(list) do
                        items[#items + 1] = { text = it[2], selected = Guide.Filter(g)[key] == it[1], onClick = function() Guide.SetFilter(g, key, it[1]) end }
                    end
                    K.openMenu(self, items)
                end)
                d:SetHeight(26)
                function d:Paint()
                    for _, it in ipairs(list) do if it[1] == Guide.Filter(g)[key] then self:SetText(it[2]) end end
                end
                return d
            end
            intro.cont = pickFrom(CONT, "cont")
            divider(order)
            intro.cont:SetPoint("LEFT", order, "RIGHT", 21, 0)
            caption(intro.cont, "Show books in")
            intro.side = pickFrom(SIDE, "side")
            intro.side:SetPoint("LEFT", intro.cont, "RIGHT", 8, 0)
            intro:SetScript("OnSizeChanged", function(self, w)
                w = w or 900
                local fixed = 21 + 84 + 4 + 84 + (intro.level and (21 + 96) or 0) + 21 + 8
                local spare = w - fixed
                local pick = math.max(170, math.min(280, spare - 2 * 130))
                local each = math.max(96, math.min(150, math.floor((spare - pick) / 2)))
                if startPick then startPick:SetWidth(pick) end
                intro.cont:SetWidth(each)
                intro.side:SetWidth(each)
            end)
        end
    else
        intro = Kit.Text(top, "small", C.muted)
        intro:SetPoint("TOPLEFT", rule, "BOTTOMLEFT", 0, -10)
        intro:SetPoint("RIGHT", -16, 0)
        intro:SetWordWrap(true)
        intro:SetText(g.summary)
    end

    local progress = Kit.Text(top, "small", C.white)
    progress:SetPoint("BOTTOMLEFT", 16, 48)
    local percent = Kit.Text(top, "small", C.muted, "RIGHT")
    percent:SetPoint("BOTTOMRIGHT", -16, 48)
    local track = top:CreateTexture(nil, "ARTWORK")
    track:SetPoint("BOTTOMLEFT", 16, 40)
    track:SetPoint("BOTTOMRIGHT", -16, 40)
    track:SetHeight(4)
    track:SetColorTexture(1, 1, 1, 0.08)
    local fill = top:CreateTexture(nil, "OVERLAY")
    fill:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT")
    fill:SetHeight(4)

    local buttons = {}
    local function button(text, kind, glyph, fn, tip)
        local b = Kit.Button(top, text, nil, 26, fn, kind, glyph)
        b.tipBody = tip
        b.tip = tip and text
        buttons[#buttons + 1] = b
        return b
    end
    local show = button(L.GUIDE_SHOW_ROUTE, "primary", "ui-route", function()
        if Guide.IsShown(g) then Guide.Hide(g) else Guide.Show(g) end
    end, L.GUIDE_SHOW_TIP)
    local reset
    if not (g.itemSteps or g.questSteps) then
        reset = button(L.GUIDE_RESET, nil, "fc:icon-reset", function()
            Kit.Confirm(L.GUIDE_RESET_Q, function()
                wipe(Guide.Done(g))
                Guide.SetDone(g, 0, false)
            end)
        end)
        reset:SetPoint("BOTTOMRIGHT", -16, 8)
    end
    show:SetPoint("BOTTOMLEFT", 16, 8)
    local lib = Guide.Library(g)
    if lib then
        libraryBtn = button("Library pin", nil, "ui-wowpin", function() Guide.PinLibrary(g) end,
            ("%s, %s - %s (%.1f, %.1f). Hand each book in here."):format(lib.npc, lib.where, lib.zone, lib.x, lib.y))
        libraryBtn.tip = "Library: " .. lib.npc
        if libraryBtn.glyph then
            libraryBtn.glyph:SetAlpha(0)
            local pi = Kit.PinIcon(libraryBtn, 18)
            pi:SetPoint("CENTER", libraryBtn.glyph, "CENTER", 0, 1)
        end
        local libWay = Kit.WaypointButton(top, 26, function()
            local m, x, y = spotOf(lib)
            return m, x, y, lib.npc
        end)
        if reset then libWay:SetPoint("RIGHT", reset, "LEFT", -6, 0) else libWay:SetPoint("BOTTOMRIGHT", -16, 8) end
        libraryBtn:SetPoint("RIGHT", libWay, "LEFT", -4, 0)
    end

    local scroll = Kit.Scroller(view)
    scroll:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -10)
    scroll:SetPoint("BOTTOMRIGHT")
    -- the Classic look shows stone behind pages, so the list sits in the game's inset like the panel above it
    if Addon.Skin then Addon.Skin.Inset(scroll) end
    local rows = Kit.Pool(function() return stepRow(scroll.content, g, view) end)

    local function refresh()
        if not view:IsVisible() then return end
        local n, total = Guide.Progress(g)
        if g.optimize and g.order == false then g.order = nil end
        if g.optimize and Guide.Start(g)[1] == "HERE" then g.order = nil end
        if intro.cont then intro.cont:Paint() intro.side:Paint() end
        if intro.level then
            intro.level:SetValue(Guide.Level(g))
            intro.level:SetAlpha(Guide.Filter(g).byLevel and 1 or 0.45)
        end
        if intro.lvlBtn then intro.lvlBtn:Sync() intro.nearBtn:Sync() end
        if startPick then
            local st, chosen = Guide.Start(g)
            if st[1] == "HERE" then
                startPick:SetText(Guide.HereIcon() .. "  My location")
            else
                startPick:SetText(Guide.RaceIcon(st[1]) .. "  " .. (chosen and st[2] or "My race") .. "  |cff8a8f98" .. st[4] .. "|r")
            end
        end
        local listed = #Guide.Steps(g)
        progress:SetText((g.stepsText or L.GUIDE_STEPS):format(n, total) .. (listed < total and FDJ.Paint("dim", ("   ·   %d shown by your filters"):format(listed)) or ""))
        percent:SetText(math.floor(100 * n / math.max(1, total) + 0.5) .. "%")
        if #tierCards > 0 then
            layTiers(top:GetWidth())
            rule:SetPoint("TOPLEFT", 16, -headH)
            rule:SetPoint("TOPRIGHT", -16, -headH)
            paintTiers()
        end
        top:SetHeight(headH + 10 + intro:GetStringHeight() + 14 + 64)
        local w = track:GetWidth()
        fill:SetWidth(math.max(1, (w > 0 and w or 400) * n / math.max(1, total)))
        fill:SetColorTexture(RGB(n == total and C.good or C.accent))
        fill:SetShown(n > 0)
        local shown = Guide.IsShown(g)
        show:SetLabel(shown and L.GUIDE_HIDE_ROUTE or L.GUIDE_SHOW_ROUTE)
        show:SetKind(shown and "danger" or "primary")
        rows:Reset()
        local done = Guide.Done(g)
        local nextEntry = Guide.Next(g)
        local y = 0
        local width = math.max(240, scroll.content:GetWidth())
        for idx, entry in ipairs(Guide.Steps(g)) do
            local row = rows:Get()
            local step = entry.step
            row.step, row.index = step, entry.index
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("RIGHT", scroll.content, "RIGHT")
            local finished = done[entry.index]
            local isNext = nextEntry == entry or (nextEntry and nextEntry.index == entry.index)
            if g.itemSteps then
                local BOOKS = { "01", "02", "03", "04", "05", "06", "07", "08", "09", "10", "11" }
                row.num:SetSize(32, 32)
                row.num.dot:SetTexture("Interface\\Icons\\INV_Misc_Book_" .. BOOKS[(entry.index - 1) % #BOOKS + 1])
                Addon.UIKit.Crop(row.num.dot)
                row.num.dot:SetVertexColor(1, 1, 1)
                row.num.dot:SetDesaturated(finished and true or false)
                row.num.dot:SetAlpha(finished and 0.55 or 1)
                row.num.text:SetText("")
                row.num.badge:Show()
                row.num.badge.text:SetText(idx)
                Kit.EdgeColor(row.num.badge, isNext and C.accent or C.borderDim)
                row.num.check:SetShown(finished and true or false)
                local st = Guide.Status(g, entry.index)
                row.check:Hide()
                row.status:Show()
                row.status.text:SetText(st == "handed" and FDJ.Paint("good", "Handed in") or st == "bags" and FDJ.Paint("accent", "In your bags")
                    or finished and FDJ.Paint("good", "Found") or "")
            else
                row.num.dot:SetVertexColor(RGB(finished and C.good or (isNext and C.accent or C.edge)))
                row.num.text:SetText(finished and "" or idx)
                row.num.check:SetShown(finished and true or false)
                if g.questSteps then
                    local st = Guide.Status(g, entry.index)
                    row.check:Hide()
                    row.status:Show()
                    row.status.text:SetText(st == "done" and FDJ.Paint("good", "Done") or st == "active" and FDJ.Paint("accent", "On this quest")
                        or FDJ.Paint("dim", "Not started"))
                else
                    row.status:Hide()
                    row.check:Show()
                end
            end
            row.title:SetText(step.title)
            row.title:SetTone(finished and C.muted or C.white)
            row.where:SetText(step.zone .. FDJ.Paint(finished and "dim" or "muted", ("   %.1f, %.1f"):format(step.x, step.y)))
            row.where:SetTone(finished and C.dim or C.accent)
            local pinned = pinnedAt(step)
            row.flag:SetText(pinned and L.GUIDE_PINNED or (isNext and L.GUIDE_NEXT or ""))
            row.pin.icon:SetDesaturated(not pinned)
            row.pin.icon:SetAlpha(pinned and 1 or 0.6)
            Kit.ShowCancel(row.pin, pinned)
            row.share:SetShown(pinned and true or false)
            row.edge:SetColorTexture(RGB(C.accent, isNext and 1 or 0))
            row.bg:SetColorTexture(1, 1, 1, isNext and 0.045 or (idx % 2 == 0 and 0.018 or 0))
            row.check:Sync()
            row.text:SetWidth(math.min(width - 200, 860))
            row.text:SetText(Guide.StepText(step))
            row.text:SetTextColor(RGB(finished and C.dim or C.muted))
            local height = math.max(64, 50 + row.text:GetStringHeight() + 12)
            row:SetHeight(height)
            y = y + height
        end
        scroll:SetContentHeight(y)
    end
    view:SetScript("OnShow", function()
        if g.itemSteps and FDJ.char then Guide.CheckBags() end
        refresh()
    end)
    view:SetScript("OnSizeChanged", function() FDJ.Debounce("guideview", 0.05, refresh) end)
    FDJ:On("FDJ_GUIDE", refresh)
    FDJ:On("FDJ_PINS", function() FDJ.Debounce("guidepins", 0.1, refresh) end)
    FDJ:On("FDJ_ROUTES", function() FDJ.Debounce("guideroutes", 0.1, refresh) end)
    return view
end
