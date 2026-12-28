local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RM = {}
Addon.RaidMarkers = RM

local MARK = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_"
local GLOW = "Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft"
local NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
local WORLD = { 5, 6, 3, 2, 7, 1, 4, 8 }
local CELL, GAP, PAD, SPLIT = 26, 2, 5, 6
local BUTTON, TAB = 34, 22
RM.WORLD, RM.NAMES = WORLD, NAMES
RM.WIDTH = PAD * 2 + CELL * 9 + GAP * 8 + SPLIT
RM.HEIGHT = PAD * 2 + CELL * 2 + GAP

local K, owner, root, tab, bar
local cells, worldCells, targetCells, keys = {}, {}, {}, {}
local pending, placed, painted

local function locked() return InCombatLockdown and InCombatLockdown() or false end
local function readable(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function db() return Addon.GroupSetups.DB() end
local function canMark() return Addon.GroupSetups.CanMove() end
RM.CanMark = canMark

local function paintCell(c)
    local allowed = canMark() or not IsInRaid()
    local lit = c.lit and allowed
    local hover = c.hover and allowed
    c.bg:SetVertexColor(K.C(hover and "buttonHover" or "button"))
    if lit and c.color then
        for i = 1, 4 do c.bd[i]:SetVertexColor(c.color[1], c.color[2], c.color[3], 1) end
    else
        c.bd:Set(lit and "accent" or hover and "dim" or "border", hover and not lit and 0.6 or 1)
    end
    if c.icon.SetDesaturated then c.icon:SetDesaturated(not allowed) end
    if c.glyph then c.icon:SetColorName(hover and "white" or "dim", allowed and 1 or 0.4)
    else c.icon:SetAlpha(allowed and 1 or 0.3) end
    if c.glow then
        c.glow:SetAlpha(allowed and (lit and 1 or 0.6) or 0.12)
    end
end

local function paintTab()
    if not tab then return end
    local open = bar:IsShown()
    local allowed = canMark()
    local on = tab.hover or open
    tab.bg:SetVertexColor(K.C(open and "buttonHover" or "frame"))
    tab.bd:Set(on and allowed and "accent" or "border", on and 0.9 or 1)
    tab.icon:SetAlpha(allowed and (on and 1 or 0.85) or 0.3)
    if tab.icon.SetDesaturated then tab.icon:SetDesaturated(not allowed) end
    tab.glow:SetAlpha(allowed and (on and 0.9 or 0.6) or 0.1)
end

function RM.Paint()
    if not root then return end
    painted = canMark()
    paintTab()
    if bar:IsVisible() then for _, c in ipairs(cells) do paintCell(c) end end
end

local function readWorld()
    if not (IsRaidMarkerActive and bar and bar:IsVisible()) then return end
    for i, c in ipairs(worldCells) do
        local ok, on = pcall(IsRaidMarkerActive, WORLD[i])
        local lit = ok and readable(on) and true or false
        if lit ~= (c.lit or false) then
            c.lit = lit
            paintCell(c)
        end
    end
end

local function readTarget(clear)
    local index
    if not clear and GetRaidTargetIndex and bar:IsVisible() then
        local ok, i = pcall(GetRaidTargetIndex, "target")
        index = ok and readable(i) or nil
    end
    for i, c in ipairs(targetCells) do
        local lit = index == i
        if lit ~= (c.lit or false) then
            c.lit = lit
            paintCell(c)
        end
    end
end

local follow, followLeft
local function followClick()
    followLeft = 12
    if follow then return end
    follow = C_Timer.NewTicker(0.5, function(self)
        readWorld()
        followLeft = followLeft - 1
        if followLeft <= 0 or not bar:IsVisible() then
            self:Cancel()
            follow = nil
        end
    end)
end

local function tip(frame, title, text)
    local function show(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Addon.Tr(title), 1, 1, 1)
        local line = text
        if IsInRaid() and not canMark() then line = "Raid leader or assistants only" end
        if line then GameTooltip:AddLine(Addon.Tr(line), 0.75, 0.78, 0.82, true) end
        GameTooltip:Show()
    end
    frame:HookScript("OnEnter", function(self) show(self) K.KeepTip(self, show) end)
    frame:HookScript("OnLeave", function(self) K.DropTip(self) end)
end

local function makeCell(name, col, row, title, text)
    local c = CreateFrame("Button", name, bar, "SecureActionButtonTemplate")
    c:RegisterForClicks("AnyUp", "AnyDown")
    c:SetAttribute("useOnKeyDown", false)
    c:SetSize(CELL, CELL)
    c:SetPoint("TOPLEFT", PAD + (col - 1) * (CELL + GAP) + (col == 9 and SPLIT or 0), -PAD - (row - 1) * (CELL + GAP))
    K.Surface(c, "button", 1, "border", 1)
    c:HookScript("OnEnter", function(self) self.hover = true paintCell(self) readWorld() end)
    c:HookScript("OnLeave", function(self) self.hover = nil paintCell(self) end)
    c:HookScript("OnHide", function(self) self.hover = nil end)
    tip(c, title, text)
    cells[#cells + 1] = c
    return c
end

local function makeMark(name, col, row, title, text)
    local c = makeCell(name, col, row, title, text)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetTexture(MARK .. col, nil, nil, "TRILINEAR")
    return c
end

local function makeGlyph(name, row, title, icon, macro)
    local c = makeCell(name, 9, row, title)
    c.icon = K.Glyph(c, icon, 14, "dim")
    c.icon:SetPoint("CENTER")
    c.glyph = true
    c:SetAttribute("*type1", "macro")
    c:SetAttribute("*macrotext1", macro)
    return c
end

local function buildBar()
    bar = CreateFrame("Frame", "FojjiCoreMarkerBar", root, "SecureHandlerBaseTemplate")
    bar:SetSize(RM.WIDTH, RM.HEIGHT)
    bar:EnableMouse(true)
    K.Surface(bar, "frame", 0.94, "border", 1)
    local rule = K.solid(bar:CreateTexture(nil, "ARTWORK"), "border", 1)
    rule:SetPoint("TOPRIGHT", -(PAD + CELL + SPLIT / 2), -PAD - 1)
    rule:SetPoint("BOTTOMRIGHT", -(PAD + CELL + SPLIT / 2), PAD + 1)
    K.PixelLine(rule, true)
    local colors = Addon.Assignments.WORLD_COLOR
    for i, name in ipairs(NAMES) do
        local c = makeMark("FojjiCoreWorldMarker" .. i, i, 1, Addon.Tr("World marker: " .. name), Addon.Tr("Right-click: remove"))
        c.color = colors[i]
        c.glow = c:CreateTexture(nil, "BORDER")
        c.glow:SetTexture(GLOW, nil, nil, "TRILINEAR")
        c.glow:SetSize(30, 13)
        c.glow:SetPoint("CENTER", 0, -7)
        c.glow:SetVertexColor(c.color[1], c.color[2], c.color[3])
        c.icon:SetSize(17, 17)
        c.icon:SetPoint("CENTER", 0, 2)
        c:SetAttribute("type", "worldmarker")
        c:SetAttribute("marker", WORLD[i])
        c:SetAttribute("*action1", "set")
        c:SetAttribute("*action2", "clear")
        c:HookScript("PostClick", followClick)
        worldCells[i] = c
    end
    makeGlyph("FojjiCoreWorldMarkerClear", 1, "Clear all world markers", "icon-trash", "/clearworldmarker 0"):HookScript("PostClick", followClick)
    for i, name in ipairs(NAMES) do
        local c = makeMark("FojjiCoreTargetMark" .. i, i, 2, Addon.Tr("Target mark: %s"):format(Addon.Tr(name)))
        c.icon:SetSize(19, 19)
        c.icon:SetPoint("CENTER")
        c:SetAttribute("*type1", "macro")
        c:SetAttribute("*macrotext1", "/targetmarker " .. i)
        targetCells[i] = c
    end
    makeGlyph("FojjiCoreTargetMarkClear", 2, "Remove the target's mark", "close-cross", "/targetmarker 0")
    bar:Hide()
    local watch = CreateFrame("Frame")
    watch:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            watch:UnregisterEvent("PLAYER_TARGET_CHANGED")
            watch:UnregisterEvent("RAID_TARGET_UPDATE")
            watch:RegisterEvent("PLAYER_REGEN_ENABLED")
            readTarget(true)
            return
        elseif event == "PLAYER_REGEN_ENABLED" then
            watch:UnregisterEvent("PLAYER_REGEN_ENABLED")
            watch:RegisterEvent("PLAYER_TARGET_CHANGED")
            watch:RegisterEvent("RAID_TARGET_UPDATE")
            readWorld()
        end
        readTarget()
    end)
    bar:HookScript("OnShow", function()
        db().markers = true
        watch:RegisterEvent("PLAYER_REGEN_DISABLED")
        if locked() then
            watch:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            watch:RegisterEvent("PLAYER_TARGET_CHANGED")
            watch:RegisterEvent("RAID_TARGET_UPDATE")
            readTarget()
        end
        readWorld()
        RM.Paint()
        if RM.OnToggle then RM.OnToggle() end
    end)
    bar:HookScript("OnHide", function(self)
        watch:UnregisterAllEvents()
        if not self:IsShown() then db().markers = nil end
        paintTab()
        if RM.OnToggle then RM.OnToggle() end
    end)
end

local function buildTab()
    tab = CreateFrame("Button", "FojjiCoreMarkerTab", root, "SecureHandlerClickTemplate")
    tab:SetSize(TAB, BUTTON)
    tab:RegisterForClicks("AnyUp")
    K.Surface(tab, "frame", 0.94, "border", 1)
    tab.glow = tab:CreateTexture(nil, "BORDER")
    tab.glow:SetTexture(GLOW, nil, nil, "TRILINEAR")
    tab.glow:SetSize(24, 11)
    tab.glow:SetPoint("CENTER", 0, -6)
    local c = Addon.Assignments.WORLD_COLOR[6]
    tab.glow:SetVertexColor(c[1], c[2], c[3])
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetTexture(MARK .. 6, nil, nil, "TRILINEAR")
    tab.icon:SetSize(14, 14)
    tab.icon:SetPoint("CENTER", 0, 2)
    tab:HookScript("OnEnter", function(self) self.hover = true paintTab() end)
    tab:HookScript("OnLeave", function(self) self.hover = nil paintTab() end)
    tip(tab, "Markers")
    if SecureHandlerSetFrameRef then SecureHandlerSetFrameRef(tab, "bar", bar) end
    tab:SetAttribute("_onclick", [[
        local bar = self:GetFrameRef("bar")
        if bar:IsShown() then bar:Hide() else bar:Show() end
    ]])
end

local function build()
    if root then return true end
    if locked() then pending = true return false end
    K = K or Addon.UIKit
    root = CreateFrame("Frame", "FojjiCoreMarkers", UIParent, "SecureHandlerBaseTemplate")
    root:SetFrameStrata("MEDIUM")
    root:SetSize(BUTTON + TAB, BUTTON)
    root:Hide()
    buildBar()
    buildTab()
    K.paint(RM.Paint)
    for _, e in ipairs(keys) do e.button = _G[e.frame] end
    if db().markers then bar:Show() end
    return true
end

local function side(left, top)
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local flip = left + BUTTON + TAB > w
    local up = top - BUTTON / 2 < h / 2
    return flip, up, flip or left + RM.WIDTH > w
end

function RM.Place()
    if not (root and owner) or locked() then return end
    local left, top = owner:GetLeft(), owner:GetTop()
    if not (left and top) then return end
    local flip, up, right = side(left, top)
    local x = flip and left - TAB + 1 or left
    root:SetSize(BUTTON + TAB - 1, BUTTON)
    root:ClearAllPoints()
    root:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, top)
    root:SetFrameLevel(owner:GetFrameLevel())
    tab:ClearAllPoints()
    tab:SetPoint(flip and "LEFT" or "RIGHT")
    local h = right and "RIGHT" or "LEFT"
    bar:ClearAllPoints()
    if up then bar:SetPoint("BOTTOM" .. h, root, "TOP" .. h, 0, 4)
    else bar:SetPoint("TOP" .. h, root, "BOTTOM" .. h, 0, -4) end
