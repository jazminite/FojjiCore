local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ) then return end
local FDJ = Addon.DJ
local Kit, C, L = FDJ.Kit, FDJ.Colors, FDJ.L
local RGB = Kit.RGB

local Sky = {}
FDJ.Sky = Sky

Sky.KINDS = {
    ley = { atlas = "MagePortalAlliance", color = { 0.45, 0.75, 1.0 }, name = "SKY_LEYLINE" },
    conv = { atlas = "MagePortalHorde", color = { 1.0, 0.55, 0.25 }, name = "SKY_CONVERGENCE" },
}

function Sky.IsSkyborne()
    local ok, _, race = pcall(UnitRace, "player")
    return ok and race == "Skyborne"
end
function Sky.MyKind() return UnitFactionGroup("player") == "Horde" and "conv" or "ley" end

local function mine(kind)
    local db = FDJ.db
    db.skySpots = db.skySpots or {}
    db.skySpots[kind] = db.skySpots[kind] or {}
    return db.skySpots[kind]
end
local function visitMap(spots, kind, mapID, visit)
    local list = spots and spots[kind] and spots[kind][mapID]
    if list then
        for i = 1, #list - 1, 2 do visit(list[i], list[i + 1]) end
    end
end
function Sky.ForEachSpot(kind, mapID, visit, currentOnly)
    visitMap(FDJ.SkyborneSpots, kind, mapID, visit)
    if not currentOnly and FDJ:Option("skyOlder") ~= false then visitMap(FDJ.SkyborneOlder, kind, mapID, visit) end
    local saved = mine(kind)[mapID]
    if saved then
        for i, p in ipairs(saved) do visit(p[1], p[2], i) end
    end
