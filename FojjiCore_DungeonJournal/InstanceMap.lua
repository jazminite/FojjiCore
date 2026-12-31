local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local K = Addon.UIKit
local Routes = FDJ.Routes
local Pins = FDJ.Pins

local InstanceMap = {}
FDJ.InstanceMap = InstanceMap

local frame, chart, pick, toggle, chooser, title, cover, routesBtn, rbar, hintStrip
local routeMode = false
local chartMode = false
local editWidgets = {}
local tools = {}
local hidden = false
local dungeon
local chosen
local openMap
local openedAt = 0
local worldOnce = false

local PICK_ROW, PICK_COUNT = 26, 8
local picker

local art = { map = "ui-gateway", world = "fc:icon-globe", route = "ui-route", down = "fc:icon-chevron-down", up = "fc:icon-chevron-up" }
local sizes = { map = 20, world = 19, route = 16, down = 14 }

local function mapIcon(parent, key) return Kit.Glyph(parent, art[key], sizes[key], C.text) end
local function mapArrow(t, open) Kit.SetGlyph(t, open and art.up or art.down) end

InstanceMap.Icon, InstanceMap.Arrow = mapIcon, mapArrow

local function mapButton(parent, key, onClick, tip, detail)
    local b = FDJ.NewFrame("Button", nil, parent)
    local main = key == "map" or key == "world"
    b.mapGlyph = key
    b:SetSize(key == "down" and 23 or 30, 30)
    local face, rim = K.ControlPlate(b)
    local shade = Kit.Gradient(b, "VERTICAL", C.accent, .32, .06, "BACKGROUND", 1)
    shade:SetPoint("TOPLEFT", 1, -1)
    shade:SetPoint("BOTTOMRIGHT", -1, 1)
    b.glyph = mapIcon(b, key)
    b.glyph:SetPoint("CENTER")
    function b:Paint()
        if key == "down" then mapArrow(self.glyph, self.expanded) end
        local active = self.expanded or self.pressed
        face:SetVertexColor(.055, .056, .076, .97)
        shade:SetAlpha(active and 1 or main and .48 or 0)
        rim:SetVertexColor(RGB(self.expanded and C.accent or C.white, self.expanded and .9 or self.over and .65 or .24))
        self.glyph:SetVertexColor(RGB(self.over and C.white or (main or active) and C.accent or C.text))
    end
    b:SetScript("OnEnter", function(self)
        self.over = true
        self:Paint()
        if not self.expanded then
            local sub = type(detail) == "function" and detail() or detail
            Kit.Tip(self, tip, sub, "ANCHOR_BOTTOM")
        end
    end)
    local function leave(self)
        self.over, self.pressed = false, false
        self:Paint()
        K.DropTip(self)
    end
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
    b:SetScript("OnMouseDown", function(self, btn)
        if btn == "LeftButton" then self.pressed = true self:Paint() end
    end)
    b:SetScript("OnMouseUp", function(self) self.pressed = false self:Paint() end)
    b:SetScript("OnShow", b.Paint)
    b:SetScript("OnClick", function(self) K.DropTip(self) onClick(self) end)
    Kit.OnRepaint(function() if b:IsVisible() then b:Paint() end end)
    b:Paint()
    return b
end

local function pickerState(owner, open)
    if not owner then return end
    K.DropTip(owner)
    if owner == toggle then
        K.DropTip(chooser)
        chooser.expanded = open
        chooser:Paint()
    elseif owner.SetPickerOpen then
        owner:SetPickerOpen(open)
    end
end

local function menuBounds(anchor, menuWidth)
    local scroll = WorldMapFrame and WorldMapFrame.ScrollContainer
    local level = UIParent:GetEffectiveScale()
    local s = anchor:GetEffectiveScale() / level
    local left, top, width, height = 0, UIParent:GetHeight(), UIParent:GetWidth(), UIParent:GetHeight()
    if scroll and cover and (anchor == toggle or anchor == cover.titleBtn) and scroll:GetLeft() then
        local ratio = scroll:GetEffectiveScale() / level
        left = math.max(0, scroll:GetLeft() * ratio)
        width = math.min(width, scroll:GetRight() * ratio) - left
        top = math.min(top, scroll:GetTop() * ratio, anchor:GetBottom() * s)
        if anchor == cover.titleBtn then
            local first = frame.float.first
            if chartMode then
                top = math.min(top, frame.bar:GetBottom() * frame.bar:GetEffectiveScale() / level)
            elseif first:GetLeft() and first:GetLeft() * first:GetEffectiveScale() / level < anchor:GetLeft() * s + menuWidth + 4 then
                top = math.min(top, first:GetBottom() * first:GetEffectiveScale() / level)
            end
        end
        height = top - math.max(0, scroll:GetBottom() * ratio)
    else
        top = anchor:GetBottom() * s
    end
    local right = anchor == toggle or anchor:GetCenter() * s > left + width / 2
    local edge = right and (anchor == toggle and chooser or anchor):GetRight() or anchor:GetLeft()
    return left + 6, top - 4, math.max(1, width - 12), math.max(1, height - 10), edge * s, right
end

local aliases = {
    ragefire = "rfc", wailing = "wc", shadowfang = "sfk", blackfathom = "bfd", kraul = "rfk", downs = "rfd",
    deadmines = "vc dm", zulfarrak = "zf", sunken = "st", scholomance = "scholo", raid_hyjal = "mh",
}
local spires = { lbrs = "Lower Blackrock Spire", ubrs = "Upper Blackrock Spire" }
local function searchText(d, title)
    return " " .. table.concat({ FDJ.DungeonTitle(d), title, Addon.TrText(title),
        d.zone or "", Addon.TrText(d.zone or ""), d.key:gsub("_", " "), d.short or aliases[d.key] or "" }, " "):lower()
end

