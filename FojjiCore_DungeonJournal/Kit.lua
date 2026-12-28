local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local UIStyle = Addon.UIKit
local Style = UIStyle.Style
local Kit = {}
FDJ.Kit = Kit

local C = FDJ.Colors
local L = FDJ.L

local function rgb(color, alpha)
    return color[1], color[2], color[3], (alpha or 1) * (color.a or 1)
end
Kit.RGB = rgb

local fills = setmetatable({}, { __mode = "k" })
local texts = setmetatable({}, { __mode = "k" })
local painters = {}

function Kit.Repaint()
    for tex, spec in pairs(fills) do tex:SetColorTexture(rgb(spec[1], spec[2])) end
    for fs, color in pairs(texts) do fs:SetTextColor(rgb(color)) end
    for _, fn in ipairs(painters) do fn() end
end

function Kit.OnRepaint(fn)
    painters[#painters + 1] = fn
end

function Kit.Fill(frame, color, alpha, layer, sub)
    local tex = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
    tex:SetAllPoints()
    tex:SetColorTexture(rgb(color, alpha))
    fills[tex] = { color, alpha }
    return tex
end

function Kit.Paint(tex, color, alpha)
    tex:SetColorTexture(rgb(color, alpha))
    local fill = fills[tex]
    if fill then fill[1], fill[2] = color, alpha else fills[tex] = { color, alpha } end
end

function Kit.Edge(frame, color, alpha)
    local list = {}
    for i = 1, 4 do
        local tex = frame:CreateTexture(nil, "BORDER")
        Kit.Paint(tex, color or C.borderDim, alpha)
        list[i] = tex
    end
    list[1]:SetPoint("TOPLEFT")
    list[1]:SetPoint("TOPRIGHT")
    list[2]:SetPoint("BOTTOMLEFT")
    list[2]:SetPoint("BOTTOMRIGHT")
    UIStyle.Edges(list[1], list[2], list[3], list[4])
    frame.edges = list
    return list
end

function Kit.EdgeColor(frame, color, alpha)
    if frame.fcRim then frame.fcRim:SetVertexColor(rgb(color, alpha)) return end
    for _, tex in ipairs(frame.edges or {}) do Kit.Paint(tex, color, alpha) end
end

function Kit.Line(frame, side, color, alpha, inset, weight)
    local tex = frame:CreateTexture(nil, "BORDER")
    inset = inset or 0
    if side == "BOTTOM" or side == "TOP" then
        tex:SetPoint(side .. "LEFT", inset, 0)
        tex:SetPoint(side .. "RIGHT", -inset, 0)
        UIStyle.PixelLine(tex, false, weight)
    else
        tex:SetPoint("TOP" .. side, 0, -inset)
        tex:SetPoint("BOTTOM" .. side, 0, inset)
        UIStyle.PixelLine(tex, true, weight)
    end
    Kit.Paint(tex, color or C.borderDim, alpha)
    if Addon.Native and Addon.Skin and (side == "BOTTOM" or side == "TOP") and (alpha == nil or alpha >= 0.8) then Addon.Skin.Rule(tex) end
    return tex
end

function Kit.Gradient(frame, orientation, color, fromAlpha, toAlpha, layer, sub)
    local tex = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub)
    tex:SetColorTexture(1, 1, 1, 1)
    local function apply()
        if tex.SetGradient and CreateColor then
            pcall(tex.SetGradient, tex, orientation, CreateColor(color[1], color[2], color[3], fromAlpha), CreateColor(color[1], color[2], color[3], toAlpha))
        else
            tex:SetColorTexture(rgb(color, (fromAlpha + toAlpha) / 2))
        end
    end
    apply()
    Kit.OnRepaint(apply)
    return tex
end

local SIZES = { tiny = Style.type.count, small = Style.type.body, normal = Style.type.section, large = 16, huge = 22, title = Style.type.heading }
function Kit.SetFont(fs, size)
    UIStyle.Type(fs, SIZES[size or "normal"] or tonumber(size) or 13)
end
Kit.PixelUnit = UIStyle.PixelUnit
Kit.Snap = UIStyle.SnapWindow

function Kit.Text(parent, size, color, justify, layer)
    local fs = Addon.Localize(parent:CreateFontString(nil, layer or "OVERLAY"))
    UIStyle.Type(fs, SIZES[size or "normal"] or tonumber(size) or 13, Style.shadow)
    color = color or C.text
    fs:SetTextColor(rgb(color))
    texts[fs] = color
    fs:SetJustifyH(justify or "LEFT")
    fs:SetSpacing(Style.leading)
    fs:SetWordWrap(false)
    function fs:SetTone(c)
        texts[self] = c
        self:SetTextColor(rgb(c))
    end
    return fs
end

local KIT_ALIAS = { ["fc:icon-font"] = "icon-text" }
local CRISP_COUNT = 32
local function lineIcon(name)
    if type(name) ~= "string" then return nil end
    local key = KIT_ALIAS[name] or (name:sub(1, 3) == "fc:" and name:sub(4)) or name
    local t = Addon.UIKit and Addon.UIKit.CRISP_LINE
    return t and t[key]
end
local function crispApply(tex)
    local c = tex.crisp
    local ppu = c and UIStyle.PixelsPerUnit(tex)
    if not ppu or c.ppu == ppu then return end
    c.ppu = ppu
    local n = math.max(8, math.min(40, math.floor(c.size * ppu + 0.5)))
    tex:SetSize(n / ppu, n / ppu)
    if c.n ~= n then
        c.n = n
        tex:SetTexture(FDJ.coreMedia .. "crisp\\line" .. c.sheet .. "-" .. n)
    end
    local l, r = c.slot / CRISP_COUNT, (c.slot + 1) / CRISP_COUNT
    if c.flip then l, r = r, l end
    tex:SetTexCoord(l, r, c.upside and 1 or 0, c.upside and 0 or 1)
end
function Kit.FlipGlyph(tex, on)
    if not tex.crisp then return end
    tex.crisp.upside, tex.crisp.ppu = on and true or nil, nil
    crispApply(tex)
end
function Kit.Crisp(tex, name, size, flip)
    local e = lineIcon(name)
    local want = size or (tex.crisp and tex.crisp.size) or tex:GetWidth()
    if not e then
        if tex.crisp then
            tex.crisp = nil
            tex:SetTexCoord(0, 1, 0, 1)
        end
        return false
    end
    local first = not tex.crisp
    if flip == nil and tex.crisp then flip = tex.crisp.flip end
    local c = tex.crisp or {}
    if c.sheet ~= e[1] then c.n = nil end
    c.sheet, c.slot, c.size, c.flip, c.ppu = e[1], e[2], want, flip, nil
    tex.crisp = c
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(true) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    crispApply(tex)
    local parent = tex:GetParent()
    if first and not tex.fcCrisp and parent and parent.HookScript then
        tex.fcCrisp = true
        UIStyle.ScaleLayout(tex, crispApply)
        parent:HookScript("OnShow", function() crispApply(tex) end)
    end
    return true
end

function Kit.SetGlyph(tex, name)
    if not Kit.Crisp(tex, name) then tex:SetTexture(FDJ.Glyph(name), nil, nil, "TRILINEAR") end
end

function Kit.Glyph(parent, name, size, color, layer)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    UIStyle.SnapTexture(tex)
    if not Kit.Crisp(tex, name, size) then
        tex:SetTexture(FDJ.Glyph(name), nil, nil, "TRILINEAR")
        tex:SetSize(size, size)
    end
    tex:SetVertexColor(rgb(color or C.text))
    return tex
end

function Kit.Mark(parent, size, glyph, color, sub)
    sub = sub or 5
    local plate = parent:CreateTexture(nil, "OVERLAY", nil, sub)
    plate:SetColorTexture(0.03, 0.03, 0.04, 0.88)
    plate:SetSize(size, size)
    local mark = Kit.Glyph(parent, glyph, size - 2, color, "OVERLAY")
    mark:SetDrawLayer("OVERLAY", sub + 1)
    mark:SetPoint("CENTER", plate)
    local show, hide = plate.Show, plate.Hide
    function plate:Show() show(self) mark:Show() end
    function plate:Hide() hide(self) mark:Hide() end
    function plate:SetShown(on) if on then self:Show() else self:Hide() end end
    plate.mark = mark
    return plate
end
function Kit.Tick(parent, size, sub) return Kit.Mark(parent, size, "fc:icon-check", C.good, sub) end

local LOGO = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
function Kit.Logo(tex)
    tex:SetTexture(LOGO .. "logo-small-base")
    tex:SetVertexColor(1, 1, 1)
    if tex.ring then return tex.ring end
    local layer, sub = tex:GetDrawLayer()
    local ring = tex:GetParent():CreateTexture(nil, layer or "ARTWORK", nil, math.min((sub or 0) + 1, 7))
    ring:SetAllPoints(tex)
    ring:SetTexture(LOGO .. "logo-small-arc")
    local function tint() ring:SetVertexColor(rgb(C.accent)) end
    tint()
    Kit.OnRepaint(tint)
    hooksecurefunc(tex, "Hide", function() ring:Hide() end)
    hooksecurefunc(tex, "Show", function() ring:Show() end)
    tex.ring = ring
    return ring
end

function Kit.Atlas(tex, atlases, fallback)
    if C_Texture and C_Texture.GetAtlasInfo and tex.SetAtlas then
        for _, atlas in ipairs(atlases) do
            if C_Texture.GetAtlasInfo(atlas) then
                -- smooth filtering: these are drawn smaller than their art, which looked jagged
                if not pcall(tex.SetAtlas, tex, atlas, false, "TRILINEAR") then tex:SetAtlas(atlas) end
                return true
            end
        end
    end
    tex:SetTexture(FDJ.Glyph(fallback))
    return false
end

-- the big map-pin art first (the minimap one is tiny and blurs when scaled up)
Kit.PIN_ATLAS = { "Waypoint-MapPin-Tracked", "Waypoint-MapPin-Minimap-Tracked", "Waypoint-MapPin-Untracked" }

function Kit.PinIcon(parent, size)
    local tex = parent:CreateTexture(nil, "ARTWORK")
    tex:SetSize(size, size)
    Kit.Atlas(tex, Kit.PIN_ATLAS, "ui-wowpin")
    return tex
