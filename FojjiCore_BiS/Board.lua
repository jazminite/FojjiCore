local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Plan = FDJ.Gear
FDJ.Plan = Plan
local Measure = Plan.Measure
local Advisor = Plan.Advisor
local Ench = Plan.Enchants

local TILE_H, TILE_GAP, HEAD_H, DRAWER_H = 46, 6, 24, 232
local MARK = "fc:plan-mark"

local DOLL = {
    L = { { "head", 1 }, { "neck", 1 }, { "shoulder", 1 }, { "back", 1 }, { "chest", 1 }, { "shirt", 1 }, { "tabard", 1 }, { "wrist", 1 } },
    R = { { "hands", 1 }, { "waist", 1 }, { "legs", 1 }, { "feet", 1 }, { "rings", 1 }, { "rings", 2 }, { "trinkets", 1 }, { "trinkets", 2 } },
    B = { { "mainhand", 1 }, { "offhand", 1 }, { "ranged", 1 } },
}

local TONE = { equipped = "good", owned = "amber", missing = "accent", none = "borderDim" }

local function iconFrame(parent, icon)
    if Addon.Native then return end
    local edge = CreateFrame("Frame", nil, parent)
    edge:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    Kit.Edge(edge, C.border)
    return edge
end

local function levelPlate(parent, icon)
    local plate = parent:CreateTexture(nil, "OVERLAY", nil, 5)
    plate:SetColorTexture(0, 0, 0, 0.78)
    plate:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
    plate:SetHeight(12)
    local text = Kit.Text(parent, 10, C.white, "CENTER")
    text:SetPoint("CENTER", plate, "CENTER", 0.5, 0)
    if text.SetDrawLayer then text:SetDrawLayer("OVERLAY", 6) end
    local shown
    return function(itemID)
        local level = itemID and select(4, C_Item.GetItemInfo(itemID)) or false
        if level == shown then return end
        shown = level
        local on = type(level) == "number" and level > 1
        plate:SetShown(on)
        text:SetShown(on)
        if on then
            text:SetText(level)
            plate:SetWidth(math.ceil(text:GetStringWidth() or 12) + 4)
        end
    end
end

