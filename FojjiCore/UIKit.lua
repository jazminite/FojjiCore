local _, Addon = ...
local K = {}
Addon.UIKit = K

local FONT = Addon.LocalFont("Interface\\AddOns\\FojjiCore\\font\\Expressway.ttf")
local WHITE = "Interface\\Buttons\\WHITE8x8"
local QUESTION = 134400
K.FONT, K.WHITE, K.QUESTION = FONT, WHITE, QUESTION
function K.SetFontPath(path) if path then FONT = path; K.FONT = path end end
local UI_TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
K.TEX = UI_TEX

-- Money as coin icons, used by every price in the addon. Copper is hidden unless switched on:
-- from 1 silver up an amount rounds to the nearest silver; under 1 silver it still shows copper.
function Addon.HideCopper() return not (FojjiCoreDB and FojjiCoreDB.showCopper) end
function Addon.SetHideCopper(on)
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.showCopper = (not on) and true or nil
    FojjiCoreDB.profNoCopper = nil
end
function Addon.RoundCopper(copper)
    copper = math.floor((tonumber(copper) or 0) + 0.5)
    if copper >= 100 and Addon.HideCopper() then copper = math.floor(copper / 100 + 0.5) * 100 end
    return copper
end
local COIN_TEX = "|TInterface\\MoneyFrame\\UI-%sIcon:%d:%d:1:-2|t"
local coinCache = {}
local function coin(kind, size)
    size = size and size >= 13 and 11 or 10
    local key = kind .. size
    if not coinCache[key] then coinCache[key] = COIN_TEX:format(kind, size, size) end
    return coinCache[key]
end
Addon.CoinIcon = coin
local function groupGold(n)
    local out = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
