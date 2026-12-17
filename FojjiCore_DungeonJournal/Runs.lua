local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Runs = {}
FDJ.Runs = Runs

local L = FDJ.L
local STALE = 3 * 3600
local lastAlert = {}

local function run()
    return FDJ.char.run
end

function Runs.Killed(boss)
    if boss.trash then return false end
    local kills = run().kills[boss.dungeon.key]
    return kills and kills[boss.index] ~= nil
end

function Runs.Count(d)
    local kills, n = run().kills[d.key], 0
    if kills then
        for _ in pairs(kills) do n = n + 1 end
    end
    return n
end

function Runs.Reset(silent)
    local r = run()
    r.kills = {}
    r.last = 0
    FDJ:Emit("FDJ_KILLS")
    if not silent then FDJ.Print(L.RUN_RESET) end
end

-- Several wings share one instance (Dire Maul, Scarlet Monastery...). A boss
-- pulled or killed tells us which wing the group is in, so everything that
-- shows "the dungeon you're in" follows along.
local function nowIn(d)
    if not d or not FDJ.char or FDJ.char.lastDungeon == d.key then return end
    local _, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    local list = FDJ.ByInstance[instanceID]
    FDJ.char.lastDungeon = d.key
    if not list or #list < 2 then return end
    for _, other in ipairs(list) do
        if other == d then FDJ:Emit("FDJ_ENTERED", d) return end
    end
end

function Runs.Mark(boss)
    if not boss or boss.trash then return end
    nowIn(boss.dungeon)
    if Runs.Killed(boss) then return end
    local r = run()
    local key = boss.dungeon.key
    r.kills[key] = r.kills[key] or {}
    r.kills[key][boss.index] = time()
    r.last = time()
    FDJ:Emit("FDJ_KILLS")
end

local function hereBosses()
    local _, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    return FDJ.ByInstance[instanceID] or {}
end

local function bossByName(name)
    if type(name) ~= "string" or FDJ.Secret(name) then return nil end
    local function norm(s) return (s:lower():gsub("[^%w]", "")) end
    local want, loose = norm(name), nil
    for _, d in ipairs(hereBosses()) do
        for _, boss in ipairs(d.bosses) do
            if boss.n == name then return boss end
            local have = norm(boss.n)
            if have ~= "" and (have == want or want:find(have, 1, true) or have:find(want, 1, true)) then loose = loose or boss end
        end
    end
    return loose
end

local function bossByNpc(id)
    if not id then return nil end
    for _, d in ipairs(hereBosses()) do
        for _, boss in ipairs(d.bosses) do
            if boss.npc == id then return boss end
        end
    end
end

local function npcOf(unit)
    local guid = UnitGUID(unit)
    if FDJ.Secret(guid) or not guid then return nil end
    -- only the kind and the creature's number are cut out (this runs for every nameplate and mouseover)
    local kind, id = guid:match("^(%a+)%-[^%-]*%-[^%-]*%-[^%-]*%-[^%-]*%-([^%-]*)")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end

local UNITS = { "boss1", "boss2", "boss3", "boss4", "boss5", "target", "focus" }
local function bossOnScreen()
    for _, unit in ipairs(UNITS) do
        local boss = bossByNpc(npcOf(unit))
        if boss then return boss end
    end
end

-- wings with no boss near the door (Lower and Upper Blackrock Spire) are told apart
-- by the creatures you target, mouse over or fight
local wingMobs
local wingWatch = CreateFrame("Frame")
local function wingOf(unit)
    local id = npcOf(unit)
    if not id then return nil end
    local boss = bossByNpc(id)
    if boss then return boss.dungeon end
    return wingMobs and wingMobs[id]