end

function RM.Area()
    local left, top = owner:GetLeft(), owner:GetTop()
    if not (left and top) then return end
    local l, r, t, b = left, left + BUTTON, top, top - BUTTON
    if root and root:IsShown() then
        for _, f in ipairs({ root, bar }) do
            local x, y = f:GetLeft(), f:GetTop()
            if f:IsShown() and x and y then
                l, r = math.min(l, x), math.max(r, x + f:GetWidth())
                t, b = math.max(t, y), math.min(b, y - f:GetHeight())
            end
        end
    end
    return l, t, r - l, t - b
end

function RM.Sync(button)
    owner = button or owner
    if locked() then
        pending = true
        if painted ~= canMark() then RM.Paint() end
        return
    end
    pending = nil
    local want = owner and owner:IsShown() and canMark()
    if want then
        local left, top = owner:GetLeft(), owner:GetTop()
        local spot = left and top and left .. "/" .. top
        if spot and spot == placed and root and root:IsShown() then return end
        build()
        RM.Place()
        placed = spot
        root:Show()
        if RegisterStateDriver then RegisterStateDriver(root, "visibility", "[group:raid] show; hide") end
        RM.Paint()
    elseif root then
        if UnregisterStateDriver then UnregisterStateDriver(root, "visibility") end
        root:Hide()
        placed = nil
    end
