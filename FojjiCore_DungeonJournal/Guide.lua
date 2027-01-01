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

local function playerWorld()
    if not (C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition and C_Map.GetWorldPosFromMapPos) then return nil end
    local m = C_Map.GetBestMapForUnit("player")
    if FDJ.Secret(m) or not m then return nil end
    local p = C_Map.GetPlayerMapPosition(m, "player")
    if FDJ.Secret(p) or not p then return nil end
    local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, m, p)
    if not ok or FDJ.Secret(inst) or FDJ.Secret(pos) or not inst or not pos then return nil end
    local px, py = pos.x, pos.y
    if pos.GetXY then px, py = pos:GetXY() end
    if FDJ.Secret(px) or FDJ.Secret(py) or type(px) ~= "number" or type(py) ~= "number" then return nil end
    return { inst = inst, x = px, y = py }
end

Guide.HERE = { "HERE", "My location", nil }
function Guide.Start(g)
    FDJ.char.guideStart = FDJ.char.guideStart or {}
    local key = FDJ.char.guideStart[g.key]
    local at = (not key or key == "HERE") and playerWorld()
    if at then
        local st = Guide.HERE
        st[3] = FDJ.Faction() == "Horde" and "Horde" or "Alliance"
        return st, key == "HERE", at
    end
    if key and startByKey[key] then return startByKey[key], true end
    local race = UnitRace and select(2, UnitRace("player"))
    if race and startByKey[race] then return startByKey[race], false end
    return startByKey[FDJ.Faction() == "Horde" and "Orc" or "Human"], false
end

local function updateRoute(g)
    local id = FDJ.db.guideRoutes and FDJ.db.guideRoutes[g.key]
    if id and Routes.Get(id) then
        local route = Guide.Route(g)
        if Guide.IsShown(g) then FDJ.WorldLayer.ShowRoute(route, false) end
    end
end

function Guide.SetStart(g, key)
    FDJ.char.guideStart = FDJ.char.guideStart or {}
    FDJ.char.guideStart[g.key] = key
    Guide.Filter(g).nearest = true
    g.order = nil
    updateRoute(g)
    FDJ:Emit("FDJ_GUIDE")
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
    updateRoute(g)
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
    local st, _, at = Guide.Start(g)
    local side = FDJ.Faction() == "Horde" and "Horde" or "Alliance"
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
    if not at then at = worldAt(st[4], st[5], st[6]) end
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

local NONE = {}
local function mySide() return FDJ.Faction() == "Horde" and "Horde" or "Alliance" end
local function pick(v)
    if type(v) == "table" then return v[mySide()] end
    return v
end
Guide.Pick = pick

function Guide.List(g)
    return g.steps or g.sides and g.sides[mySide()] or NONE
end

function Guide.Title(step)
    local q = not step.named and pick(step.q)
    local title = q and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(q)
    if not title and step.item and not q and not step.quest then title = C_Item.GetItemNameByID and C_Item.GetItemNameByID(step.item) end
    if type(title) == "string" and not FDJ.Secret(title) and title ~= "" then return title end
    if q then FDJ.Quests.Ask(q) end
    return Addon.Tr(pick(step.t) or step.title or "")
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
    for i, step in ipairs(Guide.List(g)) do list[i] = { index = i, step = step } end
    return list
end

function Guide.Library(g) return pick(g.library) end
function Guide.Done(g)
    if g.chain then return Guide.Track(g) end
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
    local done, n, total = Guide.Done(g), 0, 0
    for i, step in ipairs(Guide.List(g)) do
        if not step.optional then
            total = total + 1
            if done[i] then n = n + 1 end
        end
    end
    return n, total
end

function Guide.Next(g)
    local done = Guide.Done(g)
    for n, entry in ipairs(Guide.Steps(g)) do
        if not done[entry.index] and not entry.step.optional then return entry, n end
    end
    return nil
end

local function spotOf(step)
    local x, y = pick(step.x), pick(step.y)
    local m = pick(step.m) or step.zone and FDJ.ZoneMap(pick(step.zone))
    if not (m and x and y) then return nil end
    return m, x / 100, y / 100
end
Guide.Spot = spotOf

function Guide.Route(g)
    FDJ.db.guideRoutes = FDJ.db.guideRoutes or {}
    local route = Routes.Get(FDJ.db.guideRoutes[g.key])
    if not route then
        route = Routes.Create("world", nil, L.GUIDE_ROUTE:format(Addon.Tr(g.name)))
        FDJ.db.guideRoutes[g.key] = route.id
    end
    route.points = {}
    local done, stops = Guide.Done(g), {}
    for n, entry in ipairs(Guide.Steps(g)) do
        local m, x, y = spotOf(entry.step)
        local stop = entry.step.stop
        if m and not done[entry.index] and not stops[stop] then
            if stop then stops[stop] = true end
            route.points[#route.points + 1] = { m = m, x = x, y = y, label = n .. ". " .. Guide.Title(entry.step) }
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
    if g.chain then Guide.shown[g.key] = g end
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
    if g.chain then Guide.Mark(g, index, on) else Guide.Done(g)[index] = on and true or nil end
    updateRoute(g)
    FDJ:Emit("FDJ_GUIDE")
end

local function pinnedAt(step)
    local m, x, y = spotOf(step)
    local pm, px, py = Pins.Native()
    return m and x and pm == m and math.abs(px - x) < 0.0005 and math.abs(py - y) < 0.0005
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
function Guide.Status(g, i)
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

local function known(id) return id and (completed(id) and "done" or FDJ.Quests.InLog(id) and "log") or nil end
local function questState(step)
    local state = known(pick(step.q) or step.quest and questIds()[norm(step.quest)])
    for _, id in ipairs(step.alt or NONE) do
        if state ~= "done" then state = known(id) or state end
    end
    return state
end
local function itemCount(id) return C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true) or 0 end
Guide.ItemCount = itemCount
local function gathered(step)
    for _, n in ipairs(step.need or NONE) do if itemCount(n[1]) < (n[2] or 1) then return false end end
    return step.need ~= nil
end
local function stepId(step) return pick(step.q) or pick(step.t) end
local function marksOf(g)
    FDJ.char.guideMarks = FDJ.char.guideMarks or {}
    FDJ.char.guideMarks[g.key] = FDJ.char.guideMarks[g.key] or {}
    return FDJ.char.guideMarks[g.key]
end

function Guide.Has(g)
    if g.item and itemCount(g.item) > 0 then return true end
    for _, id in ipairs(g.have or NONE) do if completed(id) or g.early and FDJ.Quests.InLog(id) then return true end end
    return false
end

function Guide.Track(g)
    local list, marks, done, active, auto = Guide.List(g), marksOf(g), {}, {}, {}
    local whole = Guide.Has(g)
    for i, step in ipairs(list) do
        local state, id = questState(step), stepId(step)
        if state then
            for k = i - 1, 1, -1 do if not (list[k].optional or step.par and list[k].par == step.par) then done[k], auto[k] = true, true end end
        end
        if whole and not step.optional or state == "done" or step.item and itemCount(step.item) > 0 or step.collect and gathered(step) then
            done[i], auto[i] = true, true
            if not whole and state ~= "done" and step.item ~= g.item then marks[id] = true end
        elseif marks[id] then done[i] = true
        elseif state == "log" then active[i] = true end
    end
    return done, active, auto
end

function Guide.Mark(g, index, on)
    local step = Guide.List(g)[index]
    if step then marksOf(g)[stepId(step)] = on and true or nil end
end

function Guide.CheckQuests()
    local log, ids = nil, questIds()
    for _, g in ipairs(FDJ.Guides or {}) do
        if g.chain then
            for _, step in ipairs(Guide.List(g)) do
                local key = step.quest and not step.q and norm(step.quest)
                if key and not ids[key] then
                    log = log or logTitles()
                    if type(log[key]) == "number" then ids[key] = log[key] end
                end
            end
        end
    end
    for _, g in pairs(Guide.shown) do if Guide.IsShown(g) then FDJ.WorldLayer.ShowRoute(Guide.Route(g), false) end end
    FDJ:Emit("FDJ_GUIDE")
end
-- guide steps only change when a quest is picked up, dropped or handed in, not on objective progress
Guide.shown = {}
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
            if g.chain then
                for _, step in ipairs(Guide.List(g)) do
                    if step.quest and norm(step.quest) == norm(qtitle) then questIds()[norm(step.quest)] = questID end
                end
            end
        end
        questsChanged()
    end
end)

local ROW_H, HEAD_PAD, GUTTER, TILE, GAP, TEXT_X = 44, 12, 18, 26, 6, 46
Guide.GUTTER = GUTTER
local function placeLine(at, text, dim)
    local x, y = pick(at.x), pick(at.y)
    local zone = at.zone and Addon.Tr(pick(at.zone)) or at.m and FDJ.MapName(pick(at.m)) or nil
    local line = zone and FDJ.Paint(dim and "dim" or "accent", zone) or ""
    if x and y then line = line .. FDJ.Paint(dim and "dim" or "muted", ("  %.1f, %.1f"):format(x, y)) end
    if not text or text == "" then return line end
    return (line ~= "" and line .. "   " or "") .. FDJ.Paint(dim and "dim" or "text", text)
