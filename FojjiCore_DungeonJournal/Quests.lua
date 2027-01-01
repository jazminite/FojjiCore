local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Quests = {}
FDJ.Quests = Quests

local L = FDJ.L
local Book = FDJ.QuestBook

Quests.Style = {
    done = { color = "muted", line = "fc:icon-check", tint = "good" },
    ready = { color = "warn", icon = "Interface\\GossipFrame\\ActiveQuestIcon" },
    active = { color = "info", icon = "Interface\\GossipFrame\\IncompleteQuestIcon" },
    open = { color = "good", icon = "Interface\\GossipFrame\\AvailableQuestIcon" },
    chain = { color = "good", icon = "Interface\\GossipFrame\\AvailableQuestIcon" },
    low = { color = "muted", icon = "Interface\\GossipFrame\\AvailableQuestIcon", grey = true },
    faction = { color = "dim", line = "ui-close", tint = "bad" },
    missing = { color = "dim", line = "ui-close", tint = "bad" },
    unknown = { color = "dim", line = "gui-help", tint = "muted" },
}
function Quests.PaintIcon(tex, style, size)
    local Kit = FDJ.Kit
    tex.full = tex.full or tex:GetWidth()
    if style.line then
        Kit.Crisp(tex, style.line, size)
        tex:SetVertexColor(Kit.RGB(FDJ.Colors[style.tint]))
    else
        Kit.Crisp(tex, false)
        tex:SetTexture(style.icon)
        tex:SetSize(tex.full, tex.full)
        tex:SetVertexColor(1, 1, 1)
    end
end

local requested = {}

local function ask(qid)
    if requested[qid] or not C_QuestLog.RequestLoadQuestByID then return end
    requested[qid] = true
    C_QuestLog.RequestLoadQuestByID(qid)
end
Quests.Ask = ask

function Quests.Title(qid)
    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(qid)
    if type(title) == "string" and title ~= "" then return title end
    ask(qid)
    local q = Book[qid]
    return q and q.t or ("#" .. qid)
end

function Quests.InLog(qid)
    local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(qid)
    return index ~= nil and index > 0
end

local Chains, Steps = FDJ.QuestChains or {}, FDJ.QuestSteps or {}
function Quests.Step(qid)
    local chain = Chains[qid]
    if not chain or C_QuestLog.IsQuestFlaggedCompleted(qid) or Quests.InLog(qid) then return nil end
    local last = 0
    for i = #chain, 1, -1 do
        if C_QuestLog.IsQuestFlaggedCompleted(chain[i]) then last = i break end
    end
    local Opt = FDJ.QuestOptional or {}
    local pick
    for i = last + 1, #chain do
        if not Opt[chain[i]] or Quests.InLog(chain[i]) then pick = i break end
    end
    if not pick then return nil end
    local index, count = 0, 1
    for i = 1, #chain do
        if not Opt[chain[i]] then
            count = count + 1
            if i <= pick then index = index + 1 end
        end
    end
    if Opt[chain[pick]] then index = math.max(1, index) end
    last = pick - 1
    local sid = chain[pick]
    local s = Steps[sid] or {}
    local b = Book[sid] or {}
    local m, x, y = s[3], s[4], s[5]
    if x and x < 0 then m, x, y = nil, nil, nil end
    if not m then
        if b.m then m, x, y = b.m, b.x, b.y
        elseif b.drop then m, x, y = b.drop[2], b.drop[3], b.drop[4] end
    end
    local by = s[2] or b.by
    if b.drop and by and not by:find(b.drop[1], 1, true) then by = by .. "  ·  " .. L.DROPS_FROM:format(b.drop[1]) end
    local info = FDJ.QuestInfo and FDJ.QuestInfo[sid] or {}
    return {
        qid = sid, index = index, count = count, inLog = Quests.InLog(sid), opt = Opt[sid] or nil,
        title = s[1] or b.t, by = by, m = m, x = x, y = y, at = s[6] or b.at or (m and FDJ.MapName(m)),
        item = info.item or b.item, itemName = info.itemName, drop = info.drop, object = info.object, text = info.text,
    }
