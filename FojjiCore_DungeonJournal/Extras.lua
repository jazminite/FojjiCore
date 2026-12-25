local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L

local function addSources(tooltip, itemID)
    local sources = FDJ.LootSources[itemID]
    local needs = FDJ.QuestNeeds[itemID]
    local reward = FDJ.Gear and FDJ.Gear.QuestFor and FDJ.Gear.QuestFor(itemID)
    local g, rank
    if FDJ.Gear then g, rank = FDJ.Gear.ForTooltip(itemID) end
    local wished = FDJ.char and FDJ.char.wishes[itemID]
    if not sources and not needs and not reward and not g and not wished then return end
    tooltip:AddLine(" ")
    tooltip:AddLine(("|T%s:12:12:0:0|t %s"):format(FDJ.icon, FDJ.Paint("accent", "Dungeon Journal")))
    if reward and not sources then
        tooltip:AddLine(L.PLAN_QUEST_SHORT:format(FDJ.Q(reward.t)), C.text[1], C.text[2], C.text[3])
    end
    for i, src in ipairs(sources or {}) do
        if i > 3 then
            tooltip:AddLine(FDJ.Paint("dim", L.MORE_SOURCES:format(#sources - 3)))
            break
        end
        local boss = src.boss
        tooltip:AddDoubleLine(boss.n .. FDJ.Paint("dim", "  " .. FDJ.DungeonTitle(boss.dungeon)),
            src.odds and (src.odds .. "%") or "", C.text[1], C.text[2], C.text[3], C.muted[1], C.muted[2], C.muted[3])
    end
    local told, lines = {}, 0
    for _, qid in ipairs(needs or {}) do
        local title = FDJ.Quests.Title(qid)
        if lines < 2 and not told[title] then
            told[title], lines = true, lines + 1
            tooltip:AddLine(L.NEEDED_FOR:format(FDJ.Q(title)), C.muted[1], C.muted[2], C.muted[3])
        end
    end
    if g then
        local a = C.accent
        local mark = ("|T%s:13:13:0:0:64:64:0:64:0:64:%d:%d:%d|t "):format(FDJ.Glyph("fc:mark-plan"), math.floor(a[1] * 255), math.floor(a[2] * 255), math.floor(a[3] * 255))
        local label = FDJ.Gear.SlotName(g)
        if rank > #g.slots then label = label .. "  (" .. L.PLAN_BACKUP .. ")" end
        local sets = FDJ.Gear.SetsWith and FDJ.Gear.SetsWith(itemID) or {}
        local names = #sets > 0 and table.concat(sets, ", ") or L.PLAN_MARK
        tooltip:AddLine(mark .. FDJ.Paint("accent", L.ON_BIS:format(names, label)))
    elseif wished then
        tooltip:AddLine(FDJ.Paint("amber", L.ON_WISHLIST))
    end
end

local function reload()
    if ReloadUI then ReloadUI() elseif C_UI and C_UI.Reload then C_UI.Reload() end
end

function FDJ:Shutdown()
    if self.WorldLayer and self.WorldLayer.route and self.WorldLayer.ShowRoute then pcall(self.WorldLayer.ShowRoute, nil) end
    self.off = true
    self.hub:UnregisterAllEvents()
    for _, fn in ipairs({
        self.Dock and self.Dock.Apply,
        self.InstanceMap and self.InstanceMap.Update,
        self.WorldLayer and self.WorldLayer.Refresh,
        self.Pocket and self.Pocket.Apply,
        self.SpellRanks and self.SpellRanks.HideAll,
        self.Journal and self.Journal.HideWindow,
        self.GoldRate and self.GoldRate.Stop,
    }) do
        pcall(fn)
    end
    SLASH_FOJJICOREDJ1 = "/fdj"
    SlashCmdList.FOJJICOREDJ = function(msg)
        local cmd = (msg or ""):lower():match("^%s*(%S*)")
        if cmd == "on" or cmd == "enable" then FDJ:SetEnabled(true) else FDJ.Print("The Dungeon Journal is turned off. |cffffffff/fc dj on|r turns it back on.") end
    end
end

function FDJ:SetEnabled(on)
    if not self.db then self:LoadStore() end
    on = on and true or false
    self.db.options.enabled = on
    if on and self.off then
        self.reloadPending = true
        FDJ.Print("Dungeon Journal turned on - reload to load it.")
    elseif not on and not self.off then
        self:Shutdown()
        self.reloadPending = true
        FDJ.Print("Dungeon Journal turned off. Reload to unload it completely (/fc dj on turns it back on).")
    end
    if self.settingsRefresh then self.settingsRefresh() end
end

function FDJ:Enabled()
    return not self.off and not (self.db and self.db.options.enabled == false)
end

local MAP_KEYS = { "entrances", "instanceMap", "mapButton", "routesButton", "dock" }
function FDJ:MapOff()
    for _, key in ipairs(MAP_KEYS) do self:SetOption(key, false) end
    if self.Dock and self.Dock.Close then pcall(self.Dock.Close) end
end
function FDJ:MapAnyOn()
    for _, key in ipairs(MAP_KEYS) do if self.opt and self.opt[key] ~= false then return true end end
    return false
end

if Addon.Tooltips then
    Addon.Tooltips.Register({ key = "djSources", group = "Items", order = 30, label = "Item drop location",
        get = function() return FDJ.db and FDJ:Option("tooltips") end, set = function(on) FDJ:SetOption("tooltips", on) end })
end

local function hookTooltips()
    if not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType) then return end
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        if not FDJ:Option("tooltips") or tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
        local itemID = data and data.id
        if type(itemID) ~= "number" or FDJ.Secret(itemID) then return end
        pcall(addSources, tooltip, itemID)
    end)
end

local function offer(o)
    local route = o.route
    Kit.Toast(L.ROUTE_OFFER:format(FDJ.Paint("accent", o.sender), FDJ.Hi(route.name), FDJ.Routes.Summary(route)), {
        { L.SAVE, function()
            local saved = FDJ.Routes.Adopt(route)
            FDJ.Print(L.IMPORTED:format(FDJ.Hi(saved.name)))
        end },
        { L.SAVE_VIEW, function()
            local saved = FDJ.Routes.Adopt(route)
            FDJ.Journal.ShowRoute(saved, false)
        end },
    })
end

local function restore()
    Kit.TextWindow(L.RESTORE, "", function(text)
        local ok, result = FDJ:RestoreBackup(text)
        if not ok then
            FDJ.Print(FDJ.Routes.ErrorText(result))
            return false
        end
        FDJ.Print(L.RESTORED:format(FDJ.Hi(result)))
        return true
    end, L.RESTORE_HINT)
end
FDJ.RestoreDialog = restore

local function findMaps(query)
    query = (query or ""):lower()
    if query == "" or not (C_Map and C_Map.GetMapInfo) then
        FDJ.Print("Usage: |cffffffff/fc dj findmap <name>|r, e.g. /fc dj findmap hyjal")
        return
    end
    local function describe(mapID, info)
        local parent = info.parentMapID and C_Map.GetMapInfo(info.parentMapID)
        local line = ("%d  %s  type=%s  parent=%s (%s)"):format(mapID, tostring(info.name), tostring(info.mapType),
            tostring(info.parentMapID), parent and parent.name or "?")
        local group = C_Map.GetMapGroupID and C_Map.GetMapGroupID(mapID)
        if group and C_Map.GetMapGroupMembersInfo then
            local floors = {}
            for _, m in ipairs(C_Map.GetMapGroupMembersInfo(group) or {}) do
                floors[#floors + 1] = m.mapID .. "=" .. tostring(m.name)
            end
            line = line .. "  floors: " .. table.concat(floors, ", ")
        end
        return line
    end
    local root = tonumber(query)
    if root then
        local out = {}
        for _, c in ipairs(C_Map.GetMapChildrenInfo and C_Map.GetMapChildrenInfo(root, nil, true) or {}) do
            out[#out + 1] = describe(c.mapID, c)
        end
        if #out == 0 then FDJ.Print("No maps inside " .. root .. ".") return end
        Kit.TextWindow("Maps inside " .. root, table.concat(out, "\n"), nil, "Copy this and send it over")
        return
    end
    local instances = query == "instances"
    FDJ.Print("Searching maps for \"" .. query .. "\"...")
    local found, id, last = {}, 1, 12000
    local function step()
        local stop = math.min(id + 400, last)
        for mapID = id, stop do
            local info = C_Map.GetMapInfo(mapID)
            local name = info and info.name
            local hit
            if not FDJ.Secret(name) and name then
                if instances then
                    hit = mapID >= 2400 and (info.mapType == 4 or info.mapType == 5 or info.mapType == 6)
                else
                    hit = name:lower():find(query, 1, true)
                end
            end
            if hit then found[#found + 1] = describe(mapID, info) end
        end
        id = stop + 1
        if id <= last then
            C_Timer.After(0, step)
        elseif #found == 0 then
            FDJ.Print("No maps found for \"" .. query .. "\".")
        else
            Kit.TextWindow("Maps: " .. query, table.concat(found, "\n"), nil, "Copy this and send it over")
        end
    end
    step()
end

local function raidNotes()
    FDJ.db.raidNotes = FDJ.db.raidNotes or {}
    return FDJ.db.raidNotes
end
local function keepNote(line)
    local list = raidNotes()
    for _, old in ipairs(list) do if old == line then FDJ.Print(line) return end end
    list[#list + 1] = line
    FDJ.Print(line)
end
local faceModel
local function noteFace()
    if not (UnitExists and UnitExists("target")) then
        FDJ.Print("Target the boss, then type |cffffffff/fc dj face|r.")
        return
    end
    local name, level, guid = UnitName("target"), UnitLevel("target"), UnitGUID("target")
    if FDJ.Secret(name) or FDJ.Secret(guid) or FDJ.Secret(level) or type(name) ~= "string" or type(guid) ~= "string" then
        FDJ.Print("The game is hiding this target's details right now. Try again out of combat.")
        return
    end
    local _, _, _, _, _, npc = strsplit("-", guid)
    npc = tonumber(npc)
    if not faceModel then
        local ok, model = pcall(CreateFrame, "PlayerModel", nil, UIParent)
        if ok and model then
            model:SetSize(4, 4)
            model:SetPoint("BOTTOMRIGHT", UIParent, "TOPLEFT", -40, 40)
            faceModel = model
        end
    end
    local function finish(display)
        if type(display) ~= "number" or FDJ.Secret(display) or display <= 0 then display = nil end
        keepNote(("boss; %s; level %s; npc %s; display %s"):format(name, (type(level) == "number" and level > 0) and tostring(level) or "??",
            npc and tostring(npc) or "?", display and tostring(display) or "?"))
    end
    if not (faceModel and faceModel.SetUnit and faceModel.GetDisplayInfo) then finish(nil) return end
    faceModel:Show()
    local set = pcall(faceModel.SetUnit, faceModel, "target")
    if not set then faceModel:Hide() finish(nil) return end
    C_Timer.After(0.4, function()
        local ok, display = pcall(faceModel.GetDisplayInfo, faceModel)
        if faceModel.ClearModel then pcall(faceModel.ClearModel, faceModel) end
        faceModel:Hide()
        finish(ok and display or nil)
    end)
end
local function noteLoot()
    local n = GetNumLootItems and GetNumLootItems() or 0
    if n == 0 or not GetLootSlotLink then
        FDJ.Print("Open the boss's loot window, then type |cffffffff/fc dj loot|r.")
        return
    end
    local from = UnitExists and UnitExists("target") and UnitName("target") or nil
    if type(from) ~= "string" or FDJ.Secret(from) then from = "?" end
    local found = 0
    for i = 1, n do
        local link = GetLootSlotLink(i)
        if type(link) == "string" and not FDJ.Secret(link) then
            local id = tonumber(link:match("item:(%d+)"))
            local item = link:match("%[(.-)%]")
            if id then
                found = found + 1
                keepNote(("loot; %s; item %d; %s"):format(from, id, item or "?"))
            end
        end
    end
    if found == 0 then FDJ.Print("No items in the loot window.") end
end
local function showNotes(arg)
    if arg == "clear" then
        FDJ.db.raidNotes = {}
        FDJ.Print("Raid notes cleared.")
        return
    end
    local list = raidNotes()
    if #list == 0 then
        FDJ.Print("No raid notes yet.")
        return
    end
    local K = Addon.UIKit
    if K and K.CopyBox then K.CopyBox("Raid notes", table.concat(list, "\n"), nil, true) else for _, line in ipairs(list) do FDJ.Print(line) end end
end

local function slash(msg)
    local cmd = (msg or ""):lower():match("^%s*(%S*)")
    if cmd == "" then
        FDJ.Journal.Toggle()
    elseif cmd == "map" then
        FDJ.db.options.dockOpen = true
        local d = FDJ.SuggestedDungeon()
        FDJ:Emit("FDJ_DOCK_DUNGEON", d)
        FDJ.Pins.OpenMap(FDJ.ZoneMap(d.zone))
    elseif cmd == "gold" then
        local G, Lev = FDJ.GoldRate, Addon.Levelling
        if G and Lev then
            if not G.Enabled() then G.SetMode("always") end
            if Lev.ShowGold then Lev.ShowGold() else Lev.Show("XP") end
        end
    elseif cmd == "quests" then
        FDJ.Journal.Open(FDJ.SuggestedDungeon(), "quests")
    elseif cmd == "import" then
        FDJ.RouteList.ImportDialog(function(route) FDJ.Journal.ShowRoute(route, false) end)
    elseif cmd == "backup" then
        FDJ.ShowBackup()
    elseif cmd == "restore" then
        restore()
    elseif cmd == "sync" then
        FDJ.Party.Request()
    elseif (cmd == "spells" or cmd == "ranks") and FDJ.SpellRanks then
        FDJ.SpellRanks.SetEnabled(not FDJ.SpellRanks.Enabled())
    elseif cmd == "bars" and FDJ.SpellRanks then
        local spell = (msg or ""):match("^%s*%S+%s+(.+)$")
        if spell then FDJ.SpellRanks.Explain(spell) else FDJ.SpellRanks.CheckBars() end
    elseif cmd == "spellcheck" and FDJ.SpellRanks and FDJ.SpellRanks.CheckData then
        FDJ.SpellRanks.CheckData((msg or ""):match("^%s*%S+%s+(.+)$"))
    elseif cmd == "findspell" and FDJ.SpellRanks and FDJ.SpellRanks.FindSpells then
        FDJ.SpellRanks.FindSpells((msg or ""):match("^%s*%S+%s+(.+)$"))
    elseif cmd == "xpcheck" and FDJ.Levelling and FDJ.Levelling.Check then
        FDJ.Levelling.Check()
    elseif cmd == "xp" and FDJ.Levelling then
        FDJ.Levelling.Toggle("XP")
    elseif (cmd == "camp" or cmd == "campfire" or cmd == "campfires") and FDJ.Levelling then
        FDJ.Levelling.Toggle("Camp")
    elseif cmd == "bar" then
        FDJ.Pocket.ToggleShown()
    elseif cmd == "findmap" then
        findMaps((msg or ""):match("^%s*%S+%s+(.+)$"))
    elseif cmd == "face" then
        noteFace()
    elseif cmd == "loot" then
        noteLoot()
    elseif cmd == "notes" then
        showNotes((msg or ""):lower():match("^%s*%S+%s+(%S+)"))
    elseif cmd == "findscreen" then
        local name = (msg or ""):match("^%s*%S+%s+(%S+)%s*$")
        local J = FDJ.Journal
        if not (J and J.ScreenFile) then return end
        if name then
            local id = J.ScreenFile(name) or J.ScreenFile("camelot160/main/" .. name)
            FDJ.Print(name .. ": " .. (id and ("found, file " .. id) or "not found"))
        else
            for _, d in ipairs(FDJ.Raids or {}) do
                local hit = J.RaidScreen(d)
                FDJ.Print(d.name .. ": " .. (hit and (hit.name .. ", file " .. hit.id) or "no loading screen found"))
            end
        end
    elseif cmd == "sharepin" or cmd == "pin" then
        FDJ.Pins.Share()
    elseif cmd == "reset" then
        FDJ.Runs.Reset()
    elseif cmd == "settings" or cmd == "options" or cmd == "config" then
        FDJ.Journal.Settings()
    elseif cmd == "off" or cmd == "disable" or cmd == "on" or cmd == "enable" then
        FDJ.Print("Turn the Dungeon Journal on or off under /fc -> Modules.")
    else
        FDJ.Print(L.COMMANDS)
        for _, line in ipairs(L.HELP_LINES) do
            DEFAULT_CHAT_FRAME:AddMessage("    " .. FDJ.Paint("accent", line[1]) .. FDJ.Paint("dim", "  " .. line[2]))
        end
    end
end

function Addon.EmbedDungeonJournal(page, top)
    local frame = CreateFrame("Frame", nil, page)
    frame:SetPoint("TOPLEFT", 0, top or -54)
    frame:SetPoint("BOTTOMRIGHT", 0, 0)
    FDJ.Journal.Embed(frame)
    return frame
end

function Addon.CreateDungeonJournalPage(page, UI)
    FDJ.SyncTheme()
    local K = Addon.UIKit
    local g = K.Grid(page, -50, UI)
    local function opt(key) return function() return FDJ.opt and FDJ.opt[key] end end
    local function setOpt(key) return function(v) FDJ:SetOption(key, v) end end

    g:Section("Journal")
    g:Toggle("Open the journal at a dungeon for my level", opt("autoDungeon"), setOpt("autoDungeon"),
        "Suggests a dungeon each level. At 60 the journal starts on the list. Your selection is remembered until you level up.")
    g:Column()
    local keyRow = g:Button("Key to open it", "", function()
        if FojjiCore and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("keybinds") end
    end, 120, "Click to change it on the Keybindings page.", "icon-key")

    g:Section("World map")
    g:Toggle("Show dungeon entrances", opt("entrances"), setOpt("entrances"))
    g:Toggle("Show the dock on the world map", opt("dock"), setOpt("dock"))
    g:Toggle("Dock follows the zone I'm viewing", opt("dockFollow"), setOpt("dockFollow"))
    g:Button("Hide everything FojjiCore adds to the map", "Hide all", function() FDJ:MapOff() end, 120, nil, "icon-eye")
    g:Column()
    g:Toggle("Show the dungeon map inside dungeons", opt("instanceMap"), setOpt("instanceMap"))
    g:Toggle("Show the dungeon map button", opt("mapButton"), setOpt("mapButton"))
    g:Toggle("Show the routes button", opt("routesButton"), setOpt("routesButton"))

    g:Section("Popout bar")
    -- the same as the Group XP window's setting: when it shows, plus an eye to show or hide it right now
    local WHEN = { "always", "group", "dungeon", "never" }
    local barRow = g:Segment("Show the bar", { L.POCKET_ALWAYS, L.POCKET_GROUP, L.POCKET_DUNGEON, L.POCKET_NEVER },
        function()
            local w = FDJ.opt and FDJ.opt.pocketWhen or "dungeon"
            for i, k in ipairs(WHEN) do if k == w then return i end end
            return 3
        end,
        function(i) FDJ:SetOption("pocketWhen", WHEN[i]) end, 320)
    if FDJ.Pocket and FDJ.Pocket.ToggleShown then
        local eye = K.Button(barRow, "", 28, 28, nil, "icon-eye")
        eye:SetPoint("RIGHT", barRow.control, "LEFT", -6, 0)
        barRow.label:SetPoint("RIGHT", eye, "LEFT", -8, 0)
        local function paintEye()
            local shown = FDJ.Pocket.IsShown and FDJ.Pocket.IsShown()
            eye:SetKind(shown and "primary" or "ghost")
        end
        eye:SetScript("OnClick", function()
            FDJ.Pocket.ToggleShown()
            C_Timer.After(0.05, function() paintEye() g:Refresh() end)
        end)
        K.Tip(eye, "Show it now", "Shows or hides the bar right now.")
        g.refresh[#g.refresh + 1] = paintEye
    end
    g:Toggle(L.POCKET_ANCHOR, opt("pocketAnchor"), setOpt("pocketAnchor"))
    g:Column()
    local DIR = { "up", "down" }
    g:Segment("Popout grow direction", { L.POCKET_UP, L.POCKET_DOWN },
        function() return (FDJ.opt and FDJ.opt.pocketDir) == "down" and 2 or 1 end,
        function(i) FDJ:SetOption("pocketDir", DIR[i]) end, 160)

    g:Section("Loot and party")
    g:Toggle("Alert me when a wishlist item drops", opt("alerts"), setOpt("alerts"))
    g:Column()
    g:Toggle("Share my quest progress with my party", opt("partySync"), setOpt("partySync"))
    g:Toggle("Share my clear times with my guild", opt("clearShare"), setOpt("clearShare"))

    g:Section(L.OPT_CARD_DATA)
    g:Button("Back up the journal", L.BACKUP, function() FDJ.ShowBackup() end, 120, nil, "icon-export")
    g:Button("Restore from a backup", L.RESTORE, restore, 120, nil, "icon-import")
    g:Column()
    g:Button("Forget learnt quest locations", "Forget", function()
        Kit.Confirm(L.FORGET_ALL_SPOTS_Q, function()
            wipe(FDJ.db.spots)
            FDJ:Emit("FDJ_SPOTS")
        end)
    end, 120, nil, "icon-trash")

    g.refresh[#g.refresh + 1] = function()
        local k = FDJ.db and FDJ.db.options.journalKey or ""
        keyRow.control.label:SetText(k ~= "" and ("|cffffffff" .. (GetBindingText and GetBindingText(k) or k) .. "|r") or "|cff8a8f98Not set|r")
    end

    local function refresh() g:Refresh() end
    FDJ.settingsRefresh = function() if page:IsVisible() then refresh() end end
    page:HookScript("OnShow", refresh)
    FDJ:On("FDJ_OPTION", function() if page:IsVisible() then refresh() end end)
    refresh()
end

local function initDock()
    if WorldMapFrame then
        FDJ.Dock.Init()
        return true
    end
    return false
end

FDJ:On("ADDON_LOADED", function(name)
    if name == FDJ.addon then
        FDJ:LoadStore()
    elseif name == "Blizzard_WorldMap" and FDJ.db then
        initDock()
    end
end)

FDJ:On("PLAYER_LOGIN", function()
    FDJ:LoadStore()
    FDJ.SyncTheme()
    hookTooltips()
    initDock()
    FDJ.Pocket.Apply()
    SLASH_FOJJICOREDJ1 = "/fdj"
    SlashCmdList.FOJJICOREDJ = slash
end)

FDJ:On("FDJ_ROUTE_OFFER", offer)

local keyButton = CreateFrame("Button", "FojjiCoreJournalKey", UIParent)
keyButton:SetScript("OnClick", function()
    if FDJ.off then return end
    if FDJ.Journal and FDJ.Journal.Toggle then FDJ.Journal.Toggle() end
end)
local keyPending = false
function FDJ.ApplyJournalKey()
    if InCombatLockdown and InCombatLockdown() then keyPending = true return end
    keyPending = false
    ClearOverrideBindings(keyButton)
    local key = not FDJ.off and FDJ.db and FDJ.db.options.journalKey
    if key and key ~= "" then SetOverrideBindingClick(keyButton, false, key, "FojjiCoreJournalKey") end
end
FDJ:On("PLAYER_LOGIN", function() FDJ.ApplyJournalKey() end)
if Addon.Keybinds then
    Addon.Keybinds.Register({ id = "journal", label = "Dungeon Journal", group = "Windows", groupOrder = 1, order = 20,
        get = function() return FDJ.db and FDJ.db.options.journalKey or "SHIFT-J" end,
        set = function(key) FDJ:SetOption("journalKey", key) FDJ.ApplyJournalKey() end })
end
FDJ:On("PLAYER_REGEN_ENABLED", function() if keyPending then FDJ.ApplyJournalKey() end end)