end
Guide.PlaceLine = placeLine

function Guide.MakeHead(view)
    local top = CreateFrame("Frame", nil, view)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT", -GUTTER, 0)
    top:SetHeight(110)
    local fill = Kit.Fill(top, C.panel, 0.9)
    if Addon.Skin and Addon.Skin.Group(top) then fill:Hide() end
    return top
end

function Guide.MakeRow(parent, kind)
    local row = CreateFrame(kind or "Frame", nil, parent)
    row.bg = Kit.Fill(row, C.white, 0)
    row.edge = row:CreateTexture(nil, "ARTWORK")
    row.edge:SetPoint("TOPLEFT")
    row.edge:SetPoint("BOTTOMLEFT")
    row.edge:SetWidth(2)
    row.rule = Kit.Line(row, "BOTTOM", C.borderDim, 0.5)
    row.picture = row:CreateTexture(nil, "ARTWORK")
    row.picture:SetSize(24, 24)
    row.picture:SetPoint("TOPLEFT", 11, -10)
    row.picture:SetTexture(FDJ.Glyph("ui-dot"))
    row.number = Kit.Text(row, 11, C.muted, "CENTER")
    row.number:SetPoint("CENTER", row.picture)
    row.shade = select(4, row.number:GetShadowColor()) or 0
    row.tick = Kit.Glyph(row, "fc:icon-check", 14, C.white, "OVERLAY")
    row.tick:SetPoint("CENTER", row.picture)
    return row
end
function Guide.PaintRow(row, label, finished, isNext, even)
    row.number:SetText(finished and "" or label or "")
    row.number:SetTone(isNext and C.shadow or C.white)
    row.number:SetShadowColor(0, 0, 0, isNext and not row.overPicture and 0 or row.shade)
    row.tick:SetShown(finished and true or false)
    row.tick:SetAlpha(1)
    row.picture:SetVertexColor(RGB(finished and C.good or isNext and C.accent or C.edge, finished and not row.overPicture and 0.14 or 1))
    row.tick:SetVertexColor(RGB(finished and not row.overPicture and C.good or C.white))
    row.edge:SetColorTexture(RGB(C.accent, isNext and 1 or 0))
    row.bg:SetColorTexture(1, 1, 1, isNext and 0.05 or even and 0.018 or 0)
end
function Guide.Tickable(row, toggle)
    local hit = CreateFrame("Button", nil, row)
    hit:SetPoint("TOPLEFT", row.picture, -4, 4)
    hit:SetPoint("BOTTOMRIGHT", row.picture, 4, -4)
    hit:SetScript("OnEnter", function()
        if row.finished then return end
        row.number:SetAlpha(row.overPicture and 1 or 0)
        row.tick:SetAlpha(0.6)
        row.tick:Show()
    end)
    hit:SetScript("OnLeave", function()
        row.number:SetAlpha(1)
        row.tick:SetAlpha(1)
        row.tick:SetShown(row.finished and true or false)
    end)
    hit:SetScript("OnClick", function() if row.index then toggle(row) end end)
    row.hit = hit
end

local Draw, P = {}, nil
Guide.Draw = Draw

local function pool(make, reset)
    local p = { used = 0, list = {} }
    function p:Get(parent)
        self.used = self.used + 1
        local f = self.list[self.used]
        if not f then
            f = make(parent)
            self.list[self.used] = f
        end
        f:SetParent(parent)
        f:ClearAllPoints()
        f:SetAlpha(1)
        f:Show()
        if reset then reset(f) end
        return f
    end
    function p:Reset()
        for _, f in ipairs(self.list) do f:Hide() end
        self.used = 0
    end
    return p
end

