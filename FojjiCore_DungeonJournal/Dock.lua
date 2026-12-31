local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Quests = FDJ.Quests
local Routes = FDJ.Routes
local Pins = FDJ.Pins
local WorldLayer = FDJ.WorldLayer

local Dock = {}
FDJ.Dock = Dock

local WIDTH = 340
local panel, tab, banner, tabs
local views = {}
local dungeon
local pinned = false

function Dock.Dungeon()
    return dungeon
end

function Dock.IsOpen()
    return panel ~= nil and panel:IsVisible()
end

local function fits()
    local right = WorldMapFrame:GetRight()
    local screen = UIParent:GetRight()
    if not right or not screen then return true end
    local scale = WorldMapFrame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return right * scale + WIDTH * panel:GetEffectiveScale() / UIParent:GetEffectiveScale() <= screen + 1
end

local function anchor()
    if not panel then return end
    panel:ClearAllPoints()
    tab:ClearAllPoints()
    local inside = (WorldMapFrame.IsMaximized and WorldMapFrame:IsMaximized()) or not fits()
    if inside then
        panel:SetPoint("TOPRIGHT", WorldMapFrame, "TOPRIGHT", -4, -26)
        panel:SetPoint("BOTTOMRIGHT", WorldMapFrame, "BOTTOMRIGHT", -4, 4)
        tab:SetPoint("TOPRIGHT", WorldMapFrame, "TOPRIGHT", -6, -66)
    else
        panel:SetPoint("TOPLEFT", WorldMapFrame, "TOPRIGHT", 2, 0)
        panel:SetPoint("BOTTOMLEFT", WorldMapFrame, "BOTTOMRIGHT", 2, 0)
        tab:SetPoint("TOPLEFT", WorldMapFrame, "TOPRIGHT", 1, -66)
    end
    tab:SetShown(FDJ:Option("dock") and not panel:IsShown())
    FDJ.InstanceMap.SetDockInset(inside and panel:IsShown() and WIDTH or 0)
end

local function paint()
    if not panel or not dungeon then return end
    banner.name:SetText(FDJ.ShortTitle(dungeon))
    if dungeon.raid then
        banner.meta:SetText(L.RAID_SIZE:format(dungeon.size))
    else
        local tag = FDJ.FactionTag(dungeon)
        banner.meta:SetText(("%s   ·   %s%s %s"):format(dungeon.zone, tag and (tag .. "   ·   ") or "", L.LEVELS,
            FDJ.Paint(FDJ.RangeColor(dungeon), dungeon.range[1] .. "-" .. dungeon.range[2])))
    end
    banner:SetHeight(math.max(44, math.ceil(banner.name:GetStringHeight() + banner.meta:GetStringHeight()) + 16))
    banner.follow:SetActive(not pinned and FDJ:Option("dockFollow"))
end

function Dock.SetDungeon(d, manual)
    if not d then return end
    if manual then pinned = true end
    dungeon = d
    if not panel then return end
    if panel:IsVisible() then FDJ.Prefetch(d) end
    paint()
    views.quests.list:SetDungeon(d)
    views.bosses.list:SetDungeon(d)
    if views.routes:IsVisible() then views.routes.list:Refresh() end
    FDJ:Emit("FDJ_DOCK")
end

local function follow(mapID)
    if pinned or not FDJ:Option("dockFollow") then return end
    local here = FDJ.CurrentMapInstance()
    if here and here.raid then
        if here ~= dungeon then Dock.SetDungeon(here) end
        return
    end
    if not mapID then return end
    local list = FDJ.DungeonsInZone(mapID)
    local pick
    for _, d in ipairs(list) do
        if FDJ.FitsLevel(d) and (not pick or d.range[1] > pick.range[1]) then pick = d end
    end
    pick = pick or list[1] or here
    if pick and pick ~= dungeon then Dock.SetDungeon(pick) end
end

