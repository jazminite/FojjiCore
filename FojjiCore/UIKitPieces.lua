local _, Addon = ...
local K = Addon.UIKit
if not K then return end

-- The building blocks of the Raid Packs page: soft rounded surfaces told apart by brightness and
-- spacing, no outlines, and the accent colour kept for four things only (the selected row's
-- marker, a switch that is on, the chosen chip's outline, the one primary button).
local P = {}
K.Pieces = P

local TEX = K.TEX .. "pieces\\"
local WHITE = K.WHITE
local TEXT, MUTED, FAINT = { 0.925, 0.922, 0.953 }, { 0.62, 0.61, 0.69 }, { 0.44, 0.43, 0.52 }
P.TEXT, P.MUTED, P.FAINT = TEXT, MUTED, FAINT
P.CHANGED = { 0.96, 0.78, 0.28 }
P.WARN = { 1, 0.82, 0.36 }
P.BAD = { 1, 0.45, 0.45 }
-- surfaces are white at a low strength over the window, so they follow any theme
local PANEL, RAISE, HOVER, LINE = 0.035, 0.07, 0.11, 0.075
P.PANEL, P.RAISE, P.HOVER, P.LINE = PANEL, RAISE, HOVER, LINE

local function accent() return K.C("accent") end
P.Accent = accent

-- A rounded shape: four quarter-circle corners and three plain blocks between them. The corner
-- art is twice the size it is drawn at, so it stays smooth at any window scale.
local function quarter(f, layer, sub, name)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(TEX .. name, nil, nil, "TRILINEAR")
    return t
end
local function block(f, layer, sub)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(WHITE)
    return t
end
local shape = {}
shape.__index = shape
function shape:SetColor(r, g, b, a)
    for i = 1, #self do self[i]:SetVertexColor(r, g, b, a or 1) end
end
function shape:SetShown(v) for i = 1, #self do self[i]:SetShown(v and true or false) end end
function shape:Show() self:SetShown(true) end
function shape:Hide() self:SetShown(false) end

-- insets: left, top, right, bottom (how far inside the frame the shape sits)
function P.Fill(f, radius, layer, sub, l, t, r, b)
    layer, sub, l, t, r, b = layer or "BACKGROUND", sub or 0, l or 0, t or 0, r or 0, b or 0
    local o = setmetatable({}, shape)
    local name = radius > 10 and "c32" or "c16"
    local tl, tr = quarter(f, layer, sub, name), quarter(f, layer, sub, name)
    local bl, br = quarter(f, layer, sub, name), quarter(f, layer, sub, name)
    tl:SetPoint("TOPLEFT", f, "TOPLEFT", l, -t)
    tr:SetPoint("TOPRIGHT", f, "TOPRIGHT", -r, -t)
    bl:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", l, b)
    br:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -r, b)
    tr:SetTexCoord(1, 0, 0, 1)
    bl:SetTexCoord(0, 1, 1, 0)
    br:SetTexCoord(1, 0, 1, 0)
    local top, mid, bot = block(f, layer, sub), block(f, layer, sub), block(f, layer, sub)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT")
    top:SetPoint("BOTTOMRIGHT", tr, "BOTTOMLEFT")
    mid:SetPoint("TOPLEFT", tl, "BOTTOMLEFT")
    mid:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
    bot:SetPoint("TOPLEFT", bl, "TOPRIGHT")
    bot:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
    o[1], o[2], o[3], o[4], o[5], o[6], o[7] = tl, tr, bl, br, top, mid, bot
    function o:SetRadius(n) for i = 1, 4 do self[i]:SetSize(n, n) end end
    o:SetRadius(radius)
    return o
end