-- short: silver is dropped from 1,000 gold and copper from 10 gold.
function Addon.Money(copper, size, white, short, pad)
    copper = tonumber(copper) or 0
    if copper < 0 then return "-" .. Addon.Money(-copper, size, white, short, pad) end
    copper = Addon.RoundCopper(copper)
    size = size or 12
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local open, shut = white and "|cffffffff" or "", white and "|r" or ""
    local parts = {}
    if g > 0 then parts[#parts + 1] = open .. groupGold(g) .. shut .. coin("Gold", size) end
    if (s > 0 or (pad and g > 0)) and not (short and g >= 1000) then parts[#parts + 1] = open .. ((pad and g > 0) and ("%02d"):format(s) or s) .. shut .. coin("Silver", size) end
    if (c > 0 and not (short and g >= 10)) or #parts == 0 then parts[#parts + 1] = open .. c .. shut .. coin("Copper", size) end
    return table.concat(parts, " ")
end
local painters = {}
local function C(name)
    if Addon.GetColor then return Addon.GetColor(name) end
    return 0.8, 0.8, 0.8
end
local function paint(fn) painters[#painters + 1] = fn; fn() end
-- settings search: a labelled control says where it is, so the search can find it later
local function seen(...)
    local S = Addon.Search
    if S then S.Note(...) end
end
-- The plain cases (a text in a named colour, a flat texture, a border, an icon) are kept as one
-- entry each in these lists rather than as a function apiece: there are thousands of them.
-- They are painted first, then the functions, so anything painted over them stays on top.
local weak = { __mode = "k" }
local fontSizes = setmetatable({}, weak)
local solidName, solidAlpha = setmetatable({}, weak), setmetatable({}, weak)
local borders, glyphs = setmetatable({}, weak), setmetatable({}, weak)
-- buttons and switches: each has a Paint of its own to call
local painted = setmetatable({}, weak)
local function paintSolid(tex, name)
    local r, g, b, m = C(name)
    tex:SetVertexColor(r, g, b, (solidAlpha[tex] or 1) * (m or 1))
end
local function paintGlyph(t)
    local r, g, b, m = C(t.colorName)
    t:SetVertexColor(r, g, b, (t.alphaV or 1) * (m or 1))
end
local function repaint()
    for fs in pairs(fontSizes) do
        if fs.colorName then fs:SetTextColor(C(fs.colorName)) end
    end
    for tex, name in pairs(solidName) do paintSolid(tex, name) end
    for b in pairs(borders) do b:Set() end
    for t in pairs(glyphs) do paintGlyph(t) end
    for o in pairs(painted) do o:Paint(false) end
    for i = 1, #painters do painters[i]() end
end

-- how many of each there are (for /fc perf data)
function K.Counts()
    local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
    return { texts = count(fontSizes), solids = count(solidName), borders = count(borders), glyphs = count(glyphs),
        painted = count(painted), painters = #painters }
end

local function solid(tex, name, alpha)
    tex:SetTexture(WHITE)
    solidName[tex] = name
    solidAlpha[tex] = (alpha and alpha ~= 1) and alpha or nil
    paintSolid(tex, name)
    return tex
end

K.SCALE = 0.93
K.Style = {
    type = { page = 20, heading = 15, section = 13, body = 12, note = 11, count = 11 },
    height = { compact = 24, button = 28, field = 28, tab = 32 },
    gap = { tight = 4, control = 8, inset = 12, group = 16, section = 24 },
    icon = { small = 14, normal = 16, large = 20 },
    leading = 3, shadow = 0, screenShadow = 0.55, artShadow = 0.9, hover = 0.10,
}
local passPixel, lastPixel
local function screenPixel()
    local px = PixelUtil and PixelUtil.GetPixelToUIUnitFactor and PixelUtil.GetPixelToUIUnitFactor()
    if type(px) == "number" and px > 0 and px < math.huge then
        lastPixel = px
    elseif GetPhysicalScreenSize then
        local _, height = GetPhysicalScreenSize()
        if type(height) == "number" and height > 0 then lastPixel = 768 / height end
    end
    return lastPixel
end
function K.PixelUnit(region)
    if region and not region.GetEffectiveScale and region.GetParent then region = region:GetParent() end
    local scale = region and region.GetEffectiveScale and region:GetEffectiveScale() or 1
    local pixel = passPixel or screenPixel()
    if type(scale) ~= "number" or scale <= 0 or not pixel then return 1 end
    return pixel / scale
end
function K.Round(value, unit)
    return math.floor(value / unit + 0.5001) * unit
end
function K.SnapWindow(frame)
    local x, y = frame:GetLeft(), frame:GetTop()
    if not x or not y then return end
    local u = K.PixelUnit(frame)
    local w, h = frame:GetWidth(), frame:GetHeight()
    local resized
    if w and h and w > 0 and h > 0 then
        local rw, rh = K.Round(w, u), K.Round(h, u)
        resized = math.abs(rw - w) + math.abs(rh - h) > 0.0001
        if resized then frame:SetSize(rw, rh) end
    end
    local left, top = K.Round(x, u), K.Round(y, u)
    if resized or math.abs(left - x) + math.abs(top - y) > 0.0001 then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
end
local function roundLayout(region)
    if region.SetRoundLayoutToNearestPixel then region:SetRoundLayoutToNearestPixel(true) end
end
local function solidPixels(t)
    roundLayout(t)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
end
local function fontSize(fs, size)
    if fs.exact then return size end
    return math.max(9, size * K.SCALE)
end
local function pixelsPerUnit(fs)
    return 1 / K.PixelUnit(fs)
end
K.PixelsPerUnit = pixelsPerUnit
local settle
local fresh, waiting = {}, false
local function setFont(fs, size, resnap)
    local u = K.PixelUnit(fs)
    if resnap and fs.fcFontUnit == u then return end
    fs.fcFontUnit = u
    if not resnap then
        fresh[#fresh + 1] = fs
        if not waiting then waiting = true C_Timer.After(0, settle) end
    end
    fontSizes[fs] = size
    size = fontSize(fs, size)
    local path, flags = fs.fcFontPath or FONT, fs.fcFontFlags or ""
    if not fs.noSnap then
        solidPixels(fs)
        size = math.max(u, K.Round(size, u))
    end
    if fs:SetFont(path, size, flags) == false or not fs:GetFont() then fs:SetFont(STANDARD_TEXT_FONT, size, flags) end
    if fs.fcShadow then fs:SetShadowOffset(u, -u) end
end
settle = function()
    local list = fresh
    fresh, waiting = {}, false
    passPixel = screenPixel()
    for i = 1, #list do setFont(list[i], fontSizes[list[i]] or 12, true) end
    passPixel = nil
end
function K.Type(fs, size, shadow, path, flags)
    fs.exact, fs.fcFontPath, fs.fcFontFlags = true, path, flags
    if shadow then
        fs.fcShadow = true
        fs:SetShadowColor(0, 0, 0, shadow)
    end
    setFont(fs, size)
end
-- after the window's scale changes: every text again at whole pixels
K.resnapHooks = {}
local snappedFont = FONT
function K.ResnapFonts()
    local same = snappedFont == FONT
    passPixel = screenPixel()
    for fs, size in pairs(fontSizes) do setFont(fs, size, same) end
    passPixel = nil
    snappedFont = FONT
    for _, fn in ipairs(K.resnapHooks) do pcall(fn) end
end

function K.Lift(fs)
    fs:SetShadowColor(0, 0, 0, K.Style.screenShadow)
    return fs
end
local function textColorName(self, n) self.colorName = n; self:SetTextColor(C(n)) end
local function T(parent, size, colorName, justify, exact)
    local fs = Addon.Localize(parent:CreateFontString(nil, "OVERLAY"))
    if exact then fs.exact = exact end
    fs.fcShadow = true
    fs:SetShadowColor(0, 0, 0, K.Style.shadow)
    fs.colorName = colorName or "text"
    setFont(fs, size or 12)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetSpacing(K.Style.leading)
    fs:SetWordWrap(false)
    fs:SetTextColor(C(fs.colorName))
    fs.SetColorName = textColorName
    return fs
end

local pixelLines = setmetatable({}, { __mode = "k" })
local onePixel = K.PixelUnit
function K.SnapTexture(t)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
end
local function pixelApply(tex, vertical)
    local px = onePixel(tex:GetParent()) * (tex.fcStroke or 1)
    if vertical then tex:SetWidth(px) else tex:SetHeight(px) end
end
local function pixelEach(...)
    for i = 1, select("#", ...) do
        local t = select(i, ...)
        local v = pixelLines[t]
        if v ~= nil then pixelApply(t, v) end
    end
end
-- only when the scale changed since last time: a page full of bordered rows would otherwise
-- redo every border each time it opens. One function serves every frame.
local function pixelOnShow(self)
    local s = self:GetEffectiveScale()
    if s == self.fcPixelScale then return end
    self.fcPixelScale = s
    if self.GetRegions then pixelEach(self:GetRegions()) end
end
function K.PixelLine(tex, vertical, weight)
    tex.fcStroke = weight
    solidPixels(tex)
    pixelLines[tex] = vertical and true or false
    pixelApply(tex, vertical)
    local owner = tex:GetParent()
    if owner and owner.HookScript and not owner.fcPixel then
        owner.fcPixel = true
        owner:HookScript("OnShow", pixelOnShow)
    end
    return tex
end
local layouts = setmetatable({}, weak)
function K.ScaleLayout(region, fn)
    layouts[region] = fn
end
function K.RepixelAll()
    passPixel = screenPixel()
    for t, v in pairs(pixelLines) do pixelApply(t, v) end
    for region, layout in pairs(layouts) do layout(region) end
    passPixel = nil
end
function K.Edges(top, bottom, left, right)
    left:ClearAllPoints()
    right:ClearAllPoints()
    left:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
    left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT")
    right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT")
    right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
    K.PixelLine(top)
    K.PixelLine(bottom)
    K.PixelLine(left, true)
    K.PixelLine(right, true)
end
function K.Crop(t)
    K.SnapTexture(t)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end
function K.InsetIcon(t, edges)
    solidPixels(t)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t:SetPoint("TOPLEFT", edges[3], "TOPRIGHT")
    t:SetPoint("BOTTOMRIGHT", edges[4], "BOTTOMLEFT")
end
function K.Shade(frame)
    if Addon.Native or frame.fcShade then return end
    frame.fcShade = true
    for i = 1, 3 do
        local t = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        t:SetPoint("TOPLEFT", -i * 2, i)
        t:SetPoint("BOTTOMRIGHT", i * 2, -i * 3)
        t:SetColorTexture(0, 0, 0, 0.22 / i)
    end
end
local function fullWidth(fs)
    return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()) or 0
end
K.FullWidth = fullWidth
function K.LayoutSegments(g)
    local n, u = #g.buttons, onePixel(g)
    local width, height = g:GetWidth(), g:GetHeight()
    if n == 0 or not width or not height or width <= 0 or height <= 0 then return end
    local w = math.max(n, math.floor(width / u + 0.5) - 2)
    local h = math.max(u, K.Round(height, u) - 2 * u)
    local needs, total, tight = {}, 0, false
    for i, b in ipairs(g.buttons) do
        needs[i] = b.t and math.ceil(fullWidth(b.t) / u) + 6 or 0
        total, tight = total + needs[i], tight or needs[i] > w / n
    end
    tight = tight and total <= w
    local left, used = 0, 0
    for i, b in ipairs(g.buttons) do
        used = used + needs[i]
        local right = math.floor((tight and used + (w - total) * i / n or i * w / n) + 0.5)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", (left + 1) * u, -u)
        b:SetSize((right - left) * u, h)
        left = right
    end
end
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("UI_SCALE_CHANGED")
    ev:RegisterEvent("DISPLAY_SIZE_CHANGED")
    local pending
    local function refresh()
        pending = nil
        if InCombatLockdown and InCombatLockdown() then
            ev:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        ev:UnregisterEvent("PLAYER_REGEN_ENABLED")
        K.RepixelAll()
        K.ResnapFonts()
    end
    function K.RefreshScale()
        if pending then return end
        pending = true
        C_Timer.After(0, refresh)
    end
    ev:SetScript("OnEvent", K.RefreshScale)
end

function K.FollowDisplay(win, minW, minH, scaleFactor)
    local function targetScale()
        return Addon.WindowScale() * (scaleFactor or 1)
    end
    local wide, high, width, height, desiredW, desiredH
    local function fit()
        local old, new = win:GetScale(), targetScale()
        local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
        if not (sw and sh and sw > 0 and sh > 0 and new and new > 0) then return end
        local roof = win.nativeRoof or 0
        new = math.min(new, sw / minW, sh / (minH + roof))
        local changed = math.abs(old - new) > 0.00001
        local x, y = win:GetLeft(), win:GetTop()
        local w, h = win:GetWidth(), win:GetHeight()
        if not width or math.abs(w - width) > 1 then desiredW = w end
        if not height or math.abs(h - height) > 1 then desiredH = h end
        local u = K.PixelUnit(UIParent) / new
        local roomW, roomH = math.floor(sw / new / u + .0001) * u, math.floor((sh / new - roof) / u + .0001) * u
        width = math.min(roomW, math.max(minW, K.Round(desiredW, u)))
        height = math.min(roomH, math.max(minH, K.Round(desiredH, u)))
        if changed then win:SetScale(new) end
        if math.abs(w - width) + math.abs(h - height) > .0001 then win:SetSize(width, height) end
        if x and y then
            local left = math.max(0, math.min(roomW - width, K.Round(x * old / new, u)))
            local top = math.max(height, math.min(roomH, K.Round(y * old / new, u)))
            if changed or math.abs(left - x) + math.abs(top - y) > .0001 then
                win:ClearAllPoints()
                win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            end
        end
        wide, high = sw, sh
        if changed then K.RefreshScale() end
    end
    win:HookScript("OnShow", fit)
    K.resnapHooks[#K.resnapHooks + 1] = function()
        if not win:IsShown() then return end
        local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
        if sw ~= wide or sh ~= high or math.abs(win:GetScale() - math.min(targetScale(), sw / minW, sh / (minH + (win.nativeRoof or 0)))) > .00001 then fit() end
    end
    return fit
end


local function fade(tex, r, g, b, a)
    if tex.SetGradient and CreateColor then
        if pcall(tex.SetGradient, tex, "HORIZONTAL", CreateColor(r, g, b, a), CreateColor(r, g, b, 0)) then return end
    end
    if tex.SetGradientAlpha then tex:SetGradientAlpha("HORIZONTAL", r, g, b, a, r, g, b, 0) return end
    tex:SetVertexColor(r, g, b, a * 0.5)
end
K.RULE_W = 140
function K.Rule(parent, alpha)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(WHITE)
    K.PixelLine(t)
    paint(function() local r, g, b = C("accent") fade(t, r, g, b, alpha or 0.55) end)
    return t
end

local function borderSet(self, n, a)
    self.name, self.alpha = n or self.name, a or self.alpha
    local r, g, bl = C(self.name)
    for i = 1, 4 do self[i]:SetVertexColor(r, g, bl, self.alpha) end
end
local borderMeta = { __index = { Set = borderSet } }
local function Border(f, name, alpha)
    local b = { name = name or "borderDim", alpha = alpha or 1 }
    for i = 1, 4 do
        b[i] = f:CreateTexture(nil, "BORDER")
        b[i]:SetTexture(WHITE)
    end
    b[1]:SetPoint("TOPLEFT"); b[1]:SetPoint("TOPRIGHT")
    b[2]:SetPoint("BOTTOMLEFT"); b[2]:SetPoint("BOTTOMRIGHT")
    K.Edges(b[1], b[2], b[3], b[4])
    setmetatable(b, borderMeta)
    borders[b] = true
    b:Set()
    return b
end

local function Surface(f, colorName, alpha, borderName, borderAlpha)
    f.bg = solid(f:CreateTexture(nil, "BACKGROUND"), colorName or "field", alpha or 1)
    solidPixels(f.bg)
    f.bg:SetAllPoints()
    if borderName ~= false then f.bd = Border(f, borderName or "borderDim", borderAlpha or 1) end
    -- in the Classic look cards and panels are the game's own insets
    if colorName == "panel" and Addon.Native and Addon.Skin and Addon.Skin.Group(f) then
        f.bg:Hide()
        if f.bd then for i = 1, 4 do f.bd[i]:Hide() end end
    end
    return f
end

-- Something else can hide the tooltip just after it opens (a window settling its layout right after
-- it's shown, for one). For a moment after the mouse arrives, put our tooltip back if that happens
-- while the mouse is still on the same control. Leaving only hides the tooltip if it's ours.
-- the mouse is really on this control (not on a menu or another frame lying over it)
local function hasFocus(o)
    if o.IsMouseMotionFocus then return o:IsMouseMotionFocus() end
    if GetMouseFoci then
        for _, f in ipairs(GetMouseFoci()) do if f == o then return true end end
        return false
    end
    return GetMouseFocus and GetMouseFocus() == o
end
function K.MouseOn(o)
    if not (o and o.IsMouseOver and o:IsVisible() and o:IsMouseOver()) then return false end
    local p = o:GetParent()
    while p and p ~= UIParent do
        local clips = p.IsObjectType and p:IsObjectType("ScrollFrame") or p.DoesClipChildren and p:DoesClipChildren()
        if clips and not p:IsMouseOver() then return false end
        p = p:GetParent()
    end
    return true
end
local tipWatch = CreateFrame("Frame")
tipWatch:Hide()
tipWatch:SetScript("OnUpdate", function(self)
    local o = self.owner
    if not o or GetTime() > (self.untilT or 0) or not o:IsVisible() then self.owner = nil self:Hide() return end
    if IsMouseButtonDown and IsMouseButtonDown() then return end
    if hasFocus(o) and not (GameTooltip:IsShown() and GameTooltip:IsOwned(o)) then
        self.owner = nil
        self.show(o)
        self.owner, self.untilT = o, self.untilT
    end
end)
local function KeepTip(owner, show)
    tipWatch.owner, tipWatch.show, tipWatch.untilT = owner, show, GetTime() + 1.5
    tipWatch:Show()
end
local function DropTip(owner)
    if tipWatch.owner == owner then tipWatch.owner = nil tipWatch:Hide() end
    if GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(owner)) then GameTooltip:Hide() end
end
local function Tip(frame, title, text)
    local function show(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Addon.TrText(title), 1, 1, 1)
        if text then GameTooltip:AddLine(Addon.TrText(text), 0.75, 0.78, 0.82, true) end
        GameTooltip:Show()
    end
    frame:HookScript("OnEnter", function(self) show(self) KeepTip(self, show) end)
    frame:HookScript("OnLeave", function(self) DropTip(self) end)
end

local function Icon(parent, size)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(size, size)
    Surface(holder, "frame", 1, "border", 0.9)
    holder.tex = holder:CreateTexture(nil, "ARTWORK")
    K.InsetIcon(holder.tex, holder.bd)
    function holder:SetIcon(icon) self.tex:SetTexture(icon or QUESTION) end
    return holder
end

local CRISP_LINE_DIR = UI_TEX .. "crisp\\line"
local CRISP_LINE = {
    ["icon-chevron-down"] = { 1, 0 }, ["rp-down"] = { 1, 0 }, ["chevron-down"] = { 1, 0 },
    ["icon-chevron-up"] = { 1, 1 }, ["chevron-up"] = { 1, 1 }, ["icon-chevron-right"] = { 1, 2 },
    ["rp-right"] = { 1, 2 }, ["chevron-right"] = { 1, 2 }, ["icon-chevron-left"] = { 1, 3 }, ["rp-left"] = { 1, 3 },
    ["chevron-left"] = { 1, 3 }, ["icon-plus"] = { 1, 4 }, ["rp-plus"] = { 1, 4 }, ["icon-minus"] = { 1, 5 },
    ["rp-minus"] = { 1, 5 }, ["close-cross"] = { 1, 6 }, ["rp-x"] = { 1, 6 }, ["ui-close"] = { 1, 6 },
    ["icon-check"] = { 1, 7 }, ["rp-check"] = { 1, 7 }, ["hub-tick"] = { 1, 7 }, ["da-i-tick"] = { 1, 7 },
    ["icon-play"] = { 1, 8 }, ["rp-play"] = { 1, 8 }, ["gui-play"] = { 1, 8 }, ["icon-stop"] = { 1, 9 },
    ["rp-stop"] = { 1, 9 }, ["gui-stop"] = { 1, 9 }, ["icon-search"] = { 1, 10 }, ["rp-search"] = { 1, 10 },
    ["icon-eye"] = { 1, 11 }, ["rp-eye"] = { 1, 11 }, ["icon-info"] = { 1, 12 }, ["icon-export"] = { 1, 13 },
    ["rp-export"] = { 1, 13 }, ["ri-export"] = { 1, 13 }, ["icon-import"] = { 1, 14 }, ["icon-reset"] = { 1, 15 },
    ["rp-reset"] = { 1, 15 }, ["icon-gear"] = { 1, 16 }, ["rp-gear"] = { 1, 16 }, ["icon-layout"] = { 1, 17 },
    ["icon-showcase"] = { 1, 17 }, ["rp-layout"] = { 1, 17 }, ["qol-list"] = { 1, 18 }, ["rp-list"] = { 1, 18 },
    ["icon-journal"] = { 1, 19 }, ["icon-font"] = { 1, 20 }, ["icon-speaker"] = { 1, 21 }, ["rp-speaker"] = { 1, 21 },
    ["gui-sound"] = { 1, 21 }, ["rp-mute"] = { 1, 22 }, ["gui-mute"] = { 1, 22 }, ["icon-gossip"] = { 1, 23 },
    ["icon-raid"] = { 1, 24 }, ["icon-unlock"] = { 1, 25 }, ["icon-trash"] = { 1, 26 }, ["ui-trash"] = { 1, 26 },
    ["da-i-clear"] = { 1, 26 }, ["icon-link"] = { 1, 27 }, ["icon-key"] = { 1, 28 }, ["icon-pin"] = { 1, 29 },
    ["pin"] = { 1, 29 }, ["icon-popout"] = { 1, 30 }, ["icon-palette"] = { 1, 31 }, ["icon-spark"] = { 2, 0 },
    ["icon-stats"] = { 2, 1 }, ["icon-stopwatch"] = { 2, 2 }, ["icon-timeline"] = { 2, 3 }, ["icon-move"] = { 2, 4 },
    ["icon-drop"] = { 2, 5 }, ["qol-window"] = { 2, 6 }, ["qol-bolt"] = { 2, 7 }, ["qol-dice"] = { 2, 8 },
    ["qol-coins"] = { 2, 9 }, ["qol-bag"] = { 2, 10 }, ["qol-portal"] = { 2, 11 }, ["ui-cursor"] = { 3, 0 },
    ["ui-brush"] = { 3, 1 }, ["ri-edit"] = { 3, 1 }, ["da-i-pencil"] = { 3, 1 }, ["ui-route"] = { 3, 2 },
    ["ui-stamp"] = { 3, 3 }, ["icon-star"] = { 3, 3 }, ["icon-text"] = { 3, 4 }, ["ri-text"] = { 3, 4 }, ["ui-eraser"] = { 3, 5 },
    ["da-i-eraser"] = { 3, 5 }, ["ui-party"] = { 3, 6 }, ["ri-party"] = { 3, 6 }, ["ui-book"] = { 3, 7 },
    ["ui-waypoint"] = { 3, 8 }, ["ri-follow"] = { 3, 8 }, ["ui-grip"] = { 3, 9 }, ["ui-expand"] = { 3, 10 },
    ["crisp-xp"] = { 3, 11 }, ["crisp-flame"] = { 3, 12 }, ["crisp-sword"] = { 3, 13 }, ["ui-layers"] = { 3, 14 },
    ["icon-boat"] = { 3, 15 }, ["icon-zeppelin"] = { 3, 16 }, ["plan-mark"] = { 3, 17 }, ["mark-plan"] = { 3, 18 },
    ["gui-star"] = { 3, 18 }, ["gui-pause"] = { 3, 19 }, ["gui-help"] = { 3, 20 }, ["gui-grid"] = { 3, 21 },
    ["da-i-fill"] = { 3, 22 }, ["da-i-chat"] = { 3, 23 }, ["da-i-crown"] = { 3, 24 }, ["hl-arrow"] = { 3, 25 },
    ["ui-undo"] = { 3, 26 }, ["da-i-undo"] = { 3, 26 }, ["icon-flag"] = { 2, 12 }, ["icon-swords"] = { 2, 13 },
    ["icon-lock"] = { 2, 14 }, ["icon-copy"] = { 2, 15 }, ["icon-clock"] = { 2, 16 }, ["icon-shield"] = { 2, 17 },
    ["icon-target"] = { 2, 18 }, ["icon-template"] = { 2, 19 }, ["icon-sliders"] = { 2, 20 }, ["icon-bookmark"] = { 2, 21 }, ["icon-map"] = { 2, 22 }, ["icon-globe"] = { 2, 23 }, ["icon-mouse"] = { 2, 24 }, ["icon-plane"] = { 2, 25 },
    ["icon-scroll"] = { 2, 26 },
}
local CRISP_LINE_ONLY = {
    ["rp-down"] = true, ["rp-right"] = true, ["rp-left"] = true, ["rp-plus"] = true, ["rp-minus"] = true,
    ["rp-x"] = true, ["ui-close"] = true, ["rp-check"] = true, ["hub-tick"] = true, ["da-i-tick"] = true,
    ["rp-play"] = true, ["gui-play"] = true, ["rp-stop"] = true, ["gui-stop"] = true, ["rp-search"] = true,
    ["rp-eye"] = true, ["rp-export"] = true, ["ri-export"] = true, ["rp-reset"] = true, ["rp-gear"] = true,
    ["rp-layout"] = true, ["qol-list"] = true, ["rp-list"] = true, ["rp-speaker"] = true, ["gui-sound"] = true,
    ["rp-mute"] = true, ["gui-mute"] = true, ["ui-trash"] = true, ["da-i-clear"] = true, ["qol-coins"] = true,
    ["qol-bag"] = true, ["qol-portal"] = true, ["ui-cursor"] = true, ["ui-brush"] = true, ["ri-edit"] = true,
    ["da-i-pencil"] = true, ["ui-route"] = true, ["ui-stamp"] = true, ["icon-text"] = true, ["ri-text"] = true,
    ["ui-eraser"] = true, ["da-i-eraser"] = true, ["ui-party"] = true, ["ri-party"] = true, ["ui-book"] = true,
    ["ui-waypoint"] = true, ["ri-follow"] = true, ["ui-grip"] = true, ["ui-expand"] = true, ["crisp-xp"] = true,
    ["crisp-flame"] = true, ["crisp-sword"] = true, ["ui-layers"] = true, ["gui-star"] = true, ["gui-pause"] = true,
    ["gui-help"] = true, ["gui-grid"] = true, ["da-i-fill"] = true, ["da-i-chat"] = true, ["da-i-crown"] = true,
    ["hl-arrow"] = true, ["ui-undo"] = true, ["da-i-undo"] = true, ["icon-flag"] = true, ["icon-swords"] = true,
    ["icon-lock"] = true, ["icon-copy"] = true, ["icon-clock"] = true, ["icon-shield"] = true, ["icon-target"] = true,
    ["icon-template"] = true, ["icon-sliders"] = true, ["icon-bookmark"] = true, ["icon-map"] = true, ["icon-globe"] = true, ["icon-mouse"] = true, ["icon-plane"] = true, ["icon-scroll"] = true, ["icon-star"] = true,
}
K.CRISP_LINE = CRISP_LINE
function K.Inline(name, size, r, g, b)
    local e = CRISP_LINE[name]
    if not e then return "" end
    size = size or 12
    local n = math.max(8, math.min(40, math.floor(size / K.PixelUnit(UIParent) + 0.5)))
    return ("|T%s%d-%d:%d:%d:0:0:%d:%d:%d:%d:0:%d:%d:%d:%d|t"):format(CRISP_LINE_DIR, e[1], n, size, size, n * 32, n,
        e[2] * n, (e[2] + 1) * n, n, math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end
function K.InlineTick(size) return K.Inline("icon-check", size, 0.40, 0.86, 0.46) end
function K.InlineCross(size) return K.Inline("ui-close", size, 0.95, 0.40, 0.40) end
local CRISP_MORE_DIR = UI_TEX .. "crisp\\more"
local CRISP_SLOTS = 32
local CRISP_MORE = {
    ["nav-about"] = { 1, 18 }, ["nav-bis"] = { 1, 19 }, ["nav-djsettings"] = { 1, 20 }, ["nav-dungeonjournal"] = { 1, 21 },
    ["nav-font"] = { 1, 22 }, ["nav-general"] = { 1, 23 }, ["nav-guide"] = { 1, 24 }, ["nav-modules"] = { 1, 25 },
    ["nav-plan"] = { 1, 26 }, ["nav-raidlead"] = { 1, 27 }, ["nav-scale"] = { 1, 28 }, ["nav-speedrun"] = { 1, 29 },
    ["nav-spellranks"] = { 1, 30 }, ["nav-tts"] = { 1, 31 }, ["nav-worldroutes"] = { 2, 0 }, ["social-discord"] = { 2, 2 },
    ["social-patreon"] = { 2, 5 }, ["social-paypal"] = { 2, 6 }, ["social-twitch"] = { 2, 8 }, ["role-damage"] = { 2, 9 },
    ["role-healer"] = { 2, 10 }, ["role-tank"] = { 2, 11 }, ["role-leader"] = { 2, 12 }, ["role-assist"] = { 2, 13 },
    ["ornament-diamond"] = { 2, 25 },
}
-- the game's own SetTexture and SetSize for a texture, taken from the first icon made
local rawSetTexture, rawSetSize
local function crispPlain(t)
    t.crispN, t.crispDone = nil, nil
    rawSetTexture(t, t.crispPath)
    t:SetTexCoord(0, 1, 0, 1)
    if t.glyphSize then rawSetSize(t, t.glyphSize, t.glyphSize) end
end
local function crispUpdate(t)
    local slot = t.crispSlot
    if not slot then return end
    if t.crispLazy and not t.glyphSize then crispPlain(t) return end
    local dir, count = t.crispDir, CRISP_SLOTS
    local ppu = pixelsPerUnit(t)
    -- nothing changed since last time (the usual case when a page opens again): leave it be
    if t.crispPPU == ppu and t.crispFor == t.glyphSize and t.crispAt == dir and t.crispDone == slot then return end
    t.crispPPU, t.crispFor, t.crispDone = ppu, t.glyphSize, slot
    local n = math.floor((t.glyphSize or 14) * ppu + 0.5)
    if t.crispLoose and (n < 8 or n > 40) then crispPlain(t) return end
    n = math.max(8, math.min(40, n))
    rawSetSize(t, n / ppu, n / ppu)
    if t.crispN ~= n or t.crispAt ~= dir then
        t.crispN, t.crispAt = n, dir
        rawSetTexture(t, dir .. n)
    end
    t:SetTexCoord(slot / count, (slot + 1) / count, t.crispFlip and 1 or 0, t.crispFlip and 0 or 1)
end
function K.FlipGlyph(t, on)
    t.crispFlip, t.crispDone = on and true or nil, nil
    crispUpdate(t)
end

-- an icon's own SetTexture and SetSize, shared by every icon
local function glyphSetTexture(self, path, ...)
    local key = type(path) == "string" and path:sub(1, #UI_TEX) == UI_TEX and path:sub(#UI_TEX + 1) or nil
    self.crispSlot, self.crispDir = nil, nil
    local lineIcon, more = key and CRISP_LINE[key], key and CRISP_MORE[key]
    if lineIcon then
        self.crispSlot, self.crispDir = lineIcon[2], CRISP_LINE_DIR .. lineIcon[1] .. "-"
    elseif more then
        self.crispSlot, self.crispDir = more[2], CRISP_MORE_DIR .. more[1] .. "-"
    end
    self.crispLoose, self.crispPath = (more or lineIcon and not CRISP_LINE_ONLY[key]) and true or nil, path
    if self.crispLazy and not (key and CRISP_LINE_ONLY[key]) then self.crispLoose = true end
    self.crispDone = nil
    if self.crispSlot then self.crispN = nil; crispUpdate(self) return end
    rawSetTexture(self, path, ...)
    self:SetTexCoord(0, 1, 0, 1)
    if self.glyphSize then rawSetSize(self, self.glyphSize, self.glyphSize) end
end
local function glyphSetSize(self, w, hh)
    if self.crispLazy and hh and hh ~= w then
        self.glyphSize = nil
        if self.crispSlot then crispPlain(self) end
        rawSetSize(self, w, hh)
        return
    end
    self.glyphSize = w
    if self.crispSlot then crispUpdate(self) else rawSetSize(self, w, hh) end
end
function K.IsCrisp(name)
    return (CRISP_LINE[name] or CRISP_MORE[name]) ~= nil
end
function K.Crispen(t)
    if not rawSetTexture then rawSetTexture, rawSetSize = t.SetTexture, t.SetSize end
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    t.crispLazy = true
    K.ScaleLayout(t, crispUpdate)
    t.SetTexture, t.SetSize = glyphSetTexture, glyphSetSize
    local parent = t:GetParent()
    if parent and parent.HookScript then
        local again = function() crispUpdate(t) end
        parent:HookScript("OnShow", again)
        parent:HookScript("OnSizeChanged", again)
    end
    return t
end
local function glyphColorName(self, n, a)
    self.colorName = n
    if a then self.alphaV = a ~= 1 and a or nil end
    paintGlyph(self)
end
local function Glyph(parent, name, size, colorName, alpha, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    if not rawSetTexture then rawSetTexture, rawSetSize = t.SetTexture, t.SetSize end
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    K.ScaleLayout(t, crispUpdate)
    t.SetTexture, t.SetSize = glyphSetTexture, glyphSetSize
    t.glyphSize = size
    t:SetTexture(UI_TEX .. name)
    t:SetSize(size, size)
    if parent.HookScript then
        local again = function() crispUpdate(t) end
        parent:HookScript("OnShow", again)
        parent:HookScript("OnSizeChanged", again)
    end
    t.colorName = colorName or "text"
    if alpha and alpha ~= 1 then t.alphaV = alpha end
    glyphs[t] = true
    paintGlyph(t)
    t.SetColorName = glyphColorName
    return t
end

function K.WindowControl(parent, name, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 26, size or 26)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", 3, -3)
    bg:SetPoint("BOTTOMRIGHT", -3, 3)
    local x = Glyph(b, name, K.Style.icon.normal, "text")
    x:SetPoint("CENTER")
    b.glyph = x
    b:SetScript("OnEnter", function()
        local r, g, blue = C(name == "close-cross" and "bad" or "white")
        bg:SetColorTexture(r, g, blue, name == "close-cross" and .22 or .08)
        x:SetColorName("white")
    end)
    local function leave()
        bg:SetColorTexture(0, 0, 0, 0)
        x:SetColorName("text")
    end
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
    leave()
    return b
end

-- Modern look: section headings in the theme colour over a faint full-width line (no coloured band)
local function caps(text)
    text = text or ""
    if text:find("|", 1, true) then return text end
    return text:upper()
end
K.Caps = caps
local function hairline(parent)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture(WHITE)
    K.PixelLine(t)
    solidName[t] = "borderDim"
    paintSolid(t, "borderDim")
    return t
end
K.Hairline = hairline

-- A window opened while the FojjiCore settings are up comes up above them (and goes back to its own
-- layer when opened without them). Clicking the settings brings them back to the front.
local function aboveSettings(f)
    if not f or f:GetParent() ~= UIParent then return end
    f.fcStrata = f.fcStrata or f:GetFrameStrata()
    local opt = _G.FojjiCoreOptionsFrame
    if opt and opt:IsShown() and opt ~= f then
        f:SetFrameStrata("DIALOG")
        f:SetFrameLevel((opt:GetFrameLevel() or 100) + 30)
    elseif f:GetFrameStrata() ~= f.fcStrata then
        f:SetFrameStrata(f.fcStrata)
    end
    if f.Raise then f:Raise() end
end
function K.AboveSettings(f)
    if not f or f.fcAbove then return end
    f.fcAbove = true
    f:HookScript("OnShow", aboveSettings)
    if f:IsShown() then aboveSettings(f) end
end

local later, laterOrder = {}, {}
function K.Later(view, fn)
    if not later[view] then laterOrder[#laterOrder + 1] = view end
    later[view] = fn
end
function K.Ready(view)
    local fn = view and later[view]
    if not fn then return end
    later[view] = nil
    fn()
end
function K.ReadyAll(each)
    if K.readying or #laterOrder == 0 then return end
    K.readying = true
    local i = 0
    local function step()
        if InCombatLockdown() then C_Timer.After(1, step) return end
        repeat i = i + 1 until not laterOrder[i] or later[laterOrder[i]]
        if not laterOrder[i] then
            wipe(laterOrder)
            K.readying = nil
            if each then each(true) end
            return
        end
        K.Ready(laterOrder[i])
        if each then each() end
        C_Timer.After(0, step)
    end
    step()
end

local function Sheen(f, height, alpha)
    local t = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    t:SetTexture(UI_TEX .. "grad-v")
    t:SetPoint("TOPLEFT", 1, -1)
    t:SetPoint("TOPRIGHT", -1, -1)
    t:SetHeight(height or 40)
    paint(function() local r, g, b = C("accent"); t:SetVertexColor(r, g, b, alpha or 0.07) end)
    if Addon.Native then t:Hide() end
    return t
end

local W = {}
local function native() return Addon.Native and Addon.Skin ~= nil end

function K.InkOn(r, g, b)
    local function lin(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
    if 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b) > 0.179 then return 0.05, 0.05, 0.07 end
    return 1, 1, 1
end

-- Fixed end caps keep curved corners intact on both icon buttons and long fields.
K.CONTROLS = UI_TEX .. "controls\\"
do
    local plate = {}
    plate.__index = plate
    function plate:SetVertexColor(r, g, b, a)
        for i = 1, #self do self[i]:SetVertexColor(r, g, b, a or 1) end
    end
    plate.SetColorTexture = plate.SetVertexColor
    plate.SetColor = plate.SetVertexColor
    function plate:Set(name, a)
        self.name, self.alpha = name or self.name, a or self.alpha
        local r, g, b = C(self.name)
        self:SetVertexColor(r, g, b, self.alpha)
    end
    function plate:SetAlpha(a) for i = 1, #self do self[i]:SetAlpha(a) end end
    function plate:SetShown(on) for i = 1, #self do self[i]:SetShown(on) end end
    function plate:Show() self:SetShown(true) end
    function plate:Hide() self:SetShown(false) end
    -- Physical-size caps. All three slices use the same whole-pixel height.
    -- The middle stretches one solid column horizontally, never the stroke.
    local sheet = K.CONTROLS .. "pixel.tga"
    local buttons, tracks, discs = {}, {}, {}
    local function buildIndex()
        local x, y, row = 0, 0, 0
        local function cell(w, h, cap)
            if x + w > 512 then x, y, row = 0, y + row, 0 end
            local tile = { x = x + 1, y = y + 1, cap = cap }
            x, row = x + w, math.max(row, h)
            return tile
        end
        for h = 164, 6, -1 do
            local cap = math.min(9, math.max(3, math.floor(2.25 + h / 15)))
            buttons[h] = cell(2 * (cap + 3), h + 2, cap)
            if h <= 66 then
                cap = math.ceil(h / 2)
                tracks[h] = cell(2 * (cap + 3), h + 2, cap)
            end
            if h <= 50 then discs[h] = cell(h + 2, h + 2) end
        end
    end
    buildIndex()

    local function strip(f, layer)
        local p = setmetatable({}, plate)
        for i = 1, 3 do
            local t = f:CreateTexture(nil, layer, nil, -6)
            solidPixels(t)
            t:SetTexture(sheet, nil, nil, "LINEAR")
            if i > 1 then t:SetPoint("TOPLEFT", p[i-1], "TOPRIGHT") end
            p[i] = t
        end
        return p
    end
    local function sizeStrip(p, tile, offset, height, unit, w, h, x, y)
        local l, m, r = p[1], p[2], p[3]
        local span = math.min(tile.cap, math.floor((w - 1) / 2))
        local a = tile.x + offset
        local b = a + tile.cap
        local t, bot = tile.y / 1024, (tile.y + height) / 1024
        l:SetTexCoord(a / 512, b / 512, t, bot)
        -- Two identical texel centres prevent the curved edge from bleeding into the flat span.
        m:SetTexCoord((b + 0.5) / 512, (b + 1.5) / 512, t, bot)
        r:SetTexCoord(b / 512, a / 512, t, bot)
        l:SetPoint("TOPLEFT", l:GetParent(), "TOPLEFT", x, y)
        l:SetSize(span * unit, h * unit)
        m:SetSize((w - span * 2) * unit, h * unit)
        r:SetSize(span * unit, h * unit)
    end
    local function fit(f, face, rim, w, h, unit, isTrack)
        local left, top = f:GetLeft() or 0, f:GetTop() or 0
        local x, y = K.Round(left, unit) - left, K.Round(top, unit) - top
        if face.w == w and face.h == h and face.unit == unit and face.x == x and face.y == y then return end
        face.w, face.h, face.unit, face.x, face.y = w, h, unit, x, y
        local height = math.max(6, math.min(h, isTrack and 66 or 164))
        local tile = (isTrack and tracks or buttons)[height]
        sizeStrip(face, tile, 0, height, unit, w, h, x, y)
        sizeStrip(rim, tile, tile.cap + 3, height, unit, w, h, x, y)
    end
    function K.ControlPlate(f)
        local face, rim = setmetatable({}, plate), setmetatable({}, plate)
        face[1] = f:CreateTexture(nil, "BACKGROUND", nil, -6)
        face[1]:SetTexture(WHITE)
        solidPixels(face[1])
        face[1]:SetAllPoints()
        for i = 1, 4 do
            rim[i] = f:CreateTexture(nil, "BORDER")
            rim[i]:SetTexture(WHITE)
        end
        rim[1]:SetPoint("TOPLEFT") rim[1]:SetPoint("TOPRIGHT")
        rim[2]:SetPoint("BOTTOMLEFT") rim[2]:SetPoint("BOTTOMRIGHT")
        K.Edges(rim[1], rim[2], rim[3], rim[4])
        f.fcFace, face.rim = face, rim
        return face, rim
    end

    local function moveKnob(s)
        if not s.unit then return end
        local x = s.pad + K.Round(s.travel * s.pos, s.unit)
        if x == s.lastKnob then return end
        s.lastKnob = x
        s.knob:SetPoint("TOPLEFT", s.bg[1], "TOPLEFT", x, -s.pad)
    end
    local function layoutSwitch(s)
        local u = K.PixelUnit(s)
        local w = math.floor((s:GetWidth() or 32) / u + 0.5)
        local h = math.floor((s:GetHeight() or 18) / u + 0.5)
        if w < 3 or h <= 0 then return end
        fit(s, s.bg, s.rim, w, h, u, true)
        local pad = math.max(1, math.floor(h * 0.14 + 0.5))
        local side = math.max(1, h - 2 * pad)
        local d = math.max(6, math.min(50, side))
        local tile = discs[d]
        s.unit, s.pad, s.travel = u, pad * u, math.max(0, w - h) * u
        s.knob:SetSize(side * u, side * u)
        s.knob:SetTexCoord(tile.x / 512, (tile.x + d) / 512, tile.y / 1024, (tile.y + d) / 1024)
        s.lastKnob = nil
        moveKnob(s)
    end
    function K.SwitchTrack(s)
        roundLayout(s)
        s.pos = 0
        s.bg, s.rim = strip(s, "BACKGROUND"), strip(s, "BORDER")
        s.knob = s:CreateTexture(nil, "OVERLAY")
        s.knob:SetTexture(sheet, nil, nil, "LINEAR")
        solidPixels(s.knob)
        s:HookScript("OnShow", layoutSwitch)
        s:HookScript("OnSizeChanged", layoutSwitch)
        K.ScaleLayout(s, layoutSwitch)
        layoutSwitch(s)
    end

    function K.PaintSwitch(s, p, hot, enabled)
        s.pos = p
        local r, g, b = C("accent")
        local a = enabled and 1 or 0.46
        local lift = hot and enabled and 0.07 or 0
        local v = (1 - p) * (0.21 + lift)
        local m = p * (1 - lift)
        s.bg:SetVertexColor(v + m * r + lift * p, v * 1.08 + m * g + lift * p, v * 1.24 + m * b + lift * p, a)
        local e = (1 - p) * (0.36 + lift * 2)
        s.rim:SetVertexColor(e + p * r, e * 1.06 + p * g, e * 1.18 + p * b, a)
        local k = math.min(1, 0.81 + p * 0.19 + lift * 2)
        s.knob:SetVertexColor(k, k, math.min(1, k + 0.045), a)
        moveKnob(s)
    end

    function K.FieldArrow(f)
        local t = Glyph(f, "icon-chevron-down", K.Style.icon.small, "dim")
        t:SetPoint("RIGHT", -8, 0)
        f.fcList = true
        return t
    end
    function K.FieldState(f, arrow, hot, enabled)
        local open = f.fcOpen and true or false
        if arrow.fcUp ~= open then
            arrow.fcUp = open
            arrow:SetTexture(UI_TEX .. (open and "icon-chevron-up" or "icon-chevron-down"))
        end
        arrow:SetColorName(open and "accent" or hot and "white" or "dim", enabled and 1 or 0.48)
    end
end


function K.ActionFill(hot, danger)
    local r, g, b = C(hot and "buttonHover" or "button")
    local ar, ag, ab = C(danger and "warning" or "accent")
    local tint = hot and 0.21 or 0.13
    return r + (ar - r) * tint, g + (ag - g) * tint, b + (ab - b) * tint, 1
end

local function buttonPaint(self, hover)
    if self.nativeDropdown then
        self.label:SetTextColor(1, 1, 1)
        return
    end
    if self.nativeArt then
        self:NativeState(false)
        Addon.Skin.ButtonText(self.label, self:IsEnabled(), hover)
        if self.icon then self.icon:SetVertexColor(1, hover and 1 or 0.82, hover and 1 or 0, 1) end
        return
    end
    if self.fcList then K.FieldState(self, self.arrow, hover, self:IsEnabled()) end
    if not self:IsEnabled() then
        local r, g, b = C("button")
        self.bg:SetVertexColor(r, g, b, 0.55)
        self.bd:Set("borderDim", 0.8)
        self.label:SetTextColor(C("dim"))
        self.label:SetShadowColor(0, 0, 0, 0)
        if self.icon then self.icon:SetColorName("dim", 0.55) end
        if self.arrow then self.arrow:SetColorName("dim", 0.55) end
        return
    end
    if self.icon then self.icon.alphaV = nil end
    if self.arrow and not self.fcList then self.arrow:SetColorName(self.fcOpen and "accent" or hover and "white" or "dim", 1) end
    if self.kind == "primary" or (self.kind == "danger" and hover) then
        local danger = self.kind == "danger"
        self.bg:SetVertexColor(K.ActionFill(hover, danger))
        self.bd:Set(danger and "warning" or "accent", hover and 1 or 0.62)
        self.label:SetTextColor(C("white"))
        self.label:SetShadowColor(0, 0, 0, 0)
        if self.icon then self.icon:SetColorName("white", 1) end
    elseif self.kind == "danger" then
        local r, g, bl = C("warning")
        local fr, fg, fb, m = C("button")
        self.bg:SetVertexColor(fr, fg, fb, m or 1)
        self.bd:Set("border", 1)
        r, g, bl = r + (1 - r) * 0.35, g + (1 - g) * 0.35, bl + (1 - bl) * 0.35
        self.label:SetTextColor(r, g, bl)
        self.label:SetShadowColor(0, 0, 0, K.Style.shadow)
        if self.icon then
            if self.bare then self.icon:SetColorName("text") else self.icon:SetVertexColor(r, g, bl, 1) end
        end
    else
        local r, g, bl, m = C(self.fcList and (hover and "button" or "field") or (hover and "buttonHover" or "button"))
        self.bg:SetVertexColor(r, g, bl, m or 1)
        if self.fcOpen then
            local ar, ag, ab = C("accent")
            self.bg:SetVertexColor(r + (ar - r) * 0.18, g + (ag - g) * 0.18, bl + (ab - bl) * 0.18, 1)
        end
        self.bd:Set(self.fcOpen and "accent" or hover and "dim" or "border", self.fcOpen and 0.9 or hover and 0.6 or 1)
        self.label:SetTextColor(C((hover or self.fcOpen) and "white" or "text"))
        self.label:SetShadowColor(0, 0, 0, K.Style.shadow)
        if self.icon then self.icon:SetColorName(self.fcOpen and "accent" or hover and "white" or "text") end
    end
end
function K.Grip(b)
    local g = Glyph(b, "ui-grip", 12, "dim")
    g:SetPoint("BOTTOMRIGHT", -3, 3)
    b.tex = g
    b:HookScript("OnEnter", function() g:SetColorName("white") end)
    b:HookScript("OnLeave", function() g:SetColorName("dim") end)
    return g
end
local function buttonEnter(self) self:Paint(true) end
local function buttonLeave(self) self:Paint(false) end
local function buttonSetKind(self, k) self.kind = k; self:Paint(self:IsMouseOver()) end

do
    local fading, driver = {}, CreateFrame("Frame")
    driver:Hide()
    local function stop(b)
        fading[b] = nil
        if b.fcPressed then b.fcPressed = nil; b.fcFace:SetAlpha(1) end
        if b.fcWash then b.fcWash:Hide() end
        if not next(fading) then driver:Hide() end
    end
    driver:SetScript("OnUpdate", function(self, elapsed)
        for b, alpha in pairs(fading) do
            local nextAlpha = math.min(1, alpha + elapsed / K.Style.hover)
            b.fcWash:SetAlpha(nextAlpha)
            if nextAlpha == 1 then fading[b] = nil else fading[b] = nextAlpha end
        end
        if not next(fading) then self:Hide() end
    end)
    local function wash(b, pressed)
        if not b:IsEnabled() or b.off then stop(b) return end
        if b.fcFace and not b.showy then
            if pressed then b.fcPressed = true; b.fcFace:SetAlpha(0.68)
            elseif b.fcPressed then stop(b) end
            return
        end
        if not b.fcWash then
            local t = b:CreateTexture(nil, "ARTWORK", nil, 6)
            t:SetAllPoints()
            b.fcWash = t
        end
        local v = pressed and 0 or 1
        b.fcWash:SetColorTexture(v, v, v, pressed and 0.19 or 0.055)
        b.fcWash:Show()
        if pressed or (InCombatLockdown and InCombatLockdown()) then
            fading[b] = nil
            b.fcWash:SetAlpha(1)
        else
            b.fcWash:SetAlpha(0)
            fading[b] = 0
            driver:Show()
        end
    end
    local function enter(b) wash(b, false) end
    local function down(b) wash(b, true) end
    local function up(b)
        if b:IsMouseOver() then enter(b) else stop(b) end
    end
    function K.Feedback(b)
        if b.nativeArt or b.nativeArrow or b.nativeDropdown or b.fcFeedback then return end
        b.fcFeedback = true
        b:HookScript("OnEnter", enter)
        b:HookScript("OnLeave", stop)
        b:HookScript("OnMouseDown", down)
        b:HookScript("OnMouseUp", up)
        b:HookScript("OnDisable", stop)
        b:HookScript("OnHide", stop)
    end
end

function K.Pair(b, icon, label, gap)
    gap = gap or 7
    label:ClearAllPoints()
    label:SetPoint("CENTER", b, "CENTER", (K.Style.icon.small + gap) / 2, 0)
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", label, "LEFT", -gap, 0)
end
function W.Button(parent, text, width, height, kind, icon)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height or K.Style.height.button)
    if native() then
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetTexture(WHITE)
        solidPixels(b.bg)
        b.bg:SetAllPoints()
        b.bd = Border(b, "border")
    else
        b.bg, b.bd = K.ControlPlate(b)
    end
    b.label = T(b, K.Style.type.body, "text", "CENTER", true)
    b.label:SetPoint("LEFT", 6, 0)
    b.label:SetPoint("RIGHT", -6, 0)
    b.label:SetText(text)
    if icon then
        b.icon = Glyph(b, icon, K.Style.icon.small, "text")
        if text == "" then b.icon:SetPoint("CENTER") else K.Pair(b, b.icon, b.label) end
    end
    b.kind, b.bare = kind or "ghost", text == ""
    local list = kind == "dropdown"
    if native() and (list and Addon.Skin.Dropdown(b) or (not list and Addon.Skin.Button(b))) then
        b.bg:Hide()
        for i = 1, 4 do b.bd[i]:Hide() end
    end
    b.Paint = buttonPaint
    painted[b] = true
    if text and text ~= "" and not list then
        local need = math.max(math.ceil(fullWidth(b.label)), K.TextWidth(text, K.Style.type.body)) + (icon and K.Style.icon.small + 27 or b.nativeArt and 16 or 12)
        if need > width then
            b.fcNeed = need
            b:SetWidth(need)
        end
    end
    b:Paint(false)
    b:SetScript("OnEnter", buttonEnter)
    b:SetScript("OnLeave", buttonLeave)
    b:SetScript("OnEnable", buttonLeave)
    b:SetScript("OnDisable", buttonLeave)
    K.Feedback(b)
    b.SetKind = buttonSetKind
    return b
end

-- one driver slides every switch that's moving, and sleeps when none is
local sliding = {}
local slider = CreateFrame("Frame")
slider:Hide()
slider:SetScript("OnUpdate", function(self, dt)
    local busy = false
    for s in pairs(sliding) do
        local to = s.value and 1 or 0
        local step = dt / 0.12
        if s.pos < to then s.pos = math.min(to, s.pos + step) else s.pos = math.max(to, s.pos - step) end
        s:Paint()
        if s.pos == to then sliding[s] = nil else busy = true end
    end
    if not busy then self:Hide() end
end)

function W.Switch(parent, onChange)
    local s = CreateFrame("Button", nil, parent)
    s:SetSize(32, 18)
    local box = native() and Addon.Skin.Check(s, 24)
    if box then
        s:SetSize(24, 24)
        box:SetPoint("CENTER")
    else
        K.SwitchTrack(s)
    end
    function s:Paint()
        if box then box:Set(self.value, self.hover) return end
        K.PaintSwitch(self, self.pos, self.hover, self:IsEnabled())
    end
    -- Programmatic updates snap to the new value.
    function s:SetValue(v)
        self.value = v and true or false
        local to = self.value and 1 or 0
        if not self.moving or to == self.pos then
            self.pos = to
            sliding[self] = nil
        else
            sliding[self] = true
            slider:Show()
        end
        self:Paint()
    end
    s:SetScript("OnClick", function(self)
        self.moving = not box and not (InCombatLockdown and InCombatLockdown())
        self:SetValue(not self.value)
        if onChange then onChange(self.value) end
        self.moving = false
    end)
    s:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    s:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    s:SetScript("OnHide", function(self)
        self.hover, self.moving = false, false
        if sliding[self] then self:SetValue(self.value) end
    end)
    s:SetScript("OnEnable", s.Paint)
    s:SetScript("OnDisable", s.Paint)
    painted[s] = true
    s:Paint()
    return s
end


function W.SwitchRow(parent, label, onChange, size)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(24)
    row.switch = W.Switch(row, onChange)
    row.switch:SetPoint("LEFT", 0, 0)
    row.label = T(row, size or 13, "text")
    row.label:SetPoint("LEFT", row.switch, "RIGHT", 10, 0)
    row.label:SetPoint("RIGHT", -22, 0)
    row.label:SetText(label)
    row.reset = W.ResetMark(row, function() if row.onReset then row.onReset() end end)
    row.reset:SetPoint("RIGHT", 0, 0)
    row.reset:Hide()
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if self.onReset then self.onReset() end
            return
        end
        self.switch:Click()
    end)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnEnter", function(self) self.label:SetTextColor(C("white")); self.switch.hover = true; self.switch:Paint() end)
    row:SetScript("OnLeave", function(self) self.label:SetTextColor(C(self.label.colorName)); self.switch.hover = false; self.switch:Paint() end)
    function row:SetValue(v) self.switch:SetValue(v) end
    function row:SetCustom(v) self.reset:SetShown(v and true or false) end
    row.h = 24
    seen(row, label)
    return row
end

local function Caption(parent, text)
    local c = T(parent, 12, "tab")
    c:SetText(text)
    seen(c, text)
    return c
end

function W.Input(parent, onCommit)
    local h = CreateFrame("Frame", nil, parent)
    h:SetHeight(K.Style.height.field)
    Surface(h, "frame", 1, "border", 1)
    if native() and Addon.Skin.Input(h) then
        h.bg:SetAlpha(0.6)
        for i = 1, 4 do h.bd[i]:Hide() end
        h.bd.Set = function() end
    end
    local eb = CreateFrame("EditBox", nil, h)
    eb:SetPoint("TOPLEFT", K.Style.gap.control, -2)
    eb:SetPoint("BOTTOMRIGHT", -K.Style.gap.control, 2)
    eb:SetAutoFocus(false)
    K.Type(eb, K.Style.type.body)
    eb:SetTextColor(0.93, 0.95, 0.98)
    eb:SetMaxLetters(80)
    eb:SetScript("OnEscapePressed", function(self) self:SetText(h.value or ""); self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function() h.bd:Set("accent", 1) end)
    eb:SetScript("OnEditFocusLost", function(self)
        h.bd:Set("border", 1)
        local v = self:GetText()
        if v ~= (h.value or "") and onCommit then onCommit(v) end
    end)
    h.box = eb
    function h:SetValue(v)
        self.value = v and tostring(v) or ""
        if not eb:HasFocus() then eb:SetText(self.value) end
    end
    return h
end

function W.Stepper(parent, minV, maxV, step, onChange, suffix)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(112, 28)
    Surface(s, "field", 1, "border", 1)
    s.minV, s.maxV = minV, maxV
    function s:SetRange(a, b) self.minV, self.maxV = a, b end
    local function btn(icon, point, delta)
        local b = CreateFrame("Button", nil, s)
        b:SetSize(28, 28)
        b:SetPoint(point)
        b.g = Glyph(b, icon, K.Style.icon.small, "dim")
        b.g:SetPoint("CENTER")
        b:SetScript("OnEnter", function(self) self.g:SetColorName("white") end)
        b:SetScript("OnLeave", function(self) self.g:SetColorName("dim") end)
        K.Feedback(b)
        b:SetScript("OnClick", function()
            local v = math.max(s.minV, math.min(s.maxV, (s.value or s.minV) + delta))
            if v ~= s.value then s:SetValue(v); if onChange then onChange(v) end end
        end)
        return b
    end
    s.minus = btn("icon-minus", "LEFT", -step)
    s.plus = btn("icon-plus", "RIGHT", step)
    s.text = T(s, 12, "white", "CENTER")
    s.text:SetPoint("LEFT", s.minus, "RIGHT", 0, 0)
    s.text:SetPoint("RIGHT", s.plus, "LEFT", 0, 0)
    function s:SetValue(v)
        self.value = tonumber(v) or self.minV
        if self.format then self.text:SetText(self.format(self.value)) return end
        local txt = (self.value % 1 == 0) and tostring(self.value) or string.format("%.1f", self.value)
        self.text:SetText(txt .. (suffix or "s"))
    end
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(_, d)
        local v = math.max(s.minV, math.min(s.maxV, (s.value or s.minV) + d * step))
        if v ~= s.value then s:SetValue(v); if onChange then onChange(v) end end
    end)
    s.h = 28
    return s
end

function W.Segmented(parent, labels, onChange)
    local g = CreateFrame("Frame", nil, parent)
    g:SetHeight(28)
    Surface(g, "frame", 1, "border", 1)
    g.buttons = {}
    for i, text in ipairs(labels) do
        local b = CreateFrame("Button", nil, g)
        b.bg = b:CreateTexture(nil, "ARTWORK")
        b.bg:SetTexture(WHITE)
        b.bg:SetAllPoints()
        b.t = T(b, 12, "text", "CENTER")
        b.t:SetAllPoints()
        b.t:SetText(text)
        b:SetScript("OnClick", function()
            if g.value ~= i then g:SetValue(i); if onChange then onChange(i) end end
        end)
        b:SetScript("OnEnter", function(self) if g.value ~= i then self.t:SetTextColor(C("white")) end end)
        b:SetScript("OnLeave", function() g:Paint() end)
        K.Feedback(b)
        g.buttons[i] = b
    end
    g.Layout = K.LayoutSegments
    K.ScaleLayout(g, g.Layout)
    function g:Paint()
        for i, b in ipairs(self.buttons) do
            if i == self.value then
                local r, gg, bl = C("accent")
                b.bg:SetVertexColor(r, gg, bl, 0.30)
                b.t:SetTextColor(1, 1, 1)
            else
                b.bg:SetVertexColor(0, 0, 0, 0)
                b.t:SetTextColor(C(native() and "tab" or "dim"))
            end
        end
    end
    function g:SetValue(v) self.value = v; self:Paint() end
    g:SetScript("OnSizeChanged", g.Layout)
    g:HookScript("OnShow", g.Layout)
    paint(function() g:Paint() end)
    g.h = 28
    return g
end

local function dropdownOpen(self, open)
    self.fcOpen = open
    if not self.fcList then self.arrow:SetTexture(UI_TEX .. (open and "icon-chevron-up" or "icon-chevron-down")) end
    self:Paint(self:IsMouseOver())
end
local function dropdownClick(self) if self.onOpen then self.onOpen(self) end end
local function dropdownSetText(self, t) self.label:SetText(t) end
function W.Dropdown(parent, width, onOpen)
    local b = W.Button(parent, "", width, K.Style.height.field, "dropdown")
    b.label:ClearAllPoints()
    b.label:SetJustifyH("LEFT")
    if native() then
        b.label:SetPoint("LEFT", K.Style.gap.inset, 0)
        b.label:SetPoint("RIGHT", -26, 0)
        b.arrow = Glyph(b, "icon-chevron-down", K.Style.icon.small, "dim")
        b.arrow:SetPoint("RIGHT", -8, 0)
        if b.nativeDropdown then b.arrow:SetAlpha(0) end
    else
        b.label:SetPoint("LEFT", 9, 0)
        b.label:SetPoint("RIGHT", -29, 0)
        b.arrow = K.FieldArrow(b)
        b:Paint(false)
    end
    b.SetMenuOpen = dropdownOpen
    b.onOpen = onOpen
    b:SetScript("OnClick", dropdownClick)
    b.SetText = dropdownSetText
    return b
end

local function openMenu(owner, entries, width)
    if not (Addon.OptionsMenu and Addon.OptionsMenu.Open) then return end
    width = width or math.max(owner.fcList and 0 or 200, owner:GetWidth() or 0)
    Addon.OptionsMenu.Open(owner, entries, { width = width, maxRows = 10 })
end

function W.Search(parent, width, onChange)
    local s = W.Input(parent, nil)
    s:SetWidth(width)
    s.icon = Glyph(s, "icon-search", 14, "dim")
    s.icon:SetPoint("LEFT", K.Style.gap.control, 0)
    s.box:ClearAllPoints()
    s.box:SetPoint("TOPLEFT", 28, -2)
    s.box:SetPoint("BOTTOMRIGHT", -K.Style.gap.control, 2)
    s.hint = T(s, K.Style.type.body, "dim", nil, true)
    s.hint:SetPoint("LEFT", 28, 0)
    s.hint:SetText("Search...")
    s.box:SetScript("OnTextChanged", function(self)
        s.hint:SetShown(self:GetText() == "" and not self:HasFocus())
        if onChange then onChange(self:GetText()) end
    end)
    s.box:HookScript("OnEditFocusGained", function() s.hint:Hide() s.icon:SetColorName("accent") end)
    s.box:HookScript("OnEditFocusLost", function(box) s.hint:SetShown(box:GetText() == "") s.icon:SetColorName("dim") end)
    return s
end

function W.Slider(parent, label, minV, maxV, step, onChange, fmt)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(46)
    c.label = T(c, 13, "text")
    c.label:SetPoint("TOPLEFT", 0, 0)
    c.label:SetText(label)
    c.value = T(c, 12, "white", "RIGHT")
    c.value:SetPoint("TOPRIGHT", 0, 0)
    local s = CreateFrame("Slider", nil, c)
    s:SetPoint("TOPLEFT", 0, -22)
    s:SetPoint("TOPRIGHT", 0, -22)
    s:SetHeight(16)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(minV, maxV)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    s:EnableMouseWheel(true)
    local size = native() and 6 or 3
    local track = solid(s:CreateTexture(nil, "BACKGROUND"), native() and "frame" or "border", 1)
    track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(size)
    if native() then
        local tb = CreateFrame("Frame", nil, c)
        tb:SetPoint("LEFT", s, "LEFT"); tb:SetPoint("RIGHT", s, "RIGHT"); tb:SetHeight(size)
        tb:SetFrameLevel(c:GetFrameLevel() + 1)
        s:SetFrameLevel(c:GetFrameLevel() + 3)
        Border(tb, "border")
    end
    local fill = solid(s:CreateTexture(nil, "ARTWORK"), "accent", 0.85)
    fill:SetPoint("LEFT")
    fill:SetHeight(size)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    if native() then
        thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        thumb:SetSize(32, 32)
    else
        thumb:SetTexture(K.CONTROLS .. "thumb.tga")
        thumb:SetSize(14, 14)
    end
    s:SetThumbTexture(thumb)
    local function show(v)
        c.value:SetText(fmt and fmt(v) or tostring(v))
        local w = s:GetWidth() or 0
        local pct = (maxV > minV) and (v - minV) / (maxV - minV) or 0
        fill:SetWidth(math.max(1, w * pct))
    end
    s:SetScript("OnValueChanged", function(_, v, user)
        v = math.floor(v / step + 0.5) * step
        show(v)
        if onChange then onChange(v, user) end
    end)
    s:SetScript("OnMouseWheel", function(self, d)
        self:SetValue(math.max(minV, math.min(maxV, (self:GetValue() or minV) + d * step)))
    end)
    s:SetScript("OnSizeChanged", function() show(s:GetValue() or minV) end)
    c.slider = s
    function c:SetValue(v) s:SetValue(v); show(v) end
    function c:GetValue() return s:GetValue() end
    c.h = 46
    seen(c, label)
    return c
end

-- A slider over a short list of named steps: a slim track with a round thumb, and the step's name
-- in a box beside it. The choice is only handed over when the mouse lets go. While the value isn't
-- the player's own (not active) the track is empty and everything is dimmed.
function W.StepSlider(parent, width, onPick)
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(width or 200, 22)
    c.box = CreateFrame("Frame", nil, c)
    c.box:SetPoint("RIGHT")
    c.box:SetSize(60, 22)
    Surface(c.box, "frame", 1, "border")
    c.value = T(c.box, 12, "white", "CENTER")
    c.value:SetPoint("LEFT", 4, 0)
    c.value:SetPoint("RIGHT", -4, 0)
    local s = CreateFrame("Slider", nil, c)
    s:SetPoint("LEFT", 0, 0)
    s:SetPoint("RIGHT", c.box, "LEFT", -10, 0)
    s:SetHeight(18)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(1, 2)
    s:SetValueStep(1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local track = solid(s:CreateTexture(nil, "BACKGROUND"), "border", 1)
    track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(3)
    local fill = s:CreateTexture(nil, "ARTWORK")
    fill:SetTexture(WHITE)
    fill:SetPoint("LEFT")
    fill:SetHeight(3)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    local stock = native()
    if stock then
        thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        thumb:SetSize(32, 32)
    else
        thumb:SetTexture(K.CONTROLS .. "thumb.tga")
        thumb:SetSize(14, 14)
    end
    s:SetThumbTexture(thumb)
    c.steps, c.active, c.index = 2, false, 1
    local syncing, hover, held = false, false, false
    local function index() return math.max(1, math.min(c.steps, math.floor((s:GetValue() or 1) + 0.5))) end
    local function draw()
        local w = s:GetWidth() or 0
        local pct = c.steps > 1 and (index() - 1) / (c.steps - 1) or 0
        local lit = c.active or held
        fill:SetShown(lit and pct > 0)
        fill:SetWidth(math.max(1, w * pct))
        local r, g, b = C("accent")
        fill:SetVertexColor(r, g, b, 1)
        if stock then
            thumb:SetAlpha(lit and 1 or 0.45)
        else
            local size = (hover or held) and 16 or 14
            thumb:SetSize(size, size)
            if held then
                thumb:SetVertexColor(r, g, b, 1)
            elseif lit then
                thumb:SetVertexColor(1, 1, 1, 1)
            else
                local dr, dg, db = C("dim")
                thumb:SetVertexColor(dr, dg, db, hover and 1 or 0.8)
            end
        end
        c.value:SetColorName(lit and "white" or "dim")
        if c.box.bd then c.box.bd:Set((hover or held) and "accent" or "border", (hover or held) and 0.8 or 1) end
    end
    s:SetScript("OnValueChanged", function()
        draw()
        -- while it's being dragged the name follows the thumb
        if not syncing and c.textFor then c.value:SetText(c.textFor(index()) or "") end
    end)
    s:SetScript("OnMouseDown", function() held = true; draw() end)
    s:SetScript("OnMouseUp", function()
        held = false
        local i = index()
        if onPick and (not c.active or i ~= c.index) then onPick(i) end
        draw()
    end)
    s:SetScript("OnEnter", function() hover = true; draw() end)
    s:SetScript("OnLeave", function() hover = false; draw() end)
    s:SetScript("OnSizeChanged", draw)
    paint(draw)
    c.slider = s
    -- the box is made wide enough for the longest of these, so no name is ever cut short. idle is
    -- what it says while the value isn't the player's own; the step names leave room (spare) for
    -- whatever sits in the box beside them
    function c:FitBox(texts, idle, spare)
        local fs = self.value
        -- measured with the box out of the way, so a narrow box can't shorten the answer
        self.box:SetWidth(800)
        local function natural()
            if fs.GetUnboundedStringWidth then return fs:GetUnboundedStringWidth() or 0 end
            return fs:GetStringWidth() or 0
        end
        local widest = 0
        if idle then
            fs:SetText(idle)
            widest = natural()
        end
        for _, text in ipairs(texts) do
            fs:SetText(text)
            widest = math.max(widest, natural() + (spare or 0))
        end
        self.boxW = math.max(44, math.ceil(widest) + 16)
        self.box:SetWidth(self.boxW)
        return self.boxW
    end
    -- room (spare) on the right of the box, taken from the name
    function c:SetSpare(spare)
        self.value:ClearAllPoints()
        self.value:SetPoint("LEFT", 4, 0)
        self.value:SetPoint("RIGHT", -4 - (spare or 0), 0)
    end
    -- steps: how many there are; i: where the thumb sits; text: what to write; active: the player's own value
    function c:Set(steps, i, text, active)
        syncing = true
        self.steps = math.max(2, steps or 2)
        self.index = math.max(1, math.min(self.steps, i or 1))
        self.active = active and true or false
        s:SetMinMaxValues(1, self.steps)
        s:SetValue(self.index)
        self.value:SetText(text or "")
        syncing = false
        draw()
    end
    return c
end

function W.Card(parent, title, desc, icon)
    local card = CreateFrame("Frame", nil, parent)
    if native() then
        Surface(card, "panel", 0.97, "borderDim")
    else
        Surface(card, "panel", 0.97, "borderDim", 0)
    end
    card.accent = solid(card:CreateTexture(nil, "ARTWORK"), "accent", 0.9)
    card.accent:SetSize(3, 16)
    card.accent:SetPoint("TOPLEFT", 0, -16)
    card.accent:Hide()
    local textX = K.Style.gap.group
    if icon then
        card.icon = Icon(card, 34)
        card.icon:SetPoint("TOPLEFT", 16, -14)
        card.icon:SetIcon(icon)
        textX = 60
    end
    card.title = T(card, native() and 16 or K.Style.type.heading, native() and "title" or "white", nil, true)
    card.title:SetPoint("TOPLEFT", textX, (icon and not desc) and -23 or -16)
    card.title:SetPoint("RIGHT", -K.Style.gap.group, 0)
    card.title:SetWordWrap(true)
    card.title:SetText(title or "")
    seen(card, title, desc, "card")
    if not native() and title and title ~= "" then
        card.rule = hairline(card)
        card.rule:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -4)
        card.rule:SetPoint("RIGHT", -16, 0)
    end
    card.y = (icon and not desc) and 60 or 44
    if desc then
        card.desc = T(card, K.Style.type.note, "dim", nil, true)
        card.desc:SetPoint("TOPLEFT", textX, -40)
        card.desc:SetPoint("RIGHT", -16, 0)
        card.desc:SetWordWrap(true)
        card.desc:SetJustifyV("TOP")
        card.desc:SetText(desc)
        card.y = 64
    end
    if native() and card.nativeGroup then
        -- the Classic look: a section on the stone (gold heading, divider), not a box
        card.nativeGroup:Hide()
        if title and title ~= "" then
            card.divider = Addon.Skin.Divider(card)
            card.divider:SetPoint("TOPLEFT", card.desc or card.title, "BOTTOMLEFT", 0, card.desc and -4 or -5)
            card.divider:SetPoint("RIGHT", -16, 0)
        end
    end
    card.items = {}
    local function flowRow(row, w, base)
        local x, y, gap = 0, 0, row.flowGap or 8
        for _, kid in ipairs(row.flow) do
            if kid:IsShown() then
                local kw = kid:GetWidth() or 100
                if x > 0 and x + kw > w then x, y = 0, y + base + 6 end
                kid:ClearAllPoints()
                kid:SetPoint("TOPLEFT", row, "TOPLEFT", x, -y + (base - (kid:GetHeight() or base)) / -2)
                x = x + kw + gap
            end
        end
        return y + base
    end
    function card:Add(widget, height, gap, indent)
        if type(widget.flow) == "table" then widget.fill = nil end
        widget:SetParent(self)
        widget:ClearAllPoints()
        widget:SetPoint("TOPLEFT", 16 + (indent or 0), -self.y)
        if widget.fill ~= false then widget:SetPoint("RIGHT", -16, 0) end
        if height then widget:SetHeight(height) end
        self.items[#self.items + 1] = { w = widget, h = height or widget.h or 24, base = height or widget.h or 24, gap = gap or K.Style.gap.control, indent = indent }
        self.y = self.y + (height or widget.h or 24) + (gap or K.Style.gap.control)
        self:SetHeight(self.y + 8)
        return widget
    end
    function card:Restack()
        local extra = math.max(0, math.ceil(self.title:GetStringHeight() or 0) - 18)
        local y = (icon and not desc) and 60 or 44
        if self.desc then
            self.desc:SetPoint("TOPLEFT", textX, -40 - extra)
            local dh = self.desc.GetStringHeight and self.desc:GetStringHeight()
            y = 48 + math.max(16, tonumber(dh) or 16)
        end
        y = y + extra
        for _, it in ipairs(self.items) do
            if it.w:IsShown() then
                if type(it.w.flow) == "table" then
                    local w = (self:GetWidth() or 400) - 32 - (it.indent or 0)
                    if w > 40 then it.h = flowRow(it.w, w, it.base or 28); it.w:SetHeight(it.h) end
                end
                it.w:ClearAllPoints()
                it.w:SetPoint("TOPLEFT", 16 + (it.indent or 0), -y)
                if it.w.fill ~= false then it.w:SetPoint("RIGHT", -16, 0) end
                y = y + it.h + it.gap
            end
        end
        self:SetHeight(y + 8)
    end
    return card
end

function W.CardStack(page, top, UI)
    local scroll = UI.Scroll(page)
    scroll:SetPoint("TOPLEFT", 0, top or -54)
    scroll:SetPoint("BOTTOMRIGHT", -18, 0)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(600, 10)
    scroll:SetScrollChild(body)
    local stack = { scroll = scroll, body = body, cards = {} }
    function stack:Add(card)
        card:SetParent(body)
        self.cards[#self.cards + 1] = card
        return card
    end
    function stack:Layout()
        local w = scroll:GetWidth() or 600
        body:SetWidth(w)
        local cols = w >= 900 and 2 or 1
        local colW = cols == 2 and math.floor((w - 16) / 2) or math.min(w, 760)
        local y, last = { 0, 0 }, {}
        local function even()
            local d = y[1] - y[2]
            local short = d > 0 and 2 or 1
            if last[1] and last[2] and d ~= 0 and math.abs(d) <= 64 then
                last[short]:SetHeight(last[short]:GetHeight() + math.abs(d))
                y[short] = y[3 - short]
            end
            last[1], last[2] = nil, nil
        end
        for _, card in ipairs(self.cards) do
            if card:IsShown() and card.wide then
                even()
                local top = math.max(y[1], y[2])
                card:SetWidth(cols == 2 and w or colW)
                if card.Restack then card:Restack() end
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", 0, -top)
                y[1] = top + (card:GetHeight() or 0) + K.Style.gap.group
                y[2] = y[1]
            elseif card:IsShown() then
                card:SetWidth(colW)
                if card.Restack then card:Restack() end
                local col = (cols == 2 and y[2] < y[1]) and 2 or 1
                -- a card can ask for a column
                if cols == 2 and card.col then col = card.col end
                card:ClearAllPoints()
                card:SetPoint("TOPLEFT", (col - 1) * (colW + 16), -y[col])
                y[col] = y[col] + (card:GetHeight() or 0) + K.Style.gap.group
                last[col] = card
            end
        end
        even()
        body:SetHeight(math.max(y[1], y[2]) + 4)
    end
    scroll:SetScript("OnSizeChanged", function() stack:Layout() end)
    return stack
end

function W.ResetMark(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    b.t = Glyph(b, "icon-reset", 12, "dim")
    b.t:SetPoint("CENTER")
    b:SetScript("OnEnter", function(self)
        self.t:SetColorName("accent")
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(Addon.TrText("Changed - click to reset"), 1, 1, 1)
            GameTooltip:AddLine(Addon.TrText("Goes back to the pack's default."), 0.75, 0.78, 0.82)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self) self.t:SetColorName("dim"); if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnClick", function() if onClick then onClick() end end)
    return b
end

local picker
local function grad(t, orient, a, b)
    t:SetTexture(WHITE)
    if t.SetGradientAlpha then
        t:SetGradientAlpha(orient, a[1], a[2], a[3], a[4] or 1, b[1], b[2], b[3], b[4] or 1)
    elseif CreateColor then
        t:SetGradient(orient, CreateColor(a[1], a[2], a[3], a[4] or 1), CreateColor(b[1], b[2], b[3], b[4] or 1))
    end
end
local function hsv2rgb(h, s, v)
    h = (h % 1) * 6
    local i = math.floor(h)
    local f = h - i
    local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    if i == 0 then return v, t, p elseif i == 1 then return q, v, p elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v elseif i == 4 then return t, p, v end
    return v, p, q
end
local function rgb2hsv(r, g, b)
    local mx, mn = math.max(r, g, b), math.min(r, g, b)
    local d = mx - mn
    local h = 0
    if d > 0 then
        if mx == r then h = ((g - b) / d) % 6 elseif mx == g then h = (b - r) / d + 2 else h = (r - g) / d + 4 end
        h = h / 6
    end
    return h, mx > 0 and d / mx or 0, mx
end
local function round3(x) return math.floor(x * 1000 + 0.5) / 1000 end
local function hexOf(r, g, b) return ("%02X%02X%02X"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)) end
local function store(key)
    local db = _G.FojjiCoreDB
    if type(db) ~= "table" then return {} end
    db[key] = type(db[key]) == "table" and db[key] or {}
    return db[key]
end
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local function buildPicker()
    local f = CreateFrame("Frame", "FojjiCoreColorPicker", UIParent)
    f:SetSize(340, 372)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    Addon.FreeWindow(f)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    Surface(f, "sidebar", 0.98, "border", 1)
    if UISpecialFrames then tinsert(UISpecialFrames, "FojjiCoreColorPicker") end

    local title = T(f, 14, "white")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("Colour")
    local close = CreateFrame("Button", nil, f)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -8, -8)
    close.g = Glyph(close, "close-cross", 14, "dim")
    close.g:SetPoint("CENTER")
    close:SetScript("OnEnter", function() close.g:SetColorName("white") end)
    close:SetScript("OnLeave", function() close.g:SetColorName("dim") end)
    close:SetScript("OnClick", function() f:Hide() end)
    local hr = solid(f:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    Addon.UIKit.PixelLine(hr); hr:SetPoint("TOPLEFT", 1, -38); hr:SetPoint("TOPRIGHT", -1, -38)

    local SQ = 176
    local sv = CreateFrame("Frame", nil, f)
    sv:SetSize(SQ, SQ)
    sv:SetPoint("TOPLEFT", 14, -50)
    Surface(sv, "frame", 1, "border", 1)
    sv.base = sv:CreateTexture(nil, "ARTWORK", nil, 1)
    sv.base:SetTexture(WHITE)
    sv.base:SetPoint("TOPLEFT", 1, -1); sv.base:SetPoint("BOTTOMRIGHT", -1, 1)
    sv.white = sv:CreateTexture(nil, "ARTWORK", nil, 2)
    sv.white:SetAllPoints(sv.base)
    grad(sv.white, "HORIZONTAL", { 1, 1, 1, 1 }, { 1, 1, 1, 0 })
    sv.black = sv:CreateTexture(nil, "ARTWORK", nil, 3)
    sv.black:SetAllPoints(sv.base)
    grad(sv.black, "VERTICAL", { 0, 0, 0, 1 }, { 0, 0, 0, 0 })
    sv.dot = sv:CreateTexture(nil, "OVERLAY")
    sv.dot:SetTexture(UI_TEX .. "ui-ring")
    sv.dot:SetSize(14, 14)

    local function bar(x)
        local b = CreateFrame("Frame", nil, f)
        b:SetSize(16, SQ)
        b:SetPoint("TOPLEFT", sv, "TOPRIGHT", x, 0)
        Surface(b, "frame", 1, "border", 1)
        b.mark = CreateFrame("Frame", nil, b)
        b.mark:SetSize(22, 6)
        b.mark:SetFrameLevel(b:GetFrameLevel() + 3)
        Surface(b.mark, "white", 0, "white", 1)
        return b
    end
    local hue = bar(10)
    local HUES = { { 1, 0, 0 }, { 1, 1, 0 }, { 0, 1, 0 }, { 0, 1, 1 }, { 0, 0, 1 }, { 1, 0, 1 }, { 1, 0, 0 } }
    local seg = (SQ - 2) / 6
    for i = 1, 6 do
        local t = hue:CreateTexture(nil, "ARTWORK")
        t:SetPoint("TOPLEFT", 1, -1 - (i - 1) * seg)
        t:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * seg)
        t:SetHeight(seg)
        grad(t, "VERTICAL", HUES[i + 1], HUES[i])
    end
    local alpha = bar(34)
    local CH = 8
    for row = 0, math.floor((SQ - 2) / CH) - 1 do
        for col = 0, 1 do
            local t = alpha:CreateTexture(nil, "ARTWORK", nil, 1)
            t:SetTexture(WHITE)
            local v = ((row + col) % 2 == 0) and 0.32 or 0.18
            t:SetVertexColor(v, v, v, 1)
            t:SetSize(7, CH)
            t:SetPoint("TOPLEFT", 1 + col * 7, -1 - row * CH)
        end
    end
    alpha.fill = alpha:CreateTexture(nil, "ARTWORK", nil, 2)
    alpha.fill:SetPoint("TOPLEFT", 1, -1); alpha.fill:SetPoint("BOTTOMRIGHT", -1, 1)

    local col = CreateFrame("Frame", nil, f)
    col:SetPoint("TOPLEFT", alpha, "TOPRIGHT", 14, 0)
    col:SetPoint("RIGHT", -14, 0)
    col:SetHeight(SQ)
    local prev = CreateFrame("Frame", nil, col)
    prev:SetPoint("TOPLEFT"); prev:SetPoint("TOPRIGHT")
    prev:SetHeight(56)
    Surface(prev, "frame", 1, "border", 1)
    prev.new = prev:CreateTexture(nil, "ARTWORK")
    prev.new:SetTexture(WHITE)
    prev.new:SetPoint("TOPLEFT", 1, -1); prev.new:SetPoint("TOPRIGHT", -1, -1); prev.new:SetHeight(34)
    prev.old = CreateFrame("Button", nil, prev)
    prev.old:SetPoint("TOPLEFT", prev.new, "BOTTOMLEFT"); prev.old:SetPoint("BOTTOMRIGHT", -1, 1)
    prev.old.t = prev.old:CreateTexture(nil, "ARTWORK")
    prev.old.t:SetTexture(WHITE); prev.old.t:SetAllPoints()
    Tip(prev.old, "Before", "Click to go back to the colour you started with.")
    local hexCap = T(col, 11, "dim"); hexCap:SetPoint("TOPLEFT", prev, "BOTTOMLEFT", 0, -10); hexCap:SetText("HEX")
    local hex = W.Input(col)
    hex:SetPoint("TOPLEFT", hexCap, "BOTTOMLEFT", 0, -4); hex:SetPoint("RIGHT")
    hex:SetHeight(24)
    local aCap = T(col, 11, "dim"); aCap:SetPoint("TOPLEFT", hex, "BOTTOMLEFT", 0, -8); aCap:SetText("OPACITY")
    local aIn = W.Input(col)
    aIn:SetPoint("TOPLEFT", aCap, "BOTTOMLEFT", 0, -4); aIn:SetPoint("RIGHT")
    aIn:SetHeight(24)

    local function swatch(parent, size)
        local s = CreateFrame("Button", nil, parent)
        s:SetSize(size, size)
        s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        Surface(s, "frame", 1, "border", 1)
        s.c = s:CreateTexture(nil, "ARTWORK")
        s.c:SetTexture(WHITE)
        s.c:SetPoint("TOPLEFT", 2, -2); s.c:SetPoint("BOTTOMRIGHT", -2, 2)
        s:SetScript("OnEnter", function(self)
            self.bd:Set("accent", 1)
            if self.tip and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:AddLine(Addon.TrText(self.tip), 1, 1, 1)
                if self.tip2 then GameTooltip:AddLine(Addon.TrText(self.tip2), 0.75, 0.78, 0.82) end
                GameTooltip:Show()
            end
        end)
        s:SetScript("OnLeave", function(self) self.bd:Set("border", 1); if GameTooltip then GameTooltip:Hide() end end)
        return s
    end
    local SW, GAP = 24, 5
    local function section(text, y)
        local cap = T(f, 11, "dim")
        cap:SetPoint("TOPLEFT", 14, y)
        cap:SetText(text)
        local line = solid(f:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
        Addon.UIKit.PixelLine(line); line:SetPoint("LEFT", cap, "RIGHT", 8, 0); line:SetPoint("RIGHT", f, "RIGHT", -14, 0)
        return cap
    end
    local Y0 = -50 - SQ - 14
    section("CLASS COLOURS", Y0)
    f.class = {}
    for i, cls in ipairs(CLASS_ORDER) do
        local s = swatch(f, SW)
        s:SetPoint("TOPLEFT", 14 + (i - 1) * (SW + GAP), Y0 - 16)
        local set = type(CUSTOM_CLASS_COLORS) == "table" and CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
        local cc = type(set) == "table" and set[cls] or nil
        s.rgb = cc and { cc.r, cc.g, cc.b } or { 1, 1, 1 }
        s.c:SetVertexColor(s.rgb[1], s.rgb[2], s.rgb[3], 1)
        s.tip = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or cls
        f.class[i] = s
    end
    section("FAVOURITES", Y0 - 50)
    f.favs = {}
    for i = 1, 10 do
        local s = swatch(f, SW)
        s:SetPoint("TOPLEFT", 14 + (i - 1) * (SW + GAP), Y0 - 66)
        s.tip, s.tip2 = "Favourite", "Click to use. Right-click to remove."
        f.favs[i] = s
    end
    local addFav = CreateFrame("Button", nil, f)
    addFav:SetSize(SW, SW)
    Surface(addFav, "frame", 1, "border", 1)
    addFav.g = Glyph(addFav, "icon-plus", 12, "accent")
    addFav.g:SetPoint("CENTER")
    Tip(addFav, "Add to favourites", "Keeps this colour here for every colour you pick.")
    addFav:HookScript("OnEnter", function(self) self.bd:Set("accent", 1) end)
    addFav:HookScript("OnLeave", function(self) self.bd:Set("border", 1) end)
    section("RECENT", Y0 - 100)
    f.recent = {}
    for i = 1, 10 do
        local s = swatch(f, SW)
        s:SetPoint("TOPLEFT", 14 + (i - 1) * (SW + GAP), Y0 - 116)
        s.tip = "Recent"
        f.recent[i] = s
    end
    f:SetHeight(-(Y0 - 116) + SW + 56)

    local cancel = W.Button(f, "Cancel", 86, 26)
    cancel:SetPoint("BOTTOMRIGHT", -14, 12)
    local apply = W.Button(f, "Apply", 86, 26, "primary", "icon-check")
    apply:SetPoint("RIGHT", cancel, "LEFT", -6, 0)

    local st = {}
    local function out()
        local r, g, b = hsv2rgb(st.h, st.s, st.v)
        local c = { round3(r), round3(g), round3(b) }
        if st.a < 0.999 then c[4] = round3(st.a) end
        return c
    end
    local pending
    local function push()
        local c = out()
        pending = c
        C_Timer.After(0, function() if pending and f.onChange then local p = pending; pending = nil; f.onChange(p) end end)
    end
    local function paintAll(skipInputs)
        local r, g, b = hsv2rgb(st.h, st.s, st.v)
        local hr_, hg, hb = hsv2rgb(st.h, 1, 1)
        sv.base:SetVertexColor(hr_, hg, hb, 1)
        sv.dot:ClearAllPoints()
        sv.dot:SetPoint("CENTER", sv, "BOTTOMLEFT", 1 + st.s * (SQ - 2), 1 + st.v * (SQ - 2))
        sv.dot:SetVertexColor(st.v > 0.6 and st.s < 0.5 and 0 or 1, st.v > 0.6 and st.s < 0.5 and 0 or 1, st.v > 0.6 and st.s < 0.5 and 0 or 1, 1)
        hue.mark:ClearAllPoints()
        hue.mark:SetPoint("CENTER", hue, "TOP", 0, -1 - st.h * (SQ - 2))
        alpha.mark:ClearAllPoints()
        alpha.mark:SetPoint("CENTER", alpha, "TOP", 0, -1 - (1 - st.a) * (SQ - 2))
        grad(alpha.fill, "VERTICAL", { r, g, b, 0 }, { r, g, b, 1 })
        prev.new:SetVertexColor(r, g, b, st.a)
        if not skipInputs then
            hex:SetValue("#" .. hexOf(r, g, b))
            aIn:SetValue(math.floor(st.a * 100 + 0.5) .. "%")
        end
    end
    local function setRGB(c, keepAlpha)
        st.h, st.s, st.v = rgb2hsv(c[1] or 1, c[2] or 1, c[3] or 1)
        if not keepAlpha then st.a = c[4] or 1 end
        paintAll(); push()
    end
    f.SetRGB = setRGB

    local function track(frame, fn)
        frame:EnableMouse(true)
        frame:SetScript("OnMouseDown", function(self)
            self:SetScript("OnUpdate", function(s)
                if not IsMouseButtonDown("LeftButton") then s:SetScript("OnUpdate", nil) return end
                local x, y = GetCursorPosition()
                local sc = s:GetEffectiveScale()
                local l, b, w, h = s:GetLeft(), s:GetBottom(), s:GetWidth(), s:GetHeight()
                if not l then return end
                fn(math.max(0, math.min(1, (x / sc - l) / w)), math.max(0, math.min(1, (y / sc - b) / h)))
                paintAll(); push()
            end)
        end)
    end
    track(sv, function(x, y) st.s, st.v = x, y end)
    track(hue, function(_, y) st.h = math.min(0.9999, 1 - y) end)
    track(alpha, function(_, y) st.a = y end)

    hex.box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    hex.box:SetScript("OnEditFocusLost", function(self)
        hex.bd:Set("border", 1)
        local h6 = (self:GetText() or ""):gsub("[^%x]", "")
        if #h6 == 3 then h6 = h6:gsub("(%x)", "%1%1") end
        if #h6 == 6 then
            setRGB({ tonumber(h6:sub(1, 2), 16) / 255, tonumber(h6:sub(3, 4), 16) / 255, tonumber(h6:sub(5, 6), 16) / 255 }, true)
        else paintAll() end
    end)
    aIn.box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    aIn.box:SetScript("OnEditFocusLost", function(self)
        aIn.bd:Set("border", 1)
        local n = tonumber((self:GetText() or ""):match("[%d%.]+"))
        if n then st.a = math.max(0, math.min(1, n / 100)); push() end
        paintAll()
    end)

    local function same(a, b)
        for i = 1, 4 do if math.abs((a[i] or 1) - (b[i] or 1)) > 0.004 then return false end end
        return true
    end
    function f:Lists()
        local favs, rec = store("colorFavs"), store("colorRecent")
        for i, s in ipairs(self.favs) do
            local c = favs[i]
            s.rgb = c
            s:SetShown(c ~= nil)
            if c then s.c:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
        end
        addFav:ClearAllPoints()
        local n = math.min(#favs, 10)
        if n < 10 then
            addFav:SetPoint("TOPLEFT", self.favs[n + 1], "TOPLEFT")
            addFav:Show()
        else addFav:Hide() end
        for i, s in ipairs(self.recent) do
            local c = rec[i]
            s.rgb = c
            s:SetShown(c ~= nil)
            if c then s.c:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
        end
    end
    for _, s in ipairs(f.class) do s:SetScript("OnClick", function(self) setRGB(self.rgb, true) end) end
    for _, s in ipairs(f.recent) do s:SetScript("OnClick", function(self) if self.rgb then setRGB(self.rgb) end end) end
    for i, s in ipairs(f.favs) do
        s:SetScript("OnClick", function(self, button)
            if button == "RightButton" then table.remove(store("colorFavs"), i); f:Lists() return end
            if self.rgb then setRGB(self.rgb) end
        end)
    end
    addFav:SetScript("OnClick", function()
        local favs, c = store("colorFavs"), out()
        for _, o in ipairs(favs) do if same(o, c) then return end end
        if #favs < 10 then favs[#favs + 1] = c end
        f:Lists()
    end)
    prev.old:SetScript("OnClick", function() if f.orig then setRGB(f.orig) end end)

    apply:SetScript("OnClick", function()
        f.applied = true
        local rec, c = store("colorRecent"), out()
        for i = #rec, 1, -1 do if same(rec[i], c) then table.remove(rec, i) end end
        table.insert(rec, 1, c)
        while #rec > 10 do table.remove(rec) end
        if f.onChange then f.onChange(c) end
        f:Hide()
    end)
    cancel:SetScript("OnClick", function() f:Hide() end)
    f:SetScript("OnHide", function()
        pending = nil
        if not f.applied and f.orig and f.onChange then f.onChange(f.orig) end
        f.onChange = nil
    end)
    f:SetScript("OnShow", function() f:Lists() end)
    f.prev = prev
    return f
end

local function openColorPicker(rgb, onChange)
    picker = picker or buildPicker()
    if picker:IsShown() then picker:Hide() end
    local c = type(rgb) == "table" and rgb or { 1, 1, 1 }
    picker.orig = { c[1] or 1, c[2] or 1, c[3] or 1, c[4] }
    picker.prev.old.t:SetVertexColor(c[1] or 1, c[2] or 1, c[3] or 1, c[4] or 1)
    picker.applied = false
    picker.onChange = nil
    picker:ClearAllPoints()
    local x, y = GetCursorPosition and GetCursorPosition()
    local sc = UIParent:GetEffectiveScale() or 1
    if x and y and sc > 0 then
        picker:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / sc + 16, y / sc + 40)
    else
        picker:SetPoint("CENTER")
    end
    picker:Show()
    picker.SetRGB(picker.orig)
    picker.onChange = onChange
end

K.OpenColorPicker = openColorPicker

function W.ColorSwatch(parent, onChange, clearable, label)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(label and 150 or 40, 26)
    b.box = CreateFrame("Frame", nil, b)
    b.box:SetSize(40, 22)
    b.box:SetPoint("LEFT", 0, 0)
    Surface(b.box, "frame", 1, "border")
    b.col = b.box:CreateTexture(nil, "ARTWORK")
    b.col:SetTexture(WHITE)
    b.col:SetPoint("TOPLEFT", 3, -3)
    b.col:SetPoint("BOTTOMRIGHT", -3, 3)
    b.none = T(b.box, 9, "dim", "CENTER")
    b.none:SetAllPoints()
    b.none:SetText("AUTO")
    if label then
        b.label = T(b, 13, "text")
        b.label:SetPoint("LEFT", b.box, "RIGHT", 10, 0)
        b.label:SetPoint("RIGHT", 0, 0)
        b.label:SetText(label)
    end
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function b:SetValue(rgb)
        self.value = type(rgb) == "table" and rgb or nil
        if self.value then
            self.col:SetVertexColor(self.value[1], self.value[2], self.value[3], self.value[4] or 1)
            self.col:Show(); self.none:Hide()
        else
            self.col:Hide(); self.none:Show()
        end
    end
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if clearable and onChange then onChange(false) end
            return
        end
        openColorPicker(self.value or self.fallback, function(c) if onChange then onChange(c) end end)
    end)
    b:SetScript("OnEnter", function(self) self.box.bd:Set("accent", 1) end)
    b:SetScript("OnLeave", function(self) self.box.bd:Set("border", 1) end)
    return b
end

local copyBox
local function boxClosed(f, replaced)
    local fn = f.onClose
    f.onClose = nil
    if fn then fn(replaced) end
end
function W.CopyBox(title, text, note, multiline)
    if not copyBox then
        local f = CreateFrame("Frame", "FojjiCoreCopyBox", UIParent)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        Addon.FreeWindow(f)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        Surface(f, "frame", 0.98, "accent", 0.85)
        Sheen(f, 60, 0.12)
        Addon.EscapeCloses("FojjiCoreCopyBox")
        f.title = T(f, 16, "white")
        f.title:SetPoint("TOPLEFT", 18, -16)
        f.note = T(f, 12, "dim")
        f.note:SetPoint("TOPLEFT", 18, -40)
        f.note:SetPoint("RIGHT", -18, 0)
        f.note:SetWordWrap(true)
        f.field = CreateFrame("Frame", nil, f)
        Surface(f.field, "field", 1, "border", 1)
        f.scroll = CreateFrame("ScrollFrame", nil, f.field)
        f.scroll:SetPoint("TOPLEFT", 8, -6)
        f.scroll:SetPoint("BOTTOMRIGHT", -8, 6)
        f.eb = CreateFrame("EditBox", nil, f.scroll)
        f.eb:SetAutoFocus(false)
        K.Type(f.eb, K.Style.type.section)
        f.eb:SetTextColor(0.95, 0.96, 0.98)
        f.eb:SetWidth(400)
        f.scroll:SetScrollChild(f.eb)
        -- long text scrolls with the wheel and follows the cursor
        f.scroll:EnableMouseWheel(true)
        f.scroll:SetScript("OnMouseWheel", function(self, delta)
            local range = self:GetVerticalScrollRange() or 0
            self:SetVerticalScroll(math.max(0, math.min(range, (self:GetVerticalScroll() or 0) - delta * 40)))
        end)
        f.eb:SetScript("OnCursorChanged", function(_, _, y, _, h)
            local s, top = f.scroll, f.scroll:GetVerticalScroll() or 0
            local view = s:GetHeight() or 0
            y = -(y or 0)
            if y < top then s:SetVerticalScroll(y)
            elseif y + (h or 0) > top + view then s:SetVerticalScroll(math.min(s:GetVerticalScrollRange() or 0, y + (h or 0) - view)) end
        end)
        f.eb:SetScript("OnEscapePressed", function() f:Hide() end)
        f.eb:SetScript("OnTextChanged", function(self, user)
            if user and not f.onAccept then self:SetText(f.value or ""); self:HighlightText() end
        end)
        f.eb:SetScript("OnEditFocusGained", function(self) if not f.onAccept then self:HighlightText() end end)
        f.eb:SetScript("OnMouseUp", function(self) if not f.onAccept then self:HighlightText() end end)
        f.eb:SetScript("OnKeyUp", function(self, key)
            if f.onAccept then return end
            if (key == "C" or key == "X") and IsControlKeyDown and IsControlKeyDown() then
                f.hint:SetText("Copied!")
                local id = f.openID
                C_Timer.After(0.6, function() if f.openID == id and f:IsShown() then f:Hide() end end)
            end
        end)
        f.hint = T(f, 12, "accent")
        f.hint:SetPoint("BOTTOMLEFT", 18, 20)
        f.close = W.Button(f, "Close", 100, 28)
        f.close:SetPoint("BOTTOMRIGHT", -16, 14)
        f.close:SetScript("OnClick", function() f:Hide() end)
        f.ok = W.Button(f, "Import", 100, 28, "primary")
        f.ok:SetPoint("RIGHT", f.close, "LEFT", -8, 0)
        f.ok:SetScript("OnClick", function()
            local fn = f.onAccept
            if fn and fn(f.eb:GetText() or "") ~= false then f:Hide() end
        end)
        f:HookScript("OnHide", function() f.onAccept = nil boxClosed(f) end)
        copyBox = f
    end
    local f = copyBox
    boxClosed(f, true)
    f.openID = (f.openID or 0) + 1
    f.onAccept = nil
    f.ok:Hide()
    f.close.label:SetText("Close")
    multiline = multiline or (text or ""):find("\n") ~= nil
    f.value = text or ""
    f.title:SetText(title or "Copy")
    f.note:SetText(note or "")
    f:SetSize(multiline and 620 or 480, multiline and 460 or 150 + (note and 16 or 0))
    f.field:Show()
    f.field:ClearAllPoints()
    if note then f.field:SetPoint("TOPLEFT", f.note, "BOTTOMLEFT", 0, -8) else f.field:SetPoint("TOPLEFT", 18, -46) end
    f.field:SetPoint("RIGHT", -18, 0)
    f.field:SetPoint("BOTTOM", 0, 56)
    f.eb:SetMultiLine(multiline)
    f.eb:SetMaxLetters(0)
    f.eb:SetScript("OnEnterPressed", nil)
    f.eb:SetWidth(multiline and 570 or 428)
    f.eb:SetHeight(multiline and 20 or 30)
    f.scroll:SetVerticalScroll(0)
    f.eb:SetTextInsets(4, 4, 0, 0)
    f.eb:SetText(f.value)
    if f.eb.SetCursorPosition then f.eb:SetCursorPosition(0) end
    f.hint:SetText("Press Ctrl+C to copy")
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    f:Show()
    f:Raise()
    f.eb:SetFocus()
    f.eb:HighlightText()
    repaint()
end

-- the same box, empty and typed into: onAccept(text) runs on the button; return false to keep it open
function W.PasteBox(title, note, button, onAccept)
    W.CopyBox(title, "", note, true)
    local f = copyBox
    f.onAccept = onAccept
    f.ok.label:SetText(button or "Import")
    f.ok:Show()
    f.close.label:SetText("Cancel")
    f.hint:SetText("Press Ctrl+V to paste")
    f.eb:SetText("")
    f.eb:SetFocus()
end

-- one line to type a name into: onAccept(text) runs on the button or Enter; return false to keep it open
function W.NameBox(title, value, button, onAccept)
    W.CopyBox(title, value or "", nil, false)
    local f = copyBox
    f.onAccept = onAccept
    f.ok.label:SetText(button or "OK")
    f.ok:Show()
    f.close.label:SetText("Cancel")
    f.hint:SetText("")
    f.eb:SetMaxLetters(40)
    f.eb:SetScript("OnEnterPressed", function(self)
        local fn = f.onAccept
        if fn and fn(self:GetText() or "") ~= false then f:Hide() end
    end)
    f.eb:SetFocus()
    f.eb:HighlightText()
end

-- a yes or no question: onYes runs on the button
function W.AskBox(title, text, button, onYes, onNo)
    W.CopyBox(title, "", text, false)
    local f = copyBox
    f.field:Hide()
    -- tall enough for the whole message
    f:SetHeight(math.max(124, math.ceil(96 + (f.note:GetStringHeight() or 14))))
    f.onClose = onNo
    f.onAccept = function()
        f.onClose = nil
        if onYes then onYes() end
    end
    f.ok.label:SetText(button or "Yes")
    f.ok:Show()
    f.close.label:SetText("Cancel")
    f.hint:SetText("")
end

-- what's new in a version: one row per change, sized to fit them all
do
    local NEWS = { width = 480, pad = 20, indent = 18, top = 84, gap = 11 }
    -- one turn of a logo ring, played each time Play is called; nil where the client has no rotation
function K.SpinOnce(tex)
    if not (tex and tex.CreateAnimationGroup) then return nil end
    local group = tex:CreateAnimationGroup()
    local turn = group:CreateAnimation("Rotation")
    if not (turn and turn.SetDegrees) then return nil end
    turn:SetDegrees(-360)
    turn:SetDuration(0.9)
    if turn.SetSmoothing then turn:SetSmoothing("OUT") end
    group.turn = turn
    return group
end

local newsBox

    local function build()
        local f = CreateFrame("Frame", "FojjiCoreNewsBox", UIParent)
        f:Hide()
        f:SetSize(NEWS.width, NEWS.top)
        f:SetFrameStrata("DIALOG")
        Addon.FreeWindow(f)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            K.SnapWindow(self)
        end)
        roundLayout(f)
        f:HookScript("OnShow", K.SnapWindow)
        Surface(f, "frame", 0.98, "accent", 0.7)
        Sheen(f, 84, 0.16)
        Addon.EscapeCloses("FojjiCoreNewsBox")

        local logo = f:CreateTexture(nil, "ARTWORK")
        logo:SetSize(40, 40)
        logo:SetPoint("TOPLEFT", NEWS.pad, -15)
        logo:SetTexture(UI_TEX .. "logo-mid-base")
        local arc = f:CreateTexture(nil, "ARTWORK", nil, 1)
        arc:SetAllPoints(logo)
        arc:SetTexture(UI_TEX .. "logo-mid-arc")
        paint(function() arc:SetVertexColor(C("accent")) end)
        -- the ring turns once as the box opens
        if arc.CreateAnimationGroup then
            local spin = arc:CreateAnimationGroup()
            local turn = spin:CreateAnimation("Rotation")
            if turn.SetDegrees then
                turn:SetDegrees(-360)
                turn:SetDuration(0.9)
                if turn.SetSmoothing then turn:SetSmoothing("OUT") end
                f.spin = spin
            end
        end

        local brand = T(f, 10, "accent", nil, true)
        brand:SetPoint("LEFT", logo, "RIGHT", 13, 10)
        brand:SetHeight(16)
        f.brand = brand
        f.title = T(f, 18, "white", nil, true)
        f.title:SetHeight(24)
        f.title:SetPoint("LEFT", logo, "RIGHT", 13, -7)

        local pill = CreateFrame("Frame", nil, f)
        roundLayout(pill)
        pill:SetHeight(20)
        pill:SetPoint("LEFT", f.title, "RIGHT", 10, 0)
        Surface(pill, "accent", 0.14, "accent", 0.6)
        pill.text = T(pill, 11, "accent", "CENTER", true)
        pill.text:SetPoint("CENTER")
        pill.text:SetHeight(20)
        f.pill = pill

        local line = hairline(f)
        line:SetPoint("TOPLEFT", NEWS.pad, -70)
        line:SetPoint("TOPRIGHT", -NEWS.pad, -70)
        local glow = K.Rule(f, 0.8)
        glow:SetPoint("TOPLEFT", line, "TOPLEFT")
        glow:SetWidth(K.RULE_W)

        f.rows = {}
        f.close = W.Button(f, "Close", 104, 28, "primary")
        f.close.label:SetHeight(24)
        f.close:SetPoint("BOTTOMRIGHT", -NEWS.pad, 16)
        f.close:SetScript("OnClick", function() f:Hide() end)
        return f
    end

    local function row(f, i)
        local r = f.rows[i]
        if r then return r end
        r = {}
        r.text = T(f, 13, "text")
        r.text:SetJustifyV("TOP")
        r.text:SetWordWrap(true)
        if r.text.SetNonSpaceWrap then r.text:SetNonSpaceWrap(true) end
        r.text:SetSpacing(3)
        r.mark = solid(f:CreateTexture(nil, "ARTWORK"), "accent", 1)
        r.mark:SetSize(5, 5)
        if r.mark.SetRotation then r.mark:SetRotation(math.pi / 4) end
        local _, size = r.text:GetFont()
        r.mark:SetPoint("CENTER", r.text, "TOPLEFT", -NEWS.indent + 5, -(tonumber(size) or 12) / 2)
        f.rows[i] = r
        return r
    end

    -- the feature a line is about (the words before its first colon) stands out from the rest
    local function markUp(line)
        line = Addon.Tr(tostring(line))
        local head, rest = line:match("^([^:|]+):%s+(.+)$")
        if not head or #head > 40 then return line end
        return ("|cff%s%s:|r %s"):format(hexOf(C("white")), head, rest)
    end

    -- At login the first measurements can precede the final font scale. Give each
    -- label room for rounding and measure wrapped notes again at the visible scale.
    local function layout(f)
        f.brand:SetText("FOJJICORE")
        f.title:SetText(f.number and "What's new" or f.caption)
        f.close.label:SetText("Close")
        f.pill:SetShown(f.number ~= nil)
        if f.number then
            f.pill.text:SetText(f.number)
            f.pill:SetWidth(math.ceil(f.pill.text:GetStringWidth() or 0) + 18)
        end
        local textW = NEWS.width - NEWS.pad * 2 - NEWS.indent
        local y, count = NEWS.top, 0
        for _, line in ipairs(f.lines) do
            count = count + 1
            local r = row(f, count)
            r.text:ClearAllPoints()
            r.text:SetPoint("TOPLEFT", f, "TOPLEFT", NEWS.pad + NEWS.indent, -y)
            r.text:SetSize(textW, 0)
            r.text:SetText(markUp(line))
            r.text:Show()
            r.mark:Show()
            local h = math.max(12, math.ceil(r.text:GetStringHeight() or 0))
            r.text:SetHeight(h + 4)
            y = y + h + NEWS.gap
        end
        for i = count + 1, #f.rows do f.rows[i].text:Hide() f.rows[i].mark:Hide() end
        f:SetHeight(y + 8 + 28 + 16)
        K.SnapWindow(f)
    end

    local function settleNews()
        if newsBox:IsShown() then layout(newsBox) end
    end

    function W.NewsBox(version, lines)
        if not newsBox then
            newsBox = build()
            K.resnapHooks[#K.resnapHooks + 1] = settleNews
        end
        local f = newsBox
        f.caption = tostring(version or "")
        f.number = f.caption:match("%d[%d%.]*$")
        f.lines = lines or {}
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        layout(f)
        f:Show()
        f:Raise()
        C_Timer.After(0, settleNews)
        if f.spin then f.spin:Stop() f.spin:Play() end
    end
end

-- Sub-tabs: labels over a hairline, with one accent bar that slides to the picked tab.
-- A strip too narrow for every label first tightens its padding, then moves the rest into a menu.
local TABS = { h = K.Style.height.tab, pad = K.Style.gap.inset, minPad = 6, more = 28, time = 0.12 }
function W.SubTabs(page, items, onSelect, top)
    top = top or -54
    local st = { views = {}, tabs = {}, current = items[1] and items[1][1] }
    local nat = native()
    local order = {}
    local strip = CreateFrame("Frame", nil, page)
    strip:SetPoint("TOPLEFT", 0, top)
    strip:SetPoint("TOPRIGHT", -18, top)
    strip:SetHeight(TABS.h)
    local line = solid(strip:CreateTexture(nil, "BACKGROUND"), "borderDim", 1)
    line:SetHeight(1); line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT")
    K.PixelLine(line)
    if nat then Addon.Skin.Rule(line) end
    st.strip = strip

    local bar = solid(strip:CreateTexture(nil, "ARTWORK"), "accent", 1)
    bar:SetPoint("BOTTOMLEFT")
    bar:SetSize(1, 2)
    bar:Hide()

    local pos = {}
    local function place(x, w)
        pos.x, pos.w = x, w
        local px = onePixel(strip)
        bar:ClearAllPoints()
        bar:SetPoint("BOTTOMLEFT", strip, "BOTTOMLEFT", math.floor(x / px + 0.5) * px, 0)
        bar:SetSize(math.max(px, math.floor(w / px + 0.5) * px), px * 2)
    end
    local function stop()
        pos.moving = nil
        strip:SetScript("OnUpdate", nil)
    end
    local function step(_, dt)
        pos.t = pos.t + (dt or 0)
        local p = pos.t / TABS.time
        if p >= 1 then
            stop()
            place(pos.dx, pos.dw)
            return
        end
        p = 1 - (1 - p) ^ 3
        place(pos.fx + (pos.dx - pos.fx) * p, pos.fw + (pos.dw - pos.fw) * p)
    end
    -- runs only while the bar is travelling
    local function moveBar(animate)
        local b = st.tabs[st.current]
        if not (b and b.x and b:IsShown()) then
            stop()
            pos.x = nil
            bar:Hide()
            return
        end
        local x, w = b.x + st.pad, b.tw
        bar:Show()
        if animate and pos.x and strip:IsVisible() then
            local tx, tw = pos.x, pos.w
            if pos.moving then tx, tw = pos.dx, pos.dw end
            if tx == x and tw == w then return end
            pos.fx, pos.fw, pos.dx, pos.dw, pos.t, pos.moving = pos.x, pos.w, x, w, 0, true
            strip:SetScript("OnUpdate", step)
        else
            stop()
            place(x, w)
        end
    end

    local more = CreateFrame("Button", nil, strip)
    more.fcTab = true
    more:SetSize(TABS.more, TABS.h)
    more.icon = Glyph(more, "icon-chevron-down", 14, "dim")
    more.icon:SetPoint("CENTER", 0, 2)
    more:Hide()
    more:SetScript("OnEnter", function(self) self.icon:SetColorName("white") end)
    more:SetScript("OnLeave", function(self) self.icon:SetColorName("dim") end)
    more:SetScript("OnHide", function(self) self.icon:SetColorName("dim") end)
    more:SetScript("OnClick", function(self)
        local entries = {}
        for _, b in ipairs(order) do
            if not b:IsShown() and not b.soon then
                local key = b.key
                entries[#entries + 1] = { text = b.t:GetText() or "", onClick = function() st:Select(key) end }
            end
        end
        if #entries == 0 then return end
        if Addon.OptionsMenu and Addon.OptionsMenu.Open then openMenu(self, entries, 200) else entries[1].onClick() end
    end)

    local function arrange()
        local n = #order
        if n == 0 then return end
        local room = strip:GetWidth() or 0
        local known = room > 1
        local endControl = strip.endControl
        if endControl then
            if endControl:IsShown() then room = room - endControl:GetWidth() - 12 end
        else
            for _, child in ipairs({ strip:GetChildren() }) do
                if not child.fcTab and child:IsShown() then room = math.min(room, strip:GetWidth() - child:GetWidth() - 12) end
            end
        end
        local textW, cur = 0, 1
        for i, b in ipairs(order) do
            local w = b.t.GetUnboundedStringWidth and b.t:GetUnboundedStringWidth() or b.t:GetStringWidth()
            b.tw = math.ceil(tonumber(w) or 0) + 1
            textW = textW + b.tw
            if b.key == st.current then cur = i end
        end
        local pad = TABS.pad
        if known and textW + n * pad * 2 > room then
            pad = math.max(TABS.minPad, math.min(TABS.pad, math.floor((room - textW) / (n * 2))))
        end
        local first, last = 1, n
        local over = known and textW + n * pad * 2 > room
        if over then
            room = room - TABS.more
            local function width(i) return order[i].tw + pad * 2 end
            first = math.max(1, math.min(st.first or 1, cur))
            local used = 0
            for i = first, cur do used = used + width(i) end
            -- the picked tab is always among those shown
            while first < cur and used > room do
                used = used - width(first)
                first = first + 1
            end
            last = cur
            while last < n and used + width(last + 1) <= room do last = last + 1; used = used + width(last) end
            while first > 1 and used + width(first - 1) <= room do first = first - 1; used = used + width(first) end
        end
        st.first, st.pad = first, pad
        local x = -pad
        for i, b in ipairs(order) do
            local show = i >= first and i <= last
            b:SetShown(show)
            if show then
                b.x = x
                b:SetWidth(b.tw + pad * 2)
                b:ClearAllPoints()
                b:SetPoint("LEFT", strip, "LEFT", x, 0)
                b.t:ClearAllPoints()
                b.t:SetPoint("LEFT", pad, 2)
                x = x + b.tw + pad * 2
            else
                b.x = nil
            end
        end
        more:SetShown(over)
        if over then
            more:ClearAllPoints()
            more:SetPoint("LEFT", strip, "LEFT", x, 0)
        end
    end

    function st:Select(key)
        if not self.views[key] then return end
        if self.tabs[key] and self.tabs[key].soon then
            if self.current and self.tabs[self.current] and not self.tabs[self.current].soon and self.views[self.current]:IsShown() then return end
            key = nil
            for _, b in ipairs(order) do if not b.soon then key = b.key break end end
            if not key then return end
        end
        self.current = key
        if page:IsVisible() then K.Ready(self.views[key]) end
        for k, v in pairs(self.views) do v:SetShown(k == key) end
        arrange()
        for _, b in pairs(self.tabs) do b:Paint() end
        moveBar(true)
        if onSelect then onSelect(key) end
    end
    for _, it in ipairs(items) do
        local key = it[1]
        local b = CreateFrame("Button", nil, strip)
        b.fcTab, b.key = true, key
        b:SetHeight(TABS.h)
        b.t = T(b, 13, "dim")
        b.t:SetPoint("LEFT", TABS.pad, 2)
        b.t:SetText(it[2])
        function b:Paint()
            if self.soon then
                local r, g, bl = C("dim")
                self.t:SetTextColor(r, g, bl, 0.45)
                return
            end
            self.t:SetTextColor(C((st.current == key or self.hover) and "white" or "dim"))
        end
        if it.soon then
            b.soon = true
            b:EnableMouse(false)
        else
            b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
            b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
            b:SetScript("OnHide", function(self) self.hover = false end)
            b:SetScript("OnClick", function() st:Select(key) end)
        end
        order[#order + 1] = b
        st.tabs[key] = b
        local v = CreateFrame("Frame", nil, page)
        v:SetPoint("TOPLEFT", 0, top + 4)
        v:SetPoint("BOTTOMRIGHT", 0, 0)
        v:Hide()
        st.views[key] = v
        if Addon.Search and not it.soon then Addon.Search.Gate(v, it[2], function() st:Select(key) end) end
    end
    if st.current and st.tabs[st.current] and st.tabs[st.current].soon then
        st.current = nil
        for _, b in ipairs(order) do if not b.soon then st.current = b.key break end end
    end
    local function refresh() arrange() moveBar(false) end
    function strip:SetEndControl(button)
        self.endControl = button
        button:HookScript("OnShow", refresh)
        button:HookScript("OnHide", refresh)
        button:HookScript("OnSizeChanged", refresh)
        refresh()
    end
    strip:HookScript("OnShow", refresh)
    strip:HookScript("OnSizeChanged", refresh)
    -- label widths change with the font and the window's scale
    K.resnapHooks[#K.resnapHooks + 1] = refresh
    paint(function() for _, b in pairs(st.tabs) do b:Paint() end end)
    refresh()
    return st
end

local function plainScroll(parent)
    local s = CreateFrame("ScrollFrame", nil, parent)
    s:EnableMouseWheel(true)
    local bar = CreateFrame("Slider", nil, s)
    bar:SetPoint("TOPLEFT", s, "TOPRIGHT", 10, 0)
    bar:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 10, 0)
    bar:SetWidth(7)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    local track = solid(bar:CreateTexture(nil, "BACKGROUND"), "borderDim", 1)
    track:SetAllPoints()
    local thumb = solid(bar:CreateTexture(nil, "ARTWORK"), "accent", 0.65)
    thumb:SetSize(7, 36)
    bar:SetThumbTexture(thumb)
    bar:Hide()
    bar:SetScript("OnValueChanged", function(_, v) s:SetVerticalScroll(v) end)
    s:SetScript("OnScrollRangeChanged", function(_, _, range)
        range = range or 0
        bar:SetMinMaxValues(0, range)
        bar:SetShown(range > 0)
        if s:GetVerticalScroll() > range then s:SetVerticalScroll(range) end
    end)
    s:SetScript("OnVerticalScroll", function(_, v) if bar:GetValue() ~= v then bar:SetValue(v) end end)
    s:SetScript("OnMouseWheel", function(self, d)
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 40)))
    end)
    s.bar = bar
    return s
end
K.ScrollFrame = function(parent) return plainScroll(parent) end
function W.Grid(page, top, UI, opts)
    local scroll = (UI and UI.Scroll or plainScroll)(page)
    scroll:SetPoint("TOPLEFT", 0, top or -54)
    scroll:SetPoint("BOTTOMRIGHT", -18, 0)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(600, 10)
    scroll:SetScrollChild(body)
    local g = { items = {}, refresh = {}, scroll = scroll, body = body, cols = opts and opts.cols, fold = opts and opts.fold }
    local nat = native()
    -- the Classic look uses the game's settings layout: rows straight on the stone, a little tighter
    local ROW_H, GAP = nat and 30 or 38, nat and 2 or 4

    -- fold = a table that remembers which sections are open; sections start closed
    local function foldSection(title, sub)
        local f = CreateFrame("Button", nil, body)
        f:SetHeight(40)
        f.bg = solid(f:CreateTexture(nil, "BACKGROUND"), "panel", 0.97)
        f.bg:SetAllPoints()
        f.edge = solid(f:CreateTexture(nil, "ARTWORK"), "accent", 1)
        f.edge:SetPoint("TOPLEFT")
        f.edge:SetPoint("BOTTOMLEFT")
        f.edge:SetWidth(2)
        f.hl = f:CreateTexture(nil, "BACKGROUND", nil, 1)
        f.hl:SetTexture(WHITE)
        f.hl:SetAllPoints()
        f.hl:SetVertexColor(1, 1, 1, 0)
        f.arrow = Glyph(f, "icon-chevron-right", 14, "dim")
        f.arrow:SetPoint("LEFT", 14, 0)
        f.t = T(f, 13, "white")
        f.t:SetPoint("LEFT", f.arrow, "RIGHT", 10, 0)
        f.t:SetText(title or "")
        f.sub = T(f, 11, "dim")
        f.sub:SetPoint("LEFT", f.t, "RIGHT", 12, 0)
        f.sub:SetText(sub or "")
        f.count = T(f, 11, "dim", "RIGHT")
        f.count:SetPoint("RIGHT", -16, 0)
        f.gets = {}
        if nat then
            f.bg:Hide()
            f.edge:Hide()
            f.edge.SetAlpha = function() end
            setFont(f.t, 16)
            f.t:SetColorName("title")
            Addon.Skin.RowHighlight(f.hl)
            local div = Addon.Skin.Divider(f)
            div:SetPoint("BOTTOMLEFT", 8, 2)
            div:SetPoint("BOTTOMRIGHT", -8, 2)
        end
        local it = { kind = "section", f = f, fold = true, key = title }
        it.open = g.fold[title] == true
        local function paint()
            f.arrow:SetTexture(UI_TEX .. (it.open and "icon-chevron-down" or "icon-chevron-right"))
            f.edge:SetAlpha(it.open and 1 or 0)
            local on = 0
            for _, get in ipairs(f.gets) do if select(2, pcall(get)) then on = on + 1 end end
            f.count:SetText(#f.gets > 0 and (on > 0 and ("|cffffffff" .. on .. "|r on") or "all off") or "")
        end
        f.paint = paint
        f:SetScript("OnClick", function()
            it.open = not it.open
            g.fold[title] = it.open or nil
            paint()
            g:Layout()
        end)
        f:SetScript("OnEnter", function() f.hl:SetVertexColor(1, 1, 1, nat and Addon.Skin.ROW_HL_ALPHA or 0.03) end)
        f:SetScript("OnLeave", function() f.hl:SetVertexColor(1, 1, 1, 0) end)
        g.items[#g.items + 1] = it
        g.current = f
        g.refresh[#g.refresh + 1] = paint
        seen(f, title, sub, "section", g)
        return f
    end

    -- remembers which headings were closed; keyed by the page's first heading so pages don't clash
    local function closedStore()
        FojjiCoreDB = FojjiCoreDB or {}
        if type(FojjiCoreDB.closedSections) ~= "table" then FojjiCoreDB.closedSections = {} end
        return FojjiCoreDB.closedSections
    end
    function g:Section(title, sub)
        if self.fold then return foldSection(title, sub) end
        local f = CreateFrame("Button", nil, body)
        f:SetHeight(30)
        f.t = T(f, 13, "accent")
        f.t:SetPoint("BOTTOMLEFT", 0, 9)
        f.t:SetText(title or "")
        -- click a heading to fold away what's under it
        self.page = self.page or tostring(title or "")
        local key = self.page .. "\1" .. tostring(title or "")
        local it = { kind = "section", f = f, plain = true, open = not closedStore()[key] }
        f.arrow = Glyph(f, "icon-chevron-down", 12, "dim")
        f.arrow:SetPoint("LEFT", f.t, "RIGHT", 6, 0)
        f.hl = f:CreateTexture(nil, "BACKGROUND")
        f.hl:SetTexture(WHITE)
        f.hl:SetPoint("TOPLEFT", 0, -4)
        f.hl:SetPoint("BOTTOMRIGHT", 0, 3)
        f.hl:SetVertexColor(1, 1, 1, 0)
        local function paintArrow()
            f.arrow:SetTexture(UI_TEX .. (it.open and "icon-chevron-down" or "icon-chevron-right"))
        end
        paintArrow()
        f:SetScript("OnClick", function()
            it.open = not it.open
            closedStore()[key] = (not it.open) or nil
            paintArrow()
            g:Layout()
        end)
        f:SetScript("OnEnter", function()
            f.hl:SetVertexColor(1, 1, 1, nat and Addon.Skin.ROW_HL_ALPHA or 0.025)
            f.arrow:SetVertexColor(C("white"))
        end)
        f:SetScript("OnLeave", function()
            f.hl:SetVertexColor(1, 1, 1, 0)
            f.arrow:SetVertexColor(C("dim"))
        end)
        f.paint = paintArrow
        it.closedKey = key
        f.rule = hairline(f)
        f.rule:SetPoint("BOTTOMLEFT", 0, 3)
        f.rule:SetPoint("BOTTOMRIGHT", 0, 3)
        if nat then
            -- a gold heading with a divider under it, like the game's own settings
            setFont(f.t, 16)
            f.t:SetColorName("title")
            f.rule:Hide()
            local div = Addon.Skin.Divider(f)
            div:SetPoint("BOTTOMLEFT", 0, 2)
            div:SetPoint("BOTTOMRIGHT", 0, 2)
        end
        self.items[#self.items + 1] = it
        seen(f, title, nil, "section", g)
        return f
    end
    local function row(label, tip)
        local r = CreateFrame("Frame", nil, body)
        r:SetHeight(ROW_H)
        r.bg = solid(r:CreateTexture(nil, "BACKGROUND"), "panel", 0.97)
        r.bg:SetAllPoints()
        r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.hl:SetTexture(WHITE)
        r.hl:SetAllPoints()
        r.hl:SetVertexColor(1, 1, 1, 0)
        r.label = T(r, 13, "text")
        r.label:SetPoint("LEFT", 16, 0)
        r.label:SetJustifyH("LEFT")
        r.label:SetText(label or "")
        if nat then
            r.bg:Hide()
            Addon.Skin.RowHighlight(r.hl)
        end
        r:EnableMouse(true)
        local function show(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(Addon.TrText(label), 1, 1, 1)
            GameTooltip:AddLine(Addon.TrText(tip), 0.75, 0.78, 0.82, true)
            GameTooltip:Show()
        end
        r:SetScript("OnEnter", function(self)
            self.hl:SetVertexColor(1, 1, 1, nat and Addon.Skin.ROW_HL_ALPHA or 0.025)
            if tip and GameTooltip then show(self) KeepTip(self, show) end
        end)
        r:SetScript("OnLeave", function(self) self.hl:SetVertexColor(1, 1, 1, 0) DropTip(self) end)
        g.items[#g.items + 1] = { kind = "row", f = r }
        seen(r, label, tip, "row", g)
        return r
    end
    -- open the section a row belongs to (used by search and links)
    function g:OpenAll(open)
        for _, it in ipairs(self.items) do
            if it.fold then it.open = open and true or false self.fold[it.key] = it.open or nil it.f.paint()
            elseif it.plain then it.open = open and true or false closedStore()[it.closedKey] = (not it.open) or nil it.f.paint() end
        end
        self:Layout()
    end
    local function place(r, w, width)
        w:SetParent(r)
        w:ClearAllPoints()
        w:SetPoint("RIGHT", -14, 0)
        if width then w:SetWidth(math.max(width, w.fcNeed or 0)) end
        r.label:SetPoint("RIGHT", w, "LEFT", -12, 0)
        r.control = w
    end
    local function setWidth(r, w)
        r:SetWidth(w)
        if not r.snug then return end
        local room, at = w - 18 - K.TextWidth(r.label:GetText(), 13, r), r.label
        repeat
            local _, to, _, x = at:GetPoint(at == r.label and at:GetNumPoints() or 1)
            room, at = room + (x or 0), to
            if at and at ~= r and at ~= r.control then room = room - at:GetWidth() end
        until not at or at == r
        r.control:SetWidth(math.max(r.snug, math.min(r.wide, room)))
    end
    function g:Slider(label, minV, maxV, step, get, set, fmt, tip, width)
        local r = row(label, tip)
        local holder = CreateFrame("Frame", nil, r)
        holder:SetSize(width or 220, 22)
        local val = T(holder, 12, "white", "RIGHT")
        val:SetPoint("RIGHT", 0, 0)
        val:SetWidth(44)
        local sl = CreateFrame("Slider", nil, holder)
        sl:SetPoint("LEFT", 0, 0)
        sl:SetPoint("RIGHT", val, "LEFT", -10, 0)
        sl:SetHeight(16)
        sl:SetOrientation("HORIZONTAL")
        sl:SetMinMaxValues(minV, maxV)
        sl:SetValueStep(step)
        if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
        local track = solid(sl:CreateTexture(nil, "BACKGROUND"), "borderDim", 1)
        track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(3)
        local thumb = solid(sl:CreateTexture(nil, "ARTWORK"), "accent", 1)
        if native() then
            thumb:SetSize(8, 14)
        else
            thumb:SetTexture(K.CONTROLS .. "thumb.tga")
            thumb:SetSize(13, 13)
        end
        sl:SetThumbTexture(thumb)
        local syncing = false
        local function show(v) val:SetText(fmt and fmt(v) or tostring(v)) end
        sl:SetScript("OnValueChanged", function(_, raw)
            local v = math.floor(raw / step + 0.5) * step
            v = math.floor(v * 1000 + 0.5) / 1000
            show(v)
            if not syncing then set(v) end
        end)
        sl:EnableMouseWheel(true)
        sl:SetScript("OnMouseWheel", function(self, d) self:SetValue(math.max(minV, math.min(maxV, (self:GetValue() or minV) + d * step))) end)
        place(r, holder, width or 220)
        self.refresh[#self.refresh + 1] = function()
            syncing = true
            local v = get() or minV
            sl:SetValue(v)
            show(v)
            syncing = false
        end
        r.slider = sl
        return r
    end
    function g:Color(label, get, set, fallback, tip)
        local r = row(label, tip or "Click to pick a colour. Right-click to go back to the default.")
        local sw
        sw = W.ColorSwatch(r, function(rgb)
            set(rgb or nil)
            sw:SetValue(get())
        end, true)
        sw.fallback = fallback
        place(r, sw, 40)
        self.refresh[#self.refresh + 1] = function() sw:SetValue(get()) end
        return r
    end
    function g:Toggle(label, get, set, tip)
        local r = row(label, tip)
        local sw = W.Switch(r, function(v) set(v) end)
        place(r, sw)
        if nat then
            -- the game puts the box in front of its label
            sw:ClearAllPoints()
            sw:SetPoint("LEFT", 8, 0)
            r.label:ClearAllPoints()
            r.label:SetPoint("LEFT", sw, "RIGHT", 6, 0)
            r.label:SetPoint("RIGHT", -8, 0)
        end
        r:SetScript("OnMouseUp", function() sw:Click() end)
        r.get, r.switch = get, sw
        -- a switch that turns other rows on and off greys them out as it goes
        sw:HookScript("OnClick", function() if g.gated then C_Timer.After(0, function() g:Gates() end) end end)
        self.refresh[#self.refresh + 1] = function() sw:SetValue(get() and true or false) end
        if self.fold and self.current then
            local sec = self.current
            sec.gets[#sec.gets + 1] = get
            sw:HookScript("OnClick", function() C_Timer.After(0, sec.paint) end)
        end
        return r
    end
    function g:Choice(label, items, get, set, width, tip)
        local r = row(label, tip)
        local function list() return type(items) == "function" and items() or items end
        local d = W.Dropdown(r, width or 200, function(self)
            local entries = {}
            for _, it in ipairs(list()) do
                entries[#entries + 1] = { text = it[2], checked = get() == it[1], onClick = function() set(it[1]) self:SetText(it[2]) end }
            end
            openMenu(self, entries)
        end)
        d:SetHeight(26)
        width = width or 200
        if type(items) == "table" then
            r.snug = 0
            for _, it in ipairs(items) do r.snug = math.max(r.snug, K.TextWidth(it[2], K.Style.type.body, r) + 38) end
            width = math.max(width, r.snug)
            r.wide = width
        end
        place(r, d, width)
        self.refresh[#self.refresh + 1] = function()
            for _, it in ipairs(list()) do if it[1] == get() then d:SetText(it[2]) end end
        end
        return r
    end
    function g:Segment(label, labels, get, set, width, tip)
        local r = row(label, tip)
        local sg = W.Segmented(r, labels, function(i) set(i) end)
        local need = 2
        for _, text in ipairs(labels) do need = need + K.TextWidth(text, 13, r) + 6 end
        r.snug, r.wide = need, math.max(width or 240, need)
        place(r, sg, r.wide)
        self.refresh[#self.refresh + 1] = function() sg:SetValue(get()) end
        return r
    end
    function g:Input(label, get, set, width, tip)
        local r = row(label, tip)
        local box = W.Input(r, function(v) set(v) end)
        box:SetHeight(26)
        place(r, box, width or 200)
        self.refresh[#self.refresh + 1] = function() box:SetValue(get() or "") end
        return r, box
    end
    function g:Button(label, text, fn, width, tip, icon)
        local r = row(label, tip)
        local b = W.Button(r, text, width or 160, 26, nil, icon)
        b:SetScript("OnClick", fn)
        place(r, b)
        return r
    end
    function g:Custom(label, widget, width, tip)
        local r = row(label, tip)
        place(r, widget, width)
        return r
    end
    function g:Wide(widget, height)
        widget:SetParent(body)
        widget:SetHeight(height or ROW_H)
        self.items[#self.items + 1] = { kind = "wide", f = widget, h = height or ROW_H }
        return widget
    end
    function g:Column()
        self.items[#self.items + 1] = { kind = "column" }
    end
    function g:Layout()
        local w = scroll:GetWidth() or 600
        body:SetWidth(w)
        local cols = self.cols or (w >= 760 and 2 or 1)
        local colW = cols == 2 and math.floor((w - 8) / 2) or w
        local y = 0
        local run, split = {}, nil
        local open = true
        local function flush()
            if #run == 0 then split = nil return end
            if cols == 1 then
                for _, f in ipairs(run) do
                    f:SetPoint("TOPLEFT", 0, -y)
                    setWidth(f, colW)
                    y = y + ROW_H + GAP
                end
            else
                local left = split or math.ceil(#run / 2)
                for i, f in ipairs(run) do
                    local right = i > left
                    local row = right and (i - left - 1) or (i - 1)
                    f:SetPoint("TOPLEFT", right and (colW + 8) or 0, -(y + row * (ROW_H + GAP)))
                    setWidth(f, colW)
                end
                y = y + math.max(left, #run - left) * (ROW_H + GAP)
            end
            run, split = {}, nil
        end
        for i, it in ipairs(self.items) do
            local f = it.f
            if it.fold or it.plain then open = it.open end
            if f and not (it.fold or it.plain) then
                if not open and f:IsShown() then f:Hide() it.folded = true
                elseif open and it.folded then f:Show() it.folded = nil end
            end
            if it.kind == "column" then
                if open then split = #run end
            elseif f:IsShown() then
                f:ClearAllPoints()
                if it.kind == "section" then
                    flush()
                    if it.fold then
                        if i > 1 then y = y + 6 end
                        f:SetPoint("TOPLEFT", 0, -y)
                        f:SetWidth(w)
                        y = y + 40 + (it.open and 8 or 0)
                    else
                        if i > 1 then y = y + 10 end
                        f:SetPoint("TOPLEFT", 0, -y)
                        f:SetWidth(w)
                        y = y + 30
                    end
                elseif it.kind == "wide" then
                    flush()
                    f:SetPoint("TOPLEFT", 0, -y)
                    f:SetWidth(w)
                    y = y + it.h + GAP
                else
                    run[#run + 1] = f
                end
            end
        end
        flush()
        body:SetHeight(math.max(10, y + 10))
    end
    -- Gate(): the switch just added turns the rest of its section on and off. While it is off,
    -- those rows are greyed out and take no clicks (their tooltip says what they need).
    function g:Gate()
        local it = self.items[#self.items]
        if not (it and it.f and it.f.get) then return end
        it.gate = true
        self.gated = true
    end
    local function blocker(r)
        if r.blocker then return r.blocker end
        local b = CreateFrame("Frame", nil, r)
        b:SetAllPoints()
        b:SetFrameLevel(r:GetFrameLevel() + 20)
        b:EnableMouse(true)
        b:SetScript("OnEnter", function(self)
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(Addon.TrText(r.label and r.label:GetText() or ""), 1, 1, 1)
            GameTooltip:AddLine(Addon.Tr("Turn on \"%s\" first."):format(Addon.Tr(self.needs or "")), 0.75, 0.78, 0.82, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        r.blocker = b
        return b
    end
    function g:Gates()
        if not self.gated then return end
        local master
        for _, it in ipairs(self.items) do
            if it.kind == "section" then
                master = nil
            elseif it.gate then
                master = it.f
            elseif master and it.f and it.kind ~= "column" then
                local ok, on = pcall(master.get)
                on = not ok or on and true or false
                it.f:SetAlpha(on and 1 or 0.4)
                local b = (not on or it.f.blocker) and blocker(it.f)
                if b then
                    b.needs = master.label and master.label:GetText() or ""
                    b:SetShown(not on)
                end
            end
        end
    end
    function g:Refresh()
        for _, fn in ipairs(self.refresh) do pcall(fn) end
        self:Layout()
        self:Gates()
    end
    scroll:HookScript("OnSizeChanged", function() g:Layout() end)
    return g
end

-- Dresses a pop-out window in the current theme: the theme's art faded across the top, soft glows in
-- the theme colours, a lit line under the title bar and edges that catch the accent. Follows theme changes.
function W.Dress(f, head, opts)
    opts = opts or {}
    local TEX = "Interface\\AddOns\\FojjiCore\\textures\\Themes\\"
    local h = opts.height or 170
    local band = CreateFrame("Frame", nil, f)
    band:SetPoint("TOPLEFT", 1, -1)
    band:SetPoint("TOPRIGHT", -1, -1)
    band:SetHeight(h)
    band:SetFrameLevel(f:GetFrameLevel())
    band:EnableMouse(false)
    local lore = band:CreateTexture(nil, "BACKGROUND", nil, 2)
    local glow1 = band:CreateTexture(nil, "BACKGROUND", nil, 3)
    local glow2 = band:CreateTexture(nil, "BACKGROUND", nil, 3)
    for _, g in ipairs({ glow1, glow2 }) do
        g:SetTexture(TEX .. "glow-radial")
        g:SetBlendMode("ADD")
    end
    glow1:SetPoint("CENTER", band, "TOPLEFT", 40, -10)
    glow2:SetPoint("CENTER", band, "TOPRIGHT", -30, 0)
    -- fades the art out into the window body
    local fade = band:CreateTexture(nil, "BACKGROUND", nil, 4)
    fade:SetTexture(WHITE)
    fade:SetPoint("BOTTOMLEFT")
    fade:SetPoint("BOTTOMRIGHT")
    fade:SetHeight(h * 0.9)
    -- the lit line under the title bar, bright at the left and fading out
    local rule = (head or band):CreateTexture(nil, "OVERLAY")
    rule:SetTexture(WHITE)
    Addon.UIKit.PixelLine(rule)
    if head then
        rule:SetPoint("BOTTOMLEFT", head, "BOTTOMLEFT", 0, 0)
        rule:SetPoint("BOTTOMRIGHT", head, "BOTTOM", 120, 0)
    else
        rule:SetPoint("TOPLEFT", band, "TOPLEFT", 0, -38)
        rule:SetWidth(360)
    end
    -- edges: accent at the top, fading down the sides
    local rim = CreateFrame("Frame", nil, f)
    rim:SetAllPoints()
    rim:SetFrameLevel(f:GetFrameLevel() + 40)
    rim:EnableMouse(false)
    local top = rim:CreateTexture(nil, "OVERLAY")
    top:SetTexture(WHITE); Addon.UIKit.PixelLine(top)
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT")
    local left = rim:CreateTexture(nil, "OVERLAY")
    left:SetTexture(WHITE); Addon.UIKit.PixelLine(left, true)
    left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT", rim, "LEFT", 0, 0)
    local right = rim:CreateTexture(nil, "OVERLAY")
    right:SetTexture(WHITE); Addon.UIKit.PixelLine(right, true)
    right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT", rim, "RIGHT", 0, 0)
    local function grad(t, o, r, g, b, a1, a2)
        if t.SetGradient and CreateColor then
            pcall(t.SetGradient, t, o, CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
        else
            t:SetVertexColor(r, g, b, (a1 + a2) / 2)
        end
    end
    local function apply()
        local r, g, b = C("accent")
        local r2, g2, b2 = C("accent2")
        local fr, fg, fb = C("frame")
        local w = math.max(200, band:GetWidth() or 600)
        glow1:SetSize(w * 0.9, h * 2.2)
        glow1:SetVertexColor(r, g, b, 0.05)
        glow2:SetSize(w * 0.6, h * 1.6)
        glow2:SetVertexColor(r2, g2, b2, 0.035)
        grad(fade, "VERTICAL", fr, fg, fb, 0.98, 0)
        grad(rule, "HORIZONTAL", r, g, b, 0.9, 0)
        grad(top, "HORIZONTAL", r, g, b, 0.5, 0.15)
        grad(left, "VERTICAL", r, g, b, 0, 0.3)
        grad(right, "VERTICAL", r, g, b, 0, 0.18)
        local theme = Addon.CurrentTheme and Addon.CurrentTheme()
        if theme and Addon.PlaceThemeLore and opts.art then
            Addon.PlaceThemeLore(lore, band, theme, w, h, 1)
            lore:SetAlpha(0.4)
        else
            lore:Hide()
        end
    end
    band:SetScript("OnSizeChanged", apply)
    paint(apply)
    if Addon.Native then band:Hide() rim:Hide() end
    f.dress = { band = band, rim = rim, apply = apply }
    return f.dress
end

K.C, K.paint, K.repaint, K.solid, K.setFont, K.T, K.Border, K.Surface, K.Tip, K.Icon = C, paint, repaint, solid, setFont, T, Border, Surface, Tip, Icon
K.Caption, K.openMenu, K.Glyph, K.Sheen = Caption, openMenu, Glyph, Sheen
K.KeepTip, K.DropTip = KeepTip, DropTip

-- How wide a text is at a font size, measured on a font string nothing constrains and remembered.
-- For sizing columns and buttons from what they must hold. Sizes are exact (no UI scaling).
local rulers, rulerFont, rulerBox = { {}, {} }, nil, nil
local function rulerFrame()
    if not rulerBox then
        rulerBox = CreateFrame("Frame", nil, UIParent)
        rulerBox:Hide()
    end
    if Addon.WindowScale then rulerBox:SetScale(Addon.WindowScale()) end
    return rulerBox
end
local function resetRulers()
    rulerFont = K.FONT
    if not rulerBox then return end
    rulerFrame()
    for _, group in ipairs(rulers) do
        for _, r in pairs(group) do setFont(r.fs, r.size) r.cache, r.n = {}, 0 end
    end
end
K.resnapHooks[#K.resnapHooks + 1] = resetRulers
local function bare(s) return (tostring(s or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "xx")) end
function K.TextWidth(text, size, owner)
    if not text or text == "" then return 0 end
    size = size or 12
    -- a different font (the Appearance page can change it) means measuring again
    if rulerFont ~= K.FONT then resetRulers() end
    if not rulerBox then rulerFrame() end
    if owner and not owner.GetEffectiveScale and owner.GetParent then owner = owner:GetParent() end
    local scale = owner and owner.GetEffectiveScale and owner:GetEffectiveScale() / rulerBox:GetEffectiveScale() or 1
    if scale <= 0 or math.abs(scale - 1) < 0.00001 then scale = 1 end
    local group = rulers[scale == 1 and 1 or 2]
    local r = group[size]
    if not r then
        local holder = CreateFrame("Frame", nil, rulerBox)
        if scale ~= 1 then holder:SetScale(scale) end
        local fs = holder:CreateFontString(nil, "OVERLAY")
        fs.exact = true
        setFont(fs, size)
        fs:SetWordWrap(false)
        r = { fs = fs, holder = holder, scale = scale, cache = {}, n = 0, size = size }
        r.fs:Hide()
        group[size] = r
    elseif math.abs(scale - r.scale) > 0.00001 then
        r.scale = scale
        r.holder:SetScale(scale)
        setFont(r.fs, size)
        r.cache, r.n = {}, 0
    end
    local w = r.cache[text]
    if w then return w end
    r.fs:SetText(Addon.TrText and Addon.TrText(text) or text)
    w = (r.fs.GetUnboundedStringWidth and r.fs:GetUnboundedStringWidth()) or r.fs:GetStringWidth()
    -- not measurable yet (the font hasn't loaded): a wide guess, not remembered
    if type(w) ~= "number" or w < 1 then return math.ceil(#bare(text) * size * 0.62) + 2 end
    w = math.ceil(w) + 2
    if r.n > 3000 then r.cache, r.n = {}, 0 end
    r.cache[text], r.n = w, r.n + 1
    return w
end
-- the width of a font string's own text at its own size
function K.OwnWidth(fs)
    local width = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()
    if type(width) == "number" and width > 0 then return math.ceil(width) + 2 end
    local size = fontSizes[fs]
    if size then size = fontSize(fs, size) end
    if not size then size = select(2, fs:GetFont()) end
    return K.TextWidth(fs:GetText(), tonumber(size) or 12, fs)
end
-- the first of these texts that fits in the room there is ("" when none does)
function K.PickFit(room, size, ...)
    for i = 1, select("#", ...) do
        local t = select(i, ...)
        if t and K.TextWidth(t, size) <= room then return t end
    end
    return ""
end
K.CancelTip = function() tipWatch.owner = nil tipWatch:Hide() end
for name, fn in pairs(W) do K[name] = fn end

-- Windows can be dragged partly off screen; a strip always stays on screen to grab it back.
-- Every window registered here goes back to the middle of the screen with /fc position reset.
local windows, KEEP_W, KEEP_H = {}, 60, 40
local function fitInsets(f)
    if not f.SetClampRectInsets then return end
    local w, h = f:GetWidth() or 0, f:GetHeight() or 0
    local x, y = math.max(0, w - KEEP_W), math.max(0, h - KEEP_H)
    f:SetClampRectInsets(x, -x, f.nativeRoof or 0, y)
end
local function pendingReset(key)
    local db = FojjiCoreDB
    local gen = db and db.windowReset
    if not gen then return false end
    db.windowResetDone = db.windowResetDone or {}
    return db.windowResetDone[key] ~= gen
end
local function centre(e)
    local f = e.frame
    if InCombatLockdown and InCombatLockdown() and f:IsProtected() then return false end
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    if e.save then pcall(e.save, f)
    elseif f.OnMoved then pcall(f.OnMoved, f)
    else
        local stop, owner = f:GetScript("OnDragStop"), f
        if not stop and f.GetChildren then
            -- windows dragged by their title bar keep the save there
            for _, child in ipairs({ f:GetChildren() }) do
                stop = child.GetScript and child:GetScript("OnDragStop")
                if stop then owner = child break end
            end
        end
        if stop then pcall(stop, owner) end
    end
    local db = FojjiCoreDB
    if db and db.windowReset then
        db.windowResetDone = db.windowResetDone or {}
        db.windowResetDone[e.key] = db.windowReset
    end
    return true
end
-- f: the window. key: a name that stays the same between sessions (the frame's name if it has one).
-- save: how the window stores where it is (default: its OnMoved, then its OnDragStop).
-- opts.keepClamp: the window already keeps itself on screen in its own way.
function Addon.FreeWindow(f, key, save, opts)
    if not f then return f end
    key = key or (f.GetName and f:GetName())
    if not key then return f end
    if windows[key] and windows[key].frame == f then return f end
    local e = { frame = f, key = key, save = save }
    windows[key] = e
    local clamp = not (opts and opts.keepClamp)
    if clamp then
        f:SetClampedToScreen(true)
        fitInsets(f)
    end
    -- hooked a moment later, once the window's own scripts are set (setting a script drops earlier hooks)
    local function hook()
        if clamp then f:HookScript("OnSizeChanged", fitInsets) fitInsets(f) end
        -- a window first built after a reset (or one that puts itself back where it was when shown) is moved then
        f:HookScript("OnShow", function() if pendingReset(key) then centre(e) end end)
        if pendingReset(key) and f:IsShown() then centre(e) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0, hook) else hook() end
    return f
end
function Addon.ResetWindows()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.windowReset = (tonumber(FojjiCoreDB.windowReset) or 0) + 1
    FojjiCoreDB.windowResetDone = {}
    local n = 0
    for _, e in pairs(windows) do
        if centre(e) then n = n + 1 end
    end
    return n
end

-- Chat links: shift-click (or whatever key the game uses to link) an item in any FojjiCore list to put it in chat.
function Addon.InsertLink(link)
    if not link then return false end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then return ChatFrameUtil.InsertLink(link) and true or false end
    if ChatEdit_InsertLink then return ChatEdit_InsertLink(link) and true or false end
    return false
end
function Addon.ItemLink(id)
    id = tonumber(id)
    if not id then return nil end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local link = info and select(2, info(id))
    if not link and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return link
end
function Addon.LinkItemToChat(id)
    local link = Addon.ItemLink(id)
    if link then return Addon.InsertLink(link) end
    -- not cached yet: ask for it and try once more a moment later
    if C_Timer and C_Timer.After then C_Timer.After(0.3, function() Addon.InsertLink(Addon.ItemLink(id)) end) end
    return true
end
function Addon.IsLinkClick(button)
    return (button == nil or button == "LeftButton") and IsModifiedClick and IsModifiedClick("CHATLINK") and true or false
end
-- getID(frame) returns the item to link
function Addon.ShiftLinkItem(frame, getID)
    if not frame or frame.fcShiftLink then return frame end
    frame.fcShiftLink = true
    if frame.EnableMouse then frame:EnableMouse(true) end
    frame:HookScript("OnMouseUp", function(self, button)
        if not Addon.IsLinkClick(button) then return end
        local id = getID(self)
        if id then Addon.LinkItemToChat(id) end
    end)
    return frame
end

-- Minimise for big windows: the window hides and a small title bar takes its
-- top-right corner. The bar brings the window back, or closes it for good.
-- Returns the function a window's minimise button calls.
function Addon.MiniBar(win, title, restore)
    local bar
    local function build()
        bar = CreateFrame("Frame", nil, UIParent)
        bar:SetSize(240, 34)
        bar:SetClampedToScreen(true)
        bar:EnableMouse(true)
        bar:SetMovable(true)
        bar:RegisterForDrag("LeftButton")
        bar:SetScript("OnDragStart", bar.StartMoving)
        bar:SetScript("OnDragStop", bar.StopMovingOrSizing)
        K.Surface(bar, "frame", 0.97, "border", 1)
        bar.title = K.T(bar, 13, "white")
        bar.title:SetPoint("LEFT", 12, 0)
        bar.title:SetPoint("RIGHT", -64, 0)
        bar.title:SetJustifyH("LEFT")
        bar.title:SetWordWrap(false)
        local close = K.WindowControl(bar, "close-cross", 24)
        close:SetPoint("RIGHT", -5, 0)
        close:SetScript("OnClick", function() bar:Hide() end)
        local back = K.WindowControl(bar, "icon-plus", 24)
        back:SetPoint("RIGHT", close, "LEFT", -3, 0)
        back:SetScript("OnClick", function()
            bar:Hide()
            if restore then restore() else win:Show() end
            if win.Raise then win:Raise() end
        end)
        back:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(Addon.TrText("Restore"))
            GameTooltip:Show()
        end)
        back:HookScript("OnLeave", function() GameTooltip:Hide() end)
        bar:Hide()
        -- opened some other way (a command, a button): the bar has no job left
        win:HookScript("OnShow", function() bar:Hide() end)
    end
    return function()
        if not bar then build() end
        local right, top = win:GetRight(), win:GetTop()
        bar:SetScale(win:GetScale())
        bar:SetFrameStrata(win:GetFrameStrata())
        bar.title:SetText(type(title) == "function" and title() or title or "")
        bar:ClearAllPoints()
        if right and top then bar:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", right, top)
        else bar:SetPoint("CENTER") end
        GameTooltip:Hide()
        win:Hide()
        bar:Show()
    end
end