end
function Sky.Spots(kind, mapID)
    local out = {}
    Sky.ForEachSpot(kind, mapID, function(x, y, own)
        out[#out + 1] = { x = x, y = y, own = own }
    end)
    return out
end
function Sky.Maps(kind)
    local count = {}
    for mapID, list in pairs(FDJ.SkyborneSpots and FDJ.SkyborneSpots[kind] or {}) do count[mapID] = (count[mapID] or 0) + #list / 2 end
    if FDJ.SkyborneOlder and FDJ:Option("skyOlder") ~= false then
        for mapID, list in pairs(FDJ.SkyborneOlder[kind] or {}) do count[mapID] = (count[mapID] or 0) + #list / 2 end
    end
    for mapID, list in pairs(mine(kind)) do if #list > 0 then count[mapID] = (count[mapID] or 0) + #list end end
    local out = {}
    for mapID, n in pairs(count) do out[#out + 1] = { id = mapID, n = n, name = FDJ.MapName(mapID) } end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end
function Sky.Add(kind, mapID, x, y)
    local t = mine(kind)
    t[mapID] = t[mapID] or {}
    table.insert(t[mapID], { math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000 })
    FDJ:Emit("FDJ_SKY")
end
function Sky.Remove(kind, mapID, index)
    local list = mine(kind)[mapID]
    if not list or not list[index] then return end
    table.remove(list, index)
    if #list == 0 then mine(kind)[mapID] = nil end
    FDJ:Emit("FDJ_SKY")
end

FDJ:On("FDJ_OPTION", function(key)
    if key == "skyOlder" then FDJ:Emit("FDJ_SKY") end
end)

do
    local layer, mapID, kind, width, height
    local pins, points, shown, elapsed = {}, {}, 0, 0
    local function clear()
        for i = 1, shown do pins[i]:Hide() end
        shown = 0
    end
    local function collect(x, y)
        points[#points + 1] = x
        points[#points + 1] = y
    end
    local function index(id)
        local w, h = C_Map.GetMapWorldSize(id)
        if FDJ.Secret(w) or FDJ.Secret(h) or not w or not h or w <= 0 or h <= 0 then return false end
        mapID, width, height = id, w, h
        for i = #points, 1, -1 do points[i] = nil end
        Sky.ForEachSpot(kind, id, collect, true)
        return true
    end
    local function paint()
        local id = C_Map.GetBestMapForUnit("player")
        if FDJ.Secret(id) or not id or FDJ.InInstance() then return clear() end
        if id ~= mapID and not index(id) then return clear() end
        if #points == 0 then return clear() end
        local x, y = FDJ.XY(C_Map.GetPlayerMapPosition(id, "player"))
        if not x or not y or (x == 0 and y == 0) then return clear() end
        local radius, facing = FDJ.Way.MinimapView(true)
        if C_Minimap and C_Minimap.GetViewRadius then
            local r = C_Minimap.GetViewRadius()
            if FDJ.Secret(r) then return clear() end
            if r and r > 0 then radius = r end
        end
        local n, limit = 0, 2 * radius * radius
        local color = Sky.KINDS[kind].color
        for i = 1, #points, 2 do
            local dx, dy = (points[i] - x) * width, (points[i + 1] - y) * height
            if dx * dx + dy * dy < limit then
                local ring = pins[n + 1]
                if not ring then
                    ring = layer:CreateTexture(nil, "ARTWORK")
                    ring:SetTexture(FDJ.Glyph("fc:badge-ring"))
                    ring:SetSize(15, 15)
                    ring:Hide()
                    pins[n + 1] = ring
                end
                if not FDJ.Way.MinimapPlace(ring, dx, dy, radius, facing) then
                    n = n + 1
                    ring:SetVertexColor(color[1], color[2], color[3], 0.85)
                    ring:Show()
                end
            end
        end
        for i = n + 1, shown do pins[i]:Hide() end
        shown = n
    end
    local function tick(_, dt)
        elapsed = elapsed + dt
        if elapsed < (shown > 0 and 0.1 or 0.5) then return end
        elapsed = 0
        if FDJ.off then clear() layer:Hide() return end
        local ok, err = pcall(paint)
        if not ok then
            clear()
            layer:Hide()
            if Addon.Report then Addon.Report(err) end
        end
    end
    local function stop()
        if layer then clear() layer:Hide() end
    end
    local function resume()
        if not (FDJ:Option("skyMinimap") and Minimap and FDJ.Way and FDJ.db
                and C_Map.GetMapWorldSize and not FDJ.InCombat() and not FDJ.InInstance() and Sky.IsSkyborne()) then
            return stop()
        end
        if not layer then
            layer = CreateFrame("Frame", nil, Minimap)
            layer:SetAllPoints(Minimap)
            layer:SetFrameLevel(Minimap:GetFrameLevel() + 2)
            layer:SetScript("OnUpdate", tick)
            layer:SetScript("OnHide", clear)
        end
        local current = Sky.MyKind()
        if kind ~= current then mapID = nil end
        kind = current
        layer:Show()
        tick(layer, 1)
    end
    local function sync()
        mapID = nil
        resume()
    end
    FDJ:On("FDJ_OPTION", function(key) if key == "skyMinimap" then sync() end end)
    FDJ:On("PLAYER_ENTERING_WORLD", sync)
    FDJ:On("PLAYER_LEAVING_WORLD", stop)
    FDJ:On("PLAYER_REGEN_DISABLED", stop)
    FDJ:On("PLAYER_REGEN_ENABLED", resume)
    FDJ:On("ZONE_CHANGED_NEW_AREA", sync)
    FDJ:On("FDJ_SKY", function()
        mapID = nil
        if layer and layer:IsShown() then resume() end
    end)
end

local function zoneGroups(maps, counts)
    local groups, seen, byID = FDJ.ZoneList(), {}, {}
    local other
    local function attach(g, z)
        seen[z.id] = true
        g.total = g.total + (counts[z.id] or 0)
    end
    for _, g in ipairs(groups) do
        g.total = 0
        if g.id then byID[g.id] = g end
        if g.name == "?" then g.name = "Other zones" other = g end
        for _, z in ipairs(g.zones) do attach(g, z) end
    end
    for _, m in ipairs(maps) do
        if not seen[m.id] then
            local info = C_Map.GetMapInfo(m.id)
            local g = info and byID[info.parentMapID]
            if not g and info and info.parentMapID and info.parentMapID > 0 then
                local parent = C_Map.GetMapInfo(info.parentMapID)
                if parent and parent.name and Enum and Enum.UIMapType and parent.mapType == Enum.UIMapType.Continent then
                    g = { id = info.parentMapID, name = parent.name, zones = {}, total = 0 }
                    groups[#groups + 1] = g
                    byID[g.id] = g
                end
            end
            if not g then
                if not other then
                    other = { name = "Other zones", zones = {}, total = 0 }
                    groups[#groups + 1] = other
                end
                g = other
            end
            g.zones[#g.zones + 1] = m
            attach(g, m)
            g.sort = true
        end
    end
    for _, g in ipairs(groups) do
        if g.sort then table.sort(g.zones, function(a, b) return a.name < b.name end) end
    end
    return groups
end

local function zonePicker(zone, choose)
    local widthOf = Addon.UIKit.TextWidth
    local outside = CreateFrame("Button", nil, zone)
    outside:SetFrameStrata("FULLSCREEN_DIALOG")
    outside:SetFrameLevel(900)
    outside:SetAllPoints(UIParent)
    outside:RegisterForClicks("AnyUp")
    outside:Hide()
    local panel = CreateFrame("Frame", "FojjiCoreSkyZones", zone)
    panel:Hide()
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetFrameLevel(910)
    panel:SetPoint("TOPLEFT", zone, "BOTTOMLEFT")
    panel:SetPoint("TOPRIGHT", zone, "BOTTOMRIGHT")
    panel:EnableMouse(true)
    FDJ.EscapeCloses("FojjiCoreSkyZones")
    Addon.UIKit.Shade(panel)
    Kit.Fill(panel, C.content, 1)
    Kit.Edge(panel, C.accent, 0.85)
    panel.edges[1]:Hide()
    local divider = panel:CreateTexture(nil, "ARTWORK")
    divider:SetWidth(1)
    Addon.UIKit.PixelLine(divider, true)
    Kit.Paint(divider, C.border)
    local headers = {}
    for i = 1, 2 do
        local h = FDJ.NewFrame("Frame", nil, panel)
        h:SetHeight(22)
        local name = Kit.Text(h, "tiny", C.muted)
        name:SetPoint("LEFT", 10, 0)
        name:SetText("ZONE")
        local value = Kit.Text(h, "tiny", C.muted, "RIGHT")
        value:SetPoint("RIGHT", -10, 0)
        value:SetText("SPOTS")
        Kit.Line(h, "BOTTOM", C.borderDim)
        headers[i] = h
    end
    local scroll = Kit.Scroller(panel)
    local function close()
        panel:Hide()
        outside:Hide()
    end
    outside:SetScript("OnClick", close)
    panel:HookScript("OnHide", function()
        outside:Hide()
        zone:SetPickerOpen(false)
    end)
    zone:HookScript("OnHide", close)
    zone:HookScript("OnSizeChanged", close)
    local function pick(self)
        close()
        choose(self.mapID)
    end
    local function hover(self) self.hover:Show() end
    local function leave(self) self.hover:Hide() end
    local function button(parent)
        local b = FDJ.NewFrame("Button", nil, parent)
        b.fill = Kit.Fill(b, C.accent, 0)
        b.hover = Kit.Fill(b, C.white, 0.07, "ARTWORK")
        b.hover:Hide()
        b:SetScript("OnEnter", hover)
        b:SetScript("OnLeave", leave)
        return b
    end
    local all = button(panel)
    all:SetHeight(38)
    all:SetScript("OnClick", pick)
    local icon = Kit.Glyph(all, "ui-layers", 17, C.accent)
    icon:SetPoint("LEFT", 15, 0)
    local title = Kit.Text(all, "title", C.white)
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    local arrow = Kit.Glyph(all, "fc:icon-chevron-right", 13, C.muted)
    arrow:SetPoint("RIGHT", -14, 0)
    local sum = Kit.Text(all, "normal", C.accent, "RIGHT")
    sum:SetPoint("RIGHT", arrow, "LEFT", -8, 0)
    Kit.Line(all, "BOTTOM", C.borderDim)
    local rows = Kit.Pool(function()
        local b = button(scroll.content)
        b:SetHeight(26)
        b.name = Kit.Text(b, "small", C.text)
        b.name:SetPoint("LEFT", 10, 0)
        b.n = Kit.Text(b, "small", C.muted, "RIGHT")
        b.n:SetPoint("RIGHT", -10, 0)
        b.tick = Kit.Glyph(b, "fc:icon-check", 13, C.accent)
        b.tick:SetPoint("LEFT", b.name, "RIGHT", 6, 0)
        b.meter = b:CreateTexture(nil, "ARTWORK")
        b.meter:SetPoint("LEFT", b, "RIGHT", -90, 0)
        b.meter:SetHeight(3)
        b.stripe = Kit.Line(b, "LEFT", C.accent, nil, 0, 2)
        b:SetScript("OnClick", pick)
        return b
    end)
    local counts, current, top, room
    local tabs
    local function selectGroup(tab)
        local g = tab.group
        for _, t in ipairs(tabs.used) do
            local on = t == tab
            t.line:SetShown(on)
            t.label:SetTone(on and C.accent or C.muted)
            Kit.Paint(t.fill, on and C.content or C.frame, 1)
        end
        local y = top
        all:SetShown(g.id ~= nil)
        if g.id then
            all.mapID = g.id
            all:ClearAllPoints()
            all:SetPoint("TOPLEFT", 1, -y)
            all:SetPoint("TOPRIGHT", -1, -y)
            local label = L.WHOLE_CONTINENT:format(g.name)
            local total = ("%d %s"):format(g.total, g.total == 1 and "spot" or "spots")
            if widthOf(label, 15) + widthOf(total, 13) + 86 > zone:GetWidth() then total = tostring(g.total) end
            Kit.SetFont(title, widthOf(label, 15) + widthOf(total, 13) + 86 > zone:GetWidth() and "normal" or "title")
            title:SetText(label)
            sum:SetText(total)
            Kit.Paint(all.fill, C.button, 0.85)
            y = y + 38
        end
        local widest, peak = 0, 0
        for _, z in ipairs(g.zones) do
            peak = math.max(peak, counts[z.id] or 0)
            widest = math.max(widest, widthOf(z.name, 12) + widthOf(tostring(counts[z.id] or 0), 12) + 52)
        end
        local w = zone:GetWidth() - 22
        local cols = w >= widest * 2 + 12 and 2 or 1
        local per = math.ceil(#g.zones / cols)
        y = y + 26
        local height = math.min(per, math.max(1, math.floor((room - y - 6) / 26))) * 26
        local scrolling = height < per * 26
        local cell = (w + (scrolling and 0 or 10) - (cols - 1) * 12) / cols
        panel:SetHeight(y + height + 6)
        for i, h in ipairs(headers) do
            h:SetShown(i <= cols)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 6 + (i - 1) * (cell + 12), 24 - y)
            h:SetWidth(cell)
        end
        divider:SetShown(cols == 2)
        divider:ClearAllPoints()
        divider:SetPoint("TOPLEFT", cell + 12, 19 - y)
        divider:SetHeight(height + 16)
        local meters = cell >= widest + 66 and peak > 0 and widthOf(tostring(peak), 12) <= 28
        scroll:ClearAllPoints()
        scroll:SetPoint("TOPLEFT", 6, -y)
        scroll:SetPoint("TOPRIGHT", -6, -y)
        scroll:SetHeight(height)
        scroll.content:SetWidth(w + (scrolling and 0 or 10))
        rows:Reset()
        local selected = 0
        for i, z in ipairs(g.zones) do
            local r = rows:Get()
            local line = (i - 1) % per
            local on = z.id == current
            if on then selected = line end
            r.mapID = z.id
            r:SetPoint("TOPLEFT", math.floor((i - 1) / per) * (cell + 12), -line * 26)
            r:SetWidth(cell)
            r.name:SetText(z.name)
            r.n:SetText(counts[z.id] or "–")
            local n = counts[z.id]
            r.name:SetTone(on and C.white or n and C.text or C.muted)
            r.n:SetTone(on and C.accent or n and C.text or C.dim)
            r.stripe:SetShown(on)
            r.meter:SetShown(meters and n ~= nil)
            if meters and n then
                r.meter:SetWidth(math.max(2, 48 * n / peak))
                Kit.Paint(r.meter, on and C.accent or C.muted, on and 1 or 0.55)
            end
            r.tick:SetShown(on)
            r.hover:Hide()
            Kit.Paint(r.fill, C.accent, on and 0.11 or 0)
        end
        scroll:SetContentHeight(per * 26)
        scroll:To(math.max(0, (selected + 1) * 26 - height))
    end
    tabs = Kit.Pool(function()
        local b = button(panel)
        b.label = Kit.Text(b, "normal", C.muted, "CENTER")
        b.label:SetPoint("CENTER")
        Kit.Line(b, "BOTTOM", C.border)
        b.line = Kit.Line(b, "BOTTOM", C.accent, nil, 0, 2)
        b:SetScript("OnClick", selectGroup)
        return b
    end)
    function panel:Open(groups, values, id)
        if #groups == 0 then return end
        counts, current = values, id
        local widest, active = 100, nil
        for _, g in ipairs(groups) do widest = math.max(widest, widthOf(g.name, 13) + 22) end
        local unit = Kit.PixelUnit(zone)
        local width = zone:GetWidth() - 2 * unit
        local cols = math.max(1, math.min(#groups, math.floor(width / widest)))
        top = math.ceil(#groups / cols) * 34
        room = math.min(450, (zone.GetBottom and zone:GetBottom() or 430) - 10)
        tabs:Reset()
        for i, g in ipairs(groups) do
            local b = tabs:Get()
            b.group = g
            b.label:SetText(g.name)
            b.hover:Hide()
            local col = (i - 1) % cols
            local size = width / math.min(cols, #groups - i + col + 1)
            local x = Addon.UIKit.Round(col * size, unit)
            b:SetSize(Addon.UIKit.Round((col + 1) * size, unit) - x, 34)
            b:SetPoint("TOPLEFT", unit + x, -math.floor((i - 1) / cols) * 34)
            if g.id == id then active = b end
            for _, z in ipairs(g.zones) do if z.id == id then active = b end end
        end
        selectGroup(active or tabs.used[1])
        zone:SetPickerOpen(true)
        outside:Show()
        self:Show()
    end
    return panel
end


function Addon.CreateSkybornePage(page)
    FDJ.SyncTheme()
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", 0, -54)
    view:SetPoint("BOTTOMRIGHT", 0, 0)
    local kind = Sky.MyKind()
    local adding = false

    local maps, counts, total, groups
    local function index()
        if maps then return end
        maps, counts, total, groups = Sky.Maps(kind), {}, 0, nil
        for _, m in ipairs(maps) do
            counts[m.id] = m.n
            total = total + m.n
        end
    end

    local holder = CreateFrame("Frame", nil, view)
    holder:SetPoint("TOPLEFT", 0, -40)
    holder:SetPoint("BOTTOMRIGHT", 0, 38)
    local chart = FDJ.Chart.New(holder, 700)
    chart.view:SetPoint("CENTER")
    holder:SetScript("OnSizeChanged", function(_, w, h) chart:Resize(w, h) end)

    local refresh
    local add = Kit.Button(view, L.SKY_ADD, nil, 28, function(self)
        adding = not adding
        self:SetActive(adding)
    end, "primary", "fc:icon-plus")
    add:SetPoint("TOPRIGHT")
    local function stopAdding()
        adding = false
        add:SetActive(false)
    end
    local function showMap(id)
        if not id then return end
        stopAdding()
        FDJ.db.skyZone = id
        refresh(id)
    end
    local seg = Kit.Segmented(view, { { "ley", L.SKY_LEYLINES }, { "conv", L.SKY_CONVERGENCES } }, function(k)
        if k == kind then return end
        kind, maps = k, nil
        stopAdding()
        refresh()
    end)
    seg:SetPoint("TOPLEFT")
    local tabWidth = math.max(Addon.UIKit.TextWidth(L.SKY_LEYLINES, 12), Addon.UIKit.TextWidth(L.SKY_CONVERGENCES, 12))
    seg:SetSize(math.max(250, 2 * math.ceil(tabWidth + 26)), 28)
    seg:Select(kind, true)

    local zone = Kit.Button(view, "", 220, 28, nil, nil, "fc:icon-pin")
    local wrapped
    local function fit()
        local width = view:GetWidth()
        local label = zone.label:GetText() or ""
        local needed = Addon.UIKit.TextWidth(label, 12) + 68
        local wrap = width < seg:GetWidth() + add:GetWidth() + 20 + math.max(286, needed)
        if wrapped == wrap then return end
        wrapped = wrap
        zone:ClearAllPoints()
        if wrap then
            zone:SetPoint("TOPLEFT", 0, -36)
            zone:SetPoint("TOPRIGHT", 0, -36)
        else
            zone:SetPoint("TOPLEFT", seg, "TOPRIGHT", 10, 0)
            zone:SetPoint("TOPRIGHT", add, "TOPLEFT", -10, 0)
        end
        holder:SetPoint("TOPLEFT", 0, wrap and -76 or -40)
    end
    view:SetScript("OnSizeChanged", fit)
    zone.label:ClearAllPoints()
    zone.label:SetPoint("LEFT", 32, 0)
    zone.label:SetPoint("RIGHT", Addon.Native and -24 or -30, 0)
    zone.label:SetJustifyH("LEFT")
    if Addon.Native then
        zone.down = Kit.Glyph(zone, "fc:icon-chevron-down", 12, C.muted)
        zone.down:SetPoint("RIGHT", -8, 0)
        zone.up = Kit.Glyph(zone, "fc:icon-chevron-up", 12, C.accent)
        zone.up:SetPoint("RIGHT", -8, 0)
        zone.up:Hide()
    else
        zone.menuArrow = Addon.UIKit.FieldArrow(zone)
        zone:Paint()
    end
    function zone:SetPickerOpen(open)
        self.fcOpen = open
        self:SetActive(open)
        if self.down then
            self.down:SetShown(not open)
            self.up:SetShown(open)
        end
    end
    local picker
    zone:SetScript("OnClick", function()
        Kit.CloseMenu()
        index()
        if not picker then picker = zonePicker(zone, showMap) end
        if not groups then groups = zoneGroups(maps, counts) end
        picker:Open(groups, counts, chart:ChartID())
    end)

    local foot = CreateFrame("Frame", nil, view)
    foot:SetPoint("TOPLEFT", chart.view, "BOTTOMLEFT", 0, -6)
    foot:SetPoint("TOPRIGHT", chart.view, "BOTTOMRIGHT", 0, -6)
    foot:SetHeight(28)
    local count = Kit.Text(foot, "normal", C.accent)
    count:SetPoint("LEFT")
    local parent = Kit.Button(foot, "", nil, 26, function(self) showMap(self.mapID) end, nil, "ui-layers")
    parent:SetPoint("RIGHT")
    parent:Hide()

    local pins = Kit.Pool(function()
        local p = CreateFrame("Button", nil, chart.canvas)
        p:SetSize(20, 20)
        p:SetFrameLevel(chart.canvas:GetFrameLevel() + 20)
        p.glow = p:CreateTexture(nil, "BACKGROUND")
        p.glow:SetPoint("CENTER")
        p.glow:SetSize(32, 32)
        p.glow:SetTexture(FDJ.Glyph("fc:glow-soft"))
        p.icon = p:CreateTexture(nil, "ARTWORK")
        p.icon:SetAllPoints()
        p.ring = p:CreateTexture(nil, "OVERLAY")
        p.ring:SetPoint("TOPLEFT", -3, 3)
        p.ring:SetPoint("BOTTOMRIGHT", 3, -3)
        p.ring:SetTexture(FDJ.Glyph("fc:badge-ring"))
        p:RegisterForClicks("RightButtonUp")
        p:SetScript("OnEnter", function(self)
            Kit.Tip(self, L[Sky.KINDS[kind].name], { ("%.1f, %.1f"):format(self.x * 100, self.y * 100), self.own and "Added by you" or L.SKY_KNOWN })
        end)
        p:SetScript("OnLeave", Kit.HideTip)
        p:SetScript("OnClick", function(self)
            if self.own then Kit.HideTip() Sky.Remove(kind, chart:ChartID(), self.own) end
        end)
        return p
    end)
    local badges = Kit.Pool(function()
        local b = CreateFrame("Button", nil, chart.canvas)
        b:SetSize(30, 30)
        b:SetFrameLevel(chart.canvas:GetFrameLevel() + 21)
        local disc = b:CreateTexture(nil, "BACKGROUND")
        disc:SetAllPoints()
        disc:SetTexture(FDJ.Glyph("fc:badge-disc"))
        disc:SetVertexColor(0.08, 0.06, 0.12, 0.96)
        b.ring = b:CreateTexture(nil, "ARTWORK")
        b.ring:SetAllPoints()
        b.ring:SetTexture(FDJ.Glyph("fc:badge-ring"))
        b.label = Kit.Text(b, "small", C.white, "CENTER")
        b.label:SetPoint("CENTER")
        b:SetScript("OnEnter", function(self) Kit.Tip(self, self.mapName) end)
        b:SetScript("OnLeave", Kit.HideTip)
        b:SetScript("OnClick", function(self) Kit.HideTip() showMap(self.mapID) end)
        return b
    end)
    local look, atlas
    local function pin(x, y, own)
        local p = pins:Get()
        p.x, p.y, p.own = x, y, own
        if atlas then
            p.icon:SetVertexColor(1, 1, 1)
            p.icon:SetAtlas(atlas)
        else
            p.icon:SetTexture(FDJ.Glyph("fc:badge-disc"))
            p.icon:SetVertexColor(RGB(look.color))
        end
        p.glow:SetVertexColor(look.color[1], look.color[2], look.color[3], 0.45)
        p.ring:SetShown(own ~= nil)
        p.ring:SetVertexColor(RGB(C.accent))
    end
    local function position(pool, w, h)
        for _, p in ipairs(pool.used) do
            p:ClearAllPoints()
            p:SetPoint("CENTER", chart.canvas, "TOPLEFT", p.x * w, -p.y * h)
        end
    end
    local lastW, lastH
    local function place()
        local w, h = chart.w * chart.zoom, chart.h * chart.zoom
        if w == lastW and h == lastH then return end
        lastW, lastH = w, h
        position(pins, w, h)
        position(badges, w, h)
    end
    local layout = chart.Layout
    chart.Layout = function(self)
        layout(self)
        place()
    end
    local MAPTYPE = Enum and Enum.UIMapType or {}
    local function isZone(id)
        local info = id and C_Map.GetMapInfo(id)
        return info and (not MAPTYPE.Zone or info.mapType == MAPTYPE.Zone) or false
    end
    local function canShow(id)
        local info = id and C_Map.GetMapInfo(id)
        if not info then return false end
        if MAPTYPE.World and info.mapType < MAPTYPE.World then return false end
        return FDJ.ChartTiles(id) ~= nil
    end
    chart.onMapClick = function(button, mx, my)
        local mapID = chart:ChartID()
        if button == "RightButton" then
            if chart.zoom > 1 then return false end
            local info = C_Map.GetMapInfo(mapID or 0)
            local parent = info and info.parentMapID
            if parent and parent > 0 and canShow(parent) then showMap(parent) return true end
            return false
        end
        if button ~= "LeftButton" or not mapID then return false end
        if adding and isZone(mapID) then
            if mx >= 0 and mx <= 1 and my >= 0 and my <= 1 then Sky.Add(kind, mapID, mx, my) end
            return true
        end
        if C_Map.GetMapInfoAtPosition then
            local ok, info = pcall(C_Map.GetMapInfoAtPosition, mapID, mx, my)
            if ok and info and info.mapID ~= mapID and canShow(info.mapID)
                and (not MAPTYPE.Zone or info.mapType == MAPTYPE.Zone or info.mapType == MAPTYPE.Continent) then
                showMap(info.mapID)
                return true
            end
        end
        return false
    end

    refresh = function(id)
        if not view:IsVisible() then return end
        index()
        local current = chart:ChartID()
        id = id or current
        if not id then
            local here = C_Map.GetBestMapForUnit("player")
            id = counts[here] and here or FDJ.db.skyZone or (maps[1] and maps[1].id)
        end
        if not id then return end
        pins:Reset()
        badges:Reset()
        if current ~= id then chart:SetWorldMap(id) end
        local info = C_Map.GetMapInfo(id)
        local up = info and info.parentMapID
        parent.mapID = up
        if up and up > 0 and canShow(up) then
            parent:SetLabel(FDJ.MapName(up))
            parent:Show()
        else
            parent:Hide()
        end
        zone:SetLabel(FDJ.MapName(id))
        fit()
        add:SetEnabled(isZone(id))
        look = Sky.KINDS[kind]
        atlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(look.atlas) and look.atlas
        Sky.ForEachSpot(kind, id, pin)
        local n = counts[id] or 0
        if info and MAPTYPE.Continent and info.mapType == MAPTYPE.Continent then
            for _, m in ipairs(maps) do
                local z = C_Map.GetMapInfo(m.id)
                if z and z.parentMapID == id then
                    n = n + m.n
                    local x, y = FDJ.WorldLayer.Project(m.id, 0.5, 0.5, id)
                    if x and y then
                        local b = badges:Get()
                        b.x, b.y, b.mapID, b.mapName = x, y, m.id, m.name
                        b.ring:SetVertexColor(RGB(look.color))
                        b.label:SetText(m.n)
                    end
                end
            end
        end
        count:SetText(L.SKY_COUNT:format(n, total))
        lastW = nil
        place()
    end
    view:SetScript("OnShow", function()
        chart:Resize(holder:GetWidth(), holder:GetHeight())
        refresh()
    end)
    view:SetScript("OnHide", function()
        stopAdding()
        if picker then picker:Hide() end
    end)
    FDJ:On("FDJ_SKY", function()
        maps = nil
        refresh()
    end)
    return view
end