-- the same shape as a thin outline
function P.Ring(f, radius, layer, sub, l, t, r, b)
    layer, sub, l, t, r, b = layer or "BORDER", sub or 0, l or 0, t or 0, r or 0, b or 0
    local o = setmetatable({}, shape)
    local big = radius > 10
    local name = big and "a32" or "a16"
    local thick = radius * (big and 2.5 / 32 or 2 / 16)
    local tl, tr = quarter(f, layer, sub, name), quarter(f, layer, sub, name)
    local bl, br = quarter(f, layer, sub, name), quarter(f, layer, sub, name)
    tl:SetPoint("TOPLEFT", f, "TOPLEFT", l, -t)
    tr:SetPoint("TOPRIGHT", f, "TOPRIGHT", -r, -t)
    bl:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", l, b)
    br:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -r, b)
    tr:SetTexCoord(1, 0, 0, 1)
    bl:SetTexCoord(0, 1, 1, 0)
    br:SetTexCoord(1, 0, 1, 0)
    local top, bot, left, right = block(f, layer, sub), block(f, layer, sub), block(f, layer, sub), block(f, layer, sub)
    top:SetPoint("TOPLEFT", tl, "TOPRIGHT"); top:SetPoint("TOPRIGHT", tr, "TOPLEFT"); top:SetHeight(thick)
    bot:SetPoint("BOTTOMLEFT", bl, "BOTTOMRIGHT"); bot:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT"); bot:SetHeight(thick)
    left:SetPoint("TOPLEFT", tl, "BOTTOMLEFT"); left:SetPoint("BOTTOMLEFT", bl, "TOPLEFT"); left:SetWidth(thick)
    right:SetPoint("TOPRIGHT", tr, "BOTTOMRIGHT"); right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT"); right:SetWidth(thick)
    o[1], o[2], o[3], o[4], o[5], o[6], o[7], o[8] = tl, tr, bl, br, top, bot, left, right
    for i = 1, 4 do o[i]:SetSize(radius, radius) end
    return o
end

-- a thin dividing line
function P.Line(parent, vertical)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(WHITE)
    t:SetVertexColor(1, 1, 1, LINE)
    if vertical then t:SetWidth(1) else t:SetHeight(1) end
    if K.PixelLine then K.PixelLine(t, vertical) end
    return t
end

-- Text in the page's five sizes. "cap" is the small spaced-out label, always in capitals.
local SIZES = { title = K.Style.type.page, heading = K.Style.type.heading, body = K.Style.type.body, sub = K.Style.type.note, cap = K.Style.type.count }
local COLOURS = { title = TEXT, heading = TEXT, body = TEXT, sub = MUTED, cap = FAINT }
function P.Text(parent, style, justify)
    local fs = K.T(parent, SIZES[style] or 13, "text", justify, true)
    fs.colorName = nil
    fs:SetShadowColor(0, 0, 0, 0.55)
    function fs:Tone(c) self.tone = c; self:SetTextColor(c[1], c[2], c[3]) end
    fs:Tone(COLOURS[style] or TEXT)
    if style == "cap" then
        local set = fs.SetText
        function fs:SetText(t) set(self, t and tostring(t):upper() or "") end
    end
    return fs
end
-- a text that wraps inside a given width; returns its height
function P.Wrap(fs, width, text)
    fs:SetWordWrap(true)
    fs:SetWidth(math.max(20, width))
    if text ~= nil then fs:SetText(text) end
    return math.ceil(tonumber(fs:GetStringHeight()) or 14)
end
function P.WidthOf(fs)
    local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
    return math.ceil(tonumber(w) or 0)
end

-- An icon from the page's own set. tone: 1 bright, 2 muted, 3 faint.
local TONE_ALPHA = { 1, 0.64, 0.42 }
function P.Glyph(parent, name, size, tone, layer)
    local g = K.Glyph(parent, name, size or 14, "white", TONE_ALPHA[tone or 1], layer)
    function g:Tone(n) self:SetColorName("white", TONE_ALPHA[n or 1]) end
    return g
end