end
wingWatch:SetScript("OnEvent", function(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
        local fighting = unit and UnitAffectingCombat(unit)
        if FDJ.Secret(fighting) or not fighting then return end
    else
        unit = event == "PLAYER_TARGET_CHANGED" and "target" or "mouseover"
    end
    local d = wingOf(unit)
    if d then nowIn(d) end
end)
local function watchWings()
    local list = hereBosses()
    wingMobs = nil
    if #list > 1 then
        for _, d in ipairs(list) do
            for _, id in ipairs(d.mobs or {}) do
                wingMobs = wingMobs or {}
                wingMobs[id] = d
            end
        end
    end
    for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED" }) do
        if #list > 1 then wingWatch:RegisterEvent(e) else wingWatch:UnregisterEvent(e) end
    end
end
FDJ:On("PLAYER_ENTERING_WORLD", watchWings)
FDJ:On("ZONE_CHANGED_NEW_AREA", watchWings)

FDJ:On("ENCOUNTER_START", function(_, name)
    local boss = bossByName(name)
    if boss and not boss.trash then nowIn(boss.dungeon) end
end)
FDJ:On("ENCOUNTER_END", function(_, name, _, _, success)
    if success == 1 or success == true then Runs.Mark(bossByName(name) or bossOnScreen()) end
end)

function Runs.MarkName(name) Runs.Mark(bossByName(name)) end

-- the speedrun timer tracks kills by encounter, so its splits also mark bosses killed here
local srHooked
local function hookSpeedrun()
    local SR = FojjiCore and FojjiCore.Speedrun
    if srHooked or not (SR and SR.Subscribe) then return end
    srHooked = true
    SR:Subscribe(function(event, _, name)
        if event == "FOJJI_CORE_SPEEDRUN_SPLIT" and type(name) == "string" and not FDJ.Secret(name) then Runs.MarkName(name) end
    end)
end
FDJ:On("PLAYER_LOGIN", hookSpeedrun)

FDJ:On("BOSS_KILL", function(_, name)
    Runs.Mark(bossByName(name))
end)

local lootWatch = CreateFrame("Frame")
local bossNpcs
local function watchLoot()
    local _, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
    bossNpcs = nil
    if (kind == "party" or kind == "raid") and GetLootSourceInfo then
        for _, d in ipairs(FDJ.ByInstance[instanceID] or {}) do
            for _, boss in ipairs(d.bosses) do
                if boss.npc and not Runs.Killed(boss) then
                    bossNpcs = bossNpcs or {}
                    bossNpcs[boss.npc] = boss
                end
            end
        end
    end
    if bossNpcs then lootWatch:RegisterEvent("LOOT_OPENED") else lootWatch:UnregisterEvent("LOOT_OPENED") end
end
lootWatch:SetScript("OnEvent", function()
    local guid = GetLootSourceInfo(1)
    if type(guid) ~= "string" or FDJ.Secret(guid) then return end
    local id = tonumber((select(6, strsplit("-", guid))))
    local boss = id and bossNpcs and bossNpcs[id]
    if boss then Runs.Mark(boss) end
end)
FDJ:On("PLAYER_ENTERING_WORLD", watchLoot)
FDJ:On("FDJ_KILLS", watchLoot)

FDJ:On("PLAYER_ENTERING_WORLD", function()
    local _, kind, _, _, _, _, _, instanceID = GetInstanceInfo()
    if kind ~= "party" and kind ~= "raid" then return end
    local r = run()
    local stale = r.last > 0 and time() - r.last > STALE
    local here = FDJ.CurrentDungeon()
    local cleared = here and #here.bosses > 0 and Runs.Count(here) >= #here.bosses
    if r.instance ~= instanceID or stale or cleared then
        r.instance = instanceID
        if next(r.kills) then Runs.Reset(true) end
    end
    if here then
        FDJ:Emit("FDJ_ENTERED", here)
        local today = date("%Y-%m-%d")
        if FDJ.db and FDJ.db.enterHint ~= today then
            FDJ.db.enterHint = today
            C_Timer.After(3, function()
                FDJ.Print(("Type %s to open the Dungeon Journal for %s."):format(FDJ.Paint("white", "/fc dj"), FDJ.Hi(FDJ.DungeonTitle(here))))
            end)
        end
    end
end)

local resetPattern
FDJ:On("CHAT_MSG_SYSTEM", function(text)
    if type(text) ~= "string" or FDJ.Secret(text) or type(INSTANCE_RESET_SUCCESS) ~= "string" then return end
    resetPattern = resetPattern or ("^" .. INSTANCE_RESET_SUCCESS:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", ".+") .. "$")
    if text:match(resetPattern) then
        Runs.Reset(true)
        if FDJ.GroupChannel() then FDJ.Comm.Send("IR", "") end
    end
end)

FDJ:On("FDJ_COMM", function(kind)
    if kind == "IR" and next(run().kills) then Runs.Reset(true) end
end)

-- the journal only adds to and removes from the wishlist; the BiS plan is made in the BiS Manager
function FDJ.WishHint(itemID)
    return Runs.IsWished(itemID) and L.WISH_HINT_REMOVE or L.WISH_HINT_ADD
end

function Runs.PaintMark(tex, itemID)
    local wished = FDJ.char.wishes[itemID] ~= nil
    local plan = not wished and FDJ.Gear and FDJ.Gear.HasItem(itemID)
    if plan then
        tex:SetTexture(FDJ.Glyph("fc:mark-plan"))
        tex:SetVertexColor(FDJ.Kit.RGB(FDJ.Colors.accent))
    else
        tex:SetTexture(FDJ.Glyph("mark-star"))
        tex:SetVertexColor(FDJ.Kit.RGB(FDJ.Colors.amber))
    end
    tex:SetShown(plan or FDJ.char.wishes[itemID] ~= nil)
end

function Runs.IsWished(itemID)
    return FDJ.char.wishes[itemID] ~= nil
end

local function owns(itemID)
    if C_Item.GetItemCount and C_Item.GetItemCount(itemID, true) > 0 then return true end
    if GetItemCount and GetItemCount(itemID, true) > 0 then return true end
    if C_Item.IsEquippedItem and C_Item.IsEquippedItem(itemID) then return true end
    if IsEquippedItem and IsEquippedItem(itemID) then return true end
    return false
end

Runs.Owns = owns

function Runs.ToggleWish(itemID, charKey)
    local owner = charKey and FDJ.db.chars[charKey] or FDJ.char
    owner.wishes = owner.wishes or {}
    local _, link = C_Item.GetItemInfo(itemID)
    link = link or FDJ.ItemLabel(itemID)
    if owner.wishes[itemID] then
        owner.wishes[itemID] = nil
        FDJ.Print(L.WISH_REMOVED:format(link))
    else
        local ok, have = pcall(owns, itemID)
        if owner == FDJ.char and ok and have then
            FDJ.Print(L.WISH_OWNED)
            return
        end
        owner.wishes[itemID] = time()
        FDJ.Print(L.WISH_ADDED:format(link))
    end
    FDJ:Emit("FDJ_WISHES")
end

function Runs.WishCharacters()
    local list = {}
    for key, data in pairs(FDJ.db.chars) do
        if type(data) == "table" and type(data.wishes) == "table" and next(data.wishes) then
            list[#list + 1] = {
                key = key, wishes = data.wishes, class = data.class,
                name = data.name or key:match("^([^%-]+)") or key, me = key == FDJ.charKey,
            }
        end
    end
    table.sort(list, function(a, b)
        if a.me ~= b.me then return a.me end
        return a.name < b.name
    end)
    return list
end

function Runs.ClearOwned()
    local wishes = FDJ.char and FDJ.char.wishes
    if not wishes then return end
    local removed = false
    for itemID in pairs(wishes) do
        local ok, have = pcall(owns, itemID)
        if ok and have then
            wishes[itemID] = nil
            removed = true
            local _, link = C_Item.GetItemInfo(itemID)
            FDJ.Print(L.WISH_GOT:format(link or ("item:" .. itemID)))
        end
    end
    if removed then FDJ:Emit("FDJ_WISHES") end
end

local checkOwned = FDJ.BackgroundScan("wishowned", 1, 3.3, Runs.ClearOwned)
local function itemsChanged()
    local wishes = FDJ.char and FDJ.char.wishes
    if wishes and next(wishes) then checkOwned() end
end
FDJ:On("BAG_UPDATE_DELAYED", itemsChanged)
FDJ:On("PLAYER_EQUIPMENT_CHANGED", itemsChanged)

function Runs.WishSummary()
    local items, dungeons = 0, 0
    for _, d in ipairs(FDJ.Dungeons) do
        local n = Runs.WishCount(d)
        if n > 0 then
            items = items + n
            dungeons = dungeons + 1
        end
    end
    return items, dungeons
end

function Runs.WishCount(d)
    local n = 0
    for _, boss in ipairs(d.bosses) do
        for _, item in ipairs(boss.loot) do
            if Runs.IsWished(item) then n = n + 1 end
        end
    end
    return n
end

local function alert(link, itemID)
    local bis = FDJ.Gear and FDJ.Gear.HasItem(itemID)
    if bis and not FDJ.char.wishes[itemID] then
        if not FDJ.Gear.AlertFor(itemID) then return end
    elseif not FDJ:Option("alerts") then
        return
    end
    if lastAlert[itemID] and GetTime() - lastAlert[itemID] < 30 then return end
    lastAlert[itemID] = GetTime()
    local text = (FDJ.Gear and FDJ.Gear.HasItem(itemID) and L.PLAN_DROPPED or L.WISH_DROPPED):format(link)
    FDJ.Print(text)
    local planOpts = bis and FDJ.Gear.Options and FDJ.Gear.Options()
    if planOpts then
        if planOpts.alertBig and RaidNotice_AddMessage and RaidWarningFrame then
            RaidNotice_AddMessage(RaidWarningFrame, text, { r = 0.31, g = 0.82, b = 0.78 })
        end
        if FDJ.Gear.PlayAlertSound then FDJ.Gear.PlayAlertSound(planOpts.alertSound or "lsm:fojji Sonic Ring") end
        return
    end
    if RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text, { r = 0.31, g = 0.82, b = 0.78 })
    end
    if PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING, "Master") end
