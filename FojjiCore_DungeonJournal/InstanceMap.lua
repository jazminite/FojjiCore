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

-- The dungeon picker: every dungeon at once in two columns, so nothing scrolls.
-- everything here takes the theme's accent colour, read when it's painted
local function tint() return C.accent[1], C.accent[2], C.accent[3] end
local SIDE_RGB = { Alliance = { 0.25, 0.55, 1 }, Horde = { 0.9, 0.22, 0.19 } }
local PICK_ROW, PICK_COL, PICK_PAD, PICK_HEAD = 23, 218, 7, 36
local picker

local art = K.CONTROLS
local sizes = { map = 24, world = 20, route = 18, down = 14 }

local function mapIcon(parent, key)
    local t = parent:CreateTexture(nil, "ARTWORK")
    K.SnapTexture(t)
    t:SetTexture(art .. key .. ".tga", nil, nil, "TRILINEAR")
    t:SetSize(sizes[key], sizes[key])
    return t
end

InstanceMap.Icon = mapIcon

local function mapHalf(parent, key, text, onClick, tip, detail)
    local b = FDJ.NewFrame("Button", nil, parent)
    b.mapGlyph = key
    b:SetHeight(32)
    b.wash = b:CreateTexture(nil, "BACKGROUND", nil, 2)
    b.wash:SetPoint("TOPLEFT", 3, -2)
    b.wash:SetPoint("BOTTOMRIGHT", -3, 2)
    b.glyph = mapIcon(b, key)
    if text then
        b.glyph:SetPoint("LEFT", 8, 0)
        b.label = Kit.Text(b, "small", C.text)
        b.label:SetPoint("LEFT", b.glyph, "RIGHT", 6, 0)
        b.label:SetText(text)
    else
        b.glyph:SetPoint("CENTER")
        b:SetWidth(key == "down" and 30 or 36)
    end
    function b:Measure()
        if self.label then self:SetWidth(math.ceil(self.label:GetUnboundedStringWidth()) + sizes[key] + 25) end
    end
    function b:Paint()
        local active = self.over or self.pressed or self.expanded
        self.wash:SetColorTexture(RGB(C.accent, self.pressed and 0.36 or self.expanded and 0.22 or self.over and 0.13 or 0))
        if key == "down" then
            self.glyph:SetTexCoord(0, 1, self.expanded and 1 or 0, self.expanded and 0 or 1)
            self.glyph:SetVertexColor(RGB(active and C.accent or C.text))
        else
            self.glyph:SetVertexColor(RGB(self.pressed and C.white or C.accent))
        end
        if self.label then self.label:SetTone(active and C.white or C.text) end
        if self.groupPlate then self.groupPlate:Tint() end
    end
    b:SetScript("OnEnter", function(self)
        self.over = true
        self:Paint()
        if tip and not self.expanded then Kit.Tip(self, tip, detail, "ANCHOR_BOTTOM") end
    end)
    b:SetScript("OnLeave", function(self)
        self.over, self.pressed = false, false
        self:Paint()
        Kit.HideTip()
    end)
    b:SetScript("OnMouseDown", function(self, btn)
        if btn == "LeftButton" then self.pressed = true self:Paint() end
    end)
    b:SetScript("OnMouseUp", function(self) self.pressed = false self:Paint() end)
    b:SetScript("OnHide", function(self) self.over, self.pressed = false, false end)
    b:SetScript("OnShow", function(self) self:Measure() self:Paint() end)
    b:SetScript("OnClick", function(self) Kit.HideTip() onClick(self) end)
    b:Measure()
    b:Paint()
    return b
end

-- Both halves own their hit area. The shared outline follows the whole control.
local function mapPlate(left, right, level)
    local p = FDJ.NewFrame("Frame", nil, left)
    p:SetPoint("TOPLEFT", left, "TOPLEFT")
    p:SetPoint("BOTTOMRIGHT", right or left, "BOTTOMRIGHT")
    p:SetFrameLevel(level)
    p.fill, p.rim = K.ControlPlate(p)
    left.groupPlate = p
    if right then
        right.groupPlate = p
        p.cut = p:CreateTexture(nil, "ARTWORK")
        K.PixelLine(p.cut, true)
        p.cut:SetPoint("TOPRIGHT", right, "TOPLEFT", 0, -6)
        p.cut:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 6)
    end
    function p:Tint()
        local active = left.over or left.expanded or (right and (right.over or right.expanded))
        local tone = active and C.accent or C.text
        self.fill:SetVertexColor(0.095, 0.093, 0.101, 0.98)
        self.rim:SetVertexColor(RGB(tone, active and 0.86 or 0.40))
        if self.cut then self.cut:SetColorTexture(RGB(tone, active and 0.57 or 0.24)) end
    end
    p:Tint()
    Kit.OnRepaint(function()
        if not left:IsVisible() then return end
        left:Measure()
        left:Paint()
        if right then right:Measure() right:Paint() end
    end)
    return p
