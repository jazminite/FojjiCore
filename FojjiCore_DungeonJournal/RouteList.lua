local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Routes = FDJ.Routes

local RouteList = {}
RouteList.__index = RouteList
FDJ.RouteList = RouteList

function RouteList.Export(route)
    local text = Routes.Encode(route)
    if not text then FDJ.Print(L.EXPORT_LARGE) return end
    Kit.TextWindow(L.EXPORT_TITLE:format(route.name), text, nil, L.EXPORT_HINT)
end

function RouteList.ImportDialog(onDone)
    Kit.TextWindow(L.IMPORT_TITLE, "", function(text)
        local route, err = Routes.Import(text)
        if not route then
            FDJ.Print(Routes.ErrorText(err))
            return false
        end
        FDJ.Print(L.IMPORTED:format(FDJ.Hi(route.name)))
        if onDone then onDone(route) end
        return true
    end, L.IMPORT_HINT)
end

function RouteList.Rename(route)
    if not route then return end
    Kit.Prompt(L.RENAME_ROUTE, route.name, function(text) Routes.Rename(route, text) end)
end

function RouteList.Menu(anchor, route, onOpen)
    local items = {
        { text = route.name, title = true },
        { text = L.VIEW, onClick = function() onOpen(route, false) end },
        { text = L.EDIT, onClick = function() onOpen(route, true) end },
        { text = L.RENAME, onClick = function() RouteList.Rename(route) end },
        { text = L.RECOLOR, onClick = function() Routes.CycleColor(route) end },
        { text = L.REVERSE, onClick = function() Routes.Reverse(route) end },
        { text = L.EXPORT, onClick = function() RouteList.Export(route) end },
        { text = L.SHARE_PARTY, onClick = function() Routes.Share(route) end },
        { text = L.DELETE, color = C.bad, onClick = function()
            Kit.Confirm(L.DELETE_ROUTE:format(route.name), function() Routes.Delete(route) end)
        end },
    }
    if route.scope ~= "chart" and #route.points > 0 then
        table.insert(items, #items, { text = L.FOLLOW_ROUTE, onClick = function() Routes.Follow(route, 1) end })
    end
    Kit.Menu(anchor, items)
end

function RouteList.New(parent, compact, scopes)
    local self = setmetatable({}, RouteList)
    self.compact = compact
    self.scopes = scopes or { "chart", "world" }
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(30)
    self.bar = bar
    self.single = #self.scopes == 1
    if self.single then
        bar:SetHeight(1)
    else
        local import = Kit.Button(bar, L.IMPORT, nil, 26, function()
            RouteList.ImportDialog(function(route) if self.onOpen then self.onOpen(route, false) end end)
        end)
        import:SetPoint("RIGHT")
        import.tip = L.IMPORT_TIP
    end

    local scroll = Kit.Scroller(frame)
    scroll:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, self.single and 0 or -6)
    scroll:SetPoint("BOTTOMRIGHT")
    self.scroll = scroll
    -- rows wrap to the width, so a new width lays them out again
    scroll:HookScript("OnSizeChanged", function()
        if frame:IsVisible() then FDJ.Debounce("routelist-size" .. tostring(self), 0.05, function() self:Refresh() end) end
    end)
    self.rows = Kit.Pool(function() return self:MakeRow() end)
    self.sections = {}
    for _, scope in ipairs(self.scopes) do
        self.sections[scope] = self:MakeSection(scope)
    end

    FDJ:On("FDJ_ROUTES", function()
        if frame:IsVisible() then self:Refresh() end
    end)
    FDJ:On("FDJ_WAYPOINTS", function()
        if frame:IsVisible() then self:Refresh() end
    end)
    frame:SetScript("OnShow", function() self:Refresh() end)
    return self
end

function RouteList:SetSource(fn)
    self.source = fn
    self:Refresh()
end