local function pickerRow(box, d)
    local row = FDJ.NewFrame("Button", nil, box.scroll.content)
    row.d = d
    local title = spires[d.key] or FDJ.DungeonTitle(d)
    row.terms = searchText(d, title)
    row:SetHeight(PICK_ROW)
    row.marker = Kit.Line(row, "LEFT", C.accent, 1, 2, 2)
    row.wash = Kit.Gradient(row, "HORIZONTAL", C.accent, .20, .04)
    row.wash:SetAllPoints()
    row.hot = Kit.Fill(row, C.white, .07, "BACKGROUND", 2)
    row.hot:Hide()
    row.name = Kit.Text(row, "small", C.text)
    row.name:SetPoint("LEFT", 10, 0)
    local name = Addon.TrText(title)
    if d.family then name = name:gsub(": ", FDJ.Paint("dim", " · ")) end
    row.name:SetText(name)
    row.range = Kit.Text(row, "tiny", C.muted, "RIGHT")
    row.range:SetPoint("RIGHT", -8, 0)
    row.meta = d.raid and L.RAID_PLAYERS:format(d.size) or d.range[1] .. "-" .. d.range[2]
    row.range:SetText(row.meta)
    local side = FDJ.DungeonSide(d)
    if side then
        row.side = row:CreateTexture(nil, "ARTWORK")
        row.side:SetTexture(FDJ.media .. "ui-dot")
        row.side:SetSize(5, 5)
        row.side:SetPoint("LEFT", 3, 0)
        if side == "Alliance" then row.side:SetVertexColor(.25, .55, 1) else row.side:SetVertexColor(.9, .22, .19) end
        row.side:Hide()
    end
    row:SetScript("OnEnter", function(self)
        self.hot:Show()
        if self.side then self.side:Show() end
        self.range:SetTone(self.d.raid and C.text or FDJ.ListRangeColor(self.d, C.text))
        self.name:SetTone(C.white)
    end)
    local function leave(self)
        self.hot:Hide()
        if self.side then self.side:Hide() end
        self.range:SetTone(C.muted)
        self.name:SetTone(self.current and C.white or C.text)
    end
    row:SetScript("OnLeave", leave)
    row:SetScript("OnHide", leave)
    row:SetScript("OnClick", function(self)
        local onPick = picker.onPick
        picker.blocker:Hide()
        if onPick then onPick(self.d) end
    end)
    box.rows[#box.rows + 1] = row
end

local function arrange(box)
    local owner = picker.anchor
    local raids = box.tabs.current == "raids"
    local query = not raids and box.search:GetText():lower():match("^%s*(.-)%s*$") or ""
    if #query == 2 then query = " " .. query end
    local first, selected, count = nil, nil, 0
    local wide = math.max(242, box.dungeons:GetWidth() + box.raids:GetWidth() + 26)
    for _, row in ipairs(box.rows) do
        local d = row.d
        local tab = (d.raid and true or false) == raids
        local labels = row.name:GetUnboundedStringWidth() + row.range:GetUnboundedStringWidth()
        wide = math.max(wide, math.ceil(labels) + 56)
        local match = tab and (query == "" or row.terms:find(query, 1, true) ~= nil)
        row:SetShown(match)
        if match then
            first = first or row
            row.current = d == picker.current
            if row.current then selected = count end
            row.marker:SetShown(row.current)
            row.wash:SetShown(row.current)
            row.name:SetTone(row.current and C.white or C.text)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -count * PICK_ROW)
            row:SetPoint("TOPRIGHT", 0, -count * PICK_ROW)
            count = count + 1
        end
    end
    box.first = first
    box.empty:SetShown(count == 0)
    box.search:SetShown(not raids)
    box.clear:SetShown(query ~= "")
    local left, top, width, height, edge, right = menuBounds(owner, wide)
    local head = raids and 37 or 70
    local lines = math.max(1, math.min(PICK_COUNT, count, math.floor((height - head - 6) / PICK_ROW)))
    local full = head + lines * PICK_ROW + 6
    local scale = math.min(1, height / full, width / wide)
    local x = math.max(left, math.min(left + width - wide * scale, right and edge - wide * scale or edge))
    local ratio = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    box:SetScale(scale)
    box:SetSize(wide, full)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", (x - owner:GetLeft() * ratio) / scale, (top - owner:GetBottom() * ratio) / scale)
    local sc = box.scroll
    sc:ClearAllPoints()
    sc:SetPoint("TOPLEFT", 6, -head)
    sc:SetPoint("BOTTOMRIGHT", -5, 6)
    sc:SetContentHeight(count * PICK_ROW)
    sc:To((selected and query == "" and selected - math.floor(lines / 2) or 0) * PICK_ROW)
    if box.lastScale ~= scale then
        if box.lastScale or scale ~= 1 then K.RefreshScale() end
        box.lastScale = scale
    end
end