end

local function pickerState(owner, open)
    if owner and owner == toggle then
        chooser.expanded = open
        chooser:Paint()
    elseif owner and owner.SetPickerOpen then
        owner:SetPickerOpen(open)
    end
end

local function pickerRow(i)
    local row = picker.rows[i]
    if row then return row end
    row = FDJ.NewFrame("Button", nil, picker.box)
    row.marker = row:CreateTexture(nil, "ARTWORK")
    row.marker:SetPoint("TOPLEFT", 2, -3)
    row.marker:SetPoint("BOTTOMLEFT", 2, 3)
    row.marker:SetWidth(2)
    row.wash = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.wash:SetPoint("TOPLEFT", 2, 0)
    row.wash:SetPoint("BOTTOMRIGHT", -2, 0)
    row.wash:SetColorTexture(1, 1, 1, 1)
    row.dot = row:CreateTexture(nil, "ARTWORK")
    row.dot:SetTexture(FDJ.media .. "ui-dot")
    row.dot:SetSize(6, 6)
    row.name = Kit.Text(row, "small", C.text)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.range = Kit.Text(row, "tiny", C.muted, "RIGHT")
    row.range:SetPoint("RIGHT", -10, 0)
    row.name:SetPoint("RIGHT", row.range, "LEFT", -6, 0)
    local function paint(self, over)
        self.marker:SetShown(self.current and true or false)
        if self.current then self.marker:SetColorTexture(RGB(C.accent)) end
        if not self.d then self.wash:SetVertexColor(1, 1, 1, 0) return end
        if self.current then
            local r, g, b = tint()
            self.wash:SetVertexColor(r, g, b, over and 0.24 or 0.14)
            self.name:SetTextColor(r, g, b)
        else
            self.wash:SetVertexColor(1, 1, 1, over and 0.09 or 0)
            self.name:SetTextColor(RGB(over and C.white or C.text))
        end
    end
    row.Paint = paint
    row:SetScript("OnEnter", function(self) paint(self, true) end)
    row:SetScript("OnLeave", function(self) paint(self, false) end)
    row:SetScript("OnClick", function(self)
        local d, onPick = self.d, picker.onPick
        if not d then return end
        picker.blocker:Hide()
        if onPick then onPick(d) end
    end)
    picker.rows[i] = row
    return row
end