function Dock.SyncBar()
    if not panel then return end
    panel.body:ClearAllPoints()
    panel.body:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -47)
    panel.body:SetPoint("BOTTOMRIGHT", -12, 12)
end

local function buildViews(body)
    local function view()
        local f = FDJ.NewFrame("Frame", nil, body)
        f:SetPoint("TOPLEFT", 0, 0)
        f:SetPoint("BOTTOMRIGHT", 0, 0)
        f:Hide()
        return f
    end

    local q = view()
    q.list = FDJ.QuestList.New(q, true)
    q.list.frame:SetAllPoints(q)
    views.quests = q

    local b = view()
    b.list = FDJ.BossList.New(b)
    b.list.frame:SetAllPoints(b)
    views.bosses = b

    local r = view()
    r.list = FDJ.RouteList.New(r, true, { "chart" })
    r.list.frame:SetPoint("TOPLEFT")
    r.list.frame:SetPoint("BOTTOMRIGHT", 0, 0)
    r.list.onOpen = function(route, edit)
        if route.scope == "chart" then
            FDJ.Journal.ShowRoute(route, edit)
        else
            Dock.ShowWorldRoute(route, edit)
        end
    end
    r.list.onCreate = function(scope)
        if scope == "chart" then
            FDJ.Journal.Open(dungeon, "map")
            FDJ.Journal.NewChartRoute()
        else
            local mapID = WorldLayer.MapID()
            if not WorldLayer.Editable(mapID) then
                FDJ.Print(L.PICK_ZONE_FIRST)
                return
            end
            FDJ.NewWorldRoute(mapID)
        end
    end
    r.list:SetSource(function() return dungeon and Routes.ForChart(dungeon) or {} end)
    views.routes = r
end

function Dock.ShowWorldRoute(route, edit, mapID)
    local first = route and (route.points[1] or route.strokes[1] or route.marks[1])
    local target = mapID or (first and first.m)
    if not WorldMapFrame:IsShown() then
        if not Pins.OpenMap(target or (dungeon and FDJ.ZoneMap(dungeon.zone))) then return end
    else
        FDJ.InstanceMap.ShowWorld()
        if target and WorldMapFrame:GetMapID() ~= target then WorldMapFrame:SetMapID(target) end
    end
    if FDJ.InstanceMap and FDJ.InstanceMap.RouteMode then FDJ.InstanceMap.RouteMode(true) end
    WorldLayer.ShowRoute(route, edit)
    if edit and WorldLayer.tool == "view" then WorldLayer.SetTool("draw") end
end