end

-- on the wishlist, or one of your BiS picks: alert() then follows the setting that belongs to it
-- (before, a pick that wasn't also on the wishlist never got as far as its own alert setting)
local function wanted(itemID)
    return Runs.IsWished(itemID) or (FDJ.Gear ~= nil and FDJ.Gear.HasItem ~= nil and FDJ.Gear.HasItem(itemID)) or false
end

FDJ:On("LOOT_OPENED", function()
    for slot = 1, GetNumLootItems() do
        local link = GetLootSlotLink(slot)
        local itemID = FDJ.ItemFromLink(link)
        if itemID and wanted(itemID) then alert(link, itemID) end
        if GetLootSourceInfo then
            local ok, g1, _, g2, _, g3, _, g4 = pcall(GetLootSourceInfo, slot)
            if ok then
                for _, guid in ipairs({ g1, g2, g3, g4 }) do
                    local npc = FDJ.NpcFromGUID(guid)
                    if npc and FDJ.NpcBoss[npc] then Runs.Mark(FDJ.NpcBoss[npc]) end
                end
            end
        end
    end
end)

FDJ:On("START_LOOT_ROLL", function(rollID)
    local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
    local itemID = FDJ.ItemFromLink(link)
    if itemID and wanted(itemID) then alert(link, itemID) end
end)