local SLOT_ART_NAME = {
    [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [15] = "BackSlot", [5] = "ChestSlot", [4] = "ShirtSlot", [19] = "TabardSlot",
    [9] = "WristSlot", [10] = "HandsSlot", [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot", [11] = "Finger0Slot",
    [12] = "Finger1Slot", [13] = "Trinket0Slot", [14] = "Trinket1Slot", [16] = "MainHandSlot", [17] = "SecondaryHandSlot", [18] = "RangedSlot",
}
local slotArt = {}
local function emptyArt(slot)
    if slotArt[slot] == nil then
        local ok, _, tex = pcall(GetInventorySlotInfo, SLOT_ART_NAME[slot] or "")
        slotArt[slot] = ok and tex or false
    end
    return slotArt[slot] or nil
end

local function groupByKey(key)
    for _, g in ipairs(Plan.GROUPS) do
        if g.key == key then return g end
    end
end

-- Requests belong to both board views. Resolve once, then let each visible
-- board repaint. A successful reply must not leave a failure cooldown behind.
local requested = {}
FDJ:On("GET_ITEM_INFO_RECEIVED", function(itemID, success)
    if issecretvalue and (issecretvalue(itemID) or issecretvalue(success)) then return end
    if not requested[itemID] then return end
    if success then
        requested[itemID] = nil
        FDJ:Emit("FDJ_GEAR_NAME", itemID)
    else
        requested[itemID] = GetTime() + 600
    end
end)
local function itemName(itemID)
    local name, _, q = C_Item.GetItemInfo(itemID)
    if not name and (not requested[itemID] or GetTime() - requested[itemID] > 15) then
        requested[itemID] = GetTime()
        C_Item.RequestLoadItemDataByID(itemID)
    end
    local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if not name and Plan.ItemNames then name = Plan.ItemNames[itemID] end
    return name, qc and { qc.r, qc.g, qc.b } or nil
end

local function shortFrom(itemID)
    local tierLabel, _, _, tokenBoss = Plan.TierSource(itemID)
    if tokenBoss then return tokenBoss, tierLabel end
    if tierLabel then return tierLabel end
    if itemID == 266152 or itemID == 266153 then return "Taldramir quest chain" end
    local boss, odds = Plan.Source(itemID)
    if boss and boss.unverified then return boss.n end
    if boss then return FDJ.DungeonTitle(boss.dungeon) .. (odds and ("  ·  " .. FDJ.DropPercent(odds) .. "%") or "") end
    local q = Plan.QuestFor(itemID)
    if q then return L.PLAN_QUEST_SHORT:format(q.t) end
    local src = Plan.ItemSource and Plan.ItemSource[itemID]
    if src then
        local short = L["PLAN_SRC_SHORT_" .. src[1]]
        if short then
            local text = short:format(src[2] or "")
            local cost = (src[1] == "vendor" or src[1] == "pvp" or src[1] == "rep") and Plan.CostText and Plan.CostText(itemID, true)
            -- the second is for a narrow row: the cost without the vendor's name
            if cost then return text .. "  ·  " .. cost, short:format(cost) end
            return text
        end
    end
    return nil
end

-- the full text when it fits, else the narrower one
local function setFit(fs, full, narrow)
    fs:SetText(full or "")
    if narrow and fs:GetStringWidth() > (fs:GetWidth() or 0) + 0.5 then fs:SetText(narrow) end
end

local function slotLabel(g, index)
    local label = #g.slots > 1 and Plan.SlotNameOne(g, index) or Plan.SlotName(g)
    return tostring(label):upper()
end

-- the first of the texts that fits in the width, so nothing is ever cut off; false when none does
local function fitText(fs, avail, ...)
    for i = 1, select("#", ...) do
        local text = select(i, ...)
        if text and text ~= "" then
            fs:SetText(text)
            local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
            if (w or 0) <= avail then return true end
        end
    end
    fs:SetText("")
    return false
end

-- always in points (the same score the list sorts by), whether the slot is empty or not
local function upgradeText(gain)
    if not gain then return nil end
    local pts = math.floor(gain + 0.5)
    if pts == 0 then return nil end
    return ("%+d"):format(pts), pts > 0 and "good" or "bad"
end

local function sourceTip(id, cached)
    local journal = cached and TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType and FDJ:Option("tooltips")
    local special = Plan.SpecialRoute(id)
    if special then
        local first = special.steps[1]
        return (first[1] or "") .. (first[2] and first[2] ~= "" and ("  ·  " .. first[2]) or "")
    end
    local boss = Plan.Source(id)
    if boss then
        if journal then return end
        if boss.unverified or boss.uncertain then return L.PLAN_SRC_SHORT_unknown end
        return boss.n .. "  ·  " .. shortFrom(id)
    end
    local quest = Plan.QuestFor(id)
    if quest then
        if not journal then return L.PLAN_QUEST_SHORT:format(quest.t) end
        return
    end
    local from = shortFrom(id)
    local src = Plan.ItemSource and Plan.ItemSource[id]
    if not from or not src then return from end
    local detail = Plan.SourceDetail(id, src)
    return from .. (detail ~= "" and ("  ·  " .. detail) or "")
end

local function itemTip(owner, itemID)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local cached = C_Item.GetItemInfo(itemID)
    if cached then
        FDJ.ItemTip(itemID)
    else
        C_Item.RequestLoadItemDataByID(itemID)
        GameTooltip:SetText(Addon.TrText(Plan.ItemNames and Plan.ItemNames[itemID] or ("Item " .. itemID)), 1, 1, 1)
        local g = Plan.SlotFor and Plan.SlotFor(itemID)
        if g then GameTooltip:AddLine(Addon.TrText(Plan.SlotName(g)), C.muted[1], C.muted[2], C.muted[3]) end
        GameTooltip:AddLine(L.PLAN_NOT_SENT, C.dim[1], C.dim[2], C.dim[3], true)
    end
    local from = sourceTip(itemID, cached)
    if from then GameTooltip:AddLine(Addon.TrText(from), C.muted[1], C.muted[2], C.muted[3], true) end
    GameTooltip:Show()
end

local function linkItem(itemID)
    local _, link = C_Item.GetItemInfo(itemID)
    if link then HandleModifiedItemClick(link) end
end


local function prompt(title, default, done)
    Kit.Prompt(title, default or "", function(text)
        text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if text ~= "" then done(text) end
    end)
end

local buildSettings

local function buildPlanner(host, top, pad)
    FDJ.SyncTheme()
    pad = pad or 0
    local root = CreateFrame("Frame", nil, host)
    root:SetPoint("TOPLEFT", pad, top)
    root:SetPoint("BOTTOMRIGHT", -pad, pad)

    local state = { view = nil, open = nil, page = 1, any = false, query = "" }
    local function mine() return state.view == nil or state.view == FDJ.charKey end
    -- your own plans, or the plans you keep for another class (picked with the class button)
    local function canEdit() return mine() or Plan.IsBrowse(state.view) end
    local function target()
        if Plan.IsBrowse(state.view) then return (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60 end
        local t = FDJ.char and FDJ.char.planTarget
        return (type(t) == "number" and t > 0) and t or FDJ.Level()
    end

    local board, settingsFrame, offFrame
    local tabs = Kit.Tabs(root, { { "board", L.PLAN_TAB_BOARD }, { "settings", L.PLAN_TAB_SETTINGS } }, function(key)
        local on = Plan.Enabled()
        board:SetShown(key == "board" and on)
        offFrame:SetShown(key == "board" and not on)
        settingsFrame:SetShown(key == "settings")
    end)
    if Addon.Native then tabs.first:SetPoint("TOPLEFT", 0, -7) else tabs.first:SetPoint("TOPLEFT", -14, 0) end
    local rule = root:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT", 0, -33)
    rule:SetPoint("TOPRIGHT", 0, -33)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)
    if Addon.Native and Addon.Skin then Addon.Skin.Rule(rule) end

    board = CreateFrame("Frame", nil, root)
    board:SetPoint("TOPLEFT", 0, -42)
    board:SetPoint("BOTTOMRIGHT")
    offFrame = CreateFrame("Frame", nil, root)
    offFrame:SetAllPoints(board)
    local offText = Kit.Text(offFrame, "normal", C.muted, "CENTER")
    offText:SetPoint("CENTER", 0, 20)
    offText:SetText(L.PLAN_OFF)
    Kit.Button(offFrame, L.PLAN_TURN_ON, nil, 28, function() Plan.SetOption("enabled", true) end, "primary")
        :SetPoint("TOP", offText, "BOTTOM", 0, -12)
    settingsFrame = buildSettings(root, function() tabs:Select("board") end)
    if Addon.Search then Addon.Search.Gate(settingsFrame, L.PLAN_TAB_SETTINGS, function() tabs:Select("settings") end) end
    settingsFrame:SetAllPoints(board)

    local refresh

    local head = CreateFrame("Frame", nil, board)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(30)

    local listBtn = Kit.Button(head, "", 210, 28, nil, "dropdown")
    listBtn:SetPoint("LEFT", Addon.Native and 6 or 0, 0)
    -- which class you're planning for: yours, or any other class to look at and plan for it
    local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
    local function classIcon(cls)
        local t = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
        if not t then return "" end
        return ("|TInterface\\WorldStateFrame\\Icons-Classes:14:14:0:0:256:256:%d:%d:%d:%d|t"):format(t[1] * 256, t[2] * 256, t[3] * 256, t[4] * 256)
    end
    local function className(cls) return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or cls end
    local classBtn = Kit.Button(head, "", 132, 28, nil, "dropdown")
    -- the class button takes the plan menu's place, and the plan menu moves along
    local p1, rel, p2, x, y = listBtn:GetPoint(1)
    classBtn:SetPoint(p1, rel, p2, x, y)
    listBtn:ClearAllPoints()
    listBtn:SetPoint("LEFT", classBtn, "RIGHT", 6, 0)
    for _, button in ipairs({classBtn, listBtn}) do
        button.portrait = button:CreateTexture(nil, "ARTWORK")
        button.portrait:SetPoint("LEFT", 9, 0)
        button.portrait:SetSize(16, 16)
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", button.portrait, "RIGHT", 7, 0)
        button.label:SetPoint("RIGHT", -26, 0)
        button.label:SetJustifyH("LEFT")
    end
    classBtn.portrait:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
    Addon.UIKit.Crop(listBtn.portrait)
    local function paintClass()
        local cls = Plan.ClassOf(state.view)
        local t = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
        if t then classBtn.portrait:SetTexCoord(t[1], t[2], t[3], t[4]) end
        classBtn.portrait:SetShown(t ~= nil)
        classBtn:SetLabel(FDJ.Paint(FDJ.Party.ClassColor(cls), className(cls)))
        classBtn:SetWidth(math.max(124, math.ceil(Addon.UIKit.FullWidth(classBtn.label)) + 64))
    end
    classBtn:SetScript("OnClick", function(self)
        local _, myCls = UnitClass("player")
        local items = { { head = L.BIS_CLASS_HEAD } }
        for _, cls in ipairs(CLASSES) do
            local key = cls ~= myCls and ("#browse:" .. cls) or nil
            local on = (Plan.ClassOf(state.view) == cls) and (mine() or Plan.IsBrowse(state.view))
            items[#items + 1] = { text = classIcon(cls) .. "  " .. FDJ.Paint(FDJ.Party.ClassColor(cls), className(cls)),
                tag = cls == myCls and L.BIS_BROWSE_YOURS or nil,
                on = on, action = true, fn = function()
                    state.view, state.open, state.openKey = key, nil, nil
                    refresh()
                end }
        end
        local Lev = Addon.Levelling
        if Lev and Lev.Menu then Lev.Menu(self, items, 176) end
    end)

    local suggestBtn = Kit.Button(head, L.BIS_SUGGEST, nil, 28, nil, nil, "fc:icon-spark")
    if suggestBtn.glyph then suggestBtn.keepColor = true suggestBtn.glyph:SetVertexColor(RGB(C.accent)) end

    local popout = Kit.IconButton(head, "fc:icon-popout", 28, L.PLAN_POPOUT, function()
        if host.isPopout then host:Hide() else Plan.ToggleWindow() end
    end)
    popout:SetPoint("RIGHT")
    popout:SetShown(not host.isPopout)
    local weightsBtn = Kit.Button(head, L.PLAN_WEIGHTS, nil, 28)
    if host.isPopout then weightsBtn:SetPoint("RIGHT") else weightsBtn:SetPoint("RIGHT", popout, "LEFT", -6, 0) end
    local exportBtn = Kit.Button(head, "Export", nil, 28, nil, nil, "fc:icon-export")
    exportBtn:SetPoint("RIGHT", weightsBtn, "LEFT", -6, 0)
    local importBtn = Kit.Button(head, "Import", nil, 28, nil, nil, "fc:icon-import")
    importBtn:SetPoint("RIGHT", exportBtn, "LEFT", -6, 0)
    suggestBtn:SetPoint("RIGHT", importBtn, "LEFT", -6, 0)
    -- which kind of enemy you're gearing for: bonuses against it ("damage done to Beasts") count
    -- only when it's picked here
    local MOB_TYPES = { { nil, L.PLAN_MOB_ALL }, { "UNDEAD", "Undead" }, { "DEMON", "Demons" }, { "HUMANOID", "Humanoids" },
        { "BEAST", "Beasts" }, { "DRAGONKIN", "Dragonkin" }, { "ELEMENTAL", "Elementals" }, { "GIANT", "Giants" } }
    -- this and Hit Cap sit on the plan row next to the phases (placed below, once that row exists)
    local mobBtn = Kit.Button(head, "", 136, 24, nil, "dropdown")
    local function paintMob()
        local cur = Plan.Options().vsType
        local label = L.PLAN_MOB_ALL
        for _, m in ipairs(MOB_TYPES) do if m[1] == cur then label = m[2] end end
        mobBtn.label:SetText(L.PLAN_MOB:format(Addon.Tr(label)))
        mobBtn:SetWidth(math.max(120, math.ceil(Addon.UIKit.FullWidth(mobBtn.label)) + 40))
        Kit.EdgeColor(mobBtn, cur and C.accent or C.borderDim)
    end
    paintMob()
    mobBtn:SetScript("OnClick", function(self)
        local cur = Plan.Options().vsType
        local list = { { head = L.PLAN_MOB_HEAD } }
        for _, m in ipairs(MOB_TYPES) do
            list[#list + 1] = { text = m[2], on = m[1] == cur, fn = function()
                Plan.SetOption("vsType", m[1])
                FDJ:Emit("FDJ_GEAR_WEIGHTS")
                paintMob()
            end }
        end
        local Lev = Addon.Levelling
        if Lev and Lev.Menu then Lev.Menu(self, list) end
    end)
    mobBtn:HookScript("OnEnter", function(self)
        Kit.Tip(self, L.PLAN_MOB_HEAD, L.PLAN_MOB_TIP)
        GameTooltip:Show()
    end)
    mobBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    FDJ:On("FDJ_GEAR_OPTIONS", function(key) if key == "vsType" then paintMob() end end)
    -- "Hit cap first": hit beats every other stat until you reach the cap
    local hitBtn = Kit.Check(head, L.PLAN_HITCAP, function()
        return Plan.Options().hitFirst
    end, function(on)
        Plan.SetOption("hitFirst", on or nil)
        FDJ:Emit("FDJ_GEAR_WEIGHTS")
    end)
    hitBtn:SetHeight(24)
    local function paintHit() hitBtn:Sync() end
    hitBtn:HookScript("OnEnter", function(self)
        Kit.Tip(self, L.PLAN_HITCAP, L.PLAN_HITFIRST_TIP)
        local M = Plan.Measure
        if M and M.CurrentHit and M.HitCap then
            local sv = M.StatValues and M.StatValues() or {}
            local caster = (sv.SP or sv.HEAL) and not sv.AP
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(L.PLAN_HITFIRST_NOW:format(M.CurrentHit(caster), M.HitCap(caster)), 1, 1, 1)
        end
        GameTooltip:Show()
    end)
    hitBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    FDJ:On("FDJ_GEAR_OPTIONS", function(key) if key == "hitFirst" then paintHit() end end)

    listBtn:SetScript("OnClick", function(self)
        local items = {}
        if canEdit() then
            local v = state.view
            items[#items + 1] = { head = L.BIS_PLAN_HEAD }
            items[#items + 1] = { text = L.PLAN_MENU_NEW, action = true, fn = function()
                prompt(L.PLAN_NAME_Q, Plan.UnusedName(L.PLAN_NEW, v), function(n) Plan.NewList(n, false, v) end)
            end }
            items[#items + 1] = { text = L.PLAN_MENU_COPY, action = true, fn = function()
                prompt(L.PLAN_NAME_Q, Plan.UnusedName(Plan.ActiveName(v), v), function(n) Plan.NewList(n, true, v) end)
            end }
            items[#items + 1] = { text = L.PLAN_RENAME, action = true, fn = function()
                prompt(L.PLAN_NAME_Q, (Plan.ActiveName(v)), function(n) Plan.RenameList(n, v) end)
            end }
            items[#items + 1] = { text = L.PLAN_DELETE, action = true, fn = function()
                Kit.Confirm(L.PLAN_DELETE_Q:format((Plan.ActiveName(v))), function() Plan.DeleteList(v) end)
            end }
        end
        local others = {}
        for _, w in ipairs(Plan.Characters()) do
            if not w.me and not w.old and w.n > 0 then others[#others + 1] = w end
        end
        -- the class's specs, so you can switch here as well as above the character
        if canEdit() then
            local v = state.view
            local cur = Plan.SpecOf(v)
            items[#items + 1] = { head = L.BIS_SPEC_HEAD }
            for _, sp in ipairs(Plan.Specs(v)) do
                items[#items + 1] = { text = "|T" .. tostring(sp.icon) .. ":14:14:0:0:64:64:5:59:5:59|t  " .. sp.name, on = sp.key == cur, action = true,
                    fn = function() Plan.SetSpec(sp.key, v) end }
            end
        end
        local otherChar = not mine() and not Plan.IsBrowse(state.view)
        if #others > 0 or otherChar then
            items[#items + 1] = { head = L.PLAN_OTHER_CHARS }
            if otherChar then
                items[#items + 1] = { text = L.PLAN_BACK_TO_MINE, action = true, fn = function()
                    state.view, state.open = nil, nil
                    refresh()
                end }
            end
            for _, w in ipairs(others) do
                items[#items + 1] = { text = FDJ.Paint(FDJ.Party.ClassColor(w.class), w.name), tag = L.ITEMS_N:format(w.n),
                    on = state.view == w.key, action = true,
                    fn = function()
                        state.view, state.open = w.key, nil
                        refresh()
                    end }
            end
        end
        local Lev = Addon.Levelling
        if Lev and Lev.Menu then Lev.Menu(self, items, math.max(176, math.floor(self:GetWidth() + 8))) end
    end)

    local suggesting = false
    local function busy(finished, waiting)
        suggestBtn:SetLabel(finished and L.BIS_SUGGEST or L.BIS_SUGGEST_WAIT:format(waiting or 0))
        if finished then suggesting = false end
    end
    local function start(level)
        if suggesting or not mine() then return false end
        suggesting = true
        state.view = nil
        if FDJ.char then FDJ.char.planTarget = level end
        suggestBtn:SetLabel(L.BIS_SUGGEST_LOADING)
        return true
    end
    local function autoPlan(replace, level)
        if start(level) then Advisor.Assemble(replace, busy, { level = level }) end
    end
    suggestBtn:SetScript("OnClick", function(self)
        if not canEdit() then return end
        local v = state.view
        local items = {}
        local me = mine() and FDJ.Level()
        if me then
            local planName = Plan.ActiveName()
            items[#items + 1] = { text = L.PLAN_FILL_EMPTY, onClick = function()
                Kit.Confirm(L.PLAN_AUTO_FILL_Q:format(planName, me), function() autoPlan(false, me) end)
            end }
        end
        if Ench then
            items[#items + 1] = { text = L.ENCH_FILL, onClick = function()
                local n = Ench.FillBest(v, false)
                FDJ.Print(n > 0 and L.ENCH_FILLED:format(n) or L.ENCH_FILLED_NONE)
            end }
        end
        local cls, spec = Plan.ClassOf(v), Plan.SpecOf(v)
        local key = tostring(cls) .. ":" .. tostring(spec)
        local preRaid, presetKey = Plan.PreRaidPicksFor(cls, spec)
        local function apply(list, name, enchants, guide, raid, variant)
            if mine() and FDJ.char then FDJ.char.planTarget = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60 end
            name = Plan.UnusedName(name, v)
            Plan.NewList(name, false, v, raid, variant)
            local phase = Plan.PhaseOf(v) or 1
            for _, g in ipairs(Plan.GROUPS) do
                for i, id in ipairs(list[g.key] or {}) do
                    if i <= Plan.SlotCount(g) then
                        Plan.PutInSlot(g, i, id, v, true)
                        if Ench then
                            local function fits(r)
                                return r and (not r.later or phase >= 2) and Ench.Fits(r, g, id, cls)
                            end
                            local row = enchants and Ench.ByEffect(enchants[g.key], g)
                            if fits(row) then
                                Ench.Set(g, i, row.spell, v, true)
                            elseif guide then
                                for _, spell in ipairs(Ench.GuidePick(g, v) or {}) do
                                    if fits(Ench.BySpell(spell)) then Ench.Set(g, i, spell, v, true) break end
                                end
                            end
                        end
                    end
                end
            end
            if mine() then Plan.MarkAuto(false) end
            if Ench and Ench.FillBest then pcall(Ench.FillBest, v, false, true) end
            FDJ.Print(L.BIS_PRESET_MADE:format(name))
            FDJ:Emit("FDJ_WISHES")
        end
        local specName
        for _, sp in ipairs(Plan.Specs(v)) do if sp.key == spec then specName = sp.name break end end
        local function preview(title, picks, tag)
            local count = 0
            for _, ids in pairs(picks) do count = count + #ids end
            local who = specName and (specName .. " " .. className(cls)) or className(cls)
            local text = who .. (tag and "  ·  " .. tag or "") .. "\n" .. title .. "  ·  " .. L.PLAN_DROPS_N:format(count)
            local weapons = {}
            for _, slot in ipairs({ "mainhand", "offhand" }) do
                local id = picks[slot] and picks[slot][1]
                local name = id and (C_Item.GetItemInfo(id) or Plan.ItemNames[id])
                if name then weapons[#weapons + 1] = name end
            end
            return text .. (#weapons > 0 and ("\n" .. table.concat(weapons, "  ·  ")) or "")
        end
        local function section(title, guide, sim, guideName, simName, raid)
            if not guide and not sim then return end
            items[#items + 1] = { text = title, title = true }
            if guide then
                items[#items + 1] = { text = "Wowhead", tip = preview(title, guide), onClick = function()
                    apply(guide, guideName, nil, true, raid)
                end }
            end
            local variants = Plan.SimsVariants[key]
            local function preset(set, tag, variant)
                if not set then return end
                local label = tag and Addon.TrText(tag)
                local picked = Plan.ResolvePicks(set.items, presetKey)
                items[#items + 1] = { text = "WoWSims", tag = label, tip = preview(title, picked, label), onClick = function()
                    local name = label and (Addon.Tr(simName) .. " · " .. label) or simName
                    apply(picked, name, set.enchants, false, raid, variant)
                end }
            end
            preset(sim, variants and variants.tag)
            for _, variant in ipairs(variants or {}) do
                preset(variant[raid and "raid" or "pre"], variant.tag, variant.key)
            end
        end
        section(L.BIS_PRE_RAID, preRaid, Plan.SimsSets and Plan.SimsSets[key], L.BIS_BROWSE_CLASSIC, L.BIS_PRESET_SIMS_NAME, false)
        section(L.BIS_PHASE_ONE, Plan.PreRaidPicksFor(cls, spec, true), Plan.SimsRaidSets[key],
            "Phase 1 (Wowhead)", "Phase 1 (WoWSims)", true)
        Kit.Menu(self, items, 248)
    end)

    exportBtn:SetScript("OnClick", function(self)
        Kit.Menu(self, {
            { text = "Export just this plan", onClick = function()
                Kit.TextWindow("Export this plan", Plan.ToText(state.view), nil, L.BIS_EXPORT_HINT)
            end },
            { text = "Export all plans", onClick = function()
                local text, n = Plan.AllToText(state.view)
                Kit.TextWindow(Addon.Tr("Export all plans (%d)"):format(n or 0), text, nil, L.BIS_EXPORT_HINT)
            end },
        }, 190)
    end)
    importBtn:SetScript("OnClick", function()
        -- into the class you're on (your own, or another class you plan for)
        local v = canEdit() and state.view or nil
        Kit.TextWindow("Import plans", "", function(text)
            local ok = Plan.FromText(text, v)
            if ok then state.view = v refresh() end
            return ok
        end, L.PLAN_IMPORT_HINT)
    end)

    local viewing = CreateFrame("Frame", nil, board)
    viewing:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
    viewing:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -6)
    viewing:SetHeight(24)
    Kit.Fill(viewing, C.accent, 0.12)
    viewing.text = Kit.Text(viewing, "small", C.text)
    viewing.text:SetPoint("LEFT", 10, 0)
    viewing.back = Kit.Button(viewing, L.PLAN_BACK_TO_MINE, nil, 20, function()
        state.view, state.open = nil, nil
        refresh()
    end)
    viewing.back:SetPoint("RIGHT", -4, 0)
    viewing:Hide()

    local track = CreateFrame("Frame", nil, board)
    track:SetHeight(32)
    Kit.Line(track, "BOTTOM", C.borderDim)
    track.line = track:CreateTexture(nil, "BORDER")
    track.line:SetHeight(2)
    local phases = CreateFrame("Frame", nil, track)
    phases:SetHeight(24)
    phases:SetPoint("RIGHT", -8, 0)
    phases.label = Kit.Text(phases, "tiny", C.muted)
    phases.label:SetPoint("LEFT")
    phases.label:SetText(L.PLAN_PHASE:upper())
    phases.dots = {}
    local DOT = 22
    for n = 1, Plan.PHASES do
        local b = CreateFrame("Button", nil, phases)
        b:SetSize(DOT, DOT)
        b:SetPoint("LEFT", phases.label, "RIGHT", 8 + (n - 1) * (DOT + 4), 0)
        b.face = Kit.Fill(b, C.field)
        Kit.Edge(b, C.border)
        b.num = Kit.Text(b, "tiny", C.muted, "CENTER")
        b.num:SetPoint("CENTER", 0, 0)
        b.num:SetText(n)
        b.n = n
        b:SetScript("OnClick", function(self)
            if not canEdit() then return end
            Plan.SetPhase(self.n, state.view)
        end)
        b:SetScript("OnEnter", function(self)
            Kit.Tip(self, L.PLAN_PHASE_N:format(self.n), L.PLAN_PHASE_TIP)
            if self.n ~= phases.current then
                Kit.EdgeColor(self, C.muted, 0.6)
                self.num:SetTextColor(RGB(C.white))
            end
        end)
        b:SetScript("OnLeave", function(self)
            Kit.HideTip()
            if self.n ~= phases.current then
                Kit.EdgeColor(self, C.border)
                self.num:SetTextColor(RGB(C.muted))
            end
        end)
        phases.dots[n] = b
    end
    phases:SetWidth(phases.label:GetStringWidth() + 8 + Plan.PHASES * (DOT + 4) - 4)
    local function paintPhases()
        local cur = Plan.PhaseOf(state.view)
        phases.current = cur
        phases:SetWidth(phases.label:GetStringWidth() + 8 + Plan.PHASES * (DOT + 4) - 4)
        for n, b in ipairs(phases.dots) do
            local on = n == cur
            Kit.Paint(b.face, on and C.accent or C.field, on and 0.28 or 1)
            Kit.EdgeColor(b, on and C.accent or C.border, on and 0.85 or 1)
            b.num:SetTextColor(RGB(on and C.white or C.muted))
            b:SetEnabled(canEdit())
        end
    end
    -- what you're gearing for, on the plan row next to the phases: Hit Cap and the enemy type
    local sep = track:CreateTexture(nil, "ARTWORK")
    sep:SetHeight(16)
    Addon.UIKit.PixelLine(sep, true)
    sep:SetPoint("RIGHT", phases, "LEFT", -12, 0)
    Kit.Paint(sep, C.borderDim, 1)
    mobBtn:SetParent(track)
    mobBtn:ClearAllPoints()
    mobBtn:SetPoint("RIGHT", sep, "LEFT", -12, 0)
    hitBtn:SetParent(track)
    hitBtn:ClearAllPoints()
    hitBtn:SetPoint("RIGHT", mobBtn, "LEFT", -8, 0)
    track.line:SetPoint("LEFT", 14, 0)
    track.line:SetPoint("RIGHT", hitBtn, "LEFT", -12, 0)
    Kit.Paint(track.line, C.borderDim, 0)
    local stopsOnTrack, dragging = {}, nil


    -- plan tabs: 24 high, 4 in from the track's edge, 4 apart
    track.pad, track.gap = 4, 4

    local function lineUp()
        local x = track.pad
        for _, b in ipairs(stopsOnTrack) do
            if b:IsShown() and b ~= dragging then
                b:ClearAllPoints()
                b:SetPoint("LEFT", x, 0)
                x = x + b:GetWidth() + track.gap
            end
        end
        return x
    end

    -- one look for every plan tab: flat until hovered, a raised surface for the open one,
    -- and its progress drawn along the bottom edge
    function track.paintStop(b)
        local on, lifted = b.on, dragging == b
        local hot = b.hot and not on and not lifted
        b.text:SetTone((on or lifted) and C.white or hot and C.text or C.muted)
        if b.nativeArt then
            Kit.Paint(b.bg, C.white, 0)
            b.active = on
            b:NativeState(false)
            Addon.Skin.ButtonText(b.text, true, on)
            Kit.Paint(b.fill, C.accent, on and 1 or 0.5)
            return
        end
        if lifted then
            Kit.Paint(b.bg, C.buttonHover, 1)
            Kit.EdgeColor(b, C.accent, 0.6)
        elseif on then
            Kit.Paint(b.bg, C.white, 0)
            Kit.EdgeColor(b, C.border, 0)
        else
            Kit.Paint(b.bg, C.white, hot and 0.035 or 0)
            Kit.EdgeColor(b, C.border, 0)
        end
        Kit.Paint(b.fill, C.accent, (on or lifted) and 1 or 0.5)
        b.fill:SetShown(on or lifted or false)
    end

    local function listMenu(anchor, l)
        local v = state.view
        Kit.Menu(anchor, {
            { text = l.name, title = true },
            { text = L.PLAN_RENAME, onClick = function()
                Plan.SetActive(l.index, v)
                prompt(L.PLAN_NAME_Q, l.name, function(n) Plan.RenameList(n, v) end)
            end },
            { text = L.PLAN_COPY, onClick = function()
                Plan.SetActive(l.index, v)
                prompt(L.PLAN_NAME_Q, Plan.UnusedName(l.name, v), function(n) Plan.NewList(n, true, v) end)
            end },
            { text = L.PLAN_DELETE, color = C.bad, onClick = function()
                Kit.Confirm(L.PLAN_DELETE_Q:format(l.name), function() Plan.DeleteListAt(l.index, v) end)
            end },
        }, 180)
    end

    local function trackStop(i)
        local b = stopsOnTrack[i]
        if b then return b end
        b = CreateFrame("Button", nil, track)
        b:SetHeight(24)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        Kit.Edge(b, C.border, 0)
        b.fill = b:CreateTexture(nil, "ARTWORK")
        if Addon.Native and Addon.Skin and Addon.Skin.Button(b) then
            for _, e in ipairs(b.edges or {}) do e:Hide() end
            b.fill:SetPoint("BOTTOMLEFT", 1, 1)
            b.fill:SetHeight(2)
        else
            b.fill:SetPoint("BOTTOMLEFT", 10, 0)
            b.fill:SetHeight(2)
        end
        b.text = Kit.Text(b, "small", C.muted)
        b.text:SetPoint("LEFT", 10, 0)
        b:SetScript("OnEnter", function(self)
            self.hot = true
            track.paintStop(self)
            if self.list and not dragging then Kit.Tip(self, self.list.name) end
        end)
        b:SetScript("OnLeave", function(self)
            self.hot = nil
            track.paintStop(self)
            Kit.HideTip()
        end)
        b:SetScript("OnClick", function(self, button)
            if self.dragged then self.dragged = nil return end
            if not self.list then return end
            if button == "RightButton" then
                if canEdit() then listMenu(self, self.list) end
                return
            end
            Plan.SetActive(self.list.index, state.view)
        end)
        local function others(self)
            local out = {}
            for _, o in ipairs(stopsOnTrack) do
                if o ~= self and o:IsShown() and o.list then out[#out + 1] = o end
            end
            return out
        end
        local function slotFor(self, list)
            local mid = self.x + self:GetWidth() / 2
            local k = 0
            for i, o in ipairs(list) do
                if mid > (o.tx or 0) + o:GetWidth() / 2 then k = i end
            end
            return k
        end
        local function slide(self, elapsed)
            local list = self.others
            local k = slotFor(self, list)
            local x = track.pad
            for i, o in ipairs(list) do
                if i == k + 1 then x = x + self:GetWidth() + track.gap end
                o.tx = x
                o.cx = (o.cx or x) + (x - (o.cx or x)) * math.min(1, elapsed * 18)
                o:ClearAllPoints()
                o:SetPoint("LEFT", track, "LEFT", o.cx, 0)
                x = x + o:GetWidth() + track.gap
            end
            return list, k
        end
        local function finishDrag(self)
            self:SetScript("OnUpdate", nil)
            if dragging ~= self then return end
            self:SetAlpha(1)
            self:SetFrameLevel(track:GetFrameLevel() + 1)
            local list = self.others
            self.others = nil
            local k = slotFor(self, list)
            dragging = nil
            track.paintStop(self)
            for _, o in ipairs(list) do o.cx, o.tx = nil, nil end
            local from, to = self.list.index, nil
            if list[k + 1] then
                local e = list[k + 1].list.index
                to = from < e and e - 1 or e
            elseif list[k] then
                local e = list[k].list.index
                to = from < e and e or e + 1
            end
            if to and to ~= from then Plan.MoveList(from, to, state.view) else lineUp() end
        end
        b:SetScript("OnMouseDown", function(self, button)
            self.dragged = nil
            if button ~= "LeftButton" or not (canEdit() and self.list) then return end
            local scale = track:GetEffectiveScale()
            local press = GetCursorPosition() / scale
            self.grab = press - (self:GetLeft() or 0)
            self:SetScript("OnUpdate", function(me, elapsed)
                local cx = GetCursorPosition() / scale
                if dragging ~= me then
                    if math.abs(cx - press) < 4 then return end
                    dragging = me
                    me.dragged = true
                    Kit.HideTip()
                    me:SetFrameLevel(track:GetFrameLevel() + 10)
                    me:SetAlpha(0.92)
                    track.paintStop(me)
                    me.others = others(me)
                    for _, o in ipairs(me.others) do
                        o.cx = (o:GetLeft() or 0) - (track:GetLeft() or 0)
                        o.tx = o.cx
                    end
                end
                local maxX = (track.tabEnd or track:GetWidth()) - me:GetWidth()
                me.x = math.max(track.pad, math.min(maxX, cx - me.grab - (track:GetLeft() or 0)))
                me:ClearAllPoints()
                me:SetPoint("LEFT", track, "LEFT", me.x, 0)
                slide(me, elapsed)
            end)
        end)
        b:SetScript("OnMouseUp", function(self)
            finishDrag(self)
            self:SetScript("OnUpdate", nil)
        end)
        b:SetScript("OnHide", function(self)
            self.hot = nil
            if dragging == self then finishDrag(self) end
        end)
        stopsOnTrack[i] = b
        return b
    end

    -- "New plan": a tab-shaped ghost button after a hairline, so it belongs to the row without
    -- reading as another plan
    local addList
    do
        local function openMenu(self)
            local v = state.view
            local Lev = Addon.Levelling
            if not (Lev and Lev.Menu) then return end
            Lev.Menu(self, {
                { text = L.PLAN_MENU_NEW, action = true, fn = function()
                    prompt(L.PLAN_NAME_Q, Plan.UnusedName(L.PLAN_NEW, v), function(n) Plan.NewList(n, false, v) end)
                end },
                { text = L.PLAN_MENU_COPY, action = true, fn = function()
                    prompt(L.PLAN_NAME_Q, Plan.UnusedName(Plan.ActiveName(v), v), function(n) Plan.NewList(n, true, v) end)
                end },
            }, 180)
        end
        if Addon.Native and Addon.Skin then
            addList = Kit.Button(track, L.PLAN_NEW, nil, 24, openMenu, nil, "fc:icon-plus")
        else
            addList = CreateFrame("Button", nil, track)
            addList.ghost = true
            addList:SetHeight(24)
            addList.bg = addList:CreateTexture(nil, "BACKGROUND")
            addList.bg:SetAllPoints()
            addList.glyph = Kit.Glyph(addList, "fc:icon-plus", 14, C.muted)
            addList.glyph:SetPoint("LEFT", 10, 0)
            addList.label = Kit.Text(addList, "small", C.muted)
            addList.label:SetPoint("LEFT", addList.glyph, "RIGHT", 6, 0)
            addList.label:SetText(L.PLAN_NEW)
            addList.rule = addList:CreateTexture(nil, "ARTWORK")
            addList.rule:SetSize(1, 14)
            addList.rule:SetPoint("RIGHT", addList, "LEFT", -6, 0)
            if Addon.UIKit and Addon.UIKit.PixelLine then Addon.UIKit.PixelLine(addList.rule, true) end
            Kit.Paint(addList.rule, C.borderDim, 1)
            function addList:Paint()
                local tone = self.hot and C.text or C.muted
                Kit.Paint(self.bg, C.white, self.hot and 0.035 or 0)
                self.label:SetTone(tone)
                self.glyph:SetVertexColor(RGB(tone))
            end
            addList:SetScript("OnEnter", function(self) self.hot = true self:Paint() end)
            addList:SetScript("OnLeave", function(self) self.hot = nil self:Paint() end)
            addList:SetScript("OnHide", function(self) self.hot = nil end)
            addList:SetScript("OnClick", openMenu)
            addList:Paint()
        end
    end

    track.more = Kit.IconButton(track, "fc:icon-chevron-down", 24, L.PLAN_LISTS, function(self)
        local menu, v = {}, state.view
        for _, b in ipairs(stopsOnTrack) do
            local l = b.list
            if l then
                menu[#menu + 1] = { text = l.name, checked = l.active,
                    onClick = function() Plan.SetActive(l.index, v) end }
            end
        end
        Kit.Menu(self, menu, 320)
    end)
    track.more:Hide()

    local function paintTrack()
        if dragging then return end
        local lists = Plan.SpecLists(state.view)
        local active, required = 1, 0
        track.twoHand = nil
        for i, l in ipairs(lists) do
            local b = trackStop(i)
            if l.active then active = i end
            if l.active then track.twoHand = Plan.TwoHanded(l.picks) end
            b.list, b.on = l, l.active
            b.text:SetText(l.name)
            local w = math.ceil(Addon.UIKit.FullWidth(b.text)) + 20
            b:SetWidth(w)
            required = required + w + track.gap
            b.fill:SetWidth(math.max(1, w - (b.nativeArt and 2 or 20)))
            track.paintStop(b)
        end
        for i = #lists + 1, #stopsOnTrack do
            stopsOnTrack[i].list = nil
            stopsOnTrack[i]:Hide()
        end
        -- Keep whole tabs around the active plan. Never run into the phase controls.
        local space = math.floor(track:GetWidth() - hitBtn:GetWidth() - mobBtn:GetWidth() - phases:GetWidth() - 56)
        if addList.ghost then
            local width = math.ceil(Addon.UIKit.FullWidth(addList.label)) + 40
            local compact = required + width + 9 > space
            addList:SetWidth(compact and 30 or width)
            addList.label:SetShown(not compact)
            addList.glyph:ClearAllPoints()
            if compact then addList.glyph:SetPoint("CENTER") else addList.glyph:SetPoint("LEFT", 10, 0) end
            addList.rule:SetShown(not compact and #lists > 0)
            addList:Paint()
        end
        if canEdit() then space = space - addList:GetWidth() - (addList.ghost and addList.label:IsShown() and 9 or 0) end
        local lo, hi, more = 1, #lists, required > space
        if more and lists[active] then
            lo, hi = active, active
            space = space - 28
            local function take(i)
                local w = stopsOnTrack[i]:GetWidth() + track.gap
                if w > space then return false end
                space = space - w
                return true
            end
            if take(active) then
                while lo > 1 and take(lo - 1) do lo = lo - 1 end
                while hi < #lists and take(hi + 1) do hi = hi + 1 end
            else
                -- A custom name wider than the entire tab strip stays in the menu.
                hi = lo - 1
            end
        end
        for i = 1, #lists do stopsOnTrack[i]:SetShown(i >= lo and i <= hi) end
        local x = lineUp()
        track.tabEnd = x
        track.more:SetShown(more)
        if more then
            track.more:ClearAllPoints()
            track.more:SetPoint("LEFT", x, 0)
            x = x + 28
        end
        if addList.ghost and addList.rule:IsShown() then x = x + 9 end
        addList:ClearAllPoints()
        addList:SetPoint("LEFT", x, 0)
        addList:SetShown(canEdit())
    end


    local body = CreateFrame("Frame", nil, board)
    body:SetPoint("BOTTOMRIGHT")
    local function anchorBody()
        local above = viewing:IsShown() and viewing or head
        track:ClearAllPoints()
        track:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -8)
        track:SetPoint("TOPRIGHT", above, "BOTTOMRIGHT", 0, -8)
        body:ClearAllPoints()
        body:SetPoint("TOPLEFT", track, "BOTTOMLEFT", 0, -10)
        body:SetPoint("BOTTOMRIGHT")
    end

    local colL = CreateFrame("Frame", nil, body)
    local colR = CreateFrame("Frame", nil, body)
    local centre = CreateFrame("Frame", nil, body)
    local bottom = CreateFrame("Frame", nil, body)
    body:SetScript("OnSizeChanged", function() if refresh then refresh() end end)
    local stage = Plan.BuildStage and Plan.BuildStage(centre, { view = function() return state.view end, mine = mine })
    if stage then stage:SetAllPoints(centre) end

    -- under the weapons: which dungeons (or quests, crafts) the plan's missing items come from
    -- invisible markers for the weapon row's height under each side column (the panels hang off them)
    local rowL = CreateFrame("Frame", nil, colL)
    local rowR = CreateFrame("Frame", nil, colR)
    local rowM = CreateFrame("Frame", nil, centre)
    local panelRule = body:CreateTexture(nil, "ARTWORK")
    Addon.UIKit.PixelLine(panelRule)
    Kit.Paint(panelRule, C.borderDim, 0.8)
    local function focusSlot(g, index, mode)
        state.open = { group = g, index = index }
        state.page, state.query, state.peek, state.kind = 1, "", nil, nil
        state.mode, state.peekEnch = mode or "items", nil
        refresh()
    end
    local places = Plan.BuildPlaces(body, { mine = mine, focus = focusSlot })
    local wornGear

    local tiles = {}
    local function placeOn(g, index, itemID)
        if not canEdit() then return end
        local v = state.view
        if not Plan.Fits(itemID, g, Plan.ClassOf(v), 60) then
            FDJ.Print(L.PLAN_WRONG_SLOT:format(Plan.SlotName(g)))
            return
        end
        Plan.PutInSlot(g, index, itemID, v)
        -- a two-handed weapon and an off-hand item can't be worn together
        local function twoHanded(id) return id and select(4, C_Item.GetItemInfoInstant(id)) == "INVTYPE_2HWEAPON" end
        local mh, oh
        for _, x in ipairs(Plan.GROUPS) do
            if x.key == "mainhand" then mh = x elseif x.key == "offhand" then oh = x end
        end
        if g.key == "mainhand" and twoHanded(itemID) and Plan.ItemsIn(oh, v)[1] then
            Plan.ClearSlot(oh, 1, v)
            FDJ.Print(L.PLAN_TWO_HANDER:format(itemName(itemID) or ("item " .. itemID)))
        elseif g.key == "offhand" and twoHanded(Plan.ItemsIn(mh, v)[1]) then
            Plan.ClearSlot(mh, 1, v)
            FDJ.Print(L.PLAN_OFF_HAND_CLEARS:format(itemName(itemID) or ("item " .. itemID)))
        end
    end

    local function makeTile()
        local t = CreateFrame("Button", nil, body)
        t:SetHeight(TILE_H)
        local fill = Kit.Fill(t, C.panel, 0.9)
        t.surface = fill
        t.edge = Kit.Edge(t, C.borderDim)
        if Addon.Skin and Addon.Skin.Group(t) then
            -- the Classic look: each slot is a light group box on the stone, not a grey slab
            fill:Hide()
            for _, e in ipairs(t.edges or {}) do e:Hide() end
        end
        t.bar = t:CreateTexture(nil, "ARTWORK")
        t.bar:SetPoint("TOPLEFT", 1, -1)
        t.bar:SetPoint("BOTTOMLEFT", 1, 1)
        t.bar:SetWidth(3)
        t.icon = t:CreateTexture(nil, "ARTWORK")
        t.icon:SetSize(32, 32)
        t.icon:SetPoint("LEFT", 10, 0)
        Addon.UIKit.Crop(t.icon)
        t.empty = t:CreateTexture(nil, "ARTWORK", nil, 1)
        t.empty:SetAllPoints(t.icon)
        t.empty:SetColorTexture(RGB(C.field, 1))
        t.rim = iconFrame(t, t.icon)
        t.level = levelPlate(t, t.icon)
        t.plus = Kit.Glyph(t, "fc:icon-plus", 13, C.dim)
        t.name = Kit.Text(t, "normal", C.white)
        t.name:SetWordWrap(true)
        t.src = Kit.Text(t, "tiny", C.muted)
        t.ench = Kit.Text(t, "tiny", C.muted)
        t.ench:Hide()
        t.gain = Kit.Text(t, "small", C.good, "RIGHT")
        t.gain:SetPoint("BOTTOMRIGHT", -8, 6)
        t.hl = t:CreateTexture(nil, "HIGHLIGHT")
        t.hl:SetAllPoints()
        t.hl:SetColorTexture(RGB(C.accent, 0.06))
        if Addon.Native then
            local sheen = t:CreateTexture(nil, "BACKGROUND", nil, 1)
            sheen:SetPoint("TOPLEFT", 1, -1)
            sheen:SetPoint("BOTTOMRIGHT", -1, 1)
            sheen:SetColorTexture(1, 1, 1, 1)
            if not (CreateColor and pcall(sheen.SetGradient, sheen, "VERTICAL",
                CreateColor(1, 0.85, 0.6, 0), CreateColor(1, 0.85, 0.6, 0.07))) then sheen:Hide() end
            t.slotFrame = t:CreateTexture(nil, "OVERLAY")
            t.slotFrame:SetTexture("Interface\\Buttons\\UI-Quickslot2")
            t.slotFrame:SetSize(56, 56)
            t.slotFrame:SetPoint("CENTER", t.icon, "CENTER")
            t.quality = t:CreateTexture(nil, "OVERLAY", nil, 1)
            t.quality:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
            t.quality:SetBlendMode("ADD")
            t.quality:SetSize(60, 60)
            t.quality:SetPoint("CENTER", t.icon, "CENTER")
            t.quality:Hide()
            t.hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            t.hl:SetBlendMode("ADD")
            t.hl:SetAlpha(0.5)
        end
        function t:SetSide(side)
            self.face = side
            local right = side == "R"
            local edge = right and "RIGHT" or "LEFT"
            local inward = right and "LEFT" or "RIGHT"
            self.bar:ClearAllPoints()
            self.bar:SetPoint(edge, right and -1 or 1, 0)
            self.bar:SetWidth(2)
            self.icon:ClearAllPoints()
            self.icon:SetPoint(edge, right and -9 or 9, 0)
            self.plus:SetPoint(inward, right and 12 or -12, 0)
            self.name:SetJustifyH(edge)
            self.src:SetJustifyH(edge)
            self.ench:SetJustifyH(edge)
            self.gain:ClearAllPoints()
            self.gain:SetPoint("BOTTOM" .. inward, right and 8 or -8, 5)
            self.gain:SetJustifyH(inward)
        end

        function t:Layout(width, height, enchant, where, narrow)
            local size = math.min(36, height - 8)
            local line = height < 42 and 2 or 4
            self.icon:SetSize(size, size)
            self.bar:SetHeight(size)
            local right = self.face == "R"
            local edge = right and "TOPRIGHT" or "TOPLEFT"
            local inset = size + 20
            local sign = right and -1 or 1
            local avail = width - inset - 8
            self.name:ClearAllPoints()
            self.name:SetWidth(math.max(1, avail - (self.itemID and 0 or 20)))
            local nameH = math.ceil(self.name:GetStringHeight() or 13)
            local gain = self.gain:GetText()
            local reserve = gain and gain ~= "" and math.ceil(Addon.UIKit.FullWidth(self.gain)) + 9 or 0
            if not self.itemID and not where then
                self.name:SetPoint(edge, inset * sign, -math.floor((height - nameH) * 0.5))
                self.src:Hide()
                self.ench:Hide()
                return
            end
            local src = where and height - nameH >= 16 and fitText(self.src, avail - reserve, where, narrow)
            local srcH = src and math.ceil(self.src:GetStringHeight()) + line or 0
            local ench = not src and enchant and height - nameH >= 17
            local enchH = ench and math.ceil(self.ench:GetStringHeight()) + line or 0
            local y = math.max(1, math.floor((height - nameH - srcH - enchH) * 0.5))
            if not src and not ench and reserve > 0 then
                if nameH + 16 < height then y = 5
                elseif Addon.UIKit.FullWidth(self.name) > avail - reserve then self.gain:SetText("") end
            end
            self.name:SetPoint(edge, inset * sign, -y)
            self.ench:SetShown(ench and true or false)
            self.src:SetShown(src and true or false)
            if reserve > 0 and (src or ench) then
                self.gain:ClearAllPoints()
                local side = right and "LEFT" or "RIGHT"
                self.gain:SetPoint("TOP" .. side, right and 9 or -9, -y - nameH - line + 1)
            elseif reserve > 0 then
                self.gain:ClearAllPoints()
                self.gain:SetPoint(right and "BOTTOMLEFT" or "BOTTOMRIGHT", right and 9 or -9, 5)
            end
            if ench then
                self.ench:ClearAllPoints()
                self.ench:SetPoint(edge, inset * sign, -y - nameH - line)
            end
            if src then
                self.src:ClearAllPoints()
                self.src:SetPoint(edge, inset * sign, -y - nameH - line - enchH)
            end
        end
        t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        t:SetScript("OnEnter", function(self)
            self.hover = true
            self.plus:SetVertexColor(RGB(C.accent))
            if self.itemID then
                itemTip(self, self.itemID)
                if self.enchRow then
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(Addon.TrText(Addon.Tr(L.ENCH_TIP):format(Ench.Name(self.enchRow))), C.good[1], C.good[2], C.good[3], true)
                    GameTooltip:AddLine(Addon.TrText(Ench.Text(self.enchRow)), C.text[1], C.text[2], C.text[3], true)
                    local first = Ench.Route(self.enchRow)[1]
                    if first then
                        local source = first[1] .. (first[2] and first[2] ~= "" and ("  ·  " .. first[2]) or "")
                        GameTooltip:AddLine(Addon.TrText(source), C.muted[1], C.muted[2], C.muted[3], true)
                    end
                    GameTooltip:Show()
                end
            end
        end)
        t:SetScript("OnLeave", function(self)
            self.hover = nil
            Kit.HideTip()
            self.plus:SetVertexColor(RGB(C.dim))
        end)
        local function dropped(self)
            local kind, id = GetCursorInfo()
            if kind == "item" and id then
                ClearCursor()
                placeOn(self.group, self.index, id)
                return true
            end
        end
        t:SetScript("OnReceiveDrag", dropped)
        t:SetScript("OnClick", function(self, button)
            if dropped(self) then return end
            if button == "RightButton" then
                if canEdit() and self.itemID then Plan.ClearSlot(self.group, self.index, state.view) end
                return
            end
            if IsModifiedClick() and self.itemID then linkItem(self.itemID) return end
            local same = state.open and state.open.group == self.group and state.open.index == self.index
            state.open = (not same) and { group = self.group, index = self.index } or nil
            state.page, state.query, state.peek, state.kind = 1, "", nil, nil
            state.mode, state.peekEnch = "items", nil
            refresh()
        end)
        return t
    end

    for side, keys in pairs(DOLL) do
        for row, entry in ipairs(keys) do
            local g = groupByKey(entry[1])
            if g then
                local t = makeTile()
                t.group, t.index, t.row, t.side = g, entry[2], row, side
                t:SetSide(side)
                tiles[#tiles + 1] = t
            end
        end
    end

    local function paintTile(t, weights, tileW, tileH)
        local id = Plan.SlotPick(t.group, t.index, state.view)
        t.itemID = id
        local enchLine = false
        local where, narrow, quality
        local status = "none"
        if id then
            status = mine() and Plan.State(t.group, id) or "missing"
            local name, qc = itemName(id)
            quality = qc
            t.icon:SetTexture(C_Item.GetItemIconByID(id) or 134400)
            t.icon:SetDesaturated(false)
            t.icon:SetAlpha(1)
            t.icon:Show()
            t.empty:Hide()
            t.name:SetText(name or L.LOADING)
            t.name:SetTone(qc or C.text)
            if t.quality then
                local q = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
                local qcol = q and q >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
                if qcol then
                    t.quality:SetVertexColor(qcol.r, qcol.g, qcol.b, 0.85)
                    t.quality:Show()
                else
                    t.quality:Hide()
                end
            end
            if status == "equipped" then where = L.PLAN_EQUIPPED else where, narrow = shortFrom(id) end
            if status == "owned" then
                narrow = Addon.Tr("Stored")
                where = narrow .. (where and ("  ·  " .. where) or "")
            end
            t.src:SetTone(status == "equipped" and C.good or status == "owned" and C.amber or C.muted)
            local txt, tone
            if mine() and status ~= "equipped" then
                txt, tone = upgradeText(wornGear:Gain(t.group, t.index, id))
            elseif mine() then
                txt, tone = upgradeText(wornGear:EnchantGain(t.group, t.index)), "amber"
            elseif Plan.IsBrowse(state.view) then
                -- another class: no gear to compare with, so the item's own points (not an upgrade)
                local v = Plan.PlannedValue(t.group, t.index, id, weights, state.view)
                if v and v > 0 then txt, tone = tostring(math.floor(v + 0.5)), "muted" end
            end
            t.enchRow = Ench and Ench.Planned(t.group, t.index, state.view) or nil
            if t.enchRow and (status == "equipped" or not where) then
                local row = t.enchRow
                local avail = (tileW or 0) - 62 - (txt and 45 or 0)
                enchLine = fitText(t.ench, avail, Ench.Text(row), Ench.ShortName(row))
                local slot = t.group.slots[t.index] or t.group.slots[1]
                local on = mine() and status == "equipped" and Ench.Worn(slot)
                local have = on and on.effect == row.effect
                t.ench:SetTextColor(RGB(have and C.good or (status == "equipped" and C.amber or C.text)))
                if enchLine then where = nil end
            end
            t.gain:SetText(txt or "")
            if tone then t.gain:SetTextColor(RGB(C[tone])) end
        else
            local art = emptyArt(t.group.slots[t.index])
            t.icon:SetTexture(art)
            t.icon:SetShown(art ~= nil)
            t.icon:SetDesaturated(true)
            t.icon:SetAlpha(0.35)
            t.empty:SetShown(art == nil)
            local label = #t.group.slots > 1 and Plan.SlotNameOne(t.group, t.index) or Plan.SlotName(t.group)
            t.name:SetText(label)
            t.name:SetTone(t.group.optional and C.dim or C.muted)
            if t.quality then t.quality:Hide() end
            if t.group.key == "offhand" and track.twoHand then
                where = INVTYPE_2HWEAPON or "Two-handed"
                t.src:SetTone(C.dim)
            end
            t.gain:SetText("")
            t.enchRow = nil
        end
        t.status = status
        t.level(id and not t.group.flavour and id or nil)
        t:Layout(tileW, tileH, enchLine, where, narrow)
        local open = state.open and state.open.group == t.group and state.open.index == t.index
        t.plus:SetShown(not id and canEdit() and not where)
        t.bar:SetShown(id and mine() and status ~= "missing" and not open or false)
        t.bar:SetColorTexture(RGB(C[TONE[status]]))
        if t.rim then Kit.EdgeColor(t.rim, quality or C.border, quality and 0.85 or 0.7) end
        Kit.Paint(t.surface, open and C.accent or id and C.panel or C.field, open and 0.14 or id and 0.9 or 0.52)
        Kit.EdgeColor(t, open and C.accent or C.borderDim, (open or id) and 1 or 0.6)
        if t.nativeChrome and t.nativeChrome.SetBackdropBorderColor then
            if open then t.nativeChrome:SetBackdropBorderColor(1, 0.82, 0, 1) else t.nativeChrome:SetBackdropBorderColor(0.6, 0.6, 0.6, 1) end
        end
        if t.nativeGroup then
            if open then t.nativeGroup:SetBackdropBorderColor(1, 0.82, 0, 1) else t.nativeGroup:SetBackdropBorderColor(0.32, 0.28, 0.23, 1) end
        end
        return status
    end

    local drawer = CreateFrame("Frame", nil, body)
    drawer:SetFrameLevel(body:GetFrameLevel() + 20)
    drawer:EnableMouse(true)
    drawer:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            state.open, state.openKey = nil, nil
            refresh()
        end
    end)
    Kit.Fill(drawer, C.field, 1)
    Kit.Edge(drawer, C.borderDim)
    if Addon.Native and Addon.Skin then Addon.Skin.Panel(drawer) end
    local drawerTop = drawer:CreateTexture(nil, "ARTWORK")
    drawerTop:SetPoint("TOPLEFT", 1, -1)
    drawerTop:SetPoint("TOPRIGHT", -1, -1)
    drawerTop:SetHeight(2)
    Kit.Paint(drawerTop, C.accent, 0.9)
    drawer.close = Kit.CloseButton(drawer, function()
        state.open, state.openKey = nil, nil
        refresh()
    end)
    drawer.close:SetPoint("TOPRIGHT", -4, -6)
    -- the "Back to plan" button does this now
    drawer.close:Hide()
    -- a plain way back to the plan (right-click works too, but nobody knows that)
    drawer.back = Kit.Button(drawer, L.PLAN_BACK, 96, 22, function()
        state.open, state.openKey = nil, nil
        refresh()
    end)
    drawer.back:SetPoint("TOPLEFT", 12, -10)
    -- the slot's items, or the enchants that can go on it
    if Ench then
        drawer.mode = Kit.Segmented(drawer, { { "items", L.ENCH_TAB_ITEMS }, { "ench", L.ENCH_TAB_ENCHANTS } }, function(key)
            state.mode, state.page, state.peek, state.peekEnch = key, 1, nil, nil
            refresh()
        end)
        drawer.mode:SetPoint("LEFT", drawer.back, "RIGHT", 10, 0)
        drawer.mode:SetSize(200, 22)
    end

    -- the drawer: the chosen item along the top (where to get it, and its stats next to what you
    -- wear), then the options for the slot in two columns underneath
    drawer.slot = Kit.Text(drawer, "small", C.muted, "RIGHT")
    drawer.slot:SetPoint("RIGHT", drawer, "TOPRIGHT", -14, -21)
    local TOP_H, ENCH_TOP = 232, 118
    local card = CreateFrame("Frame", nil, drawer)
    card:SetPoint("TOPLEFT", 12, -42)
    card:SetHeight(TOP_H)
    local statBox = CreateFrame("Frame", nil, drawer)
    statBox:SetPoint("TOPLEFT", card, "TOPRIGHT", 24, 0)
    statBox:SetPoint("RIGHT", drawer, "RIGHT", -16, 0)
    statBox:SetHeight(TOP_H)
    local topRule = drawer:CreateTexture(nil, "BORDER")
    Addon.UIKit.PixelLine(topRule)
    topRule:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -10)
    topRule:SetPoint("RIGHT", drawer, "RIGHT", -12, 0)
    Kit.Paint(topRule, C.borderDim, 1)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(36, 36)
    card.icon:SetPoint("TOPLEFT")
    Addon.UIKit.Crop(card.icon)
    card.iconEdge = CreateFrame("Frame", nil, card)
    card.iconEdge:SetPoint("TOPLEFT", card.icon, -1, 1)
    card.iconEdge:SetPoint("BOTTOMRIGHT", card.icon, 1, -1)
    Kit.Edge(card.iconEdge, C.borderDim)
    card.name = Kit.Text(card, "normal", C.white)
    card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -2)
    card.name:SetPoint("RIGHT", -54, 0)
    card.name:SetWordWrap(true)
    card.sub = Kit.Text(card, "tiny", C.muted)
    card.sub:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -4)
    card.sub:SetPoint("RIGHT", -64, 0)
    card.gain = Kit.Text(card, "large", C.good, "RIGHT")
    card.gain:SetPoint("TOPRIGHT", 0, -2)
    card.gainNote = Kit.Text(card, "tiny", C.dim, "RIGHT")
    card.gainNote:SetPoint("TOPRIGHT", card.gain, "BOTTOMRIGHT", 0, -2)
    -- the enchant's name and what it does: these wrap, as some are long
    card.eName = Kit.Text(card, "normal", C.white)
    card.eName:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -2)
    card.eName:SetPoint("RIGHT")
    card.eSub = Kit.Text(card, "tiny", C.muted)
    card.eSub:SetPoint("TOPLEFT", card.eName, "BOTTOMLEFT", 0, -4)
    card.eSub:SetPoint("RIGHT")
    for _, fs in ipairs({ card.eName, card.eSub }) do
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        fs:Hide()
    end
    card.badges = Kit.Text(card, "tiny", C.accent)
    card.badges:SetPoint("TOPLEFT", card.eSub, "BOTTOMLEFT", 0, -8)
    card.badges:SetPoint("RIGHT")
    card.badges:SetWordWrap(true)
    card.badges:Hide()
    card.split = card:CreateTexture(nil, "BORDER")
    card.split:SetPoint("TOPLEFT", card, "TOPRIGHT", 12, 0)
    card.split:SetPoint("BOTTOMLEFT", card, "BOTTOMRIGHT", 12, 0)
    Addon.UIKit.PixelLine(card.split, true)
    Kit.Paint(card.split, C.borderDim, 1)
    card.none = Kit.Text(card, "small", C.dim)
    card.none:SetPoint("TOPLEFT", card.icon, "BOTTOMLEFT", 0, -16)
    card.none:SetPoint("RIGHT")
    card.none:SetJustifyH("LEFT")
    card.none:SetWordWrap(true)

    -- under the route: the item's stats, each next to what it changes from the item you wear
    card.statHead = Kit.Text(card, "tiny", C.accent)
    card.statLines = {}
    local function statLine(i)
        local l = card.statLines[i]
        if l then return l end
        l = {}
        l.name = Kit.Text(card, "small", C.text)
        l.value = Kit.Text(card, "small", C.white, "RIGHT")
        l.delta = Kit.Text(card, "small", C.good, "RIGHT")
        card.statLines[i] = l
        return l
    end
    local function addStats(total, item, slot, class)
        for k, v in pairs(item and item.stats or {}) do
            if k == "DPS" then k = Measure.DpsStat(slot, class) or k end
            total[k] = (total[k] or 0) + v
        end
    end
    local function bothStats(g, index, itemID, item)
        local slot, class = g.slots[index] or g.slots[1], Plan.ClassOf(state.view)
        local with, worn = {}, {}
        addStats(with, item, slot, class)
        if mine() then
            local also, partner = wornGear:Pair(g, itemID)
            addStats(worn, Measure.WornItem(wornGear:Replaces(g, index, itemID)), slot, class)
            if also then addStats(worn, Measure.WornItem(also), also, class) end
            if partner then addStats(with, Measure.Item(partner), slot == 16 and 17 or 16, class) end
        end
        return with, worn
    end
    local function fmt(id, v)
        local s = Measure.BY_ID[id]
        if s and s.pct then return ("%.1f%%"):format(v) end
        return ("%d"):format(math.floor(v + 0.5))
    end
    local function paintStats(id, y)
        for _, l in ipairs(card.statLines) do l.name:Hide() l.value:Hide() l.delta:Hide() end
        card.statHead:Hide()
        local open = state.open
        local compare = mine() and open
        local item = compare and wornGear:Same(open.group, id) or id and Measure.Item(id)
        if not item then return end
        local with, worn = item.stats, {}
        if open then with, worn = bothStats(open.group, open.index, id, item) end
        local weights = Measure.StatValues(Plan.ClassOf(state.view), Plan.SpecOf(state.view))
        local rows = {}
        for _, s in ipairs(Measure.LIST) do
            local a, b = with[s.id] or 0, worn[s.id] or 0
            if a ~= 0 or b ~= 0 then rows[#rows + 1] = { s, a, a - b } end
        end
        if #rows == 0 then return end
        y = 0
        local room = math.floor((card.detailHeight or TOP_H) / 16)
        card.statHead:ClearAllPoints()
        card.statHead:SetPoint("TOPLEFT", statBox, "TOPLEFT", 0, 0)
        card.statHead:SetText((compare and L.PLAN_STATS_VS or L.PLAN_STATS):upper())
        card.statHead:Show()
        y = y + 18
        for i = 1, math.min(#rows, room - 1) do
            local r, l = rows[i], statLine(i)
            l.name:ClearAllPoints()
            l.name:SetPoint("TOPLEFT", statBox, "TOPLEFT", 0, -y)
            -- stats that don't count for your spec (Shadow damage for an Arcane mage) are greyed out
            local counts = (weights[r[1].id] or 0) > 0
            l.name:SetText(counts and r[1].label or FDJ.Paint("dim", Addon.Tr(r[1].label)))
            l.delta:ClearAllPoints()
            l.delta:SetPoint("TOPRIGHT", statBox, "TOPRIGHT", 0, -y)
            l.delta:SetWidth(54)
            l.value:ClearAllPoints()
            l.value:SetPoint("TOPRIGHT", l.delta, "TOPLEFT", -6, 0)
            l.value:SetWidth(120)
            -- what you wear now > what this item has
            local now = r[2] - r[3]
            local newText = r[2] ~= 0 and fmt(r[1].id, r[2]) or "0"
            if compare then
                l.value:SetText(FDJ.Paint("dim", fmt(r[1].id, now) .. "  >  ") .. newText)
            else
                l.value:SetText(r[2] ~= 0 and newText or FDJ.Paint("dim", "-"))
            end
            local d = r[3]
            if compare and math.abs(d) > 0.001 then
                l.delta:SetText((d > 0 and "+" or "-") .. fmt(r[1].id, math.abs(d)))
                l.delta:SetTextColor(RGB(not counts and C.dim or (d > 0 and C.good or C.bad)))
            else
                l.delta:SetText("")
            end
            l.name:Show() l.value:Show() l.delta:Show()
            y = y + 16
        end
    end

    local STEP_H = 36
    card.spine = card:CreateTexture(nil, "BORDER")
    card.spine:SetWidth(2)
    Kit.Paint(card.spine, C.borderDim, 1)
    card.steps = {}
    local function routeStep(i)
        local st = card.steps[i]
        if st then return st end
        st = CreateFrame("Frame", nil, card)
        st:SetHeight(STEP_H)
        st.dot = st:CreateTexture(nil, "ARTWORK")
        st.dot:SetSize(10, 10)
        st.dot:SetPoint("TOPLEFT", 13, -3)
        st.dot:SetTexture(FDJ.Glyph("fc:ui-dot"))
        st.num = Kit.Text(st, "tiny", C.dim, "RIGHT")
        st.num:SetPoint("RIGHT", st.dot, "LEFT", -5, 0)
        st.title = Kit.Text(st, "small", C.white)
        st.title:SetPoint("TOPLEFT", 34, 0)
        st.title:SetPoint("RIGHT")
        st.detail = Kit.Text(st, "tiny", C.muted)
        st.detail:SetPoint("TOPLEFT", st.title, "BOTTOMLEFT", 0, -3)
        st.detail:SetPoint("RIGHT")
        for _, fs in ipairs({ st.title, st.detail }) do
            fs:SetJustifyH("LEFT")
            if fs.SetWordWrap then fs:SetWordWrap(true) end
            if fs.SetMaxLines then fs:SetMaxLines(3) end
        end
        st.track = st:CreateTexture(nil, "ARTWORK")
        st.track:SetPoint("TOPLEFT", st.detail, "BOTTOMLEFT", 0, -4)
        st.track:SetSize(120, 3)
        Kit.Paint(st.track, C.borderDim, 1)
        st.fill = st:CreateTexture(nil, "OVERLAY")
        st.fill:SetPoint("LEFT", st.track, "LEFT")
        st.fill:SetHeight(3)
        Kit.Paint(st.fill, C.accent, 1)
        card.steps[i] = st
        return st
    end

    card.pin = CreateFrame("Frame", nil, card)
    card.pin:SetSize(54, 26)
    card.pin:SetPoint("BOTTOMLEFT")
    local function routeSpot()
        local p = card.route and card.route.pin
        if p then return p.m, p.x, p.y, p.label end
    end
    card.pinB = Kit.MapPinButton(card.pin, 26, routeSpot)
    card.pinB:SetPoint("LEFT", 0, 0)
    card.wayB = Kit.WaypointButton(card.pin, 26, routeSpot)
    card.wayB:SetPoint("LEFT", card.pinB, "RIGHT", 2, 0)
    card.journal = Kit.Button(card, L.PLAN_ROUTE_JOURNAL, nil, 24, nil, nil, "fc:icon-journal")
    card.journal:SetPoint("LEFT", card.pin, "RIGHT", 6, 0)

    local optsBox = CreateFrame("Frame", nil, drawer)
    optsBox:SetPoint("TOPLEFT", topRule, "BOTTOMLEFT", 0, -10)
    optsBox:SetPoint("BOTTOMRIGHT", -12, 12)

    drawer.tail = CreateFrame("Frame", nil, optsBox)
    drawer.tail:SetSize(1, 20)
    drawer.tail:SetPoint("TOPRIGHT")
    drawer.any = Kit.Button(optsBox, L.PLAN_ANY_LEVEL, nil, 20, function()
        state.any = not state.any
        state.page = 1
        refresh()
    end)
    drawer.any:SetPoint("TOPRIGHT", drawer.tail, "TOPLEFT")
    drawer.any:HookScript("OnEnter", function(self)
        Kit.Tip(self, L.PLAN_ANY_LEVEL, L.PLAN_ANY_LEVEL_TIP:format(target()))
        GameTooltip:Show()
    end)
    drawer.any:HookScript("OnLeave", function() GameTooltip:Hide() end)
    drawer.search = Kit.Input(optsBox, 140, 20, L.PLAN_SEARCH, function(_, text, user)
        if not user then return end
        state.query = text or ""
        state.page = 1
        FDJ.Debounce("plansearch", 0.25, function() refresh() end)
    end, nil, "fc:icon-search")
    drawer.search:SetPoint("TOPLEFT")
    local RAID, TIER, ALL = "Raid gear", "Tier 1", "All gear"
    local REWARDS = { ["Dungeon gear"] = "dungeon", PvP = "pvp", Reputation = "rep" }
    local function raidLevel() return target() >= 60 or state.any end
    drawer.kind = Kit.Button(optsBox, ALL, 126, 20, function(self)
        local items = {}
        local function choice(label, value, count)
            items[#items + 1] = { text = label, tag = count and tostring(count), checked = state.kind == value, onClick = function()
                state.kind, state.page = value, 1
                refresh()
            end }
        end
        choice(ALL)
        choice("Dungeon gear", "Dungeon gear")
        if raidLevel() then
            choice(RAID, RAID)
            if Plan.TierSlots[state.open.group.key] then choice(TIER, TIER) end
        end
        choice("PvP", "PvP")
        choice("Reputation", "Reputation")
        local names = {}
        for k in pairs(state.kinds or {}) do names[#names + 1] = k end
        table.sort(names)
        for _, k in ipairs(names) do choice(k, k, state.kinds[k]) end
        Kit.Menu(self, items, 200)
    end, "dropdown")
    drawer.none = Kit.Text(optsBox, "small", C.dim)
    drawer.none:SetPoint("TOPLEFT", 0, -36)
    drawer.none:SetText(L.PLAN_NO_OPTIONS)
    drawer.pageText = Kit.Text(optsBox, "tiny", C.dim, "RIGHT")
    drawer.prev = Kit.IconButton(optsBox, "fc:icon-chevron-up", 20, nil, function()
        state.page = math.max(1, state.page - 1)
        refresh()
    end)
    drawer.next = Kit.IconButton(optsBox, "fc:icon-chevron-down", 20, nil, function()
        state.page = state.page + 1
        refresh()
    end)
    local function paintPager(pages, at)
        drawer.next:ClearAllPoints()
        drawer.next:SetPoint(at)
        drawer.prev:ClearAllPoints()
        drawer.prev:SetPoint(at, -22, 0)
        drawer.pageText:ClearAllPoints()
        drawer.pageText:SetPoint("RIGHT", drawer.prev, "LEFT", -4, 0)
        drawer.pageText:SetText(pages > 1 and (state.page .. " / " .. pages) or "")
        drawer.tail:SetWidth(pages > 1 and at == "TOPRIGHT" and 56 + math.ceil(Addon.UIKit.FullWidth(drawer.pageText)) or 1)
        drawer.prev:SetShown(pages > 1)
        drawer.next:SetShown(pages > 1)
        drawer.prev:SetEnabled(state.page > 1)
        drawer.next:SetEnabled(state.page < pages)
        drawer.prev:SetAlpha(state.page > 1 and 1 or 0.5)
        drawer.next:SetAlpha(state.page < pages and 1 or 0.5)
    end
    optsBox:EnableMouseWheel(true)
    optsBox:SetScript("OnMouseWheel", function(_, delta)
        if delta > 0 and drawer.prev:IsShown() and drawer.prev:IsEnabled() then drawer.prev:Click()
        elseif delta < 0 and drawer.next:IsShown() and drawer.next:IsEnabled() then drawer.next:Click() end
    end)

    local OPT_H = 46
    local paintCard
    drawer.options = {}
    local function optionButton(i)
        local b = drawer.options[i]
        if b then return b end
        b = CreateFrame("Button", nil, optsBox)
        b:SetHeight(OPT_H)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.mark = b:CreateTexture(nil, "ARTWORK")
        b.mark:SetPoint("TOPLEFT")
        b.mark:SetPoint("BOTTOMLEFT")
        b.mark:SetWidth(2)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(28, 28)
        b.icon:SetPoint("LEFT", 8, 0)
        b.rim = iconFrame(b, b.icon)
        b.level = levelPlate(b, b.icon)
        Addon.UIKit.Crop(b.icon)
        b.name = Kit.Text(b, "small", C.white)
        b.name:SetPoint("TOPLEFT", 45, -4)
        b.name:SetPoint("RIGHT", -56, 0)
        b.name:SetJustifyH("LEFT")
        b.name:SetWordWrap(true)
        b.from = Kit.Text(b, "tiny", C.muted)
        b.from:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -3)
        b.from:SetPoint("RIGHT", -56, 0)
        b.from:SetJustifyH("LEFT")
        b.from:SetWordWrap(false)
        local function spot()
            local p = b.spot
            if p then return p.m, p.x, p.y, p.label end
        end
        b.pinB = Kit.MapPinButton(b, 22, spot)
        b.pinB:SetPoint("RIGHT", -6, 0)
        b.wayB = Kit.WaypointButton(b, 22, spot)
        b.wayB:SetPoint("RIGHT", b.pinB, "LEFT", -2, 0)
        b.pinB:Hide()
        b.wayB:Hide()
        function b:Lit(on)
            for _, x in ipairs({ self.pinB, self.wayB }) do
                x:SetAlpha(on and 1 or 0.35)
                if x.icon and x.icon.SetDesaturated then x.icon:SetDesaturated(not on) end
            end
        end
        for _, x in ipairs({ b.pinB, b.wayB }) do
            x:HookScript("OnEnter", function() b:Lit(true) end)
            x:HookScript("OnLeave", function() if not b:IsMouseOver() then b:Lit(false) end end)
        end
        b:Lit(false)
        b.gain = Kit.Text(b, "small", C.good, "RIGHT")
        b.gain:SetPoint("RIGHT", -6, 0)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(RGB(C.accent, 0.08))
        if Addon.Native then
            b.hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            b.hl:SetBlendMode("ADD")
            b.hl:SetVertexColor(1, 0.82, 0.4, 0.6)
            b.quality = b:CreateTexture(nil, "OVERLAY")
            b.quality:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
            b.quality:SetBlendMode("ADD")
            b.quality:SetSize(38, 38)
            b.quality:SetPoint("CENTER", b.icon, "CENTER")
            b.quality:Hide()
        end
        b:SetScript("OnEnter", function(self)
            self:Lit(true)
            state.peek = self.itemID
            paintCard()
            itemTip(self, self.itemID)
        end)
        b:SetScript("OnLeave", function(self)
            if not self:IsMouseOver() then self:Lit(false) end
            Kit.HideTip()
            state.peek = nil
            paintCard()
        end)
        b:SetScript("OnClick", function(self)
            if IsModifiedClick() then linkItem(self.itemID) return end
            -- picking an item puts it in the slot and goes back to the character page
            if state.open then
                placeOn(state.open.group, state.open.index, self.itemID)
                state.open, state.peek = nil, nil
                refresh()
            end
        end)
        drawer.options[i] = b
        return b
    end
    local ENCH_H = 50
    drawer.enchOptions = {}
    local function enchButton(i)
        local b = drawer.enchOptions[i]
        if b then return b end
        b = CreateFrame("Button", nil, optsBox)
        b:SetHeight(ENCH_H)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.mark = b:CreateTexture(nil, "ARTWORK")
        b.mark:SetPoint("TOPLEFT")
        b.mark:SetPoint("BOTTOMLEFT")
        b.mark:SetWidth(2)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(26, 26)
        b.icon:SetPoint("LEFT", 10, 0)
        b.rim = iconFrame(b, b.icon)
        b.clear = Kit.Glyph(b, "fc:icon-minus", 14, C.muted, "OVERLAY")
        b.clear:SetPoint("CENTER", b.icon)
        Addon.UIKit.Crop(b.icon)
        b.name = Kit.Text(b, "small", C.white)
        b.name:SetPoint("TOPLEFT", 45, -9)
        b.name:SetPoint("RIGHT", -48, 0)
        b.name:SetWordWrap(true)
        b.name:SetJustifyH("LEFT")
        b.badge = Kit.Text(b, "tiny", C.accent, "RIGHT")
        b.badge:SetPoint("TOPRIGHT", -9, -9)
        b.from = Kit.Text(b, "tiny", C.muted)
        b.from:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4)
        b.from:SetPoint("RIGHT", -48, 0)
        b.from:SetJustifyH("LEFT")
        b.from:SetWordWrap(true)
        if b.from.SetMaxLines then b.from:SetMaxLines(2) end
        b.gain = Kit.Text(b, "small", C.good, "RIGHT")
        b.gain:SetPoint("BOTTOMRIGHT", -9, 9)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(RGB(C.accent, 0.08))
        if Addon.Native then
            b.hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            b.hl:SetBlendMode("ADD")
            b.hl:SetVertexColor(1, 0.82, 0.4, 0.6)
        end
        b:SetScript("OnEnter", function(self)
            state.peekEnch = self.row or false
            paintCard()
            if self.row then Ench.Tip(self, self.row) end
        end)
        b:SetScript("OnLeave", function()
            Kit.HideTip()
            GameTooltip:Hide()
            state.peekEnch = nil
            paintCard()
        end)
        b:SetScript("OnClick", function(self)
            local open = state.open
            if not (open and canEdit()) then return end
            Ench.Set(open.group, open.index, self.row and self.row.spell or nil, state.view)
        end)
        drawer.enchOptions[i] = b
        return b
    end
    drawer:Hide()

    local searchNames = {}
    local function matchesDungeon(d, query)
        if not d then return false end
        local names = searchNames[d]
        if not names then
            names = FDJ.DungeonTitle(d):lower()
            if d.family then names = names .. "\n" .. d.family:lower() .. " " .. d.name:lower() end
            if d.short then names = names .. "\n" .. d.short:lower() end
            if d.key == "ubrs" then names = names .. "\nupper blackrock spire" end
            if d.key == "lbrs" then names = names .. "\nlower blackrock spire" end
            if d.key == "raid_hyjal" then names = names .. "\nhyjal summit\nmount hyjal" end
            searchNames[d] = names
        end
        return names:find(query, 1, true) ~= nil
    end

    -- A shared item can come from several wings. Keep the matching one
    -- selected in the results, directions and Journal shortcut.
    local function sourceFor(id, query, requireMatch)
        local sources = FDJ.LootSources[id]
        if sources and query and query ~= "" then
            for _, src in ipairs(sources) do
                local boss = src.boss
                if boss and (boss.n:lower():find(query, 1, true)
                    or matchesDungeon(boss.dungeon, query)) then
                    return boss, src.odds
                end
            end
        end
        if not requireMatch then return Plan.Source(id) end
    end

    local function candidates(g)
        local query = (state.query or ""):lower()
        local cls = Plan.ClassOf(state.view)
        local raidOnly, tierOnly = state.kind == RAID, state.kind == TIER
        local rewardOnly = REWARDS[state.kind]
        local wanted = tonumber(query:match("^%s*(%d+)%s*$"))
        if wanted and not Plan.TierTokens[wanted] then
            -- An exact item ID bypasses the list. A tier token can match several pieces.
            if not Plan.AllowedForClass(wanted, cls) then return {} end
            if tierOnly and not Plan.TierByItem[wanted] then return {} end
            if raidOnly and not (Plan.RaidGear[wanted] or Plan.TierByItem[wanted]) then return {} end
            if rewardOnly and not Plan.RewardFits(wanted, rewardOnly) then return {} end
            if Plan.OtherSideOnly(wanted) then return {} end
            if Plan.Fits(wanted, g, cls, 60) and (not rewardOnly or Advisor.CanWear(wanted, cls, 60)) then return { wanted } end
            return {}
        end
        -- shirts are only for looks: offer the craftable ones (and any that drop), by name, no scores
        if g.flavour then
            local out = {}
            local pool = {}
            for id in pairs(Plan.Crafted and Plan.Crafted() or {}) do pool[id] = true end
            for id in pairs(FDJ.LootSources or {}) do pool[id] = true end
            for id in pairs(Plan.QuestRewards and Plan.QuestRewards() or {}) do pool[id] = true end
            for _, id in ipairs(g.key == "tabard" and Plan.Tabards or {}) do pool[id] = true end
            for id in pairs(pool) do
                if Plan.SlotFor(id) == g then
                    local name = C_Item.GetItemInfo(id) or (Plan.ItemNames and Plan.ItemNames[id])
                    if not name then C_Item.RequestLoadItemDataByID(id) end
                    if query == "" or (name and name:lower():find(query, 1, true)) then out[#out + 1] = id end
                end
            end
            local function nm(id) return C_Item.GetItemInfo(id) or (Plan.ItemNames and Plan.ItemNames[id]) or "" end
            table.sort(out, function(a, b) return nm(a) < nm(b) end)
            state.kinds = nil
            return out
        end
        local weights = Measure.StatValues(Plan.ClassOf(state.view), Plan.SpecOf(state.view))
        local list, waiting = {}, 0
        if not raidOnly and not tierOnly and not rewardOnly then
            list, waiting = Advisor.Contenders(g, { level = target(), any = state.any, weights = weights, class = cls })
        end
        state.waiting = waiting or 0
        if (target() >= 60 or state.any or Plan.ActiveName and tostring(Plan.ActiveName()):find("Pre%-raid")) and Advisor.Curated and not raidOnly and not tierOnly and not rewardOnly then
            local curated = Advisor.Curated(g, { level = 60, weights = weights, spec = Plan.SpecOf(state.view), class = cls })
            if curated and curated[1] then
                local merged, seen = {}, {}
                for _, e in ipairs(curated) do if not seen[e.id] then seen[e.id] = true; merged[#merged + 1] = e end end
                for _, e in ipairs(list) do if not seen[e.id] then seen[e.id] = true; merged[#merged + 1] = e end end
                list = merged
            end
        end
        local weapon = g.key == "mainhand" or g.key == "offhand" or g.key == "ranged"
        local kinds, out, seen = {}, {}, {}
        local function consider(id)
            if seen[id] then return end
            seen[id] = true
            local kind = weapon and select(3, C_Item.GetItemInfoInstant(id)) or nil
            if kind == "" then kind = nil end
            if kind then kinds[kind] = (kinds[kind] or 0) + 1 end
            if state.kind and not raidOnly and not tierOnly and not rewardOnly and kind ~= state.kind then return end
            if query ~= "" then
                local name = C_Item.GetItemInfo(id) or Plan.ItemNames[id] or ""
                local tier = Plan.TierByItem[id]
                local token = tier and Plan.TierToken(id)
                local src = Plan.ItemSource and Plan.ItemSource[id]
                if not name:lower():find(query, 1, true)
                    and not (src and ((src[2] or ""):lower():find(query, 1, true) or Plan.SourceDetail(id, src):lower():find(query, 1, true)))
                    and not (token and (token == wanted or (Plan.ItemNames[token] or ""):lower():find(query, 1, true)))
                    and not (tier and tier[1]:lower():find(query, 1, true))
                    and not sourceFor(token or id, query, true) then return end
            end
            out[#out + 1] = id
        end
        for _, e in ipairs(list) do consider(e.id) end
        if not raidOnly and not tierOnly then
            local items, loading = Advisor.RewardOptions(g, cls, target(), state.any, rewardOnly, seen)
            state.waiting = math.max(state.waiting, loading)
            for _, id in ipairs(items) do consider(id) end
        end
        if raidLevel() and not rewardOnly then
            for _, id in ipairs(Advisor.RaidOptions(g, cls, math.max(60, target()), tierOnly)) do consider(id) end
        end
        if not rewardOnly then state.kinds = weapon and kinds or nil end
        -- the biggest upgrade first (a two-hander counts against the off hand too)
        local gain, at = {}, {}
        for i, id in ipairs(out) do
            local index = state.open and state.open.index or 1
            if C_Item.GetItemInfo(id) then
                gain[id] = mine() and wornGear:Gain(g, index, id, true) or not mine() and Plan.PlannedValue(g, index, id, weights, state.view) or nil
            end
            at[id] = i
        end
        table.sort(out, function(a, b)
            local x, y = gain[a], gain[b]
            if (x ~= nil) ~= (y ~= nil) then return x ~= nil end
            if x and y and math.abs(x - y) > 0.001 then return x > y end
            return at[a] < at[b]
        end)
        return out
    end

    local function routeFor(itemID)
        local special = Plan.SpecialRoute(itemID)
        if special then return special end
        local boss, odds = sourceFor(itemID, (state.query or ""):lower())
        if boss and boss.unverified then
            return { steps = { { "Source unverified", Addon.Tr("Possible drop in %s"):format(FDJ.DungeonTitle(boss.dungeon)) } } }
        end
        if boss and boss.dungeon then
            local d = boss.dungeon
            local title = FDJ.DungeonTitle(d)
            local door = FDJ.EntranceSpot and FDJ.EntranceSpot(d.key)
            local lv = FDJ.Level()
            local range = d.range and L.PLAN_LEVELS:format(d.range[1], d.range[2]) or ""
            local inRange = d.range and lv >= d.range[1] - 2 and lv <= d.range[2]
            local route = {
                steps = {
                    { L.PLAN_ROUTE_TRAVEL:format(door and door.zone or (d.zone ~= "" and d.zone) or title),
                      door and L.PLAN_ROUTE_DOOR:format(door.x * 100, door.y * 100) or "" },
                    { L.PLAN_ROUTE_ENTER:format(title), range .. (inRange and ("  ·  " .. FDJ.Paint("good", L.PLAN_IN_RANGE)) or "") },
                    { boss.trash and boss.n or L.PLAN_ROUTE_DEFEAT:format(boss.n),
                      boss.reward and "Quest reward" or boss.uncertain and "Boss unconfirmed" or
                      (boss.trash and boss.sourceLabel and not odds and (boss.tip or boss.sourceLabel)) or
                      (odds and L.PLAN_ROUTE_ODDS:format(FDJ.DropPercent(odds)) or L.PLAN_ROUTE_NO_ODDS), odds = odds },
                },
                pin = door and { m = door.m, x = door.x, y = door.y, label = title },
                dungeon = d,
            }
            local sources = FDJ.LootSources[itemID]
            if sources and #sources > 1 then
                local places, added = {}, {}
                for _, src in ipairs(sources) do
                    local other = src.boss
                    if other ~= boss and not other.unverified and not other.uncertain then
                        local place = FDJ.DungeonTitle(other.dungeon) .. "  ·  " .. other.n
                        if not added[place] then places[#places + 1], added[place] = place, true end
                    end
                end
                if #places > 0 then
                    route.steps[4] = { "Also available from", table.concat(places, "\n", 1, math.min(3, #places)) }
                end
            end
            return route
        end
        local q, qid = Plan.QuestFor(itemID)
        if q then
            local Quests = FDJ.Quests
            local step = Quests and Quests.Step and Quests.Step(qid)
            local spot = Quests and Quests.Spot and Quests.Spot(qid)
            local steps = {}
            if step then
                steps[#steps + 1] = { L.PLAN_ROUTE_START:format(step.title or Quests.Title(step.qid)),
                    step.by and L.PLAN_ROUTE_FROM:format(step.by, step.at or q.at or "?") or "" }
                steps[#steps + 1] = { L.PLAN_ROUTE_CHAIN:format(step.index, step.count), q.at or "" }
            else
                steps[#steps + 1] = { L.PLAN_ROUTE_START:format(q.t), q.by and L.PLAN_ROUTE_FROM:format(q.by, q.at or "?") or (q.at or "") }
            end
            steps[#steps + 1] = { L.PLAN_ROUTE_REWARD:format(q.t), L.PLAN_ROUTE_REWARD_SUB:format(q.req or q.lv or 1) }
            return { steps = steps, pin = spot and { m = spot.m, x = spot.x, y = spot.y, label = q.t } }
        end
        local src = Plan.ItemSource and Plan.ItemSource[itemID]
        if src then
            local kind, what, where = src[1], src[2] or "", Plan.SourceDetail(itemID, src)
            if kind == "unknown" then return { steps = { { L.PLAN_SRC_SHORT_unknown, "" } } } end
            local steps = {}
            if kind == "craft" then
                -- the recipe first, then the craft
                if where ~= "" then steps[#steps + 1] = { L.PLAN_SRC_RECIPE, where } end
                steps[#steps + 1] = { L.PLAN_SRC_CRAFT:format(Addon.TrText(what)), "" }
            elseif kind == "world" then
                steps[1] = { L.PLAN_SRC_WORLD, where ~= "" and where or L.PLAN_SRC_WORLD_SUB }
                -- what it goes for on the Auction House, from your last scan
                local AH = Addon.Auctions
                local e = AH and AH.Store and AH.Store().items and AH.Store().items[itemID]
                if e and e.min and AH.Money then
                    steps[2] = { L.PLAN_SRC_WORLD_AH, AH.Money(e.min) .. "  ·  " .. (AH.Ago and AH.Ago(e.t) or "") }
                end
            else
                local title = L["PLAN_SRC_" .. kind]
                steps[1] = { title and title:format(what) or what, where }
                local cost = (kind == "vendor" or kind == "pvp" or kind == "rep") and Plan.CostText and Plan.CostText(itemID)
                if cost then steps[2] = { L.PLAN_SRC_COST:format(cost), "" } end
            end
            return { steps = steps }
        end
        return nil
    end

    drawer.routeFor = routeFor

    -- the card in Enchants mode: the enchant under the mouse, or the one planned, and where it comes from
    local function paintEnchCard()
        local open = state.open
        for _, st in ipairs(card.steps) do st:Hide() end
        card.spine:Hide()
        card.pin:Hide()
        card.journal:Hide()
        card.none:Hide()
        paintStats(nil, 0)
        card.name:SetText("")
        card.sub:SetText("")
        card.gain:SetText("")
        card.gainNote:SetText("")
        card.eName:Show()
        card.eSub:Show()
        card.badges:Hide()
        card.split:Hide()
        local row = state.peekEnch
        if row == nil then row = Ench.Planned(open.group, open.index, state.view) end
        if not row then
            card.icon:SetTexture(nil)
            Kit.EdgeColor(card.iconEdge, C.borderDim)
            card.eName:SetText(L.ENCH_NONE)
            card.eName:SetTextColor(RGB(C.dim))
            card.eSub:SetText(slotLabel(open.group, open.index))
            return
        end
        card.icon:SetTexture(Ench.Icon(row))
        Kit.EdgeColor(card.iconEdge, C.accent, 0.75)
        card.split:Show()
        card.eName:SetText(Ench.ShortName(row))
        card.eName:SetTextColor(RGB(C.white))
        local sub = Ench.Text(row)
        if Ench.Scored(row) then
            local item = Plan.SlotPick(open.group, open.index, state.view)
            local weights = Measure.StatValues(Plan.ClassOf(state.view), Plan.SpecOf(state.view))
            local pts = Ench.Value(row, weights, item, open.group.slots[open.index] or open.group.slots[1], Plan.ClassOf(state.view))
            sub = sub .. "  ·  " .. L.ENCH_POINTS:format(("%+d"):format(math.floor(pts + 0.5)))
        else
            sub = sub == Ench.ShortName(row) and L.ENCH_NOT_SCORED or (sub .. "  ·  " .. L.ENCH_NOT_SCORED)
        end
        card.eSub:SetText(sub)
        local tags = drawer.recommendations and drawer.recommendations[row]
        if tags then
            card.badges:SetText(tags)
            card.badges:Show()
        end
        local y = 2
        local shown = 0
        for i, s in ipairs(Ench.Route(row)) do
            local st = routeStep(i)
            st:ClearAllPoints()
            st:SetPoint("TOPLEFT", statBox, "TOPLEFT", 0, -y)
            st:SetPoint("RIGHT", statBox, "RIGHT")
            st.num:SetText(i)
            st.title:SetText(s[1])
            st.detail:SetText(s[2] or "")
            st.track:Hide()
            st.fill:Hide()
            st:Show()
            local used = (st.title:GetStringHeight() or 12) + 3 + (st.detail:GetStringHeight() or 10) + 10
            local h = math.max(s[2] and s[2] ~= "" and STEP_H or 26, math.ceil(used))
            -- only the steps there is room for; the tooltip has them all
            if y + h > ENCH_TOP + 8 and i > 1 then
                st:Hide()
                break
            end
            st:SetHeight(h)
            st.dot:SetVertexColor(RGB(C.muted))
            shown = i
            y = y + h
        end
        if shown > 0 then
            card.steps[shown].dot:SetVertexColor(RGB(C.accent))
            card.spine:ClearAllPoints()
            card.spine:SetPoint("TOP", card.steps[1].dot, "CENTER", 0, -2)
            card.spine:SetPoint("BOTTOM", card.steps[shown].dot, "CENTER", 0, 2)
            card.spine:SetShown(shown > 1)
        end
    end

    -- Leave the full source and recommendations in the preview.
    local function paintEnchList(optsH, available)
        local open = state.open
        local view = state.view
        local item = Plan.SlotPick(open.group, open.index, view)
        local cls = Plan.ClassOf(view)
        local weights = Measure.StatValues(cls, Plan.SpecOf(view))
        local list = {}
        drawer.recommendations = {}
        if item then
            local ranked = Ench.Ranked(open.group, open.index, view, weights)
            if #ranked > 0 then
                list[1] = { none = true }
                for _, e in ipairs(ranked) do
                    list[#list + 1] = e
                    local tag = e.best and L.ENCH_BEST or ""
                    if e.guide then tag = tag .. (tag ~= "" and "  ·  " or "") .. L.ENCH_GUIDE end
                    if e.sim then tag = tag .. (tag ~= "" and "  ·  " or "") .. L.ENCH_SIM end
                    if tag ~= "" then drawer.recommendations[e.row] = tag end
                end
            end
        end
        drawer.none:SetText(item and L.ENCH_NO_OPTIONS or L.ENCH_NEEDS_ITEM)
        local rows = math.max(1, math.floor((optsH - 24) / (ENCH_H + 2)))
        local cols = available >= 560 and 2 or 1
        local per = rows * cols
        local colW = math.floor((available - (cols - 1) * 10) / cols)
        local pages = math.max(1, math.ceil(#list / per))
        state.page = math.min(state.page, pages)
        local planned = Ench.Planned(open.group, open.index, view)
        local wornRow = mine() and Ench.Worn(open.group.slots[open.index] or open.group.slots[1]) or nil
        local wornItem = mine() and GetInventoryItemID("player", open.group.slots[open.index] or open.group.slots[1])
        local avail = colW - 45 - 48
        local first = (state.page - 1) * per
        local shown = 0
        for i = 1, per do
            local e = list[first + i]
            if e then
                shown = shown + 1
                local b = enchButton(i)
                b.row = e.row
                b:ClearAllPoints()
                local col, row = math.floor((i - 1) / rows), (i - 1) % rows
                b:SetPoint("TOPLEFT", col * (colW + 10), -(row * (ENCH_H + 2)))
                b:SetWidth(colW)
                local here
                b.clear:SetShown(e.none == true)
                b.name:ClearAllPoints()
                b.name:SetPoint("TOPLEFT", 45, e.none and -17 or -9)
                b.name:SetPoint("RIGHT", -48, 0)
                b.badge:SetText(e.best and L.ENCH_BEST or "")
                if e.none then
                    here = planned == nil
                    b.icon:SetTexture(nil)
                    b.name:SetText(L.ENCH_NONE)
                    b.name:SetTone(C.muted)
                    b.from:SetText("")
                    b.gain:SetText("")
                else
                    here = planned == e.row
                    b.icon:SetTexture(Ench.Icon(e.row))
                    local name, what = Ench.ShortName(e.row), Ench.Text(e.row)
                    b.name:SetText(name)
                    b.name:SetTone(here and C.accent or C.white)
                    local origin = e.guide and e.sim and "Wowhead / WoWSims" or e.guide and "Wowhead" or e.sim and "WoWSims"
                    if wornRow and wornItem == item and wornRow.effect == e.row.effect then origin = L.PLAN_EQUIPPED end
                    local where = origin or Ench.SourceText(e.row)
                    local detail = what == name and where or what .. "  ·  " .. where
                    b.from:SetTone(origin and C.text or C.muted)
                    fitText(b.from, avail, detail, what ~= name and what or where, origin)
                    if Ench.Scored(e.row) then
                        local pts = math.floor(e.value + 0.5)
                        b.gain:SetText(pts ~= 0 and ("%+d"):format(pts) or "")
                        b.gain:SetTextColor(RGB(pts > 0 and C.good or C.dim))
                    else
                        b.gain:SetText("")
                    end
                end
                if b.rim then Kit.EdgeColor(b.rim, here and C.accent or C.border) end
                b.bg:SetColorTexture(RGB(here and C.accent or C.panel, here and 0.15 or (row % 2 == 0 and 0.68 or 0.45)))
                b.mark:SetColorTexture(RGB(C.accent, here and 1 or 0))
                b:Show()
            end
        end
        for i = shown + 1, #drawer.enchOptions do drawer.enchOptions[i]:Hide() end
        drawer.none:SetShown(shown == 0)
        paintPager(pages, "BOTTOMRIGHT")
        paintCard()
    end

    paintCard = function()
        local open = state.open
        if not open then return end
        if state.mode == "ench" and Ench then return paintEnchCard() end
        card.eName:Hide()
        card.eSub:Hide()
        card.badges:Hide()
        card.split:Hide()
        local id = state.peek or Plan.SlotPick(open.group, open.index, state.view) or state.firstOption
        card.itemID = id
        for _, st in ipairs(card.steps) do st:Hide() end
        card.spine:Hide()
        card.pin:Hide()
        card.journal:Hide()
        if not id then
            card.icon:SetTexture(nil)
            card.name:SetText(L.PLAN_NOTHING)
            card.name:SetTextColor(RGB(C.dim))
            card.sub:SetText(slotLabel(open.group, open.index))
            card.gain:SetText("")
            card.gainNote:SetText("")
            card.none:SetText(L.PLAN_ROUTE_EMPTY)
            card.none:Show()
            paintStats(nil, 0)
            return
        end
        local name, qc = itemName(id)
        card.icon:SetTexture(C_Item.GetItemIconByID(id) or 134400)
        Kit.EdgeColor(card.iconEdge, qc or C.borderDim, qc and 0.9 or 1)
        card.name:SetText(name or L.LOADING)
        card.name:SetTextColor(RGB(qc or C.text))
        local status = mine() and Plan.State(open.group, id) or "missing"
        local statusText = status == "equipped" and FDJ.Paint("good", L.PLAN_EQUIPPED)
            or status == "owned" and FDJ.Paint("amber", Addon.Tr("Stored")) or FDJ.Paint("muted", L.PLAN_TO_GET)
        card.sub:SetText(mine() and statusText or slotLabel(open.group, open.index))
        local weights = Measure.StatValues(Plan.ClassOf(state.view), Plan.SpecOf(state.view))
        local txt, tone
        if mine() and status ~= "equipped" then
            txt, tone = upgradeText(wornGear:Gain(open.group, open.index, id, true))
        end
        card.gain:SetText(txt or "")
        if tone then card.gain:SetTextColor(RGB(C[tone])) end
        card.gainNote:SetText("")

        local route = routeFor(id)
        card.none:SetShown(route == nil)
        if not route then
            card.none:SetText(L.PLAN_ROUTE_UNKNOWN)
            paintStats(id, 36 + 16 + math.ceil(card.none:GetStringHeight() or 14) + 18)
            return
        end
        local top = math.max(46, math.ceil(card.name:GetStringHeight() or 13) + 30)
        local function laySteps(tight)
            local y = top
            for i, s in ipairs(route.steps) do
                local st = routeStep(i)
                local detail = s[2] or ""
                st:ClearAllPoints()
                st:SetPoint("TOPLEFT", 0, -y)
                st:SetPoint("RIGHT")
                st.num:SetText(i)
                st.title:SetText(tight and detail ~= "" and s[1] .. FDJ.Paint("muted", "  ·  " .. detail) or s[1])
                st.detail:SetText(tight and "" or detail)
                local last = i == #route.steps
                st.dot:SetVertexColor(RGB(last and C.accent or C.muted))
                local odds = s.odds ~= nil and not tight
                st.track:SetShown(odds)
                st.fill:SetShown(odds)
                if odds then st.fill:SetWidth(math.max(2, 120 * math.min(1, s.odds / 100))) end
                st:Show()
                local h
                if tight then
                    h = math.ceil(st.title:GetStringHeight() or 12) + 7
                else
                    local used = (st.title:GetStringHeight() or 12) + 3 + (st.detail:GetStringHeight() or 10) + (odds and 9 or 0) + 10
                    h = math.max(detail ~= "" and STEP_H or 26, math.ceil(used))
                end
                st:SetHeight(h)
                y = y + h
            end
            return y
        end
        local shown, foot = #route.steps, (route.pin or route.dungeon) and 30 or 0
        local limit = (card.detailHeight or TOP_H) - foot + 10
        local y = laySteps(false)
        if shown > 1 and y > limit then y = laySteps(true) end
        card.needs = y + foot - 10
        while shown > 1 and y > limit do
            y = y - card.steps[shown]:GetHeight()
            card.steps[shown]:Hide()
            shown = shown - 1
        end
        card.spine:ClearAllPoints()
        card.spine:SetPoint("TOP", card.steps[1].dot, "CENTER", 0, -2)
        card.spine:SetPoint("BOTTOM", card.steps[shown].dot, "CENTER", 0, 2)
        card.spine:Show()
        card.route = route
        paintStats(id, y + 14)
        card.pin:SetShown(route.pin ~= nil)
        card.journal:SetShown(route.dungeon ~= nil)
        if route.dungeon then
            card.journal:ClearAllPoints()
            if route.pin then card.journal:SetPoint("LEFT", card.pin, "RIGHT", 6, 0) else card.journal:SetPoint("BOTTOMLEFT") end
            card.journal:SetScript("OnClick", function()
                if FDJ.Journal and FDJ.Journal.Open then FDJ.Journal.Open(route.dungeon, "overview") end
            end)
        end
    end

    local function paintDrawer(width, height)
        local open = state.open
        if not open then
            drawer:Hide()
            return
        end
        drawer:Show()
        card:SetWidth(math.floor((width - 24) * 0.5))
        local canEnchant = Ench ~= nil and Ench.Any(open.group)
        local enchMode = canEnchant and state.mode == "ench"
        state.mode = enchMode and "ench" or "items"
        if drawer.mode then
            drawer.mode:SetShown(canEnchant)
            drawer.mode:Select(state.mode, true)
        end
        local slot = Plan.SlotNameOne(open.group, open.index)
        local picked = Plan.SlotPick(open.group, open.index, state.view)
        local name = picked and itemName(picked)
        fitText(drawer.slot, width - (canEnchant and 350 or 142), name and (slot .. "  ·  " .. name), slot)
        local cardH = enchMode and ENCH_TOP or (height and height < 540 and 184 or TOP_H)
        card.detailHeight = cardH
        local way = picked and not enchMode and not state.peek and routeFor(picked)
        if way and #way.steps > 3 then
            card.needs = nil
            paintCard()
            cardH = math.max(cardH, math.min(TOP_H + 30, card.needs or 0))
            card.detailHeight = cardH
        end
        card:SetHeight(cardH)
        statBox:SetHeight(cardH)
        -- the room under the card, worked out here (the frame's own height lags a frame behind)
        local optsH = height and (height - 75 - cardH) or (optsBox:GetHeight() or 200)
        drawer.search:SetShown(not enchMode)
        if enchMode then
            drawer.any:Hide()
            drawer.kind:Hide()
            for _, b in ipairs(drawer.options) do b:Hide() end
            paintEnchList(optsH, width - 24)
            return
        end
        for _, b in ipairs(drawer.enchOptions) do b:Hide() end
        local capped = target() < (GetMaxPlayerLevel and GetMaxPlayerLevel() or 60)
        if not capped then state.any = false end
        drawer.any:SetShown(capped)
        local showFilter = not open.group.flavour
        if not showFilter or (not raidLevel() and (state.kind == RAID or state.kind == TIER)) then state.kind = nil end
        drawer.kind:SetShown(showFilter)
        drawer.kind:ClearAllPoints()
        if capped then drawer.kind:SetPoint("TOPRIGHT", drawer.any, "TOPLEFT", -6, 0) else drawer.kind:SetPoint("TOPRIGHT", drawer.tail, "TOPLEFT") end
        drawer.kind.label:SetText(state.kind or ALL)
        drawer.kind:SetWidth(math.max(126, math.ceil(Addon.UIKit.FullWidth(drawer.kind.label)) + 40))
        Kit.EdgeColor(drawer.kind, state.kind and C.accent or C.borderDim)
        drawer.search:ClearAllPoints()
        drawer.search:SetPoint("TOPLEFT")
        if showFilter then
            drawer.search:SetPoint("RIGHT", drawer.kind, "LEFT", -6, 0)
        elseif capped then
            drawer.search:SetPoint("RIGHT", drawer.any, "LEFT", -6, 0)
        else
            drawer.search:SetPoint("RIGHT", drawer.tail, "LEFT")
        end
        Kit.EdgeColor(drawer.any, state.any and C.accent or C.borderDim)
        drawer.any.label:SetTextColor(RGB(state.any and C.white or C.muted))
        state.waiting = 0
        local list = candidates(open.group)
        -- while the game is still loading some of this slot's items, wait (up to a couple of seconds)
        -- instead of showing a list that re-sorts itself as they arrive
        if state.openKey ~= open.group.key .. ":" .. open.index then
            state.openKey, state.openedAt = open.group.key .. ":" .. open.index, GetTime()
        end
        -- (a handful of stragglers isn't worth the wait)
        if (state.waiting >= 5 or (state.waiting > 0 and #list == 0)) and GetTime() - (state.openedAt or 0) < 2.5 then
            list = {}
            drawer.none:SetText(L.PLAN_LOADING_OPTIONS)
            C_Timer.After(0.5, function() if drawer:IsShown() and state.waiting > 0 then refresh() end end)
        else
            drawer.none:SetText(L.PLAN_NO_OPTIONS)
        end
        state.firstOption = list[1]
        local rows = math.max(1, math.floor((optsH - 28) / (OPT_H + 2)))
        local available = width - 24
        local cols = available >= 560 and 2 or 1
        local per = rows * cols
        local colW = math.floor((available - (cols - 1) * 10) / cols)
        local pages = math.max(1, math.ceil(#list / per))
        state.page = math.min(state.page, pages)
        local weights = Measure.StatValues(Plan.ClassOf(state.view), Plan.SpecOf(state.view))
        local first = (state.page - 1) * per
        local shown = 0
        for i = 1, per do
            local id = list[first + i]
            if id then
                shown = shown + 1
                local b = optionButton(i)
                b.itemID = id
                b:ClearAllPoints()
                local col, row = math.floor((i - 1) / rows), (i - 1) % rows
                b:SetPoint("TOPLEFT", col * (colW + 10), -(30 + row * (OPT_H + 2)))
                b:SetWidth(colW)
                local name, qc = itemName(id)
                b.icon:SetTexture(C_Item.GetItemIconByID(id) or 134400)
                b.name:SetText(name or L.LOADING)
                b.name:SetTextColor(RGB(qc or C.text))
                b.level(not open.group.flavour and id or nil)
                local nameH = math.ceil(b.name:GetStringHeight() or 13)
                b.name:ClearAllPoints()
                b.name:SetPoint("TOPLEFT", 45, -math.max(2, math.floor((OPT_H - nameH - 15) / 2)))
                b.name:SetPoint("RIGHT", -56, 0)
                if b.quality then
                    local qn = C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
                    local qcol = qn and qn >= 2 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[qn]
                    if qcol then b.quality:SetVertexColor(qcol.r, qcol.g, qcol.b, 0.85) end
                    b.quality:SetShown(qcol and true or false)
                end
                local boss, odds = sourceFor(id, (state.query or ""):lower())
                local q = not boss and Plan.QuestFor(id)
                if boss and (boss.reward or boss.unverified) then b.from:SetText(boss.n)
                elseif boss then b.from:SetText(FDJ.DungeonTitle(boss.dungeon) .. (odds and ("  ·  " .. FDJ.DropPercent(odds) .. "%") or ""))
                elseif q then b.from:SetText(L.PLAN_QUESTS)
                else setFit(b.from, shortFrom(id)) end
                b.spot = nil
                b.gain:ClearAllPoints()
                b.gain:SetPoint("RIGHT", -8, 0)
                local txt, tone
                if mine() then txt, tone = upgradeText(wornGear:Gain(open.group, open.index, id, true))
                elseif Plan.IsBrowse(state.view) then
                    local val = Plan.PlannedValue(open.group, open.index, id, weights, state.view)
                    if val and val > 0 then txt, tone = tostring(math.floor(val + 0.5)), "muted" end
                end
                b.gain:SetText(txt or "")
                if tone then b.gain:SetTextColor(RGB(C[tone])) end
                local here = picked == id
                if b.rim then Kit.EdgeColor(b.rim, here and C.accent or qc or C.border) end
                b.bg:SetColorTexture(RGB(here and C.accent or C.panel, here and 0.15 or (row % 2 == 0 and 0.68 or 0.45)))
                b.mark:SetColorTexture(RGB(C.accent, here and 1 or 0))
                b:Show()
            end
        end
        for i = shown + 1, #drawer.options do drawer.options[i]:Hide() end
        drawer.none:SetShown(shown == 0)
        paintPager(pages, "TOPRIGHT")
        paintCard()
    end

    local weightsPanel
    local function buildWeights()
        local f = CreateFrame("Frame", nil, board)
        f:SetPoint("TOPLEFT", body, "TOPLEFT")
        f:SetPoint("BOTTOMRIGHT", body, "BOTTOMRIGHT")
        f:SetFrameLevel(body:GetFrameLevel() + 30)
        f:EnableMouse(true)
        Kit.Fill(f, C.frame, 0.98)
        Kit.Edge(f, C.accent, 0.4)
        f.back = Kit.Button(f, L.PLAN_WEIGHTS_BACK, nil, 24, function() f:Hide() end, nil, "fc:icon-chevron-left")
        f.back:SetPoint("TOPLEFT", 12, -12)
        f.title = Kit.Text(f, "large", C.white)
        f.title:SetPoint("LEFT", f.back, "RIGHT", 12, 0)
        f.title:SetText(L.PLAN_WEIGHTS_TITLE)
        f.close = Kit.CloseButton(f, function() f:Hide() end)
        f.close:SetPoint("TOPRIGHT", -6, -6)
        f.sub = Kit.Text(f, "small", C.muted)
        f.sub:SetPoint("TOPLEFT", f.back, "BOTTOMLEFT", 2, -10)
        f.hint = Kit.Text(f, "tiny", C.dim)
        f.hint:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -4)
        f.hint:SetText(L.PLAN_WEIGHTS_HINT)
        f.reset = Kit.Button(f, L.PLAN_RESET, nil, 24, function() Measure.ResetStatValues(f.class, f.spec) end, nil, "fc:icon-reset")
        f.reset:SetPoint("RIGHT", f.close, "LEFT", -8, 0)
        f.export = Kit.Button(f, L.EXPORT, nil, 24, function()
            Kit.TextWindow(L.PLAN_WEIGHTS_TITLE, Measure.ToText(f.class, f.spec), nil, L.BIS_WEIGHTS_EXPORT_HINT)
        end)
        f.export:SetPoint("RIGHT", f.reset, "LEFT", -6, 0)
        f.import = Kit.Button(f, L.IMPORT, nil, 24, function()
            Kit.TextWindow(L.PLAN_WEIGHTS_TITLE, "", function(text) return Measure.FromText(text, f.class, f.spec) end, L.BIS_WEIGHTS_IMPORT_HINT)
        end)
        f.import:SetPoint("RIGHT", f.export, "LEFT", -6, 0)
        -- one row of spec buttons per class (the class picked at the top of the BiS Manager)
        f.segs = {}
        function f:UseClass(cls)
            if self.class == cls and self.seg then return end
            self.class = cls
            if self.seg then self.seg:Hide() end
            self.seg = self.segs[cls]
            if not self.seg then
                local defs = {}
                for _, sp in ipairs(Plan.Specs(state.view)) do defs[#defs + 1] = { sp.key, sp.name } end
                if #defs > 0 then
                    self.seg = Kit.Segmented(self, defs, function(key)
                        f.spec = key
                        f:Refill()
                    end)
                    self.seg:SetPoint("TOPLEFT", 16, -82)
                    self.seg:SetWidth(math.min(520, #defs * 130))
                    self.segs[cls] = self.seg
                end
            end
            if self.seg then self.seg:Show() end
            self.spec = Plan.SpecOf(state.view)
        end
        f.cells = {}
        local shown = {}
        for _, st in ipairs(Measure.LIST) do
            if st.group ~= "res" then shown[#shown + 1] = st end
        end
        for i, st in ipairs(shown) do
            local cell = CreateFrame("Frame", nil, f)
            cell:SetSize(200, 26)
            cell.st = st
            cell.name = Kit.Text(cell, "small", C.text)
            cell.name:SetPoint("LEFT")
            cell.name:SetText(st.label .. (st.pct and FDJ.Paint("dim", "  %") or ""))
            cell.input = Kit.Input(cell, 58, 22, "0", nil, function(self, text)
                Measure.SetStatValue(st.id, tonumber(text) or 0, f.class, f.spec)
            end)
            cell.input:SetPoint("RIGHT")
            cell.input:SetJustifyH("CENTER")
            cell.input:HookScript("OnEditFocusLost", function(self)
                local v = tonumber(self:GetText()) or 0
                if v ~= (Measure.RawStatValues(f.class, f.spec)[st.id] or 0) then Measure.SetStatValue(st.id, v, f.class, f.spec) end
            end)
            f.cells[i] = cell
        end
        function f:Arrange()
            local w = self:GetWidth() - 32
            local cols = math.max(1, math.floor((w + 24) / 224))
            local rows = math.ceil(#self.cells / cols)
            for i, cell in ipairs(self.cells) do
                local col, row = math.floor((i - 1) / rows), (i - 1) % rows
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", 16 + col * 224, -120 - row * 30)
            end
        end
        function f:Refill()
            self:UseClass(Plan.ClassOf(state.view))
            self.spec = self.spec or Plan.SpecOf(state.view)
            if self.seg then self.seg:Select(self.spec, true) end
            local name = self.spec
            for _, sp in ipairs(Plan.Specs(state.view)) do if sp.key == self.spec then name = sp.name end end
            local w, custom = Measure.RawStatValues(self.class, self.spec)
            self.sub:SetText((custom and L.PLAN_WEIGHTS_CUSTOM or L.PLAN_WEIGHTS_DEFAULT):format(name))
            for _, cell in ipairs(self.cells) do
                local v = w[cell.st.id] or 0
                if not cell.input:HasFocus() then cell.input:SetText(v ~= 0 and tostring(v) or "") end
                cell.name:SetTextColor(RGB(v ~= 0 and C.text or C.dim))
            end
        end
        f:SetScript("OnSizeChanged", function(self) self:Arrange() end)
        f:SetScript("OnMouseUp", function(self, button) if button == "RightButton" then self:Hide() end end)
        for _, cell in ipairs(f.cells) do
            cell:EnableMouse(true)
            cell:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then f:Hide() end end)
        end
        f:SetScript("OnShow", function() weightsBtn:SetActive(true) end)
        f:SetScript("OnHide", function() weightsBtn:SetActive(false) end)
        FDJ:On("FDJ_GEAR_WEIGHTS", function() if f:IsVisible() then f:Refill() end end)
        f:Hide()
        return f
    end
    weightsBtn:SetScript("OnClick", function()
        weightsPanel = weightsPanel or buildWeights()
        if weightsPanel:IsShown() then
            weightsPanel:Hide()
            return
        end
        weightsPanel.spec = Plan.SpecOf(state.view)
        weightsPanel:Show()
        weightsPanel:Arrange()
        weightsPanel:Refill()
    end)

    local showcase = Plan.BoardStats and Plan.BoardStats(colL, colR, {
        view = function() return state.view end,
        mine = mine,
        focus = focusSlot,
    })

    refresh = function()
        if not board:IsVisible() then return end
        -- your own class is your own plans, never the "other class" store
        local _, myCls = UnitClass("player")
        if state.view == "#browse:" .. tostring(myCls) then state.view = nil end
        -- load the items this class might be offered, so opening a slot finds them ready
        if canEdit() and Advisor.Warm then
            Advisor.Warm(Plan.ClassOf(state.view), target(), board)
        else
            board.bisWarmKey = nil
        end
        local isMine = mine()
        viewing:SetShown(not isMine and not Plan.IsBrowse(state.view))
        if not isMine then
            local who = state.view
            local data = Plan.Owner(who)
            viewing.text:SetText(L.PLAN_VIEWING:format(data and data.name or who))
        end
        anchorBody()
        paintPhases()
        paintTrack()
        local specName, specIcon = "", nil
        local cur = Plan.SpecOf(state.view)
        for _, sp in ipairs(Plan.Specs(state.view)) do
            if sp.key == cur then specName, specIcon = sp.name, sp.icon end
        end
        local listName = Plan.ActiveName(state.view)
        listBtn.portrait:SetTexture(specIcon or 134400)
        listBtn:SetLabel(specIcon and specName or L.PLAN_LIST:format(listName))
        listBtn:SetWidth(math.max(124, math.ceil(Addon.UIKit.FullWidth(listBtn.label)) + 64))
        suggestBtn:SetEnabled(canEdit())
        paintClass()
        if weightsPanel and weightsPanel:IsShown() then weightsPanel:Refill() end

        local weights = Measure.StatValues(Plan.ClassOf(state.view), Plan.SpecOf(state.view))
        wornGear = Plan.WornGear(weights, state.view)
        local todo = Plan.Todo(state.view, isMine, wornGear)
        local W, H = body:GetWidth() or 0, body:GetHeight() or 0
        if W < 10 or H < 10 then return end
        local SPACING = 10
        local centreW = math.floor(math.max(300, math.min(520, W * 0.35)))
        local colW = math.floor((W - centreW - SPACING * 2) / 2)
        -- eight rows of slots down each side with the model between them; the weapons get their own
        -- row underneath, centred and a touch narrower than the side slots, like the game's character
        -- window; the three panels sit under that, all at the same height
        local rowsH = H
        local gap = rowsH < 460 and 4 or TILE_GAP
        local PANEL_GAP = 25
        local fill = math.floor((rowsH - 8 * gap) / 9)
        local tileH = math.max(34, math.min(TILE_H + 6, fill))
        local spare = rowsH - 9 * tileH - 8 * gap - PANEL_GAP
        local panels = spare >= 60
        if not panels then tileH = math.max(34, math.min(64, fill))
        elseif spare < 150 then tileH = TILE_H end
        colL:ClearAllPoints()
        colL:SetPoint("TOPLEFT")
        colL:SetSize(colW, rowsH)
        colR:ClearAllPoints()
        colR:SetPoint("TOPRIGHT")
        colR:SetSize(colW, rowsH)
        centre:ClearAllPoints()
        centre:SetPoint("TOPLEFT", colL, "TOPRIGHT", SPACING, 0)
        centre:SetPoint("BOTTOMRIGHT", colR, "BOTTOMLEFT", -SPACING, 0)
        bottom:Hide()
        local modelH = 8 * (tileH + gap) - gap
        if stage then
            stage:ClearAllPoints()
            stage:SetPoint("TOPLEFT", centre, "TOPLEFT")
            stage:SetPoint("TOPRIGHT", centre, "TOPRIGHT")
            stage:SetHeight(modelH)
        end
        local weaponsTop = 8 * (tileH + gap)
        local weaponW = math.floor(math.min(colW, (W - 2 * gap) / 3))
        local openSide
        if state.open then
            for _, t in ipairs(tiles) do
                if state.open.group == t.group and state.open.index == t.index then openSide = t.side end
            end
        end
        local beside = openSide == "L" and 1 or openSide == "R" and 3
        local weaponsX = math.floor((W - (3 * weaponW + 2 * gap)) / 2)
        local below = weaponsTop + tileH + PANEL_GAP
        panelRule:ClearAllPoints()
        panelRule:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -(weaponsTop + tileH + math.floor(PANEL_GAP / 2)))
        panelRule:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -(weaponsTop + tileH + math.floor(PANEL_GAP / 2)))
        rowL:ClearAllPoints()
        rowL:SetPoint("TOPLEFT", colL, "TOPLEFT", 0, -weaponsTop)
        rowL:SetSize(colW, tileH)
        rowR:ClearAllPoints()
        rowR:SetPoint("TOPLEFT", colR, "TOPLEFT", 0, -weaponsTop)
        rowR:SetSize(colW, tileH)
        rowM:ClearAllPoints()
        rowM:SetPoint("TOPLEFT", centre, "TOPLEFT", 0, -weaponsTop)
        rowM:SetPoint("TOPRIGHT", centre, "TOPRIGHT", 0, -weaponsTop)
        rowM:SetHeight(tileH)
        -- the panels get their height worked out here rather than read back from the frames, which
        -- lag a frame behind while the window is being resized (that made them flicker)
        local panelH = panels and math.floor(H - below) or 0
        panelRule:SetShown(panelH >= 60)
        places:ClearAllPoints()
        places:SetPoint("TOPLEFT", isMine and rowR or rowM, "BOTTOMLEFT", 0, -PANEL_GAP)
        places:SetPoint("TOPRIGHT", rowR, "BOTTOMRIGHT", 0, -PANEL_GAP)
        places:SetHeight(math.max(1, panelH))
        places.Update(panelH, todo, isMine and colW or colW + SPACING + centreW)

        local openTile, lastL, lastR
        for _, t in ipairs(tiles) do
            if t.side == "B" and t.face ~= (beside == 3 and "R" or "B") then t:SetSide(beside == 3 and "R" or "B") end
            paintTile(t, weights, t.side == "B" and not beside and weaponW or colW, tileH)
            t:ClearAllPoints()
            if t.side == "B" then
                t:SetShown(not beside or t.row == beside)
                if beside then
                    t:SetPoint("TOPLEFT", beside == 1 and colL or colR, "TOPLEFT", 0, -weaponsTop)
                else
                    t:SetPoint("TOPLEFT", body, "TOPLEFT", weaponsX + (t.row - 1) * (weaponW + gap), -weaponsTop)
                end
                t:SetSize(beside and colW or weaponW, tileH)
            else
                local col = t.side == "L" and colL or colR
                t:SetPoint("TOPLEFT", col, "TOPLEFT", 0, -((t.row - 1) * (tileH + gap)))
                t:SetSize(colW, tileH)
                if t:IsShown() then
                    if t.side == "L" and (not lastL or t.row > lastL.row) then lastL = t end
                    if t.side == "R" and (not lastR or t.row > lastR.row) then lastR = t end
                end
            end
            if state.open and state.open.group == t.group and state.open.index == t.index then openTile = t end
        end

        if openTile then
            drawer:ClearAllPoints()
            if openTile.side == "L" then
                drawer:SetPoint("TOPLEFT", centre, "TOPLEFT", -SPACING + 4, 0)
                drawer:SetPoint("BOTTOMRIGHT", colR, "BOTTOMRIGHT")
            elseif openTile.side == "R" then
                drawer:SetPoint("TOPLEFT", colL, "TOPLEFT")
                drawer:SetPoint("BOTTOMRIGHT", centre, "BOTTOMRIGHT", SPACING - 4, 0)
            else
                drawer:SetPoint("TOPLEFT", colL, "TOPLEFT")
                drawer:SetPoint("BOTTOMRIGHT", colR, "BOTTOMRIGHT")
            end
            local dw = openTile.side == "B" and W or (W - colW - 4)
            paintDrawer(dw, H)
        else
            state.open, state.openKey = nil, nil
            drawer:Hide()
        end
        if stage then
            stage.Progress(tiles, W - colW * 2 - SPACING * 2, track.twoHand, todo)
            stage.Update()
        end
        if showcase and lastL and lastR then
            showcase.Place(rowL, rowM, PANEL_GAP, panelH)
            showcase.Update(weights, todo)
        end
    end

    local function soon() FDJ.Debounce("planner" .. (host.isPopout and "pop" or "page"), 0.15, refresh) end
    FDJ:On("FDJ_WISHES", function() if board:IsVisible() then soon() end end)
    FDJ:On("FDJ_GEAR_ITEMS", function() if board:IsVisible() then soon() end end)
    FDJ:On("FDJ_WAYPOINTS", function() if board:IsVisible() and state.open then soon() end end)
    FDJ:On("FDJ_GEAR_WEIGHTS", function() if board:IsVisible() then soon() end end)
    FDJ:On("BAG_UPDATE_DELAYED", function() if board:IsVisible() then soon() end end)
    FDJ:On("FDJ_GEAR_NAME", function() if board:IsVisible() then soon() end end)
    FDJ:On("FDJ_GEAR_OPTIONS", function() if root:IsVisible() then tabs:Select(tabs.current or "board") end end)
    board:SetScript("OnShow", function()
        refresh()
        if Plan.AutoFill then Plan.AutoFill() end
    end)
    root:SetScript("OnShow", function() tabs:Select(tabs.current or "board") end)
    tabs:Select("board")
end

buildSettings = function(parent, showBoard)
    local outer = CreateFrame("Frame", nil, parent)
    local K = Addon.UIKit
    local g = K.Grid(outer, -4)

    g:Section("Alerts")
    g:Toggle(L.PLAN_OPT_ALERTS, function() return Plan.Options().alerts end, function(v) Plan.SetOption("alerts", v) end, L.PLAN_OPT_ALERTS_TIP)
    if g.Gate then g:Gate() end
    g:Choice(L.PLAN_OPT_SOUND, FDJ.Gear.AlertSoundList, function() return Plan.Options().alertSound or "lsm:fojji Sonic Ring" end, function(key)
        Plan.SetOption("alertSound", key)
        FDJ.Gear.PlayAlertSound(key)
    end, 200)
    g:Column()
    g:Toggle(L.PLAN_OPT_BIG, function() return Plan.Options().alertBig end, function(v) Plan.SetOption("alertBig", v) end)

    g:Section("Planning")
    g:Toggle(L.PLAN_OPT_CLICK, function() return Plan.Options().altClick end, function(v) Plan.SetOption("altClick", v) end, L.PLAN_OPT_CLICK_TIP)
    g:Toggle(L.PLAN_OPT_AUTOFILL, function() return Plan.Options().autoSuggest end, function(v) Plan.SetOption("autoSuggest", v) end, L.PLAN_OPT_AUTOFILL_TIP)
    -- items with a bonus against one kind of enemy ("damage done to Undead", "attack power when
    -- fighting Demons") only count if you pick that kind here
    g:Choice("Count bonuses against", {
        { "none", "None" }, { "UNDEAD", "Undead" }, { "DEMON", "Demons" }, { "HUMANOID", "Humanoids" },
        { "BEAST", "Beasts" }, { "DRAGONKIN", "Dragonkin" }, { "ELEMENTAL", "Elementals" }, { "GIANT", "Giants" },
    }, function() return Plan.Options().vsType or "none" end, function(v)
        Plan.SetOption("vsType", v ~= "none" and v or nil)
        FDJ:Emit("FDJ_GEAR_WEIGHTS")
    end, 200, "Items like Courier's Clasp (damage to Humanoids) or Seal of the Dawn (attack power against Undead) only help against that kind of enemy. Pick one to count them, for example Undead for Stratholme, Scholomance or Naxxramas.")
    g:Toggle(L.PLAN_HITFIRST, function() return Plan.Options().hitFirst end, function(v)
        Plan.SetOption("hitFirst", v or nil)
        FDJ:Emit("FDJ_GEAR_WEIGHTS")
    end, L.PLAN_HITFIRST_TIP)
    g:Column()
    local keyRow = g:Button("BiS Manager keybind", "", function()
        if FojjiCore and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("keybinds") end
    end, 120, "Click to change it on the Keybindings page.", "icon-key")
    g.refresh[#g.refresh + 1] = function()
        local k = Plan.Options().key or ""
        keyRow.control.label:SetText(k ~= "" and ("|cffffffff" .. (GetBindingText and GetBindingText(k) or k) .. "|r") or "|cff8a8f98Not set|r")
    end

    local head = g:Section("Your BiS setups")
    local listFrame = CreateFrame("Frame")
    local imp = K.Button(head, "Import", 96, 24, nil, "icon-import")
    imp:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 3)
    imp:SetScript("OnClick", function()
        Kit.TextWindow("Import a BiS setup", "", function(text)
            local ok = Plan.FromText(text)
            if ok and showBoard then showBoard() end
            return ok
        end, "Paste a setup string (FCPLAN1:...). It's added as a new list for its spec and phase.", "Import")
    end)
    g:Wide(listFrame, 30)
    local listItem = g.items[#g.items]
    local rows = {}
    local function row(i)
        local r = rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, listFrame)
        r:SetHeight(38)
        r.bg = K.solid(r:CreateTexture(nil, "BACKGROUND"), "panel", 0.97)
        r.bg:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("LEFT", 14, 0)
        Addon.UIKit.Crop(r.icon)
        r.name = K.T(r, 13, "white")
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 2)
        r.info = K.T(r, 11, "dim")
        r.info:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
        r.del = K.Button(r, "", 26, 26, "danger", "close-cross")
        r.del:SetPoint("RIGHT", -10, 0)
        K.Tip(r.del, "Delete", "Removes this setup.")
        r.export = K.Button(r, "Export", 80, 26, nil, "icon-export")
        r.export:SetPoint("RIGHT", r.del, "LEFT", -6, 0)
        r.open = K.Button(r, "Activate", 84, 26, "primary")
        r.open:SetPoint("RIGHT", r.export, "LEFT", -6, 0)
        rows[i] = r
        return r
    end
    local heads = {}
    local function header(i)
        local h = heads[i]
        if h then return h end
        h = K.T(listFrame, 12, "text")
        heads[i] = h
        return h
    end
    local function paintLists()
        local all = Plan.AllLists()
        local specName = {}
        table.sort(all, function(a, b)
            if (a.class or "") ~= (b.class or "") then return (a.class or "") < (b.class or "") end
            if (a.list.spec or "") ~= (b.list.spec or "") then return (a.list.spec or "") < (b.list.spec or "") end
            if (a.list.phase or 1) ~= (b.list.phase or 1) then return (a.list.phase or 1) < (b.list.phase or 1) end
            if a.me ~= b.me then return a.me end
            return (a.list.name or "") < (b.list.name or "")
        end)
        local yy, nr, nh, lastClass = 0, 0, 0, nil
        local width = math.max(300, (listFrame:GetWidth() or 600))
        local cols = width >= 760 and 2 or 1
        local colW = cols == 2 and math.floor((width - 8) / 2) or width
        local col = 0
        for _, e in ipairs(all) do
            if e.class ~= lastClass then
                if col > 0 then yy = yy + 40 col = 0 end
                lastClass = e.class
                nh = nh + 1
                local h = header(nh)
                local cc = e.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.class]
                local cname = e.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[e.class] or e.class or "?"
                if type(cname) ~= "string" then cname = tostring(e.class or "?") end
                h:SetText(type(cc) == "table" and ("|c" .. (cc.colorStr or "ffffffff") .. cname .. "|r") or cname)
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", 2, -(yy + 8))
                h:Show()
                yy = yy + 28
            end
            nr = nr + 1
            local r = row(nr)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", col * (colW + 8), -yy)
            r:SetWidth(colW)
            local markers = FojjiCore and FojjiCore.SpecMarkers and FojjiCore.SpecMarkers[e.class] or {}
            local sname, icon = e.list.spec or "?", 134400
            for _, m in ipairs(markers) do if m[1] == e.list.spec then sname = m[2] end end
            for _, sp in ipairs(e.me and Plan.Specs() or {}) do if sp.key == e.list.spec then icon = sp.icon end end
            r.icon:SetTexture(icon)
            local isOpen = false
            if e.me then
                local _, active = Plan.Lists()
                isOpen = active == e.index
            end
            r.name:SetText((e.list.name or "?") .. (isOpen and "  |cff66dd77Active|r" or ""))
            r.info:SetText(("%s  ·  Phase %d  ·  %d %s  ·  %s"):format(sname, e.list.phase or 1, e.items, e.items == 1 and "item" or "items", e.me and "this character" or e.name))
            r.open:SetShown(e.me and not isOpen)
            r.open:SetScript("OnClick", function()
                Plan.SetActive(e.index)
                if showBoard then showBoard() end
            end)
            r.export:SetScript("OnClick", function() Kit.TextWindow("Export: " .. (e.list.name or ""), Plan.ListToText(e.list)) end)
            r.del:SetScript("OnClick", function()
                Kit.Confirm(Addon.Tr("Delete \"%s\" (%s, phase %d)?"):format(e.list.name or "?", sname, e.list.phase or 1), function()
                    if e.me then Plan.DeleteListAt(e.index)
                    else
                        local data = FDJ.db.chars[e.charKey]
                        if data and data.bisLists then table.remove(data.bisLists, e.index) data.bisActive = nil data.bisBySpec = nil end
                        FDJ:Emit("FDJ_WISHES")
                    end
                end)
            end)
            r:Show()
            col = col + 1
            if col >= cols then yy = yy + 40 col = 0 end
        end
        if col > 0 then yy = yy + 40 end
        for i = nr + 1, #rows do rows[i]:Hide() end
        for i = nh + 1, #heads do heads[i]:Hide() end
        if nr == 0 then
            nh = nh + 1
            local h = header(nh)
            h:SetText(FDJ.Paint("dim", "No setups yet."))
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 0, -(yy + 6))
            h:Show()
            yy = yy + 26
        end
         listFrame:SetHeight(math.max(30, yy + 6))
        listItem.h = math.max(30, yy + 6)
        g:Layout()
    end
    FDJ:On("FDJ_WISHES", function() if outer:IsVisible() then paintLists() end end)
    outer:SetScript("OnShow", function()
        g:Refresh()
        paintLists()
    end)
    listFrame:SetScript("OnSizeChanged", function() if outer:IsVisible() then FDJ.Debounce("bissetups", 0.05, paintLists) end end)
    return outer
end

function Addon.CreateGearPage(page)
    buildPlanner(page, -54, 0)
end

local window
function Plan.ToggleWindow()
    if not window then
        window = Kit.Window("FojjiCorePlanWindow", L.PLAN_TITLE, 1040, 700)
        window.isPopout = true
        window:SetFrameStrata("MEDIUM")
        if Addon.UIKit and Addon.UIKit.AboveSettings then Addon.UIKit.AboveSettings(window) end
        local top = -46
        if Addon.Native and window.nativeChrome then
            window.head:SetAlpha(0)
            window.head:EnableMouse(false)
            top = -8
        else
            local icon = Kit.Glyph(window.head, MARK, 16, C.accent)
            icon:SetPoint("LEFT", 14, 0)
            window.title:ClearAllPoints()
            window.title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
            -- the theme's art and glow across the top, like the journal
            local UK = Addon.UIKit
            if UK and UK.Dress then
                for _, r in ipairs({ window.head:GetRegions() }) do
                    if r.GetDrawLayer and r:GetDrawLayer() == "BACKGROUND" then r:SetAlpha(0.35) end
                end
                UK.Dress(window, window.head)
            end
        end
        Kit.Minimizable(window, L.PLAN_TITLE)
        local pos = FDJ.db and FDJ.db.window
        local scale = Addon.WindowScale()
        if pos and not pos.planScaled then
            for _, k in ipairs({ "planW", "planH", "planX", "planY" }) do
                if pos[k] then pos[k] = pos[k] / scale end
            end
            pos.planScaled = true
        end
        window:SetScale(scale)
        window:SetSize(math.max(pos and pos.planW or 1100, 900), math.max(pos and pos.planH or 840, 620))
        if pos and pos.planX and pos.planY then
            window:ClearAllPoints()
            window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.planX, pos.planY)
        end
        Addon.UIKit.FollowDisplay(window, 900, 620)()
        function window:OnMoved()
            if pos then pos.planX, pos.planY = self:GetLeft(), self:GetTop() end
        end
        Kit.Resizable(window, 900, 620, function(self)
            if pos then
                pos.planW, pos.planH = self:GetWidth(), self:GetHeight()
                pos.planX, pos.planY = self:GetLeft(), self:GetTop()
            end
        end)
        buildPlanner(window, top, 12)
    end
    window:SetShown(not window:IsShown())
    if window:IsShown() then window:Raise() end
end

if Addon.Tooltips then
    Addon.Tooltips.Register({ key = "bisPlan", group = "Items", order = 40, label = "Show BiS plan items",
        get = function() return Plan.Options().tooltip end, set = function(on) Plan.SetOption("tooltip", on) end })
    Addon.Tooltips.Register({ key = "bisGearScore", group = "Creatures & players", order = 30, label = "Show gear score and item level on players",
        get = function() return Plan.Options().gearScore end, set = function(on) Plan.SetOption("gearScore", on) end })
end
