local _, Addon = ...

local Skin = {}
Addon.Skin = Skin

function Addon.IsNative() return Addon.Native == true end

-- The game's own templates draw the art: a mouse-less copy of the Blizzard widget sits
-- one frame level under ours, so it always matches the client's current look.
-- (two levels above the owner's parent, so the art never ties with the parent's own fills)
local function behind(art, owner)
    local p = owner:GetParent()
    local floor = (p and p.GetFrameLevel and p:GetFrameLevel() or 0) + 2
    if owner:GetFrameLevel() < floor then owner:SetFrameLevel(floor) end
    local want = owner:GetFrameLevel() - 1
    if art:GetFrameLevel() ~= want then art:SetFrameLevel(want) end
end
-- edit boxes grab the keyboard the moment they're made, so they're made hidden first
local stash = CreateFrame("Frame")
stash:Hide()
local function template(kind, owner, name, above)
    local ok, art = pcall(CreateFrame, kind, nil, kind == "EditBox" and stash or owner, name)
    if not (ok and art) then return nil end
    if kind == "EditBox" then
        if art.SetAutoFocus then art:SetAutoFocus(false) end
        if art.ClearFocus then art:ClearFocus() end
        if art.Disable then art:Disable() end
        art:SetParent(owner)
    end
    art:EnableMouse(false)
    if art.EnableKeyboard then art:EnableKeyboard(false) end
    if above then
        art:SetFrameLevel(owner:GetFrameLevel() + 1)
        owner:HookScript("OnShow", function() art:SetFrameLevel(owner:GetFrameLevel() + 1) end)
    else
        behind(art, owner)
        owner:HookScript("OnShow", function() behind(art, owner) end)
    end
    return art
end
local function run(art, script, ...)
    local fn = art:GetScript(script)
    if fn then pcall(fn, art, ...) end
end
Skin.Template = template

local BTN = "Interface\\Buttons\\UI-Panel-Button-"
local BTN_COORD = { 0, 0.09375, 0.53125, 0.625, 0.6875 }

function Skin.Button(b)
    if not Addon.Native or b.nativeArt then return false end
    -- the Classic-era red button art is drawn for buttons this size, so it stays crisp
    if Skin.ClassicButtons ~= false then return Skin.OldButton(b) end
    local art = template("Button", b, "SharedButtonTemplate") or template("Button", b, "UIPanelButtonTemplate")
    if not art then return Skin.OldButton(b) end
    art:SetAllPoints()
    art:SetText("")
    if art.Text then art.Text:SetText("") end
    -- smooth scaling: the game's button art is drawn larger than our buttons, and pixel snapping
    -- on a shrunk slice gives the rim uneven, jagged edges
    for _, r in ipairs({ art:GetRegions() }) do
        if r.SetSnapToPixelGrid then r:SetSnapToPixelGrid(false) end
        if r.SetTexelSnappingBias then r:SetTexelSnappingBias(0) end
    end
    b.nativeArt = { art }
    b.nativeWidget = art
    -- small icon buttons (chevrons, pins) look wrong as big red buttons: they get a soft glow instead
    local glow = b:CreateTexture(nil, "HIGHLIGHT")
    glow:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    glow:SetBlendMode("ADD")
    glow:SetPoint("CENTER")
    glow:SetSize(30, 30)
    glow:Hide()
    local hot, down, lit
    function b:NativeState(pushed, over)
        behind(art, self)
        local small = self:GetWidth() <= 30 and self:GetHeight() <= 30
        art:SetShown(not small)
        glow:SetShown(small)
        if small then return end
        local en = self:IsEnabled() and true or false
        if art:IsEnabled() ~= en then art:SetEnabled(en) end
        local want = en and pushed and true or false
        if want ~= down then
            down = want
            art:SetButtonState(want and "PUSHED" or "NORMAL")
            run(art, want and "OnMouseDown" or "OnMouseUp", "LeftButton")
        end
        if over == nil then over = self:IsVisible() and self:IsMouseOver() end
        over = en and over and true or false
        if over ~= hot then
            hot = over
            run(art, over and "OnEnter" or "OnLeave")
        end
        -- in a row of options the unpicked ones sit back a little, so the picked one stands out
        art:SetAlpha(self.active == false and not over and 0.62 or 1)
        local light = over and true or false
        if light ~= lit then
            lit = light
            if light then art:LockHighlight() else art:UnlockHighlight() end
        end
    end
    b:HookScript("OnMouseDown", function(self) if self:IsEnabled() then self:NativeState(true) end end)
    b:HookScript("OnMouseUp", function(self) self:NativeState(false) end)
    b:HookScript("OnEnter", function(self) self:NativeState(false, true) end)
    b:HookScript("OnLeave", function(self) self:NativeState(false, false) end)
    b:HookScript("OnHide", function(self) self:NativeState(false, false) end)
    b:HookScript("OnEnable", function(self) self:NativeState(false) end)
    b:HookScript("OnDisable", function(self) self:NativeState(false) end)
    b:HookScript("OnSizeChanged", function(self) self:NativeState(false) end)
    b:NativeState(false)
    return true