function RouteList:MakeSection(scope)
    local head = CreateFrame("Frame", nil, self.scroll.content)
    head:SetHeight(36)
    local isChart = scope == "chart"
    head.title = Kit.Text(head, "tiny", C.accent)
    head.title:SetPoint("LEFT", 4, 2)
    head.title:SetText((isChart and L.ROUTES_DUNGEON or L.ROUTES_WORLD):upper())
    head.add = Kit.Button(head, isChart and L.NEW_DUNGEON_ROUTE or L.NEW_WORLD_ROUTE, nil, 24, function()
        if self.onCreate then self.onCreate(scope) end
    end, self.single and "primary" or nil, isChart and "ui-layers" or "ui-waypoint")
    head.add:SetPoint("RIGHT", 0, 2)
    head.add.tip = isChart and L.NEW_DUNGEON_TIP or L.NEW_WORLD_TIP
    if self.single then
        head.import = Kit.Button(head, L.IMPORT, nil, 24, function()
            RouteList.ImportDialog(function(route) if self.onOpen then self.onOpen(route, false) end end)
        end)
        head.import:SetPoint("RIGHT", head.add, "LEFT", -6, 0)
        head.import.tip = L.IMPORT_TIP
    end
    head.rule = head:CreateTexture(nil, "ARTWORK")
    head.rule:SetPoint("BOTTOMLEFT", 0, 0)
    head.rule:SetPoint("BOTTOMRIGHT", 0, 0)
    Addon.UIKit.PixelLine(head.rule)
    head.rule:SetColorTexture(RGB(C.borderDim))
    head.none = Kit.Text(head, "small", C.muted)
    head.none:SetText(isChart and L.ROUTES_DUNGEON_NONE or L.ROUTES_WORLD_NONE)
    return head
end

local ROW_H = 88

function RouteList:MakeRow()
    local row = Kit.Row(self.scroll.content, ROW_H)
    row.swatch = CreateFrame("Button", nil, row)
    row.swatch:SetWidth(4)
    row.swatch:SetPoint("TOPLEFT", 8, -9)
    row.swatch:SetPoint("BOTTOMLEFT", 8, 9)
    row.swatch.tex = Kit.Fill(row.swatch, C.accent, 1, "ARTWORK")
    row.swatch:SetScript("OnClick", function() Routes.CycleColor(row.route) end)
    row.swatch:SetScript("OnEnter", function(b) Kit.Tip(b, L.RECOLOR) end)
    row.swatch:SetScript("OnLeave", Kit.HideTip)
    row.name = Kit.Text(row, "normal", C.white)
    row.name:SetPoint("TOPLEFT", 24, -9)
    row.name:SetPoint("RIGHT", -8, 0)
    -- a long name or line of details wraps and the row grows; nothing is cut off
    row.name:SetWordWrap(true)
    row.name:SetText("Xg")
    row.nameLine = row.name:GetStringHeight() or 14
    row.sub = Kit.Text(row, "small", C.muted)
    row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -7)

    local function icon(path, tip, fn)
        local b = Kit.IconButton(row, path, 28, tip, function() fn(row.route) end)
        return b
    end
    row.sub:SetPoint("RIGHT", -8, 0)
    row.sub:SetWordWrap(true)
    row.sub:SetText("Xg")
    row.subLine = row.sub:GetStringHeight() or 13
    row.bRename = icon("ri-text", L.RENAME, RouteList.Rename)
    row.bRename:SetPoint("BOTTOMLEFT", 18, 6)
    row.bEdit = icon("ri-edit", L.EDIT, function(r) if self.onOpen then self.onOpen(r, true) end end)
    row.bEdit:SetPoint("LEFT", row.bRename, "RIGHT", 4, 0)
    row.bExport = icon("ri-export", L.EXPORT, RouteList.Export)
    row.bExport:SetPoint("LEFT", row.bEdit, "RIGHT", 4, 0)
    row.bShare = icon("ri-party", L.SHARE_PARTY, function(r) Routes.Share(r) end)
    row.bShare:SetPoint("LEFT", row.bExport, "RIGHT", 4, 0)
    row.bFollow = icon("ri-follow", L.FOLLOW_ROUTE_TIP, function(r)
        local current = Routes.Following()
        if current == r then Routes.Unfollow() else Routes.Follow(r, 1) end
    end)
    row.bFollow:SetPoint("LEFT", row.bShare, "RIGHT", 4, 0)
    row:SetScript("OnDoubleClick", function() RouteList.Rename(row.route) end)

    row:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            RouteList.Menu(row, row.route, self.onOpen)
        elseif self.onOpen then
            self.onOpen(row.route, false)
        end
    end)
    return row