local function menuBox()
    local blocker = FDJ.NewFrame("Button", nil, UIParent)
    blocker:SetAllPoints(UIParent)
    blocker:RegisterForClicks("AnyUp")
    blocker:Hide()
    blocker:SetScript("OnClick", function(self) self:Hide() end)
    local box = FDJ.NewFrame("Frame", nil, blocker)
    box:SetClampedToScreen(true)
    box:EnableMouse(true)
    Kit.Fill(box, C.frame, 1)
    Kit.Edge(box, C.border)
    local header = Kit.Gradient(box, "HORIZONTAL", C.accent, .10, 0)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(31)
    local line = Kit.Line(box, "TOP", C.borderDim)
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 1, -32)
    line:SetPoint("TOPRIGHT", -1, -32)
    box.tabs = Kit.Tabs(box, { {"dungeons", L.BROWSE_DUNGEONS}, {"raids", L.BROWSE_RAIDS} }, function()
        box.search:ClearFocus()
        arrange(box)
    end, true)
    box.dungeons, box.raids = box.tabs.buttons.dungeons, box.tabs.buttons.raids
    box.dungeons:SetPoint("TOPLEFT", 5, -2)
    box.dungeons:SetHeight(30)
    box.raids:SetHeight(30)
    box.search = Kit.Input(box, 200, 25, "Search", function()
        if picker and picker.anchor and not box.resetting then arrange(box) end
    end, function()
        if box.first and box.search:GetText():find("%S") then box.first:Click() end
    end, "fc:icon-search")
    box.search:SetPoint("TOPLEFT", 8, -39)
    box.search:SetPoint("TOPRIGHT", -8, -39)
    box.search:SetTextInsets(27, 24, 0, 0)
    box.search:SetScript("OnEscapePressed", function() blocker:Hide() end)
    box.clear = Kit.CloseButton(box.search, function() box.search:SetText("") end)
    box.clear:SetSize(22, 22)
    box.clear:SetPoint("RIGHT", -1, 0)
    box.empty = Kit.Text(box, "small", C.muted)
    box.empty:SetPoint("TOPLEFT", 16, -77)
    box.empty:SetText(L.NO_MATCH)
    box.scroll = Kit.Scroller(box)
    box.rows = {}
    local families = {}
    for _, d in ipairs(FDJ.Dungeons) do
        if not d.family then
            pickerRow(box, d)
        elseif not families[d.family] then
            families[d.family] = true
            for _, wing in ipairs(FDJ.Dungeons) do
                if wing.family == d.family then pickerRow(box, wing) end
            end
        end
    end
    for _, d in ipairs(FDJ.Raids or {}) do
        if #d.floors > 0 then pickerRow(box, d) end
    end
    blocker:SetScript("OnHide", function()
        box.search:ClearFocus()
        pickerState(picker.anchor, false)
        picker.anchor, picker.current, picker.onPick = nil, nil, nil
    end)
    return { blocker = blocker, box = box }
end

local function dungeonMenu(anchor, current, onPick)
    if picker and picker.blocker:IsShown() and picker.anchor == anchor then picker.blocker:Hide() return end
    if not picker then picker = menuBox() end
    if picker.anchor then pickerState(picker.anchor, false) end
    picker.anchor, picker.current, picker.onPick = anchor, current, onPick
    pickerState(anchor, true)
    local box = picker.box
    anchor.menu = box
    if anchor == toggle then chooser.menu = box end
    box.resetting = true
    box.search:SetText("")
    box.resetting = false
    local here = FDJ.CurrentMapInstance()
    for _, row in ipairs(box.rows) do
        row.range:SetText(row.d == here and FDJ.Paint("good", L.MAP_HERE) or row.meta)
    end
    box.tabs:Select(current and current.raid and "raids" or "dungeons")

    local strata = "FULLSCREEN_DIALOG"
    local w = anchor
    while w and w.GetFrameStrata do
        if w:GetFrameStrata() == "FULLSCREEN_DIALOG" or w:GetFrameStrata() == "TOOLTIP" then strata = "TOOLTIP" break end
        w = w.GetParent and w:GetParent()
    end
    picker.blocker:SetFrameStrata(strata)
    box:SetFrameStrata(strata)
    picker.blocker:SetFrameLevel(400)
    box:SetFrameLevel(405)
    picker.blocker:Show()
    if anchor.HookScript and not anchor.pickerCloses then
        anchor.pickerCloses = true
        anchor:HookScript("OnHide", function(self)
            if picker.anchor == self then picker.blocker:Hide() end
        end)
    end
end
InstanceMap.Menu = dungeonMenu

local function guessFloor(d)
    if d.raid then return 1 end
    for _, boss in ipairs(d.bosses) do
        if not boss.rare and not FDJ.Runs.Killed(boss) then return boss.f end
    end
    return 1
end

local function syncTools()
    if not frame then return end
    local route = chart.route
    pick:SetLabel(route and route.name or L.NO_ROUTE)
    pick.label:SetTone(route and C.text or C.muted)
    for key, b in pairs(tools) do b:SetActive(chart.tool == key or (key == "view" and not chart:Editing())) end
    tools.undo:SetEnabled(Routes.CanUndo(route))
    local c = chart.brushColor and FDJ.RouteColors[chart.brushColor] or (route and Routes.Color(route)) or C.accent
    frame.ink.glyph:SetVertexColor(c[1], c[2], c[3], 1)
    for _, w in ipairs(editWidgets) do w:SetShown(chartMode) end
    if not frame.float then return end
    frame.bar:SetShown(chartMode)
    frame.float:SetShown(not chartMode)
    frame.holder:ClearAllPoints()
    if chartMode then
        frame.holder:SetPoint("TOPLEFT", frame.bar, "BOTTOMLEFT", 10, -10)
    else
        frame.holder:SetPoint("TOPLEFT", 10, -10)
    end
    frame.holder:SetPoint("BOTTOMRIGHT", -10, 10)
    if frame.routesToggle then
        frame.routesToggle:SetLabel(chartMode and L.DONE or L.ROUTES)
        frame.routesToggle:SetActive(chartMode)
    end
    if frame.routeName then
        frame.routeName:SetShown(not chartMode and route ~= nil)
        frame.routeName:SetText(route and (FDJ.Paint("dim", L.SHOWING .. "  ") .. route.name) or "")
    end
end

local function ensureRoute()
    if chart.route then return chart.route end
    local route = Routes.Create("chart", dungeon.key, FDJ.RouteTitle(L.ROUTE_DEFAULT, FDJ.DungeonTitle(dungeon)))
    chart:SetRoute(route)
    return route
end

-- The dock moves inside the map if maximized or too close to the screen edge.
local dockInset, lastInset, lastMap = 0
local function placeButtons()
    if not routesBtn then return end
    local showMap = FDJ:Option("mapButton") ~= false
    if lastInset == dockInset and lastMap == showMap then return end
    lastInset, lastMap = dockInset, showMap
    local scroll = WorldMapFrame.ScrollContainer
    local x = -50 - dockInset
    chooser:ClearAllPoints()
    chooser:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", x, -8)
    routesBtn:ClearAllPoints()
    if showMap then routesBtn:SetPoint("RIGHT", toggle, "LEFT", -6, 0)
    else routesBtn:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", x, -8) end
    frame.float:ClearAllPoints()
    frame.float:SetPoint("TOPRIGHT", x, -8)