end

-- Pin and waypoint buttons turn into a red cross once their spot is set;
-- clicking them again removes it.
local spotButtons = setmetatable({}, { __mode = "k" })
local spotDriver

local function spotIsSet(kind, m, x, y)
    if not (m and x and y) then return false end
    if kind == "pin" then
        return FDJ.Pins and FDJ.Pins.NativeAt and FDJ.Pins.NativeAt(m, x, y) or false
    end
    return FDJ.WP and FDJ.WP.FindAt and FDJ.WP.FindAt(m, x, y) ~= nil or false
end

-- Any pin/waypoint button: swap its icon for a red cross with a soft red
-- backing while its spot is set (b.icon is the normal icon).
function Kit.ShowCancel(b, on)
    if not b.cancel then
        b.xbg = b:CreateTexture(nil, "BACKGROUND", nil, 3)
        b.xbg:SetAllPoints()
        b.cancel = b:CreateTexture(nil, "ARTWORK", nil, 2)
        local w, h = b:GetSize()
        local g = math.floor(math.min(w, h) * 0.62 + 0.5)
        b.cancel:SetSize(g, g)
        b.cancel:SetPoint("CENTER")
        b.cancel:SetTexture(FDJ.Glyph("fc:wp-cancel"), nil, nil, "TRILINEAR")
    end
    b.isSet = on and true or false
    if b.isSet then
        b.cancel:SetVertexColor(Kit.RGB(C.bad))
        b.xbg:SetColorTexture(C.bad[1], C.bad[2], C.bad[3], b.hover and 0.26 or 0.13)
        b.xbg:Show()
        b.cancel:Show()
        if b.icon then b.icon:Hide() end
    else
        b.xbg:Hide()
        b.cancel:Hide()
        if b.icon then b.icon:Show() end
    end
end

-- Call from OnEnter/OnLeave so the red backing brightens on hover.
function Kit.CancelHover(b, hover)
    b.hover = hover or nil
    if b.isSet then
        if b.hl then b.hl:SetColorTexture(Kit.RGB(C.buttonHover, 0)) end
        Kit.ShowCancel(b, true)
    end
end

local function paintSpot(b) Kit.ShowCancel(b, b.isSet) end

local function syncSpot(b, changed)
    local ok, m, x, y = pcall(b.getSpot)
    if not ok then m = nil end
    if not changed and m == b.spotM and x == b.spotX and y == b.spotY then return end
    b.spotM, b.spotX, b.spotY = m, x, y
    local on = spotIsSet(b.kind, m, x, y) and true or false
    if on ~= b.isSet then
        b.isSet = on
        paintSpot(b)
        if b.hover and b:GetScript("OnEnter") then b:GetScript("OnEnter")(b) end
    end
end

-- Rows get reused for other spots, so visible buttons look again a few times a
-- second; the check stops by itself once none of them are on screen.
local function wakeSpots()
    if not spotDriver then
        spotDriver = CreateFrame("Frame")
        spotDriver.t = 0
        spotDriver:SetScript("OnUpdate", function(self, dt)
            self.t = self.t + dt
            if self.t < 0.3 then return end
            self.t = 0
            local any = false
            for b in pairs(spotButtons) do
                if b:IsVisible() then
                    any = true
                    syncSpot(b)
                end
            end
            if not any then self:Hide() end
        end)
    end
    spotDriver:Show()
end

function Kit.SyncSpotButtons()
    for b in pairs(spotButtons) do
        if b:IsVisible() then syncSpot(b, true) end
    end
end
FDJ:On("FDJ_WAYPOINTS", function() Kit.SyncSpotButtons() end)
FDJ:On("FDJ_PINS", function() Kit.SyncSpotButtons() end)

local function spotButton(parent, size, kind, getSpot)
    local b = FDJ.NewFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.kind, b.getSpot = kind, getSpot
    b.hl = Kit.Fill(b, C.buttonHover, 0, "BACKGROUND", 2)
    if kind == "pin" then
        b.icon = Kit.PinIcon(b, math.floor(size * 0.86 + 0.5))
    else
        b.icon = b:CreateTexture(nil, "ARTWORK")
        local g = math.floor(size * 0.68 + 0.5)
        b.icon:SetSize(g, g)
        b.icon:SetTexture(FDJ.Glyph("fc:wp-arrow"), nil, nil, "TRILINEAR")
        b.icon:SetVertexColor(Kit.RGB(C.accent))
    end
    b.icon:SetPoint("CENTER")
    Kit.ShowCancel(b, false)
    b:SetScript("OnEnter", function(self)
        self.hover = true
        if self.isSet then
            self.hl:SetColorTexture(Kit.RGB(C.buttonHover, 0))
            paintSpot(self)
        else
            self.hl:SetColorTexture(Kit.RGB(C.buttonHover, 1))
        end
        local _, _, _, label = getSpot()
        if self.isSet then
            Kit.Tip(self, kind == "pin" and "Remove the map pin" or (label and (Addon.Tr("Remove the Fojji waypoint for %s"):format(label)) or "Remove this Fojji waypoint"))
        elseif kind == "pin" then
            Kit.Tip(self, self.tipTitle or (label and (Addon.Tr("Set the map pin on %s"):format(label)) or "Set the map pin here"), self.tipBody)
        else
            Kit.Tip(self, self.tipTitle or (label and (Addon.Tr("Add a Fojji waypoint for %s"):format(label)) or "Add a Fojji waypoint here"), self.tipBody)
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.hover = nil
        self.hl:SetColorTexture(Kit.RGB(C.buttonHover, 0))
        if self.isSet then paintSpot(self) end
        Kit.HideTip()
    end)
    b:SetScript("OnClick", function(self)
        local m, x, y, label = getSpot()
        if not (m and x and y) then return end
        if spotIsSet(kind, m, x, y) then
            if kind == "pin" then
                if FDJ.Pins and FDJ.Pins.ClearOwn then
                    FDJ.Pins.ClearOwn()
                    FDJ:Emit("FDJ_PINS")
                end
            elseif FDJ.WP then
                local wp = FDJ.WP.FindAt(m, x, y)
                if wp then FDJ.WP.Remove(wp) end
            end
        elseif kind == "pin" then
            FDJ.Pins.WaypointAt(m, x, y, label)
        elseif FDJ.WP then
            FDJ.WP.Add(m, x, y, label, { focus = true })
        end
        syncSpot(self, true)
        if self.hover then self:GetScript("OnEnter")(self) end
    end)
    b:HookScript("OnShow", function(self)
        syncSpot(self, true)
        wakeSpots()
    end)
    spotButtons[b] = true
    wakeSpots()
    return b
end
function Kit.MapPinButton(parent, size, getSpot) return spotButton(parent, size or 26, "pin", getSpot) end
function Kit.WaypointButton(parent, size, getSpot) return spotButton(parent, size or 26, "way", getSpot) end

function Kit.Pill(parent)
    local f = FDJ.NewFrame("Frame", nil, parent)
    f:SetHeight(18)
    f.bg = Kit.Fill(f, C.shadow, 0.72)
    f.accent = f:CreateTexture(nil, "ARTWORK")
    f.accent:SetPoint("TOPLEFT")
    f.accent:SetPoint("BOTTOMLEFT")
    f.accent:SetWidth(2)
    f.text = Kit.Text(f, "tiny", C.white, "LEFT")
    f.text:SetPoint("LEFT", 7, 0)
    function f:Set(text, color)
        if not text or text == "" then
            self:Hide()
            return
        end
        self.text:SetText(text)
        self.accent:SetColorTexture(rgb(color or C.accent))
        self:SetWidth(self.text:GetStringWidth() + 13)
        self:Show()
    end
    f:EnableMouse(false)
    return f
end

local tipShow
function Kit.Tip(owner, title, body, anchor)
    tipShow(owner, title, body, anchor)
    -- put it back if something hides it straight after it opens (see UIKit.KeepTip)
    local UK = Addon.UIKit
    if UK and UK.KeepTip then UK.KeepTip(owner, function(o) tipShow(o, title, body, anchor) end) end
end
tipShow = function(owner, title, body, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetText(Addon.TrText(title), 1, 1, 1)
    if type(body) == "string" then
        GameTooltip:AddLine(Addon.TrText(body), C.muted[1], C.muted[2], C.muted[3], true)
    elseif type(body) == "table" then
        for _, line in ipairs(body) do
            if type(line) == "table" then
                local tint = line[3] or C.muted
                GameTooltip:AddDoubleLine(Addon.TrText(line[1]), Addon.TrText(line[2]), 0.9, 0.91, 0.93, tint[1], tint[2], tint[3])
            else
                GameTooltip:AddLine(Addon.TrText(line), C.muted[1], C.muted[2], C.muted[3], true)
            end
        end
    end
    GameTooltip:Show()
end

-- Journal item tooltips don't open the "Equipped" comparison by themselves: only with Shift (the
-- game's compare key). If the game is set to always compare, that setting is paused while one of
-- our item tooltips is up and put back the moment it goes, so tooltips anywhere else (and other
-- addons) are untouched. Nothing about the tooltip itself is hooked or changed.
local compareHeld
local function getCVar(k)
    if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(k) end
    return GetCVar and GetCVar(k)
end
local function setCVar(k, v)
    if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, k, v) elseif SetCVar then pcall(SetCVar, k, v) end
end
local function restoreCompare()
    if compareHeld then
        compareHeld = nil
        if FDJ.db then FDJ.db.compareHeld = nil end
        setCVar("alwaysCompareItems", "1")
    end
end
-- a crash while it was paused: put it back at the next login
FDJ:On("PLAYER_LOGIN", function()
    if FDJ.db and FDJ.db.compareHeld then
        FDJ.db.compareHeld = nil
        if not InCombatLockdown() then setCVar("alwaysCompareItems", "1") end
    end
end)
local function holdCompare()
    if compareHeld or InCombatLockdown() then return end
    if getCVar("alwaysCompareItems") == "1" then
        compareHeld = true
        if FDJ.db then FDJ.db.compareHeld = true end
        setCVar("alwaysCompareItems", "0")
        if not Kit.compareHooked then
            Kit.compareHooked = true
            GameTooltip:HookScript("OnHide", restoreCompare)
        end
    end