end

function Quests.StepTitle(step)
    if not step then return "" end
    local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(step.qid)
    if title == "" then title = nil end
    return title or step.title or ("#" .. step.qid)
end

function Quests.StepWhere(step)
    if not step then return nil end
    if step.inLog then return L.CHAIN_IN_LOG:format(Quests.StepTitle(step)) end
    local who = step.by or L.CHAIN_NO_GIVER
    return step.at and (step.at .. "  ·  " .. who) or who
end

function Quests.Status(qid)
    local q = Book[qid]
    if not q then return "unknown" end
    if C_QuestLog.IsQuestFlaggedCompleted(qid) then return "done" end
    if Quests.InLog(qid) then
        -- "go and find" quests have no objectives, so the game calls them complete straight away
        if C_QuestLog.IsComplete and C_QuestLog.IsComplete(qid) and Quests.HasObjectives(qid) then return "ready" end
        return "active"
    end
    if q.side and q.side ~= FDJ.Faction() then return "faction" end
    if not Quests.ForMyClass(q) then return "faction" end
    if FDJ.Level() < Quests.NeedLevel(qid) then return "low" end
    if Quests.Step(qid) then return "chain" end
    return "open"
end

function Quests.HasObjectives(qid)
    local list = C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(qid)
    return type(list) == "table" and #list > 0
end

-- where the quest is handed in, when that isn't the person who gave it
function Quests.EndWhere(q, tone)
    if not q.endBy then return Quests.Where(q, nil, tone) end
    local who = FDJ.Paint(tone == "dim" and "dim" or "muted", q.endBy)
    if not q.endAt then return who end
    return FDJ.Paint(tone == "dim" and "muted" or "text", q.endAt) .. Quests.Bar(tone == "dim") .. who
end