-- a spell or boss picture with rounded corners
function P.Icon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetAllPoints()
    K.Crop(f.tex)
    if f.CreateMaskTexture then
        local mask = f:CreateMaskTexture()
        mask:SetAllPoints(f.tex)
        mask:SetTexture(TEX .. "mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        f.tex:AddMaskTexture(mask)
    end
    function f:Set(icon) self.tex:SetTexture(icon or K.QUESTION) end
    function f:SetDim(v)
        self.tex:SetDesaturated(v and true or false)
        self.tex:SetAlpha(v and 0.45 or 1)
    end
    return f
end

-- a tooltip that is only a name
function P.Tip(frame, title) if K.Tip then K.Tip(frame, title) end end

-- A list row. Hover and selection are a soft rounded fill; the selected row also gets the accent
-- marker on its left. Names wrap and the row grows with them.
function P.Row(parent, opts)
    opts = opts or {}
    local r = CreateFrame("Button", nil, parent)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.minH = opts.height or 34
    r:SetHeight(r.minH)
    r.bg = P.Fill(r, 7)
    r.bg:SetColor(1, 1, 1, 0)
    r.marker = r:CreateTexture(nil, "ARTWORK")
    r.marker:SetTexture(WHITE)
    r.marker:SetWidth(3)
    r.marker:SetPoint("TOPLEFT", -(opts.gutter or 8), -5)
    r.marker:SetPoint("BOTTOMLEFT", -(opts.gutter or 8), 5)
    r.marker:Hide()
    local x = 8
    if opts.stripe then
        r.stripe = r:CreateTexture(nil, "ARTWORK")
        r.stripe:SetTexture(WHITE)
        r.stripe:SetWidth(3)
        r.stripe:SetPoint("TOPLEFT", x, -7)
        r.stripe:SetPoint("BOTTOMLEFT", x, 7)
        x = x + 11
    end
    local iconSize = opts.icon or 22
    r.icon = P.Icon(r, iconSize)
    r.icon:SetPoint("LEFT", x, 0)
    x = x + iconSize + 10
    r.textX = x
    r.name = P.Text(r, "body")
    r.name:SetWordWrap(true)
    r.num = P.Text(r, "body", "RIGHT")
    r.num:Tone(FAINT)
    r.num:SetPoint("RIGHT", -10, 0)
    r.dot = r:CreateTexture(nil, "OVERLAY")
    r.dot:SetTexture(K.TEX .. "ui-disc", nil, nil, "TRILINEAR")
    r.dot:SetSize(6, 6)
    r.dot:SetVertexColor(P.CHANGED[1], P.CHANGED[2], P.CHANGED[3], 1)
    r.dot:Hide()
    if opts.sub then
        r.sub = P.Text(r, "sub")
        r.sub:SetWordWrap(true)
    end
    function r:Paint()
        local a = self.selected and RAISE or (self.hover and PANEL + 0.02 or 0)
        self.bg:SetColor(1, 1, 1, a)
        self.marker:SetShown(self.selected and true or false)
        if self.selected then self.marker:SetVertexColor(accent()) end
        local c = self.dimmed and FAINT or TEXT
        self.name:SetTextColor(c[1], c[2], c[3])
        self.icon:SetDim(self.dimmed)
    end
    -- name, optional number on the right, optional summary line, changed dot
    function r:Set(name, num, sub, changed)
        local w = self:GetWidth() or 200
        if w < 60 then w = 200 end
        self.num:SetText(num and tostring(num) or "")
        local right = 10 + ((num and num ~= "") and (P.WidthOf(self.num) + 8) or 0)
        self.dot:SetShown(changed and true or false)
        self.dot:ClearAllPoints()
        self.dot:SetPoint("RIGHT", -right, 0)
        if changed then right = right + 14 end
        local tw = math.max(40, w - self.textX - right)
        local h = P.Wrap(self.name, tw, name or "")
        self.name:ClearAllPoints()
        if self.sub then
            local sh = (sub and sub ~= "") and (P.Wrap(self.sub, tw, sub) + 3) or 0
            if sh == 0 then self.sub:SetText("") end
            local total = h + sh
            local rowH = math.max(self.minH, total + 14)
            self:SetHeight(rowH)
            self.name:SetPoint("TOPLEFT", self.textX, -math.floor((rowH - total) / 2))
            self.sub:ClearAllPoints()
            self.sub:SetPoint("TOPLEFT", self.name, "BOTTOMLEFT", 0, -3)
        else
            self:SetHeight(math.max(self.minH, h + 14))
            self.name:SetPoint("LEFT", self.textX, 0)
        end
        self:Paint()
        return self:GetHeight()
    end
    function r:SetSelected(v) self.selected = v and true or false; self:Paint() end
    r:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    r:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    r:Paint()
    return r
end

-- on/off: the kit's own pill switch
function P.Switch(parent, onChange) return K.Switch(parent, onChange) end

-- A choice. Plain when not chosen; the chosen one gets a soft accent fill and the accent outline.
function P.Chip(parent, text, onClick)
    local c = CreateFrame("Button", nil, parent)
    c:SetHeight(26)
    c.bg = P.Fill(c, 13)
    c.ring = P.Ring(c, 13)
    c.t = P.Text(c, "body", "CENTER")
    c.t:SetPoint("CENTER")
    function c:SetText(v)
        self.t:SetText(v or "")
        self:SetWidth(P.WidthOf(self.t) + 24)
    end
    function c:Paint()
        local r, g, b = accent()
        if self.on then
            self.bg:SetColor(r, g, b, 0.16)
            self.ring:SetColor(r, g, b, 1)
            self.t:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
        else
            self.bg:SetColor(1, 1, 1, self.hover and HOVER or RAISE)
            self.ring:SetColor(0, 0, 0, 0)
            local m = self.hover and TEXT or MUTED
            self.t:SetTextColor(m[1], m[2], m[3])
        end
    end
    function c:SetOn(v) self.on = v and true or false; self:Paint() end
    c:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    c:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    c:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    c:SetText(text)
    K.paint(function() c:Paint() end)
    return c
end

-- a row of chips where one is chosen; wraps onto more lines when it has to
function P.Chips(parent, labels, onPick)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(26)
    f.chips = {}
    for i, label in ipairs(labels) do
        f.chips[i] = P.Chip(f, label, function() if onPick then onPick(i) end end)
    end
    function f:SetValue(i) for k, c in ipairs(self.chips) do c:SetOn(k == i) end end
    function f:Lay(width)
        local x, y = 0, 0
        for _, c in ipairs(self.chips) do
            local w = c:GetWidth()
            if x > 0 and x + w > width then x, y = 0, y + 32 end
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", x, -y)
            x = x + w + 6
        end
        self:SetHeight(y + 26)
        return y + 26
    end
    return f
end

-- A text box: a raised rounded field with no outline. onCommit gets the text on Enter or on leaving.
function P.Input(parent, onCommit, icon)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(30)
    f.bg = P.Fill(f, 7)
    f.bg:SetColor(1, 1, 1, RAISE)
    local e = CreateFrame("EditBox", nil, f)
    local left = 11
    if icon then
        f.icon = P.Glyph(f, icon, 14, 3)
        f.icon:SetPoint("LEFT", 10, 0)
        left = 32
    end
    e:SetPoint("TOPLEFT", left, 0)
    e:SetPoint("BOTTOMRIGHT", -10, 0)
    e:SetAutoFocus(false)
    K.Type(e, K.Style.type.body)
    e:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
    e:SetMaxLetters(120)
    f.box = e
    f.ghost = P.Text(f, "body")
    f.ghost:Tone(FAINT)
    f.ghost:SetPoint("LEFT", left, 0)
    -- the grey stand-in text shows only while the box is empty and only when it fits
    local function ghost()
        local room = (f:GetWidth() or 0) - left - 10
        f.ghost:SetShown((e:GetText() or "") == "" and (f.ghostText or "") ~= "" and (room <= 0 or P.WidthOf(f.ghost) <= room))
    end
    f:SetScript("OnSizeChanged", ghost)
    function f:SetGhost(t) self.ghostText = t; self.ghost:SetText(t or ""); ghost() end
    local function commit()
        if (f.committed or "") ~= e:GetText() then
            f.committed = e:GetText()
            if onCommit then onCommit(f.committed) end
        end
    end
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEscapePressed", function(self) self:SetText(f.committed or ""); self:ClearFocus() end)
    e:SetScript("OnEditFocusGained", function() f.bg:SetColor(1, 1, 1, HOVER) end)
    e:SetScript("OnEditFocusLost", function() f.bg:SetColor(1, 1, 1, RAISE); commit() end)
    e:SetScript("OnTextChanged", function(self, user)
        ghost()
        if user and f.onType then f.onType(self:GetText()) end
    end)
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", function() e:SetFocus() end)
    function f:SetValue(v)
        self.committed = v and tostring(v) or ""
        if not e:HasFocus() then e:SetText(self.committed) end
        ghost()
    end
    function f:GetValue() return e:GetText() end
    return f
end

-- Buttons: "primary" is the one filled accent button of a page, "quiet" is plain text that lights
-- up under the mouse, "soft" is a raised block. The button is as wide as its words.
function P.Button(parent, text, kind, icon, onClick)
    local b = CreateFrame("Button", nil, parent)
    b.kind = kind or "quiet"
    b:SetHeight(K.Style.height.button)
    b.bg = P.Fill(b, 7)
    b.t = P.Text(b, "body", "CENTER")
    if icon then b.icon = P.Glyph(b, icon, 14, 1) end
    function b:SetIcon(name) if self.icon then self.icon:SetTexture(K.TEX .. name) end end
    function b:SetText(v)
        self.t:SetText(v or "")
        local tw = (v and v ~= "") and P.WidthOf(self.t) or 0
        local iw = self.icon and 14 or 0
        local gap = (tw > 0 and iw > 0) and 7 or 0
        self:SetWidth(tw > 0 and (tw + iw + gap + 26) or 30)
        self.t:ClearAllPoints()
        if self.icon then
            self.icon:ClearAllPoints()
            self.icon:SetPoint("LEFT", self, "CENTER", -(tw + gap + iw) / 2, 0)
            self.t:SetPoint("LEFT", self.icon, "RIGHT", gap, 0)
        else
            self.t:SetPoint("CENTER")
        end
    end
    function b:Paint()
        local r, g, bl = accent()
        local off = self.off
        if self.kind == "primary" then
            self.bg:SetColor(r, g, bl, off and 0.3 or (self.hover and 1 or 0.9))
            self.t:SetTextColor(0.07, 0.06, 0.14)
            self.t:SetShadowColor(0, 0, 0, 0)
            if self.icon then self.icon:SetVertexColor(0.07, 0.06, 0.14, 1) end
        else
            local base = (self.kind == "soft" or self.on) and RAISE or 0
            self.bg:SetColor(1, 1, 1, (self.hover and not off) and HOVER or base)
            local c = ((self.hover or self.on) and not off) and TEXT or MUTED
            self.t:SetTextColor(c[1], c[2], c[3], off and 0.45 or 1)
            self.t:SetShadowColor(0, 0, 0, 0.55)
            if self.icon then self.icon:SetVertexColor(c[1], c[2], c[3], off and 0.45 or 1) end
        end
    end
    function b:SetOff(v) self.off = v and true or false; self:SetEnabled(not self.off); self:Paint() end
    function b:SetOn(v) self.on = v and true or false; self:Paint() end
    function b:SetKind(k) self.kind = k; self:Paint() end
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    K.Feedback(b)
    b:SetText(text)
    K.paint(function() b:Paint() end)
    return b
end

-- a small text link ("Remove", "Reset")
function P.Link(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b.t = P.Text(b, "sub", "RIGHT")
    b.t:SetPoint("RIGHT")
    function b:SetText(v)
        self.t:SetText(v or "")
        self:SetSize(P.WidthOf(self.t) + 4, 20)
    end
    b:SetScript("OnEnter", function(self) self.t:Tone(TEXT) end)
    b:SetScript("OnLeave", function(self) self.t:Tone(MUTED) end)
    b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    b:SetText(text)
    return b
end

-- the little mark beside a setting you changed: click it to put the pack's value back
function P.ResetMark(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    b.g = P.Glyph(b, "rp-reset", 12, 1)
    b.g:SetPoint("CENTER")
    K.paint(function() b.g:SetVertexColor(P.CHANGED[1], P.CHANGED[2], P.CHANGED[3], 0.9) end)
    b:SetScript("OnEnter", function(self) self.g:SetVertexColor(1, 1, 1, 1) end)
    b:SetScript("OnLeave", function(self) self.g:SetVertexColor(P.CHANGED[1], P.CHANGED[2], P.CHANGED[3], 0.9) end)
    b:SetScript("OnClick", function() if onClick then onClick() end end)
    P.Tip(b, "Reset")
    return b
end

-- A dropdown: a raised field showing the choice, with an arrow. Long choices wrap.
function P.Drop(parent, onOpen)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(K.Style.height.button)
    b.label = P.Text(b, "body")
    b.label:SetPoint("LEFT", 9, 0)
    if Addon.Native then
        b.bg = P.Fill(b, 7)
        b.arrow = P.Glyph(b, "rp-down", 12, 2)
        b.arrow:SetPoint("RIGHT", -10, 0)
        function b:Paint() self.bg:SetColor(1, 1, 1, self.hover and HOVER or RAISE) end
    else
        b.bg, b.bd = K.ControlPlate(b)
        b.arrow = K.FieldArrow(b)
        function b:Paint()
            local hot = self.hover or self.fcOpen
            self.bg:Set(hot and "button" or "field", 1)
            self.bd:Set(hot and "accent" or "border", 1)
            K.FieldState(self, self.arrow, hot, self:IsEnabled())
        end
        function b:SetMenuOpen(open) self.fcOpen = open; self:Paint() end
        K.Feedback(b)
        K.paint(function() b:Paint() end)
    end
    function b:Fit()
        local w = self:GetWidth() or 0
        if w < 60 then return end
        self:SetHeight(math.max(30, P.Wrap(self.label, w - 38) + 14))
    end
    function b:SetText(v) self.label:SetText(v or ""); self:Fit() end
    -- as wide as its words (for dropdowns that sit on a line of their own)
    function b:Hug(min, max)
        self.label:SetWordWrap(false)
        self.label:SetWidth(0)
        local w = math.max(min or 80, P.WidthOf(self.label) + 40)
        if max and w > max then w = max end
        self:SetWidth(w)
        self:Fit()
    end
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    b:SetScript("OnClick", function(self) if onOpen then onOpen(self) end end)
    b:HookScript("OnSizeChanged", function(self) self:Fit() end)
    b:Paint()
    return b
end

-- a number with minus and plus
function P.Stepper(parent, minV, maxV, step, onChange, suffix)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(124, 30)
    s.bg = P.Fill(s, 7)
    s.bg:SetColor(1, 1, 1, RAISE)
    s.minV, s.maxV = minV, maxV
    function s:SetRange(a, b) self.minV, self.maxV = a, b end
    local function bump(delta)
        local v = math.max(s.minV, math.min(s.maxV, (s.value or s.minV) + delta))
        if v ~= s.value then s:SetValue(v); if onChange then onChange(v) end end
    end
    local function btn(icon, point, delta)
        local b = CreateFrame("Button", nil, s)
        b:SetSize(30, 30)
        b:SetPoint(point, 0, 0)
        b.g = P.Glyph(b, icon, 12, 2)
        b.g:SetPoint("CENTER")
        b:SetScript("OnEnter", function(self) self.g:Tone(1) end)
        b:SetScript("OnLeave", function(self) self.g:Tone(2) end)
        b:SetScript("OnClick", function() bump(delta) end)
        return b
    end
    s.minus = btn("rp-minus", "LEFT", -step)
    s.plus = btn("rp-plus", "RIGHT", step)
    s.text = P.Text(s, "body", "CENTER")
    s.text:SetPoint("LEFT", s.minus, "RIGHT", 0, 0)
    s.text:SetPoint("RIGHT", s.plus, "LEFT", 0, 0)
    function s:SetValue(v)
        self.value = tonumber(v) or self.minV
        local txt
        if self.format then txt = self.format(self.value)
        else txt = ((self.value % 1 == 0) and tostring(self.value) or string.format("%.1f", self.value)) .. (suffix or "s") end
        self.text:SetText(txt)
        -- wide enough for what it says
        self:SetWidth(math.max(124, P.WidthOf(self.text) + 72))
    end
    return s
end

-- A colour square. With no colour of its own it shows the pack's colour.
function P.Swatch(parent, onChange)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(30, 30)
    s.edge = P.Fill(s, 7)
    s.edge:SetColor(1, 1, 1, 0.14)
    s.fill = P.Fill(s, 5.5, "ARTWORK", 0, 2, 2, 2, 2)
    function s:SetValue(rgb, fallback)
        self.value = type(rgb) == "table" and rgb[1] and rgb or nil
        self.fallback = fallback
        local c = self.value or fallback or { 1, 1, 1 }
        self.fill:SetColor(c[1], c[2], c[3], 1)
    end
    s:SetScript("OnEnter", function(self) self.edge:SetColor(1, 1, 1, 0.34) end)
    s:SetScript("OnLeave", function(self) self.edge:SetColor(1, 1, 1, 0.14) end)
    s:SetScript("OnClick", function(self)
        if K.OpenColorPicker then K.OpenColorPicker(self.value or self.fallback, function(c) if onChange then onChange(c) end end) end
    end)
    P.Tip(s, "Colour")
    s:SetValue(nil)
    return s
end

-- a small rounded label ("Raid damage", "Mythic")
function P.Tag(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(20)
    f.bg = P.Fill(f, 10)
    f.t = P.Text(f, "sub", "CENTER")
    f.t:SetPoint("CENTER")
    function f:Set(text, colour)
        self.t:SetText(text or "")
        self:SetWidth(P.WidthOf(self.t) + 18)
        if colour then
            self.bg:SetColor(colour[1], colour[2], colour[3], 0.2)
            self.t:SetTextColor(math.min(1, colour[1] * 0.55 + 0.45), math.min(1, colour[2] * 0.55 + 0.45), math.min(1, colour[3] * 0.55 + 0.45))
        else
            self.bg:SetColor(1, 1, 1, RAISE)
            self.t:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
        end
    end
    return f
end

-- two or more views to switch between: the open one is a raised block
function P.Segment(parent, labels, onPick)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(34)
    f.bg = P.Fill(f, 9)
    f.bg:SetColor(1, 1, 1, PANEL)
    f.btns = {}
    local x = 3
    for i, label in ipairs(labels) do
        local b = CreateFrame("Button", nil, f)
        b.bg = P.Fill(b, 7)
        b.t = P.Text(b, "body", "CENTER")
        b.t:SetPoint("CENTER")
        b.t:SetText(label)
        b:SetSize(P.WidthOf(b.t) + 30, 28)
        b:SetPoint("LEFT", x, 0)
        x = x + b:GetWidth() + 2
        function b:Paint()
            local on = f.value == i
            self.bg:SetColor(1, 1, 1, on and (RAISE + 0.03) or (self.hover and PANEL or 0))
            local c = (on or self.hover) and TEXT or MUTED
            self.t:SetTextColor(c[1], c[2], c[3])
        end
        b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
        b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
        b:SetScript("OnClick", function() if onPick then onPick(i) end end)
        f.btns[i] = b
    end
    f:SetWidth(x + 1)
    function f:SetValue(i) self.value = i; for _, b in ipairs(self.btns) do b:Paint() end end
    f:SetValue(1)
    return f
end

-- A scrolling area with a slim bar that only shows when there is more to see.
function P.Scroll(parent)
    local s = CreateFrame("ScrollFrame", nil, parent)
    s:EnableMouseWheel(true)
    local body = CreateFrame("Frame", nil, s)
    body:SetSize(100, 10)
    s:SetScrollChild(body)
    s.body = body
    local bar = CreateFrame("Slider", nil, s)
    bar:SetPoint("TOPLEFT", s, "TOPRIGHT", 3, -2)
    bar:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 3, 2)
    bar:SetWidth(4)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    local thumb = bar:CreateTexture(nil, "ARTWORK")
    thumb:SetTexture(WHITE)
    thumb:SetSize(4, 40)
    thumb:SetVertexColor(1, 1, 1, 0.16)
    bar:SetThumbTexture(thumb)
    bar:Hide()
    s.bar = bar
    bar:SetScript("OnValueChanged", function(_, v) s:SetVerticalScroll(v) end)
    bar:SetScript("OnEnter", function() thumb:SetVertexColor(1, 1, 1, 0.3) end)
    bar:SetScript("OnLeave", function() thumb:SetVertexColor(1, 1, 1, 0.16) end)
    s:SetScript("OnScrollRangeChanged", function(self, _, range)
        range = range or self:GetVerticalScrollRange() or 0
        bar:SetMinMaxValues(0, range)
        bar:SetShown(range > 0.5)
        local h = self:GetHeight() or 100
        thumb:SetHeight(math.max(24, h * h / (h + range)))
        if self:GetVerticalScroll() > range then self:SetVerticalScroll(range) end
    end)
    s:SetScript("OnVerticalScroll", function(_, v) if bar:GetValue() ~= v then bar:SetValue(v) end end)
    s:SetScript("OnMouseWheel", function(self, d)
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 44)))
    end)
    s:SetScript("OnSizeChanged", function(self, w)
        body:SetWidth(w)
        if self.onWidth then self.onWidth(w) end
    end)
    return s