end
-- a /reload with it paused: put it back
FDJ:On("PLAYER_LOGOUT", restoreCompare)

local function hideTip(left)
    -- stop putting a tooltip back (UIKit.KeepTip) once we've been asked to hide it
    local UK = Addon.UIKit
    if UK and UK.CancelTip then UK.CancelTip() end
    -- another frame's tooltip that's still under the mouse is left alone: a window of ours closing
    -- or redrawing elsewhere shouldn't take away a tooltip the player is reading
    local owner = GameTooltip:GetOwner()
    if owner and owner ~= UIParent and owner ~= left and not owner.fdjTip and UIStyle.MouseOn(owner) then
        restoreCompare()
        return
    end
    GameTooltip:Hide()
    restoreCompare()
end
Kit.HideTip = hideTip

function FDJ.ItemTip(itemID)
    holdCompare()
    local _, link = C_Item.GetItemInfo(itemID)
    if link then GameTooltip:SetHyperlink(link) else GameTooltip:SetItemByID(itemID) end
end

local Skin = Addon.Skin
local function native() return Addon.Native and Skin ~= nil end

local INK_DARK = { 0.05, 0.05, 0.07 }
function Kit.InkOn(c)
    local function lin(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
    if 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3]) > 0.179 then return INK_DARK end
    return C.white
end

local function buttonPaint(self)
    local enabled = self:IsEnabled()
    local hot = self.hot and enabled
    local kind = self.kind or "ghost"
    if self.nativeArrow then return end
    if self.nativeDropdown then
        if self.label then self.label:SetTextColor(enabled and 1 or 0.5, enabled and 1 or 0.5, enabled and 1 or 0.5) end
        return
    end
    if self.nativeArt then
        self:NativeState(false)
        if self.label then Skin.ButtonText(self.label, enabled, hot or self.active) end
        if self.glyph and not self.game and not self.keepColor then
            if enabled then self.glyph:SetVertexColor(1, (hot or self.active) and 1 or 0.82, (hot or self.active) and 1 or 0) else self.glyph:SetVertexColor(0.5, 0.5, 0.5) end
        end
        return
    end
    if self.menuArrow then UIStyle.FieldState(self, self.menuArrow, hot, enabled) end
    if self.active or self.fcOpen then
        local c, k, t = C.accent, C.button, hot and 0.34 or 0.24
        self.bg:SetColorTexture(k[1] + (c[1] - k[1]) * t, k[2] + (c[2] - k[2]) * t, k[3] + (c[3] - k[3]) * t, k.a or 1)
        Kit.EdgeColor(self, C.accent, 0.85)
    elseif kind == "primary" and enabled then
        self.bg:SetColorTexture(UIStyle.ActionFill(hot))
        Kit.EdgeColor(self, C.accent, hot and 1 or 0.62)
    elseif kind == "flat" then
        self.bg:SetColorTexture(rgb(C.buttonHover, hot and 1 or 0))
        Kit.EdgeColor(self, C.border, 0)
    else
        local base = self.menuArrow and (hot and C.button or C.field) or (hot and C.buttonHover or C.button)
        self.bg:SetColorTexture(rgb(base, enabled and 1 or 0.55))
        Kit.EdgeColor(self, hot and C.muted or C.border, hot and 0.6 or 1)
    end
    local primary = kind == "primary" and enabled
    if self.label then
        local tone = not enabled and C.dim or ((self.active or self.fcOpen or hot or primary) and C.white) or self.ink or C.text
        self.label:SetTone(tone)
        self.label:SetShadowColor(0, 0, 0, primary and 0 or Style.shadow)
    end
    if self.glyph then
        if self.game then
            self.glyph:SetDesaturated(not enabled)
            self.glyph:SetVertexColor(1, 1, 1, enabled and 1 or 0.5)
        elseif not self.keepColor then
            local tint = not enabled and C.dim or (primary and C.white) or ((self.active or self.fcOpen) and C.accent) or (hot and C.white) or self.ink or C.tab
            self.glyph:SetVertexColor(rgb(tint, enabled and 1 or 0.55))
        end
    end
end
Kit.ButtonPaint = buttonPaint

local function tipEnter(self)
    self.hot = true
    buttonPaint(self)
    if self.tip then Kit.Tip(self, self.tip, self.tipBody) end
end

local function tipLeave(self)
    self.hot = false
    buttonPaint(self)
    hideTip()
end

local function setActive(self, on)
    self.active = on and true or false
    buttonPaint(self)
end

local function setMenuOpen(self, open)
    self.fcOpen = open
    buttonPaint(self)
end

local function setLabel(self, text)
    self.label:SetText(text)
    if self.autoWidth then self:SetWidth(math.max(self.minWidth or 0, math.ceil(self.label.GetUnboundedStringWidth and self.label:GetUnboundedStringWidth() or self.label:GetStringWidth()) + ((self.glyph or self.kind == "dropdown") and 44 or 28))) end
end

local function setKind(self, kind)
    self.kind = kind
    buttonPaint(self)
end

local function wire(b, onClick)
    b.SetActive = setActive
    b.SetKind = setKind
    b.Paint = buttonPaint
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnEnter", tipEnter)
    b:SetScript("OnLeave", tipLeave)
    b:SetScript("OnEnable", buttonPaint)
    b:SetScript("OnDisable", buttonPaint)
    UIStyle.Feedback(b)
    if onClick then b:SetScript("OnClick", onClick) end
    Kit.OnRepaint(function() buttonPaint(b) end)
end

function Kit.Button(parent, text, width, height, onClick, kind, glyph)
    local b = FDJ.NewFrame("Button", nil, parent)
    b.kind = kind
    if native() or kind == "flat" or kind == "square" then
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        Kit.Edge(b, C.border)
    else
        b.bg, b.fcRim = UIStyle.ControlPlate(b)
    end
    b.label = Kit.Text(b, "small", C.text, "CENTER")
    if glyph then
        b.glyph = Kit.Glyph(b, glyph, Style.icon.small, C.tab)
        UIStyle.Pair(b, b.glyph, b.label)
    else
        b.label:SetPoint("CENTER")
    end
    b.autoWidth = width == nil
    b.minWidth = 40
    b:SetHeight(height or Style.height.button)
    local list = kind == "dropdown"
    b.kind = b.kind or kind
    if native() and kind ~= "flat" and (list and Skin.Dropdown(b) or (not list and Skin.Button(b))) then
        b.bg:Hide()
        for _, t in ipairs(b.edges or {}) do t:Hide() end
    end
    if list then
        b.label:ClearAllPoints()
        b.label:SetPoint("LEFT", b.nativeDropdown and 10 or 8, 0)
        b.label:SetPoint("RIGHT", b.nativeDropdown and -26 or -28, 0)
        b.label:SetJustifyH("LEFT")
        if not b.nativeDropdown then
            b.menuArrow = UIStyle.FieldArrow(b)
            b.SetMenuOpen = setMenuOpen
        end
    end
    b.SetLabel = setLabel
    wire(b, onClick)
    b:SetLabel(text or "")
    if width then b:SetWidth(width) end
    if b.autoWidth then
        b:HookScript("OnShow", function(self) self:SetLabel(self.label:GetText() or "") end)
        C_Timer.After(0, function() b:SetLabel(b.label:GetText() or "") end)
    end
    buttonPaint(b)
    return b
end