local function dungeonMenu(anchor, current, onPick)
    if picker and picker.blocker:IsShown() and picker.anchor == anchor then picker.blocker:Hide() return end
    if not picker then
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
        box.icon = mapIcon(box, "map")
        box.icon:SetPoint("TOPLEFT", PICK_PAD + 5, -5)
        box.title = Kit.Text(box, "small", C.accent)
        box.title:SetPoint("LEFT", box.icon, "RIGHT", 7, 0)
        box.title:SetText(L.CHOOSE_DUNGEON)
        box.rule = box:CreateTexture(nil, "ARTWORK")
        Addon.UIKit.PixelLine(box.rule)
        box.rule:SetPoint("TOPLEFT", PICK_PAD, -PICK_HEAD + 2)
        box.rule:SetPoint("TOPRIGHT", -PICK_PAD, -PICK_HEAD + 2)
        box.split = box:CreateTexture(nil, "ARTWORK")
        Addon.UIKit.PixelLine(box.split, true)
        picker = { blocker = blocker, box = box, rows = {} }
        blocker:SetScript("OnHide", function()
            pickerState(picker.anchor, false)
            picker.anchor, picker.onPick = nil, nil
        end)
    end
    Kit.HideTip()
    if picker.anchor then pickerState(picker.anchor, false) end
    picker.anchor, picker.onPick = anchor, onPick
    pickerState(anchor, true)
    picker.box.icon:SetVertexColor(RGB(C.accent))
    local here = FDJ.CurrentMapInstance()
    local ar, ag, ab = tint()
    picker.box.title:SetTextColor(ar, ag, ab)
    picker.box.rule:SetColorTexture(ar, ag, ab, 0.3)
    picker.box.split:SetColorTexture(ar, ag, ab, 0.18)
    -- Headings and dungeons in one list. A family's wings stay together under
    -- one heading, where its first wing falls in the level order.
    local list, seen = {}, {}
    for _, d in ipairs(FDJ.Dungeons) do
        if not d.family then
            list[#list + 1] = { d = d }
        elseif not seen[d.family] then
            seen[d.family] = true
            list[#list + 1] = { head = d.family }
            for _, w in ipairs(FDJ.Dungeons) do
                if w.family == d.family then list[#list + 1] = { d = w } end
            end
        end
    end
    local raidHeader
    for _, d in ipairs(FDJ.Raids or {}) do
        if #d.floors > 0 then
            if not raidHeader then
                list[#list + 1] = { head = L.BROWSE_RAIDS }
                raidHeader = true
            end
            list[#list + 1] = { d = d }
        end
    end
    -- cut in two without splitting a family
    local cut = math.ceil(#list / 2)
    while cut < #list and list[cut + 1].d and list[cut + 1].d.family do cut = cut + 1 end
    local tall = math.max(cut, #list - cut)
    local box = picker.box
    local colWidth = PICK_COL
    local rowHeight = math.min(PICK_ROW, math.max(17, math.floor((UIParent:GetHeight() - PICK_HEAD - PICK_PAD - 16) / math.max(1, tall))))
    box.split:ClearAllPoints()
    box.split:SetPoint("TOP", 0, -PICK_HEAD - 2)
    box.split:SetPoint("BOTTOM", 0, PICK_PAD)
    for i, item in ipairs(list) do
        local row = pickerRow(i)
        row:SetSize(PICK_COL, rowHeight)
        local d = item.d
        row.d, row.current = d, d and d == current
        row.name:ClearAllPoints()
        row.name:SetPoint("RIGHT", row.range, "LEFT", -6, 0)
        if d then
            local side = SIDE_RGB[FDJ.DungeonSide(d) or ""]
            local inset = d.family and 30 or 22
            row.name:SetPoint("LEFT", inset, 0)
            row.dot:ClearAllPoints()
            row.dot:SetPoint("CENTER", row, "LEFT", inset - 9, 0)
            row.dot:SetShown(side and true or false)
            if side then row.dot:SetVertexColor(side[1], side[2], side[3]) end
            Kit.SetFont(row.name, "small")
            row.name:SetText(d.name .. (d == here and ("  " .. FDJ.Paint("good", L.MAP_HERE or "here")) or ""))
            local color = d.raid and C.muted or FDJ.ListRangeColor(d, C.muted)
            row.range:SetText(d.raid and L.RAID_PLAYERS:format(d.size) or d.range[1] .. "-" .. d.range[2])
            row.range:SetTextColor(RGB(color))
        else
            row.name:SetPoint("LEFT", 12, -2)
            row.dot:Hide()
            Kit.SetFont(row.name, "tiny")
            row.name:SetText(item.head:upper())
            row.name:SetTextColor(ar * 0.8, ag * 0.8, ab * 0.8)
            row.range:SetText("")
        end
        local inset = d and d.family and 30 or 22
        colWidth = math.max(colWidth, math.ceil(row.name:GetUnboundedStringWidth() + row.range:GetUnboundedStringWidth() + inset + 24))
        row:EnableMouse(d and true or false)
        row:Paint(false)
        row:Show()
    end
    for i = #list + 1, #picker.rows do picker.rows[i]:Hide() end
    colWidth = math.min(colWidth, math.floor((UIParent:GetWidth() - 2 * PICK_PAD - 10) / 2))
    box:SetSize(colWidth * 2 + PICK_PAD * 2 + 1, PICK_HEAD + tall * rowHeight + PICK_PAD)
    for i = 1, #list do
        local row = picker.rows[i]
        local col, line = i > cut and 1 or 0, (i > cut and i - cut or i) - 1
        row:ClearAllPoints()
        row:SetWidth(colWidth)
        row:SetPoint("TOPLEFT", PICK_PAD + col * (colWidth + 1), -PICK_HEAD - line * rowHeight)
    end
    box:ClearAllPoints()
    local ax = anchor:GetCenter()
    if ax and ax * anchor:GetEffectiveScale() > UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2 then
        box:SetPoint("TOPRIGHT", anchor == toggle and chooser or anchor, "BOTTOMRIGHT", 0, -4)
    else
        box:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
    end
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
    local icon = cover:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 10, 0)
    Kit.Logo(icon)
    local titleBtn = FDJ.NewFrame("Button", nil, cover)
    titleBtn:SetPoint("LEFT", icon, "RIGHT", 4, 0)
    titleBtn:SetHeight(26)
    titleBtn.hl = Kit.Fill(titleBtn, C.white, 0, "BACKGROUND")
    title = Kit.Text(titleBtn, "large", C.white)
    title:SetPoint("LEFT", 4, 0)
    local caret = mapIcon(titleBtn, "down")
    function titleBtn:SetPickerOpen(open)
        self.expanded = open
        caret:SetTexCoord(0, 1, open and 1 or 0, open and 0 or 1)
        caret:SetVertexColor(RGB(open and C.accent or C.muted))
    end
    titleBtn:SetPickerOpen(false)
    caret:SetPoint("LEFT", title, "RIGHT", 6, -1)
    titleBtn:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0.05)
        caret:SetVertexColor(RGB(C.accent))
        Kit.Tip(self, L.CHOOSE_DUNGEON, nil, "ANCHOR_BOTTOM")
    end)
    titleBtn:SetScript("OnLeave", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0)
        caret:SetVertexColor(RGB(self.expanded and C.accent or C.muted))
        Kit.HideTip()
    end)
    titleBtn:SetScript("OnClick", function(self)
        dungeonMenu(self, dungeon, function(d) InstanceMap.ShowDungeon(d) end)
    end)
    cover.titleBtn = titleBtn
    cover:Hide()

    local hide = Kit.Button(bar, L.GAME_MAP, nil, 26, function()
        hidden = true
        InstanceMap.Update()
    end, nil, "fc:icon-chevron-down")
    hide:SetPoint("RIGHT", -10, 0)
    hide.tip = L.GAME_MAP_TIP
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
        if button == "RightButton" and chart.route then
            FDJ.RouteList.Rename(chart.route)
            return
        end
        local items = { { text = L.ROUTES, title = true }, { text = L.NO_ROUTE, checked = chart.route == nil, onClick = function()
            chart:SetRoute(nil)
            syncTools()
        end } }
        for _, route in ipairs(Routes.ForChart(dungeon)) do
            items[#items + 1] = { text = route.name, checked = chart.route == route, color = Routes.Color(route), onClick = function()
                chart:SetRoute(route)
                syncTools()
            end }
        end
        if chart.route then
            items[#items + 1] = { text = L.RENAME_DOTS, color = C.accent, onClick = function() FDJ.RouteList.Rename(chart.route) end }
        end
        items[#items + 1] = { text = L.NEW_ROUTE_DOTS, color = C.accent, onClick = function()
            Kit.Prompt(L.NAME_ROUTE, FDJ.RouteTitle(L.ROUTE_DEFAULT, FDJ.DungeonTitle(dungeon)), function(text)
                local route = Routes.Create("chart", dungeon.key, text ~= "" and text or nil)
                chart:SetRoute(route)
                chart:SetTool("draw")
                syncTools()
            end)
        end }
        Kit.Menu(pick, items, 220)
    end)
    pick.tip = L.ROUTE_PICK_TIP

    local holder = FDJ.NewFrame("Frame", nil, frame)
    frame.holder = holder
    holder:SetPoint("TOPLEFT", 10, -10)
    holder:SetPoint("BOTTOMRIGHT", -10, 10)
    chart = FDJ.Chart.New(holder, 800)
    chart.brush = FDJ.opt.brush or 2
    chart.view:SetPoint("CENTER")
    chart.onTool = syncTools
    chart.onBossClick = function(boss) FDJ.Journal.Open(boss.dungeon, "overview", boss) end
    holder:SetScript("OnSizeChanged", function(_, w, h) chart:Resize(w, h) end)

    local float = FDJ.NewFrame("Frame", nil, frame)
    float:SetSize(260, 32)
    float:SetFrameLevel(frame:GetFrameLevel() + 30)
    local function toWorld()
        hidden = true
        InstanceMap.Update()
    end
    chart.onRightClick = toWorld
    local worldBtn = mapHalf(float, "world", L.GAME_MAP, toWorld, L.GAME_MAP, L.GAME_MAP_TIP)
    worldBtn:SetPoint("RIGHT", 0, 0)
    local editBtn = mapHalf(float, "route", nil, function()
        Kit.HideTip()
        chartMode = true
        syncTools()
    end, L.ROUTES, L.DUNGEON_ROUTES_TIP)
    editBtn:SetPoint("RIGHT", worldBtn, "LEFT", 0, 0)
    editBtn:SetFrameLevel(float:GetFrameLevel() + 1)
    worldBtn:SetFrameLevel(float:GetFrameLevel() + 1)
    mapPlate(editBtn, worldBtn, float:GetFrameLevel())
    frame.float = float

    local function targetDungeon()
        return FDJ.CurrentMapInstance() or chosen or (FDJ.Dock and FDJ.Dock.Dungeon and FDJ.Dock.Dungeon())
    end
    chooser = mapHalf(WorldMapFrame, "down", nil, function()
        dungeonMenu(toggle, targetDungeon(), function(d) InstanceMap.ShowDungeon(d) end)
    end, L.CHOOSE_DUNGEON)
    chooser:SetFrameLevel(9950)
    chooser:Hide()
    toggle = mapHalf(WorldMapFrame, "map", L.DUNGEON_MAP, function(self)
        local d = targetDungeon()
        if d then
            InstanceMap.ShowDungeon(d)
        else
            dungeonMenu(self, nil, function(pickd) InstanceMap.ShowDungeon(pickd) end)
        end
    end, L.DUNGEON_MAP, L.DUNGEON_MAP_TIP)
    toggle:SetFrameLevel(9950)
    toggle:SetPoint("RIGHT", chooser, "LEFT", 0, 0)
    mapPlate(toggle, chooser, 9949)
    toggle:Hide()
    routesBtn = mapHalf(WorldMapFrame, "route", L.ROUTES, function()
        InstanceMap.RouteMode(true)
    end, L.ROUTES, L.ROUTES_WORLD_BTN_TIP)
    routesBtn:SetFrameLevel(9950)
    mapPlate(routesBtn, nil, 9949)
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

local function routePicker(anchor)
    local Layer = FDJ.WorldLayer
    local shown = Layer.route
    local items = { { text = L.ROUTES_WORLD, title = true } }
    items[#items + 1] = { text = L.NO_ROUTE, checked = shown == nil, onClick = function() Layer.ShowRoute(nil) end }
    for _, route in ipairs(Routes.World()) do
        items[#items + 1] = {
            text = route.name, tag = Routes.Where(route),
            checked = shown == route,
            color = Routes.Color(route),
            onClick = function() Layer.ShowRoute(route, false) end,
        }
    end
    items[#items + 1] = { text = L.NEW_ROUTE_DOTS, color = C.accent, onClick = function()
        local mapID = Layer.MapID()
        Kit.Prompt(L.NAME_ROUTE, FDJ.RouteTitle(L.WORLD_ROUTE_DEFAULT, FDJ.MapName(mapID)), function(text)
            local route = Routes.Create("world", nil, text ~= "" and text or nil)
            Layer.ShowRoute(route, true)
            Layer.SetTool("draw")
        end)
    end }
    if shown then
        items[#items + 1] = { text = L.RENAME_DOTS, color = C.accent, onClick = function() FDJ.RouteList.Rename(shown) end }
    end
    items[#items + 1] = { text = L.IMPORT_DOTS, color = C.accent, onClick = function()
        FDJ.RouteList.ImportDialog(function(route)
            if route.scope == "world" then Layer.ShowRoute(route, false) end
        end)
    end }
    items[#items + 1] = { text = L.ROUTES_MANAGE, color = C.accent, onClick = function() FDJ.OpenWorldRoutes() end }
    Kit.Menu(anchor, items, 240)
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
    pickBtn:SetScript("OnClick", function(self) routePicker(self) end)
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
    if not hidden and routeMode then routeMode = false end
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