local function build()
    FDJ.SyncTheme()
    panel = FDJ.NewFrame("Frame", "FojjiCoreDungeonDock", WorldMapFrame)
    panel:SetWidth(WIDTH)
    panel:SetFrameStrata(WorldMapFrame:GetFrameStrata())
    panel:SetFrameLevel(9950)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function() end)
    Kit.Fill(panel, C.frame, 1)
    if panel.SetIgnoreParentAlpha then panel:SetIgnoreParentAlpha(true) end
    Kit.Edge(panel, C.edge)

    local head = FDJ.NewFrame("Frame", nil, panel)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(32)
    Kit.Fill(head, C.header)
    Kit.Line(head, "BOTTOM", C.borderDim)
    local icon = head:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 7, 0)
    Kit.Logo(icon)
    local title = Kit.Text(head, "normal", C.white)
    title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    title:SetText("Dungeon Journal")
    local close = Kit.CloseButton(head, function() Dock.Close() end)
    close:SetPoint("RIGHT", -2, 0)
    local full = Kit.IconButton(head, "ui-book", 26, L.OPEN_JOURNAL, function()
        FDJ.Journal.Open(dungeon)
    end)
    full:SetPoint("RIGHT", close, "LEFT", -4, 0)

    banner = FDJ.NewFrame("Button", nil, panel)
    banner:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 11, -10)
    banner:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", -45, -10)
    banner:SetHeight(44)
    banner.name = Kit.Text(banner, "large", C.white)
    banner.name:SetPoint("TOPLEFT", 10, -6)
    banner.name:SetPoint("RIGHT", -30, 0)
    banner.name:SetWordWrap(true)
    banner.meta = Kit.Text(banner, "small", C.muted)
    banner.meta:SetPoint("TOPLEFT", banner.name, "BOTTOMLEFT", 0, -4)
    banner.meta:SetPoint("RIGHT", -30, 0)
    banner.meta:SetWordWrap(true)
    banner.follow = Kit.IconButton(panel, "ui-waypoint", 28, L.FOLLOW_TIP, function()
        if pinned then
            pinned = false
            FDJ:SetOption("dockFollow", true)
            follow(WorldLayer.MapID())
        else
            FDJ:SetOption("dockFollow", not FDJ:Option("dockFollow"))
        end
        paint()
    end)
    banner.follow:SetPoint("LEFT", banner, "RIGHT", 6, 0)
    local face, rim = Addon.UIKit.ControlPlate(banner)
    local caret = FDJ.InstanceMap.Icon(banner, "down")
    caret:SetPoint("RIGHT", -9, 0)
    local function repaint()
        local active = banner.over or banner.expanded
        local tone = active and C.accent or C.muted
        face:SetVertexColor(RGB(banner.pressed and C.accent or C.white, banner.pressed and 0.25 or active and 0.09 or 0.045))
        rim:SetVertexColor(RGB(tone, active and 0.82 or 0.28))
        caret:SetVertexColor(RGB(tone))
    end
    function banner:SetPickerOpen(open)
        self.expanded = open
        FDJ.InstanceMap.Arrow(caret, open)
        repaint()
    end
    banner:SetScript("OnClick", function(self)
        FDJ.InstanceMap.Menu(self, dungeon, function(d) Dock.SetDungeon(d, true) end)
    end)
    banner:SetScript("OnEnter", function(self)
        self.over = true
        repaint()
        if not self.expanded then Kit.Tip(self, L.CHOOSE_DUNGEON, nil, "ANCHOR_LEFT") end
    end)
    banner:SetScript("OnMouseDown", function(self, key) self.pressed = key == "LeftButton" repaint() end)
    banner:SetScript("OnMouseUp", function(self) self.pressed = false repaint() end)
    banner:SetScript("OnLeave", function(self)
        self.over, self.pressed = false, false
        repaint()
        Kit.HideTip()
    end)
    banner:SetScript("OnShow", function(self)
        self.over, self.pressed = false, false
        repaint()
        paint()
    end)
    Kit.OnRepaint(repaint)
    repaint()

    tabs = Kit.Tabs(panel, {
        { "quests", L.TAB_QUESTS },
        { "bosses", L.TAB_BOSSES },
        { "routes", L.TAB_ROUTES },
    }, function(key)
        for k, v in pairs(views) do v:SetShown(k == key) end
        FDJ.db.window.dockTab = key
    end)
    tabs.first:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", Addon.Native and 0 or -14, Addon.Native and -10 or -4)
    for _, b in pairs(tabs.buttons) do b:SetWidth(78) end
    local rule = panel:CreateTexture(nil, "BORDER")
    rule:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -36)
    rule:SetPoint("TOPRIGHT", banner, "BOTTOMRIGHT", 34, -36)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)
    if Addon.Native and Addon.Skin then Addon.Skin.Rule(rule) end

    local body = FDJ.NewFrame("Frame", nil, panel)
    panel.body = body
    buildViews(body)

    tab = FDJ.NewFrame("Button", "FojjiCoreDungeonDockTab", WorldMapFrame)
    tab:SetSize(36, 36)
    tab:SetFrameStrata(WorldMapFrame:GetFrameStrata())
    tab:SetFrameLevel(9960)
    if tab.SetIgnoreParentAlpha then tab:SetIgnoreParentAlpha(true) end
    local tabFace, tabRim = Addon.UIKit.ControlPlate(tab)
    local glyph = Kit.Glyph(tab, "ui-book", 20, C.accent)
    glyph:SetPoint("CENTER")
    local function paintTab()
        tabFace:SetVertexColor(0.095, 0.093, 0.101, 0.98)
        tabRim:SetVertexColor(RGB(tab.over and C.accent or C.text, tab.over and 0.86 or 0.40))
        glyph:SetVertexColor(RGB(tab.pressed and C.white or C.accent))
    end
    tab:SetScript("OnClick", function()
        Kit.HideTip()
        if panel:IsShown() then Dock.Close() else Dock.Open() end
    end)
    tab:SetScript("OnEnter", function(self)
        self.over = true
        paintTab()
        Kit.Tip(self, FDJ.title, L.DOCK_SHOW, "ANCHOR_LEFT")
    end)
    tab:SetScript("OnMouseDown", function(self, key) self.pressed = key == "LeftButton" paintTab() end)
    tab:SetScript("OnMouseUp", function(self) self.pressed = false paintTab() end)
    tab:SetScript("OnLeave", function(self)
        self.over, self.pressed = false, false
        paintTab()
        Kit.HideTip()
    end)
    tab:SetScript("OnShow", function(self) self.over, self.pressed = false, false paintTab() end)
    Kit.OnRepaint(paintTab)
    paintTab()

    panel:SetScript("OnShow", function()
        FDJ.Prefetch(dungeon)
        anchor()
        Dock.SyncBar()
    end)
    panel:SetScript("OnHide", anchor)
    panel:Hide()

    FDJ.WatchFrame(WorldMapFrame, function() Dock.Apply() end)
    FDJ.OnMapLayout(function() C_Timer.After(0, anchor) end)
    do
        FDJ.OnMapChanged(function()
            follow(WorldLayer.MapID())
            if panel:IsShown() and views.routes:IsShown() then views.routes.list:Refresh() end
        end)
    end
    FDJ:On("FDJ_PLACING", function()
        if Pins.placing then Dock.Open() end
        Dock.SyncBar()
    end)
    FDJ:On("FDJ_WORLD_REFRESH", Dock.SyncBar)
    FDJ:On("FDJ_ROUTES", Dock.SyncBar)
    FDJ:On("FDJ_OPTION", function(key)
        if key == "dock" then Dock.Apply() end
        if key == "dockFollow" then paint() end
    end)
    FDJ:On("FDJ_DOCK_DUNGEON", function(d)
        Dock.SetDungeon(d, true)
        FDJ.db.options.dockOpen = true
    end)
    FDJ:On("FDJ_SHOW_WORLD_ROUTE", function(route, edit, mapID) Dock.ShowWorldRoute(route, edit, mapID) end)
    FDJ:On("FDJ_ENTERED", function(d)
        if not pinned then Dock.SetDungeon(d or FDJ.CurrentMapInstance()) end
    end)

    Dock.SetDungeon(dungeon or FDJ.CurrentMapInstance() or FDJ.SuggestedDungeon())
    local saved = FDJ.db.window.dockTab
    tabs:Select(views[saved or ""] and saved or "quests")
end

function Dock.Apply()
    if not panel then return end
    if not FDJ:Option("dock") and not Pins.placing then
        panel:Hide()
        tab:Hide()
        return
    end
    if FDJ.db.options.dockOpen or Pins.placing then
        panel:Show()
        follow(WorldLayer.MapID())
    else
        panel:Hide()
    end
    anchor()
end

function Dock.Open()
    if not panel then return end
    FDJ.db.options.dockOpen = true
    panel:Show()
    anchor()
    FDJ:Emit("FDJ_DOCK")
end

function Dock.Close()
    if not panel then return end
    FDJ.db.options.dockOpen = false
    panel:Hide()
    anchor()
    FDJ:Emit("FDJ_DOCK")
end

function Dock.Init()
    if panel or not WorldMapFrame then return end
    WorldLayer.Init()
    FDJ.InstanceMap.Init()
    build()
    Dock.Apply()
end