local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local function gradient(t, bottom, top)
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    if t.SetGradient and CreateColor then
        t:SetGradient("VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], bottom[4]), CreateColor(top[1], top[2], top[3], top[4]))
    elseif t.SetGradientAlpha then
        t:SetGradientAlpha("VERTICAL", bottom[1], bottom[2], bottom[3], bottom[4], top[1], top[2], top[3], top[4])
    else
        t:SetColorTexture(top[1], top[2], top[3], top[4])
    end
end
function Kit.Showy(b)
    if not b or b.showy or b.nativeArt or b.nativeArrow or b.nativeDropdown then return b end
    b.showy = true
    buttonPaint(b)
    local fx = {}
    b.fx = fx
    fx.face = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    fx.face:SetPoint("TOPLEFT", 1, -1)
    fx.face:SetPoint("BOTTOMRIGHT", -1, 1)
    fx.hot = b:CreateTexture(nil, "BACKGROUND", nil, 2)
    fx.hot:SetAllPoints(fx.face)
    fx.hot:SetAlpha(0)
    fx.top = b:CreateTexture(nil, "ARTWORK", nil, -1)
    fx.top:SetPoint("TOPLEFT", 1, -1)
    fx.top:SetPoint("TOPRIGHT", -1, -1)
    UIStyle.PixelLine(fx.top)
    fx.top:SetColorTexture(1, 1, 1, 0.16)
    fx.glow = b:CreateTexture(nil, "BACKGROUND", nil, -7)
    fx.glow:SetTexture(UI .. "glow-soft")
    fx.glow:SetBlendMode("ADD")
    fx.glow:SetPoint("TOPLEFT", -14, 12)
    fx.glow:SetPoint("BOTTOMRIGHT", 14, -12)
    fx.glow:SetAlpha(0)
    local clip = CreateFrame("Frame", nil, b)
    clip:SetPoint("TOPLEFT", 1, -1)
    clip:SetPoint("BOTTOMRIGHT", -1, 1)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    local rail = CreateFrame("Frame", nil, clip)
    rail:SetSize(28, 64)
    rail:SetPoint("CENTER", clip, "LEFT", -20, 0)
    fx.shine = rail:CreateTexture(nil, "OVERLAY")
    fx.shine:SetAllPoints()
    fx.shine:SetTexture(UI .. "btn-shine")
    fx.shine:SetBlendMode("ADD")
    fx.shine:SetAlpha(0)
    local sweep = rail:CreateAnimationGroup()
    local move = sweep:CreateAnimation("Translation")
    move:SetDuration(0.55)
    if move.SetSmoothing then move:SetSmoothing("IN_OUT") end
    local fadeIn = sweep:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0) fadeIn:SetToAlpha(1) fadeIn:SetDuration(0.15)
    fadeIn:SetTarget(fx.shine)
    local fadeOut = sweep:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1) fadeOut:SetToAlpha(0) fadeOut:SetDuration(0.2) fadeOut:SetStartDelay(0.35)
    fadeOut:SetTarget(fx.shine)
    fx.sweep, fx.move = sweep, move
    local up = b:CreateAnimationGroup()
    local g1 = up:CreateAnimation("Alpha") g1:SetTarget(fx.glow) g1:SetFromAlpha(0) g1:SetToAlpha(0.55) g1:SetDuration(0.18)
    local h1 = up:CreateAnimation("Alpha") h1:SetTarget(fx.hot) h1:SetFromAlpha(0) h1:SetToAlpha(1) h1:SetDuration(0.18)
    if up.SetToFinalAlpha then up:SetToFinalAlpha(true) end
    local down = b:CreateAnimationGroup()
    local g2 = down:CreateAnimation("Alpha") g2:SetTarget(fx.glow) g2:SetFromAlpha(0.55) g2:SetToAlpha(0) g2:SetDuration(0.25)
    local h2 = down:CreateAnimation("Alpha") h2:SetTarget(fx.hot) h2:SetFromAlpha(1) h2:SetToAlpha(0) h2:SetDuration(0.25)
    if down.SetToFinalAlpha then down:SetToFinalAlpha(true) end
    local breathe = fx.glow:CreateAnimationGroup()
    breathe:SetLooping("BOUNCE")
    local br = breathe:CreateAnimation("Alpha") br:SetFromAlpha(0.55) br:SetToAlpha(0.9) br:SetDuration(0.9)
    if br.SetSmoothing then br:SetSmoothing("IN_OUT") end
    up:SetScript("OnFinished", function() if b.hot then fx.glow:SetAlpha(0.55) fx.hot:SetAlpha(1) breathe:Play() end end)
    fx.up, fx.down, fx.breathe = up, down, breathe

    local function paint()
        local a = C.accent
        gradient(fx.face, { a[1] * 0.18, a[2] * 0.18, a[3] * 0.18, 0.97 }, { a[1] * 0.42, a[2] * 0.42, a[3] * 0.42, 0.97 })
        gradient(fx.hot, { a[1] * 0.30, a[2] * 0.30, a[3] * 0.30, 0.55 }, { a[1] * 0.85, a[2] * 0.85, a[3] * 0.85, 0.55 })
        fx.glow:SetVertexColor(a[1], a[2], a[3])
        fx.shine:SetVertexColor(1, 0.96 + 0.04 * a[2], 0.9)
        if b.bg then b.bg:SetAlpha(0) end
    end
    paint()
    Kit.OnRepaint(paint)
    b:HookScript("OnSizeChanged", function(self, w) if w and w > 0 then fx.move:SetOffset(w + 40, 0) end end)
    fx.move:SetOffset((b:GetWidth() or 100) + 40, 0)
    b:HookScript("OnEnter", function(self)
        if not self:IsEnabled() then return end
        down:Stop()
        up:Play()
        sweep:Stop()
        sweep:Play()
        local ac = C.accent
        Kit.EdgeColor(self, { ac[1] + (1 - ac[1]) * 0.55, ac[2] + (1 - ac[2]) * 0.55, ac[3] + (1 - ac[3]) * 0.55 }, 1)
    end)
    b:HookScript("OnLeave", function(self)
        breathe:Stop()
        up:Stop()
        if (tonumber(fx.hot:GetAlpha()) or 0) > 0 or (tonumber(fx.glow:GetAlpha()) or 0) > 0 then down:Play() end
        if self.Paint then self:Paint() end
        if b.bg then b.bg:SetAlpha(0) end
    end)
    b:HookScript("OnMouseDown", function(self)
        if self.label then local p, r, rp, x, y = self.label:GetPoint(1) if p then self.label:SetPoint(p, r, rp, x, y - 1) end end
        if self.glyph then local p, r, rp, x, y = self.glyph:GetPoint(1) if p then self.glyph:SetPoint(p, r, rp, x, y - 1) end end
        self.dipped = true
    end)
    b:HookScript("OnMouseUp", function(self)
        if not self.dipped then return end
        self.dipped = nil
        if self.label then local p, r, rp, x, y = self.label:GetPoint(1) if p then self.label:SetPoint(p, r, rp, x, y + 1) end end
        if self.glyph then local p, r, rp, x, y = self.glyph:GetPoint(1) if p then self.glyph:SetPoint(p, r, rp, x, y + 1) end end
    end)
    b:HookScript("OnHide", function() breathe:Stop() up:Stop() down:Stop() sweep:Stop() fx.glow:SetAlpha(0) fx.hot:SetAlpha(0) end)
    return b
end

local function isGameIcon(icon)
    return type(icon) == "number" or (type(icon) == "string" and icon:find("^Interface\\Icons\\") ~= nil)
end

function Kit.IconButton(parent, icon, size, tip, onClick, kind)
    local b = FDJ.NewFrame("Button", nil, parent)
    size = size or 26
    b:SetSize(size, size)
    b.kind = kind or "flat"
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    Kit.Edge(b, C.border, 0)
    b.glyph = b:CreateTexture(nil, "ARTWORK")
    UIStyle.SnapTexture(b.glyph)
    b.game = isGameIcon(icon)
    if b.game then
        b.glyph:SetPoint("TOPLEFT", 2, -2)
        b.glyph:SetPoint("BOTTOMRIGHT", -2, 2)
        b.glyph:SetTexture(icon)
        UIStyle.Crop(b.glyph)
    else
        -- 16 on the usual 28: an even margin all round, so the glyph sits on whole pixels
        local g = size < 22 and math.floor(size * 0.57 + 0.5) or size <= 26 and Style.icon.small or size <= 32 and Style.icon.normal or Style.icon.large
        b.glyph:SetPoint("CENTER")
        if not Kit.Crisp(b.glyph, icon, g) then
            b.glyph:SetSize(g, g)
            b.glyph:SetTexture(FDJ.Glyph(icon), nil, nil, "TRILINEAR")
        end
    end
    b.tip = tip
    function b:SetIcon(path)
        if self.nativeArrow then return self:NativeArrow(path) end
        if not Kit.Crisp(self.glyph, path) then self.glyph:SetTexture(FDJ.Glyph(path), nil, nil, "TRILINEAR") end
    end
    if native() and Skin.ArrowButton(b, icon) then
        b.bg:Hide()
        b.glyph:Hide()
        for _, t in ipairs(b.edges or {}) do t:Hide() end
        b.SetIcon = function(self, path) self:NativeArrow(path) end
    end
    wire(b, onClick)
    buttonPaint(b)
    return b
end

function Kit.Check(parent, text, getter, setter, tip)
    local b = FDJ.NewFrame("Button", nil, parent)
    b:SetHeight(22)
    local track = FDJ.NewFrame("Frame", nil, b)
    track:SetSize(26, 14)
    track:SetPoint("LEFT", 0, 0)
    local label = Kit.Text(b, "small", C.tab)
    label:SetPoint("LEFT", track, "RIGHT", 8, 0)
    label:SetText(text)
    b:SetWidth(label:GetStringWidth() + 36)
    b.tip = tip
    local box = native() and Skin.Check(b, 22)
    if box then
        track:Hide()
        box:SetPoint("LEFT", -3, 0)
        label:ClearAllPoints()
        label:SetPoint("LEFT", box, "RIGHT", 4, 1)
    else
        UIStyle.SwitchTrack(track)
    end
    function b:Sync()
        local on = getter() and true or false
        if box then box:Set(on, self.hot) return end
        UIStyle.PaintSwitch(track, on and 1 or 0, self.hot, self:IsEnabled())
    end
    b:SetScript("OnEnable", b.Sync)
    b:SetScript("OnDisable", b.Sync)
    b:SetScript("OnClick", function(self)
        setter(not getter())
        self:Sync()
    end)
    b:SetScript("OnEnter", function(self)
        label:SetTone(C.white)
        self.hot = true
        self:Sync()
        if self.tip then Kit.Tip(self, text, self.tip) end
    end)
    b:SetScript("OnLeave", function(self)
        label:SetTone(C.tab)
        self.hot = false
        self:Sync()
        hideTip()
    end)
    Kit.OnRepaint(function() b:Sync() end)
    b:Sync()
    return b
end

function Kit.Input(parent, width, height, placeholder, onChange, onEnter, glyph)
    local e = FDJ.NewFrame("EditBox", nil, parent)
    e:SetSize(width or 140, height or Style.height.field)
    e:SetAutoFocus(false)
    Kit.SetFont(e, "small")
    e:SetTextColor(0.95, 0.96, 0.98)
    e:SetTextInsets(glyph and 28 or 8, 8, 0, 0)
    e:SetMaxLetters(120)
    local fill = Kit.Fill(e, C.field)
    Kit.Edge(e, C.borderDim)
    if native() and Skin.Input(e) then
        fill:SetAlpha(0.6)
        for _, t in ipairs(e.edges or {}) do t:Hide() end
    end
    if glyph then
        e.icon = Kit.Glyph(e, glyph, Style.icon.small, C.dim)
        e.icon:SetPoint("LEFT", Style.gap.control, 0)
    end
    local hint = Kit.Text(e, "small", C.dim)
    hint:SetPoint("LEFT", glyph and 28 or 8, 0)
    hint:SetPoint("RIGHT", -9, 0)
    hint:SetText(placeholder or "")
    e.hint = hint
    local function sync(self)
        hint:SetShown(self:GetText() == "" and not self:HasFocus())
    end
    e:SetScript("OnEditFocusGained", function(self)
        Kit.EdgeColor(self, C.accent)
        sync(self)
    end)
    e:SetScript("OnEditFocusLost", function(self)
        Kit.EdgeColor(self, C.borderDim)
        sync(self)
    end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if onEnter then onEnter(self, self:GetText()) end
    end)
    e:SetScript("OnTextChanged", function(self, user)
        sync(self)
        if onChange then onChange(self, self:GetText(), user) end
    end)
    return e
end