end

function RM.IsShown() return root ~= nil and root:IsShown() end
function RM.IsOpen() return bar ~= nil and bar:IsVisible() end
function RM.Toggle()
    if locked() then return end
    if RM.IsShown() then bar:SetShown(not bar:IsShown()) end
end

local function keyStore()
    FojjiCoreDB.keys = FojjiCoreDB.keys or {}
    return FojjiCoreDB.keys
end
local function addKey(id, label, order, frame)
    local e = { id = id, label = label, group = "World markers", groupOrder = 3, order = order, frame = frame }
    e.get = function() return keyStore()[id] or "" end
    e.set = function(key)
        keyStore()[id] = key ~= "" and key or nil
        if key ~= "" then build() end
    end
    keys[#keys + 1] = e
    Addon.Keybinds.Register(e)
end
if Addon.Keybinds and Addon.Keybinds.Register then
    for i, name in ipairs(NAMES) do addKey("worldMarker" .. i, name, i, "FojjiCoreWorldMarker" .. i) end
    addKey("worldMarkerClear", "Clear all world markers", 9, "FojjiCoreWorldMarkerClear")
end

local function bindKeys()
    local used
    for _, e in ipairs(keys) do if e.get() ~= "" then used = true end end
    if used and build() then Addon.Keybinds.Apply() end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("UI_SCALE_CHANGED")
ev:RegisterEvent("DISPLAY_SIZE_CHANGED")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        bindKeys()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if not pending then return end
        pending = nil
        if not root then bindKeys() end
        if RM.OnUnlock then RM.OnUnlock() else RM.Sync() end
    elseif root then
        C_Timer.After(0, function() if locked() then pending = true else RM.Place() end end)
    end
end)
