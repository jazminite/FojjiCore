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

local function observed(boss)
    if not boss or boss.trash then return end
    Runs.Mark(boss)
    FDJ:Emit("FDJ_BOSS_KILLED", boss)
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
            if want ~= "" and have ~= "" and (have == want or want:find(have, 1, true) or have:find(want, 1, true)) then loose = loose or boss end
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
    if success == 1 or success == true then
        local boss = bossByName(name)
        if boss then observed(boss) else Runs.Mark(bossOnScreen()) end
    end
end)

function Runs.MarkName(name) observed(bossByName(name)) end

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
    observed(bossByName(name))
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
    if boss then observed(boss) end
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
                FDJ.Print(Addon.Tr("Type %s to open the Dungeon Journal for %s."):format(FDJ.Paint("white", "/fc dj"), FDJ.Hi(FDJ.DungeonTitle(here))))
            end)
        end
    end
end)

local resetPattern
FDJ:On("CHAT_MSG_SYSTEM", function(text)
    if type(text) ~= "string" or FDJ.Secret(text) or type(INSTANCE_RESET_SUCCESS) ~= "string" then return end
    resetPattern = resetPattern or ("^" .. INSTANCE_RESET_SUCCESS:gsub("%%1%$s", "%%s"):gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", ".+") .. "$")
    if text:match(resetPattern) then
        if FDJ.Lockouts then FDJ.Lockouts.Reset(text) end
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
    local star = tex.mark or tex
    star:SetVertexColor(FDJ.Kit.RGB(plan and FDJ.Colors.accent or FDJ.Colors.amber))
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
                    if npc and FDJ.NpcBoss[npc] then observed(FDJ.NpcBoss[npc]) end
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

local Quests = FDJ.Quests
local wing = {
    hallofthanes = { last = 261319, work = {96393,96394,96395,96403}, hand = {96395,96403} },
    ragefire = { last = 11519, work = {5723,5728,5761,5725,5722}, hand = {5722} },
    lordaeron = { last = 250657, work = {92422,92421,92401,95216,95250,95195}, hand = {95250} },
    wailing = { last = 3654, work = {914,1486,1491,962,1487} },
    deadmines = { last = 639, work = {214,166,2040,92753} },
    shadowfang = { last = 4275, work = {1013,1098,1014,78307,78261}, hand = {1098} },
    blackfathom = { last = 4829, work = {971,6565,1275,1200,6561,1199,6921,1198}, hand = {1198} },
    excavation = { last = 260326, work = {95682,95697,98815,95772,95646,95647}, hand = {95772,95647} },
    stockade = { last = 1716, work = {391,386,377,387,388,378} },
    dalaran = { last = 246020, work = {92456,92489,92458,92457,92459,96987,96988,96986,96984}, hand = {92458,92457,92459,96987} },
    gnomeregan = { last = 7800, work = {2928,2962,2904,2924,2930,2841,2929,2945}, hand = {2945,2951,2952} },
    kraul = { last = 4421, work = {1221,1144,1142,1102,1101,1109,96264,79360}, hand = {1142,1144} },
    sm_graveyard = { last = 4543, work = {1113,78676} },
    sm_library = { last = 6487, work = {1160,1049,1050,96800,1113,1048,1053} },
    sm_armory = { last = 3975, work = {1113,1048,1053} },
    downs = { last = 7358, work = {6521,3525,3341,3636,96773,97196,93604}, hand = {3523,3525} },
    sm_cathedral = { last = 3977, work = {1113,1048,1053} },
    drowned = { last = 260243, work = {95775,95776,96774,95787,95788,97130,95789,95791} },
    uldaman = { last = 2748, work = {2418,709,2240,1139,17,2202,2339,2204,2201,1956} },
    zulfarrak = { last = 7267, work = {2865,3042,2846,2768,2991,3527,2770,2936,96770,96775} },
    kroldok = { last = 258968, work = {94975,94968,94972,94982,94983,94984,96771} },
    maraudon = { last = 12201, work = {7067,7028,7029,7041,7044,7046,7064,7065,93404,96776}, hand = {7044,7046} },
    alcaz = { last = 255702, work = {95262,96381,96772,96335,95309,95454,96332,96334,96377,96376,96379,95285}, hand = {96335,95309,95454,96369} },
    sunken = { last = 5709, work = {1446,3528,3446,3447,4146,3373,4143,9053,8232,8253,8418,8257,8236,8413,8422,8425}, hand = {3446,3447} },
    brd = { last = 9019, work = {3802,4081,4136,7201,3907,4263,4003,4082,4126,4134,4123,4286,4282,4322,4362,4024,4132,4121,4063,9015,7848,97197},
        hand = {3802,4003,4083,4201,4282,4362,7604,4295} },
    dm_east = { last = 11492, work = {7488,7489,7441,7463,5526,96076} },
    lbrs = { last = 9568, work = {4788,4981,4982,5001,4862,4729,4701,4724,5081,4866,4867,98325,4903,4742,8966,8989},
        hand = {4981,4982,5001,4742,4743,4867} },
    dm_north = { last = 11501, work = {7429,5525,8949,96076}, hand = {5518,5519,1193,7429,5525,5528,1318,7703} },
    dm_west = { last = 11486, work = {7461,1318,8967,8990,98830,7481,7482,7643,7703,7631,96076},
        hand = {7461,7498,7499,7500,7501,7502,7503,7504,7505,7506,7507,8948,8949,8950,98830,7643,7631} },
    blackmaw = { last = 247234, work = {97173,97198,92069,97327,92344,92343,92065,92066,92067,96246,99187}, hand = {92067} },
    shaper = { last = 261809, work = {95924,95925,95928,95926,97049,95790} },
    scholomance = { last = 1853, work = {5341,5343,5529,5382,5384,5515,4771,5466,8969,8992,7629,7647,7668}, hand = {7647} },
    strat_live = { last = 10812, work = {5848,5251,5214,5282,8968,8991,5122}, hand = {5122} },
    strat_undead = { last = 10440, work = {5125,5243,5213,5463,8945,5263,5212,6163}, hand = {5125,5463,8945} },
    ubrs = { last = 10363, work = {6502,6602,4974,5102,5127,4764,4768,4734,4735,8995,7761}, hand = {7761} },
}

local function objectiveHere(d, id, text)
    if id ~= 1048 and id ~= 1053 then return true end
    for _, b in ipairs(d.bosses) do
        if text:find(b.n, 1, true) then return true end
    end
end

local secret = FDJ.Secret
local function needs(o)
    if secret(o) or type(o) ~= "table" or secret(o.finished) or o.finished or secret(o.text) or type(o.text) ~= "string" or o.text == "" then return end
    local have, need = o.numFulfilled, o.numRequired
    if secret(have) or secret(need) or secret(o.type) then return end
    if type(have) == "number" and type(need) == "number" and need > 0 then
        if have >= need then return end
        local text = o.text:gsub("%s*%d+%s*/%s*%d+%s*$", ""):gsub("%s*:%s*$", ""):gsub("%s*：%s*$", "")
        return text, have .. "/" .. need
    end
    if o.finished == false then return o.text end
end

local function checkQuest(d, id, hand)
    local q = FDJ.QuestBook[id]
    if not q then return end
    local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id)
    if secret(index) or type(index) ~= "number" or index < 1 then return end
    local done = C_QuestLog.IsQuestFlaggedCompleted(id)
    local ready = C_QuestLog.IsComplete and C_QuestLog.IsComplete(id)
    local failed = C_QuestLog.IsFailed and C_QuestLog.IsFailed(id)
    if secret(done) or secret(ready) or secret(failed) or done or failed then return end
    if hand then
        if ready and (q.endBy or q.by) then
            return { qid = id, title = Quests.Title(id), detail = Addon.Tr("Hand in to %s"):format(q.endBy or q.by), turn = true }
        end
        return
    end
    if ready then return end
    local goals = Quests.Objectives(id)
    if not goals then return end
    local entry
    for _, o in ipairs(goals) do
        local text, progress = needs(o)
        if text and text ~= "" and objectiveHere(d, id, text) then
            local item = o.type == "item"
            if not entry then entry = { qid = id, title = Quests.Title(id), lines = {} } end
            if not entry.detail or item and not entry.item then
                entry.detail, entry.progress, entry.item = text, progress, item
            end
            entry.lines[#entry.lines + 1] = o.text
        end
    end
    return entry
end

local function wishlistItem(id)
    if not Runs.IsWished(id) then return false end
    local ok, owned = pcall(Runs.Owns, id)
    return ok and not owned
end

local function checklist(d)
    local result, todo = {}, wing[d.key]
    for _, id in ipairs(todo.work) do
        local entry = checkQuest(d, id, false)
        if entry then result[#result + 1] = entry end
    end
    table.sort(result, function(a, b)
        if a.item ~= b.item then return a.item end
        return a.qid < b.qid
    end)
    if todo.hand then
        for _, id in ipairs(todo.hand) do
            local entry = checkQuest(d, id, true)
            if entry then result[#result + 1] = entry end
        end
    end
    if FDJ.char.wishes and next(FDJ.char.wishes) then
        for _, b in ipairs(d.bosses) do
            if not b.rare and not Runs.Killed(b) then
                local entry
                for _, item in ipairs(b.loot) do
                    if wishlistItem(item) then
                        if not entry then
                            entry = { boss = b, title = b.n, detail = FDJ.L.WISHLIST .. "  ·  " .. Addon.Tr("No kill recorded"), items = {} }
                            result[#result + 1] = entry
                        end
                        entry.items[#entry.items + 1] = item
                    end
                end
            end
        end
    end
    return result
end

local C = FDJ.Colors
local ROW = 44
local panel, active, pending, grace, watch
local seen = {}

local function dismiss()
    pending, active, grace = nil, nil, nil
    if watch then watch:UnregisterAllEvents() end
    if panel then panel:Hide() end
end

local function makeRow(parent)
    local K = FDJ.Kit
    local r = K.Row(parent, ROW)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 8, 0)
    r.star = K.Glyph(r, "gui-star", 16, C.amber)
    r.star:SetPoint("CENTER", r.icon)
    local go = K.Glyph(r, "fc:icon-chevron-right", 12, C.muted)
    go:SetPoint("RIGHT", -1, 0)
    r.total = K.Text(r, "small", C.info, "RIGHT")
    r.total:SetPoint("RIGHT", go, "LEFT", -6, 0)
    r.title = K.Text(r, "small", C.white)
    r.title:SetPoint("TOPLEFT", 37, -7)
    r.title:SetWordWrap(true)
    r.title:SetNonSpaceWrap(true)
    r.note = K.Text(r, "tiny", C.muted)
    r.note:SetPoint("BOTTOMLEFT", 37, 7)
    r.note:SetWordWrap(true)
    r.note:SetNonSpaceWrap(true)
    r:SetScript("OnClick", function(self)
        if not active or FDJ.InCombat() then return end
        K.HideTip()
        if self.entry.boss then
            FDJ.Journal.Open(active, "overview", self.entry.boss)
        else
            FDJ.Journal.OpenQuest(active, self.entry.qid)
        end
    end)
    r:SetScript("OnEnter", function(self)
        self:Hover(true)
        go:SetVertexColor(K.RGB(C.accent))
        local e = self.entry
        local body = e.lines or e.detail
        if e.items then
            body = {}
            for _, item in ipairs(e.items) do body[#body + 1] = FDJ.ItemLabel(item) end
        end
        K.Tip(self, e.title, body)
    end)
    r:SetScript("OnLeave", function(self)
        self:Hover(false)
        go:SetVertexColor(K.RGB(C.muted))
        K.HideTip()
    end)
    r:SetScript("OnHide", function(self)
        self:Hover(false)
        go:SetVertexColor(K.RGB(C.muted))
        if GameTooltip:IsOwned(self) then K.HideTip() end
    end)
    return r
end

local function buildChecklist()
    FDJ.SyncTheme()
    local K = FDJ.Kit
    local f = FDJ.NewFrame("Frame", "FojjiCoreDungeonDeparture", UIParent)
    f:Hide()
    f:SetSize(328, 100)
    f:SetFrameStrata("MEDIUM")
    f:EnableMouse(true)
    f:SetMovable(true)
    Addon.FreeWindow(f)
    f:SetPoint("TOP", UIParent, "TOP", 0, -96)
    K.Fill(f, C.frame, 0.97)
    K.Edge(f, C.border)
    local head = FDJ.NewFrame("Button", nil, f)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(42)
    K.Fill(head, C.header)
    K.Gradient(head, "HORIZONTAL", C.accent, 0.14, 0, "BACKGROUND", 1):SetAllPoints()
    K.Line(head, "LEFT", C.accent, 1, 0, 2)
    K.Line(head, "BOTTOM", C.borderDim)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() f:StartMoving() end)
    local function stop() f:StopMovingOrSizing() K.Snap(f) end
    head:SetScript("OnDragStop", stop)
    head:SetScript("OnHide", function() f:StopMovingOrSizing() end)
    K.Glyph(head, "ui-book", 18, C.accent):SetPoint("LEFT", 12, 0)
    local title = K.Text(head, "small", C.white)
    title:SetPoint("TOPLEFT", 39, -6)
    title:SetText("Before you leave")
    f.dungeon = K.Text(head, "tiny", C.muted)
    f.dungeon:SetPoint("BOTTOMLEFT", 39, 6)
    f.dungeon:SetWidth(218)
    local x = K.CloseButton(head, dismiss)
    f.close = x
    x:SetPoint("RIGHT", -4, 0)
    f.total = K.Text(head, "small", C.accent, "RIGHT")
    f.total:SetPoint("RIGHT", x, "LEFT", -6, 0)
    f.scroll = K.Scroller(f)
    f.scroll:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 3, 0)
    f.scroll:SetPoint("BOTTOMRIGHT", -3, 2)
    f.rows = K.Pool(function() return makeRow(f.scroll.content) end)
    return f
end

local function paint(entries)
    panel = panel or buildChecklist()
    local f = panel
    f.dungeon:SetText(FDJ.DungeonTitle(active))
    f.total:SetText(#entries > 1 and #entries or "")
    f.rows:Reset()
    local y = 0
    local width = f:GetWidth() - 16
    for i, e in ipairs(entries) do
        local r = f.rows:Get()
        r.entry = e
        r:SetPoint("TOPLEFT", 0, -y)
        r:SetWidth(width)
        r.rule:SetShown(i < #entries)
        r.star:SetShown(e.boss ~= nil)
        r.icon:SetShown(not e.boss)
        if not e.boss then
            local need = e.item and FDJ.QuestBook[e.qid].need
            local tex = need and #need == 1 and C_Item.GetItemIconByID and C_Item.GetItemIconByID(need[1])
            if tex then
                r.icon:SetTexture(tex)
                r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            else
                r.icon:SetTexCoord(0, 1, 0, 1)
                Quests.PaintIcon(r.icon, e.turn and Quests.Style.ready or Quests.Style.active, 20)
            end
        end
        r.total:SetText(e.progress or "")
        local room = width - 60 - (e.progress and r.total:GetStringWidth() + 7 or 0)
        r.title:SetWidth(room)
        r.note:SetWidth(room)
        r.title:SetText(e.title)
        r.note:SetTone(e.turn and C.warn or C.muted)
        local extra = e.lines and #e.lines - 1 or 0
        r.note:SetText(extra > 0 and not e.boss and (e.detail .. "  ·  +" .. extra) or e.detail)
        local height = math.max(ROW, math.ceil(r.title:GetStringHeight() + r.note:GetStringHeight()) + 17)
        r:SetHeight(height)
        y = y + height
    end
    f:SetHeight(46 + math.min(ROW * 4, y))
    f.scroll:SetContentHeight(y)
    if not f:IsShown() then f.scroll:To(0) f:Show() end
    FDJ.Kit.Snap(f)
end

local function refresh()
    if not active or pending then return end
    if not FDJ:Option("beforeLeaving") or FDJ.CurrentDungeon() ~= active then dismiss() return end
    if FDJ.InCombat() then return end
    local dead = UnitIsDeadOrGhost("player")
    if secret(dead) or dead then return end
    local entries = checklist(active)
    if #entries > 0 then
        grace = nil
        paint(entries)
    elseif not grace then
        if panel then panel:Hide() end
        local wait = {}
        grace = wait
        C_Timer.After(4, function()
            if grace == wait then dismiss() end
        end)
    end
end

local function schedule()
    if active and not pending and not FDJ.InCombat() then FDJ.Debounce("beforeLeaving", 0.2, refresh) end
end

local function monitor()
    if not watch then
        watch = CreateFrame("Frame")
        watch:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_LEAVING_WORLD" then
                dismiss()
            elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_DEAD" then
                if panel then panel:Hide() end
            else
                schedule()
            end
        end)
    end
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_LEAVING_WORLD" }) do
        pcall(watch.RegisterEvent, watch, event)
    end
end

FDJ:On("FDJ_BOSS_KILLED", function(boss)
    local d = boss.dungeon
    local spec = wing[d.key]
    if not spec or boss.npc ~= spec.last or seen[d] or not FDJ:Option("beforeLeaving") then return end
    if FDJ.CurrentDungeon() ~= d then return end
    seen[d] = true
    dismiss()
    active = d
    monitor()
    local visit = {}
    pending = visit
    C_Timer.After(2, function()
        if pending ~= visit then return end
        pending = nil
        refresh()
    end)
end)

FDJ:On("FDJ_KILLS", function()
    if not next(seen) then return end
    if FDJ.char and not next(FDJ.char.run.kills) then
        wipe(seen)
        dismiss()
    else
        schedule()
    end
end)
FDJ:On("FDJ_QUESTS", schedule)
FDJ:On("FDJ_WISHES", schedule)
FDJ:On("PLAYER_ENTERING_WORLD", function()
    if not next(seen) then return end
    local d = FDJ.CurrentDungeon()
    if not d or not seen[d] then wipe(seen) end
    if active and d ~= active then dismiss() end
end)
FDJ:On("FDJ_ENTERED", function(d)
    if active and active ~= d then dismiss() end
end)
FDJ:On("FDJ_OPTION", function(k)
    if k == "beforeLeaving" and not FDJ:Option(k) then dismiss() end
end)