function Kit.Scroller(parent)
    local s = FDJ.NewFrame("ScrollFrame", nil, parent)
    local content = FDJ.NewFrame("Frame", nil, s)
    content:SetSize(1, 1)
    s:SetScrollChild(content)
    s.content = content
    s:EnableMouseWheel(true)

    local track = FDJ.NewFrame("Frame", nil, s)
    track:SetPoint("TOPRIGHT", 0, 0)
    track:SetPoint("BOTTOMRIGHT", 0, 0)
    track:SetWidth(3)
    local thumb = FDJ.NewFrame("Frame", nil, track)
    thumb:SetWidth(3)
    thumb:EnableMouse(true)
    local paint = Kit.Fill(thumb, C.scroll, 1, "ARTWORK")
    if native() then
        track:SetWidth(8)
        thumb:SetWidth(8)
        Kit.Fill(track, C.shadow, 0.35, "BACKGROUND")
        paint:SetTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
        paint:SetTexCoord(0.2, 0.8, 0.125, 0.875)
        paint:SetVertexColor(1, 1, 1, 1)
        paint.native = true
        fills[paint] = nil
    end

    function s:Range()
        return math.max(0, content:GetHeight() - self:GetHeight())
    end

    function s:Bar()
        local range, height = self:Range(), self:GetHeight()
        if range <= 0 or height <= 0 then
            track:Hide()
            return
        end
        track:Show()
        local size = math.max(24, height * height / content:GetHeight())
        thumb:SetHeight(size)
        local offset = (height - size) * (self:GetVerticalScroll() / range)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOP", track, "TOP", 0, -offset)
    end

    function s:To(value)
        self:SetVerticalScroll(FDJ.Clamp(value, 0, self:Range()))
        self:Bar()
    end

    function s:Scroll(delta)
        self:To(self:GetVerticalScroll() + delta)
    end

    function s:SetContentHeight(height)
        content:SetHeight(math.max(1, height))
        self:To(self:GetVerticalScroll())
    end

    s:SetScript("OnMouseWheel", function(self, delta) self:Scroll(-delta * 52) end)
    s:SetScript("OnSizeChanged", function(self, w)
        content:SetWidth(math.max(1, w - 10))
        self:To(self:GetVerticalScroll())
    end)
    thumb:SetScript("OnEnter", function() if not paint.native then Kit.Paint(paint, C.accent) end end)
    thumb:SetScript("OnLeave", function() if not paint.native then Kit.Paint(paint, C.scroll) end end)
    thumb:SetScript("OnMouseDown", function()
        local _, startY = GetCursorPosition()
        local startScroll = s:GetVerticalScroll()
        local scale = s:GetEffectiveScale()
        thumb:SetScript("OnUpdate", function()
            local _, y = GetCursorPosition()
            local free = s:GetHeight() - thumb:GetHeight()
            if free > 0 then s:To(startScroll + (startY - y) / scale * s:Range() / free) end
        end)
    end)
    thumb:SetScript("OnMouseUp", function() thumb:SetScript("OnUpdate", nil) end)
    return s
end

function Kit.Pool(make)
    local pool = { used = {}, spare = {} }
    function pool:Get()
        local item = table.remove(self.spare) or make()
        self.used[#self.used + 1] = item
        item:Show()
        return item
    end
    function pool:Reset()
        for i = #self.used, 1, -1 do
            local item = self.used[i]
            item:Hide()
            item:ClearAllPoints()
            self.spare[#self.spare + 1] = item
            self.used[i] = nil
        end
    end
    return pool
end

function Kit.Row(parent, height)
    local row = FDJ.NewFrame("Button", nil, parent)
    row:SetHeight(height or 40)
    row.hl = Kit.Fill(row, C.white, 0, "BACKGROUND", 1)
    row.rule = Kit.Line(row, "BOTTOM", C.borderDim, 0.6)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function row:Hover(on)
        self.hl:SetColorTexture(1, 1, 1, on and 0.035 or 0)
    end
    row:SetScript("OnEnter", function(self) self:Hover(true) end)
    row:SetScript("OnLeave", function(self) self:Hover(false) end)
    return row
end

function Kit.Section(parent, text)
    local fs = Kit.Text(parent, "normal", C.accent)
    fs:SetText(text)
    return fs
end

-- every menu here is the addon's shared one
function Kit.Menu(anchor, items, width, style)
    local Menu = Addon.OptionsMenu
    if not (Menu and Menu.Open) then return end
    Menu.Open(anchor, items, { width = width or 200, maxRows = 16, bare = true })
end

function Kit.CloseMenu()
    local Menu = Addon.OptionsMenu
    if Menu and Menu.Close then Menu.Close() end
end

local function closeButton(parent, onClick)
    local b = FDJ.NewFrame("Button", nil, parent)
    b:SetSize(26, 26)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetPoint("TOPLEFT", 3, -3)
    b.bg:SetPoint("BOTTOMRIGHT", -3, 3)
    b.bg:SetColorTexture(rgb(C.bad, 0))
    local idle = C.tab
    local x = Kit.Glyph(b, "ui-close", 14, idle)
    x:SetPoint("CENTER")
    b.glyph = x
    local function fit(self)
        local room = math.min(self:GetWidth(), self:GetHeight())
        local size = self.iconSize or room < 22 and math.floor(room * 0.6 + 0.5) or room <= 26 and Style.icon.small or Style.icon.normal
        if not Kit.Crisp(x, "ui-close", size) then x:SetSize(size, size) end
    end
    b:SetScript("OnSizeChanged", fit)
    fit(b)
    b:SetScript("OnEnter", function()
        b.bg:SetColorTexture(rgb(C.bad, 0.22))
        x:SetVertexColor(1, 1, 1)
    end)
    b:SetScript("OnLeave", function()
        b.bg:SetColorTexture(rgb(C.bad, 0))
        x:SetVertexColor(rgb(idle))
    end)
    b:SetScript("OnClick", onClick)
    -- the plain X in every look: the game's big red close button only belongs on full windows
    return b
end
Kit.CloseButton = closeButton

local dragDriver = FDJ.NewFrame("Frame")
local dragging
local function dragStep()
    local f = dragging
    if not f then return end
    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
        dragging = nil
        dragDriver:SetScript("OnUpdate", nil)
        Kit.Snap(f)
        if f.OnMoved then f:OnMoved() end
        return
    end
    local scale = f:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local x, y = cx / scale - f.grabX, cy / scale - f.grabY
    local sw = UIParent:GetWidth() * UIParent:GetEffectiveScale() / scale
    local sh = UIParent:GetHeight() * UIParent:GetEffectiveScale() / scale
    local w = f:GetWidth()
    x = math.max(60 - w, math.min(sw - 60, x))
    y = math.max(40, math.min(sh - (f.nativeRoof or 0), y))
    local u = Kit.PixelUnit(f)
    x, y = math.floor(x / u + 0.5) * u, math.floor(y / u + 0.5) * u
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end
function Kit.BeginDrag(f)
    local left, top = f:GetLeft(), f:GetTop()
    if not left or not f:IsMovable() then return end
    local scale = f:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    f.grabX, f.grabY = cx / scale - left, cy / scale - top
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    dragging = f
    dragDriver:SetScript("OnUpdate", dragStep)
end
function Kit.EndDrag()
    if dragging then dragStep() end
    if dragging then
        local f = dragging
        dragging = nil
        dragDriver:SetScript("OnUpdate", nil)
        Kit.Snap(f)
        if f.OnMoved then f:OnMoved() end
    end
end

function Kit.Window(name, title, width, height, parent)
    local f = FDJ.NewFrame("Frame", name, parent or UIParent)
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:HookScript("OnShow", function(self) C_Timer.After(0, function() if self:IsShown() and not dragging then Kit.Snap(self) end end) end)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) Kit.BeginDrag(self) end)
    f:SetScript("OnDragStop", function() Kit.EndDrag() end)
    f:Hide()
    UIStyle.Shade(f)
    Kit.Fill(f, C.frame, 0.98)
    Kit.Edge(f, C.border)
    local head = FDJ.NewFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(38)
    Kit.Fill(head, C.header)
    Kit.Line(head, "BOTTOM", C.borderDim)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() Kit.BeginDrag(f) end)
    head:SetScript("OnDragStop", function() Kit.EndDrag() end)
    f.head = head
    f.title = Kit.Text(head, "title", C.white)
    f.title:SetPoint("LEFT", Style.gap.group, 0)
    f.title:SetText(title)
    f.close = closeButton(head, function() f:Hide() end)
    f.close:SetPoint("RIGHT", -6, 0)
    f.close.iconSize = Style.icon.normal
    f.close:GetScript("OnSizeChanged")(f.close)
    if native() and Skin.Window(f, title, function() f:Hide() end) then
        f.close:Hide()
        f.close:SetWidth(1)
        f.title:SetAlpha(0)
        local setText = f.title.SetText
        f.title.SetText = function(fs, text) setText(fs, text) Skin.SetTitle(f, text) end
    end
    FDJ.EscapeCloses(name)
    if Addon.FreeWindow and name then Addon.FreeWindow(f, name, nil, { keepClamp = true }) end
    return f
end

-- Adds a minimise button beside the close button (see Addon.MiniBar).
function Kit.Minimizable(f, title)
    if f.mini or not Addon.MiniBar then return end
    local go = Addon.MiniBar(f, title or function() return f.title:GetText() end)
    local onChrome = f.close:GetWidth() <= 1 or f.head:GetAlpha() == 0
    local b = Kit.IconButton(onChrome and f or f.head, "fc:icon-minus", onChrome and 22 or 26, "Minimise", go)
    if onChrome then
        b:SetPoint("TOPRIGHT", -30, -3)
        b:SetFrameLevel(f:GetFrameLevel() + 40)
    else
        b:SetPoint("RIGHT", f.close, "LEFT", -2, 0)
        if not b.nativeArt then Kit.Crisp(b.glyph, "fc:icon-minus", Style.icon.normal) end
    end
    f.mini = b
    return b
end