-- quests whose giver stands inside a dungeon (only where that's been confirmed in game), or that
-- start from an item a boss drops in there
-- quests whose giver stands (or whose item drops) in one of these: the giver's zone is the dungeon itself
local DUNGEON_AT = {}
for _, n in ipairs({ "Ragefire Chasm", "Wailing Caverns", "The Deadmines", "Shadowfang Keep", "Blackfathom Deeps",
    "The Stockade", "Gnomeregan", "Razorfen Kraul", "Razorfen Downs", "Uldaman", "Zul'Farrak", "Maraudon",
    "Sunken Temple", "The Temple of Atal'Hakkar", "Blackrock Depths", "Blackrock Spire", "Lower Blackrock Spire",
    "Upper Blackrock Spire", "Dire Maul", "Scholomance", "Stratholme", "Scarlet Monastery", "Blackmaw Hold",
    "Alcaz Prison", "Krol'dok Stronghold", "The Drowned City", "The Shaper's Terrace" }) do DUNGEON_AT[n] = true end
function Quests.StartsInside(q)
    return q and (q.inside == true or q.drop ~= nil or (q.at ~= nil and DUNGEON_AT[q.at] == true)) or false
end

function Quests.NeedLevel(qid)
    local q = Book[qid]
    local step = Quests.Step(qid)
    local req = step and FDJ.QuestStepReq and FDJ.QuestStepReq[step.qid]
    return req or (q and q.req) or 1
end

function Quests.StatusText(code, qid)
    if code == "low" then return L.STATUS_LOW:format(Quests.NeedLevel(qid)) end
    if code == "chain" then
        local step = Quests.Step(qid)
        if step then return L.STATUS_CHAIN:format(step.index, step.count) end
    end
    return L["STATUS_" .. code:upper()] or code
end

local myClassBit
-- Profession quests (q.prof = { skillLine, skill }) only show for players
-- who have that profession. Returns the skill level, or nil without it.
local PROF_NAMES = { [186] = "Mining", [182] = "Herbalism", [393] = "Skinning", [171] = "Alchemy", [164] = "Blacksmithing",
    [333] = "Enchanting", [202] = "Engineering", [165] = "Leatherworking", [197] = "Tailoring", [185] = "Cooking", [129] = "First Aid", [356] = "Fishing" }
function Quests.ProfName(line) return PROF_NAMES[line] or "Profession" end
function Quests.ProfSkill(line)
    if not GetProfessions then return nil end
    local ok, a, b, c, d, e, f = pcall(GetProfessions)
    if not ok then return nil end
    for _, index in pairs({ a, b, c, d, e, f }) do
        local ok2, _, _, rank, _, _, _, skillLine = pcall(GetProfessionInfo, index)
        if ok2 and skillLine == line then return rank or 0 end
    end
    return nil
end

function Quests.ForMyClass(q)
    if not q.cls then return true end
    if not myClassBit then
        local _, _, id = UnitClass("player")
        myClassBit = id and 2 ^ (id - 1) or 0
    end
    return myClassBit > 0 and math.floor(q.cls / myClassBit) % 2 == 1
end

-- class quests (q.cls = class bit mask) carry the class name, e.g. "Paladin quest"
local CLASS_FILES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID" }
function Quests.ClassName(q)
    local names = {}
    for i, file in ipairs(CLASS_FILES) do
        if q.cls and math.floor(q.cls / 2 ^ (i - 1)) % 2 == 1 then
            local loc = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file]
            names[#names + 1] = type(loc) == "string" and loc or (file:sub(1, 1) .. file:sub(2):lower())
        end
    end
    return FojjiCoreNS.Tr("%s quest"):format(table.concat(names, "/"))
end

function Quests.Where(q, compact, tone)
    local zone = q.m and FDJ.MapName(q.m)
    if not zone or zone == "?" then zone = q.at or (q.drop and FDJ.MapName(q.drop[2])) end
    if zone == "?" or compact then zone = nil end
    local who = q.by or "?"
    if q.drop then who = who .. "  ·  " .. L.DROPS_FROM:format(q.drop[1]) end
    if not tone then return zone and (zone .. "  ·  " .. who) or who end
    who = FDJ.Paint(tone == "dim" and "dim" or "muted", who)
    if not zone then return who end
    return FDJ.Paint(tone == "dim" and "muted" or "text", zone) .. Quests.Bar(tone == "dim") .. who
end

function Quests.Start(qid)
    local step = Quests.Step(qid)
    local q = Book[qid] or {}
    local info = FDJ.QuestInfo and FDJ.QuestInfo[qid] or {}
    local s = {}
    if step then
        s.step, s.zone, s.text = step, step.at, step.text
        if step.item then s.kind, s.name, s.item, s.drop = "item", step.itemName or Quests.ItemName(step.item), step.item, step.drop
        elseif step.object then s.kind, s.name = "object", step.object
        elseif step.by then s.kind, s.name = "npc", step.by
        else s.kind, s.name = "object", L.CHAIN_NO_GIVER end
        return s
    end
    s.zone = (q.m and FDJ.MapName(q.m) ~= "?" and FDJ.MapName(q.m)) or q.at
    s.text = info.text
    local item = q.item or info.item
    if item then
        s.kind, s.item, s.name = "item", item, info.itemName or Quests.ItemName(item)
        s.drop = info.drop or (q.drop and q.drop[1])
        s.from = info.from
    elseif info.object and (not q.by or q.by == info.object) then s.kind, s.name = "object", info.object
    else s.kind, s.name = "npc", q.by end
    return s
end
function Quests.ItemName(id)
    local name = id and C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and id and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return name or (id and ("item " .. id)) or "?"
end
function Quests.StartText(qid)
    local s = Quests.Start(qid)
    local who = s.kind == "item" and L.START_LOOT:format(s.name or "?") or s.kind == "object" and L.START_CLICK:format(s.name or "?") or (s.name or "?")
    return s.zone and (who .. "  ·  " .. s.zone) or who
end

function Quests.Bar(faint)
    local c = FDJ.Colors.accent
    return ("  |TInterface\\Buttons\\WHITE8X8:10:1:0:-3:8:8:0:8:0:8:%d:%d:%d|t  "):format(
        math.floor(c[1] * 255 * (faint and 0.5 or 0.85)), math.floor(c[2] * 255 * (faint and 0.5 or 0.85)), math.floor(c[3] * 255 * (faint and 0.5 or 0.85)))
end

function Quests.AltHidden(qid)
    local q = Book[qid]
    if not (q and q.alt) then return false end
    if Quests.InLog(qid) or C_QuestLog.IsQuestFlaggedCompleted(qid) then return false end
    for _, other in ipairs(q.alt) do
        local o = Book[other]
        if o and (not o.side or o.side == FDJ.Faction()) then
            if q.spare or Quests.InLog(other) or C_QuestLog.IsQuestFlaggedCompleted(other) then return true end
        end
    end
    return false
end

function Quests.Visible(qid)
    local q = Book[qid]
    if not q then return false end
    if q.side and q.side ~= FDJ.Faction() then return false end
    if Quests.AltHidden(qid) then return false end
    if not Quests.ForMyClass(q) then return false end
    if q.prof and not Quests.ProfSkill(q.prof[1]) then return false end
    if FDJ:Option("hideDone") and C_QuestLog.IsQuestFlaggedCompleted(qid) then return false end
    return true
end

function Quests.ForDungeon(d, all)
    local out = {}
    for _, qid in ipairs(d.quests) do
        if all or Quests.Visible(qid) then out[#out + 1] = qid end
    end
    return out
end

function Quests.Summary(d)
    local counts = { open = 0, active = 0, ready = 0, done = 0, low = 0 }
    -- count what the quest list shows, so the number on the tile matches the list
    local shown, status
    if Quests.Shown then shown, status = Quests.Shown(d) end
    for _, qid in ipairs(shown or d.quests) do
        -- repeatables never finish, so they stay out of the dungeon's count
        local code = not (Book[qid] and Book[qid].rep) and (status and status[qid] or Quests.Status(qid)) or nil
        if code == "chain" then code = "open" end
        if counts[code] then counts[code] = counts[code] + 1 end
    end
    return counts
end

function Quests.Objectives(qid)
    if not Quests.InLog(qid) or not C_QuestLog.GetQuestObjectives then return nil end
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
    if ok and type(list) == "table" and #list > 0 then return list end
    return nil
end

local logInfo = {}
function Quests.LogInfo(qid)
    if logInfo[qid] then return logInfo[qid] end
    if not (Quests.InLog(qid) and GetQuestLogQuestText and SelectQuestLogEntry and GetQuestLogSelection) then return nil end
    local index = C_QuestLog.GetLogIndexForQuestID(qid)
    local was = GetQuestLogSelection()
    local ok, _, objectives = pcall(function()
        SelectQuestLogEntry(index)
        return GetQuestLogQuestText()
    end)
    local money = GetQuestLogRewardMoney and select(2, pcall(GetQuestLogRewardMoney)) or nil
    pcall(SelectQuestLogEntry, was or 0)
    if not ok then return nil end
    local info = {
        text = type(objectives) == "string" and objectives:gsub("^%s+", ""):gsub("%s+$", "") or nil,
        money = type(money) == "number" and money > 0 and money or nil,
    }
    if info.text == "" then info.text = nil end
    if info.text or info.money then logInfo[qid] = info end
    return info
end

function Quests.ChatName(qid)
    if Quests.InLog(qid) and GetQuestLink then
        local ok, link = pcall(GetQuestLink, qid)
        if ok and type(link) == "string" and link:find("|Hquest:", 1, true) then return link end
    end
    return "[" .. Quests.Title(qid):gsub("|", "") .. "]"
end

function Quests.Link(qid)
    if GetQuestLink then
        local ok, link = pcall(GetQuestLink, qid)
        if ok and type(link) == "string" then return link end
    end
    return "[" .. Quests.Title(qid) .. "]"
end

local INSIDE = {
    ["Ragefire Chasm"] = "ragefire", ["Wailing Caverns"] = "wailing", ["Blackfathom Deeps"] = "blackfathom",
    ["Gnomeregan"] = "gnomeregan", ["Razorfen Kraul"] = "kraul", ["Scarlet Monastery"] = "sm_graveyard",
    ["Razorfen Downs"] = "downs", ["Uldaman"] = "uldaman", ["Maraudon"] = "maraudon", ["Sunken Temple"] = "sunken",
    ["Blackrock Mountain"] = "brd", ["Blackrock Depths"] = "brd", ["Lower Blackrock Spire"] = "lbrs",
    ["Upper Blackrock Spire"] = "ubrs", ["Dire Maul"] = "dm_east", ["Stratholme"] = "strat_live",
    ["Scholomance"] = "scholomance", ["Ruins of Lordaeron"] = "lordaeron", ["Hall of Thanes"] = "hallofthanes",
    ["Excavation Site: Wetlands"] = "excavation",
    ["City of Dalaran"] = "dalaran", ["Alcaz Prison"] = "alcaz",
}

local function fixedGiver(name)
    return name and not FDJ.MovingGivers[name]
end

local function atDoor(zone)
    local door = zone and INSIDE[zone] and FDJ.EntranceSpot and FDJ.EntranceSpot(INSIDE[zone])
    if door then return { m = door.m, x = door.x, y = door.y, how = "known" } end
end

function Quests.Spot(qid)
    local db = FDJ.db
    local step = Quests.Step(qid)
    if step then
        local spot = db.spots[step.qid]
        if step.inLog then
            local way = Quests.NextStep(step.qid)
            if way then return way, "step" end
            if spot and spot.how == "pin" then return spot, "pin" end
            -- No waypoint from the game. A part is nearly always handed in to whoever
            -- gives the next part, and failing that to the one who gave this part.
            local function at(name, m, x, y)
                if m and x and x >= 0 then return { m = m, x = x / 100, y = y / 100, how = "known" }, "known", name end
                local spot = fixedGiver(name) and FDJ.GiverSpot(name)
                if spot then return spot, "known", name end
            end
            local done = Book[step.qid]
            if done and done.endBy then
                local spot = at(done.endBy) or done.endInside and atDoor(done.endAt)
                if spot then return spot, "known", done.endBy end
            end
            local chain, nextID = Chains[qid] or {}, qid
            for i, sid in ipairs(chain) do
                if sid == step.qid then nextID = chain[i + 1] or qid break end
            end
            local ns, nb = Steps[nextID] or {}, Book[nextID] or {}
            local spot, how, who = at(ns[2] or nb.by, ns[3] or nb.m, ns[4] or nb.x, ns[5] or nb.y)
            if not spot then spot, how, who = at(step.by, step.m, step.x, step.y) end
            return spot, how, who
        end
        if spot then return spot, spot.how or "met" end
        local seen = fixedGiver(step.by) and db.spots["@" .. step.by]
        if seen and not (seen.how == "seen" and step.m and step.x) then return seen, seen.how or "seen" end
        if step.m and step.x then return { m = step.m, x = step.x / 100, y = step.y / 100, how = "known" }, "known" end
        local door = Book[step.qid] and Book[step.qid].inside and atDoor(step.at)
        if door then return door, "known" end
        return nil
    end
    local q = Book[qid]
    -- a remembered spot is where the player stood, which can be a few steps off (Bigglefuzz up on his
    -- crane gets recorded next to Sputtervalve); when it's close to the giver's known spot, use that
    local known = q and ((q.m and { m = q.m, x = q.x / 100, y = q.y / 100, how = "known" }) or (fixedGiver(q.by) and FDJ.GiverSpot(q.by)))
    local function near(s)
        return known and s and s.m == known.m and math.abs(s.x - known.x) < 0.012 and math.abs(s.y - known.y) < 0.012
    end
    local spot = db.spots[qid]
    if spot and spot.how == "pin" then return spot, "pin" end
    if q and (q.endInside or FDJ.MovingGivers[q.by]) and Quests.InLog(qid) then
        local way = Quests.NextStep(qid)
        if way then return way, "step" end
        local door = q.endInside and atDoor(q.endAt)
        if door then return door, "known", q.endBy end
        return nil
    end
    if spot and near(spot) then return known, "known" end
    if spot then return spot, spot.how or "met" end
    if q and fixedGiver(q.by) then
        spot = db.spots["@" .. q.by]
        if spot and near(spot) then return known, "known" end
        if spot and not (spot.how == "seen" and q.m) then return spot, spot.how or "seen" end
    end
    if q and q.m then return { m = q.m, x = q.x / 100, y = q.y / 100, how = "known" }, "known" end
    if q and fixedGiver(q.by) then
        spot = FDJ.GiverSpot(q.by)
        if spot then return spot, "known" end
    end
    if q and q.drop then return { m = q.drop[2], x = q.drop[3] / 100, y = q.drop[4] / 100, how = "known" }, "known" end
    local door = q and atDoor(q.at)
    if door then return door, "known" end
    return nil
end

function Quests.NextStep(qid)
    if not Quests.InLog(qid) or not C_QuestLog.GetNextWaypoint then return nil end
    local ok, mapID, x, y = pcall(C_QuestLog.GetNextWaypoint, qid)
    if ok and not FDJ.Secret(mapID) and not FDJ.Secret(x) and not FDJ.Secret(y) and mapID and x and y then
        return { m = mapID, x = x, y = y, how = "step" }
    end
    return nil
end

local RANK = { pin = 5, met = 4, shared = 3, seen = 2, known = 1 }

local function playerSpot()
    local mapID = C_Map.GetBestMapForUnit("player")
    if not mapID then return nil end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then return nil end
    local x, y = FDJ.XY(pos)
    if not x or not y or FDJ.Secret(x) or (x == 0 and y == 0) then return nil end
    return mapID, x, y
end

function Quests.Remember(key, mapID, x, y, how, quiet)
    local db = FDJ.db
    -- four decimals is well under a yard on any zone map, and a third of the room in the saved file
    x, y = math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000
    local old = db.spots[key]
    if old and (RANK[old.how] or 0) > (RANK[how] or 0) then return false end
    if old and old.how == how and old.m == mapID and math.abs(old.x - x) < 0.004 and math.abs(old.y - y) < 0.004 then
        old.t = time()
        return false
    end
    db.spots[key] = { m = mapID, x = x, y = y, how = how, t = time() }
    if not quiet then FDJ:Emit("FDJ_SPOTS") end
    return true
end

local function learn(qid, how)
    local q = Book[qid]
    if not q or not UnitExists("npc") or UnitIsPlayer("npc") then return end
    local npc = UnitName("npc")
    if FDJ.Secret(npc) then return end
    -- only the quest's own giver tells us where the quest starts
    if q.by and npc ~= q.by then return end
    local mapID, x, y = playerSpot()
    if not mapID then return end
    local changed = Quests.Remember(qid, mapID, x, y, how)
    if fixedGiver(q.by) and npc == q.by then changed = Quests.Remember("@" .. q.by, mapID, x, y, how) or changed end
    if changed and how == "met" and FDJ.Party then FDJ.Party.ShareSpot(qid) end
end

local function addGives(q, list)
    q.gives = q.gives or {}
    local have = {}
    for _, id in ipairs(q.gives) do have[id] = true end
    local added = false
    for _, id in ipairs(list) do
        if not have[id] then q.gives[#q.gives + 1] = id; have[id] = true; added = true end
    end
    return added
end

local function learnRewards(qid)
    local q = Book[qid]
    if not q or not GetQuestItemLink then return end
    local found = {}
    for _, kind in ipairs({ "reward", "choice" }) do
        local n = kind == "reward" and (GetNumQuestRewards and GetNumQuestRewards()) or (GetNumQuestChoices and GetNumQuestChoices())
        for i = 1, (type(n) == "number" and not FDJ.Secret(n)) and n or 0 do
            local link = GetQuestItemLink(kind, i)
            local id = type(link) == "string" and not FDJ.Secret(link) and tonumber(link:match("item:(%d+)"))
            if id then found[#found + 1] = id end
        end
    end
    if #found == 0 then return end
    FDJ.db.gives = FDJ.db.gives or {}
    FDJ.db.gives[qid] = found
    if addGives(q, found) then FDJ:Emit("FDJ_QUESTS") end
end

FDJ:On("PLAYER_LOGIN", function()
    for qid, list in pairs(FDJ.db and FDJ.db.gives or {}) do
        if Book[qid] then addGives(Book[qid], list) end
    end
end)

FDJ:On("QUEST_COMPLETE", function()
    local qid = GetQuestID and GetQuestID()
    if qid and Book[qid] then pcall(learnRewards, qid) end
end)

FDJ:On("QUEST_DETAIL", function()
    local qid = GetQuestID and GetQuestID()
    if qid and Book[qid] then
        pcall(learnRewards, qid)
        learn(qid, "met")
        local xp = GetRewardXP and GetRewardXP()
        if type(xp) == "number" and not FDJ.Secret(xp) and xp > 0 then
            FDJ.db.xp = FDJ.db.xp or {}
            FDJ.db.xp[qid] = xp
        end
    end
end)

function Quests.XP(qid)
    if Quests.InLog(qid) and GetQuestLogRewardXP then
        local ok, xp = pcall(GetQuestLogRewardXP, qid)
        if ok and type(xp) == "number" and xp > 0 then
            FDJ.db.xp = FDJ.db.xp or {}
            FDJ.db.xp[qid] = xp
            return xp
        end
    end
    local live = Quests.LiveXP(qid)
    if live then return live end
    return FDJ.db.xp and FDJ.db.xp[qid] or (Book[qid] and Book[qid].xp) or nil
end

local trusted
local answers = {}
local function probe(qid)
    ask(qid)
    local ok, xp = pcall(GetQuestLogRewardXP, qid)
    if ok and type(xp) == "number" and not FDJ.Secret(xp) and xp > 0 then return xp end
end
function Quests.LiveXP(qid)
    if not GetQuestLogRewardXP or trusted == false then return nil end
    if trusted == nil then
        local xp = probe(qid)
        if not xp then return nil end
        answers[qid] = xp
        for other, v in pairs(answers) do
            if other ~= qid and v ~= xp then trusted = true break end
        end
        if not trusted then return nil end
        answers = nil
        return xp
    end
    return probe(qid)
end

FDJ:On("GOSSIP_SHOW", function()
    if not (C_GossipInfo and C_GossipInfo.GetAvailableQuests) then return end
    for _, info in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
        if info.questID and Book[info.questID] then learn(info.questID, "met") end
    end
end)

FDJ:On("QUEST_GREETING", function()
    if not (GetNumAvailableQuests and GetAvailableQuestInfo) then return end
    for i = 1, GetNumAvailableQuests() do
        local qid = select(5, GetAvailableQuestInfo(i))
        if qid and Book[qid] then learn(qid, "met") end
    end
end)

FDJ:On("PLAYER_TARGET_CHANGED", function()
    if InCombatLockdown() or not UnitExists("target") or UnitIsPlayer("target") then return end
    local name = UnitName("target")
    if FDJ.Secret(name) then return end
    local list = fixedGiver(name) and FDJ.GiverQuests[name]
    if not list then return end
    local mapID, x, y = playerSpot()
    if mapID then Quests.Remember("@" .. name, mapID, x, y, "seen") end
end)

local function cacheLogXP()
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and GetQuestLogRewardXP) then return end
    FDJ.db.xp = FDJ.db.xp or {}
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        local qid = info and not info.isHeader and info.questID
        if qid and Book[qid] then
            local ok, xp = pcall(GetQuestLogRewardXP, qid)
            if ok and type(xp) == "number" and not FDJ.Secret(xp) and xp > 0 then FDJ.db.xp[qid] = xp end
        end
    end
end

-- QUEST_LOG_UPDATE fires for almost anything (any quest, any mob kill, loot, zoning), so before
-- repainting we check whether one of our dungeon quests actually moved. Most updates stop here.
local lastSig
local sigParts = {}
local function logSignature()
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return nil end
    wipe(sigParts)
    -- reading a whole log entry makes a table each time: where the game can give just the quest's
    -- number, only our own dungeon quests are read in full
    local idAt = C_QuestLog.GetQuestIDForLogIndex
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local qid
        if idAt then
            qid = idAt(i)
            if qid and Book[qid] then
                local info = C_QuestLog.GetInfo(i)
                qid = info and not info.isHeader and info.questID
            else
                qid = nil
            end
        else
            local info = C_QuestLog.GetInfo(i)
            qid = info and not info.isHeader and info.questID
        end
        if qid and Book[qid] then
            sigParts[#sigParts + 1] = qid
            sigParts[#sigParts + 1] = (C_QuestLog.IsComplete and C_QuestLog.IsComplete(qid)) and "c" or "-"
            local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
            if ok and type(list) == "table" then
                for _, o in ipairs(list) do
                    sigParts[#sigParts + 1] = tostring(o.numFulfilled) .. "/" .. tostring(o.numRequired)
                        .. (o.finished and "f" or "") .. ":" .. tostring(o.text)
                end
            end
        end
    end
    return table.concat(sigParts, ",")
end

-- quest XP only changes when you pick a quest up or level, so the log is only re-read for it then
local xpDirty = true
local forceNext = true
local function logChanged()
    local ok, sig = pcall(logSignature)
    if not ok then sig = nil end
    if not forceNext and sig and sig == lastSig then return end
    lastSig, forceNext = sig, false
    if xpDirty then
        xpDirty = false
        cacheLogXP()
    end
    FDJ:Emit("FDJ_QUESTS")
end
local function changed()
    FDJ.Calm("questlog", 0.6, logChanged)
end
local function changedXP()
    xpDirty, forceNext = true, true
    changed()
end
local function changedForce()
    forceNext = true
    changed()
end

FDJ:On("QUEST_COMPLETE", function()
    local qid = GetQuestID and GetQuestID()
    local xp = GetRewardXP and GetRewardXP()
    if qid and Book[qid] and type(xp) == "number" and not FDJ.Secret(xp) and xp > 0 then
        FDJ.db.xp = FDJ.db.xp or {}
        FDJ.db.xp[qid] = xp
    end
end)

FDJ:On("QUEST_LOG_UPDATE", changed)
FDJ:On("QUEST_ACCEPTED", changedXP)
FDJ:On("QUEST_REMOVED", changedForce)
FDJ:On("QUEST_TURNED_IN", changedForce)
FDJ:On("PLAYER_LEVEL_UP", changedXP)
local function questData() FDJ:Emit("FDJ_QUESTS") end
FDJ:On("QUEST_DATA_LOAD_RESULT", function(qid)
    if Book[qid] then FDJ.Calm("questdata", 1, questData) end
end)

function Quests.Share(qid)
    if not Quests.InLog(qid) then
        FDJ.Print(L.SHARE_NOT_IN_LOG)
        return false
    end
    if C_QuestLog.IsPushableQuest and not C_QuestLog.IsPushableQuest(qid) then
        FDJ.Print(L.NOT_SHAREABLE)
        return false
    end
    if not FDJ.GroupChannel() then
        FDJ.Print(L.NOT_IN_GROUP)
        return false
    end
    C_QuestLog.SetSelectedQuest(qid)
    QuestLogPushQuest()
    return true
end
