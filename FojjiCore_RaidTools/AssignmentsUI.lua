local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end
local AM = Addon.Assignments
if not AM then return end

local K
local function kit() K = K or Addon.UIKit; return K end
local function trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local TEX = "Interface\\AddOns\\FojjiCore\\textures\\DungeonJournal\\"
local MAX_ZOOM = 8

local function classHex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
end

local ROLE_ICON = { Tank = "role-tank", Healer = "role-healer", Melee = "role-damage", Ranged = "role-damage" }
local ROLE_TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"

local function fadeIn(frame, dur)
    if not frame.CreateAnimationGroup then return end
    if not frame.fadeIn then
        local g = frame:CreateAnimationGroup()
        local a = g:CreateAnimation("Alpha")
        a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(dur); a:SetSmoothing("OUT")
        frame.fadeIn = g
    end
    frame.fadeIn:Stop()
    frame.fadeIn:Play()
end

local function makeToken(p)
    p.back = p:CreateTexture(nil, "BACKGROUND")
    p.back:SetPoint("CENTER")
    p.back:SetTexture(TEX .. "ui-disc", nil, nil, "TRILINEAR")
    p.back:SetVertexColor(0, 0, 0, 0.9)
    p.rim = p:CreateTexture(nil, "BORDER")
    p.rim:SetPoint("CENTER")
    p.rim:SetTexture(TEX .. "ui-disc", nil, nil, "TRILINEAR")
    p.core = p:CreateTexture(nil, "ARTWORK", nil, 1)
    p.core:SetPoint("CENTER")
    p.core:SetTexture(TEX .. "ui-disc", nil, nil, "TRILINEAR")
    p.core:Hide()
    p.face = p:CreateTexture(nil, "ARTWORK", nil, 2)
    p.face:SetPoint("CENTER")
    if p.CreateMaskTexture and p.face.AddMaskTexture then
        p.mask = p:CreateMaskTexture()
        p.mask:SetTexture(TEX .. "ui-discmask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        p.mask:SetAllPoints(p.face)
        p.face:AddMaskTexture(p.mask)
    end
end

local SIGN_COLOR = {
    aoe = { 1.00, 0.55, 0.20 }, warn = { 1.00, 0.85, 0.25 }, heal = { 0.35, 0.90, 0.45 }, shield = { 0.40, 0.62, 1.00 },
    swords = { 1.00, 0.40, 0.35 }, eye = { 0.72, 0.50, 1.00 }, flag = { 0.90, 0.92, 0.96 }, arrow = { 0.60, 0.85, 0.95 }, question = { 0.75, 0.77, 0.82 },
}

local function paintBadge(p, r, g, b, glyph, size)
    p.back:SetSize(size, size); p.back:Show()
    p.rim:SetSize(size - 4, size - 4); p.rim:SetVertexColor(r, g, b, 1); p.rim:Show()
    p.core:SetSize(size - 8, size - 8); p.core:SetVertexColor(r * 0.28, g * 0.28, b * 0.28, 1); p.core:Show()
    p.face:SetSize(size - 13, size - 13)
    p.face:SetTexture(glyph, nil, nil, "TRILINEAR")
    p.face:SetTexCoord(0, 1, 0, 1)
    p.face:SetVertexColor(1, 1, 1, 1)
    p.face:Show()
end

local function paintToken(p, value, size)
    local label, r, g, b, class = AM.TokenLook(value)
    p.core:Hide()
    p.back:SetSize(size, size); p.back:Show()
    p.rim:SetSize(size - 4, size - 4); p.rim:SetVertexColor(r, g, b, 1); p.rim:Show()
    local c = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    local role = ROLE_ICON[value or ""]
    p.face:SetSize(size - 8, size - 8)
    if c then
        local ix, iy = (c[2] - c[1]) * 0.1, (c[4] - c[3]) * 0.1
        p.face:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
        p.face:SetTexCoord(c[1] + ix, c[2] - ix, c[3] + iy, c[4] - iy)
        p.face:SetVertexColor(1, 1, 1, 1)
        p.face:Show()
    elseif role then
        paintBadge(p, r, g, b, ROLE_TEX .. role, size)
    else
        p.face:Hide()
    end
    return label, r, g, b
end

local Board = {}
Board.__index = Board
AM.Board = Board

function AM.NewBoard(parent)
    kit()
    local self = setmetatable({}, Board)
    local vp = CreateFrame("Frame", nil, parent)
    vp:SetClipsChildren(true)
    vp:EnableMouse(true)
    vp:EnableMouseWheel(true)
    K.Surface(vp, "field", 1, "borderDim")
    local canvas = CreateFrame("Frame", nil, vp)
    canvas:SetSize(1002, 668)
    canvas:SetPoint("TOPLEFT")
    local art = CreateFrame("Frame", nil, canvas); art:SetAllPoints()
    local ink = CreateFrame("Frame", nil, canvas); ink:SetAllPoints(); ink:SetFrameLevel(art:GetFrameLevel() + 2)
    local pins = CreateFrame("Frame", nil, canvas); pins:SetAllPoints(); pins:SetFrameLevel(art:GetFrameLevel() + 4)
    self.vp, self.canvas, self.art, self.ink, self.pins = vp, canvas, art, ink, pins
    self.W, self.H = 1002, 668
    self.zoom, self.ox, self.oy = 1, 0, 0
    self.tiles, self.lines, self.pinPool, self.used = {}, {}, {}, {}
    self.dots, self.smooth = {}, setmetatable({}, { __mode = "k" })
    self.tool, self.stamp = "view", 8
    self.style = { L = { c = 1, w = 3 }, A = { c = 1 }, C = { c = 1 }, T = { c = 8 }, M = {}, P = {} }
    self.undo = {}
    self.bounds = setmetatable({}, { __mode = "k" })
    self.empty = K.T(vp, 13, "dim", "CENTER")
    self.empty:SetPoint("CENTER")
    self.empty:SetText("No map art here - you can still draw.")
    self.empty:Hide()

    vp:SetScript("OnSizeChanged", function()
        local pv = self.pendingView
        if pv and (vp:GetWidth() or 0) > 2 then self.pendingView = nil; self:SetView(pv[1], pv[2], pv[3]) else self:Layout() end
    end)
    vp:SetScript("OnMouseWheel", function(_, d) self:ZoomAtCursor(d > 0 and 1.25 or 0.8) end)
    vp:SetScript("OnMouseDown", function(_, button) self:Press(button) end)
    vp:SetScript("OnMouseUp", function(_, button) self:Release(button) end)
    vp:SetScript("OnHide", function() self:Release() end)
    return self
end

function Board:SetMap(mapID, picture)
    if mapID ~= self.mapID or picture ~= self.shownPicture then fadeIn(self.art, 0.25) end
    self.mapID = mapID
    self.shownPicture = picture
    for _, t in ipairs(self.tiles) do t:Hide() end
    if self.picture then self.picture:Hide() end
    local W, H, list, cols, tw, th = 1002, 668
    if picture then
        W, H = picture.w, picture.h
        local t = self.picture
        if not t then t = self.art:CreateTexture(nil, "ARTWORK"); t:SetAllPoints(self.art); self.picture = t end
        t:SetTexture(picture.file)
        t:SetTexCoord(0, 1, 0, picture.bottom or 1)
        t:Show()
    elseif mapID and C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayerTextures then
        local ok, layers = pcall(C_Map.GetMapArtLayers, mapID)
        local layer = ok and type(layers) == "table" and layers[1]
        local ok2, tiles = pcall(C_Map.GetMapArtLayerTextures, mapID, 1)
        if layer and ok2 and type(tiles) == "table" and #tiles > 0 then
            W, H = layer.layerWidth or W, layer.layerHeight or H
            tw, th = layer.tileWidth or 256, layer.tileHeight or 256
            cols = math.max(1, math.ceil(W / tw))
            list = tiles
        end
    end
    self.W, self.H = W, H
    self.canvas:SetSize(W, H)
    if list then
        for i, file in ipairs(list) do
            local t = self.tiles[i]
            if not t then t = self.art:CreateTexture(nil, "ARTWORK"); self.tiles[i] = t end
            t:SetTexture(file)
            t:SetSize(tw, th)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", self.art, "TOPLEFT", ((i - 1) % cols) * tw, -math.floor((i - 1) / cols) * th)
            t:Show()
        end
    end
    self.empty:SetShown(not (list or picture))
    self.hasArt = (list or picture) ~= nil
end

function Board:Base()
    local vw, vh = self.vp:GetWidth() or 1, self.vp:GetHeight() or 1
    if vw < 2 or vh < 2 then return 1 end
    return math.min(vw / self.W, vh / self.H)
end

function Board:Clamp()
    local vw, vh = self.vp:GetWidth() or 1, self.vp:GetHeight() or 1
    local s = self:Base() * self.zoom
    local cw, ch = self.W * s, self.H * s
    if cw <= vw then self.ox = (vw - cw) / 2 else self.ox = math.max(vw - cw, math.min(0, self.ox)) end
    if ch <= vh then self.oy = (vh - ch) / 2 else self.oy = math.max(vh - ch, math.min(0, self.oy)) end
end

function Board:Place()
    self:Clamp()
    local s = self:Base() * self.zoom
    self.canvas:SetScale(math.max(0.01, s))
    self.canvas:ClearAllPoints()
    self.canvas:SetPoint("TOPLEFT", self.vp, "TOPLEFT", self.ox / s, -self.oy / s)
end

function Board:Layout()
    self:Place()
    self:Draw()
end

function Board:SetView(z, cx, cy)
    self.zoom = math.max(1, math.min(MAX_ZOOM, z or 1))
    local vw, vh = self.vp:GetWidth() or 1, self.vp:GetHeight() or 1
    if vw < 2 or vh < 2 then self.pendingView = { z, cx, cy } return end
    local s = self:Base() * self.zoom
    self.ox = vw / 2 - (cx or 0.5) * self.W * s
    self.oy = vh / 2 - (cy or 0.5) * self.H * s
    self:Layout()
end

function Board:View()
    local vw, vh = self.vp:GetWidth() or 1, self.vp:GetHeight() or 1
    local s = self:Base() * self.zoom
    return self.zoom, (vw / 2 - self.ox) / (self.W * s), (vh / 2 - self.oy) / (self.H * s)
end

local function cursorIn(frame)
    local x, y = GetCursorPosition()
    local es = frame:GetEffectiveScale()
    return x / es, y / es
end

function Board:Cursor()
    local x, y = cursorIn(self.canvas)
    local l, t = self.canvas:GetLeft(), self.canvas:GetTop()
    if not l then return 0.5, 0.5 end
    return (x - l) / self.W, (t - y) / self.H
end

function Board:ZoomAtCursor(f)
    local nx, ny = self:Cursor()
    local z = math.max(1, math.min(MAX_ZOOM, self.zoom * f))
    if z == self.zoom then return end
    local x, y = cursorIn(self.vp)
    local cx, cy = x - self.vp:GetLeft(), self.vp:GetTop() - y
    self.zoom = z
    local s = self:Base() * z
    self.ox, self.oy = cx - nx * self.W * s, cy - ny * self.H * s
    self:Layout()
    if self.onView then self.onView() end
end

function Board:SetPlan(plan)
    self.plan = plan
    self.undo = {}
    self:Select(nil)
    self:Draw()
end

function Board:Select(it)
    if it == self.selected then return end
    self.selected = it
    if self.onSelect then self.onSelect(it) end
end

function Board:Holds(it)
    for _, other in ipairs(self.plan and self.plan.items or {}) do if other == it then return true end end
    return false
end

function Board:Edit(it, fields)
    if not (it and self.plan) then return end
    local before, any = {}, false
    for k, v in pairs(fields) do
        if it[k] == nil then before[k] = false else before[k] = it[k] end
        if it[k] ~= v then any = true end
        it[k] = v
    end
    if not any then return end
    self:Commit({ "edit", it, before })
    self:Draw()
    if self.onSelect then self.onSelect(self.selected) end
end

function Board:SizeOf(it)
    if it.t == "L" then return (it.w or 3) / 3 end
    if it.t == "C" then return nil end
    return tonumber(it.z) or 1
end

function Board:Resize(it, dir)
    if not it then return end
    if it.t == "L" then
        self:Edit(it, { w = math.max(1, math.min(12, (it.w or 3) + dir)) })
    elseif it.t == "C" then
        self:Edit(it, { r = math.max(0.006, math.min(0.6, it.r * (dir > 0 and 1.15 or 1 / 1.15))) })
    else
        local z = math.floor(((tonumber(it.z) or 1) + dir * 0.2) * 10 + 0.5) / 10
        self:Edit(it, { z = math.max(0.6, math.min(3, z)) })
    end
end

function Board:Load(items)
    if not (self.plan and items) then return end
    local old = self.plan.items
    self.plan.items = items
    self:Select(nil)
    self:Commit({ "clear", old })
    self:Draw()
end

local function color(i) local c = AM.COLORS[i or 1] or AM.COLORS[1]; return c[1], c[2], c[3] end

function Board:Line(x1, y1, x2, y2, r, g, b, a, w, plain)
    if not plain then self:Line(x1, y1, x2, y2, 0, 0, 0, 0.85, (w or 3) + 2.5, "rim") end
    local n = self.lineN + 1
    self.lineN = n
    local l = self.lines[n]
    if not l then l = self.ink:CreateLine(nil, "ARTWORK"); self.lines[n] = l end
    l:SetDrawLayer("ARTWORK", (plain == "rim" and 0) or (plain and -2) or 2)
    l:SetColorTexture(r, g, b, a or 1)
    l:SetThickness(math.max(1, (w or 3) / self.zoom / math.max(0.2, self:Base())))
    l:SetStartPoint("TOPLEFT", self.ink, x1 * self.W, -y1 * self.H)
    l:SetEndPoint("TOPLEFT", self.ink, x2 * self.W, -y2 * self.H)
    l:Show()
    return l
end

function Board:Dot(x, y, r, g, b, a, w, plain)
    if not plain then self:Dot(x, y, 0, 0, 0, 0.85, (w or 3) + 2.5, "rim") end
    local n = self.dotN + 1
    self.dotN = n
    local d = self.dots[n]
    if not d then
        d = self.ink:CreateTexture(nil, "ARTWORK")
        d:SetTexture(TEX .. "ui-disc", nil, nil, "TRILINEAR")
        self.dots[n] = d
    end
    d:SetDrawLayer("ARTWORK", (plain == "rim" and 1) or (plain and -1) or 3)
    d:SetVertexColor(r, g, b, a or 1)
    local size = math.max(1, (w or 3) / self.zoom / math.max(0.2, self:Base())) * 1.03
    d:SetSize(size, size)
    d:ClearAllPoints()
    d:SetPoint("CENTER", self.ink, "TOPLEFT", x * self.W, -y * self.H)
    d:Show()
end

local function chaikin(p)
    local n = #p
    local out = { p[1], p[2] }
    for i = 1, n - 3, 2 do
        local ax, ay, bx, by = p[i], p[i + 1], p[i + 2], p[i + 3]
        out[#out + 1] = ax * 0.75 + bx * 0.25
        out[#out + 1] = ay * 0.75 + by * 0.25
        out[#out + 1] = ax * 0.25 + bx * 0.75
        out[#out + 1] = ay * 0.25 + by * 0.75
    end
    out[#out + 1] = p[n - 1]
    out[#out + 1] = p[n]
    return out
end

function Board:Smooth(it)
    local p = it.p
    if #p < 6 or #p > 400 then return p end
    local c = self.smooth[it]
    if c and c.src == p and c.n == #p and c.x == p[1] and c.y == p[2] and c.ex == p[#p - 1] and c.ey == p[#p] then return c.out end
    local out = chaikin(chaikin(p))
    self.smooth[it] = { src = p, n = #p, x = p[1], y = p[2], ex = p[#p - 1], ey = p[#p], out = out }
    return out
end

function Board:Path(p, r, g, b, a, w, plain)
    local n = #p
    if n < 4 then return end
    local W, H = self.W, self.H
    self:Dot(p[1], p[2], r, g, b, a, w, plain)
    for i = 1, n - 3, 2 do
        self:Line(p[i], p[i + 1], p[i + 2], p[i + 3], r, g, b, a, w, plain)
        if i + 5 <= n then
            local ax, ay = (p[i + 2] - p[i]) * W, (p[i + 3] - p[i + 1]) * H
            local bx, by = (p[i + 4] - p[i + 2]) * W, (p[i + 5] - p[i + 3]) * H
            local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
            if la > 0 and lb > 0 and (ax * bx + ay * by) / (la * lb) < 0.985 then
                self:Dot(p[i + 2], p[i + 3], r, g, b, a, w, plain)
            end
        end
    end
    self:Dot(p[n - 1], p[n], r, g, b, a, w, plain)
end

function Board:Pin()
    local n = self.pinN + 1
    self.pinN = n
    local p = self.pinPool[n]
    if not p then
        p = CreateFrame("Frame", nil, self.pins)
        p.tex = p:CreateTexture(nil, "ARTWORK")
        p.tex:SetPoint("CENTER")
        p.ring = p:CreateTexture(nil, "BORDER")
        p.ring:SetPoint("CENTER")
        p.text = K.T(p, 12, "white", "CENTER", true)
        p.sub = K.T(p, 10, "dim", "CENTER", true)
        makeToken(p)
        if p.CreateAnimationGroup then
            local g = p:CreateAnimationGroup()
            local sc = g:CreateAnimation("Scale")
            if sc.SetScaleFrom then sc:SetScaleFrom(1.7, 1.7); sc:SetScaleTo(1, 1) end
            sc:SetDuration(0.18); sc:SetSmoothing("OUT")
            local al = g:CreateAnimation("Alpha")
            al:SetFromAlpha(0); al:SetToAlpha(1); al:SetDuration(0.12)
            p.pop = g
        end
        self.pinPool[n] = p
    end
    p.back:Hide(); p.rim:Hide(); p.face:Hide(); p.core:Hide()
    p:SetScale(1 / (self.zoom * math.max(0.2, self:Base())))
    p.tex:Show(); p.ring:Hide(); p.text:SetText(""); p.sub:SetText("")
    K.setFont(p.text, 12)
    if p.sel then p.sel:Hide() end
    if p.beam then p.beam:Hide(); p.pad:Hide() end
    p.tex:SetVertexColor(1, 1, 1, 1); p.tex:SetTexCoord(0, 1, 0, 1)
    p:Show()
    return p
end

function Board:Mark(p, it, hw, hh)
    self.bounds[it] = { hw, hh }
    if it ~= self.selected then return end
    if not p.sel then
        p.sel = CreateFrame("Frame", nil, p)
        K.Border(p.sel, "white")
    end
    p.sel:ClearAllPoints()
    p.sel:SetPoint("CENTER", p, "CENTER", 0, 0)
    p.sel:SetSize(hw * 2 + 10, hh * 2 + 10)
    p.sel:Show()
end

function Board:PlacePin(p, x, y, size)
    local k = self.zoom * math.max(0.2, self:Base())
    p:SetSize(size, size)
    p:ClearAllPoints()
    p:SetPoint("CENTER", self.pins, "TOPLEFT", x * self.W * k, -y * self.H * k)
end

function Board:DrawItem(it, halo)
    local z = tonumber(it.z) or 1
    if it == self.selected and not halo and (it.t == "L" or it.t == "A" or it.t == "C") then self:DrawItem(it, true) end
    local function line(x1, y1, x2, y2, r, g, b, a, w)
        if halo then self:Line(x1, y1, x2, y2, 1, 1, 1, 0.55, w + 5, true) else self:Line(x1, y1, x2, y2, r, g, b, a, w) end
    end
    if it.t == "L" then
        local r, g, b = color(it.c)
        local w = (it.w or 3) * 1.4
        local pts = it == self.live and it.p or self:Smooth(it)
        if halo then self:Path(pts, 1, 1, 1, 0.55, w + 5, true) else self:Path(pts, r, g, b, 1, w) end
    elseif it.t == "A" then
        local r, g, b = color(it.c)
        local x1, y1, x2, y2 = it.p[1], it.p[2], it.p[3], it.p[4]
        line(x1, y1, x2, y2, r, g, b, 1, 4 * z)
        if halo then
            self:Dot(x1, y1, 1, 1, 1, 0.55, 4 * z + 5, true); self:Dot(x2, y2, 1, 1, 1, 0.55, 4 * z + 5, true)
        else
            self:Dot(x1, y1, r, g, b, 1, 4 * z); self:Dot(x2, y2, r, g, b, 1, 4 * z)
        end
        local dx, dy = (x2 - x1) * self.W, (y2 - y1) * self.H
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 1 then
            local head = 16 * (0.6 + 0.4 * z) / self.zoom / math.max(0.2, self:Base())
            local ux, uy = dx / len, dy / len
            for _, side in ipairs({ 1, -1 }) do
                local hx = x2 * self.W - head * (ux * 0.85 - uy * 0.5 * side)
                local hy = y2 * self.H - head * (uy * 0.85 + ux * 0.5 * side)
                line(x2, y2, hx / self.W, hy / self.H, r, g, b, 1, 4 * z)
                if halo then self:Dot(hx / self.W, hy / self.H, 1, 1, 1, 0.55, 4 * z + 5, true) else self:Dot(hx / self.W, hy / self.H, r, g, b, 1, 4 * z) end
            end
        end
    elseif it.t == "C" then
        local r, g, b = color(it.c)
        local seg = 64
        local rx = it.r
        local ry = it.r * self.W / self.H
        local px, py
        for i = 0, seg do
            local a = i / seg * math.pi * 2
            local x, y = it.x + math.cos(a) * rx, it.y + math.sin(a) * ry
            if px then line(px, py, x, y, r, g, b, 1, 3) end
            px, py = x, y
        end
    elseif it.t == "M" then
        local p = self:Pin()
        local sign = SIGN_COLOR[it.i]
        local world = AM.WorldMark(it.i)
        if world then
            local c = AM.WORLD_COLOR[world]
            if not p.beam then
                p.beam = p:CreateTexture(nil, "BACKGROUND", nil, 1)
                p.beam:SetTexture("Interface\\Buttons\\WHITE8x8")
                p.pad = p:CreateTexture(nil, "BACKGROUND", nil, 0)
                p.pad:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft", nil, nil, "TRILINEAR")
            end
            p.beam:ClearAllPoints()
            p.beam:SetPoint("BOTTOM", p, "CENTER", 0, -2)
            p.beam:SetSize(16 * z, 52 * z)
            if not (p.beam.SetGradient and CreateColor and pcall(p.beam.SetGradient, p.beam, "VERTICAL", CreateColor(c[1], c[2], c[3], 0.85), CreateColor(c[1], c[2], c[3], 0))) then
                p.beam:SetVertexColor(c[1], c[2], c[3], 0.4)
            end
            p.beam:Show()
            p.pad:ClearAllPoints()
            p.pad:SetPoint("CENTER", p, "CENTER", 0, -4 * z)
            p.pad:SetSize(40 * z, 18 * z)
            p.pad:SetVertexColor(c[1], c[2], c[3], 0.6)
            p.pad:Show()
            p.tex:SetTexture(AM.StampTexture(it.i), nil, nil, "TRILINEAR")
            p.tex:SetSize(24 * z, 24 * z)
        elseif sign then
            p.tex:Hide()
            paintBadge(p, sign[1], sign[2], sign[3], AM.StampTexture(it.i), 30 * z)
        else
            p.tex:SetTexture(AM.StampTexture(it.i), nil, nil, "TRILINEAR")
            p.tex:SetSize(26 * z, 26 * z)
        end
        self:PlacePin(p, it.x, it.y, 30 * z)
        self:Mark(p, it, 15 * z, 15 * z)
        self:Pop(p, it)
    elseif it.t == "T" then
        if it == self.editing then return end
        local p = self:Pin()
        p.tex:Hide()
        p.text:ClearAllPoints(); p.text:SetPoint("CENTER")
        local size = AM.TEXT_SIZE * z
        K.setFont(p.text, size)
        p.text:SetText(it.s or "")
        p.text:SetTextColor(color(it.c))
        self:PlacePin(p, it.x, it.y, 20)
        self:Mark(p, it, math.max(10, (tonumber(p.text:GetStringWidth()) or 20) / 2), size / 2)
        self:Pop(p, it)
    elseif it.t == "P" then
        local p = self:Pin()
        p.tex:Hide()
        local label, r, g, b = paintToken(p, it.s, 28 * z)
        p.text:ClearAllPoints(); p.text:SetPoint("TOP", p, "BOTTOM", 0, -1)
        p.text:SetText(label)
        p.text:SetTextColor(r, g, b)
        if it.l and it.l ~= "" then
            p.sub:ClearAllPoints(); p.sub:SetPoint("TOP", p.text, "BOTTOM", 0, -1)
            p.sub:SetText(it.l)
        end
        self:PlacePin(p, it.x, it.y, 28 * z)
        self:Mark(p, it, 14 * z, 14 * z)
        self:Pop(p, it)
    end
end

function Board:Pop(p, it)
    if it ~= self.popItem then return end
    self.popItem = nil
    if p.pop then p.pop:Stop(); p.pop:Play() end
end

function Board:Draw()
    if not K then return end
    self.lineN, self.pinN, self.dotN = 0, 0, 0
    local plan = self.plan
    if plan then for _, it in ipairs(plan.items) do self:DrawItem(it) end end
    if self.live then self:DrawItem(self.live) end
    for _, b in ipairs(self.bosses or {}) do
        if b.mapID == self.mapID and b.x then
            local p = self:Pin()
            p.tex:SetTexture(TEX .. "mark-skull")
            p.tex:SetSize(18, 18)
            p.tex:SetVertexColor(1, 0.85, 0.4, b == self.boss and 1 or 0.55)
            p.text:ClearAllPoints(); p.text:SetPoint("TOP", p, "BOTTOM", 0, 1)
            p.text:SetText(b == self.boss and b.name or "")
            p.text:SetTextColor(1, 0.85, 0.4)
            self:PlacePin(p, b.x, b.y, 18)
        end
    end
    for i = self.lineN + 1, #self.lines do self.lines[i]:Hide() end
    for i = self.dotN + 1, #self.dots do self.dots[i]:Hide() end
    for i = self.pinN + 1, #self.pinPool do self.pinPool[i]:Hide() end
end

function AM.ClassOfName(name)
    local d = AM.DB()
    d.classes = d.classes or {}
    local want = (strsplit("-", name or "")):lower()
    if want == "" then return end
    local function try(unit)
        if not UnitExists(unit) then return end
        local n = UnitName(unit)
        if type(n) ~= "string" or (issecretvalue and issecretvalue(n)) then return end
        n = n:lower()
        if n == want or n:match("^(%S+)") == want or want:match("^(%S+)") == n then
            local _, class = UnitClass(unit)
            return class
        end
    end
    local class
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do class = class or try("raid" .. i) end
    else
        for _, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do class = class or try(u) end
    end
    if class then d.classes[want] = class end
    return class or d.classes[want]
end

function AM.TokenLook(s)
    s = s or ""
    local role = AM.ROLE_TOKENS[s]
    if role then return s, role[1], role[2], role[3] end
    local GS = Addon.GroupSetups
    local cls = GS and GS.ClassOf and GS.ClassOf(s)
    if cls then
        local r, g, b = classHex(cls)
        return s, r or 1, g or 1, b or 1, cls
    end
    local name = (GS and GS.KeyName and GS:KeyName(s)) or s
    local label = name ~= s and (s .. " " .. name) or s
    if GS and GS.Roster and IsInRaid() then
        local u = GS:Resolve(GS:Roster(), name)
        if u then
            local r, g, b = classHex(u.class)
            if r then return label, r, g, b, u.class end
        end
    end
    local known = AM.ClassOfName(name)
    local r, g, b = classHex(known)
    if r then return label, r, g, b, known end
    return label, 0.92, 0.92, 0.95
end

local function dist2(ax, ay, bx, by) return (ax - bx) ^ 2 + (ay - by) ^ 2 end
local function segDist2(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local l = dx * dx + dy * dy
    local t = l > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / l)) or 0
    return dist2(px, py, ax + t * dx, ay + t * dy)
end

function Board:Hit()
    local plan = self.plan
    if not plan then return end
    local x, y = self:Cursor()
    local px, py = x * self.W, y * self.H
    local tol = (12 / self.zoom / math.max(0.2, self:Base())) ^ 2
    for i = #plan.items, 1, -1 do
        local it = plan.items[i]
        if it.t == "M" or it.t == "T" or it.t == "P" then
            local bd = self.bounds[it]
            local k = self.zoom * math.max(0.2, self:Base())
            local hw, hh = ((bd and bd[1] or 14) + 5) / k, ((bd and bd[2] or 14) + 5) / k
            if math.abs(px - it.x * self.W) <= hw and math.abs(py - it.y * self.H) <= hh then return it, i end
        elseif it.t == "C" then
            local d = math.sqrt(dist2(px, py, it.x * self.W, it.y * self.H))
            if math.abs(d - it.r * self.W) <= math.sqrt(tol) or d <= it.r * self.W * 0.3 then return it, i end
        elseif it.t == "L" or it.t == "A" then
            for k = 1, #it.p - 3, 2 do
                if segDist2(px, py, it.p[k] * self.W, it.p[k + 1] * self.H, it.p[k + 2] * self.W, it.p[k + 3] * self.H) <= tol then return it, i end
            end
        end
    end
end

function Board:Commit(op)
    local plan = self.plan
    if not plan then return end
    if op then
        self.undo[#self.undo + 1] = op
        if #self.undo > 60 then table.remove(self.undo, 1) end
    end
    plan.rev = (plan.rev or 0) + 1
    plan.t = time()
    plan.by = UnitName("player")
    AM.Changed(plan)
end

function Board:Add(it)
    if not self.plan then return end
    local items = self.plan.items
    items[#items + 1] = it
    if it.t == "P" or it.t == "M" then self.popItem = it end
    self:Commit({ "add", it })
    self:Draw()
end

function Board:Remove(it, i)
    if not i then
        for k, other in ipairs(self.plan.items) do if other == it then i = k end end
        if not i then return end
    end
    if it == self.selected then self:Select(nil) end
    table.remove(self.plan.items, i)
    self:Commit({ "del", it, i })
    self:Draw()
end

function Board:Undo()
    local op = table.remove(self.undo)
    if not op or not self.plan then return end
    local items = self.plan.items
    if op[1] == "add" then
        for i = #items, 1, -1 do if items[i] == op[2] then table.remove(items, i) break end end
    elseif op[1] == "del" then
        table.insert(items, math.min(op[3], #items + 1), op[2])
    elseif op[1] == "move" then
        local it = op[2]
        if it.p then it.p = op[3] else it.x, it.y = op[3][1], op[3][2] end
    elseif op[1] == "clear" then
        self.plan.items = op[2]
    elseif op[1] == "edit" then
        for k, v in pairs(op[3]) do
            if v == false then op[2][k] = nil else op[2][k] = v end
        end
    end
    if self.selected and not self:Holds(self.selected) then self:Select(nil) end
    self:Commit()
    self:Draw()
    if self.onSelect then self.onSelect(self.selected) end
end

function Board:Clear()
    if not self.plan or #self.plan.items == 0 then return end
    local old = self.plan.items
    self.plan.items = {}
    self:Select(nil)
    self:Commit({ "clear", old })
    self:Draw()
end

local function copyPts(p) local c = {} for i = 1, #p do c[i] = p[i] end return c end

function Board:Press(button)
    if not self.plan then return end
    if self.onPress and self.onPress(button) then return end
    local x, y = self:Cursor()
    local cx, cy = cursorIn(self.vp)
    local style = self.style
    local function sized(kind) local z = style[kind].z; return z ~= 1 and z or nil end
    self.press = { button = button, sx = cx, sy = cy, ox = self.ox, oy = self.oy, x = x, y = y }
    local press = self.press
    if button ~= "LeftButton" then press.mode = "pan"
    else
        local tool = self.tool
        local picks = tool == "view" or tool == "text" or tool == "stamp" or tool == "player"
        local it = picks and self:Hit() or nil
        if it then
            local now = GetTime()
            local again = it == self.lastHit and now - (self.lastHitAt or 0) < 0.4
            self.lastHit, self.lastHitAt = it, now
            self:Select(it)
            if again and it.t == "T" and self.onText then
                self.press = nil
                self:Draw()
                self.onText(it.x, it.y, it)
                return
            end
            press.mode, press.item = "move", it
            press.before = it.p and copyPts(it.p) or { it.x, it.y }
            self:Draw()
        elseif picks and tool ~= "text" and self.selected then
            self:Select(nil)
            self:Draw()
            press.mode = tool == "view" and "pan" or nil
        elseif tool == "view" then
            press.mode = "pan"
        elseif tool == "pen" then
            press.mode = "pen"
            self.live = { t = "L", c = style.L.c, w = style.L.w, p = { x, y } }
        elseif tool == "arrow" then
            press.mode = "arrow"
            self.live = { t = "A", c = style.A.c, z = sized("A"), p = { x, y, x, y } }
        elseif tool == "circle" then
            press.mode = "circle"
            self.live = { t = "C", c = style.C.c, x = x, y = y, r = 0 }
        elseif tool == "stamp" then
            self:Add({ t = "M", i = self.stamp, z = sized("M"), x = x, y = y })
        elseif tool == "text" then
            if self.onText then self.onText(x, y) end
        elseif tool == "player" then
            if self.player then self:Add({ t = "P", s = self.player, z = sized("P"), x = x, y = y })
            elseif self.onHint then self.onHint("Pick a player, key, class or role on the right first.") end
        elseif tool == "erase" then
            press.mode = "erase"
            local it, i = self:Hit()
            if it then self:Remove(it, i) end
        end
    end
    self.vp:SetScript("OnUpdate", function() self:Drag() end)
end

function Board:Drag()
    local press = self.press
    if not press then self.vp:SetScript("OnUpdate", nil) return end
    local x, y = self:Cursor()
    if press.mode == "pan" then
        local cx, cy = cursorIn(self.vp)
        self.ox, self.oy = press.ox + (cx - press.sx), press.oy - (cy - press.sy)
        self:Place()
    elseif press.mode == "move" then
        local it, dx, dy = press.item, x - press.x, y - press.y
        if it.p then
            for i = 1, #it.p, 2 do it.p[i], it.p[i + 1] = press.before[i] + dx, press.before[i + 1] + dy end
        else
            it.x, it.y = press.before[1] + dx, press.before[2] + dy
        end
        self:Draw()
    elseif press.mode == "pen" then
        local p = self.live.p
        local lx, ly = p[#p - 1], p[#p]
        local step = 5 / self.zoom / math.max(0.2, self:Base())
        if dist2(x * self.W, y * self.H, lx * self.W, ly * self.H) >= step * step then
            p[#p + 1], p[#p + 2] = x, y
            self:Draw()
        end
    elseif press.mode == "arrow" then
        self.live.p[3], self.live.p[4] = x, y
        self:Draw()
    elseif press.mode == "circle" then
        self.live.r = math.sqrt(((x - self.live.x) * self.W) ^ 2 + ((y - self.live.y) * self.H) ^ 2) / self.W
        self:Draw()
    elseif press.mode == "erase" then
        local it, i = self:Hit()
        if it then self:Remove(it, i) end
    end
end

function Board:Release()
    local press = self.press
    self.press = nil
    self.vp:SetScript("OnUpdate", nil)
    if not press then return end
    local live = self.live
    self.live = nil
    if press.mode == "pan" then
        if self.onView then self.onView() end
    elseif press.mode == "move" then
        local it, was = press.item, press.before
        local moved = (it.p and (it.p[1] ~= was[1] or it.p[2] ~= was[2])) or (not it.p and (it.x ~= was[1] or it.y ~= was[2]))
        if moved then self:Commit({ "move", it, was }) end
    elseif live then
        local keep = (live.t == "L" and #live.p >= 4) or (live.t == "A" and (live.p[1] ~= live.p[3] or live.p[2] ~= live.p[4])) or (live.t == "C" and live.r > 0.004)
        if live.t == "L" and keep then live.p = AM.Simplify(live.p, 1.5 / math.max(1, self.W) / self.zoom) end
        if keep then self:Add(live) else self:Draw() end
    end
end

local win

local function toolButton(parent, tex, tip, text)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(32, 30)
    K.Surface(b, "button", 1, "border", 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(20, 20); b.icon:SetPoint("CENTER")
    if tex then b.icon:SetTexture(tex, nil, nil, "TRILINEAR") end
    if text then
        b.t = K.T(b, 13, "text", "CENTER"); b.t:SetPoint("CENTER"); b.t:SetText(text)
        b.icon:Hide()
    end
    function b:Paint()
        local on = self.on
        local r, g, bl = K.C("accent")
        if on then self.bg:SetVertexColor(r, g, bl, 1) else self.bg:SetVertexColor(K.C(self.hover and "buttonHover" or "button")) end
        self.bd:Set(on and "accent" or self.hover and "dim" or "border", self.hover and not on and 0.6 or 1)
        local dim = (on or self.hover) and 1 or 0.8
        self.icon:SetVertexColor(dim, dim, dim, 1)
        if self.t then self.t:SetTextColor(dim, dim, dim) end
    end
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    if tip then K.Tip(b, tip[1], tip[2]) end
    K.paint(function() b:Paint() end)
    return b
end

local KIND = { pen = "L", arrow = "A", circle = "C", text = "T", stamp = "M", player = "P" }

local TOOLS = {
    { "view", TEX .. "pos-cursor", { "Move", "Drag things to move them. Drag the map to pan, wheel to zoom." } },
    { "pen", TEX .. "pos-pen", { Addon.TrAs("Draw", "pen"), "Freehand lines." } },
    { "arrow", TEX .. "pos-arrow", { "Arrow", "Drag from start to end." } },
    { "circle", TEX .. "pos-circle", { "Circle", "Drag out from the centre." } },
    { "stamp", nil, { "Marker" } },
    { "text", TEX .. "pos-text", { "Text", "Click where the text goes." } },
    { "erase", TEX .. "pos-eraser", { "Erase", "Click or drag over things to remove them." } },
}

local function buildWindow()
    kit()
    local d = AM.DB()
    local f = CreateFrame("Frame", "FojjiCoreAssignments", UIParent)
    f:SetSize(d.win.w or 1120, d.win.h or 700)
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(10)
    f:SetToplevel(true)
    Addon.FreeWindow(f)
    f:EnableMouse(true); f:SetMovable(true); f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(860, 520) elseif f.SetMinResize then f:SetMinResize(860, 520) end
    K.Surface(f, "frame", 0.98, "accent", 0.6); K.Sheen(f, 60, 0.08)
    if Addon.Native and Addon.Skin then Addon.Skin.Dialog(f) end
    if Addon.EscapeCloses then Addon.EscapeCloses("FojjiCoreAssignments") end
    if d.win.p then f:SetPoint(d.win.p[1], UIParent, d.win.p[2], d.win.p[3], d.win.p[4]) else f:SetPoint("CENTER") end

    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(46)
    head:EnableMouse(true); head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() f:StartMoving() end)
    head:SetScript("OnDragStop", function() f:StopMovingOrSizing(); local p, _, rp, x, y = f:GetPoint(); d.win.p = { p, rp, x, y } end)
    local title = K.T(head, 16, "white"); title:SetPoint("LEFT", 16, 0); title:SetText("Position Assignments")
    local close = K.Button(head, "X", 26, 26); close:SetPoint("RIGHT", -10, 0)
    close:SetScript("OnClick", function() f:Hide() end)

    local raidDD = K.Dropdown(head, 230, nil); raidDD:SetPoint("LEFT", title, "RIGHT", 18, 0)
    local saveBtn = K.Button(f, "Save", 64, 30, "primary")
    local savedDD = K.Dropdown(f, 170, nil)
    savedDD:SetHeight(30)
    savedDD:SetPoint("RIGHT", saveBtn, "LEFT", -4, 0)
    saveBtn:SetFrameLevel(head:GetFrameLevel() + 5); savedDD:SetFrameLevel(head:GetFrameLevel() + 5)
    local status = K.T(head, 12, "dim"); status:SetPoint("LEFT", raidDD, "RIGHT", 14, 0)

    local left = CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", 12, -50); left:SetPoint("BOTTOMLEFT", 12, 50); left:SetWidth(190)
    K.Surface(left, "field", 0.8, "borderDim")
    local bossRows = {}

    local right = CreateFrame("Frame", nil, f)
    right:SetPoint("TOPRIGHT", -12, -50); right:SetPoint("BOTTOMRIGHT", -12, 50); right:SetWidth(210)

    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, 0); bar:SetPoint("RIGHT", right, "LEFT", -10, 0); bar:SetHeight(32)
    local board = AM.NewBoard(f)
    board.vp:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -6)
    board.vp:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -10, 0)
    f.board = board

    local share = K.Button(f, "Share to raid", 130, 28, "primary", "icon-raid"); share:SetPoint("BOTTOMLEFT", 12, 12)
    local show = K.Button(f, "Share and show", 130, 28); show:SetPoint("LEFT", share, "RIGHT", 8, 0)
    local export = K.Button(f, "Export", 80, 28, nil, "icon-export"); export:SetPoint("LEFT", show, "RIGHT", 8, 0)
    local import = K.Button(f, "Import", 80, 28); import:SetPoint("LEFT", export, "RIGHT", 8, 0)
    local hereMap = K.Button(f, "Use this zone's map", 160, 28); hereMap:SetPoint("LEFT", import, "RIGHT", 8, 0)
    K.Tip(show, "Share and show", "Share the plan with your group. It opens for players who allow it.")
    K.Tip(hereMap, "Use this zone's map", "Draws this boss on the map you're standing on - for raids without journal maps.")
    local floorPrev = K.Button(f, "", 28, 28, nil, "icon-chevron-left"); local floorNext = K.Button(f, "", 28, 28, nil, "icon-chevron-right")
    local floorText = K.T(f, 12, "text", "CENTER")
    floorNext:SetPoint("BOTTOMRIGHT", -232, 12)
    floorText:SetPoint("RIGHT", floorNext, "LEFT", -6, 0); floorText:SetWidth(170)
    floorPrev:SetPoint("RIGHT", floorText, "LEFT", -6, 0)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16); grip:SetPoint("BOTTOMRIGHT", -2, 2)
    K.Grip(grip)
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing(); d.win.w, d.win.h = f:GetWidth(), f:GetHeight(); local p, _, rp, x, y = f:GetPoint(); d.win.p = { p, rp, x, y } end)

    local state = { raid = nil, boss = nil, plan = nil }
    f.state = state
    local chips = {}

    local tools = {}
    f.tools = tools
    local px = 0
    local closePrompt, paintOpts
    local function setTool(key)
        closePrompt(true)
        board.tool = key
        for k, b in pairs(tools) do b.on = k == key; b:Paint() end
        if key ~= "view" and board.selected then board:Select(nil); board:Draw() end
        paintOpts()
    end
    local picker
    local function stampMenu(owner)
        if picker and picker:IsShown() then picker:Hide() return end
        if not picker then
            local cell, pad, cols = 34, 8, 9
            picker = CreateFrame("Frame", nil, f)
            picker:SetFrameStrata("DIALOG")
            picker:EnableMouse(true)
            K.Surface(picker, "frame", 1, "accent", 0.7)
            picker.catch = CreateFrame("Button", nil, f)
            picker.catch:SetAllPoints(UIParent)
            picker.catch:SetFrameStrata("DIALOG")
            picker.catch:SetScript("OnClick", function() picker:Hide() end)
            picker:SetFrameLevel(picker.catch:GetFrameLevel() + 5)
            picker:SetScript("OnShow", function() picker.catch:Show() end)
            picker:SetScript("OnHide", function() picker.catch:Hide() end)
            f:HookScript("OnHide", function() picker:Hide() end)
            picker.cells = {}
            local marks, signs = 0, 0
            for _, st in ipairs(AM.STAMPS) do
                local c = CreateFrame("Button", nil, picker)
                c:SetSize(cell, cell)
                K.Surface(c, "button", 1, "border", 1)
                c.icon = c:CreateTexture(nil, "ARTWORK")
                c.icon:SetSize(22, 22); c.icon:SetPoint("CENTER")
                c.icon:SetTexture(AM.StampTexture(st[1]), nil, nil, "TRILINEAR")
                local col, row
                local world = AM.WorldMark(st[1])
                if world then
                    col, row = world - 1, 2
                    local wc = AM.WORLD_COLOR[world]
                    c.glow = c:CreateTexture(nil, "BORDER")
                    c.glow:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft", nil, nil, "TRILINEAR")
                    c.glow:SetSize(30, 12)
                    c.glow:SetPoint("CENTER", 0, -7)
                    c.glow:SetVertexColor(wc[1], wc[2], wc[3], 0.75)
                    c.icon:SetSize(20, 20)
                    c.icon:SetPoint("CENTER", 0, 2)
                elseif type(st[1]) == "number" then col, row = marks, 0; marks = marks + 1 else col, row = signs, 1; signs = signs + 1 end
                c:SetPoint("TOPLEFT", pad + col * (cell + 2), -pad - row * (cell + 2))
                c.value = st[1]
                function c:Paint()
                    local on = board.stamp == self.value
                    local r, g, bl = K.C("accent")
                    if on then self.bg:SetVertexColor(r, g, bl, 0.45) else self.bg:SetVertexColor(K.C(self.hover and "buttonHover" or "button")) end
                    self.bd:Set(on and "accent" or self.hover and "dim" or "border", self.hover and not on and 0.6 or 1)
                end
                c:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
                c:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
                c:SetScript("OnClick", function(self)
                    board.stamp = self.value
                    tools.stamp.icon:SetTexture(AM.StampTexture(self.value), nil, nil, "TRILINEAR")
                    setTool("stamp")
                    picker:Hide()
                end)
                K.Tip(c, st[2])
                picker.cells[#picker.cells + 1] = c
            end
            picker:SetSize(pad * 2 + cols * (cell + 2) - 2, pad * 2 + 3 * (cell + 2) - 2)
        end
        picker:ClearAllPoints()
        picker:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -4)
        for _, c in ipairs(picker.cells) do c:Paint() end
        picker:Show()
        fadeIn(picker, 0.12)
    end
    for _, t in ipairs(TOOLS) do
        local b = toolButton(bar, t[2], t[3])
        if t[1] == "stamp" then b.icon:SetTexture(AM.StampTexture(8), nil, nil, "TRILINEAR") end
        b:SetPoint("LEFT", px, 0)
        px = px + 34
        b:SetScript("OnClick", function(self)
            setTool(t[1])
            if t[1] == "stamp" then stampMenu(self) elseif picker then picker:Hide() end
        end)
        tools[t[1]] = b
    end
    px = px + 10
    local undo = toolButton(bar, TEX .. "pos-undo", { "Undo", "Ctrl+Z also works while the map has focus." })
    undo:SetPoint("LEFT", px, 0); px = px + 34
    undo:SetScript("OnClick", function() board:Undo() end)
    local clear = toolButton(bar, TEX .. "pos-trash", { "Clear", "Removes everything on this boss's map. Undo brings it back." })
    clear:SetPoint("LEFT", px, 0)
    clear:SetScript("OnClick", function() board:Clear() end)
    local toolsWidth = px + 32

    local prompt = K.Input(board.vp, nil)
    prompt:SetSize(240, 28); prompt:Hide()
    prompt:SetFrameLevel(board.vp:GetFrameLevel() + 30)
    prompt.ok = K.Button(prompt, "Done", math.ceil(K.TextWidth("Done", 12)) + 28, 28, "primary")
    prompt.ok:SetPoint("LEFT", prompt, "RIGHT", 4, 0)
    function closePrompt(keep)
        if not prompt.open then return end
        prompt.open = false
        prompt.closedAt = GetTime()
        local s = trim(prompt.box:GetText())
        local it, at = prompt.item, prompt.at
        prompt:Hide()
        prompt.box:ClearFocus()
        board.editing = nil
        if not keep then board:Draw() return end
        if it and board:Holds(it) then
            if s == "" then board:Remove(it) elseif s ~= it.s then board:Edit(it, { s = s }) end
        elseif s ~= "" and at then
            local st = board.style.T
            local new = { t = "T", c = st.c or 8, z = st.z ~= 1 and st.z or nil, x = at[1], y = at[2], s = s }
            board:Add(new)
            board:Select(new)
        end
        board:Draw()
    end
    prompt.ok:SetScript("OnClick", function() closePrompt(true) end)
    prompt.box:SetScript("OnEnterPressed", function() closePrompt(true) end)
    prompt.box:SetScript("OnEscapePressed", function() closePrompt(false) end)
    prompt.box:SetScript("OnEditFocusLost", function() closePrompt(true) end)
    board.vp:HookScript("OnHide", function() closePrompt(false) end)
    board.onPress = function()
        if not prompt.open then return GetTime() - (prompt.closedAt or -1) < 0.1 end
        closePrompt(true)
        return true
    end
    board.onText = function(x, y, it)
        closePrompt(true)
        board:Select(it)
        board.editing = it
        board:Draw()
        local vp = board.vp
        local cx, cy = cursorIn(vp)
        local w, h = vp:GetWidth() or 0, vp:GetHeight() or 0
        local px = cx - (vp:GetLeft() or 0) - 10
        local py = cy - (vp:GetBottom() or 0)
        local wide = 240 + 4 + prompt.ok:GetWidth()
        if w > wide + 16 then px = math.max(8, math.min(w - wide - 8, px)) end
        if h > 60 then py = math.max(22, math.min(h - 22, py)) end
        prompt.at, prompt.item = { x, y }, it
        prompt:ClearAllPoints()
        prompt:SetPoint("LEFT", vp, "BOTTOMLEFT", px, py)
        prompt:Show()
        prompt.box:SetText(it and it.s or "")
        prompt.open = true
        prompt.box:SetFocus()
        if it then prompt.box:HighlightText() end
    end

    local opts = CreateFrame("Frame", nil, board.vp)
    opts:SetHeight(36)
    opts:SetPoint("TOPLEFT", board.vp, "TOPLEFT", 8, -8)
    opts:SetFrameLevel(board.vp:GetFrameLevel() + 25)
    opts:EnableMouse(true)
    K.Surface(opts, "frame", 0.96, "border", 1)
    opts:Hide()
    f.opts = opts
    opts.cap = K.T(opts, 12, "dim")
    opts.smaller = K.Button(opts, "", 26, 24, nil, "icon-minus")
    K.Tip(opts.smaller, "Smaller")
    opts.size = K.T(opts, 12, "white", "CENTER")
    opts.size:SetWidth(44)
    opts.bigger = K.Button(opts, "", 26, 24, nil, "icon-plus")
    K.Tip(opts.bigger, "Bigger")
    opts.dots = {}
    for i, c in ipairs(AM.COLORS) do
        local dot = CreateFrame("Button", nil, opts)
        dot:SetSize(20, 20)
        dot.bg = dot:CreateTexture(nil, "ARTWORK"); dot.bg:SetAllPoints(); dot.bg:SetColorTexture(c[1], c[2], c[3], 1)
        dot.bd = K.Border(dot, "border")
        dot:SetScript("OnClick", function()
            local it = board.selected
            local kind = it and it.t or KIND[board.tool]
            if not (kind and board.style[kind]) then return end
            board.style[kind].c = i
            if it then board:Edit(it, { c = i }) end
            paintOpts()
        end)
        opts.dots[i] = dot
    end
    opts.edit = K.Button(opts, "Edit text", math.ceil(K.TextWidth("Edit text", 12)) + 26, 24)
    opts.edit:SetScript("OnClick", function()
        local it = board.selected
        if it and it.t == "T" then board.onText(it.x, it.y, it) end
    end)
    opts.del = K.Button(opts, "Delete", math.ceil(K.TextWidth("Delete", 12)) + 26, 24, "danger")
    opts.del:SetScript("OnClick", function()
        closePrompt(false)
        if board.selected then board:Remove(board.selected) end
    end)
    local function step(dir)
        local it = board.selected
        if it then
            board:Resize(it, dir)
            local st = board.style[it.t]
            if it.t == "L" then st.w = it.w elseif it.t ~= "C" then st.z = it.z end
        else
            local kind = KIND[board.tool]
            local st = kind and board.style[kind]
            if not st or kind == "C" then return end
            if kind == "L" then
                st.w = math.max(1, math.min(12, (st.w or 3) + dir))
            else
                st.z = math.max(0.6, math.min(3, math.floor(((st.z or 1) + dir * 0.2) * 10 + 0.5) / 10))
            end
        end
        paintOpts()
    end
    opts.smaller:SetScript("OnClick", function() step(-1) end)
    opts.bigger:SetScript("OnClick", function() step(1) end)
    function paintOpts()
        local it = board.selected
        local kind = it and it.t or KIND[board.tool]
        local st = kind and board.style[kind]
        if not st then opts:Hide() return end
        local x = 10
        local function put(o, w, gap)
            o:ClearAllPoints()
            o:SetPoint("LEFT", opts, "LEFT", x, 0)
            x = x + w + gap
        end
        local sized = it ~= nil or kind ~= "C"
        local numbered = sized and kind ~= "C"
        opts.cap:SetShown(sized); opts.smaller:SetShown(sized); opts.bigger:SetShown(sized); opts.size:SetShown(numbered)
        if sized then
            local cap = kind == "L" and "Thickness" or "Size"
            opts.cap:SetText(cap)
            put(opts.cap, math.ceil(K.TextWidth(cap, 12)), 8)
            put(opts.smaller, 26, 2)
            if numbered then
                if kind == "L" then
                    opts.size:SetText(("%d"):format((it and it.w) or st.w or 3))
                else
                    opts.size:SetText(("%d%%"):format(math.floor(((it and tonumber(it.z)) or (not it and st.z) or 1) * 100 + 0.5)))
                end
                put(opts.size, 44, 2)
            end
            put(opts.bigger, 26, 14)
        end
        local coloured = kind == "T" or kind == "L" or kind == "A" or kind == "C"
        local current = (it and (it.c or (kind == "T" and 8 or 1))) or (not it and st.c) or 1
        for i, dot in ipairs(opts.dots) do
            dot:SetShown(coloured)
            if coloured then
                dot.bd:Set(current == i and "white" or "border", 1)
                put(dot, 20, i == #opts.dots and 14 or 3)
            end
        end
        opts.edit:SetShown(it ~= nil and kind == "T")
        if it and kind == "T" then put(opts.edit, opts.edit:GetWidth(), 4) end
        opts.del:SetShown(it ~= nil)
        if it then put(opts.del, opts.del:GetWidth(), 14) end
        opts:SetWidth(x - 4)
        opts:Show()
    end
    board.onSelect = paintOpts
    setTool("view")

    local function placeSaved(count, chipsWidth)
        f.savedCount, f.chipsWidth = count, chipsWidth
        local tail = count > 0 and (" (" .. count .. ")") or ""
        local long, short = Addon.Tr("Saved plans") .. tail, Addon.Tr("Saved") .. tail
        local function need(text) return math.ceil(K.TextWidth(text, 12)) + 46 end
        local chipSpace = chipsWidth > 0 and (chipsWidth + 8) or 0
        local room = (bar:GetWidth() or 0) - toolsWidth - 14 - chipSpace - 64 - 4
        local text = (room >= need(long) and long) or (room >= need(short) and short) or nil
        saveBtn:ClearAllPoints()
        status:ClearAllPoints()
        status:SetPoint("LEFT", raidDD, "RIGHT", 14, 0)
        if text then
            saveBtn:SetPoint("RIGHT", bar, "RIGHT", -chipSpace, 0)
            savedDD:SetWidth(math.min(190, math.max(need(text), text == long and 150 or 0)))
            status:SetPoint("RIGHT", close, "LEFT", -12, 0)
        else
            text = long
            saveBtn:SetPoint("RIGHT", close, "LEFT", -12, 0)
            savedDD:SetWidth(170)
            status:SetPoint("RIGHT", savedDD, "LEFT", -12, 0)
        end
        savedDD:SetText(text)
    end
    bar:SetScript("OnSizeChanged", function() if f.savedCount then placeSaved(f.savedCount, f.chipsWidth or 0) end end)

    board.onHint = function(msg) status:SetText("|cffffcc66" .. msg .. "|r") end
    board.onView = function()
        if state.plan then local z, cx, cy = board:View(); state.plan.view = { z, cx, cy } end
    end

    local pHead = K.T(right, 13, "white"); pHead:SetPoint("TOPLEFT", 2, -2); pHead:SetText("Players")
    local source = "raid"
    local seg = K.Segmented(right, { "Raid", "Roster", "Roles" }, function(i) source = ({ "raid", "roster", "roles" })[i]; f:RefreshPlayers() end)
    seg:SetPoint("TOPLEFT", 0, -22); seg:SetPoint("RIGHT", 0, 0); seg:SetValue(1)
    local plist = CreateFrame("Frame", nil, right)
    plist:SetPoint("TOPLEFT", 0, -56); plist:SetPoint("RIGHT", 0, 0); plist:SetHeight(220)
    K.Surface(plist, "field", 0.8, "borderDim")
    local psc = CreateFrame("ScrollFrame", nil, plist)
    psc:SetPoint("TOPLEFT", 4, -4); psc:SetPoint("BOTTOMRIGHT", -4, 4)
    psc:EnableMouseWheel(true)
    psc:SetScript("OnMouseWheel", function(self, dd) self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - dd * 40))) end)
    local pbody = CreateFrame("Frame", nil, psc); pbody:SetSize(200, 10); psc:SetScrollChild(pbody)
    psc:SetScript("OnSizeChanged", function(_, w) pbody:SetWidth(w) end)
    local prow = {}
    local ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetSize(28, 28)
    ghost:SetFrameStrata("TOOLTIP")
    makeToken(ghost)
    ghost.text = K.T(ghost, 12, "white", "CENTER", true)
    ghost.text:SetPoint("TOP", ghost, "BOTTOM", 0, -1)
    ghost:Hide()
    ghost:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local es = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / es, y / es)
        local over = board.vp:IsMouseOver()
        self:SetAlpha(over and 1 or 0.6)
        board.vp.bd:Set(over and "accent" or "borderDim", 1)
    end)
    ghost:SetScript("OnHide", function() board.vp.bd:Set("borderDim", 1) end)

    local nHead = K.T(right, 13, "white"); nHead:SetPoint("TOPLEFT", plist, "BOTTOMLEFT", 2, -12); nHead:SetText("Note")
    local nField = CreateFrame("Frame", nil, right)
    nField:SetPoint("TOPLEFT", nHead, "BOTTOMLEFT", -2, -6); nField:SetPoint("BOTTOMRIGHT", 0, 0)
    K.Surface(nField, "field", 1, "border", 1)
    local nsc = CreateFrame("ScrollFrame", nil, nField)
    nsc:SetPoint("TOPLEFT", 6, -6); nsc:SetPoint("BOTTOMRIGHT", -6, 6)
    local note = CreateFrame("EditBox", nil, nsc)
    note:SetMultiLine(true); note:SetAutoFocus(false); note:SetMaxLetters(1500)
    K.Type(note, K.Style.type.body); note:SetTextColor(0.95, 0.96, 0.98); note:SetWidth(190)
    nsc:SetScrollChild(note)
    nsc:SetScript("OnSizeChanged", function(_, w) note:SetWidth(math.max(60, w)) end)
    nField:EnableMouse(true); nField:SetScript("OnMouseDown", function() note:SetFocus() end)
    note:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    note:SetScript("OnTextChanged", function(self, user)
        if user and state.plan then state.plan.note = self:GetText(); state.plan.rev = (state.plan.rev or 0) + 1 end
    end)
    note:SetScript("OnEditFocusLost", function() if state.plan then AM.Changed(state.plan) end end)
    K.Tip(nField, "Note", "Lines with someone's name, roster key, class or role show up as their assignment in Fojji raid packs.")

    local function playerSource()
        local out, seen = {}, {}
        local function add(v, class)
            if not v or v == "" or seen[v:lower()] then return end
            seen[v:lower()] = true
            out[#out + 1] = { v = v, class = class }
        end
        if source == "roles" then
            for _, r in ipairs({ "Tank", "Healer", "Melee", "Ranged" }) do add(r) end
            for _, c in ipairs({ "Warrior", "Paladin", "Hunter", "Rogue", "Priest", "Shaman", "Mage", "Warlock", "Druid", "Death Knight", "Monk", "Demon Hunter", "Evoker" }) do
                local GS = Addon.GroupSetups
                local cls = GS and GS.ClassOf and GS.ClassOf(c)
                if cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls] then add(c, cls) end
            end
        elseif source == "roster" then
            local GS = Addon.GroupSetups
            local r = GS and GS.Roster_Keys and GS:Roster_Keys()
            for _, k in ipairs(r and r.order or {}) do add(k) end
        else
            if IsInRaid() then
                for i = 1, GetNumGroupMembers() do
                    local n, _, _, _, _, c = GetRaidRosterInfo(i)
                    if n then local GS = Addon.GroupSetups; add(GS and GS.KnownFull and GS.KnownFull((strsplit("-", n))) or (strsplit("-", n)), c) end
                end
            else
                for _, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
                    if UnitExists(u) then add(UnitName(u), select(2, UnitClass(u))) end
                end
            end
            table.sort(out, function(a, b) return a.v < b.v end)
        end
        return out
    end

    function f:RefreshPlayers()
        local list = playerSource()
        for i, e in ipairs(list) do
            local r = prow[i]
            if not r then
                r = CreateFrame("Button", nil, pbody)
                r:SetHeight(22); r:SetPoint("TOPLEFT", 0, -(i - 1) * 23); r:SetPoint("RIGHT", 0, 0)
                r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetTexture(K.WHITE)
                r.t = K.T(r, 12, "text"); r.t:SetPoint("LEFT", 22, 0); r.t:SetPoint("RIGHT", -4, 0)
                r.grip = CreateFrame("Frame", nil, r)
                r.grip:SetSize(8, 12); r.grip:SetPoint("LEFT", 7, 0)
                r.grip.dots = {}
                for k = 0, 5 do
                    local dot = r.grip:CreateTexture(nil, "ARTWORK")
                    dot:SetSize(2, 2)
                    dot:SetPoint("TOPLEFT", (k % 2) * 4, -1 - math.floor(k / 2) * 4)
                    dot:SetColorTexture(1, 1, 1, 1)
                    r.grip.dots[k + 1] = dot
                end
                r.grip:SetAlpha(0.3)
                r:RegisterForDrag("LeftButton")
                r:SetScript("OnEnter", function(self)
                    self.hover = true
                    self.grip:SetAlpha(0.9)
                    if board.player ~= self.v then self.bg:SetVertexColor(1, 1, 1, 0.07) end
                end)
                r:SetScript("OnLeave", function(self)
                    self.hover = false
                    self.grip:SetAlpha(0.3)
                    if board.player ~= self.v then self.bg:SetVertexColor(1, 1, 1, 0) end
                end)
                r:SetScript("OnClick", function(self) board.player = self.v; setTool("player"); f:RefreshPlayers() end)
                r:SetScript("OnDragStart", function(self)
                    board.dragPlayer = self.v
                    local label, cr, cg, cb = paintToken(ghost, self.v, 28)
                    ghost.text:SetText(label)
                    ghost.text:SetTextColor(cr, cg, cb)
                    ghost:Show()
                end)
                r:SetScript("OnDragStop", function(self)
                    ghost:Hide()
                    if board.dragPlayer and board.vp:IsMouseOver() and state.plan then
                        local x, y = board:Cursor()
                        board:Add({ t = "P", s = board.dragPlayer, x = x, y = y })
                    end
                    board.dragPlayer = nil
                end)
                prow[i] = r
            end
            r.v = e.v
            local label, cr, cg, cb = AM.TokenLook(e.v)
            if e.class then local a, b2, c2 = classHex(e.class); if a then cr, cg, cb = a, b2, c2 end end
            r.t:SetText(label)
            r.t:SetTextColor(cr, cg, cb)
            local sel = board.player == e.v
            local ar, ag, ab = K.C("accent")
            if sel then r.bg:SetVertexColor(ar, ag, ab, 0.3) else r.bg:SetVertexColor(1, 1, 1, r.hover and 0.07 or 0) end
            r:Show()
        end
        for i = #list + 1, #prow do prow[i]:Hide() end
        pbody:SetHeight(math.max(10, #list * 23))
    end

    local function selectBoss(b)
        state.boss = b
        local plan = AM:Plan(state.raid, b, true)
        state.plan = plan
        board.bosses = state.raid.bosses
        board.boss = b
        board:SetMap(AM.MapFor(plan, b))
        board:SetPlan(plan)
        local v = plan.view
        if v then board:SetView(v[1], v[2], v[3])
        elseif b.x and plan.mapID == b.mapID then board:SetView(2.2, b.x, b.y)
        else board:SetView(1, 0.5, 0.5) end
        note:SetText(plan.note or "")
        AM.DB().last = { raid = state.raid.key, boss = b.name }
        f:Refresh()
    end
    f.SelectBoss = selectBoss

    function f:RefreshBosses()
        local raid = state.raid
        local list = raid and raid.bosses or {}
        for i, b in ipairs(list) do
            local r = bossRows[i]
            if not r then
                r = CreateFrame("Button", nil, left)
                r:SetHeight(26); r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 27); r:SetPoint("RIGHT", -4, 0)
                r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints(); r.bg:SetTexture(K.WHITE)
                r.t = K.T(r, 12, "text"); r.t:SetPoint("LEFT", 8, 0); r.t:SetPoint("RIGHT", -18, 0)
                r.dot = r:CreateTexture(nil, "ARTWORK"); r.dot:SetSize(8, 8); r.dot:SetPoint("RIGHT", -6, 0); r.dot:SetTexture(TEX .. "ui-dot")
                r:SetScript("OnClick", function(self) selectBoss(self.b) end)
                r:SetScript("OnEnter", function(self) if state.boss ~= self.b then self.bg:SetVertexColor(1, 1, 1, 0.06) end end)
                r:SetScript("OnLeave", function() f:RefreshBosses() end)
                bossRows[i] = r
            end
            r.b = b
            r.t:SetText(b.name)
            local plan = AM:Plan(raid, b, false)
            local has = plan and (#plan.items > 0 or (plan.note or "") ~= "")
            local ar, ag, ab = K.C("accent")
            r.dot:SetVertexColor(ar, ag, ab, 1); r.dot:SetShown(has and true or false)
            if state.boss == b then r.bg:SetVertexColor(ar, ag, ab, 0.3); r.t:SetTextColor(1, 1, 1)
            else r.bg:SetVertexColor(0, 0, 0, 0); r.t:SetTextColor(K.C("text")) end
            r:Show()
        end
        for i = #list + 1, #bossRows do bossRows[i]:Hide() end
    end

    local function selectRaid(key, bossName)
        local raid = AM:Raid(key)
        if not raid then return end
        state.raid = raid
        raidDD:SetText(raid.name)
        f:RefreshBosses()
        local pick = raid.bosses[1]
        for _, b in ipairs(raid.bosses) do if bossName and b.name == bossName then pick = b end end
        if pick then selectBoss(pick) end
    end
    f.SelectRaid = selectRaid

    raidDD:SetScript("OnClick", function(self)
        local e, group = {}, nil
        for _, r in ipairs(AM:Raids()) do
            if r.group ~= group then group = r.group; e[#e + 1] = { text = group, header = true } end
            e[#e + 1] = { text = r.name, checked = state.raid and state.raid.key == r.key, onClick = function() selectRaid(r.key) end }
        end
        if Addon.OptionsMenu then Addon.OptionsMenu.Open(self, e, { width = 260, maxRows = 16 }) end
    end)

    function f:Refresh()
        local plan = state.plan
        local floors = (plan and AM.PlanFloors(plan, state.boss)) or {}
        local idx = (plan and AM.FloorIndex(plan, floors, state.boss)) or 1
        local chipped = #floors > 1 and #floors <= 5
        local cx = 0
        for i = (chipped and #floors or 0), 1, -1 do
            local c = chips[i]
            if not c then
                c = CreateFrame("Button", nil, bar)
                c:SetHeight(30)
                K.Surface(c, "button", 1, "border", 1)
                c.t = K.T(c, 12, "text", "CENTER"); c.t:SetPoint("CENTER")
                c:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
                c:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
                c:SetScript("OnClick", function(self) if not self.on then f.goFloor(self.floor) end end)
                function c:Paint()
                    local r, g, bl = K.C("accent")
                    if self.on then self.bg:SetVertexColor(r, g, bl, 1) else self.bg:SetVertexColor(K.C(self.hover and "buttonHover" or "button")) end
                    self.bd:Set(self.on and "accent" or self.hover and "dim" or "border", self.hover and not self.on and 0.6 or 1)
                    if self.on then self.t:SetTextColor(1, 1, 1) else self.t:SetTextColor(K.C("text")) end
                end
                chips[i] = c
            end
            c.floor, c.on = floors[i], i == idx
            c.t:SetText(floors[i].name or "")
            c:SetWidth(math.ceil(c.t:GetStringWidth() or 60) + 24)
            c:ClearAllPoints()
            c:SetPoint("RIGHT", bar, "RIGHT", -cx, 0)
            cx = cx + c:GetWidth() + 2
            c:Paint()
            c:Show()
        end
        for i = (chipped and #floors or 0) + 1, #chips do chips[i]:Hide() end
        floorText:SetText((not chipped and floors[idx] and floors[idx].name) or "")
        floorPrev:SetShown(#floors > 5); floorNext:SetShown(#floors > 5)
        floorPrev:SetEnabled(idx > 1); floorNext:SetEnabled(idx < #floors)
        local saves = plan and #AM:Saves(plan.key) or 0
        saveBtn:SetEnabled(plan ~= nil); saveBtn:SetAlpha(plan and 1 or 0.45)
        placeSaved(saves, math.max(0, cx - 2))
        savedDD:SetAlpha(saves > 0 and 1 or 0.45)
        local grouped = AM.CanShare()
        share:SetEnabled(grouped and plan ~= nil); share:SetAlpha(share:IsEnabled() and 1 or 0.45)
        show:SetEnabled(grouped and plan ~= nil); show:SetAlpha(show:IsEnabled() and 1 or 0.45)
        if plan then
            status:SetText(plan.by and plan.by ~= UnitName("player") and ("|cff8a8f98" .. Addon.Tr("from %s"):format(plan.by) .. (plan.t and date("  %d/%m %H:%M", plan.t) or "") .. "|r") or "")
        end
        f:RefreshBosses()
        f:RefreshPlayers()
    end

    local function goFloor(to)
        local plan = state.plan
        if not (plan and to) then return end
        if to.picture then
            plan.zone = plan.mapID or plan.zone
            plan.mapID = nil
            plan.pic = to.pic > 1 and to.pic or nil
        else
            plan.mapID = to.mapID
        end
        plan.view = nil
        board:SetMap(AM.MapFor(plan, state.boss))
        board:SetView(1, 0.5, 0.5)
        AM.Changed(plan)
        f:Refresh()
    end
    f.goFloor = goFloor
    local function stepFloor(dir)
        local plan = state.plan
        if not plan then return end
        local floors = AM.PlanFloors(plan, state.boss)
        goFloor(floors[(AM.FloorIndex(plan, floors, state.boss) or 0) + dir])
    end
    floorPrev:SetScript("OnClick", function() stepFloor(-1) end)
    floorNext:SetScript("OnClick", function() stepFloor(1) end)
    hereMap:SetScript("OnClick", function()
        local plan = state.plan
        local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
        if not (plan and mapID) then return end
        plan.mapID = mapID; plan.view = nil
        board:SetMap(mapID); board:SetView(1, 0.5, 0.5)
        AM.Changed(plan); f:Refresh()
    end)
    saveBtn:SetScript("OnClick", function()
        local plan = state.plan
        if not plan then return end
        K.NameBox(Addon.Tr("Save plan: %s"):format(plan.name or ""), date("%d %b %H:%M"), "Save", function(name)
            if trim(name) == "" then return false end
            AM:SaveAs(plan, name)
            f:Refresh()
        end)
    end)
    savedDD.onOpen = function(self)
        local plan = state.plan
        if not plan then return end
        local entries = {}
        for _, save in ipairs(AM:Saves(plan.key)) do
            entries[#entries + 1] = { text = save.name, right = date("%d/%m %H:%M", save.t),
                onClick = function()
                    local items = AM:SavedItems(save)
                    if items then board:Load(items) end
                end,
                onRemove = function() AM:DeleteSave(plan.key, save); f:Refresh() end }
        end
        if #entries == 0 then return end
        K.openMenu(self, entries, 260)
    end
    share:SetScript("OnClick", function() if state.plan then AM:Share(state.plan, false) end end)
    show:SetScript("OnClick", function() if state.plan then AM:Share(state.plan, true) end end)
    export:SetScript("OnClick", function() if state.plan then K.CopyBox("Assignments: " .. (state.plan.name or ""), AM:Export(state.plan), "Paste into Import on another FojjiCore.") end end)
    import:SetScript("OnClick", function() AM.OpenImport() end)

    f:EnableKeyboard(false)
    f:SetScript("OnShow", function() K.repaint(); f:Refresh(); fadeIn(f, 0.15) end)
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:SetScript("OnEvent", function() if f:IsShown() then f:RefreshPlayers() end end)
    AM:OnChange(function(plan)
        if not f:IsShown() then return end
        if plan and state.plan and plan.key == state.plan.key and plan ~= state.plan then
            state.plan = plan
            local mapID, picture = AM.MapFor(plan, state.boss)
            local moved = mapID ~= board.mapID or picture ~= board.shownPicture
            if moved then board:SetMap(mapID, picture) end
            board:SetPlan(plan)
            if moved then board:SetView(1, 0.5, 0.5) end
            note:SetText(plan.note or "")
            f:Refresh()
            return
        end
        f:RefreshBosses()
    end)
    f:Hide()
    return f
end

function AM:Open(key)
    if InCombatLockdown() and not (win and win:IsShown()) then return end
    if not win then win = buildWindow() end
    win:Show(); win:Raise()
    local plan = key and self.DB().plans[key]
    if plan then
        for _, r in ipairs(self:Raids()) do
            local raid = self:Raid(r.key)
            for _, b in ipairs(raid and raid.bosses or {}) do
                if self:PlanKey(raid, b) == key then win.SelectRaid(raid.key, b.name) return end
            end
        end
        local raid = { key = "shared", name = plan.raid or "Shared", bosses = { { name = plan.name or "Boss", custom = key, mapID = plan.mapID } }, floors = {} }
        win.state.raid = raid
        win.SelectBoss(raid.bosses[1])
        return
    end
    local here = self:CurrentRaid()
    local last = self.DB().last
    if here then win.SelectRaid(here)
    elseif last and last.raid and self:Raid(last.raid) then win.SelectRaid(last.raid, last.boss)
    elseif not win.state.raid then
        local first = self:Raids()[1]
        if first then win.SelectRaid(first.key) end
    end
end

function AM:Toggle()
    if win and win:IsShown() then win:Hide() else self:Open() end
end

local importDlg
function AM.OpenImport()
    kit()
    if not importDlg then
        local f = CreateFrame("Frame", "FojjiCoreAssignImport", UIParent)
        f:SetSize(520, 260); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true)
        K.Surface(f, "frame", 0.98, "accent", 0.85)
        if Addon.EscapeCloses then Addon.EscapeCloses("FojjiCoreAssignImport") end
        local t = K.T(f, 15, "white"); t:SetPoint("TOPLEFT", 16, -14); t:SetText("Import assignments")
        local field = CreateFrame("Frame", nil, f)
        K.Surface(field, "field", 1, "border", 1)
        field:SetPoint("TOPLEFT", 16, -42); field:SetPoint("BOTTOMRIGHT", -16, 50)
        local sc = CreateFrame("ScrollFrame", nil, field); sc:SetPoint("TOPLEFT", 6, -6); sc:SetPoint("BOTTOMRIGHT", -6, 6)
        local eb = CreateFrame("EditBox", nil, sc)
        eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetMaxLetters(0); K.Type(eb, K.Style.type.body); eb:SetWidth(470)
        sc:SetScrollChild(eb)
        eb:SetScript("OnEscapePressed", function() f:Hide() end)
        local ok = K.Button(f, "Import", 110, 28, "primary"); ok:SetPoint("BOTTOMRIGHT", -14, 12)
        local cancel = K.Button(f, "Cancel", 90, 28); cancel:SetPoint("RIGHT", ok, "LEFT", -8, 0)
        cancel:SetScript("OnClick", function() f:Hide() end)
        ok:SetScript("OnClick", function()
            local plan = AM:Import(eb:GetText())
            if plan then f:Hide(); AM:Open(plan.key) end
        end)
        f.eb = eb
        importDlg = f
    end
    importDlg:ClearAllPoints(); importDlg:SetPoint("CENTER", 0, 80)
    importDlg.eb:SetText("")
    importDlg:Show(); importDlg:Raise(); importDlg.eb:SetFocus()
end

function AM.BuildPositionsView(page, UI)
    kit()
    local d = AM.DB()
    local stack = K.CardStack(page, -44, UI)

    local top = stack:Add(K.Card(page, "Position maps", "Draw where people stand for each boss, then share it with the raid."))
    local open = K.Button(UIParent, "Open maps", 130, 28, "primary", "icon-raid")
    open:SetScript("OnClick", function() AM:Open() end)
    local imp = K.Button(UIParent, "Import", 90, 28)
    imp:SetScript("OnClick", function() AM.OpenImport() end)
    local custom = K.Button(UIParent, "New map here", 130, 28)
    custom:SetScript("OnClick", function() local p = AM:NewCustom(); if p then AM:Open(p.key) end end)
    K.Tip(custom, "New map here", "A free board on the map you're standing on.")
    local row = CreateFrame("Frame")
    open:SetParent(row); open:SetPoint("LEFT", 0, 0)
    imp:SetParent(row); imp:SetPoint("LEFT", open, "RIGHT", 8, 0)
    custom:SetParent(row); custom:SetPoint("LEFT", imp, "RIGHT", 8, 0)
    row.flow = { open, imp, custom }
    top:Add(row, 28, 8)

    local shareCard = stack:Add(K.Card(page, "Shared plans"))
    local ACCEPT = { { "lead", "From raid leader and assistants" }, { "all", "From anyone in the group" }, { "none", "Never" } }
    local function acceptText() for _, a in ipairs(ACCEPT) do if a[1] == d.accept then return a[2] end end return ACCEPT[1][2] end
    local acc = K.Dropdown(UIParent, 260, function(self)
        local e = {}
        for _, a in ipairs(ACCEPT) do e[#e + 1] = { text = a[2], checked = d.accept == a[1], onClick = function() d.accept = a[1]; self:SetText(acceptText()) end } end
        K.openMenu(self, e)
    end)
    local cap = K.Caption(UIParent, "Accept")
    local arow = CreateFrame("Frame")
    cap:SetParent(arow); cap:SetPoint("LEFT", 0, 0)
    acc:SetParent(arow); acc:SetPoint("LEFT", 70, 0)
    shareCard:Add(arow, 28, 8)
    local auto = K.SwitchRow(UIParent, "Open plans the leader shows to the raid", function(v) d.autoShow = v end)
    shareCard:Add(auto, 24, 6)

    local saved = stack:Add(K.Card(page, "Saved plans"))
    local holder = CreateFrame("Frame"); saved:Add(holder, 10, 6)
    local lines = {}
    local function refresh()
        acc:SetText(acceptText())
        auto:SetValue(d.autoShow)
        local list = {}
        for key, p in pairs(d.plans) do
            if #(p.items or {}) > 0 or (p.note or "") ~= "" then list[#list + 1] = p end
        end
        table.sort(list, function(a, b) if (a.raid or "") ~= (b.raid or "") then return (a.raid or "") < (b.raid or "") end return (a.name or "") < (b.name or "") end)
        for i, p in ipairs(list) do
            local l = lines[i]
            if not l then
                l = CreateFrame("Frame", nil, holder); l:SetHeight(30)
                l:SetPoint("TOPLEFT", 0, -(i - 1) * 34); l:SetPoint("RIGHT", 0, 0)
                K.Surface(l, "field", 0.7, "borderDim")
                l.label = K.T(l, 13, "text"); l.label:SetPoint("LEFT", 10, 0); l.label:SetPoint("RIGHT", -250, 0)
                l.del = K.Button(l, "", 26, 22, "danger", "icon-minus"); l.del:SetPoint("RIGHT", -4, 0)
                l.exp = K.Button(l, "Export", 70, 22); l.exp:SetPoint("RIGHT", l.del, "LEFT", -6, 0)
                l.share = K.Button(l, "Share", 64, 22); l.share:SetPoint("RIGHT", l.exp, "LEFT", -6, 0)
                l.open = K.Button(l, "Open", 64, 22, "primary"); l.open:SetPoint("RIGHT", l.share, "LEFT", -6, 0)
                l.open:SetScript("OnClick", function() AM:Open(l.key) end)
                l.share:SetScript("OnClick", function() local p2 = d.plans[l.key]; if p2 then AM:Share(p2, false) end end)
                l.exp:SetScript("OnClick", function() local p2 = d.plans[l.key]; if p2 then K.CopyBox("Assignments: " .. (p2.name or ""), AM:Export(p2), "Paste into Import on another FojjiCore.") end end)
                l.del:SetScript("OnClick", function()
                    if l.armed then AM:Delete(l.key) else
                        l.armed = true; l.del.label:SetText("?")
                        C_Timer.After(3, function() l.armed = nil; l.del.label:SetText("") end)
                    end
                end)
                lines[i] = l
            end
            l.key = p.key
            l.label:SetText((p.name or "?") .. "  |cff8a8f98" .. ((p.raid or ""):gsub("%s*%(Forever%)", "")) .. (p.by and p.by ~= UnitName("player") and ("  -  " .. Addon.Tr("from %s"):format(p.by)) or "") .. "|r")
            l:Show()
        end
        for i = #list + 1, #lines do lines[i]:Hide() end
        local h = math.max(1, #list) * 34
        if #list == 0 then
            holder.empty = holder.empty or K.T(holder, 12, "dim")
            holder.empty:SetPoint("TOPLEFT", 0, -4); holder.empty:SetText("No plans yet."); holder.empty:Show()
            h = 24
        elseif holder.empty then holder.empty:Hide() end
        holder:SetHeight(h)
        for _, it in ipairs(saved.items) do if it.w == holder then it.h = h end end
        stack:Layout()
    end
    AM:OnChange(function() if page:IsVisible() then refresh() end end)
    page:HookScript("OnShow", function() K.repaint(); refresh() end)
end