function Kit.Resizable(f, minW, minH, onResized)
    local maxW, maxH = 2400, 1600
    local grip = FDJ.NewFrame("Button", nil, f)
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(f:GetFrameLevel() + 50)
    grip.tex = Kit.Glyph(grip, "ui-grip", 12, C.muted)
    grip.tex:SetPoint("CENTER")
    grip:SetScript("OnEnter", function() grip.tex:SetVertexColor(rgb(C.white)) end)
    grip:SetScript("OnLeave", function() if not grip:GetScript("OnUpdate") then grip.tex:SetVertexColor(rgb(C.muted)) end end)
    local function stop()
        if not grip:GetScript("OnUpdate") then return end
        grip:SetScript("OnUpdate", nil)
        grip.tex:SetVertexColor(rgb(C.muted))
        if onResized then onResized(f) end
    end
    if f.SetUserPlaced then pcall(f.SetUserPlaced, f, false) end
    if f.SetDontSavePosition then pcall(f.SetDontSavePosition, f, true) end
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        local left, top, bottom = f:GetLeft(), f:GetTop(), f:GetBottom()
        if not left then return end
        local up = grip.corner == "TOPRIGHT"
        local scale = f:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        local sx, sy, sw, sh = cx / scale, cy / scale, f:GetWidth(), f:GetHeight()
        f:ClearAllPoints()
        if up then f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
        else f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top) end
        grip:SetScript("OnUpdate", function()
            if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then stop() return end
            local k = f:GetEffectiveScale()
            local x, y = GetCursorPosition()
            x, y = x / k, y / k
            local screenW = UIParent:GetWidth() * UIParent:GetEffectiveScale() / k
            local screenH = UIParent:GetHeight() * UIParent:GetEffectiveScale() / k
            local roomW = math.max(minW, screenW - left)
            local roomH = math.max(minH, up and (screenH - bottom) or top)
            local w = math.max(minW, math.min(maxW, roomW, sw + (x - sx)))
            local h = math.max(minH, math.min(maxH, roomH, sh + (up and (y - sy) or (sy - y))))
            f:SetSize(math.floor(w + 0.5), math.floor(h + 0.5))
        end)
    end)
    grip:SetScript("OnMouseUp", stop)
    f:HookScript("OnHide", stop)
    f:HookScript("OnShow", function()
        local left, top = f:GetLeft(), f:GetTop()
        if not left or not f:IsMovable() then return end
        local k = f:GetEffectiveScale()
        local screenW = UIParent:GetWidth() * UIParent:GetEffectiveScale() / k
        local screenH = UIParent:GetHeight() * UIParent:GetEffectiveScale() / k
        local w, h = math.min(f:GetWidth(), screenW), math.min(f:GetHeight(), screenH)
        local x = math.max(60 - w, math.min(screenW - 60, left))
        local y = math.max(40, math.min(screenH, top))
        if w == f:GetWidth() and h == f:GetHeight() and x == left and y == top then return end
        f:SetSize(w, h)
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
        if onResized then onResized(f) end
    end)
    f.grip = grip
    return grip
end

local textWindow

function Kit.TextWindow(title, text, onImport, hint, actionLabel)
    if not textWindow then
        local f = Kit.Window("FojjiCoreDJText", "", 500, 320)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        local note = Kit.Text(f, "small", C.muted)
        note:SetPoint("TOPLEFT", 16, -52)
        note:SetPoint("TOPRIGHT", -16, -52)
        note:SetWordWrap(true)
        f.note = note
        local holder = FDJ.NewFrame("Frame", nil, f)
        holder:SetPoint("TOPLEFT", 16, -80)
        holder:SetPoint("BOTTOMRIGHT", -16, 54)
        Kit.Fill(holder, C.field)
        Kit.Edge(holder, C.borderDim)
        local scroll = Kit.Scroller(holder)
        scroll:SetPoint("TOPLEFT", 8, -8)
        scroll:SetPoint("BOTTOMRIGHT", -4, 8)
        local edit = FDJ.NewFrame("EditBox", nil, scroll.content)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetMaxLetters(0)
        Kit.SetFont(edit, "small")
        edit:SetTextColor(0.95, 0.96, 0.98)
        edit:SetPoint("TOPLEFT")
        edit:SetPoint("TOPRIGHT")
        edit:SetHeight(200)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        edit:SetScript("OnTextChanged", function(self, user)
            if user and f.readOnly then
                self:SetText(f.value or "")
                self:HighlightText()
                return
            end
            scroll:SetContentHeight(math.max(scroll:GetHeight(), self:GetHeight()))
        end)
        edit:SetScript("OnKeyDown", function(_, key)
            if f.readOnly and (key == "C" or key == "X") and IsControlKeyDown() then
                f.status:SetText(L.COPIED)
                C_Timer.After(0.7, function() if f.readOnly and f:IsShown() then f:Hide() end end)
            end
        end)
        edit:SetScript("OnMouseUp", function(self) if f.readOnly then self:HighlightText() end end)
        edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
            local top = scroll:GetVerticalScroll()
            if -y < top then scroll:To(-y) elseif -y + h > top + scroll:GetHeight() then scroll:To(-y + h - scroll:GetHeight()) end
        end)
        holder:EnableMouse(true)
        holder:SetScript("OnMouseDown", function() edit:SetFocus() end)
        f.edit = edit
        f.primary = Kit.Button(f, "", 120, 28, nil, "primary")
        f.primary:SetPoint("BOTTOMRIGHT", -16, 14)
        f.secondary = Kit.Button(f, L.CLOSE, 100, 28, function() f:Hide() end)
        f.secondary:SetPoint("RIGHT", f.primary, "LEFT", -8, 0)
        f.status = Kit.Text(f, "small", C.accent)
        f.status:SetPoint("BOTTOMLEFT", 18, 22)
        textWindow = f
    end
    local f = textWindow
    f.title:SetText(title)
    f.note:SetText(hint or "")
    f.readOnly = not onImport
    f.value = text or ""
    f.status:SetText(onImport and "" or L.PRESS_COPY)
    f.edit:SetText(f.value)
    if onImport then
        f.primary:SetLabel(actionLabel or L.IMPORT)
        f.primary:SetScript("OnClick", function()
            if onImport(f.edit:GetText()) ~= false then f:Hide() end
        end)
    else
        f.primary:SetLabel(L.SELECT_ALL)
        f.primary:SetScript("OnClick", function()
            f.edit:SetFocus()
            f.edit:HighlightText()
        end)
    end
    f:Show()
    f:Raise()
    f.edit:SetFocus()
    if not onImport then f.edit:HighlightText() end
    return f
end

local prompt

function Kit.Prompt(title, default, onAccept)
    if not prompt then
        local f = Kit.Window("FojjiCoreDJPrompt", "", 360, 132)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f.input = Kit.Input(f, 328, 28, "", nil, function() f.ok:Click() end)
        f.input:SetPoint("TOP", 0, -52)
        f.input:SetMaxLetters(80)
        f.ok = Kit.Button(f, L.SAVE, 100, 28, nil, "primary")
        f.ok:SetPoint("BOTTOMRIGHT", -16, 14)
        f.cancel = Kit.Button(f, L.CANCEL, 100, 28, function() f:Hide() end)
        f.cancel:SetPoint("RIGHT", f.ok, "LEFT", -8, 0)
        prompt = f
    end
    prompt.title:SetText(title)
    prompt.input:SetText(default or "")
    prompt.ok:SetScript("OnClick", function()
        local text = prompt.input:GetText()
        prompt:Hide()
        onAccept(text)
    end)
    prompt:Show()
    prompt:Raise()
    prompt.input:SetFocus()
    prompt.input:HighlightText()
end

local textEditor
local TEXT_SIZES = { 11, 14, 18, 24 }
Kit.TextSizes = TEXT_SIZES
local lastTextSize = 2

local function setMarkFont(fs, px)
    UIStyle.Type(fs, px, nil, nil, "OUTLINE")
end

function Kit.TextEditor(spec, onAccept, onDelete)
    if not textEditor then
        local f = Kit.Window("FojjiCoreDJTextEditor", L.TEXT_PROMPT, 380, 262)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f.input = Kit.Input(f, 348, 28, "", function() if f.Preview then f:Preview() end end, function() f.ok:Click() end)
        f.input:SetPoint("TOP", 0, -50)
        f.input:SetMaxLetters(80)
        local colorLabel = Kit.Text(f, "tiny", C.muted)
        colorLabel:SetPoint("TOPLEFT", 16, -90)
        colorLabel:SetText(L.TEXT_COLOR)
        f.swatches = {}
        for i, c in ipairs(FDJ.RouteColors) do
            local b = FDJ.NewFrame("Button", nil, f)
            b:SetSize(30, 22)
            b:SetPoint("TOPLEFT", 16 + (i - 1) * 36, -106)
            b.ring = b:CreateTexture(nil, "BACKGROUND")
            b.ring:SetPoint("TOPLEFT", -2, 2)
            b.ring:SetPoint("BOTTOMRIGHT", 2, -2)
            b.chip = b:CreateTexture(nil, "ARTWORK")
            b.chip:SetAllPoints()
            b.chip:SetColorTexture(c[1], c[2], c[3])
            b:SetScript("OnClick", function()
                f.color = i
                f:Preview()
            end)
            f.swatches[i] = b
        end
        local sizeLabel = Kit.Text(f, "tiny", C.muted)
        sizeLabel:SetPoint("TOPLEFT", 16, -140)
        sizeLabel:SetText(L.TEXT_SIZE)
        f.size = Kit.Segmented(f, { { 1, L.TEXT_S }, { 2, L.TEXT_M }, { 3, L.TEXT_L }, { 4, L.TEXT_XL } }, function(key)
            f.sizeIndex = key
            f:Preview()
        end)
        f.size:SetPoint("TOPLEFT", 16, -156)
        f.size:SetSize(348, 24)
        f.stage = FDJ.NewFrame("Frame", nil, f)
        f.stage:SetPoint("TOPLEFT", 16, -188)
        f.stage:SetSize(348, 26)
        Kit.Fill(f.stage, C.field)
        f.sample = f.stage:CreateFontString(nil, "OVERLAY")
        setMarkFont(f.sample, 14)
        f.sample:SetShadowColor(0, 0, 0, 0.9)
        f.sample:SetShadowOffset(1, -1)
        f.sample:SetPoint("CENTER")
        f.ok = Kit.Button(f, L.SAVE, 100, 28, nil, "primary")
        f.ok:SetPoint("BOTTOMRIGHT", -16, 12)
        f.cancel = Kit.Button(f, L.CANCEL, 100, 28, function() f:Hide() end)
        f.cancel:SetPoint("RIGHT", f.ok, "LEFT", -8, 0)
        f.delete = Kit.Button(f, L.DELETE, 90, 28)
        f.delete:SetPoint("BOTTOMLEFT", 16, 12)
        function f:Preview()
            local c = FDJ.RouteColors[self.color] or FDJ.RouteColors[1]
            for i, b in ipairs(self.swatches) do
                if i == self.color then b.ring:SetColorTexture(1, 1, 1, 0.9) else b.ring:SetColorTexture(0, 0, 0, 0.6) end
            end
            local px = TEXT_SIZES[self.sizeIndex] or 14
            setMarkFont(self.sample, px)
            local text = self.input:GetText()
            self.sample:SetText(text ~= "" and text or L.TEXT_PROMPT)
            self.sample:SetTextColor(c[1], c[2], c[3], text ~= "" and 1 or 0.4)
            self.stage:SetHeight(math.max(26, px + 12))
        end
        textEditor = f
    end
    local f = textEditor
    f.color = spec.c or 1
    f.sizeIndex = spec.s or lastTextSize
    f.size:Select(f.sizeIndex, true)
    f.input:SetText(spec.label or "")
    f.delete:SetShown(onDelete ~= nil)
    f.delete:SetScript("OnClick", function()
        f:Hide()
        if onDelete then onDelete() end
    end)
    f.ok:SetScript("OnClick", function()
        local text = f.input:GetText()
        f:Hide()
        lastTextSize = f.sizeIndex
        onAccept(text, f.color, f.sizeIndex)
    end)
    f:Preview()
    f:Show()
    f:Raise()
    f.input:SetFocus()
    f.input:HighlightText()