end

function Skin.OldButton(b)
    if not Addon.Native or b.nativeArt then return false end
    local art = {}
    local function slice(l, r)
        local t = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        t:SetTexCoord(l, r, 0, BTN_COORD[5])
        art[#art + 1] = t
        return t
    end
    art.left = slice(BTN_COORD[1], BTN_COORD[2])
    art.left:SetPoint("TOPLEFT")
    art.left:SetPoint("BOTTOMLEFT")
    art.left:SetWidth(12)
    art.right = slice(BTN_COORD[3], BTN_COORD[4])
    art.right:SetPoint("TOPRIGHT")
    art.right:SetPoint("BOTTOMRIGHT")
    art.right:SetWidth(12)
    art.mid = slice(BTN_COORD[2], BTN_COORD[3])
    art.mid:SetPoint("TOPLEFT", art.left, "TOPRIGHT")
    art.mid:SetPoint("BOTTOMRIGHT", art.right, "BOTTOMLEFT")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(BTN .. "Highlight")
    hl:SetTexCoord(0, BTN_COORD[4], 0, BTN_COORD[5])
    hl:SetBlendMode("ADD")
    hl:SetAllPoints()
    b.nativeArt = art
    -- small icon buttons (chevrons, pins) get a soft glow instead of a squashed red button
    local glow = b:CreateTexture(nil, "HIGHLIGHT")
    glow:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    glow:SetBlendMode("ADD")
    glow:SetPoint("CENTER")
    glow:SetSize(30, 30)
    -- two tiers, like the game's own windows: red for the one or two main actions on a view
    -- ("primary"/"danger"), and the grey panel button for everything else
    b.nativeKind = b.nativeKind or ((b.kind == "primary" or b.kind == "danger") and "primary" or "secondary")
    local last
    function b:NativeState(pushed)
        local small = self:GetWidth() <= 30 and self:GetHeight() <= 30
        hl:SetShown(not small)
        glow:SetShown(small)
        local en = self:IsEnabled()
        local down = en and (pushed or (self.nativeKind == "primary" and self.active)) and true or false
        local file
        if small then file = ""
        elseif self.nativeKind == "primary" then file = not en and "Disabled" or (down and "Down" or "Up")
        else file = "Disabled" end
        local shade = (not en and self.nativeKind ~= "primary") and 0.55 or (self.nativeKind ~= "primary" and down and 0.72 or 1)
        local key = file .. shade
        if key == last then return end
        last = key
        for _, t in ipairs(art) do
            if small then t:Hide() else
                t:Show()
                t:SetTexture(BTN .. file)
                t:SetVertexColor(shade, shade, shade)
            end
        end
    end
    function b:SetNativeKind(kind)
        self.nativeKind = kind
        last = nil
        self:NativeState(false)
    end
    b:HookScript("OnMouseDown", function(self) if self:IsEnabled() then self:NativeState(true) end end)
    b:HookScript("OnMouseUp", function(self) self:NativeState(false) end)
    b:HookScript("OnEnable", function(self) self:NativeState(false) end)
    b:HookScript("OnDisable", function(self) self:NativeState(false) end)
    b:HookScript("OnSizeChanged", function(self) self:NativeState(false) end)
    b:NativeState(false)
    return true
end

local TAB = "Interface\\OptionsFrame\\UI-OptionsFrame-"
function Skin.Tab(b)
    if not Addon.Native or b.nativeArt then return false end
    local art = template("Button", b, "PanelTopTabButtonTemplate")
    if not art then return Skin.OldTab(b) end
    art:SetAllPoints()
    art:SetText("")
    if art.Text then art.Text:SetText("") end
    b.nativeArt = { art }
    b.nativeWidget = art
    local was
    function b:NativeState(_, over)
        behind(art, self)
        -- every tab keeps the same shape (the game's picked tab grows taller and overlaps its
        -- neighbours); the picked one glows and gets white text instead
        local on = self.active and true or false
        if was == nil then was = false pcall(PanelTemplates_DeselectTab, art) end
        if over == nil then over = self:IsVisible() and self:IsMouseOver() end
        if on or over then art:LockHighlight() else art:UnlockHighlight() end
    end
    b:HookScript("OnEnter", function(self) self:NativeState(nil, true) end)
    b:HookScript("OnLeave", function(self) self:NativeState(nil, false) end)
    b:HookScript("OnHide", function(self) self:NativeState(nil, false) end)
    b:NativeState()
    return true
end

function Skin.OldTab(b)
    if not Addon.Native or b.nativeArt then return false end
    local art = {}
    local function slice(l, r)
        local t = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        t:SetTexCoord(l, r, 0, 1)
        art[#art + 1] = t
        return t
    end
    local left = slice(0, 0.15625)
    left:SetPoint("TOPLEFT", 0, 2)
    left:SetPoint("BOTTOMLEFT", 0, -3)
    left:SetWidth(16)
    local right = slice(0.84375, 1)
    right:SetPoint("TOPRIGHT", 0, 2)
    right:SetPoint("BOTTOMRIGHT", 0, -3)
    right:SetWidth(16)
    local mid = slice(0.15625, 0.84375)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
    mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight")
    hl:SetBlendMode("ADD")
    hl:SetPoint("TOPLEFT", 6, 2)
    hl:SetPoint("BOTTOMRIGHT", -6, -6)
    b.nativeArt = art
    function b:NativeState()
        local file = TAB .. (self.active and "ActiveTab" or "InActiveTab")
        for _, t in ipairs(art) do t:SetTexture(file) end
        hl:SetShown(not self.active)
    end
    b:NativeState()
    return true
end

-- long labels shrink a little to fit their button instead of running into its rim
local function fitText(fs)
    local owner = fs:GetParent()
    local w = owner and owner.GetWidth and owner:GetWidth()
    if not w or w <= 0 then return end
    local font, size, flags = fs:GetFont()
    if not font then return end
    fs.nativeSize = fs.nativeSize or size
    local u = Addon.UIKit and Addon.UIKit.PixelUnit(owner) or 1
    local want = math.max(1, math.floor(fs.nativeSize / u + 0.5001)) * u
    if size ~= want then fs:SetFont(font, want, flags) end
    while want > 9 and (fs:GetStringWidth() or 0) > w - 14 do
        want = want - u
        fs:SetFont(font, want, flags)
    end
end
function Skin.ButtonText(fs, enabled, hot)
    if not enabled then fs:SetTextColor(0.5, 0.5, 0.5)
    elseif hot then fs:SetTextColor(1, 1, 1)
    else fs:SetTextColor(1, 0.82, 0) end
    fitText(fs)
end

-- Blizzard settings-style section divider under a heading (a soft grey line)
function Skin.Divider(parent)
    local t = parent:CreateTexture(nil, "ARTWORK")
    local atlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("Options_HorizontalDivider")
    if atlas then
        t:SetAtlas("Options_HorizontalDivider")
        t:SetHeight(2)
    else
        t:SetColorTexture(0.42, 0.42, 0.42, 0.7)
        Addon.UIKit.PixelLine(t)
    end
    return t
end

-- the game's row hover: the quest log's soft highlight
local ROW_HL = "Interface\\QuestFrame\\UI-QuestTitleHighlight"
function Skin.RowHighlight(tex)
    tex:SetTexture(ROW_HL)
    tex:SetTexCoord(0, 1, 0, 1)
    tex:SetBlendMode("ADD")
end
Skin.ROW_HL_ALPHA = 0.45

-- the game's recessed inset (dark marble with a bevelled edge) behind a panel or card
function Skin.Inset(f)
    if not Addon.Native or f.nativeInset then return false end
    local art = template("Frame", f, "InsetFrameTemplate")
    if not art then return false end
    art:SetAllPoints()
    if type(art.Bg) == "table" and art.Bg.SetAlpha then art.Bg:SetAlpha(0.6) end
    f.nativeInset = art
    return true
end

local CHECK = "Interface\\Buttons\\UI-CheckBox-"
function Skin.Check(frame, size)
    if not Addon.Native then return nil end
    local art = template("CheckButton", frame, "UICheckButtonTemplate", true)
    if art then
        art:SetSize(size or 24, size or 24)
        if art.Text then art.Text:SetText("") end
        if art.text then art.text:SetText("") end
        -- the box stays drawn when ticked (the game swaps it out for the tick on its own)
        local nt = art:GetNormalTexture()
        if nt then
            local base = art:CreateTexture(nil, "BACKGROUND")
            base:SetAllPoints(nt)
            local atlas = nt.GetAtlas and nt:GetAtlas()
            if atlas then base:SetAtlas(atlas) else base:SetTexture(nt:GetTexture()) base:SetTexCoord(nt:GetTexCoord()) end
        end
        function art:Set(on, hot, enabled)
            self:SetChecked(on and true or false)
            local en = enabled ~= false
            if self:IsEnabled() ~= en then self:SetEnabled(en) end
            if hot and en then self:LockHighlight() else self:UnlockHighlight() end
        end
        return art
    end
    local box = CreateFrame("Frame", nil, frame)
    box:SetSize(size or 24, size or 24)
    box.up = box:CreateTexture(nil, "ARTWORK")
    box.up:SetAllPoints()
    box.up:SetTexture(CHECK .. "Up")
    box.tick = box:CreateTexture(nil, "OVERLAY")
    box.tick:SetAllPoints()
    box.tick:SetTexture(CHECK .. "Check")
    box.hl = box:CreateTexture(nil, "HIGHLIGHT")
    box.hl:SetAllPoints()
    box.hl:SetTexture(CHECK .. "Highlight")
    box.hl:SetBlendMode("ADD")
    box.hl:Hide()
    function box:Set(on, hot, enabled)
        self.tick:SetShown(on and true or false)
        self.tick:SetTexture(CHECK .. ((enabled == false) and "Check-Disabled" or "Check"))
        self.hl:SetShown(hot and true or false)
    end
    return box
end

local LABEL = "Interface\\Glues\\CharacterCreate\\CharacterCreate-LabelFrame"
function Skin.Dropdown(b)
    if not Addon.Native or b.nativeArt then return false end
    local art = template("DropdownButton", b, "WowStyle1DropdownTemplate")
    if art then
        -- normal dropdowns get the game's bar at its usual height; tall ones (icon + two lines) are filled
        local function fit()
            if b.nativeArtPinned then return end
            art:ClearAllPoints()
            if b:GetHeight() > 32 then
                art:SetAllPoints()
            else
                art:SetPoint("LEFT", 0, 0)
                art:SetPoint("RIGHT", 0, 0)
                art:SetHeight(26)
            end
        end
        fit()
        b:HookScript("OnSizeChanged", fit)
        local label = art.Text or art.text
        if label then label:SetAlpha(0) end
        if art.SetDefaultText then pcall(art.SetDefaultText, art, "") end
        b.nativeArt = { art }
        b.nativeDropdown = art
        local hot
        function b:NativeState(_, over)
            behind(art, self)
            if over == nil then over = self:IsVisible() and self:IsMouseOver() end
            over = over and true or false
            if over ~= hot then hot = over run(art, over and "OnEnter" or "OnLeave") end
        end
        b:HookScript("OnEnter", function(self) self:NativeState(nil, true) end)
        b:HookScript("OnLeave", function(self) self:NativeState(nil, false) end)
        b:HookScript("OnHide", function(self) self:NativeState(nil, false) end)
        b:HookScript("OnMouseDown", function() run(art, "OnMouseDown", "LeftButton") end)
        b:HookScript("OnMouseUp", function() run(art, "OnMouseUp", "LeftButton") end)
        return true
    end
    local function piece(l, r)
        local t = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        t:SetTexture(LABEL)
        t:SetTexCoord(l, r, 0, 1)
        t:SetHeight(64)
        return t
    end
    local left = piece(0, 0.1953125)
    left:SetWidth(25)
    left:SetPoint("LEFT", -16, -2)
    local right = piece(0.8046875, 1)
    right:SetWidth(25)
    right:SetPoint("RIGHT", 16, -2)
    local mid = piece(0.1953125, 0.8046875)
    mid:SetPoint("LEFT", left, "RIGHT")
    mid:SetPoint("RIGHT", right, "LEFT")
    local arrow = b:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    arrow:SetSize(24, 24)
    arrow:SetPoint("RIGHT", 0, 0)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    hl:SetBlendMode("ADD")
    hl:SetAllPoints(arrow)
    b:HookScript("OnMouseDown", function() arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down") end)
    b:HookScript("OnMouseUp", function() arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up") end)
    b.nativeArt = { left, mid, right }
    b.nativeDropdown = arrow
    function b:NativeState() end
    return true
end

local function redButton(b, name, fallback)
    if not Addon.Native then return false end
    local atlas = b.SetNormalAtlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("RedButton-" .. name)
    if atlas then
        b:SetNormalAtlas("RedButton-" .. name)
        b:SetPushedAtlas(name == "Exit" and "RedButton-exit-pressed" or ("RedButton-" .. name .. "-pressed"))
        b:SetHighlightAtlas("RedButton-Highlight", "ADD")
    else
        b:SetNormalTexture(fallback .. "Up")
        b:SetPushedTexture(fallback .. "Down")
        b:SetHighlightTexture(fallback .. "Highlight", "ADD")
    end
    return true
end
function Skin.CloseButton(b) return redButton(b, "Exit", "Interface\\Buttons\\UI-Panel-MinimizeButton-") end
function Skin.MinimizeButton(b) return redButton(b, "MiniCondense", "Interface\\Buttons\\UI-Panel-SmallerButton-") end

local ARROWS = {
    ["fc:icon-chevron-down"] = "Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-",
    ["fc:icon-chevron-up"] = "Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-",
    ["fc:icon-chevron-left"] = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-",
    ["fc:icon-chevron-right"] = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-",
}
function Skin.ArrowButton(b, icon)
    if not Addon.Native or not ARROWS[icon] then return false end
    function b:NativeArrow(path)
        local base = ARROWS[path] or ARROWS["fc:icon-chevron-down"]
        self:SetNormalTexture(base .. "Up")
        self:SetPushedTexture(base .. "Down")
        self:SetDisabledTexture(base .. "Disabled")
        self:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    end
    b.nativeArrow = true
    b:NativeArrow(icon)
    return true
end

local INPUT = "Interface\\Common\\Common-Input-Border"
function Skin.Input(e)
    if not Addon.Native or e.nativeArt then return false end
    local function piece(l, r)
        local t = e:CreateTexture(nil, "BACKGROUND", nil, 2)
        t:SetTexture(INPUT)
        t:SetTexCoord(l, r, 0, 0.625)
        return t
    end
    local left = piece(0, 0.0625)
    left:SetPoint("TOPLEFT", -2, 0)
    left:SetPoint("BOTTOMLEFT", -2, 0)
    left:SetWidth(8)
    local right = piece(0.9375, 1)
    right:SetPoint("TOPRIGHT", 2, 0)
    right:SetPoint("BOTTOMRIGHT", 2, 0)
    right:SetWidth(8)
    local mid = piece(0.0625, 0.9375)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
    mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
    e.nativeArt = { left, mid, right }
    return true
end

function Skin.Strip(f)
    if f.edges then for _, t in ipairs(f.edges) do t:Hide() t:SetAlpha(0) end end
    if f.bd then for i = 1, 4 do if f.bd[i] then f.bd[i]:Hide() end end end
end

local RULE = { 1.00, 0.82, 0.22 }
function Skin.Rule(line, peak)
    if not Addon.Native or not line or line.nativeRule or not (CreateColor and line.SetGradient) then return false end
    local layer, sub = line:GetDrawLayer()
    local parent = line:GetParent()
    local function half(fromA, toA)
        local t = parent:CreateTexture(nil, layer, nil, sub)
        t:SetColorTexture(1, 1, 1, 1)
        Addon.UIKit.PixelLine(t)
        pcall(t.SetGradient, t, "HORIZONTAL", CreateColor(RULE[1], RULE[2], RULE[3], fromA), CreateColor(RULE[1], RULE[2], RULE[3], toA))
        return t
    end
    peak = peak or 0.8
    local l, r = half(0, peak), half(peak, 0)
    l:SetPoint("LEFT", line, "LEFT")
    l:SetPoint("RIGHT", line, "CENTER")
    r:SetPoint("LEFT", line, "CENTER")
    r:SetPoint("RIGHT", line, "RIGHT")
    line:SetAlpha(0)
    line.nativeRule = { l, r }
    local function follow(on) l:SetShown(on) r:SetShown(on) end
    hooksecurefunc(line, "Show", function() follow(true) end)
    hooksecurefunc(line, "Hide", function() follow(false) end)
    hooksecurefunc(line, "SetShown", function(_, on) follow(on and true or false) end)
    follow(line:IsShown())
    return true
end

local TOOLTIP_EDGE = { edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16 }
local DIALOG_EDGE = { edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32 }

local function edgeOver(f, backdrop, out)
    local c = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetPoint("TOPLEFT", -out, out)
    c:SetPoint("BOTTOMRIGHT", out, -out)
    c:SetFrameLevel(math.min(f:GetFrameLevel() + 30, 9000))
    c:EnableMouse(false)
    if c.SetBackdrop then
        c:SetBackdrop(backdrop)
        c:SetBackdropBorderColor(1, 1, 1, 1)
    end
    return c
end

function Skin.Panel(f)
    if not Addon.Native or f.nativeChrome then return false end
    f.nativeChrome = edgeOver(f, TOOLTIP_EDGE, 3)
    Skin.Strip(f)
    return true
end

function Skin.Dialog(f)
    if not Addon.Native or f.nativeChrome then return false end
    f.nativeChrome = edgeOver(f, DIALOG_EDGE, 6)
    Skin.Strip(f)
    return true
end

local PORTRAIT = "Interface\\AddOns\\FojjiCore\\textures\\FojjiIcons\\F_portrait"

-- hides the flat fills a window paints on itself, so the game's stone backdrop shows through
local function clearFills(...)
    for i = 1, select("#", ...) do
        local r = select(i, ...)
        if r and r.IsObjectType and r:IsObjectType("Texture") then
            local layer = r:GetDrawLayer()
            if layer == "BACKGROUND" or layer == "BORDER" then r:SetAlpha(0) end
        end
    end
end

-- a real Blizzard window frame (portrait, title bar, stone backdrop, red close button) behind ours
-- a group box (the old Interface Options look): faint black with a thin grey tooltip edge,
-- for cards and clusters that don't scroll; the stone shows through it
local GROUP_EDGE = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }
function Skin.Group(f)
    if not Addon.Native or f.nativeGroup then return false end
    local c = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    if not c.SetBackdrop then return false end
    c:SetAllPoints()
    c:EnableMouse(false)
    behind(c, f)
    f:HookScript("OnShow", function() behind(c, f) end)
    c:SetBackdrop(GROUP_EDGE)
    c:SetBackdropColor(0, 0, 0, 0.30)
    c:SetBackdropBorderColor(0.32, 0.28, 0.23, 1)
    f.nativeGroup = c
    return true
end

function Skin.Window(f, title, onClose, opts)
    if not Addon.Native or f.nativeChrome then return false end
    opts = opts or {}
    local ok, c = pcall(CreateFrame, "Frame", nil, f, "PortraitFrameTemplate")
    if not (ok and c) then ok, c = pcall(CreateFrame, "Frame", nil, f, "ButtonFrameTemplate") end
    if not (ok and c) then return Skin.Dialog(f) end
    c:SetPoint("TOPLEFT", -4, opts.top or 22)
    c:SetPoint("BOTTOMRIGHT", 4, -4)
    -- the title bar sits above the window: drag limits keep it on screen, and the frame itself never clamps
    f.nativeRoof = opts.top or 22
    if c.SetClampedToScreen then c:SetClampedToScreen(false) end
    if f:GetFrameLevel() < 1 then f:SetFrameLevel(1) end
    c:SetFrameLevel(f:GetFrameLevel() - 1)
    c:EnableMouse(false)
    if c.SetBorder then pcall(c.SetBorder, c, "HeldBagLayout") end
    if type(c.Inset) == "table" and c.Inset.Hide then c.Inset:Hide() end
    if c.SetPortraitTextureRaw then
        pcall(c.SetPortraitTextureRaw, c, opts.portrait or PORTRAIT)
        -- the size and nudge that centre a portrait inside this border's ring
        if c.SetPortraitTextureSizeAndOffset then pcall(c.SetPortraitTextureSizeAndOffset, c, 38, -5, 2) end
        local pc = type(c.PortraitContainer) == "table" and c.PortraitContainer.portrait
        if pc then
            if pc.SetSnapToPixelGrid then pc:SetSnapToPixelGrid(false) end
            if pc.SetTexelSnappingBias then pc:SetTexelSnappingBias(0) end
        end
    elseif c.portrait then
        pcall(c.portrait.SetTexture, c.portrait, opts.portrait or PORTRAIT)
    end
    if c.SetTitle then pcall(c.SetTitle, c, title or "")
    elseif type(c.TitleText) == "table" then c.TitleText:SetText(title or "") end
    -- the border, portrait and title sit above the window's contents; the stone stays underneath
    local top = math.min(f:GetFrameLevel() + 20, 9000)
    for _, key in ipairs({ "NineSlice", "PortraitContainer", "TitleContainer" }) do
        local part = c[key]
        if type(part) == "table" and part.SetFrameLevel then
            if part.SetUsingParentLevel then pcall(part.SetUsingParentLevel, part, false) end
            part:SetFrameLevel(top)
            if part.SetClampedToScreen then part:SetClampedToScreen(false) end
            part:EnableMouse(false)
        end
    end
    if type(c.CloseButton) == "table" then
        if c.CloseButton.UnregisterAllEvents then c.CloseButton:UnregisterAllEvents() end
        c.CloseButton:SetFrameLevel(top + 2)
        c.CloseButton:SetScript("OnClick", function() if onClose then onClose() else f:Hide() end end)
    end
    local grab = CreateFrame("Frame", nil, c)
    grab:SetPoint("TOPLEFT", 60, 0)
    grab:SetPoint("TOPRIGHT", -28, 0)
    grab:SetHeight(opts.top or 22)
    grab:SetFrameLevel(top + 1)
    grab:EnableMouse(true)
    grab:RegisterForDrag("LeftButton")
    grab:SetScript("OnDragStart", function() local s = f:GetScript("OnDragStart") if s then s(f) end end)
    grab:SetScript("OnDragStop", function() local s = f:GetScript("OnDragStop") if s then s(f) end end)
    f.nativeChrome = c
    clearFills(f:GetRegions())
    if f.head then clearFills(f.head:GetRegions()) end
    Skin.Strip(f)
    return true
end

function Skin.SetTitle(f, title)
    local c = f and f.nativeChrome
    if not c then return end
    if c.SetTitle then pcall(c.SetTitle, c, title or "") elseif type(c.TitleText) == "table" then c.TitleText:SetText(title or "") end
end
