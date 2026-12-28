local Addon = FojjiCoreNS
local BG = Addon and Addon.BG
if not BG then return end
local K = Addon.UIKit
local Ask, plain = BG.Ask, BG.Plain
local MEDIA = BG.MEDIA

-- The battleground's map, drawn from the game's own map art and cut down to the part the objectives
-- sit in. The art is toned down to sit in a dark window, with the edges shaded off. Pins, labels and
-- flags are laid over it; team mates are drawn by the client where it can.
local Chart = {}
Chart.__index = Chart
BG.Chart = Chart

local ICON = { base = "node", gy = "node", tower = "tower", mine = "mine", home = "flag", flag = "flag" }
local LABEL = 10
local SHADE = 0.6
-- up to this many objectives, their names fit on the map without crowding it
local FEW = 6

function Chart.New(parent)
    local c = setmetatable({ pins = {}, tiles = {}, marks = {}, dots = {}, w = 250, h = 250 }, Chart)
    local f = CreateFrame("Frame", nil, parent)
    c.frame = f
    if f.SetClipsChildren then f:SetClipsChildren(true) end
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetTexture(K.WHITE)
    f.bg:SetVertexColor(0.025, 0.03, 0.04, 1)
    -- shown when the client has no art for this map
    c.blank = f:CreateTexture(nil, "BORDER")
    c.blank:SetAllPoints()
    c.blank:SetTexture(MEDIA .. "chart", "REPEAT", "REPEAT")
    K.paint(function() local r, g, b = K.C("accent") c.blank:SetVertexColor(r * 0.55 + 0.25, g * 0.55 + 0.25, b * 0.55 + 0.25, 0.5) end)
    c.canvas = CreateFrame("Frame", nil, f)
    c.over = CreateFrame("Frame", nil, parent)
    c.over:SetAllPoints(f)
    c.over:SetFrameLevel(f:GetFrameLevel() + 6)
    c.edge = K.Border(c.over, "borderDim", 1)
    -- the edges of the map fade into the window
    c.shade = {}
    for i, o in ipairs({ { "TOPLEFT", "TOPRIGHT", "VERTICAL", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", "VERTICAL", 1, 0 },
        { "TOPLEFT", "BOTTOMLEFT", "HORIZONTAL", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", "HORIZONTAL", 0, 1 } }) do
        local t = c.over:CreateTexture(nil, "BACKGROUND")
        t:SetTexture(K.WHITE)
        t:SetPoint(o[1]) t:SetPoint(o[2])
        t.across = o[3] == "HORIZONTAL"
        local done = false
        if t.SetGradient and CreateColor then
            done = pcall(t.SetGradient, t, o[3], CreateColor(0, 0, 0, o[4] * SHADE), CreateColor(0, 0, 0, o[5] * SHADE))
        end
        if not done and t.SetGradientAlpha then
            t:SetGradientAlpha(o[3], 0, 0, 0, o[4] * SHADE, 0, 0, 0, o[5] * SHADE)
            done = true
        end
        if not done then t:SetVertexColor(0, 0, 0, 0) end
        c.shade[i] = t
    end
    return c
end

-- How the map art is drawn: toned down and cool by default, or as the game paints it.
local function tone(tex, db)
    local dark = db.mapStyle ~= "colour"
    if tex.SetDesaturation then tex:SetDesaturation(dark and 0.8 or 0)
    elseif tex.SetDesaturated then tex:SetDesaturated(dark) end
    if dark then tex:SetVertexColor(0.56, 0.64, 0.76) else tex:SetVertexColor(1, 1, 1) end
    tex:SetAlpha(db.artAlpha or 0.85)
end

---------------------------------------------------------------- what part of the map to show
local function layerOf(mapID)
    local layers = mapID and C_Map and Ask(C_Map.GetMapArtLayers, mapID)
    local l = type(layers) == "table" and layers[1]
    if type(l) == "table" and tonumber(l.layerWidth) and tonumber(l.tileWidth) and l.tileWidth > 0 then
        return l.layerWidth, l.layerHeight, l.tileWidth, l.tileHeight
    end
    return 1002, 668, 256, 256
end

-- The window onto the map (left, top, right, bottom, each 0-1) that holds every objective with some
-- room round it, in the shape the HUD draws: aspect = height / width on screen, stretch = how much
-- wider than true a narrow valley is drawn.
function Chart.ViewFor(S, layerW, layerH)
    local def = S.def
    if def.view then return def.view[1], def.view[2], def.view[3], def.view[4] end
    local x0, y0, x1, y1
    local function add(x, y)
        x0, x1 = math.min(x0 or x, x), math.max(x1 or x, x)
        y0, y1 = math.min(y0 or y, y), math.max(y1 or y, y)
    end
    for _, nd in ipairs(S.list) do add(nd.x, nd.y) end
    if not x0 then return 0, 0, 1, 1 end
    local shape = (def.aspect or 1) * (def.stretch or 1) * (layerW / layerH)
    local bw, bh = (x1 - x0), (y1 - y0)
    local dx = math.max(bw * 1.36 + 0.03, (bh * 1.3 + 0.03) / shape, 0.08)
    local dy = dx * shape
    if dy > 1 then dx, dy = dx / dy, 1 end
    if dx > 1 then dx, dy = 1, dy / dx end
    local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    local l = math.max(0, math.min(1 - dx, cx - dx / 2))
    local t = math.max(0, math.min(1 - dy, cy - dy / 2))
    return l, t, l + dx, t + dy
end

function Chart:Resize(w, h)
    self.w, self.h = w, h
    self.frame:SetSize(w, h)
    for _, t in ipairs(self.shade) do
        if t.across then t:SetWidth(math.floor(w * 0.16 + 0.5)) else t:SetHeight(math.floor(math.min(h * 0.16, w * 0.22) + 0.5)) end
    end
    self.laid = nil
end

-- Whether objectives carry their names now. "auto": always on a map with few objectives; on a
-- crowded one (Alterac Valley) only while the mouse is on the map, so that only the clocks stand
-- there the rest of the time.
function Chart:Names(S)
    local mode = BG.Cfg().names
    if mode == "all" then return true end
    if mode == "off" then return false end
    return #S.list <= FEW or (self.hover and true or false)
end
-- Whether the mouse being on the map changes what is shown.
function Chart:HoverNames(S)
    local mode = BG.Cfg().names
    return mode ~= "all" and mode ~= "off" and #S.list > FEW
end

function Chart:Spot(x, y)
    local v = self.view
    return (x - v[1]) / (v[3] - v[1]) * self.w, (y - v[2]) / (v[4] - v[2]) * self.h
end

-- Lays the art out for this state's map and view. Cheap to call again: nothing happens unless something changed.
function Chart:Lay(S)
    local db = BG.Cfg()
    local lw, lh, tw, th = layerOf(S.mapID)
    local l, t, r, b = Chart.ViewFor(S, lw, lh)
    local sig = table.concat({ tostring(S.mapID), l, t, r, b, self.w, self.h, tostring(db.mapStyle), tostring(db.artAlpha) }, ":")
    if self.laid == sig then return false end
    self.laid, self.view, self.mapID = sig, { l, t, r, b }, S.mapID
    local cw, ch = self.w / (r - l), self.h / (b - t)
    self.canvas:ClearAllPoints()
    self.canvas:SetPoint("TOPLEFT", self.frame, "TOPLEFT", -l * cw, t * ch)
    self.canvas:SetSize(cw, ch)
    for _, tex in ipairs(self.tiles) do tex:Hide() end
    local files = S.mapID and C_Map and Ask(C_Map.GetMapArtLayerTextures, S.mapID, 1)
    local n = type(files) == "table" and #files or 0
    if n > 0 then
        local cols = math.max(1, math.ceil(lw / tw))
        local sw, sh = tw / lw * cw, th / lh * ch
        for i = 1, n do
            local tex = self.tiles[i]
            if not tex then
                tex = self.canvas:CreateTexture(nil, "ARTWORK")
                self.tiles[i] = tex
            end
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            tex:SetTexture(files[i], nil, nil, "TRILINEAR")
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", self.canvas, "TOPLEFT", col * sw, -row * sh)
            tex:SetSize(sw + 0.4, sh + 0.4)
            tone(tex, db)
            tex:Show()
        end
    end
    self.hasArt = n > 0
    for _, t in ipairs(self.shade) do t:SetShown(db.mapStyle ~= "colour") end
    self.blank:SetShown(n == 0)
    self.blank:SetTexCoord(0, self.w / 160, 0, self.h / 160)
    self.unitsFor = nil
    return true
end

---------------------------------------------------------------- pins
local function tipFor(nd, S, now)
    local lines = {}
    if nd.kind == "home" or nd.kind == "flag" then
        local f = S.flags[nd.kind == "flag" and "M" or nd.home]
        if f and f.state == "held" then lines[1] = Addon.Tr("Carried by %s"):format(tostring(f.name or Addon.Tr("someone")))
        elseif f and f.state == "down" then lines[1] = "On the ground"
        elseif f and f.state == "away" then lines[1] = S.flagBackAt and ("Back in about " .. BG.Clock(S.flagBackAt - now)) or "Not back yet"
        else lines[1] = "Flag at its base" end
    elseif nd.destroyed then
        lines[1] = nd.by and Addon.Tr("Destroyed by the %s"):format(Addon.Tr(BG.SideName(nd.by))) or "Destroyed"
    elseif nd.assault or nd.contested then
        lines[1] = (nd.assault and Addon.Tr("%s attacking"):format(Addon.Tr(BG.SideName(nd.assault))) or "Contested")
        if nd.ends then lines[2] = (nd.loose and "Under " or "") .. BG.Clock(nd.ends - now) .. " left" end
        if nd.owner then lines[#lines + 1] = Addon.Tr("Held by the %s"):format(Addon.Tr(BG.SideName(nd.owner))) end
    elseif nd.owner then
        lines[1] = BG.SideName(nd.owner)
    else
        lines[1] = "Neutral"
    end
    return lines
end

function Chart:Pin(i)
    local p = self.pins[i]
    if p then return p end
    p = CreateFrame("Frame", nil, self.over)
    p:EnableMouse(true)
    p.ring = p:CreateTexture(nil, "BACKGROUND")
    p.ring:SetTexture(MEDIA .. "ring")
    p.ring:SetPoint("CENTER")
    p.sweep = p:CreateTexture(nil, "BORDER")
    p.sweep:SetTexture(MEDIA .. "sweep")
    p.sweep:SetPoint("CENTER")
    p.spin = p.sweep:CreateAnimationGroup()
    local rot = p.spin:CreateAnimation("Rotation")
    rot:SetDegrees(-360)
    rot:SetDuration(2.4)
    p.spin:SetLooping("REPEAT")
    local pulse = p.ring:CreateAnimationGroup()
    local breath = pulse:CreateAnimation("Alpha")
    if breath.SetFromAlpha and breath.SetToAlpha then
        breath:SetFromAlpha(0.75)
        breath:SetToAlpha(0.2)
        breath:SetDuration(0.9)
        if breath.SetSmoothing then breath:SetSmoothing("IN_OUT") end
        pulse:SetLooping("BOUNCE")
        p.pulse = pulse
    end
    -- a dark rim under the icon keeps it sharp on any ground
    p.rim = p:CreateTexture(nil, "ARTWORK", nil, 0)
    p.rim:SetPoint("CENTER")
    p.rim:SetVertexColor(0, 0, 0, 0.85)
    p.icon = p:CreateTexture(nil, "ARTWORK", nil, 1)
    p.icon:SetAllPoints()
    p.ruin = p:CreateTexture(nil, "OVERLAY")
    p.ruin:SetTexture(MEDIA .. "ruin")
    p.ruin:SetAllPoints()
    -- the label: an objective's short name, or its capture clock while it is under attack
    p.tag = CreateFrame("Frame", nil, self.over)
    p.tag:SetFrameLevel(self.over:GetFrameLevel() + 3)
    p.tag.bg = p.tag:CreateTexture(nil, "BACKGROUND")
    p.tag.bg:SetAllPoints()
    p.tag.bg:SetTexture(K.WHITE)
    p.tag.bg:SetVertexColor(0.02, 0.025, 0.03, 0.82)
    -- a clock is underlined in the attacker's colour
    p.tag.line = p.tag:CreateTexture(nil, "BORDER")
    p.tag.line:SetTexture(K.WHITE)
    Addon.UIKit.PixelLine(p.tag.line)
    p.tag.line:SetPoint("BOTTOMLEFT")
    p.tag.line:SetPoint("BOTTOMRIGHT")
    p.tag.text = Addon.BG.T(p.tag, LABEL, "text", "CENTER", true)
    p.tag.text:SetPoint("CENTER", 0, 0)
    p:SetScript("OnEnter", function(self)
        local S = BG.state
        if not (S and self.nd and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Addon.TrText(self.nd.name), 1, 1, 1)
        for _, line in ipairs(tipFor(self.nd, S, GetTime())) do GameTooltip:AddLine(Addon.TrText(line), 0.75, 0.78, 0.82) end
        GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    self.pins[i] = p
    return p
end

local function hit(a, b) return a.l < b.r and b.l < a.r and a.b < b.t and b.b < a.t end

-- The text a pin's label shows now, its colour, and the widest text it will show in this state
-- (so a running clock never changes the label's size).
local function labelFor(nd, S, db, now, names)
    if nd.kind == "flag" or nd.kind == "home" then
        local f = S.flags[nd.kind == "flag" and "M" or nd.home]
        if db.captureTimers and S.flagBackAt and f and f.state == "away" and nd.kind == "flag" then
            return BG.Clock(S.flagBackAt - now), "C", "0:00", true
        end
        if names and nd.kind == "home" then return nd.tag, nd.home, nd.tag end
        return nil
    end
    if (nd.assault or nd.contested) and nd.ends and db.captureTimers then
        local text = (nd.loose and "<" or "") .. BG.Clock(nd.ends - now)
        return text, nd.assault or "C", nd.loose and "<0:00" or "0:00", true
    end
    if names and nd.tag then return nd.tag, nd.destroyed and "X" or (nd.owner or "N"), nd.tag end
    return nil
end

-- Paints every pin for the state and finds each label a place that covers no pin and no other label.
function Chart:Refresh(S, now)
    local db = BG.Cfg()
    self:Lay(S)
    local names = self:Names(S)
    self.named = names
    local W, H = self.w, self.h
    local size = math.max(11, math.min(22, math.floor(W / (S.def.style == "siege" and 17 or 13))))
    local spots = {}
    for i, nd in ipairs(S.list) do
        local x, y = self:Spot(nd.x, nd.y)
        spots[i] = { x = math.max(size / 2, math.min(W - size / 2, x)), y = math.max(size / 2, math.min(H - size / 2, y)) }
    end
    -- objectives that sit on top of each other on a small map are nudged apart
    local gap = size + 1
    for _ = 1, 14 do
        local moved
        for i = 1, #spots do
            for j = i + 1, #spots do
                local a, b = spots[i], spots[j]
                local dx, dy = b.x - a.x, b.y - a.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d < gap then
                    if d < 0.01 then dx, dy, d = 1, 0, 1 end
                    local push = (gap - d) / 2
                    a.x, a.y = a.x - dx / d * push, a.y - dy / d * push
                    b.x, b.y = b.x + dx / d * push, b.y + dy / d * push
                    moved = true
                end
            end
        end
        if not moved then break end
        for _, s in ipairs(spots) do
            s.x, s.y = math.max(size / 2, math.min(W - size / 2, s.x)), math.max(size / 2, math.min(H - size / 2, s.y))
        end
    end
    local taken, order = {}, {}
    for i, nd in ipairs(S.list) do
        local p, s = self:Pin(i), spots[i]
        p.nd, p.spot = nd, s
        p:SetSize(size, size)
        p:ClearAllPoints()
        p:SetPoint("CENTER", self.over, "TOPLEFT", s.x, -s.y)
        p.icon:SetTexture(MEDIA .. (ICON[nd.kind] or "node"))
        p.rim:SetTexture(MEDIA .. (ICON[nd.kind] or "node"))
        p.rim:SetSize(size + 3, size + 3)
        local attacked = (nd.assault or nd.contested) and true or false
        local r, g, b = BG.SideColor(nd.destroyed and "X" or (nd.owner or (nd.kind == "home" and nd.home) or "N"))
        local alpha = 1
        if nd.kind == "home" or nd.kind == "flag" then
            local f = S.flags[nd.kind == "flag" and "M" or nd.home]
            if nd.kind == "flag" then r, g, b = BG.SideColor(f and f.state == "held" and f.side or "C") end
            alpha = (f and f.state ~= "home") and 0.35 or 1
        end
        p.icon:SetVertexColor(r, g, b, alpha)
        p.rim:SetAlpha(alpha)
        p.ring:SetSize(size * 1.7, size * 1.7)
        p.sweep:SetSize(size * 1.7, size * 1.7)
        p.ring:SetShown(attacked)
        p.sweep:SetShown(attacked)
        if attacked then
            local ar, ag, ab = BG.SideColor(nd.assault or "C")
            p.ring:SetVertexColor(ar, ag, ab, 1)
            p.ring:SetAlpha(0.5)
            p.sweep:SetVertexColor(ar, ag, ab, 1)
            if not p.spinning then
                p.spin:Play()
                if p.pulse then p.pulse:Play() end
                p.spinning = true
            end
        elseif p.spinning then
            p.spin:Stop()
            if p.pulse then p.pulse:Stop() end
            p.spinning = nil
        end
        p.ruin:SetShown(nd.destroyed and true or false)
        if nd.destroyed then p.ruin:SetVertexColor(BG.SideColor(nd.by or "N")) end
        p:Show()
        taken[#taken + 1] = { l = s.x - size / 2, r = s.x + size / 2, t = s.y + size / 2, b = s.y - size / 2 }
        order[#order + 1] = i
    end
    for i = #S.list + 1, #self.pins do self.pins[i]:Hide() self.pins[i].tag:Hide() self.pins[i].nd = nil end
    -- clocks get first pick of the room
    table.sort(order, function(a, b)
        local ca, cb = S.list[a].ends and 0 or 1, S.list[b].ends and 0 or 1
        if ca ~= cb then return ca < cb end
        return a < b
    end)
    local lh = LABEL + 4
    for _, i in ipairs(order) do
        local p, nd, s = self.pins[i], S.list[i], spots[i]
        local text, side, widest, clock = labelFor(nd, S, db, now, names)
        p.tag:Hide()
        p.clock = nil
        if text then
            local lw = K.TextWidth(widest, LABEL) + 6
            local placed
            for ring = 0, 7 do
                local d = size / 2 + 2 + ring * (lh * 0.75)
                local tries = {
                    { s.x - lw / 2, s.y + d }, { s.x - lw / 2, s.y - d - lh }, { s.x + d, s.y - lh / 2 }, { s.x - d - lw, s.y - lh / 2 },
                    { s.x + d * 0.7, s.y + d * 0.7 }, { s.x - d * 0.7 - lw, s.y + d * 0.7 }, { s.x + d * 0.7, s.y - d * 0.7 - lh }, { s.x - d * 0.7 - lw, s.y - d * 0.7 - lh },
                }
                for _, c in ipairs(tries) do
                    local box = { l = c[1], r = c[1] + lw, b = c[2], t = c[2] + lh }
                    if box.l >= 1 and box.r <= W - 1 and box.b >= 1 and box.t <= H - 1 then
                        local free = true
                        for _, o in ipairs(taken) do if hit(box, o) then free = false break end end
                        if free then placed = box break end
                    end
                end
                if placed then break end
            end
            if placed then
                taken[#taken + 1] = placed
                p.tag:SetSize(lw, lh)
                p.tag:ClearAllPoints()
                p.tag:SetPoint("TOPLEFT", self.over, "TOPLEFT", placed.l, -placed.b)
                p.tag.text:SetText(text)
                local tr, tg, tb = BG.SideColor(side)
                p.tag.text:SetTextColor(tr, tg, tb)
                p.tag.bg:SetVertexColor(0.02, 0.025, 0.03, clock and 0.88 or 0.62)
                p.tag.line:SetShown(clock and true or false)
                p.tag.line:SetVertexColor(tr, tg, tb, 0.9)
                p.tag.box = placed
                p.tag:Show()
                p.clock = (nd.ends or (nd.kind == "flag" and S.flagBackAt)) and true or nil
            end
        end
    end
    self:Units(S)
    self:Tick(S, now)
end

---------------------------------------------------------------- team mates and flags
-- the list for each group size is made once: the map asks for it several times a second
local unitLists = {}
local function groupUnits()
    local n = Ask(GetNumGroupMembers) or 0
    local raid = Ask(IsInRaid) and true or false
    local count = raid and math.min(40, n) or math.min(4, math.max(0, n - 1))
    local key = (raid and "raid" or "party") .. count
    local list = unitLists[key]
    if not list then
        list = {}
        for i = 1, count do list[#list + 1] = (raid and "raid" or "party") .. i end
        unitLists[key] = list
    end
    return list
end

-- Team mates are handed to the client to draw (it knows where they are without telling us); when it
-- has no such frame, their positions are read and the dots are ours.
function Chart:Units(S)
    local db = BG.Cfg()
    local want = db.teamDots and not S.preview and self.mapID
    if self.client == nil then
        local ok, f = pcall(CreateFrame, "UnitPositionFrame", nil, self.canvas)
        if ok and f and type(f.AddUnit) == "function" and type(f.ClearUnits) == "function" and type(f.FinalizeUnits) == "function" then
            f:SetAllPoints(self.canvas)
            self.client = f
        else
            if ok and f and f.Hide then f:Hide() end
            self.client = false
        end
    end
    local f = self.client
    if not f then return end
    f:SetShown(want and true or false)
    if not want then return end
    local dot = math.max(7, math.floor(self.w / 28))
    if S.def.team > 20 then dot = math.max(6, dot - 2) end
    local drawn = pcall(function()
        if f.SetUiMapID then f:SetUiMapID(self.mapID) end
        f:ClearUnits()
        for _, unit in ipairs(groupUnits()) do
            if Ask(UnitExists, unit) and not Ask(UnitIsUnit, unit, "player") then
                local _, class = Ask(UnitClass, unit)
                local r, g, b = BG.ClassColor(plain(class) and class or nil)
                f:AddUnit(unit, MEDIA .. "dot", dot, dot, r, g, b, 1, 2, false)
            end
        end
        f:AddUnit("player", MEDIA .. "you", dot + 8, dot + 8, 1, 1, 1, 1, 7, true)
        f:FinalizeUnits()
    end)
    if not drawn then
        f:Hide()
        self.client = false
    end
end

local function mark(self, i)
    local t = self.marks[i]
    if not t then
        t = self.over:CreateTexture(nil, "OVERLAY")
        self.marks[i] = t
    end
    return t
end

-- Runs a few times a second while the HUD is up: clocks, carried flags, and our own dots when the
-- client isn't drawing them.
function Chart:Tick(S, now)
    local db = BG.Cfg()
    for i = 1, #S.list do
        local p = self.pins[i]
        if p and p.clock and p.tag:IsShown() then
            local text = labelFor(p.nd, S, db, now, self.named)
            if text then p.tag.text:SetText(text) end
        end
    end
    local used = 0
    local size = math.max(12, math.floor(self.w / 14))
    local function put(x, y, tex, r, g, b, sz, turn, name)
        if not (type(x) == "number" and type(y) == "number" and plain(x) and plain(y)) then return end
        local px, py = self:Spot(x, y)
        if px < 0 or px > self.w or py < 0 or py > self.h then return end
        used = used + 1
        local t = mark(self, used)
        t:SetTexture(MEDIA .. tex)
        t:SetSize(sz, sz)
        t:SetVertexColor(r, g, b, 1)
        t:ClearAllPoints()
        t:SetPoint("CENTER", self.over, "TOPLEFT", px, -py)
        if t.SetRotation then t:SetRotation(turn or 0) end
        t.x, t.y, t.name, t.reach = px, py, name, sz / 2 + 2
        t:Show()
    end
    if db.flagsOnMap and S.def.flag then
        if S.preview then
            for _, f in pairs(S.flags) do
                if f.state == "held" and f.px then put(f.px, f.py, "flag", f.r, f.g, f.b, size) end
            end
        elseif self.mapID then
            local n = Ask(GetNumBattlefieldFlagPositions) or 0
            for i = 1, math.min(4, type(n) == "number" and n or 0) do
                local x, y, token = nil, nil, nil
                if C_PvP and C_PvP.GetBattlefieldFlagPosition then x, y, token = Ask(C_PvP.GetBattlefieldFlagPosition, i, self.mapID) end
                if type(x) == "number" and type(y) == "number" and plain(y) and (x ~= 0 or y ~= 0) then
                    local low = BG.Lower(token)
                    local side = (low:find("alliance", 1, true) and "A") or (low:find("horde", 1, true) and "H") or "C"
                    local r, g, b = BG.SideColor(side)
                    put(x, y, "flag", r, g, b, size)
                end
            end
        end
    end
    if db.teamDots and (S.preview or self.client == false) then
        local dot = math.max(7, math.floor(self.w / 28))
        if S.preview then
            for _, d in ipairs(S.dots or {}) do
                local r, g, b = BG.ClassColor(d[3])
                put(d[1], d[2], d[4] and "you" or "dot", d[4] and 1 or r, d[4] and 1 or g, d[4] and 1 or b, d[4] and dot + 8 or dot, d[4] and 0.6 or 0, d[5])
            end
        elseif self.mapID and C_Map and C_Map.GetPlayerMapPosition then
            for _, unit in ipairs(groupUnits()) do
                if not Ask(UnitIsUnit, unit, "player") then
                    local pos = Ask(C_Map.GetPlayerMapPosition, self.mapID, unit)
                    if type(pos) == "table" and pos.GetXY then
                        local x, y = Ask(pos.GetXY, pos)
                        local _, class = Ask(UnitClass, unit)
                        local r, g, b = BG.ClassColor(plain(class) and class or nil)
                        put(x, y, "dot", r, g, b, dot, 0, Ask(UnitName, unit))
                    end
                end
            end
            local pos = Ask(C_Map.GetPlayerMapPosition, self.mapID, "player")
            if type(pos) == "table" and pos.GetXY then
                local x, y = Ask(pos.GetXY, pos)
                put(x, y, "you", 1, 1, 1, dot + 8, Ask(GetPlayerFacing) or 0)
            end
        end
    end
    for i = used + 1, #self.marks do self.marks[i]:Hide() end
    self.used = used
end

function Chart:Clear()
    for _, p in ipairs(self.pins) do
        p:Hide() p.tag:Hide()
        if p.spinning then
            p.spin:Stop()
            if p.pulse then p.pulse:Stop() end
            p.spinning = nil
        end
        p.nd = nil
    end
    for _, t in ipairs(self.marks) do t:Hide() end
    if self.client then self.client:Hide() end
    self.laid = nil
end

-- The team mates under the mouse, for the hover text (only asked while the mouse is on the map).
function Chart:Hover()
    local f = self.client
    local names = {}
    if not (f and f:IsShown() and f.GetMouseOverUnits) then
        -- our own dots: the ones the cursor is on
        local cx, cy = GetCursorPosition()
        local scale, left, top = self.over:GetEffectiveScale(), self.over:GetLeft(), self.over:GetTop()
        if not (cx and left and top and scale and scale > 0) then return nil end
        local mx, my = cx / scale - left, top - cy / scale
        for i = 1, self.used or 0 do
            local t = self.marks[i]
            if t.name and math.abs(t.x - mx) <= t.reach and math.abs(t.y - my) <= t.reach then names[#names + 1] = t.name end
        end
        return #names > 0 and names or nil
    end
    local ok = pcall(function()
        for _, unit in ipairs({ f:GetMouseOverUnits() }) do
            local name = Ask(UnitName, unit)
            if name and not Ask(UnitIsUnit, unit, "player") then names[#names + 1] = name end
        end
    end)
    return ok and #names > 0 and names or nil
end