end

local confirm

function Kit.Confirm(text, onYes)
    if not confirm then
        local f = Kit.Window("FojjiCoreDJConfirm", L.CONFIRM, 360, 140)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f.text = Kit.Text(f, "normal", C.text, "CENTER")
        f.text:SetPoint("TOPLEFT", 18, -54)
        f.text:SetPoint("TOPRIGHT", -18, -54)
        f.text:SetWordWrap(true)
        f.yes = Kit.Button(f, L.YES, 100, 28, nil, "primary")
        f.yes:SetPoint("BOTTOMRIGHT", -16, 14)
        f.no = Kit.Button(f, L.CANCEL, 100, 28, function() f:Hide() end)
        f.no:SetPoint("RIGHT", f.yes, "LEFT", -8, 0)
        confirm = f
    end
    confirm.text:SetText(text)
    confirm.yes:SetScript("OnClick", function()
        confirm:Hide()
        onYes()
    end)
    confirm:Show()
    confirm:Raise()
end

local toasts = {}

local function layoutToasts()
    local y = -math.floor((UIParent:GetHeight() or 900) * 0.32)
    for _, t in ipairs(toasts) do
        t:ClearAllPoints()
        t:SetPoint("TOP", UIParent, "TOP", 0, y)
        y = y - t:GetHeight() - 8
    end
end

function Kit.PopCard(f)
    Kit.Fill(f, C.frame, 0.94)
    Kit.Edge(f, C.border)
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    UIStyle.PixelLine(line, false, 2)
    Kit.Paint(line, C.accent)