end

-- One part of an ability ("Alert", "On cast"): a header with a switch, its name and a one-line
-- summary. Closed, it is just that line; open, it gets a thin outline and shows its body.
function P.Section(parent, title, onSwitch)
    local s = CreateFrame("Frame", nil, parent)
    s.bg = P.Fill(s, 9)
    s.bg:SetColor(1, 1, 1, PANEL)
    s.ring = P.Ring(s, 9)
    s.ring:SetColor(1, 1, 1, LINE + 0.03)
    s.ring:Hide()
    s.head = CreateFrame("Button", nil, s)
    s.head:SetPoint("TOPLEFT")
    s.head:SetPoint("TOPRIGHT")
    s.head:SetHeight(46)
    local x = 16
    if onSwitch then
        s.switch = P.Switch(s.head, function(v) onSwitch(v) end)
        s.switch:SetPoint("LEFT", 16, 0)
        x = 16 + 34 + 12
    end
    s.titleX = x
    s.title = P.Text(s.head, "heading")
    s.title:SetPoint("LEFT", x, 0)
    s.title:SetText(title or "")
    s.mark = P.ResetMark(s.head)
    s.mark:SetPoint("LEFT", s.title, "RIGHT", 6, 0)
    s.mark:Hide()
    s.chev = P.Glyph(s.head, "rp-right", 12, 3)
    s.chev:SetPoint("RIGHT", -16, 0)
    s.summary = P.Text(s.head, "sub", "RIGHT")
    s.summary:SetWordWrap(true)
    s.body = CreateFrame("Frame", nil, s)
    s.body:Hide()
    s.bodyH = 0
    function s:Lay()
        local w = self:GetWidth() or 400
        if w < 100 then w = 400 end
        local left = self.titleX + P.WidthOf(self.title) + (self.mark:IsShown() and 26 or 0) + 16
        self.summary:ClearAllPoints()
        local sh = P.Wrap(self.summary, math.max(60, w - left - 38))
        self.summary:SetPoint("RIGHT", self.chev, "LEFT", -10, 0)
        local headH = math.max(46, sh + 24)
        self.head:SetHeight(headH)
        self.body:ClearAllPoints()
        self.body:SetPoint("TOPLEFT", 16, -headH)
        self.body:SetPoint("TOPRIGHT", -16, -headH)
        self.body:SetHeight(math.max(1, self.bodyH))
        self.body:SetShown(self.open and true or false)
        self.ring:SetShown(self.open and true or false)
        self.chev:SetTexture(K.TEX .. (self.open and "rp-down" or "rp-right"))
        self:SetHeight(headH + (self.open and (self.bodyH + 16) or 0))
        return self:GetHeight()
    end
    function s:BodyWidth()
        local w = self:GetWidth() or 400
        if w < 100 then w = 400 end
        return w - 32
    end
    function s:SetSummary(t) self.summary:SetText(t or "") end
    function s:SetOn(v)
        if self.switch then self.switch:SetValue(v) end
        local c = (v or not self.switch) and TEXT or MUTED
        self.title:SetTextColor(c[1], c[2], c[3])
    end
    function s:SetChanged(v, onReset)
        self.mark:SetShown(v and true or false)
        self.mark:SetScript("OnClick", function() if onReset then onReset() end end)
    end
    s.head:SetScript("OnClick", function() if s.onToggle then s.onToggle(not s.open) end end)
    s.head:SetScript("OnEnter", function() s.chev:Tone(1); s.bg:SetColor(1, 1, 1, PANEL + 0.015) end)
    s.head:SetScript("OnLeave", function() s.chev:Tone(3); s.bg:SetColor(1, 1, 1, PANEL) end)
    return s
end

-- A plain rounded panel
function P.Panel(parent, radius, alpha)
    local f = CreateFrame("Frame", nil, parent)
    f.bg = P.Fill(f, radius or 9)
    f.bg:SetColor(1, 1, 1, alpha or PANEL)
    return f
end