local function makeBox(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.track = f:CreateTexture(nil, "ARTWORK")
    f.track:SetPoint("BOTTOMLEFT", 1, 1)
    f.track:SetPoint("BOTTOMRIGHT", -1, 1)
    Addon.UIKit.PixelLine(f.track, false)
    f.fill = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.fill:SetPoint("BOTTOMLEFT", 1, 1)
    Addon.UIKit.PixelLine(f.fill, false)
    return f
end
local function resetBox(f)
    f.track:Hide()
    f.fill:Hide()
    f.meter = nil
end
local function makeSpot(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(50, 24)
    f.way = Kit.WaypointButton(f, 24, function() return f.m, f.x, f.y, f.label end)
    f.way:SetPoint("LEFT")
    f.pin = Kit.MapPinButton(f, 24, function() return f.m, f.x, f.y, f.label end)
    f.pin:SetPoint("LEFT", f.way, "RIGHT", 2, 0)
    return f
end

local POOLS = { "boxes", "rows", "texts", "tiles", "hairs", "arrows", "marks", "spots" }
function Draw.New(view, dressRow)
    local c = { ruler = Kit.Text(view, "small", C.text) }
    c.ruler:Hide()
    c.boxes = pool(makeBox, resetBox)
    c.rows = pool(function(parent)
        local row = Guide.MakeRow(parent)
        if dressRow then dressRow(row) end
        return row
    end)
    c.texts = pool(function(parent)
        local fs = Kit.Text(parent, "small", C.text)
        fs:SetWordWrap(true)
        fs:SetNonSpaceWrap(true)
        return fs
    end)
    c.tiles = pool(function(parent)
        local t = Kit.ItemIcon(parent, TILE)
        t:HookScript("OnClick", function(self, button)
            if self.jump and button == "LeftButton" and not IsModifiedClick() then self.jump() end
        end)
        return t
    end, function(t)
        t.icon:SetDesaturated(false)
        t.icon:SetAlpha(1)
        t.jump = nil
    end)
    c.hairs = pool(function(parent)
        local t = parent:CreateTexture(nil, "ARTWORK")
        t:SetHeight(1)
        Addon.UIKit.PixelLine(t, false)
        return t
    end)
    c.arrows = pool(function(parent) return Kit.Glyph(parent, "fc:icon-chevron-right", 12, C.dim) end)
    c.marks = pool(function(parent) return Kit.Glyph(parent, "fc:icon-check", 14, C.good, "OVERLAY") end)
    c.spots = pool(makeSpot)
    return c
end
function Draw.Begin(c)
    P = c
    for _, key in ipairs(POOLS) do c[key]:Reset() end
end

function Draw.SetText(fs, s, width)
    fs:SetWidth(math.max(20, width))
    fs:SetText(s or "")
    return math.ceil(fs:GetStringHeight())
end
function Draw.Natural(fs)
    local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
    return math.ceil(w or 0) + 2
end
function Draw.Measure(s, size)
    Kit.SetFont(P.ruler, size or "tiny")
    P.ruler:SetText(s or "")
    return Draw.Natural(P.ruler)
end
function Draw.Put(parent, x, y, w, s, size, color, justify)
    local fs = P.texts:Get(parent)
    Kit.SetFont(fs, size or "small")
    fs:SetTone(color or C.text)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetPoint("TOPLEFT", x, -y)
    return Draw.SetText(fs, s, w), fs
end
local put, measure = Draw.Put, Draw.Measure
function Draw.Caption(parent, x, y, w, s) return put(parent, x, y, w, Addon.Tr(s):upper(), "tiny", C.muted) + 5 end
function Draw.Hair(parent, x, y, w)
    local t = P.hairs:Get(parent)
    t:SetColorTexture(RGB(C.borderDim, 0.8))
    t:SetPoint("TOPLEFT", x, -y)
    t:SetWidth(w)
end
function Draw.Titled(parent, x, y, w, title, tone, flag, flagTone)
    local h, fs = put(parent, x, y, w, title, "normal", tone or C.white)
    if flag then
        local used, need = Draw.Natural(fs), measure(flag, "tiny")
        if used + 10 + need <= w then put(parent, x + used + 8, y + 2, need + 2, flag, "tiny", flagTone or C.amber)
        else h = h + 3 + put(parent, x, y + h + 3, w, flag, "tiny", flagTone or C.amber) end
    end
    return h
end
function Draw.Tile(parent, x, y, id, size, grey, ticked)
    local t = P.tiles:Get(parent)
    t:SetSize(size or TILE, size or TILE)
    t:SetItem(id)
    t:SetPoint("TOPLEFT", x, -y)
    if grey then
        t.icon:SetDesaturated(true)
        t.icon:SetAlpha(0.45)
        Kit.EdgeColor(t, C.borderDim)
    end
    if ticked then P.marks:Get(t):SetPoint("BOTTOMRIGHT", 4, -4) end
    return t
end
function Draw.Box(parent, x, y, w, tone, alpha)
    local f = P.boxes:Get(parent)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetWidth(w)
    f.bg:SetColorTexture(RGB(tone or C.white, alpha or 0))
    return f
end
function Draw.SpotAt(f, name, y, m, x, sy, dim)
    if not (m and x and sy) then return false end
    local sp = P.spots:Get(f)
    if dim then sp:SetAlpha(0.45) end
    sp.m, sp.x, sp.y, sp.label = m, x, sy, name
    sp:SetPoint("TOPRIGHT", -8, -y)
    return true
end

local function chip(parent, x, y, w, spec)
    local b = Draw.Box(parent, x, y, w, spec.mine and C.accent, spec.mine and 0.07)
    local icon = spec.id or spec.icon
    if icon then
        local t = Draw.Tile(b, 0, 5, spec.id, TILE, spec.grey)
        if spec.icon then t.icon:SetTexture(spec.icon) end
    end
    local tx = icon and TILE + 8 or 0
    local tw, side, lines, sw = w - tx - 9, {}, {}, 0
    if spec.tag then side[1] = spec.tag end
    if spec.state then side[#side + 1] = spec.state end
    for _, note in ipairs(side) do sw = math.max(sw, measure(note[1], "tiny")) end
    if sw > 0 and tw - sw - 10 < math.min(90, measure(spec.name, spec.size or "small")) then side, lines, sw = {}, side, 0 end
    for _, ln in ipairs(spec.lines or {}) do lines[#lines + 1] = ln end
    local nameW = tw - (sw > 0 and sw + 10 or 0)
    local ty = (#lines == 0 and #side < 2) and 11 or 5
    for i, note in ipairs(side) do put(b, w - 9 - sw, ty + (i - 1) * 14 + 1, sw, note[1], "tiny", note[2], "RIGHT") end
    ty = ty + put(b, tx, ty, nameW, spec.name, spec.size or "small", spec.grey and C.muted or spec.tone or C.white) + 3
    for _, ln in ipairs(lines) do ty = ty + put(b, tx, ty, nameW, ln[1], "tiny", spec.grey and C.dim or ln[2] or C.muted) + 2 end
    b.meter, b.met = spec.frac, spec.met
    if spec.dim then b:SetAlpha(0.5) end
    return b, math.max(TILE + 10, ty + 4) + (spec.frac and 1 or 0)
end
local function seal(f, h, w)
    f:SetHeight(h)
    if not f.meter then return end
    f.track:SetColorTexture(1, 1, 1, 0.07)
    f.track:Show()
    local fw = math.floor((w - 2) * math.max(0, math.min(1, f.meter)) + 0.5)
    if fw > 0 then
        f.fill:SetColorTexture(RGB(f.met and C.good or C.accent))
        f.fill:SetWidth(fw)
        f.fill:Show()
    end
end
function Draw.Grid(parent, x, y, inner, specs, minW, maxCols)
    local n = #specs
    if n == 0 then return 0 end
    local fit = math.max(1, math.min(maxCols or 3, math.floor((inner + GAP) / (minW + GAP))))
    local rows = math.ceil(n / fit)
    local cols = math.max(math.ceil(n / rows), math.min(2, fit))
    local w = (inner - GAP * (cols - 1)) / cols
    local total, rowH, row = 0, 0, {}
    for i, spec in ipairs(specs) do
        local col = (i - 1) % cols
        local b, h = chip(parent, x + col * (w + GAP), y + total, w, spec)
        row[#row + 1] = b
        rowH = math.max(rowH, h)
        if col == cols - 1 or i == n then
            for _, rb in ipairs(row) do seal(rb, rowH, w) end
            total = total + rowH + GAP
            rowH, row = 0, {}
        end
    end
    return total - GAP
end

function Draw.MakeBar(parent, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(h)
    f.track = f:CreateTexture(nil, "BACKGROUND")
    f.track:SetAllPoints()
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT")
    f.fill:SetPoint("BOTTOMLEFT")
    return f
end
function Draw.SetBar(f, w, frac, color)
    f:SetWidth(w)
    f.track:SetColorTexture(1, 1, 1, 0.08)
    frac = math.max(0, math.min(1, frac or 0))
    local fw = frac > 0 and math.max(2, math.floor(w * frac + 0.5)) or 0
    f.fill:SetShown(fw > 0)
    if fw > 0 then
        f.fill:SetColorTexture(RGB(color or C.accent))
        f.fill:SetWidth(fw)
    end
end

function Draw.NavDivider(nav)
    local line = nav:GetParent():CreateTexture(nil, "BORDER")
    line:SetPoint("TOP", nav, "TOPRIGHT", 1, 0)
    line:SetPoint("BOTTOM", nav, "BOTTOMRIGHT", 1, 0)
    Addon.UIKit.PixelLine(line, true)
    Kit.Paint(line, C.border, 0.7)
end

function Draw.NavRow(parent, onPick, glyph)
    local b = CreateFrame("Button", nil, parent)
    b.bg = Kit.Fill(b, C.white, 0)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetPoint("TOPLEFT")
    b.bar:SetPoint("BOTTOMLEFT")
    Addon.UIKit.PixelLine(b.bar, true, 2)
    b.label = Kit.Text(b, "small", C.text)
    b.label:SetWordWrap(true)
    b.label:SetNonSpaceWrap(true)
    b.label:SetPoint("LEFT", 42, 0)
    b.count = Kit.Text(b, "tiny", C.muted, "RIGHT")
    b.count:SetPoint("RIGHT", -10, 0)
    b.number = Kit.Text(b, "tiny", C.muted, "CENTER")
    b.number:SetPoint("CENTER", b, "LEFT", 24, 0)
    b.glyph = Kit.Glyph(b, glyph or "fc:icon-check", 14, glyph and C.muted or C.good)
    b.glyph:SetPoint("CENTER", b, "LEFT", 24, 0)
    b.face = b:CreateTexture(nil, "ARTWORK")
    b.face:SetSize(22, 22)
    b.face:SetPoint("CENTER", b, "LEFT", 21, 0)
    Addon.UIKit.Crop(b.face)
    b.tick = Kit.Glyph(b, "fc:icon-check", 14, C.good, "OVERLAY")
    b.tick:SetPoint("RIGHT", -9, 0)
    b.meter = Draw.MakeBar(b, 2)
    b.meter:SetPoint("BOTTOMLEFT")
    b:SetScript("OnClick", onPick)
    function b:Paint()
        Kit.Paint(self.bg, self.active and C.accent or C.white, self.active and 0.14 or self.hover and 0.055 or 0)
        self.bar:SetColorTexture(RGB(C.accent, self.active and 1 or 0))
        self.label:SetTone((self.active or self.hover) and C.white or C.text)
    end
    b:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = nil self:Paint() end)
    return b
end
function Draw.LayNavRow(b, y, w, spec)
    b.active = spec.active
    b.number:SetText(spec.number or "")
    b.number:SetTone(spec.numberTone or C.muted)
    b.glyph:SetShown(spec.glyph and true or false)
    b.face:SetShown(spec.face ~= nil)
    if spec.face then b.face:SetTexture(spec.face) end
    b.tick:SetShown(spec.ticked and true or false)
    b.count:SetText(spec.count or "")
    b.count:SetTone(spec.countTone or C.muted)
    b.meter:SetShown(spec.frac ~= nil)
    if spec.frac then Draw.SetBar(b.meter, w, spec.frac) end
    local side = spec.ticked and 28 or spec.count and spec.count ~= "" and Draw.Natural(b.count) + 18 or 10
    local h = math.max(36, Draw.SetText(b.label, spec.label, w - 42 - side) + 14)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 0, -y)
    b:SetSize(w, h)
    b:Paint()
    return h
end

local BOOKS = { "01", "02", "03", "04", "05", "06", "07", "08", "09", "10", "11" }
local function bookRow(parent, g, choose)
    local row = Guide.MakeRow(parent)
    row.overPicture = true
    row.picture:SetSize(22, 22)
    row.picture:SetPoint("TOPLEFT", 30, -10)
    row.number:ClearAllPoints()
    row.number:SetPoint("CENTER", row, "TOPLEFT", 15, -21)

    row.pin = CreateFrame("Button", nil, row)
    row.pin:SetSize(24, 24)
    row.pin:SetPoint("RIGHT", -26, 0)
    row.pin.hl = Kit.Fill(row.pin, C.buttonHover, 0, "BACKGROUND", 2)
    row.pin.icon = Kit.PinIcon(row.pin, 17)
    row.pin.icon:SetPoint("CENTER")
    row.pin:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(RGB(C.buttonHover, 1))
        Kit.CancelHover(self, true)
        Kit.Tip(self, pinnedAt(row.step) and L.PINNED or L.PIN_ON_MAP)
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
    row.way = Kit.WaypointButton(row, 24, function()
        local m, x, y = spotOf(row.step)
        return m, x, y, row.step and row.step.title
    end)
    row.way:SetPoint("RIGHT", row.pin, "LEFT", -2, 0)
    row.share = Kit.IconButton(row, "fc:icon-gossip", 24, L.SHARE_PIN, function() Pins.Share(nil, IsShiftKeyDown()) end)
    row.share.tipBody = L.SHARE_PIN_TIP
    row.share:SetPoint("RIGHT", row.way, "LEFT", -2, 0)
    row.status = Kit.Text(row, 11, C.muted, "RIGHT")
    local function toggle() Guide.SetDone(g, row.index, not Guide.Done(g)[row.index]) end
    Guide.Tickable(row, toggle)
    row:EnableMouse(true)
    row:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" and self.index then toggle()
        elseif button == "LeftButton" and self.index then choose(self) end
    end)
    row.title = Kit.Text(row, 12, C.white)
    row.title:SetWordWrap(true)
    row.title:SetNonSpaceWrap(true)
    row.title:SetSpacing(2)
    row.flag = Kit.Text(row, 11, C.accent)
    row.place = Kit.Text(row, 11, C.muted, "RIGHT")
    row.place:SetWordWrap(true)
    row.coords = Kit.Text(row, 10, C.dim, "RIGHT")
    row.text = Kit.Text(row, 12, C.text)
    row.text:SetWordWrap(true)
    row.text:SetJustifyV("TOP")
    row.arrow = Kit.Glyph(row, "fc:icon-chevron-right", 12, C.muted)
    row.arrow:SetPoint("RIGHT", -8, 0)
    row.hl = Kit.Fill(row, C.white, 0.04, "BACKGROUND", 2)
    row.hl:Hide()
    row:SetScript("OnEnter", function(self) self.hl:Show() end)
    row:SetScript("OnLeave", function(self) self.hl:Hide() end)
    row:SetScript("OnHide", function(self) self.hl:Hide() end)
    return row
end

local function tierHead(parent, g, tiles)
    local cells, head = {}, {}
    for i, tier in ipairs(g.tiers) do
        local t = CreateFrame("Frame", nil, parent)
        Kit.Fill(t, C.white, 0.025)
        t.line = Kit.Line(t, "LEFT", C.borderDim, 1, 0, 2)
        local last
        for j = #tier.items, 1, -1 do
            local itemID = tier.items[j]
            local b = Kit.ItemIcon(t, 26)
            if last then b:SetPoint("RIGHT", last, "LEFT", -4, 0) else b:SetPoint("RIGHT", -10, 0) end
            if C_Item.GetItemInfo(itemID) == nil then C_Item.RequestLoadItemDataByID(itemID) end
            b:SetItem(itemID)
            tiles[#tiles + 1] = b
            last = b
        end
        t.count = Kit.Text(t, 12, C.text)
        t.count:SetWordWrap(true)
        t.count:SetPoint("TOPLEFT", 10, -8)
        t.level = Kit.Text(t, 11, C.muted)
        t.level:SetWordWrap(true)
        t.level:SetPoint("TOPLEFT", t.count, "BOTTOMLEFT", 0, -4)
        t.tier = tier
        cells[i] = t
    end
    function head.Paint()
        local hand, found = handed(g), 0
        for i in ipairs(g.steps) do if hand[i] then found = found + 1 end end
        for _, t in ipairs(cells) do
            local tier = t.tier
            local turned = completed(tier.quest)
            local active = not turned and found >= tier.books
            t.count:SetText(Addon.Tr("%d books"):format(tier.books))
            t.count:SetTone(turned and C.good or active and C.accent or C.text)
            t.level:SetText(turned and Addon.Tr("Done") or L.LEVEL .. " " .. tier.level .. "+ · " .. math.min(found, tier.books) .. "/" .. tier.books)
            Kit.Paint(t.line, turned and C.good or active and C.accent or C.borderDim)
        end
    end
    function head.Lay(width, y)
        for _, t in ipairs(cells) do
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", 0, -y)
            local room = width - 25 - #t.tier.items * 30
            t.count:SetWidth(room)
            t.level:SetWidth(room)
            local h = math.max(48, 20 + math.ceil(t.count:GetStringHeight() + t.level:GetStringHeight()))
            t:SetSize(width, h)
            y = y + h + 4
        end
        return y
    end
    return head
end

local CONTINENTS = { { "all", "All continents" }, { "ek", "Eastern Kingdoms" }, { "kal", "Kalimdor" } }
local SIDES = { { "all", "All zones" }, { "Alliance", "Alliance zones" }, { "Horde", "Horde zones" }, { "Contested", "Contested zones" } }
local function routeBar(top, g)
    local K = Addon.UIKit
    local bar = CreateFrame("Frame", nil, top)
    local start = K.Dropdown(bar, 200, function(self)
        local current = Guide.Start(g)
        local items = { { text = "My location", selected = current == Guide.HERE, onClick = function() Guide.SetStart(g, "HERE") end } }
        local seen = {}
        for _, st in ipairs(Guide.STARTS) do
            local zone, key = st[4], st[1]
            if not seen[zone] then
                items[#items + 1] = { text = Addon.Tr(zone), selected = current[4] == zone, onClick = function() Guide.SetStart(g, key) end }
                seen[zone] = true
            end
        end
        K.openMenu(self, items)
    end)
    start:SetHeight(26)
    local function toggle(label, key)
        local b = Kit.Check(bar, label, function() return Guide.Filter(g)[key] end, function(on) Guide.SetFilter(g, key, on) end)
        b:SetHeight(26)
        return b
    end
    local byLevel, nearest = toggle("By level", "byLevel"), toggle("Nearest", "nearest")
    local level = K.Stepper(bar, 1, 60, 1, function(v) Guide.SetFilter(g, "level", v) end, "")
    level.format = function(v) return "Lvl " .. v end
    level:SetWidth(100)
    level:EnableMouse(true)
    level:SetScript("OnMouseUp", function(_, b) if b == "RightButton" then Guide.SetFilter(g, "level", nil) end end)
    local function pickFrom(list, key)
        local d = K.Dropdown(bar, 130, function(self)
            local items = {}
            for _, it in ipairs(list) do
                local icon = key == "side" and (it[1] == "Alliance" or it[1] == "Horde") and Guide.FactionIcon(it[1]) .. " " or ""
                items[#items + 1] = { text = icon .. it[2], selected = Guide.Filter(g)[key] == it[1], onClick = function() Guide.SetFilter(g, key, it[1]) end }
            end
            K.openMenu(self, items)
        end)
        d:SetHeight(26)
        function d:Paint()
            for _, it in ipairs(list) do if it[1] == Guide.Filter(g)[key] then self:SetText(it[2]) end end
        end
        return d
    end
    local cont, side = pickFrom(CONTINENTS, "cont"), pickFrom(SIDES, "side")
    Kit.Section(bar, "Start from"):SetPoint("TOPLEFT")
    function bar.Paint()
        cont:Paint()
        side:Paint()
        level:SetValue(Guide.Level(g))
        level:SetAlpha(Guide.Filter(g).byLevel and 1 or 0.45)
        byLevel:Sync()
        nearest:Sync()
    end
    function bar.Lay(width)
        local st = Guide.Start(g)
        start:SetWidth(width)
        start:SetText(Addon.Tr(st == Guide.HERE and "My location" or st[4]))
        start:SetPoint("TOPLEFT", 0, -22)
        byLevel:SetPoint("TOPLEFT", 0, -54)
        local split = byLevel:GetWidth() + level:GetWidth() + 6 > width
        level:SetPoint("TOPRIGHT", 0, split and -84 or -54)
        local y = split and 114 or 84
        nearest:SetPoint("TOPLEFT", 0, -y)
        cont:SetPoint("TOPLEFT", 0, -y - 34)
        side:SetPoint("TOPLEFT", 0, -y - 66)
        cont:SetWidth(width)
        side:SetWidth(width)
        bar:SetHeight(y + 92)
        return y + 92
    end
    return bar
end


function Addon.CreateGuidePage(page, g)
    if not g then return end
    FDJ.SyncTheme()
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", 0, -54)
    view:SetPoint("BOTTOMRIGHT", 0, 0)

    local rail = Kit.Scroller(view)
    rail:SetPoint("TOPLEFT")
    rail:SetPoint("BOTTOMLEFT")
    Draw.NavDivider(rail)
    local side = rail.content
    local tiles = {}
    local head = tierHead(side, g, tiles)
    local top = CreateFrame("Frame", nil, view)
    top:SetPoint("TOPLEFT", rail, "TOPRIGHT", 8, 0)
    top:SetPoint("TOPRIGHT", -GUTTER, 0)
    top:SetHeight(44)
    Kit.Fill(top, C.panel, 0.85)
    FDJ:On("GET_ITEM_INFO_RECEIVED", function(_, ok)
        if ok == false or not view:IsVisible() then return end
        FDJ.Debounce("guidetiles", 0.2, function()
            if not view:IsVisible() then return end
            for _, b in ipairs(tiles) do if b.itemID then b:SetItem(b.itemID) end end
            head.Paint()
        end)
    end)
    local bar = routeBar(side, g)
    bar:SetPoint("TOPLEFT")
    local acts = CreateFrame("Frame", nil, side)
    local rewards = Kit.Section(side, "Rewards")
    Kit.Section(acts, "Library"):SetPoint("TOPLEFT", 0, -5)
    local show = Kit.Button(top, L.GUIDE_SHOW_ROUTE, nil, 26, function()
        if Guide.IsShown(g) then Guide.Hide(g) else Guide.Show(g) end
    end, nil, "ui-route")
    show:SetPoint("RIGHT", -10, 0)
    local lib = Guide.Library(g)
    local selected, hideDone, refresh, lastNext
    local hide = Kit.Check(top, "Hide done", function() return hideDone end, function(on) hideDone = on refresh() end)
    hide:SetPoint("RIGHT", show, "LEFT", -14, 0)
    local function libSpot()
        local m, x, y = spotOf(lib)
        return m, x, y, lib.npc
    end
    local way = Kit.WaypointButton(acts, 24, libSpot)
    local pin = Kit.MapPinButton(acts, 24, libSpot)
    pin:SetPoint("TOPRIGHT")
    way:SetPoint("RIGHT", pin, "LEFT", -2, 0)
    local place = Kit.Text(acts, 11, C.text)
    place:SetPoint("TOPLEFT", 0, -28)
    place:SetWordWrap(true)
    local progress = Kit.Text(top, 13, C.white)
    progress:SetPoint("LEFT", 12, 0)
    progress:SetWordWrap(true)
    local track = Draw.MakeBar(top, 2)
    track:SetPoint("BOTTOMLEFT")
    local scroll = Kit.Scroller(view)
    scroll:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -6)
    scroll:SetPoint("BOTTOMRIGHT")
    if Addon.Skin then Addon.Skin.Inset(scroll) end
    local empty = Kit.Text(scroll.content, "normal", C.muted, "CENTER")
    empty:SetPoint("TOP", 0, -32)
    local function choose(row)
        selected = not row.expanded and row.index or false
        refresh()
        if selected then
            local offset = scroll:GetVerticalScroll()
            local clipped = scroll:GetBottom() - row:GetBottom()
            if clipped > 0 then scroll:To(offset + math.min(clipped, scroll:GetTop() - row:GetTop()))
            elseif row:GetTop() > scroll:GetTop() then scroll:To(offset + scroll:GetTop() - row:GetTop()) end
        end
    end
    local rows = {}

    local function layHead(hasNext)
        local width = math.floor(math.max(222, math.min(258, (view:GetWidth() or 900) * 0.27)))
        rail:SetWidth(width + 10)
        side:SetWidth(width)
        bar:SetWidth(width)
        bar.Paint()
        local y = bar.Lay(width) + 16
        acts:SetPoint("TOPLEFT", 0, -y)
        place:SetWidth(width)
        place:SetText(placeLine(lib) .. "\n" .. lib.npc .. ", " .. Addon.Tr(lib.where))
        local h = 28 + math.ceil(place:GetStringHeight())
        acts:SetSize(width, h)
        rewards:SetPoint("TOPLEFT", 0, -y - h - 18)
        rail:SetContentHeight(head.Lay(width, y + h + 42))
        local shown = Guide.IsShown(g)
        show:SetLabel(shown and L.GUIDE_HIDE_ROUTE or L.GUIDE_SHOW_ROUTE)
        show:SetActive(shown)
        show:SetEnabled(shown or hasNext)
        local room = top:GetWidth() - hide:GetWidth() - show:GetWidth() - 50
        hide:ClearAllPoints()
        local narrow = room < 124
        if narrow then
            hide:SetPoint("BOTTOMRIGHT", show, "TOPRIGHT", 0, 4)
            show:SetPoint("RIGHT", -10, -13)
            room = top:GetWidth() - math.max(show:GetWidth(), hide:GetWidth()) - 34
        else
            show:SetPoint("RIGHT", -10, 0)
            hide:SetPoint("RIGHT", show, "LEFT", -14, 0)
        end
        progress:SetWidth(math.max(80, room))
        top:SetHeight(math.max(narrow and 72 or 44, math.ceil(progress:GetStringHeight()) + 18))
    end
    local function dress(row, entry, idx, done, isNext, width)
        local step, finished = entry.step, done[entry.index] and true or false
        row.step, row.index, row.finished = step, entry.index, finished
        Guide.PaintRow(row, idx, finished, isNext, idx % 2 == 0)
        row.picture:SetTexture("Interface\\Icons\\INV_Misc_Book_" .. BOOKS[(entry.index - 1) % #BOOKS + 1])
        Addon.UIKit.Crop(row.picture)
        row.picture:SetDesaturated(finished)
        row.picture:SetAlpha(finished and 0.4 or 1)
        row.picture:SetVertexColor(1, 1, 1)
        row.number:SetText(idx)
        row.number:SetTone(isNext and C.accent or finished and C.dim or C.muted)
        row.title:SetTone(finished and C.muted or C.white)
        local pinned = pinnedAt(step)
        row.pin.icon:SetDesaturated(not pinned)
        row.pin.icon:SetAlpha(pinned and 1 or 0.6)
        Kit.ShowCancel(row.pin, pinned)
        row.share:SetShown(pinned and true or false)
        local st = Guide.Status(g, entry.index)
        local note = st == "handed" and FDJ.Paint("good", "Handed in") or st == "bags" and FDJ.Paint("accent", "In your bags") or finished and FDJ.Paint("good", "Found") or nil
        row.flag:SetText(not note and (pinned and L.GUIDE_PINNED or isNext and L.GUIDE_NEXT) or "")
        row.status:SetText(note or "")
        row.expanded = selected == entry.index or (selected == nil and isNext)
        Kit.SetGlyph(row.arrow, row.expanded and "fc:icon-chevron-down" or "fc:icon-chevron-right")
        local right = width - (pinned and 112 or 86)
        local location = math.floor(math.max(118, math.min(185, width * 0.27)))
        local room = math.max(80, right - location - 74)
        local extra = (note or pinned or isNext) and 16 or 0
        row.title:ClearAllPoints()
        row.flag:ClearAllPoints()
        local titleH = Draw.SetText(row.title, step.title, room)
        local h = math.max(42, titleH + 16 + extra)
        row.place:SetText(Addon.Tr(pick(step.zone) or ""))
        row.place:SetWidth(location)
        row.coords:SetText(("%.1f, %.1f"):format(pick(step.x), pick(step.y)))
        local whereH = math.ceil(row.place:GetStringHeight()) + math.ceil(row.coords:GetStringHeight()) + 3
        h = math.max(h, whereH + 14)
        row.place:SetPoint("TOPRIGHT", row, "TOPLEFT", right, -math.floor((h - whereH) / 2))
        row.coords:SetPoint("TOPRIGHT", row.place, "BOTTOMRIGHT", 0, -3)
        row.title:SetPoint("TOPLEFT", 62, -math.floor((h - titleH - extra) / 2))
        row.flag:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
        row.status:ClearAllPoints()
        row.status:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
        row.text:SetPoint("TOPLEFT", 62, row.expanded and -h or -8)
        row.text:SetWidth(math.max(80, right - 62))
        row.text:SetText(row.expanded and Addon.Tr(step.text) or "")
        if row.expanded then h = h + math.ceil(row.text:GetStringHeight()) + 10 end
        row:SetHeight(h)
        return h
    end
    function refresh()
        if not view:IsVisible() then return end
        local n, total = Guide.Progress(g)
        if g.order == false or not (FDJ.char.guideStart and startByKey[FDJ.char.guideStart[g.key]]) then g.order = nil end
        local steps = Guide.Steps(g)
        local done, nextEntry = Guide.Done(g), nil
        local count, visible = 0, {}
        for _, entry in ipairs(steps) do
            if not nextEntry and not done[entry.index] and not entry.step.optional then nextEntry = entry end
            if not (hideDone and done[entry.index]) then
                count = count + 1
                visible[entry.index] = true
            end
        end
        local nextIndex = nextEntry and nextEntry.index
        if (selected and not visible[selected]) or ((selected == false or selected == lastNext) and nextIndex ~= lastNext) then selected = nil end
        lastNext = nextIndex
        progress:SetText(Addon.Tr(g.stepsText):format(n, total) .. (count < total and "\n" .. FDJ.Paint("muted", Addon.Tr("%d shown by your filters"):format(count)) or ""))
        head.Paint()
        layHead(nextEntry ~= nil)
        Draw.SetBar(track, math.max(1, top:GetWidth()), n / math.max(1, total), n == total and C.good or C.accent)
        for i, row in pairs(rows) do if not visible[i] then row:Hide() end end
        local y, width = 0, math.max(240, top:GetWidth())
        empty:SetText(count == 0 and (n == total and "No books left." or "No books match.") or "")
        for idx, entry in ipairs(steps) do
            if visible[entry.index] then
                local row = rows[entry.index]
                if not row then
                    row = bookRow(scroll.content, g, choose)
                    rows[entry.index] = row
                end
                row:Show()
                row:SetPoint("TOPLEFT", 0, -y)
                row:SetWidth(width)
                y = y + dress(row, entry, idx, done, nextEntry ~= nil and nextEntry.index == entry.index, width)
            end
        end
        scroll:SetContentHeight(y)
    end
    view:SetScript("OnShow", function()
        if FDJ.char then Guide.CheckBags() end
        refresh()
    end)
    view:SetScript("OnSizeChanged", function() FDJ.Debounce("guideview", 0.05, refresh) end)
    Kit.OnRepaint(refresh)
    FDJ:On("FDJ_GUIDE", refresh)
    FDJ:On("FDJ_PINS", function() FDJ.Debounce("guidepins", 0.1, refresh) end)
    FDJ:On("FDJ_ROUTES", function() FDJ.Debounce("guideroutes", 0.1, refresh) end)
    return view
end

local places
function Guide.OfKey(key)
    local entry = FDJ.Access[key][1]
    if not entry.guide then
        if not places then
            places = {}
            for _, group in ipairs(FDJ.GuideTabs.keys) do for _, k in ipairs(group.keys) do places[k[1]] = k[2] end end
        end
        local d = FDJ.ByKey[key]
        local place = places[key] or d and FDJ.DungeonTitle(d) or entry.name
        entry.guide = { chain = true, key = "key_" .. key, name = place, place = place, label = entry.name, item = entry.item, note = entry.why, level = entry.level, have = entry.have, early = entry.early,
            fact = entry.need == "required" and L.ACCESS_REQUIRED or L.ACCESS_OPTIONAL, steps = entry.steps[1] and entry.steps or nil, sides = not entry.steps[1] and entry.steps or nil }
    end
    return entry.guide
end

function Guide.Groups(tab)
    local groups = FDJ.GuideTabs[tab]
    for _, group in ipairs(groups) do
        if not group.guides then
            group.guides = {}
            for i, k in ipairs(group.keys) do group.guides[i] = Guide.OfKey(k[1]) end
        end
    end
    return groups
end

local wanted = {}
local function nameOf(g)
    if not Addon.Translated or g.place or not g.item then return Addon.Tr(g.name) end
    local name = C_Item.GetItemNameByID(g.item)
    if not name and not wanted[g.item] then
        wanted[g.item] = true
        C_Item.RequestLoadItemDataByID(g.item)
    end
    return name or Addon.Tr(g.name)
end
local function faceOf(g) return g.icon or C_Item.GetItemIconByID(g.item or g.face or 0) or 134400 end
local function hasSpots(g, done)
    for i, step in ipairs(Guide.List(g)) do if not done[i] and spotOf(step) then return true end end
    return false
end

local HEAD_IN, RAIL, CARD_PAD = 14, 34, 14
local function chainHead(view, onRoute)
    local top = Guide.MakeHead(view)
    top.wash = top:CreateTexture(nil, "BACKGROUND", nil, 2)
    top.wash:SetPoint("TOPLEFT", 1, -1)
    top.wash:SetPoint("BOTTOMLEFT", 1, 1)
    top.cap = top:CreateTexture(nil, "ARTWORK")
    top.cap:SetPoint("TOPLEFT")
    Addon.UIKit.PixelLine(top.cap, false)
    for _, t in ipairs({ top.wash, top.cap }) do t:SetColorTexture(1, 1, 1, 1) end
    top.icon = Kit.ItemIcon(top, 38)
    top.icon:SetPoint("TOPLEFT", HEAD_IN, -HEAD_IN)
    top.name = Kit.Text(top, 15, C.white)
    top.name:SetPoint("TOPLEFT", top.icon, "TOPRIGHT", 12, -1)
    top.name:SetWordWrap(true)
    top.facts = Kit.Text(top, 11, C.muted)
    top.facts:SetWordWrap(true)
    top.note = Kit.Text(top, 11, C.text)
    top.note:SetWordWrap(true)
    top.route = Kit.Button(top, L.GUIDE_SHOW_ROUTE, nil, 26, onRoute, nil, "ui-route")
    top.route:SetPoint("TOPRIGHT", -HEAD_IN, -HEAD_IN - 5)
    top.track = Draw.MakeBar(top, 2)
    top.track:SetPoint("BOTTOMLEFT")
    return top
end
local function layChainHead(view, g, done)
    local top = view.top
    local n, total = Guide.Progress(g)
    local has, dot = Guide.Has(g), FDJ.Paint("dim", "  ·  ")
    top.icon:SetItem(g.item)
    top.icon.icon:SetTexture(faceOf(g))
    local label, quality, _
    if g.item then
        label, _, quality = C_Item.GetItemInfo(g.item)
        if not label then C_Item.RequestLoadItemDataByID(g.item) end
    end
    local qc = quality and quality > 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    Kit.EdgeColor(top.icon, C.borderDim, 0.65)
    local open = hasSpots(g, done)
    local shown = Guide.IsShown(g)
    top.route:SetLabel(shown and L.GUIDE_HIDE_ROUTE or L.GUIDE_SHOW_ROUTE)
    top.route:SetActive(shown)
    top.route:SetShown(open or shown)
    local width = math.max(160, top:GetWidth() - 2 * HEAD_IN)
    local room = width - 50 - ((open or shown) and top.route:GetWidth() + 14 or 0)
    local tone = { r = C.accent[1], g = C.accent[2], b = C.accent[3] }
    local span = math.floor(math.min(400, top:GetWidth() * 0.62))
    top.wash:SetWidth(span)
    top.cap:SetWidth(span)
    top.wash:SetGradient("HORIZONTAL", CreateColor(tone.r, tone.g, tone.b, 0.11), CreateColor(tone.r, tone.g, tone.b, 0))
    top.cap:SetGradient("HORIZONTAL", CreateColor(tone.r, tone.g, tone.b, 0.65), CreateColor(tone.r, tone.g, tone.b, 0))
    local h = Draw.SetText(top.name, label or Addon.Tr(g.label or g.name), room)
    if qc then top.name:SetTextColor(qc.r, qc.g, qc.b) else top.name:SetTone(C.white) end
    local bits = {}
    if g.place and not view.bare then bits[1] = Addon.Tr(g.place) end
    if g.level then bits[#bits + 1] = L.LEVEL .. " " .. pick(g.level) .. (pick(g.level) < 60 and "+" or "") end
    if g.fact then bits[#bits + 1] = Addon.Tr(g.fact) end
    if total > 1 or has or n == total then bits[#bits + 1] = has and FDJ.Paint("good", L.ACCESS_HAVE) or n == total and FDJ.Paint("good", "Done") or Addon.Tr(L.GUIDE_STEPS):format(n, total) end
    top.facts:ClearAllPoints()
    top.facts:SetPoint("TOPLEFT", top.icon, "TOPRIGHT", 12, -h - 7)
    local y = HEAD_IN + math.max(38, h + 7 + Draw.SetText(top.facts, table.concat(bits, dot), room))
    if g.note then
        top.note:ClearAllPoints()
        top.note:SetPoint("TOPLEFT", HEAD_IN, -y - 11)
        y = y + 11 + Draw.SetText(top.note, Addon.Tr(g.note), width)
    else top.note:SetText("") end
    if g.extras then
        y = y + 9
        local along = Addon.Tr(g.also or L.GUIDE_ALONG)
        put(top, HEAD_IN, y + 7, width, along, "tiny", C.muted)
        local x = HEAD_IN + measure(along, "tiny") + 8
        for _, id in ipairs(g.extras) do
            Draw.Tile(top, x, y, id, 24)
            x = x + 28
        end
        y = y + 24
    end
    Draw.SetBar(top.track, math.max(1, top:GetWidth()), n / math.max(1, total), n == total and C.good or C.accent)
    top:SetHeight(y + HEAD_IN + 3)
end

local opened = setmetatable({}, { __mode = "k" })
local function chainRow(g, i, step, y, W, done, active, isNext)
    local f = P.rows:Get(P.content)
    W = W - RAIL
    f:SetPoint("TOPLEFT", RAIL, -y)
    f:SetWidth(W)
    local finished = done[i] and true or false
    f.guide, f.index, f.finished, f.step = g, i, finished, step
    Guide.PaintRow(f, tostring(i), finished, isNext, i % 2 == 0)
    local title = Guide.Title(step)
    local folded = finished and not opened[step]
    f.picture:SetSize(finished and 18 or 22, finished and 18 or 22)
    f.picture:SetPoint("TOPLEFT", finished and -RAIL + 8 or -RAIL + 6, folded and -5 or -9)
    local previous = P.rows.list[i - 1]
    if previous then
        f.link:SetPoint("TOP", previous.picture, "BOTTOM", 0, -2)
        Kit.Paint(f.link, previous.finished and C.good or C.muted, previous.finished and 0.45 or 0.24)
    end
    f.link:SetShown(previous ~= nil)
    f.edge:SetColorTexture(RGB(C.accent, isNext and 1 or 0))
    f.bg:SetColorTexture(1, 1, 1, 0)
    f.glow:SetShown(isNext)
    f.glow:SetWidth(math.floor(math.min(420, W * 0.6)))
    f.rule:SetShown(i > 1 and not isNext and not folded)
    if folded then
        local h = math.max(28, put(f, CARD_PAD, 7, W - 2 * CARD_PAD, title, "small", C.muted) + 14)
        f:SetHeight(h)
        return h
    end
    local m, sx, sy = spotOf(step)
    local room = W - CARD_PAD - (Draw.SpotAt(f, pick(step.npc) or title, 10, m, sx, sy, finished) and 70 or CARD_PAD)
    local flag = active[i] and "On this quest" or isNext and "Next step" or step.optional and not finished and L.STEP_OPTIONAL or nil
    local h = 11 + Draw.Titled(f, CARD_PAD, 11, room, title, finished and C.muted or C.white, flag, active[i] and C.accent or isNext and C.amber or C.muted)
    local npc, note = pick(step.npc), Addon.Tr(pick(step.note) or "")
    local place = placeLine(step, npc and Addon.Tr(npc) or "", finished)
    if place ~= "" then h = h + 7 + put(f, CARD_PAD, h + 7, room, place, "tiny", C.text) end
    if note ~= "" then h = h + 8 + put(f, CARD_PAD, h + 8, math.min(room, 620), note, "tiny", finished and C.dim or C.text) end
    if step.need and not finished then
        local specs = {}
        for k, n in ipairs(step.need) do
            local want, have = n[2] or 1, Guide.ItemCount(n[1])
            specs[k] = { id = n[1], name = C_Item.GetItemNameByID(n[1]) or n[3] or ("Item " .. n[1]), frac = math.min(1, have / want), met = have >= want,
                state = { ("%d / %d"):format(math.min(have, want), want), have >= want and C.good or C.muted } }
            if not C_Item.GetItemNameByID(n[1]) then C_Item.RequestLoadItemDataByID(n[1]) end
        end
        h = h + 11 + Draw.Grid(f, CARD_PAD, h + 11, W - 2 * CARD_PAD, specs, 180, 3)
    end
    h = math.max(ROW_H, h + 13)
    f:SetHeight(h)
    return h
end

function Guide.ChainView(parent, bare)
    local view = CreateFrame("Frame", nil, parent)
    view.bare = bare
    local function toggle(row) Guide.SetDone(row.guide, row.index, not row.finished) end
    local canvas = Draw.New(view, function(row)
        Guide.Tickable(row, toggle)
        row.link = row:CreateTexture(nil, "BORDER")
        row.link:SetPoint("BOTTOM", row.picture, "TOP", 0, 2)
        Addon.UIKit.PixelLine(row.link, true)
        Addon.UIKit.PixelLine(row.edge, true, 2)
        Kit.Paint(row.rule, C.border, 0.6)
        row.rule:ClearAllPoints()
        row.rule:SetPoint("TOPLEFT")
        row.rule:SetPoint("TOPRIGHT")
        row.glow = Kit.Gradient(row, "HORIZONTAL", C.accent, 0.085, 0, "BACKGROUND", 1)
        row.glow:SetPoint("TOPLEFT", 1, -1)
        row.glow:SetPoint("BOTTOMLEFT", 1, 1)
        row:EnableMouse(true)
        row:SetScript("OnMouseUp", function(self, button)
            if button == "RightButton" then toggle(self)
            elseif self.finished and self.step then
                opened[self.step] = not opened[self.step] or nil
                view:Refresh()
            end
        end)
    end)
    local top = chainHead(view, function()
        local g = view.guide
        if not g then return end
        if Guide.IsShown(g) then Guide.Hide(g) else Guide.Show(g) end
    end)
    local scroll = Kit.Scroller(view)
    scroll:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8)
    scroll:SetPoint("BOTTOMRIGHT")
    if Addon.Skin then Addon.Skin.Inset(scroll) end
    canvas.content = scroll.content
    view.top, view.scroll, view.canvas = top, scroll, canvas
    function view:Refresh()
        local g = self.guide
        if not g or not self:IsVisible() then return end
        Draw.Begin(canvas)
        local done, active = Guide.Track(g)
        local nextStep = Guide.Next(g)
        layChainHead(self, g, done)
        local y, W, last, at = 0, math.max(240, top:GetWidth()), 0, 0
        for i, step in ipairs(Guide.List(g)) do
            local isNext = nextStep ~= nil and nextStep.index == i
            if isNext then at = last end
            last = y
            y = y + chainRow(g, i, step, y, W, done, active, isNext) + (done[i] and not opened[step] and 0 or 8)
        end
        scroll:SetContentHeight(y)
        if self.fresh then
            self.fresh = nil
            scroll:To(at)
        end
    end
    function view:SetGuide(g)
        if self.guide ~= g then self.guide, self.fresh = g, true end
        self:Refresh()
    end
    local function soon() if view:IsVisible() then FDJ.Debounce(view, 0.3, function() view:Refresh() end) end end
    view:SetScript("OnShow", function(self) self:Refresh() end)
    view:SetScript("OnSizeChanged", function(self) if self:IsVisible() then self:Refresh() end end)
    for _, e in ipairs({ "FDJ_GUIDE", "FDJ_PINS", "FDJ_ROUTES", "QUEST_LOG_UPDATE", "QUEST_DATA_LOAD_RESULT", "BAG_UPDATE_DELAYED" }) do FDJ:On(e, soon) end
    FDJ:On("GET_ITEM_INFO_RECEIVED", function(_, ok) if ok ~= false then soon() end end)
    Kit.OnRepaint(soon)
    return view
end

function Addon.CreateGuideRail(page, key)
    FDJ.SyncTheme()
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", 0, -54)
    view:SetPoint("BOTTOMRIGHT", 0, 0)
    local nav = Kit.Scroller(view)
    nav:SetPoint("TOPLEFT")
    nav:SetPoint("BOTTOMLEFT")
    Draw.NavDivider(nav)
    local body = Guide.ChainView(view)
    body:SetPoint("TOPLEFT", nav, "TOPRIGHT", 8, 0)
    body:SetPoint("BOTTOMRIGHT")
    local groups, first = Guide.Groups(key), nil
    FDJ.char.guidePick = FDJ.char.guidePick or {}
    local layNav
    for _, group in ipairs(groups) do
        group.caption = Kit.Text(nav.content, "tiny", C.accent)
        group.rule = Kit.Gradient(nav.content, "HORIZONTAL", C.border, 0.9, 0.25, "BORDER")
        Addon.UIKit.PixelLine(group.rule, false)
        group.rows = {}
        for i, g in ipairs(group.guides) do
            first = first or g
            group.rows[i] = Draw.NavRow(nav.content, function()
                FDJ.char.guidePick[key] = g.key
                layNav()
                body:SetGuide(g)
            end)
        end
    end
    local function picked()
        for _, group in ipairs(groups) do for _, g in ipairs(group.guides) do if g.key == FDJ.char.guidePick[key] then return g end end end
        return first
    end
    function layNav()
        local width = view:GetWidth() < 780 and 200 or 240
        local w, y, now = width - 10, 0, picked()
        nav:SetWidth(width)
        for _, group in ipairs(groups) do
            group.caption:ClearAllPoints()
            group.caption:SetPoint("TOPLEFT", 9, -(y + (y > 0 and 14 or 4)))
            y = y + (y > 0 and 14 or 4) + Draw.SetText(group.caption, Addon.Tr(group.title), w - 18) + 6
            local x = Draw.Natural(group.caption) + 17
            group.rule:SetShown(x < w - 21)
            if x < w - 21 then
                group.rule:SetPoint("LEFT", group.caption, "LEFT", x - 9, 0)
                group.rule:SetWidth(w - x - 9)
            end
            for i, g in ipairs(group.guides) do
                local n, total = Guide.Progress(g)
                local whole = n == total
                y = y + Draw.LayNavRow(group.rows[i], y, w, { active = g == now, face = faceOf(g), label = nameOf(g), ticked = whole,
                    count = not whole and ("%d / %d"):format(n, total) or nil }) + 2
            end
        end
        nav.content:SetWidth(w)
        nav:SetContentHeight(y)
    end
    local function refresh()
        if not view:IsVisible() then return end
        layNav()
        body:SetGuide(picked())
    end
    view:SetScript("OnShow", refresh)
    view:SetScript("OnSizeChanged", function() if view:IsVisible() then layNav() end end)
    local function soon() if view:IsVisible() then FDJ.Debounce(view, 0.3, layNav) end end
    for _, e in ipairs({ "FDJ_GUIDE", "QUEST_LOG_UPDATE", "BAG_UPDATE_DELAYED" }) do FDJ:On(e, soon) end
    if Addon.Translated then FDJ:On("GET_ITEM_INFO_RECEIVED", function(_, ok) if ok ~= false then soon() end end) end
    Kit.OnRepaint(soon)
    refresh()
    return view
end

function Addon.CreateGoldGuidePage(page)
    FDJ.SyncTheme()
    local K, tr, farms = Addon.UIKit, Addon.Tr, FDJ.GoldFarms
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", 0, -54)
    view:SetPoint("BOTTOMRIGHT")
    local nav = Kit.Scroller(view)
    nav:SetPoint("TOPLEFT", 0, -37)
    nav:SetPoint("BOTTOMLEFT")
    Draw.NavDivider(nav)
    local scroll = Kit.Scroller(view)
    scroll:SetPoint("TOPLEFT", nav, "TOPRIGHT", 12, 37)
    scroll:SetPoint("BOTTOMRIGHT")
    local body, pool, requested = scroll.content, Draw.New(view), {}
    local head = Guide.MakeHead(body)
    local art = head:CreateTexture(nil, "BACKGROUND", nil, 1)
    art:SetAllPoints()
    art:SetAlpha(0.22)
    Kit.Gradient(head, "HORIZONTAL", C.panel, 0.94, 0.3, "BACKGROUND", 2):SetAllPoints()
    Kit.Gradient(head, "HORIZONTAL", C.accent, 0.14, 0, "BACKGROUND", 3):SetAllPoints()
    local rule = Kit.Gradient(head, "HORIZONTAL", C.accent, 1, 0, "BORDER")
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    K.PixelLine(rule, false)
    local icon = head:CreateTexture(nil, "ARTWORK")
    icon:SetSize(36, 36)
    icon:SetPoint("LEFT", 14, 0)
    local _, player = UnitClass("player")
    if FDJ.Secret(player) then player = nil end
    local list, rows, classes, seen = {}, {}, {}, {}
    for _, farm in ipairs(farms) do
        if farm.class and not seen[farm.class] then
            seen[farm.class] = true
            classes[#classes + 1] = farm.class
        end
        if farm.class and farm.class == player then list[#list + 1] = farm end
    end
    for _, farm in ipairs(farms) do
        if not farm.class then list[#list + 1] = farm end
    end
    for _, farm in ipairs(farms) do
        if farm.class and farm.class ~= player then list[#list + 1] = farm end
    end
    local pick, filter, refresh = list[1]
    local function classText(class)
        return class and Guide.ClassLabel(class, 15) or tr("All classes")
    end
    local menu = K.Dropdown(view, 230, function(self)
        local items = {}
        local function option(class)
            items[#items + 1] = { text = classText(class), selected = class == filter, onClick = function()
                filter = class
                if filter and pick.class ~= filter then
                    for _, farm in ipairs(list) do if farm.class == filter then pick = farm break end end
                end
                refresh()
                nav:To(0)
                scroll:To(0)
            end }
        end
        option()
        for _, class in ipairs(classes) do option(class) end
        K.openMenu(self, items)
    end)
    menu:SetPoint("TOPLEFT")
    menu:SetHeight(27)
    local function priceLabel(rate, size)
        local low, high = rate:match("^(%d+)–(%d+)$")
        return (low and low .. "–" or "") .. Addon.Money(tonumber(high or rate) * 10000, size)
    end
    for i, farm in ipairs(list) do
        rows[i] = Draw.NavRow(nav.content, function()
            pick = farm
            refresh()
            scroll:To(0)
        end)
    end
    local function copy(name, url)
        K.CopyBox(name, url, "Press Ctrl+C, then paste it in your browser.")
    end
    local youtube = "https://www.youtube.com/watch?v="
    local video = Kit.Button(body, "Copy video link", nil, 26, function()
        copy("YouTube  ·  " .. pick.by, youtube .. pick.video .. (pick.at and "&t=" .. pick.at .. "s" or ""))
    end, nil, "fc:icon-play")
    local source = Kit.Button(body, "Rate source", nil, 26, function()
        if pick.source then copy(pick.source, pick.url or youtube .. pick.proof) end
    end, nil, "fc:icon-link")
    local tracker = Kit.Button(body, "Gold tracker", nil, 26, function()
        local gold = FDJ.GoldRate
        if not gold.Enabled() then gold.SetMode("always") end
        Addon.Levelling.ShowGold()
        refresh()
    end, nil, "fc:icon-stats")
    local function sidebar(width)
        nav:SetWidth(width)
        local w, y = width - 10, 0
        menu:SetWidth(w)
        menu:SetText(classText(filter))
        nav.content:SetWidth(w)
        for i, f in ipairs(list) do
            local row = rows[i]
            if not filter or not f.class or f.class == filter then
                row:Show()
                y = y + Draw.LayNavRow(row, y, w, { active = f == pick, label = tr(f.title),
                    count = priceLabel(f.rate, 11), countTone = f == pick and C.white or C.muted }) + 2
                row.face:Show()
                if f.class then Guide.ClassIcon(row.face, f.class)
                else row.face:SetTexture("Interface\\Icons\\" .. f.icon) end
            else row:Hide() end
        end
        nav:SetContentHeight(y)
    end
    local function banner(f, w)
        local facts = { f.class and (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[f.class] or f.class) or tr("Any class"),
            tr("Level %d"):format(f.level), tr(f.zone) }
        local rate = priceLabel(f.rate, 15)
        local rw = math.max(measure(rate, 18), measure(tr("Gold per hour"), 11)) + 6
        local room = w - 94 - rw
        local left = put(head, 62, 13, room, tr(f.title), 16, C.white)
        left = left + 6 + put(head, 62, left + 19, room, table.concat(facts, "   ·   "), 11, C.text)
        local right = put(head, w - 15 - rw, 12, rw, rate, 18, C.white, "RIGHT")
        right = right + 5 + put(head, w - 15 - rw, right + 17, rw, tr("Gold per hour"), 11, C.text, "RIGHT")
        icon:SetTexture("Interface\\Icons\\" .. f.icon)
        K.Crop(icon)
        local h = 26 + math.max(left, right, 36)
        head:SetHeight(h)
        if f.dungeon then FDJ.Journal.PaintWideArt(art, FDJ.ByKey[f.dungeon], w, h) else art:Hide() end
        return h + 17
    end
    local function itemLine(id, y, w)
        local name = C_Item.GetItemNameByID(id)
        if not name and not requested[id] then
            requested[id] = true
            C_Item.RequestLoadItemDataByID(id)
        end
        if not name and Addon.ProfessionData and Addon.ProfessionData.items then
            local item = Addon.ProfessionData.items[id]
            if item then name = item[1] end
        end
        local ah = Addon.Auctions
        local price, age
        if ah and ah.Price then
            local p, _, stamp, provider = ah.Price(id)
            if p and p > 0 then
                price = Addon.Money(p, 12)
                age = provider == "tsm" and "TSM" or (stamp and ah.Ago(stamp))
            end
        end
        price = price or tr("No price")
        local side = measure(price, 11) + 4
        local when = age and measure(age, 10) + 18 or 0
        Draw.Tile(body, 14, y + 5, id, 22)
        local h = put(body, 46, y + 10, w - 78 - side - when, name or ("#" .. id), 11, C.text)
        put(body, w - side - 14, y + 10, side, price, 11, age and C.white or C.muted, "RIGHT")
        if age then put(body, w - side - when - 14, y + 11, when - 12, age, 10, C.muted, "RIGHT") end
        return y + math.max(32, h + 17)
    end
    function refresh()
        if not view:IsVisible() or view:GetWidth() < 400 then return end
        local width = view:GetWidth() < 800 and 219 or 250
        sidebar(width)
        local f, w = pick, math.floor(view:GetWidth() - width - 12 - GUTTER)
        body:SetWidth(w)
        head:SetPoint("TOPRIGHT", 0, 0)
        Draw.Begin(pool)
        local y = banner(f, w)
        local function section(title)
            local h, fs = put(body, 14, y, w - 28, tr(title), 12, C.accent)
            local x = 25 + Draw.Natural(fs)
            if x < w - 26 then Draw.Hair(body, x, y + math.floor(h / 2), w - x - 14) end
            y = y + h + 7
        end
        section("Before you start")
        y = y + put(body, 14, y, w - 28, tr(f.prep), 12, C.text) + 18
        section("Route")
        for i, step in ipairs(f.route) do
            local row = pool.rows:Get(body)
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetWidth(w)
            Guide.PaintRow(row, tostring(i), false, false, i % 2 == 1)
            row.picture:SetSize(20, 20)
            row.picture:SetPoint("TOPLEFT", 12, -9)
            local h = math.max(38, put(row, 43, 12, w - 57, tr(step), 12, C.text) + 23)
            row:SetHeight(h)
            y = y + h
        end
        if f.items then
            y = y + 16
            section("Price per item")
            for _, id in ipairs(f.items) do y = itemLine(id, y, w) end
        end
        y = y + 17
        section("About this rate")
        local detail = { FDJ.Paint("accent", tr(f.basis)), f.source or ("YouTube   ·   " .. f.by), f.sourceDate or f.date }
        y = y + put(body, 14, y, w - 28, table.concat(detail, "   ·   "), 11, C.muted) + 5
        y = y + put(body, 14, y, w - 28, tr(f.note), 11, C.text) + 16
        Draw.Hair(body, 14, y, w - 28)
        y = y + 12
        if f.source then y = y + put(body, 14, y, w - 28, "YouTube   ·   " .. f.by .. "   ·   " .. f.date, 11, C.muted) + 7 end
        source:SetShown(f.source ~= nil)
        tracker:SetShown(Addon.Levelling and FDJ.GoldRate and not FDJ.off)
        if tracker:IsShown() then tracker:SetLabel(FDJ.GoldRate.Enabled() and "Gold tracker" or "Enable gold tracker") end
        local x = 14
        for _, b in ipairs({video, source, tracker}) do
            if b:IsShown() then
                if x + b:GetWidth() > w - 14 then x, y = 14, y + 32 end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", x, -y)
                x = x + b:GetWidth() + 7
            end
        end
        scroll:SetContentHeight(y + 42)
    end
    view:SetScript("OnShow", refresh)
    view:SetScript("OnSizeChanged", refresh)
    local function loaded(id, ok)
        if view:IsVisible() and pick.items and not FDJ.Secret(ok) and ok ~= false and not FDJ.Secret(id) then
            for _, item in ipairs(pick.items) do
                if item == id then FDJ.Debounce(view, 0.15, refresh) break end
            end
        end
    end
    FDJ:On("GET_ITEM_INFO_RECEIVED", loaded)
    FDJ:On("ITEM_DATA_LOAD_RESULT", loaded)
    if Addon.Auctions and Addon.Auctions.OnChange then
        Addon.Auctions.OnChange(function()
            if view:IsVisible() and pick.items then FDJ.Debounce(view, 0.15, refresh) end
        end)
    end
    Kit.OnRepaint(refresh)
    refresh()
    return view
end