end
function Kit.PopIcon(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    Addon.UIKit.Crop(b.icon)
    Kit.Edge(b, C.accent, 0.85)
end

function Kit.Toast(text, actions, lifetime)
    local t = FDJ.NewFrame("Frame", nil, UIParent)
    t:SetFrameStrata("FULLSCREEN_DIALOG")
    t:SetSize(380, 74)
    Kit.Fill(t, C.panel, 0.98)
    Kit.Edge(t, C.border)
    local bar = t:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("BOTTOMLEFT")
    bar:SetWidth(3)
    Kit.Paint(bar, C.accent)
    local icon = t:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("TOPLEFT", 14, -12)
    Kit.Logo(icon)
    local msg = Kit.Text(t, "small", C.text)
    msg:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
    msg:SetWidth(298)
    msg:SetWordWrap(true)
    msg:SetJustifyV("TOP")
    msg:SetText(text)
    local tall = math.ceil(msg:GetStringHeight() or 14)
    t:SetHeight(actions and actions[1] and math.max(74, tall + 60) or math.max(50, tall + 28))
    local function dismiss()
        t:Hide()
        for i, other in ipairs(toasts) do
            if other == t then table.remove(toasts, i) break end
        end
        layoutToasts()
    end
    local x = closeButton(t, dismiss)
    x:SetPoint("TOPRIGHT", -3, -3)
    t.Dismiss = function() if t:IsShown() then dismiss() end end
    local prev
    for i = #(actions or {}), 1, -1 do
        local action = actions[i]
        local b = Kit.Button(t, action[1], nil, 24, function()
            dismiss()
            action[2]()
        end, i == #actions and "primary" or nil)
        if prev then b:SetPoint("RIGHT", prev, "LEFT", -6, 0) else b:SetPoint("BOTTOMRIGHT", -10, 10) end
        prev = b
    end
    table.insert(toasts, 1, t)
    if #toasts > 4 then toasts[#toasts]:Hide() table.remove(toasts) end
    layoutToasts()
    C_Timer.After(lifetime or 40, function()
        if t:IsShown() then dismiss() end
    end)
    return t
end

function Kit.TabX() return native() and 12 or 3 end
function Kit.Tabs(parent, defs, onSelect, compact)
    local glyphSize, gap, pad = compact and 12 or 14, compact and 6 or 7, compact and 22 or 28
    local extra = glyphSize + gap
    local bar = { buttons = {}, current = nil }
    local prev
    for _, def in ipairs(defs) do
        local b = FDJ.NewFrame("Button", nil, parent)
        b:SetHeight(Style.height.tab)
        b.label = Kit.Text(b, compact and "small" or "normal", C.tab, "CENTER")
        b.label:SetPoint("CENTER", 0, 1)
        b.label:SetText(def[2])
        b:SetWidth(math.ceil(b.label:GetStringWidth()) + pad)
        b.bar = b:CreateTexture(nil, "ARTWORK")
        b.bar:SetPoint("BOTTOM")
        UIStyle.PixelLine(b.bar, false, 2)
        b.key = def[1]
        local skinned = native() and Skin.Tab(b)
        if skinned then
            b:SetHeight(26)
            b:SetWidth(b.label:GetStringWidth() + 40)
            b.label:SetPoint("CENTER", 0, -1)
        end
        b.plain = b:GetWidth()
        if def[3] then
            b.glyph = Kit.Glyph(b, def[3], glyphSize, C.muted)
            b.glyph:SetPoint("RIGHT", b.label, "LEFT", -gap, 0)
            b.glyph:Hide()
        end
        function b:Paint()
            local on = bar.current == self.key
            if self.glyph then self.glyph:SetVertexColor(rgb(on and C.accent or (self.hot and C.white or C.muted))) end
            if skinned then
                self.active = on
                self:NativeState(false)
                self.bar:SetColorTexture(0, 0, 0, 0)
                Skin.ButtonText(self.label, true, on or self.hot)
                return
            end
            self.bar:SetWidth(math.max(1, math.ceil(self.label:GetStringWidth()) + (self.extra or self.glyph and self.glyph:IsShown() and extra or 0)))
            self.bar:SetColorTexture(rgb(C.accent, on and 1 or 0))
            self.label:SetTone((on or self.hot) and C.white or C.muted)
        end
        b:SetScript("OnEnter", function(self) self.hot = true self:Paint() end)
        b:SetScript("OnLeave", function(self) self.hot = false self:Paint() end)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) end
        b:SetScript("OnClick", function() bar:Select(def[1]) end)
        bar.buttons[def[1]] = b
        bar.first = bar.first or b
        prev = b
    end
    local over, count = 30 - (parent:GetWidth() or 0), 0
    for _, b in pairs(bar.buttons) do over, count = over + b.plain + 2, count + 1 end
    if over > 0 and (parent:GetWidth() or 0) > 200 then
        local less = math.min(20, math.ceil(over / count))
        for _, b in pairs(bar.buttons) do
            b.plain = b.plain - less
            b:SetWidth(b.plain)
        end
    end
    function bar:Select(key)
        self.current = key
        for _, b in pairs(self.buttons) do b:Paint() end
        onSelect(key)
    end
    function bar:Icons(room)
        local wide = 0
        for _, b in pairs(self.buttons) do if b:IsShown() then wide = wide + b.plain + 2 + (b.glyph and extra or 0) end end
        local on = wide <= room
        for _, b in pairs(self.buttons) do
            if b.glyph then
                b.glyph:SetShown(on)
                b:SetWidth(b.plain + (on and extra or 0))
                local _, _, _, _, y = b.label:GetPoint(1)
                b.label:SetPoint("CENTER", on and math.floor(extra / 2) or 0, y or 1)
                b:Paint()
            end
        end
    end
    Kit.OnRepaint(function() for _, b in pairs(bar.buttons) do b:Paint() end end)
    return bar
end

function Kit.Segmented(parent, defs, onSelect)
    local g = FDJ.NewFrame("Frame", nil, parent)
    g:SetHeight(Style.height.button)
    Kit.Fill(g, C.field)
    Kit.Edge(g, C.border)
    g.buttons = {}
    for i, def in ipairs(defs) do
        local b = FDJ.NewFrame("Button", nil, g)
        b.bg = b:CreateTexture(nil, "ARTWORK")
        b.bg:SetAllPoints()
        b.t = Kit.Text(b, "small", C.muted, "CENTER")
        b.t:SetPoint("CENTER")
        b.t:SetText(def[2])
        b.key = def[1]
        b:SetScript("OnClick", function() g:Select(def[1]) end)
        b:SetScript("OnEnter", function(self) if g.value ~= self.key then self.t:SetTone(C.white) end end)
        b:SetScript("OnLeave", function() g:Paint() end)
        UIStyle.Feedback(b)
        g.buttons[i] = b
    end
    g.Layout = UIStyle.LayoutSegments
    UIStyle.ScaleLayout(g, g.Layout)
    function g:Paint()
        for _, b in ipairs(self.buttons) do
            local on = b.key == self.value
            b.bg:SetColorTexture(rgb(C.accent, on and 0.3 or 0))
            b.t:SetTone(on and C.white or (native() and C.tab or C.muted))
        end
    end
    function g:Select(key, quiet)
        self.value = key
        self:Paint()
        if not quiet and onSelect then onSelect(key) end
    end
    g:SetScript("OnSizeChanged", g.Layout)
    g:HookScript("OnShow", g.Layout)
    Kit.OnRepaint(function() g:Paint() end)
    return g
end

function Kit.Badge(parent, color)
    local f = FDJ.NewFrame("Frame", nil, parent)
    f:SetSize(18, 16)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(12, 12)
    f.icon:SetPoint("LEFT", 0, 0)
    f.icon:Hide()
    f.text = Kit.Text(f, "tiny", color or C.accent, "LEFT")
    f.text:SetPoint("LEFT", 0, 0)
    function f:Set(value, tint, icon)
        if not value or value == 0 or value == "" then
            self:Hide()
            return
        end
        self.text:SetText(value)
        self.text:SetTone(tint or color or C.accent)
        self.text:ClearAllPoints()
        if icon then
            self.icon:SetTexture(icon)
            self.icon:Show()
            self.text:SetPoint("LEFT", self.icon, "RIGHT", 2, 0)
        else
            self.icon:Hide()
            self.text:SetPoint("LEFT", 0, 0)
        end
        self:SetWidth(self.text:GetStringWidth() + (icon and 14 or 0))
        self:Show()
    end
    return f
end

-- the game's difficulty colour for a level against yours, when it has one
function Kit.Difficulty(level)
    if level and GetQuestDifficultyColor then
        local c = GetQuestDifficultyColor(level)
        if c then return { c.r, c.g, c.b } end
    end
end

function Kit.Portrait(parent, size)
    local holder = FDJ.NewFrame("Frame", nil, parent)
    holder:SetSize(size, size)
    local ring = holder:CreateTexture(nil, "BACKGROUND")
    ring:SetAllPoints()
    ring:SetTexture(FDJ.Glyph("ui-disc"), "CLAMP", "CLAMP", "TRILINEAR")
    ring:SetVertexColor(rgb(C.border))
    local face = holder:CreateTexture(nil, "ARTWORK")
    face:SetPoint("TOPLEFT", 2, -2)
    face:SetPoint("BOTTOMRIGHT", -2, 2)
    holder.face = face
    holder.ring = ring
    -- one smooth round cut for every face, creature portrait or icon, so all pins share the same clean edge
    if face.AddMaskTexture and holder.CreateMaskTexture then
        holder.mask = holder:CreateMaskTexture()
        holder.mask:SetTexture(FDJ.Glyph("ui-discmask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        holder.mask:SetAllPoints(face)
        face:AddMaskTexture(holder.mask)
    end
    function holder:SetCreature(display, icon)
        local ok = false
        if display and SetPortraitTextureFromCreatureDisplayID then
            ok = pcall(SetPortraitTextureFromCreatureDisplayID, face, display)
        end
        if ok then
            face:SetTexCoord(0, 1, 0, 1)
            return
        end
        icon = icon or "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01"
        face:SetTexCoord(0, 1, 0, 1)
        if not (SetPortraitToTexture and pcall(SetPortraitToTexture, face, icon)) then
            face:SetTexture(icon)
            Addon.UIKit.Crop(face)
        end
    end
    return holder
end

function Kit.ItemIcon(parent, size)
    local b = FDJ.NewFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    Kit.Edge(b, C.borderDim)
    UIStyle.InsetIcon(b.icon, b.edges)
    function b:SetItem(itemID)
        self.itemID = itemID
        if not itemID then
            self.icon:SetTexture(134400)
            Kit.EdgeColor(self, C.borderDim)
            return
        end
        self.icon:SetTexture(C_Item.GetItemIconByID(itemID) or 134400)
        local _, _, quality = C_Item.GetItemInfo(itemID)
        local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        if qc then Kit.EdgeColor(self, { qc.r, qc.g, qc.b }, 0.9) else Kit.EdgeColor(self, C.borderDim) end
    end
    b:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        FDJ.ItemTip(self.itemID)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", hideTip)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if not self.itemID then return end
        if button == "RightButton" then
            if IsControlKeyDown() then FDJ.PreviewItem(self.itemID) end
            return
        end
        if IsModifiedClick() then
            local _, link = C_Item.GetItemInfo(self.itemID)
            if link then HandleModifiedItemClick(link) end
        end
    end)
    return b
end

function FDJ.PreviewItem(itemID)
    local _, link = C_Item.GetItemInfo(itemID)
    link = link or ("item:" .. itemID)
    local f = _G.DressUpFrame
    if f then
        if not f:IsShown() then
            if DressUpFrame_Show then pcall(DressUpFrame_Show, f) elseif ShowUIPanel then ShowUIPanel(f) else f:Show() end
        end
        local scene = f.ModelScene
        local actor = scene and scene.GetPlayerActor and scene:GetPlayerActor()
        if actor and actor.TryOn then
            local ok = pcall(actor.TryOn, actor, link)
            if ok then return true end
        end
        local model = _G.DressUpModel or f.DressUpModel
        if model and model.TryOn then
            local ok = pcall(model.TryOn, model, link)
            if ok then return true end
        end
    end
    if DressUpItemLink then return DressUpItemLink(link) ~= false end
    if DressUpLink then return DressUpLink(link) ~= false end
    return false
end

function Kit.SpellIcon(parent, size)
    local b = FDJ.NewFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    Kit.Edge(b, C.shadow, 0.9)
    UIStyle.InsetIcon(b.icon, b.edges)
    function b:SetSpell(spell)
        self.spell = spell
        self.icon:SetTexture(C_Spell.GetSpellTexture(spell) or 134400)
    end
    b:SetScript("OnEnter", function(self)
        Kit.EdgeColor(self, C.accent)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self.spell)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        Kit.EdgeColor(self, C.shadow, 0.9)
        hideTip()
    end)
    b:SetScript("OnClick", function(self)
        if IsModifiedClick("CHATLINK") and C_Spell.GetSpellLink then FDJ.InsertLink(C_Spell.GetSpellLink(self.spell)) end
    end)
    return b
end

function Kit.MarkText(b)
    b.text = Addon.Localize(b:CreateFontString(nil, "OVERLAY"))
    UIStyle.Type(b.text, Style.type.heading, Style.artShadow, nil, "OUTLINE")
    b.text:SetPoint("CENTER")
    b.text:Hide()
end

function Kit.ShowMark(b, mk, color)
    local tex, def = FDJ.Routes.MarkTexture(mk.k)
    if def.text then
        b.icon:Hide()
        b.label:Set(nil)
        local px = TEXT_SIZES[mk.s or 2] or 14
        if b.textSize ~= px then
            setMarkFont(b.text, px)
            b.textSize = px
        end
        b.text:SetText(mk.label or "?")
        b.text:SetTextColor(color[1], color[2], color[3])
        b.text:Show()
        b:SetSize(math.max(24, b.text:GetStringWidth() + 10), px + 8)
        return
    end
    b.text:Hide()
    b.icon:Show()
    FDJ.Routes.ApplyIcon(b.icon, def)
    if not def.plain then b.icon:SetVertexColor(color[1], color[2], color[3]) end
    b.label:Set(mk.label, color)
    b:SetSize(24, 24)
end

function Kit.Ink(owner)
    local ink = { owner = owner, shadows = {}, colors = {}, dots = {}, shadowDots = {}, n = 0, d = 0 }
    local function line(pool, i, sub)
        local l = pool[i]
        if not l then
            l = owner:CreateLine(nil, "ARTWORK", nil, sub)
            pool[i] = l
        end
        return l
    end
    local function dot(pool, i, sub)
        local t = pool[i]
        if not t then
            t = owner:CreateTexture(nil, "ARTWORK", nil, sub)
            t:SetTexture(FDJ.Glyph("ui-dot"))
            pool[i] = t
        end
        return t
    end
    local function place(t, x, y, size, color, alpha)
        t:ClearAllPoints()
        t:SetPoint("CENTER", owner, "TOPLEFT", x, -y)
        t:SetSize(size, size)
        t:SetVertexColor(color[1], color[2], color[3], alpha)
        t:Show()
    end
    local function stroke(l, x1, y1, x2, y2, color, width, alpha)
        l:SetThickness(width)
        l:SetColorTexture(color[1], color[2], color[3], alpha)
        l:SetStartPoint("TOPLEFT", owner, x1, -y1)
        l:SetEndPoint("TOPLEFT", owner, x2, -y2)
        l:Show()
    end
    function ink:Begin()
        self.n, self.d = 0, 0
    end
    function ink:Joint(x, y, color, width, alpha, shadow)
        self.d = self.d + 1
        if shadow ~= false then place(dot(self.shadowDots, self.d, 1), x, y, width + 3 * (self.k or 1), C.shadow, 0.55 * (alpha or 1)) end
        place(dot(self.dots, self.d, 4), x, y, width, color, alpha or 1)
        if shadow == false and self.shadowDots[self.d] then self.shadowDots[self.d]:Hide() end
    end
    function ink:Seg(x1, y1, x2, y2, color, width, alpha, shadow)
        self.n = self.n + 1
        if shadow ~= false then
            stroke(line(self.shadows, self.n, 0), x1, y1, x2, y2, C.shadow, width + 3 * (self.k or 1), 0.55 * (alpha or 1))
        elseif self.shadows[self.n] then
            self.shadows[self.n]:Hide()
        end
        stroke(line(self.colors, self.n, 3), x1, y1, x2, y2, color, width, alpha or 1)
    end
    function ink:Path(pts, sx, sy, color, width, alpha, shadow)
        for j = 1, #pts - 2, 2 do
            self:Seg(pts[j] * sx, pts[j + 1] * sy, pts[j + 2] * sx, pts[j + 3] * sy, color, width, alpha, shadow)
        end
        for j = 1, #pts, 2 do self:Joint(pts[j] * sx, pts[j + 1] * sy, color, width, alpha, shadow) end
    end
    function ink:End()
        for i = self.n + 1, #self.colors do
            self.colors[i]:Hide()
            if self.shadows[i] then self.shadows[i]:Hide() end
        end
        for i = self.d + 1, #self.dots do
            self.dots[i]:Hide()
            if self.shadowDots[i] then self.shadowDots[i]:Hide() end
        end
    end
    return ink
end