end

function InstanceMap.SetDockInset(inset)
    dockInset = inset
    placeButtons()
end

local function build()
    local scroll = WorldMapFrame.ScrollContainer
    frame = FDJ.NewFrame("Frame", "FojjiCoreDungeonInstanceMap", WorldMapFrame)
    frame:SetAllPoints(scroll)
    frame:SetFrameLevel(9900)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function() end)
    Kit.Fill(frame, C.frame, 0.98)

    local bar = FDJ.NewFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(40)
    Kit.Fill(bar, C.header, 0.96)
    Kit.Line(bar, "BOTTOM", C.borderDim)
    frame.bar = bar

    local nav = WorldMapFrame.NavBar
    cover = FDJ.NewFrame("Frame", nil, WorldMapFrame)
    if nav then
        cover:SetAllPoints(nav)
        cover:SetFrameLevel(nav:GetFrameLevel() + 20)
    else
        cover:SetPoint("BOTTOMLEFT", scroll, "TOPLEFT", 0, 2)
        cover:SetPoint("BOTTOMRIGHT", scroll, "TOPRIGHT", -60, 2)
        cover:SetHeight(30)
        cover:SetFrameLevel(scroll:GetFrameLevel() + 400)
    end
    cover:EnableMouse(true)
    Kit.Fill(cover, C.header, 1)
    local lead = Kit.Gradient(cover, "HORIZONTAL", C.accent, .13, 0, "BACKGROUND", 1)
    lead:SetPoint("TOPLEFT")
    lead:SetPoint("BOTTOMLEFT")
    lead:SetWidth(260)
    local line = K.Rule(cover, .72)
    line:SetPoint("BOTTOMLEFT")
    line:SetWidth(300)
    local icon = cover:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 10, 0)
    Kit.Logo(icon)
    local titleBtn = FDJ.NewFrame("Button", nil, cover)
    titleBtn:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    titleBtn:SetHeight(26)
    titleBtn.hl = Kit.Fill(titleBtn, C.white, 0, "BACKGROUND")
    title = Kit.Text(titleBtn, 14, C.white)
    title:SetPoint("LEFT", 4, 0)
    local caret = mapIcon(titleBtn, "down")
    function titleBtn:SetPickerOpen(open)
        self.expanded = open
        mapArrow(caret, open)
        caret:SetVertexColor(RGB(open and C.accent or C.muted))
    end
    titleBtn:SetPickerOpen(false)
    caret:SetPoint("LEFT", title, "RIGHT", 6, -1)
    titleBtn:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0.05)
        caret:SetVertexColor(RGB(C.accent))
        if not self.expanded then Kit.Tip(self, L.CHOOSE_DUNGEON, nil, "ANCHOR_BOTTOM") end
    end)
    local function leaveTitle(self)
        self.hl:SetColorTexture(1, 1, 1, 0)
        caret:SetVertexColor(RGB(self.expanded and C.accent or C.muted))
        K.DropTip(self)
    end
    titleBtn:SetScript("OnLeave", leaveTitle)
    titleBtn:SetScript("OnHide", leaveTitle)
    titleBtn:SetScript("OnClick", function(self)
        dungeonMenu(self, dungeon, function(d) InstanceMap.ShowDungeon(d) end)
    end)
    cover.titleBtn = titleBtn
    cover:Hide()

    local function toWorld()
        hidden = true
        InstanceMap.Update()
    end
    local hide = mapButton(bar, "world", toWorld, L.GAME_MAP)
    hide:SetPoint("RIGHT", -10, 0)
    hide:SetFrameLevel(bar:GetFrameLevel() + 2)
    local journal = Kit.IconButton(bar, "ui-book", 28, L.OPEN_JOURNAL, function() FDJ.Journal.Open(dungeon or nil, "map") end)
    journal:SetPoint("RIGHT", hide, "LEFT", -8, 0)

    local function tool(key, glyph, tip)
        local b = Kit.IconButton(bar, glyph, 28, tip, function(self)
            if not dungeon then return end
            if key == "undo" then
                Routes.Undo(chart.route)
                return
            end
            if key ~= "view" then ensureRoute() end
            if key == "mark" then
                local items = {}
                for _, m in ipairs(Routes.Stamps) do
                    items[#items + 1] = {
                        text = Routes.MarkIcon(m, 14) .. "  " .. (L["MARK_" .. m.key:upper()] or m.key),
                        checked = chart.markKind == m.key,
                        onClick = function()
                            chart.markKind = m.key
                            chart:SetTool("mark")
                        end,
                    }
                end
                Kit.Menu(self, items, 180)
                return
            end
            chart:SetTool(chart.tool == key and "view" or key)
        end)
        tools[key] = b
        return b
    end
    local share = Kit.IconButton(bar, "ui-party", 28, L.SHARE_ROUTE_TIP, function()
        if chart.route then Routes.Share(chart.route) else FDJ.Print(L.NO_ROUTE_TO_SHARE) end
    end)
    local routesToggle = Kit.Button(bar, L.ROUTES, nil, 26, function()
        chartMode = not chartMode
        if not chartMode then chart:SetTool("view") end
        syncTools()
    end, nil, "ui-route")
    routesToggle:SetPoint("RIGHT", journal, "LEFT", -8, 0)
    routesToggle.tip = L.DUNGEON_ROUTES_TIP
    frame.routesToggle = routesToggle
    share:SetPoint("RIGHT", routesToggle, "LEFT", -14, 0)
    local export = Kit.IconButton(bar, "fc:icon-export", 28, L.EXPORT_TIP, function()
        if chart.route then FDJ.RouteList.Export(chart.route) end
    end)
    export:SetPoint("RIGHT", share, "LEFT", -2, 0)
    tools.share, tools.export = nil, nil
    local width = Kit.IconButton(bar, "ui-dot", 28, L.BRUSH_SIZE, function(self)
        chart.brush = chart.brush % #Routes.Widths + 1
        local size = 8 + (chart.brush - 1) * 4
        self.glyph:SetSize(size, size)
    end)
    width:SetPoint("RIGHT", export, "LEFT", -14, 0)
    local inkBtn = Kit.IconButton(bar, "ui-dot", 28, L.INK_COLOR, function(self)
        local items = { { text = L.INK_ROUTE, checked = chart.brushColor == nil, onClick = function()
            chart.brushColor, chart.markColor = nil, nil
            syncTools()
        end } }
        for i, c in ipairs(FDJ.RouteColors) do
            items[#items + 1] = { text = FDJ.Paint(c, L.INK_N:format(i)), checked = chart.brushColor == i, onClick = function()
                chart.brushColor, chart.markColor = i, i
                syncTools()
            end }
        end
        Kit.Menu(self, items, 150)
    end)
    inkBtn:SetPoint("RIGHT", width, "LEFT", -2, 0)
    inkBtn.keepColor = true
    frame.ink = inkBtn
    tool("undo", "ui-undo", L.UNDO_TIP):SetPoint("RIGHT", inkBtn, "LEFT", -10, 0)
    tool("erase", "ui-eraser", L.TOOL_ERASE):SetPoint("RIGHT", tools.undo, "LEFT", -8, 0)
    tool("text", "fc:icon-font", L.TOOL_TEXT):SetPoint("RIGHT", tools.erase, "LEFT", -2, 0)
    tool("mark", "ui-stamp", L.TOOL_MARK):SetPoint("RIGHT", tools.text, "LEFT", -2, 0)
    tool("stops", "ui-route", L.TOOL_STOPS):SetPoint("RIGHT", tools.mark, "LEFT", -2, 0)
    tool("draw", "ui-brush", L.TOOL_DRAW):SetPoint("RIGHT", tools.stops, "LEFT", -2, 0)
    tool("view", "ui-cursor", L.TOOL_VIEW):SetPoint("RIGHT", tools.draw, "LEFT", -2, 0)

    pick = Kit.Button(bar, L.NO_ROUTE, nil, 28, nil, "dropdown")
    pick:SetPoint("LEFT", bar, "LEFT", 46, 0)
    pick:SetPoint("RIGHT", tools.view, "LEFT", -10, 0)
    for _, w in ipairs({ pick, share, export, width, inkBtn }) do editWidgets[#editWidgets + 1] = w end
    for _, b in pairs(tools) do editWidgets[#editWidgets + 1] = b end
    frame.routeName = Kit.Text(bar, "small", C.text)
    frame.routeName:SetPoint("LEFT", 46, 0)
    frame.routeName:SetPoint("RIGHT", routesToggle, "LEFT", -10, 0)
    frame.routeName:SetWordWrap(false)
    pick.label:SetJustifyH("LEFT")
    pick:SetScript("OnClick", function(_, button)
        if not dungeon then return end
        local function newRoute()
            Kit.Prompt(L.NAME_ROUTE, FDJ.RouteTitle(L.ROUTE_DEFAULT, FDJ.DungeonTitle(dungeon)), function(text)
                local route = Routes.Create("chart", dungeon.key, text ~= "" and text or nil)
                chart:SetRoute(route)
                chart:SetTool("draw")
                syncTools()
            end)
        end
        local function selectRoute(route)
            if route and route.scope == "world" then
                FDJ.Dock.ShowWorldRoute(route, false)
                return
            end
            if route and route.key ~= dungeon.key then
                InstanceMap.ShowDungeon(FDJ.ChartDungeon(route.key))
            end
            chart:SetRoute(route, true)
            chart:SetTool("view")
        end
        FDJ.RouteList.OpenPicker(pick, button, dungeon, chart.route, selectRoute, {
            { text = L.NEW_ROUTE_DOTS, color = C.accent, onClick = newRoute },
            { text = L.IMPORT_DOTS, color = C.accent, onClick = function() FDJ.RouteList.ImportDialog(selectRoute) end },
        })
    end)
    pick.tip = L.ROUTE_PICK_TIP

    local holder = FDJ.NewFrame("Frame", nil, frame)
    frame.holder = holder
    holder:SetPoint("TOPLEFT", 10, -10)
    holder:SetPoint("BOTTOMRIGHT", -10, 10)
    chart = FDJ.Chart.New(holder, 800)
    chart.compactLinks = true
    chart.brush = FDJ.opt.brush or 2
    chart.view:SetPoint("CENTER")
    chart.onTool = syncTools
    chart.onBossClick = function(boss) FDJ.Journal.Open(boss.dungeon, "overview", boss) end
    holder:SetScript("OnSizeChanged", function(_, w, h) chart:Resize(w, h) end)

    local float = FDJ.NewFrame("Frame", nil, frame)
    float:SetSize(64, 30)
    float:SetFrameLevel(frame:GetFrameLevel() + 30)
    chart.onRightClick = toWorld
    local worldBtn = mapButton(float, "world", toWorld, L.GAME_MAP)
    worldBtn:SetPoint("RIGHT", 0, 0)
    local editBtn = mapButton(float, "route", function()
        chartMode = true
        syncTools()
    end, L.ROUTES, L.DUNGEON_ROUTES_TIP)
    editBtn:SetPoint("RIGHT", worldBtn, "LEFT", -4, 0)
    editBtn:SetFrameLevel(float:GetFrameLevel() + 1)
    worldBtn:SetFrameLevel(float:GetFrameLevel() + 1)
    float.first = editBtn
    frame.float = float

    local function targetDungeon()
        return FDJ.CurrentMapInstance() or chosen or (FDJ.Dock and FDJ.Dock.Dungeon and FDJ.Dock.Dungeon())
    end
    chooser = mapButton(WorldMapFrame, "down", function()
        dungeonMenu(toggle, targetDungeon(), function(d) InstanceMap.ShowDungeon(d) end)
    end, L.CHOOSE_DUNGEON)
    chooser:SetFrameLevel(9950)
    chooser:Hide()
    toggle = mapButton(WorldMapFrame, "map", function(self)
        local d = targetDungeon()
        if d then
            InstanceMap.ShowDungeon(d)
        else
            dungeonMenu(self, nil, function(pickd) InstanceMap.ShowDungeon(pickd) end)
        end
    end, L.DUNGEON_MAP, function()
        local d = targetDungeon()
        return d and FDJ.DungeonTitle(d) or L.CHOOSE_DUNGEON
    end)
    toggle:SetFrameLevel(9950)
    toggle:SetPoint("RIGHT", chooser, "LEFT", -2, 0)
    toggle:Hide()
    routesBtn = mapButton(WorldMapFrame, "route", function()
        InstanceMap.RouteMode(true)
    end, L.ROUTES, L.ROUTES_WORLD_BTN_TIP)
    routesBtn:SetFrameLevel(9950)
    routesBtn:Hide()
    InstanceMap.BuildRouteBar(scroll)

    FDJ:On("FDJ_ROUTES", function() if frame:IsVisible() then syncTools() end end)
end

local BAR_TOOLS = {
    { "view", "ui-cursor", "TOOL_VIEW" },
    { "draw", "ui-brush", "TOOL_DRAW" },
    { "stops", "ui-route", "TOOL_STOPS" },
    { "mark", "ui-stamp", "TOOL_MARK" },
    { "text", "fc:icon-font", "TOOL_TEXT" },
    { "erase", "ui-eraser", "TOOL_ERASE" },
}

local function layerTool()
    local Layer = FDJ.WorldLayer
    if not (Layer.editing and Layer.route) then return "view" end
    return Layer.tool
end

local function ensureWorldRoute()
    local Layer = FDJ.WorldLayer
    if Layer.route and Layer.route.scope == "world" then return Layer.route end
    local mapID = Layer.MapID()
    local route = Routes.Create("world", nil, FDJ.RouteTitle(L.WORLD_ROUTE_DEFAULT, FDJ.MapName(mapID)))
    Layer.ShowRoute(route, false)
    return route
end

local function useTool(key)
    local Layer = FDJ.WorldLayer
    if key == "view" then
        Layer.StopEditing()
        return
    end
    local route = ensureWorldRoute()
    Layer.route = route
    Layer.editing = true
    Layer.SetTool(key)
end

local function routePicker(anchor, button)
    local Layer = FDJ.WorldLayer
    local function newRoute()
        local mapID = Layer.MapID()
        Kit.Prompt(L.NAME_ROUTE, FDJ.RouteTitle(L.WORLD_ROUTE_DEFAULT, FDJ.MapName(mapID)), function(text)
            local route = Routes.Create("world", nil, text ~= "" and text or nil)
            Layer.ShowRoute(route, true)
            Layer.SetTool("draw")
        end)
    end
    local function selectRoute(route)
        if route and route.scope == "chart" then
            InstanceMap.ShowDungeon(FDJ.ChartDungeon(route.key))
            chartMode = true
            chart:SetRoute(route, true)
            chart:SetTool("view")
        elseif route then
            FDJ.Dock.ShowWorldRoute(route, false)
        else
            Layer.ShowRoute(nil, false)
        end
    end
    local function importRoute()
        FDJ.RouteList.ImportDialog(selectRoute)
    end
    FDJ.RouteList.OpenPicker(anchor, button, nil, Layer.route, selectRoute, {
        { text = L.NEW_ROUTE_DOTS, color = C.accent, onClick = newRoute },
        { text = L.IMPORT_DOTS, color = C.accent, onClick = importRoute },
        { text = L.ROUTES_MANAGE, color = C.accent, onClick = function() FDJ.OpenWorldRoutes() end },
    })
end

function InstanceMap.BuildRouteBar(scroll)
    local Layer = FDJ.WorldLayer
    rbar = FDJ.NewFrame("Frame", "FojjiCoreWorldRouteBar", WorldMapFrame)
    rbar:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
    rbar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, 0)
    rbar:SetHeight(40)
    rbar:SetFrameLevel(9950)
    rbar:EnableMouse(true)
    Kit.Fill(rbar, C.header, 0.96)
    Kit.Line(rbar, "BOTTOM", C.borderDim)

    local pickBtn = Kit.Button(rbar, L.NO_ROUTE, 180, 28)
    pickBtn:SetPoint("LEFT", 46, 0)
    pickBtn.label:ClearAllPoints()
    pickBtn.label:SetPoint("LEFT", 22, 0)
    pickBtn.label:SetPoint("RIGHT", -22, 0)
    pickBtn.label:SetJustifyH("LEFT")
    pickBtn.swatch = pickBtn:CreateTexture(nil, "ARTWORK")
    pickBtn.swatch:SetSize(8, 8)
    pickBtn.swatch:SetPoint("LEFT", 8, 0)
    local caret = Kit.Glyph(pickBtn, "fc:icon-chevron-down", 12, C.muted)
    caret:SetPoint("RIGHT", -8, 0)
    pickBtn:SetScript("OnClick", routePicker)
    pickBtn.tip = L.ROUTE_PICK_TIP
    rbar.pick = pickBtn

    rbar.tools = {}
    local prev = pickBtn
    for _, def in ipairs(BAR_TOOLS) do
        local key = def[1]
        local b = Kit.IconButton(rbar, def[2], 28, L[def[3]], function(self)
            if key == "mark" then
                local items = {}
                for _, m in ipairs(Routes.Stamps) do
                    items[#items + 1] = {
                        text = Routes.MarkIcon(m, 14) .. "  " .. (L["MARK_" .. m.key:upper()] or m.key),
                        checked = Layer.markKind == m.key,
                        onClick = function()
                            Layer.markKind = m.key
                            useTool("mark")
                        end,
                    }
                end
                Kit.Menu(self, items, 170)
                return
            end
            useTool(key)
        end)
        b:SetPoint("LEFT", prev, "RIGHT", prev == pickBtn and 10 or 3, 0)
        rbar.tools[key] = b
        prev = b
    end
    rbar.width = Kit.IconButton(rbar, "ui-dot", 28, L.BRUSH_SIZE, function()
        Layer.brush = Layer.brush % #Routes.Widths + 1
        InstanceMap.SyncRouteBar()
    end)
    rbar.width:SetPoint("LEFT", prev, "RIGHT", 10, 0)
    rbar.ink = FDJ.NewFrame("Button", nil, rbar)
    rbar.ink:SetSize(28, 28)
    rbar.ink:SetPoint("LEFT", rbar.width, "RIGHT", 3, 0)
    Kit.Fill(rbar.ink, C.raised)
    Kit.Edge(rbar.ink, C.edge)
    rbar.ink.swatch = rbar.ink:CreateTexture(nil, "ARTWORK")
    rbar.ink.swatch:SetPoint("TOPLEFT", 6, -6)
    rbar.ink.swatch:SetPoint("BOTTOMRIGHT", -6, 6)
    rbar.ink:SetScript("OnEnter", function(self) Kit.Tip(self, L.INK_COLOR, L.INK_COLOR_TIP) end)
    rbar.ink:SetScript("OnLeave", Kit.HideTip)
    rbar.ink:SetScript("OnClick", function(self)
        local items = { { text = L.INK_ROUTE, checked = Layer.brushColor == nil, onClick = function()
            Layer.brushColor = nil
            InstanceMap.SyncRouteBar()
        end } }
        for i, c in ipairs(FDJ.RouteColors) do
            items[#items + 1] = { text = FDJ.Paint(c, L.INK_N:format(i)), checked = Layer.brushColor == i, onClick = function()
                Layer.brushColor = i
                InstanceMap.SyncRouteBar()
            end }
        end
        Kit.Menu(self, items, 150)
    end)
    rbar.undo = Kit.IconButton(rbar, "ui-undo", 28, L.UNDO_TIP, function() Routes.Undo(Layer.route) end)
    rbar.undo:SetPoint("LEFT", rbar.ink, "RIGHT", 10, 0)

    rbar.close = Kit.Button(rbar, L.DONE, 70, 28, function()
        if Pins.placing then Pins.StopPlacing() return end
        InstanceMap.RouteMode(false)
    end)
    rbar.close:SetPoint("RIGHT", -10, 0)
    rbar.share = Kit.IconButton(rbar, "ui-party", 28, L.SHARE_ROUTE_TIP, function() if Layer.route then Routes.Share(Layer.route) end end)
    rbar.share:SetPoint("RIGHT", rbar.close, "LEFT", -8, 0)
    rbar.export = Kit.IconButton(rbar, "fc:icon-export", 28, L.EXPORT_TIP, function() if Layer.route then FDJ.RouteList.Export(Layer.route) end end)
    rbar.export:SetPoint("RIGHT", rbar.share, "LEFT", -3, 0)

    rbar.note = Kit.Text(rbar, "small", C.text)
    rbar.note:SetPoint("LEFT", 46, 0)
    rbar.note:SetPoint("RIGHT", rbar.close, "LEFT", -10, 0)
    rbar.note:SetWordWrap(false)
    rbar:Hide()

    hintStrip = FDJ.NewFrame("Frame", nil, WorldMapFrame)
    hintStrip:SetPoint("BOTTOMLEFT", scroll, "BOTTOMLEFT", 8, 8)
    hintStrip:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", -8, 8)
    hintStrip:SetHeight(22)
    hintStrip:SetFrameLevel(9950)
    Kit.Fill(hintStrip, C.shadow, 0.65)
    hintStrip.text = Kit.Text(hintStrip, "tiny", C.text, "CENTER")
    hintStrip.text:SetPoint("LEFT", 8, 0)
    hintStrip.text:SetPoint("RIGHT", -8, 0)
    hintStrip:Hide()

    for _, event in ipairs({ "FDJ_WORLD_REFRESH", "FDJ_ROUTES", "FDJ_PLACING" }) do
        FDJ:On(event, function() InstanceMap.SyncRouteBar() end)
    end
    FDJ.WatchFrame(WorldMapFrame, nil, function()
        if routeMode then
            routeMode = false
            Layer.StopEditing()
        end
    end)
end

function InstanceMap.SyncRouteBar()
    if not rbar then return end
    local Layer = FDJ.WorldLayer
    local dungeonOpen = frame and frame:IsShown()
    local placing = Pins.placing
    local show = not dungeonOpen and (routeMode or placing ~= nil)
    rbar:SetShown(show and true or false)
    if not show then
        hintStrip:Hide()
        return
    end
    local route = Layer.route
    local tool = layerTool()
    local building = not placing
    rbar.pick:SetShown(building)
    for key, b in pairs(rbar.tools) do
        b:SetShown(building)
        b:SetActive(tool == key)
    end
    rbar.width:SetShown(building)
    rbar.ink:SetShown(building)
    rbar.undo:SetShown(building)
    rbar.share:SetShown(building)
    rbar.export:SetShown(building)
    rbar.note:SetShown(not building)
    if placing then
        rbar.note:SetText(L.PLACING_BAR:format(FDJ.Q(FDJ.Quests.Title(placing))))
        rbar.close:SetLabel(L.CANCEL)
        hintStrip:Hide()
        return
    end
    rbar.close:SetLabel(L.DONE)
    rbar.pick:SetLabel(route and route.name or L.NO_ROUTE)
    rbar.pick.label:SetTextColor(RGB(route and C.text or C.muted))
    rbar.pick.swatch:SetColorTexture(RGB(route and Routes.Color(route) or C.dim))
    rbar.undo:SetEnabled(Routes.CanUndo(route))
    rbar.share:SetEnabled(route ~= nil)
    rbar.export:SetEnabled(route ~= nil)
    local size = 8 + (Layer.brush - 1) * 4
    rbar.width.glyph:ClearAllPoints()
    rbar.width.glyph:SetPoint("CENTER")
    rbar.width.glyph:SetSize(size, size)
    rbar.ink.swatch:SetColorTexture(RGB(Layer.brushColor and FDJ.RouteColors[Layer.brushColor] or (route and Routes.Color(route)) or C.accent))
    local hint
    if tool ~= "view" then
        hint = L["WORLD_" .. tool:upper()]
        if not Layer.Editable(Layer.MapID()) then hint = FDJ.Paint("warn", L.ZOOM_TO_ZONE) end
    elseif not route then
        hint = L.ROUTE_MODE_HINT
    end
    hintStrip.text:SetText(hint or "")
    hintStrip:SetShown(hint ~= nil)
end

function InstanceMap.RouteMode(on)
    if not frame then build() end
    routeMode = on and true or false
    if not routeMode then FDJ.WorldLayer.StopEditing() end
    InstanceMap.Update()
end

function InstanceMap.InRouteMode()
    return routeMode
end

function InstanceMap.ShowDungeon(d)
    if not d then return end
    chosen = d
    hidden = false
    openMap = WorldMapFrame:GetMapID()
    openedAt = GetTime()
    if FDJ.Dock and FDJ.Dock.SetDungeon then
        FDJ.Dock.SetDungeon(d, true)
        if FDJ:Option("dock") and FDJ.Dock.Open then FDJ.Dock.Open() end
    end
    InstanceMap.Update()
end

function InstanceMap.Update()
    if FDJ.off then
        if frame then
            frame:Hide()
            toggle:Hide()
            chooser:Hide()
            routesBtn:Hide()
            if rbar then rbar:Hide() end
            if hintStrip then hintStrip:Hide() end
            InstanceMap.Cover(false)
        end
        return
    end
    if not WorldMapFrame or not WorldMapFrame.ScrollContainer then return end
    if not frame then build() end
    placeButtons()
    local here = FDJ:Option("instanceMap") and FDJ.CurrentMapInstance() or nil
    local d = chosen or here
    if not d then
        frame:Hide()
        toggle:SetShown(not routeMode and FDJ:Option("mapButton") ~= false)
        chooser:SetShown(not routeMode and FDJ:Option("mapButton") ~= false)
        routesBtn:SetShown(not routeMode and FDJ:Option("routesButton") ~= false)
        InstanceMap.SyncRouteBar()
        InstanceMap.Cover(false)
        if FDJ.WorldLayer and FDJ.WorldLayer.Refresh then FDJ.WorldLayer.Refresh() end
        dungeon = nil
        return
    end
    if dungeon ~= d then
        K.DropTip(cover.titleBtn)
        dungeon = d
        hidden = false
        chart:SetRoute(nil)
        chart:SetDungeon(d, guessFloor(d))
        local list = Routes.ForChart(d)
        if #list > 0 then chart:SetRoute(list[1]) end
    end
    title:SetText(FDJ.DungeonTitle(d))
    if cover.titleBtn then cover.titleBtn:SetWidth(title:GetStringWidth() + 30) end
    frame:SetShown(not hidden)
    if not hidden and routeMode then
        routeMode = false
        FDJ.WorldLayer.StopEditing()
    end
    toggle:SetShown(hidden and not routeMode and FDJ:Option("mapButton") ~= false)
    chooser:SetShown(hidden and not routeMode and FDJ:Option("mapButton") ~= false)
    routesBtn:SetShown(hidden and not routeMode and FDJ:Option("routesButton") ~= false)
    InstanceMap.SyncRouteBar()
    if FDJ.WorldLayer and FDJ.WorldLayer.Refresh then FDJ.WorldLayer.Refresh() end
    InstanceMap.Cover(not hidden)
    if not hidden then
        chart:Draw()
        syncTools()
    end
end

function InstanceMap.ShowWorld()
    if WorldMapFrame and WorldMapFrame:IsShown() then
        if frame and frame:IsShown() then
            hidden = true
            InstanceMap.Update()
        end
    else
        worldOnce = true
    end
end

local function raiseCover()
    local top = cover:GetFrameLevel()
    local function consider(f)
        if f and f.GetFrameLevel and f ~= cover and f ~= frame and f ~= toggle then
            local lv = f:GetFrameLevel()
            if lv >= top then top = lv + 1 end
        end
    end
    for _, f in ipairs(WorldMapFrame.overlayFrames or {}) do consider(f) end
    for _, f in ipairs({ WorldMapFrame:GetChildren() }) do
        local name = f.GetName and f:GetName()
        if not (name and name:find("^FojjiCore")) and f ~= WorldMapFrame.ScrollContainer and f ~= WorldMapFrame.BorderFrame then consider(f) end
    end
    if top > cover:GetFrameLevel() then cover:SetFrameLevel(math.min(top + 5, 9000)) end
end

function InstanceMap.Cover(on)
    if not cover then return end
    if on then raiseCover() end
    cover:SetShown(on)
    local nav = WorldMapFrame.NavBar
    if nav then nav:SetAlpha(on and 0 or 1) end
end

function InstanceMap.Init()
    if not WorldMapFrame then return end
    FDJ.WatchFrame(WorldMapFrame, function()
        hidden = worldOnce
        worldOnce = false
        local here = FDJ:Option("instanceMap") and FDJ.CurrentMapInstance() or nil
        if here then
            chosen = nil
        elseif chosen then
            hidden = true
        end
        openMap = WorldMapFrame:GetMapID()
        openedAt = GetTime()
        InstanceMap.Update()
    end)
    do
        FDJ.OnMapChanged(function()
            if not frame or not frame:IsShown() or not dungeon then return end
            local mapID = WorldMapFrame:GetMapID()
            if GetTime() - openedAt < 0.6 then
                openMap = mapID
                return
            end
            if openMap and mapID ~= openMap then
                hidden = true
                InstanceMap.Update()
            end
        end)
    end
    local function refresh()
        if WorldMapFrame:IsShown() then InstanceMap.Update() end
    end
    FDJ:On("FDJ_ENTERED", refresh)
    FDJ:On("ZONE_CHANGED_NEW_AREA", refresh)
    FDJ:On("FDJ_OPTION", function(key) if key == "instanceMap" or key == "mapButton" or key == "routesButton" then refresh() end end)
end