end

function FDJ.OpenWorldRoutes()
    if FojjiCore and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("worldroutes") end
end

function FDJ.NewWorldRoute(mapID)
    if not mapID and WorldMapFrame and WorldMapFrame:IsShown() then mapID = WorldMapFrame:GetMapID() end
    mapID = mapID or (C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
    Kit.Prompt(L.NAME_ROUTE, FDJ.RouteTitle(L.WORLD_ROUTE_DEFAULT, mapID and FDJ.MapName(mapID) or L.WORLD_MAP), function(text)
        local route = Routes.Create("world", nil, text ~= "" and text or nil)
        local core = _G.FojjiCoreOptionsFrame
        if core and core:IsShown() then core:Hide() end
        FDJ.WorldLayer.tool = "draw"
        FDJ.Dock.ShowWorldRoute(route, true, mapID)
        FDJ.Print(L.WORLD_DRAW)
    end)
end

function RouteList:Refresh()
    self.rows:Reset()
    local list = self.source and self.source() or {}
    local groups = { chart = {}, world = {} }
    for _, route in ipairs(list) do
        local g = groups[route.scope == "chart" and "chart" or "world"]
        g[#g + 1] = route
    end
    local y = 0
    for _, scope in ipairs(self.scopes) do
        local head = self.sections[scope]
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -y)
        head:SetPoint("RIGHT", self.scroll.content, "RIGHT")
        head:Show()
        y = y + 40
        local routes = groups[scope]
        head.none:ClearAllPoints()
        head.none:SetShown(#routes == 0)
        if #routes == 0 then
            head.none:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 6, -y - 4)
            y = y + 26
        end
        for _, route in ipairs(routes) do
            local row = self.rows:Get()
            row.route = route
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("RIGHT", self.scroll.content, "RIGHT")
            row.swatch.tex:SetColorTexture(RGB(Routes.Color(route)))
            local picked = self.selected == route
            row.pick = row.pick or Kit.Fill(row, C.accent, 0, "BACKGROUND", 2)
            Kit.Paint(row.pick, C.accent, picked and 0.14 or 0)
            row.name:SetTextColor(RGB(picked and C.accent or C.white))
            row.name:SetText(route.name)
            local bits = { Routes.Where(route), Routes.Summary(route) }
            local yards = Routes.Yards(route)
            if yards and yards > 0 then bits[#bits + 1] = L.YARDS_N:format(math.floor(yards + 0.5)) end
            if route.author and route.author ~= FDJ.PlayerName() then bits[#bits + 1] = L.BY_AUTHOR:format(route.author) end
            -- the details flow onto as many lines as they need, breaking only between them
            local room = (self.scroll.content:GetWidth() or 0) - 24 - 8
            -- not laid out yet: one line for now, the width change lays it out again
            if room < 120 then room = math.huge end
            local ruler = self.ruler
            if not ruler then
                ruler = Kit.Text(self.scroll.content, "small", C.muted)
                ruler:Hide()
                self.ruler = ruler
            end
            local lines, cur, used = {}, {}, 0
            local SEP = "   ·   "
            for _, bit in ipairs(bits) do
                ruler:SetText((#cur > 0 and SEP or "") .. bit)
                local w = ruler:GetStringWidth() or 0
                if #cur > 0 and used + w > room then
                    lines[#lines + 1] = table.concat(cur, FDJ.Paint("dim", SEP))
                    cur, used = {}, 0
                    ruler:SetText(bit)
                    w = ruler:GetStringWidth() or 0
                end
                cur[#cur + 1] = bit
                used = used + w
            end
            if #cur > 0 then lines[#lines + 1] = table.concat(cur, FDJ.Paint("dim", SEP)) end
            row.sub:SetText(table.concat(lines, "\n"))
            row.bFollow:SetShown(route.scope ~= "chart" and #route.points > 0)
            if row.bFollow.SetActive then row.bFollow:SetActive(Routes.Following() == route) end
            local extra = math.max(0, math.ceil((row.name:GetStringHeight() or 0) - row.nameLine))
                + math.ceil((#lines - 1) * (row.subLine + 2))
            row:SetHeight(ROW_H + extra)
            y = y + ROW_H + extra
        end
        y = y + 8
    end
    self.scroll:SetContentHeight(y)
end

local function firstMap(route)
    local first = route and (route.points[1] or route.strokes[1] or route.marks[1])
    if not first then return nil end
    local seen, count = {}, 0
    for _, list in ipairs({ route.points, route.strokes, route.marks }) do
        for _, e in ipairs(list) do
            if not seen[e.m] then seen[e.m] = true count = count + 1 end
        end
    end
    if count <= 1 then return first.m end
    local info = C_Map.GetMapInfo(first.m)
    while info and Enum and Enum.UIMapType and info.mapType > Enum.UIMapType.Continent and info.parentMapID and info.parentMapID > 0 do
        info = C_Map.GetMapInfo(info.parentMapID)
    end
    local continents = {}
    for m in pairs(seen) do
        local i = C_Map.GetMapInfo(m)
        while i and Enum and Enum.UIMapType and i.mapType > Enum.UIMapType.Continent and i.parentMapID and i.parentMapID > 0 do
            i = C_Map.GetMapInfo(i.parentMapID)
        end
        if i then continents[i.mapID] = true end
    end
    local n = 0
    for _ in pairs(continents) do n = n + 1 end
    if n > 1 and info and info.parentMapID and info.parentMapID > 0 then return info.parentMapID end
    return info and info.mapID or first.m
end

function Addon.CreateExplorationSettings(page, UI)
    FDJ.SyncTheme()
    local g = Addon.UIKit.Grid(page, -50, UI)
    local function toggle(key, label, tip)
        g:Toggle(label, function() return FDJ.opt and FDJ.opt[key] end, function(v) FDJ:SetOption(key, v) end, tip)
    end
    g:Section(L.PAGE_PINS)
    toggle("wpArrow", L.PINS_WP)
    toggle("pinArrow", L.PINS_TRACKER)
    toggle("mapClick", "Set a waypoint with Ctrl + right-click")
    g:Column()
    toggle("worldPin", L.PINS_WORLD)
    toggle("worldBeam", L.PINS_BEAM)
    g:Button("Waypoint arrow", L.PINS_PREVIEW_SHORT, function() FDJ.Pins.PreviewArrow() end, 108, nil, "icon-eye")
    g:Section("World map")
    toggle("skyborne", "Leylines and convergences", L.PINS_SKY_TIP)
    toggle("skyOlder", "Include older reports", "Includes locations marked as unreliable on the world map and in Exploration. Your own pins always stay visible.")
    g:Column()
    toggle("bloodHeroes", L.PINS_BLOOD)
    g:Section("Minimap")
    toggle("minimapPin", "Map pin icon")
    toggle("skyMinimap", "Known leylines and convergences", "For Skyborne characters, rings mark possible locations and your saved spots outside combat. The game marks active nodes.")
    g:Column()
    toggle("minimapNodes", "Herb and ore icons")
    local function refresh() g:Refresh() end
    page:HookScript("OnShow", refresh)
    FDJ:On("FDJ_OPTION", function() if page:IsVisible() then refresh() end end)
    refresh()
end

function Addon.CreateWorldRoutesPage(page)
    FDJ.SyncTheme()
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", 0, -54)
    view:SetPoint("BOTTOMRIGHT", 0, 0)

    local side = CreateFrame("Frame", nil, view)
    side:SetPoint("TOPLEFT")
    side:SetPoint("BOTTOMLEFT")
    side:SetWidth(300)
    local list = RouteList.New(side, true, { "world" })
    list.frame:SetPoint("TOPLEFT")
    list.frame:SetPoint("BOTTOMRIGHT", side, "BOTTOMRIGHT", 0, 78)
    local actions = CreateFrame("Frame", nil, side)
    actions:SetPoint("BOTTOMLEFT")
    actions:SetPoint("BOTTOMRIGHT")
    actions:SetHeight(66)
    local label = Kit.Text(actions, "tiny", C.accent)
    label:SetPoint("TOPLEFT", 4, -4)
    local paste = Kit.Button(actions, L.WAY_PASTE_SHORT, 146, 28, function() if FDJ.Way then FDJ.Way.Paste() end end)
    paste:SetPoint("BOTTOMLEFT")
    local clear = Kit.Button(actions, L.WP_CLEAR_SHORT, 146, 28, function() if FDJ.WP then FDJ.WP.Clear() end end)
    clear:SetPoint("BOTTOMRIGHT")
    local function waypoints()
        local count = FDJ.WP and #FDJ.WP.List() or 0
        label:SetText(("WAYPOINTS  ·  %d"):format(count))
        clear:SetEnabled(count > 0)
    end
    FDJ:On("FDJ_WAYPOINTS", function() if view:IsVisible() then waypoints() end end)

    local right = CreateFrame("Frame", nil, view)
    right:SetPoint("TOPLEFT", side, "TOPRIGHT", 14, 0)
    right:SetPoint("BOTTOMRIGHT")

    local bar = CreateFrame("Frame", nil, right)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(30)
    local holder = CreateFrame("Frame", nil, right)
    holder:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -8)
    holder:SetPoint("BOTTOMRIGHT")
    local chart = FDJ.Chart.New(holder, 700)
    chart.view:SetPoint("TOP", holder, "TOP", 0, 0)
    chart.brush = FDJ.opt.brush or 2
    holder:SetScript("OnSizeChanged", function(_, w, h) chart:Resize(w, h) end)

    local zone = Kit.Button(bar, L.WORLD_MAP, 170, 28)
    zone:SetPoint("LEFT")
    zone.label:ClearAllPoints()
    zone.label:SetPoint("LEFT", 10, 0)
    zone.label:SetPoint("RIGHT", -22, 0)
    zone.label:SetJustifyH("LEFT")
    local caret = Kit.Glyph(zone, "fc:icon-chevron-down", 12, C.muted)
    caret:SetPoint("RIGHT", -8, 0)
    zone.tip = L.PICK_ZONE

    local palette
    local tools = {}
    local function sync() end
    local function tool(key, glyph, tip)
        local b = Kit.IconButton(bar, glyph, 28, tip, function()
            if not chart.route then
                FDJ.Print(L.ROUTES_PICK_FIRST)
                return
            end
            if key == "mark" then
                palette = palette or FDJ.MarkPalette(chart, function(kind)
                    chart.markKind = kind
                    chart:SetTool("mark")
                end, view)
                palette:ClearAllPoints()
                palette:SetPoint("TOPLEFT", tools.mark, "BOTTOMLEFT", 0, -4)
                palette:Sync()
                palette:SetShown(not palette:IsShown())
                if chart.tool ~= "mark" then chart:SetTool("mark") end
                return
            end
            if palette then palette:Hide() end
            chart:SetTool(chart.tool == key and "view" or key)
        end)
        tools[key] = b
        return b
    end
    -- looking | making (draw, stops, marks, text) and its colour | fixing (erase, undo)
    tool("view", "ui-cursor", L.TOOL_VIEW):SetPoint("LEFT", zone, "RIGHT", 12, 0)
    tool("draw", "ui-brush", L.TOOL_DRAW):SetPoint("LEFT", tools.view, "RIGHT", 12, 0)
    tool("stops", "ui-route", L.TOOL_STOPS):SetPoint("LEFT", tools.draw, "RIGHT", 3, 0)
    tool("mark", "ui-stamp", L.TOOL_MARK):SetPoint("LEFT", tools.stops, "RIGHT", 3, 0)
    tool("text", "fc:icon-font", L.TOOL_TEXT):SetPoint("LEFT", tools.mark, "RIGHT", 3, 0)
    local ink = CreateFrame("Button", nil, bar)
    ink:SetSize(28, 28)
    ink:SetPoint("LEFT", tools.text, "RIGHT", 3, 0)
    -- flat like the tools beside it: a small colour chip, lit only on hover
    ink.hl = Kit.Fill(ink, C.raised, 0)
    ink.edge = ink:CreateTexture(nil, "ARTWORK", nil, 1)
    ink.edge:SetSize(16, 16)
    ink.edge:SetPoint("CENTER")
    ink.edge:SetColorTexture(0, 0, 0, 0.85)
    ink.swatch = ink:CreateTexture(nil, "ARTWORK", nil, 2)
    ink.swatch:SetSize(14, 14)
    ink.swatch:SetPoint("CENTER")
    ink:SetScript("OnEnter", function(self) Kit.Paint(self.hl, C.raised, 1) Kit.Tip(self, L.INK_COLOR, L.INK_COLOR_TIP) end)
    ink:SetScript("OnLeave", function(self) Kit.Paint(self.hl, C.raised, 0) Kit.HideTip() end)
    tool("erase", "ui-eraser", L.TOOL_ERASE):SetPoint("LEFT", ink, "RIGHT", 12, 0)
    local undo = Kit.IconButton(bar, "ui-undo", 28, L.UNDO_TIP, function() if chart.route then Routes.Undo(chart.route) end end)
    undo:SetPoint("LEFT", tools.erase, "RIGHT", 3, 0)
    ink:SetScript("OnClick", function(self)
        local items = { { text = L.INK_ROUTE, checked = chart.brushColor == nil, onClick = function()
            chart.brushColor, chart.markColor = nil, nil
            sync()
        end } }
        for i, c in ipairs(FDJ.RouteColors) do
            items[#items + 1] = { text = FDJ.Paint(c, L.INK_N:format(i)), checked = chart.brushColor == i, onClick = function()
                chart.brushColor, chart.markColor = i, i
                sync()
            end }
        end
        Kit.Menu(self, items, 150)
    end)
    local onMap = Kit.Button(bar, L.SHOW_ON_MAP, nil, 28, function()
        if not chart.route then return end
        local core = _G.FojjiCoreOptionsFrame
        if core and core:IsShown() then core:Hide() end
        FDJ.Dock.ShowWorldRoute(chart.route, false, chart:ChartID())
    end, nil, "ui-waypoint")
    onMap.tip = L.SHOW_ON_MAP_TIP

    local lastWidth, lastZone, lastRoute, lastButton
    local function layoutTools()
        local active = chart.route ~= nil
        local width = right:GetWidth() or 0
        local buttonWidth = onMap:GetWidth()
        local name = zone.label:GetText()
        if width == lastWidth and name == lastZone and active == lastRoute and buttonWidth == lastButton then return end
        lastWidth, lastZone, lastRoute, lastButton = width, name, active, buttonWidth
        local needed = math.ceil(zone.label.GetUnboundedStringWidth and zone.label:GetUnboundedStringWidth() or zone.label:GetStringWidth() or 0) + 40
        local wrap = active and width < math.max(180, needed) + 286 + onMap:GetWidth()
        bar:SetHeight(wrap and 68 or 32)
        zone:ClearAllPoints()
        zone:SetPoint("TOPLEFT", 0, -2)
        zone:SetWidth(math.max(80, width - (active and (onMap:GetWidth() + (wrap and 12 or 286)) or 0)))
        onMap:ClearAllPoints()
        onMap:SetPoint("TOPRIGHT", 0, -2)
        tools.view:ClearAllPoints()
        if wrap then tools.view:SetPoint("TOPLEFT", 0, -40)
        else tools.view:SetPoint("LEFT", zone, "RIGHT", 12, 0) end
    end
    right:SetScript("OnSizeChanged", layoutTools)
    sync = function()
        local route = chart.route
        if not route and palette then palette:Hide() end
        ink:SetShown(route ~= nil)
        undo:SetShown(route ~= nil)
        onMap:SetShown(route ~= nil)
        for key, b in pairs(tools) do
            b:SetShown(route ~= nil)
            b:SetActive(chart.tool == key or (key == "view" and not chart:Editing()))
            b:SetEnabled(route ~= nil)
        end
        undo:SetEnabled(Routes.CanUndo(route))
        onMap:SetEnabled(route ~= nil)
        zone:SetLabel(FDJ.MapName(chart:ChartID()))
        layoutTools()
        ink.swatch:SetColorTexture(RGB(chart.brushColor and FDJ.RouteColors[chart.brushColor] or (route and Routes.Color(route)) or C.accent))
    end
    chart.onTool = sync

    local function showZone(mapID)
        if not mapID then return end
        chart:SetWorldMap(mapID)
        FDJ.db.worldRoutesZone = mapID
        sync()
    end

    zone:SetScript("OnClick", function(self)
        local items = {}
        local worldID
        for _, group in ipairs(FDJ.ZoneList()) do
            local ci = group.id and C_Map.GetMapInfo(group.id)
            if ci and ci.parentMapID and ci.parentMapID > 0 then worldID = ci.parentMapID break end
        end
        if worldID and FDJ.ChartTiles(worldID) then
            items[#items + 1] = { text = FDJ.MapName(worldID), checked = chart:ChartID() == worldID, color = C.accent, onClick = function() showZone(worldID) end }
        end
        for _, group in ipairs(FDJ.ZoneList()) do
            items[#items + 1] = { text = group.name, title = true }
            if group.id then
                items[#items + 1] = { text = L.WHOLE_CONTINENT:format(group.name), checked = chart:ChartID() == group.id, color = C.accent, onClick = function() showZone(group.id) end }
            end
            for _, z in ipairs(group.zones) do
                items[#items + 1] = { text = z.name, checked = chart:ChartID() == z.id, onClick = function() showZone(z.id) end }
            end
        end
        Kit.Menu(self, items, 200)
    end)

    local MAPTYPE = Enum and Enum.UIMapType or {}
    local function canShow(id)
        local info = id and C_Map.GetMapInfo(id)
        if not info then return false end
        if MAPTYPE.World and info.mapType < MAPTYPE.World then return false end
        return FDJ.ChartTiles(id) ~= nil
    end
    local function childAt(fx, fy)
        local current = chart:ChartID()
        if not (current and C_Map.GetMapInfoAtPosition) then return nil end
        local ok, info = pcall(C_Map.GetMapInfoAtPosition, current, fx, fy)
        if not ok or not info or info.mapID == current then return nil end
        if MAPTYPE.Zone and info.mapType ~= MAPTYPE.Zone and info.mapType ~= MAPTYPE.Continent then return nil end
        if not canShow(info.mapID) then return nil end
        return info
    end
    chart.onMapClick = function(button, fx, fy, editing)
        if button == "RightButton" then
            if chart.zoom > 1 then return false end
            local info = C_Map.GetMapInfo(chart:ChartID() or 0)
            local parent = info and info.parentMapID
            if parent and parent > 0 and canShow(parent) then
                showZone(parent)
                return true
            end
            return false
        end
        if editing or button ~= "LeftButton" then return false end
        local child = childAt(fx, fy)
        if child then
            showZone(child.mapID)
            return true
        end
        return false
    end

    local where = CreateFrame("Frame", nil, holder)
    where:SetHeight(22)
    where:SetFrameLevel(chart.view:GetFrameLevel() + 60)
    Kit.Fill(where, C.shadow, 0.7)
    where.text = Kit.Text(where, "small", C.white)
    where.text:SetPoint("LEFT", 8, 0)
    where:SetPoint("TOPLEFT", chart.view, "TOPLEFT", 6, -6)
    where:Hide()
    local coords = CreateFrame("Frame", nil, holder)
    coords:SetSize(96, 22)
    coords:SetFrameLevel(chart.view:GetFrameLevel() + 60)
    coords:SetPoint("BOTTOMRIGHT", chart.view, "BOTTOMRIGHT", -6, 32)
    Kit.Fill(coords, C.shadow, 0.7)
    coords.text = Kit.Text(coords, "small", C.white, "CENTER")
    coords.text:SetPoint("CENTER")
    coords:Hide()
    local lastHover, prevX, prevY, prevMap, prevEdit = 0
    holder:SetScript("OnUpdate", function()
        if GetTime() - lastHover < 0.05 then return end
        lastHover = GetTime()
        if not chart.view:IsMouseOver() then
            if not prevX then return end
            prevX = nil
            where:Hide()
            coords:Hide()
            return
        end
        local x, y = GetCursorPosition()
        local c = chart.canvas
        local sc = c:GetEffectiveScale()
        local l, t = c:GetLeft(), c:GetTop()
        local w, h = c:GetWidth(), c:GetHeight()
        if not l or not t or w <= 0 or h <= 0 then return end
        local fx, fy = (x / sc - l) / w, (t - y / sc) / h
        local id, edit = chart:ChartID(), chart:Editing()
        if prevX == fx and prevY == fy and prevMap == id and prevEdit == edit then return end
        prevX, prevY, prevMap, prevEdit = fx, fy, id, edit
        if fx >= 0 and fx <= 1 and fy >= 0 and fy <= 1 then
            coords.text:SetText(("%.1f, %.1f"):format(fx * 100, fy * 100))
            coords:Show()
        else
            coords:Hide()
        end
        local child = not edit and childAt(fx, fy)
        if child then
            where.text:SetText(child.name .. FDJ.Paint("dim", "   " .. L.CLICK_TO_OPEN))
            where:SetWidth(where.text:GetStringWidth() + 16)
            where:Show()
        else
            where:Hide()
        end
    end)

    local function select(route, edit)
        if route and route == chart.route and not edit then route = nil end
        if palette then palette:Hide() end
        chart:PressCancel()
        chart.tool = edit and route and "draw" or "view"
        list.selected = route
        list:Refresh()
        chart:SetRoute(route)
        if not route then sync() return end
        local m = firstMap(route)
        if m and m ~= chart:ChartID() then showZone(m) else sync() end
    end
    list.onOpen = select
    list.onCreate = function()
        local mapID = chart:ChartID()
        Kit.Prompt(L.NAME_ROUTE, FDJ.RouteTitle(L.WORLD_ROUTE_DEFAULT, FDJ.MapName(mapID)), function(text)
            local route = Routes.Create("world", nil, text ~= "" and text or nil)
            select(route, true)
        end)
    end
    list:SetSource(Routes.World)

    view:SetScript("OnShow", function()
        waypoints()
        if not chart:ChartID() then
            local start = FDJ.db.worldRoutesZone
            if not (start and C_Map.GetMapInfo(start)) then
                start = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
                while start and FDJ.WorldLayer.Editable and not FDJ.WorldLayer.Editable(start) do
                    local info = C_Map.GetMapInfo(start)
                    start = info and info.parentMapID ~= 0 and info.parentMapID or nil
                end
            end
            showZone(start or 1413)
        else
            chart:Draw()
            sync()
        end
    end)
    view:SetScript("OnHide", function()
        prevX = nil
        where:Hide()
        coords:Hide()
        if palette then palette:Hide() end
    end)
    FDJ:On("FDJ_ROUTES", function()
        if list.selected and Routes.Get(list.selected.id) ~= list.selected then
            list.selected = nil
            chart:PressCancel()
            if chart.route then chart:SetRoute(nil) end
        end
        if view:IsVisible() then sync() end
    end)
    return view
end
