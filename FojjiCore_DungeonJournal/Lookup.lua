local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

FDJ.ByKey = {}
FDJ.ByInstance = {}
FDJ.QuestHome = {}
FDJ.LootSources = {}
FDJ.NpcBoss = {}
FDJ.QuestNeeds = {}
FDJ.GiverQuests = {}
FDJ.TagOf = {}

local SEQ = { 0, 4, 5, 6, 7, 8, 9, 10, 11, 1, 2, 3 }

for _, id in ipairs(FDJ.ItemTags.added) do FDJ.TagOf[id] = "added" end
for _, id in ipairs(FDJ.ItemTags.reworked) do FDJ.TagOf[id] = "reworked" end

function FDJ.DropPercent(odds)
    local n = tonumber(odds)
    if not n then return "" end
    if n > 0 and n < 0.01 then return "<0.01" end
    return tostring(math.floor(n * 100 + 0.5) / 100)
end

local function indexLoot(boss, shared)
    for i, item in ipairs(boss.loot) do
        if not (shared and tContains(shared, item)) and not (boss.given and boss.given[item]) then
            local list = FDJ.LootSources[item] or {}
            FDJ.LootSources[item] = list
            list[#list + 1] = { boss = boss, odds = boss.odds and boss.odds[i] or nil }
        end
    end
end

for index, d in ipairs(FDJ.Dungeons) do
    d.index = index
    FDJ.ByKey[d.key] = d
    local same = FDJ.ByInstance[d.instance]
    if not same then
        same = {}
        FDJ.ByInstance[d.instance] = same
    end
    same[#same + 1] = d
    for b, boss in ipairs(d.bosses) do
        boss.index = b
        boss.dungeon = d
        if boss.npc then FDJ.NpcBoss[boss.npc] = boss end
        for _, alt in ipairs(boss.alt or {}) do FDJ.NpcBoss[alt] = boss end
        indexLoot(boss)
    end
    if d.trash and #d.trash > 0 then
        local t = { n = "Trash drops", trash = true, dungeon = d, f = 1, icon = FDJ.TRASH_ICON, loot = d.trash }
        d.trashBoss = t
        indexLoot(t)
    end
    for _, qid in ipairs(d.quests) do
        local home = FDJ.QuestHome[qid]
        if not home then
            home = {}
            FDJ.QuestHome[qid] = home
        end
        home[#home + 1] = d
    end
end

local function buildLootRows(d)
    if not d.extras and not d.trashBoss and not d.unknownBoss and not d.pendingLoot and not (d.raid and d.rewards) then return end
    local rows = {}
    if d.unknownBoss then rows[#rows + 1] = d.unknownBoss end
    if d.pendingLoot then rows[#rows + 1] = d.pendingLoot end
    for _, reward in ipairs(d.raid and d.rewards or {}) do if not reward.row.under then rows[#rows + 1] = reward.row end end
    if d.trashBoss then rows[#rows + 1] = d.trashBoss end
    for _, source in ipairs(d.extras or {}) do
        source.dungeon, source.f, source.trash = d, source.f or 1, true
        rows[#rows + 1] = source
        indexLoot(source)
    end
    for _, boss in ipairs(d.bosses) do rows[#rows + 1] = boss end
    d.lootRows = rows
end
for _, d in ipairs(FDJ.Dungeons) do buildLootRows(d) end
local raidMaps = {}
for _, raid in ipairs(FDJ.Raids or {}) do
    if raid.mapInstance and raid.floors[1] then raidMaps[raid.mapInstance] = raid end
    for _, boss in ipairs(raid.bosses) do indexLoot(boss, raid.every) end
    if raid.every then indexLoot({ n = "All bosses", trash = true, dungeon = raid, f = 1, loot = raid.every }) end
    if raid.trashBoss then indexLoot(raid.trashBoss) end
    if raid.unknownBoss then indexLoot(raid.unknownBoss) end
    if raid.pendingLoot then indexLoot(raid.pendingLoot) end
    for _, reward in ipairs(raid.rewards or {}) do indexLoot(reward.row) end
    buildLootRows(raid)
end

local faceByName = {}
for _, d in ipairs(FDJ.Dungeons) do
    for _, boss in ipairs(d.bosses) do
        if boss.face then faceByName[boss.n:lower()] = boss.face end
    end
end

for _, raid in ipairs(FDJ.Raids or {}) do
    for _, boss in ipairs(raid.bosses) do
        if boss.face then faceByName[boss.n:lower()] = boss.face end
    end
end

function Addon.BossPortrait(npc, name)
    local boss = npc and FDJ.NpcBoss[npc]
    if boss and boss.face then return boss.face end
    return type(name) == "string" and faceByName[name:lower()] or nil
end

for qid, q in pairs(FDJ.QuestBook) do
    q.id = qid
    for _, item in ipairs(q.need or {}) do
        local list = FDJ.QuestNeeds[item]
        if not list then
            list = {}
            FDJ.QuestNeeds[item] = list
        end
        list[#list + 1] = qid
    end
    if q.by then
        local list = FDJ.GiverQuests[q.by]
        if not list then
            list = {}
            FDJ.GiverQuests[q.by] = list
        end
        list[#list + 1] = qid
    end
end

-- the pocket and dock use the short name where a wing has one (LBRS, UBRS)
function FDJ.ShortTitle(d)
    return d.short or FDJ.DungeonTitle(d)
end

function FDJ.DungeonTitle(d)
    if d.family then return d.family .. ": " .. d.name end
    return d.name
end

function FDJ.FloorLabel(d, index)
    local floor = d.floors[index]
    if floor and floor[2] then return floor[2] end
    if #d.floors == 1 then return FDJ.L.MAP end
    return FDJ.L.LEVEL_N:format(index)
end

local zoneArt = {}

local function worldTiles(mapID)
    if zoneArt[mapID] ~= nil then return zoneArt[mapID] or nil end
    local found = false
    if C_Map and C_Map.GetMapArtLayerTextures then
        local ok, tiles = pcall(C_Map.GetMapArtLayerTextures, mapID, 1)
        if ok and type(tiles) == "table" and #tiles > 0 then
            local cols = 4
            if C_Map.GetMapArtLayers then
                local ok2, layers = pcall(C_Map.GetMapArtLayers, mapID)
                local layer = ok2 and type(layers) == "table" and layers[1]
                if layer and layer.layerWidth and layer.tileWidth and layer.tileWidth > 0 then
                    cols = math.ceil(layer.layerWidth / layer.tileWidth)
                end
            end
            found = { list = tiles, wide = cols }
        end
    end
    zoneArt[mapID] = found
    return found or nil
end

function FDJ.ChartTiles(chartID)
    local chart = FDJ.Charts[chartID]
    if not chart then
        local art = chartID and chartID > 0 and worldTiles(chartID)
        if art then return art.list, art end
        return nil
    end
    if chart.image then
        chart.list = chart.list or { chart.image }
        return chart.list, chart
    end
    if not chart.list then
        if chart.seq then
            local list = {}
            for i, offset in ipairs(SEQ) do list[i] = chart.seq + offset end
            chart.list = list
        else
            chart.list = chart.tiles
        end
        -- The static file numbers can point at English-only art. Take the
        -- client's localised tiles when the whole floor uses the same grid.
        local art = worldTiles(chartID)
        if art and art.wide == 4 and #art.list == 12 then
            local complete = true
            for i = 1, 12 do
                local file = art.list[i]
                if type(file) ~= "number" or file <= 0 then complete = false break end
            end
            if complete then chart.fallback, chart.list = chart.list, art.list end
        end
    end
    return chart.list, chart
end

function FDJ.ItemNameOf(itemID)
    local name, _, quality = C_Item.GetItemInfo(itemID)
    return name, quality
end

-- an item's name for a list row: the game's name once it has it; while it loads "Loading...";
-- an item the game doesn't have at all (another client, or a changed item) gets a name from the
-- addon's own data, or its number, instead of "Loading..." forever
local missing, asked, tries = {}, {}, {}
function FDJ.ItemMissing(itemID) return missing[itemID] == true end
function FDJ.ItemLabel(itemID)
    local name, _, quality = C_Item.GetItemInfo(itemID)
    if name then
        if missing[itemID] or asked[itemID] then missing[itemID], asked[itemID], tries[itemID] = nil, nil, nil end
        return name, quality
    end
    if not missing[itemID] and C_Item.DoesItemExistByID then
        local ok, exists = pcall(C_Item.DoesItemExistByID, itemID)
        if ok and exists == false then missing[itemID] = true end
    end
    if not missing[itemID] then
        FDJ.RequestItem(itemID, true)
        return FDJ.L.LOADING, nil, true
    end
    local PD = Addon.ProfessionData
    local known = PD and PD.items and PD.items[itemID]
    if known then return known[1], known[2] end
    return "Item " .. itemID .. " (not in this game version)", 0
end
local function itemResult(itemID, ok)
    if not itemID or not (asked[itemID] or missing[itemID]) then return end
    if ok == false then
        if asked[itemID] then missing[itemID] = true end
    elseif ok then
        missing[itemID] = nil
    else
        return
    end
    asked[itemID], tries[itemID] = nil, nil
end
FDJ:On("ITEM_DATA_LOAD_RESULT", itemResult)
FDJ:On("GET_ITEM_INFO_RECEIVED", itemResult)

function FDJ.RangeColor(d)
    local level = FDJ.Level()
    local lo, hi = d.range[1], d.range[2]
    if level < lo - 2 then return FDJ.Colors.bad end
    if level < lo then return FDJ.Colors.amber end
    if level <= hi then return FDJ.Colors.good end
    if level <= hi + 5 then return FDJ.Colors.muted end
    return FDJ.Colors.dim
end

function FDJ.ListRangeColor(d, faded)
    if FDJ.Level() > d.range[2] + 2 then return faded or FDJ.Colors.dim end
    return FDJ.RangeColor(d)
end

function FDJ.FitsLevel(d)
    local level = FDJ.Level()
    return level >= d.range[1] - 2 and level <= d.range[2] + 2
end

local ZONE_HINTS = {
    ["Durotar"] = 1411, ["Mulgore"] = 1412, ["The Barrens"] = 1413, ["Alterac Mountains"] = 1416,
    ["Arathi Highlands"] = 1417, ["Badlands"] = 1418, ["Blasted Lands"] = 1419, ["Tirisfal Glades"] = 1420,
    ["Silverpine Forest"] = 1421, ["Western Plaguelands"] = 1422, ["Eastern Plaguelands"] = 1423,
    ["Hillsbrad Foothills"] = 1424, ["The Hinterlands"] = 1425, ["Dun Morogh"] = 1426, ["Searing Gorge"] = 1427,
    ["Burning Steppes"] = 1428, ["Elwynn Forest"] = 1429, ["Deadwind Pass"] = 1430, ["Duskwood"] = 1431,
    ["Loch Modan"] = 1432, ["Redridge Mountains"] = 1433, ["Stranglethorn Vale"] = 1434, ["Swamp of Sorrows"] = 1435,
    ["Westfall"] = 1436, ["Wetlands"] = 1437, ["Teldrassil"] = 1438, ["Darkshore"] = 1439, ["Ashenvale"] = 1440,
    ["Thousand Needles"] = 1441, ["Stonetalon Mountains"] = 1442, ["Desolace"] = 1443, ["Feralas"] = 1444,
    ["Dustwallow Marsh"] = 1445, ["Tanaris"] = 1446, ["Azshara"] = 1447, ["Felwood"] = 1448,
    ["Un'Goro Crater"] = 1449, ["Moonglade"] = 1450, ["Silithus"] = 1451, ["Winterspring"] = 1452,
    ["Stormwind City"] = 1453, ["Orgrimmar"] = 1454, ["Ironforge"] = 1455, ["Thunder Bluff"] = 1456,
    ["Darnassus"] = 1457, ["Undercity"] = 1458, ["Blackrock Mountain"] = 1427,
    ["Zephras Isle"] = 2521, ["Riverglades"] = 2548, ["Mount Hyjal"] = 2482, ["Shen'dralas"] = 2652,
}

local ENTRANCES = {
    { { "ragefire" }, "Orgrimmar", 51.8, 49.6 },
    { { "hallofthanes" }, "Ironforge", 43.5, 52.0 },
    { { "lordaeron" }, "Tirisfal Glades", 63.4, 67.4 },
    { { "excavation" }, "Wetlands", 47.7, 56.2 },
    { { "dalaran" }, "Alterac Mountains", 8.5, 59.3 },
    -- Credit: Drowned City entrance from Warcraft Tavern (Sunken Hollow, past the Vile Reef)
    { { "drowned" }, "Stranglethorn Vale", 21.4, 27.9 },
    -- Credit: Krol'dok Stronghold entrance from Warcraft Tavern (cave west of the fortress gates)
    { { "kroldok" }, "Riverglades", 37.5, 37.5 },
    { { "alcaz" }, "Dustwallow Marsh", 75.5, 13.7 },
    { { "shaper" }, "Un'Goro Crater", 48.1, 6.1 },
    -- Blackmaw Hold entrance from Warcraft Tavern's dungeon guide (furbolg tunnel, 38.7, 33.4)
    { { "blackmaw" }, "Azshara", 38.7, 33.4 },
    { { "wailing" }, "The Barrens", 46.0, 36.6 },
    { { "deadmines" }, "Westfall", 42.5, 71.7 },
    { { "shadowfang" }, "Silverpine Forest", 44.9, 67.6 },
    { { "blackfathom" }, "Ashenvale", 14.3, 14.0 },
    { { "stockade" }, "Stormwind City", 50.4, 66.4 },
    { { "gnomeregan" }, "Dun Morogh", 24.4, 39.8 },
    { { "kraul" }, "The Barrens", 42.6, 90.0 },
    { { "sm_graveyard", "sm_library", "sm_armory", "sm_cathedral" }, "Tirisfal Glades", 84.8, 30.8 },
    { { "downs" }, "The Barrens", 50.8, 92.9 },
    { { "uldaman" }, "Badlands", 44.2, 12.0 },
    { { "zulfarrak" }, "Tanaris", 38.8, 20.1 },
    { { "maraudon" }, "Desolace", 29.1, 62.6 },
    { { "sunken" }, "Swamp of Sorrows", 69.6, 53.6 },
    { { "brd", "lbrs", "ubrs" }, "Searing Gorge", 34.8, 85.3 },
    { { "brd", "lbrs", "ubrs" }, "Burning Steppes", 29.4, 38.3 },
    { { "dm_east", "dm_north", "dm_west" }, "Feralas", 59.2, 43.6 },
    { { "scholomance" }, "Western Plaguelands", 69.8, 73.3 },
    { { "strat_live", "strat_undead" }, "Eastern Plaguelands", 31.3, 15.7 },
    { { "raid_onyxia" }, "Dustwallow Marsh", 52.0, 77.0 },
    { { "raid_hyjal" }, "Mount Hyjal", 89.0, 32.0 },
    { { "raid_hyjal" }, "Hyjal", 89.0, 32.0 },
    { { "raid_barrow" }, "Mount Hyjal", 70.0, 62.0 },
    { { "raid_barrow" }, "Hyjal", 70.0, 62.0 },
    { { "raid_barrow" }, "Winterspring", 51.0, 47.0 },
}

function FDJ.ZoneList()
    local groups = {}
    for name, id in pairs(ZONE_HINTS) do
        if name ~= "Blackrock Mountain" then
            local info = C_Map.GetMapInfo(id)
            local parent = info and info.parentMapID and C_Map.GetMapInfo(info.parentMapID)
            local key = parent and parent.name or "?"
            groups[key] = groups[key] or { id = parent and parent.mapID }
            table.insert(groups[key], { name = info and info.name or name, id = id })
        end
    end
    local out = {}
    for continent, list in pairs(groups) do
        table.sort(list, function(a, b) return a.name < b.name end)
        out[#out + 1] = { name = continent, id = list.id, zones = list }
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function plain(text)
    return (text or ""):lower():gsub("^the ", ""):gsub("[^%a]", "")
end

-- a map's entrances don't change while you play: worked out once for each map, and again after a loading screen
local entranceCache = {}
FDJ:On("PLAYER_ENTERING_WORLD", function() wipe(entranceCache) end)
function FDJ.Entrances(mapID)
    local cached = mapID and entranceCache[mapID]
    if cached then return cached end
    local out = {}
    local found = {}
    if mapID and C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap then
        local ok, list = pcall(C_EncounterJournal.GetDungeonEntrancesForMap, mapID)
        if ok and type(list) == "table" then
            for _, e in ipairs(list) do
                local name = plain(e.name)
                local keys = {}
                for _, d in ipairs(FDJ.Dungeons) do
                    if plain(d.name) == name or plain(d.family) == name or plain(FDJ.DungeonTitle(d)) == name then keys[#keys + 1] = d.key end
                end
                for _, d in ipairs(FDJ.Raids or {}) do
                    if d.key ~= "raid_onyxia" and (plain(d.name) == name or plain(d.aka) == name) then keys[#keys + 1] = d.key end
                end
                local x, y
                if e.position then x, y = FDJ.XY(e.position) end
                if #keys > 0 and x then
                    out[#out + 1] = { keys = keys, m = mapID, x = x, y = y }
                    for _, k in ipairs(keys) do found[k] = true end
                end
            end
        end
    end
    for _, e in ipairs(ENTRANCES) do
        if not found[e[1][1]] then
            local m = FDJ.ZoneMap(e[2])
            if m then out[#out + 1] = { keys = e[1], m = m, x = e[3] / 100, y = e[4] / 100 } end
        end
    end
    if mapID then entranceCache[mapID] = out end
    return out
end

function FDJ.EntranceSpot(key)
    for _, e in ipairs(ENTRANCES) do
        for _, k in ipairs(e[1]) do
            if k == key then
                local m = FDJ.ZoneMap(e[2])
                if m then return { m = m, x = e[3] / 100, y = e[4] / 100, zone = e[2] } end
            end
        end
    end
end

local zoneNames

local function scanZones()
    zoneNames = {}
    local roots = { 947, 1414, 1415, 946, 12, 13 }
    if C_Map.GetFallbackWorldMapID then table.insert(roots, 1, C_Map.GetFallbackWorldMapID()) end
    for _, root in ipairs(roots) do
        local ok, children = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
        if ok and type(children) == "table" then
            for _, info in ipairs(children) do
                if info.name and not zoneNames[info.name:lower()] then zoneNames[info.name:lower()] = info.mapID end
            end
        end
    end
end

local hintOK = {}
function FDJ.ZoneMap(name)
    if not name then return nil end
    local hint = ZONE_HINTS[name]
    if hint then
        if hintOK[hint] then return hint end
        if C_Map.GetMapInfo(hint) then hintOK[hint] = true return hint end
    end
    if not zoneNames then scanZones() end
    return zoneNames[name:lower()]
end

local seedCache = {}

function FDJ.GiverSpot(name)
    if not name then return nil end
    local cached = seedCache[name]
    if cached ~= nil then return cached or nil end
    local seed = FDJ.Givers[name]
    local mapID = seed and FDJ.ZoneMap(seed[1])
    if mapID then
        cached = { m = mapID, x = seed[2] / 100, y = seed[3] / 100, how = "known" }
    end
    seedCache[name] = cached or false
    return cached
end

local mapNames = {}
function FDJ.MapName(mapID)
    if not mapID then return "?" end
    local name = mapNames[mapID]
    if name then return name end
    local info = C_Map.GetMapInfo(mapID)
    name = info and info.name
    if type(name) == "string" and not FDJ.Secret(name) then mapNames[mapID] = name end
    return name or "?"
end

local function adopt(name, instanceID)
    if type(name) ~= "string" or FDJ.Secret(name) or type(instanceID) ~= "number" or FDJ.Secret(instanceID) then return nil end
    local want = plain(name)
    for _, d in ipairs(FDJ.Dungeons) do
        if (d.instance or 0) < 0 and (plain(d.name) == want or plain(FDJ.DungeonTitle(d)) == want) then
            local old = FDJ.ByInstance[d.instance]
            if old then for i = #old, 1, -1 do if old[i] == d then table.remove(old, i) end end end
            d.instance, d.soon = instanceID, nil
            FDJ.ByInstance[instanceID] = FDJ.ByInstance[instanceID] or {}
            table.insert(FDJ.ByInstance[instanceID], d)
            if FDJ.db then FDJ.db.instanceIDs = FDJ.db.instanceIDs or {} FDJ.db.instanceIDs[d.key] = instanceID end
            return FDJ.ByInstance[instanceID]
        end
    end
end
function FDJ.ApplyLearnedInstances()
    for key, id in pairs(FDJ.db and FDJ.db.instanceIDs or {}) do
        local d = FDJ.ByKey[key]
        if d and (d.instance or 0) < 0 and type(id) == "number" then
            local old = FDJ.ByInstance[d.instance]
            if old then for i = #old, 1, -1 do if old[i] == d then table.remove(old, i) end end end
            d.instance, d.soon = id, nil
            FDJ.ByInstance[id] = FDJ.ByInstance[id] or {}
            table.insert(FDJ.ByInstance[id], d)
        end
    end
end

-- Map routes can belong to a raid without adding it to dungeon runs or quest tracking.
function FDJ.ChartDungeon(key)
    local d = FDJ.ByKey[key] or (FDJ.RaidByKey and FDJ.RaidByKey[key])
    if d and #d.floors > 0 then return d end
end

local function currentInstance(includeRaidMaps)
    local name, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
    if FDJ.Secret(kind) or FDJ.Secret(instanceID) then return nil end
    if kind ~= "party" and kind ~= "raid" then return nil end
    if includeRaidMaps and kind == "raid" and raidMaps[instanceID] then return raidMaps[instanceID] end
    local list = FDJ.ByInstance[instanceID] or adopt(name, instanceID)
    if not list then return nil end
    if #list == 1 then return list[1] end
    local key = FDJ.char and FDJ.char.lastDungeon
    for _, d in ipairs(list) do
        if d.key == key then return d end
    end
    return list[1]
end

function FDJ.CurrentDungeon()
    return currentInstance(false)
end

function FDJ.CurrentMapInstance()
    return currentInstance(true)
end

local HOME_SIDE = {
    hallofthanes = "Alliance", deadmines = "Alliance", stockade = "Alliance", gnomeregan = "Alliance",
    ragefire = "Horde", lordaeron = "Horde", wailing = "Horde", shadowfang = "Horde", kraul = "Horde",
}

function FDJ.DungeonSide(d)
    return d and HOME_SIDE[d.key]
end

local FACTION_RGB = {
    Alliance = { 64, 140, 255 },
    Horde = { 230, 56, 48 },
}

function FDJ.FactionIcon(d, size, keepGap)
    local side = FDJ.DungeonSide(d)
    local px = math.max(6, math.floor((size or 14) * 0.5))
    -- keepGap leaves the same room for dungeons with no side, so names line up
    if not side then return keepGap and ("|TInterface\\Common\\spacer:%d:%d|t  "):format(px, px) or "" end
    local c = FACTION_RGB[side]
    return ("|T%sui-dot:%d:%d:0:0:64:64:0:64:0:64:%d:%d:%d|t  "):format(FDJ.media, px, px, c[1], c[2], c[3])
end

function FDJ.FactionTag(d)
    local side = FDJ.DungeonSide(d)
    if not side then return nil end
    local c = FACTION_RGB[side]
    local label = side == "Alliance" and (FACTION_ALLIANCE or "Alliance") or (FACTION_HORDE or "Horde")
    return ("|cff%02x%02x%02x%s|r"):format(c[1], c[2], c[3], label)
end

function FDJ.IsEnemyDungeon(d)
    local side = FDJ.DungeonSide(d)
    return side ~= nil and side ~= FDJ.Faction()
end

function FDJ.SuggestedDungeon()
    local here = FDJ.CurrentDungeon()
    if here then return here end
    local level, faction = FDJ.Level(), FDJ.Faction()
    local best, bestScore
    for _, d in ipairs(FDJ.Dungeons) do
        if level >= d.range[1] - 1 and level <= d.range[2] and not FDJ.IsEnemyDungeon(d) and (d.instance or 0) > 0 then
            local mid = (d.range[1] + d.range[2]) / 2
            local score = math.abs(level - mid) - (FDJ.DungeonSide(d) == faction and 1.5 or 0)
            if not bestScore or score < bestScore then best, bestScore = d, score end
        end
    end
    if best then return best end
    for _, d in ipairs(FDJ.Dungeons) do
        if not FDJ.IsEnemyDungeon(d) and (d.instance or 0) > 0 and level < d.range[1] then return d end
    end
    return FDJ.Dungeons[#FDJ.Dungeons]
end

local PRIORITY = {
    hallofthanes = { 10, 1 },
    ragefire = { 0, 10 },
    lordaeron = { 2, 10 },
    wailing = { 4, 10 },
    deadmines = { 10, 3 },
    shadowfang = { 6, 9 },
    blackfathom = { 8, 7 },
    excavation = { 9, 3 },
    stockade = { 6, 0 },
    dalaran = { 8, 8 },
    gnomeregan = { 8, 4 },
    kraul = { 5, 9 },
    sm_graveyard = { 7, 8 },
    sm_library = { 7, 8 },
    sm_armory = { 7, 8 },
    sm_cathedral = { 7, 8 },
    downs = { 0, 8 },
    uldaman = { 9, 6 },
    drowned = { 0, 0 }, kroldok = { 0, 0 }, alcaz = { 0, 0 }, blackmaw = { 0, 0 }, shaper = { 0, 0 },
    zulfarrak = { 8, 9 },
    maraudon = { 8, 9 },
    sunken = { 8, 8 },
    brd = { 10, 10 },
    dm_east = { 7, 7 },
    dm_north = { 7, 7 },
    dm_west = { 7, 7 },
    lbrs = { 8, 8 },
    scholomance = { 9, 9 },
    strat_live = { 9, 9 },
    strat_undead = { 9, 9 },
    ubrs = { 8, 8 },
}
FDJ.DungeonPriority = PRIORITY

function FDJ.BestDungeon()
    local level, faction = FDJ.Level(), FDJ.Faction()
    local col = faction == "Horde" and 2 or 1
    local best, bestScore
    for _, d in ipairs(FDJ.Dungeons) do
        local pr = PRIORITY[d.key]
        local weight = pr and pr[col] or 5
        if weight > 0 and level >= d.range[1] and level <= d.range[2] then
            local mid = (d.range[1] + d.range[2]) / 2
            local score = weight - math.abs(level - mid) * 0.6
            if not bestScore or score > bestScore then best, bestScore = d, score end
        end
    end
    return best or FDJ.SuggestedDungeon()
end

function FDJ.DungeonsInZone(mapID)
    local out = {}
    if not mapID then return out end
    for _, d in ipairs(FDJ.Dungeons) do
        if FDJ.ZoneMap(d.zone) == mapID then out[#out + 1] = d end
    end
    return out
end

function FDJ.NpcFromGUID(guid)
    if type(guid) ~= "string" or FDJ.Secret(guid) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
    return nil
end

function FDJ.ItemFromLink(link)
    if type(link) ~= "string" or FDJ.Secret(link) then return nil end
    return tonumber(link:match("item:(%d+)"))
end

local queue, queued = {}, {}
local head, tail, pumping, paused = 1, 0, false, false
local function hasInfo(itemID)
    if C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(itemID) == false then return false end
    local ok, name = pcall(C_Item.GetItemInfo, itemID)
    return ok and name ~= nil
end

local function pump()
    if InCombatLockdown() then paused = true return end
    local sent, checked = 0, 0
    while sent < 8 and checked < 32 and head <= tail do
        local id = queue[head]
        queue[head], queued[id] = nil, nil
        head = head + 1
        checked = checked + 1
        if hasInfo(id) then
            asked[id], tries[id], missing[id] = nil, nil, nil
        elseif not missing[id] then
            asked[id] = GetTime()
            tries[id] = (tries[id] or 0) + 1
            pcall(C_Item.RequestLoadItemDataByID or C_Item.GetItemInfo, id)
            sent = sent + 1
        end
    end
    if head <= tail then
        C_Timer.After(0.25, pump)
    else
        head, tail, pumping = 1, 0, false
    end
end

local function request(itemID, first)
    if not (C_Item and C_Item.GetItemInfo) then return end
    if type(itemID) ~= "number" or queued[itemID] or missing[itemID] then return end
    if (tries[itemID] or 0) >= 3 then return end
    local t = asked[itemID]
    if t and GetTime() - t < 2 then return end
    if hasInfo(itemID) then
        if t then asked[itemID], tries[itemID] = nil, nil end
        return
    end
    queued[itemID] = true
    if first then
        head = head - 1
        queue[head] = itemID
    else
        tail = tail + 1
        queue[tail] = itemID
    end
    if not pumping then
        pumping = true
        C_Timer.After(0, pump)
    end
end
FDJ.RequestItem = request
FDJ:On("PLAYER_REGEN_ENABLED", function()
    if paused then
        paused = false
        C_Timer.After(0, pump)
    end
end)

function FDJ.Prefetch(d, background)
    if not d then return end
    for _, boss in ipairs(d.lootRows or d.bosses) do
        for _, itemID in ipairs(boss.loot) do request(itemID, not background) end
    end
    for _, qid in ipairs(d.quests or {}) do
        local q = FDJ.QuestBook[qid]
        for _, itemID in ipairs(q and q.need or {}) do request(itemID) end
        for _, itemID in ipairs(q and q.gives or {}) do request(itemID) end
    end
end

local warmed = {}
local warmLater
local function warmDungeons()
    if not (C_Item and C_Item.GetItemInfo) then return end
    if InCombatLockdown() then warmLater = true return end
    warmLater = nil
    local d = FDJ.SuggestedDungeon()
    if d and not warmed[d] then
        warmed[d] = true
        FDJ.Prefetch(d, true)
    end
end
FDJ:On("PLAYER_REGEN_ENABLED", function()
    if warmLater then FDJ.Debounce("prefetch-dungeons", 1, warmDungeons) end
end)
FDJ:On("PLAYER_ENTERING_WORLD", function()
    FDJ.Debounce("prefetch-dungeons", 3, warmDungeons)
end)

do
    local unknown
    local watcher = CreateFrame("Frame")
    local function learn(unit)
        if not unknown or not UnitExists(unit) or UnitIsPlayer(unit) then return end
        local guid = UnitGUID(unit)
        if FDJ.Secret(guid) or not guid then return end
        local npc = tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
        local boss = npc and unknown[npc]
        if not boss then return end
        local level = UnitLevel(unit)
        if FDJ.Secret(level) or not level or level <= 0 then return end
        boss.lv = level
        FDJ.db.bossLv = FDJ.db.bossLv or {}
        FDJ.db.bossLv[npc] = level
        unknown[npc] = nil
        if not next(unknown) then watcher:UnregisterAllEvents() unknown = nil end
        FDJ:Emit("FDJ_KILLS")
    end
    watcher:SetScript("OnEvent", function(_, event)
        pcall(learn, event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover")
    end)
    FDJ:On("PLAYER_LOGIN", function()
        if not FDJ.db then return end
        local saved = FDJ.db.bossLv or {}
        for _, d in ipairs(FDJ.Dungeons or {}) do
            for _, boss in ipairs(d.bosses) do
                if boss.npc and not boss.lv then
                    if saved[boss.npc] then boss.lv = saved[boss.npc]
                    else unknown = unknown or {}; unknown[boss.npc] = boss end
                end
            end
        end
    end)
    FDJ:On("PLAYER_ENTERING_WORLD", function()
        if unknown and FDJ.InInstance() then
            watcher:RegisterEvent("PLAYER_TARGET_CHANGED")
            watcher:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
        else
            watcher:UnregisterAllEvents()
        end
    end)
end
