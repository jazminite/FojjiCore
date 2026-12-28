local Addon = FojjiCoreNS
local RN = Addon and Addon.RaidNote
if not RN then return end

local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local STATE = RN.STATE
local UP, OVER = STATE.UP, STATE.OVER
local GREEN = { 0.36, 1, 0.45 }
local K

local paneMethods = {}

local function fontString(pane, i)
    local fs = pane.pool[i]
    if fs then return fs end
    fs = pane:CreateFontString(nil, "ARTWORK")
    fs.exact, fs.fcShadow = true, true
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetShadowColor(0, 0, 0, 0.8)
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
    pane.pool[i] = fs
    return fs
end

local function dress(pane, fs)
    if fs.styled == pane.style then return end
    fs.styled = pane.style
    fs.fcFontFlags = pane.outline and "OUTLINE" or ""
    K.setFont(fs, pane.size)
    fs:SetTextColor(0.93, 0.95, 0.98)
end

local function write(fs, line)
    line.fresh, line.moved = nil, nil
    if not line.timer or line.state == UP then
        fs:SetText(RN.LineText(line, line.state))
    else
        fs:SetFormattedText(RN.FORMAT, RN.LineParts(line, line.state, line.sec))
    end
end

function paneMethods:SetStyle(size, outline)
    if self.size == size and self.outline == outline then return end
    self.size, self.outline = size, outline
    self.style = (self.style or 0) + 1
    self.dirty = true
end

function paneMethods:SetView(view)
    if self.view == view then return end
    self.view, self.dirty = view, true
end

function paneMethods:Arrange()
    self.dirty = false
    local view = self.view
    local n, y, avail = 0, 0, self:GetHeight()
    local width = self:GetWidth()
    if not view or width < 10 then
        for i = 1, #self.pool do self.pool[i]:Hide() end
        self.more:Hide()
        self.contentHeight = 0
        return
    end
    local gap, blank = max(1, floor(self.size * 0.16)), floor(self.size * 1.05)
    local shown, left = 0, 0
    for _, line in ipairs(view.lines) do
        line.fs = nil
        if not (self.hidePassed and (line.state == UP or line.state == OVER)) then
            if left > 0 then left = left + 1
            else
                n = n + 1
                local fs = fontString(self, n)
                dress(self, fs)
                fs:SetWidth(width)
                write(fs, line)
                local h = max(blank, fs:GetStringHeight() or 0, (line.size or 0) - 2)
                if not self.grow and y + h > avail + 0.5 then
                    left = 1
                    fs:Hide()
                    n = n - 1
                else
                    line.fs, line.h = fs, h
                    fs.at, fs.tall = y, h
                    fs:ClearAllPoints()
                    fs:SetPoint("TOPLEFT", 0, -y)
                    fs:Show()
                    y = y + h + gap
                    shown = n
                end
            end
        end
    end
    local note = self.partial and "incomplete" or nil
    if left > 0 or note then
        local room = avail - max(11, self.size * 0.85) - 2
        while not self.grow and shown > 0 and self.pool[shown].at + self.pool[shown].tall > room do
            self.pool[shown]:Hide()
            shown, left = shown - 1, left + 1
        end
    end
    for i = shown + 1, #self.pool do self.pool[i]:Hide() end
    if left > 0 or note then
        local text = left > 0 and (left == 1 and "+ 1 line" or Addon.Tr("+ %d lines"):format(left)) or nil
        self.more:SetText(text and note and text .. "  ·  " .. note or text or note)
        self.more:Show()
    else
        self.more:Hide()
    end
    self.contentHeight = max(0, y - gap)
    if self.grow then self:SetHeight(max(1, self.contentHeight)) end
end

function paneMethods:Refresh()
    local view = self.view
    if self.dirty or not view then self:Arrange() return end
    local again = false
    for _, line in ipairs(view.timers or {}) do
        if line.fresh then
            if self.hidePassed and line.moved then again = true break end
            local fs = line.fs
            if fs then
                write(fs, line)
                local h = max(floor(self.size * 1.05), fs:GetStringHeight() or 0, (line.size or 0) - 2)
                if abs(h - line.h) > 0.5 then again = true end
            else
                line.fresh, line.moved = nil, nil
            end
        end
    end
    if again then self:Arrange() end
end

function paneMethods:Glow(on)
    if self.glowing == on then return end
    self.glowing = on
    local host = self.host or self
    local g = host.glow
    if not on then
        if g then g:Hide() g.pulse:Stop() end
        return
    end
    if not g then
        g = CreateFrame("Frame", nil, host)
        g:SetPoint("TOPLEFT", -2, 2)
        g:SetPoint("BOTTOMRIGHT", 2, -2)
        g:SetFrameLevel(host:GetFrameLevel() + 4)
        local function edge(a, b, vertical)
            local t = g:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 1)
            t:SetPoint(a) t:SetPoint(b)
            if vertical then t:SetWidth(2) else t:SetHeight(2) end
        end
        edge("TOPLEFT", "TOPRIGHT") edge("BOTTOMLEFT", "BOTTOMRIGHT") edge("TOPLEFT", "BOTTOMLEFT", true) edge("TOPRIGHT", "BOTTOMRIGHT", true)
        local wash = g:CreateTexture(nil, "BACKGROUND")
        wash:SetPoint("TOPLEFT", 2, -2)
        wash:SetPoint("BOTTOMRIGHT", -2, 2)
        wash:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 0.07)
        g.pulse = g:CreateAnimationGroup()
        g.pulse:SetLooping("BOUNCE")
        local a = g.pulse:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(0.35)
        a:SetDuration(0.45)
        a:SetSmoothing("IN_OUT")
        host.glow = g
    end
    g:Show()
    g.pulse:Play()
end

function RN.NewPane(parent, grow)
    K = K or Addon.UIKit
    local pane = CreateFrame("Frame", nil, parent)
    for name, fn in pairs(paneMethods) do pane[name] = fn end
    pane.pool, pane.grow, pane.size, pane.dirty = {}, grow, 13, true
    pane.style = 1
    pane.more = K.T(pane, 11, "dim", "RIGHT")
    pane.more:SetPoint("BOTTOMRIGHT", 0, 0)
    pane.more:Hide()
    pane:SetScript("OnSizeChanged", function(self, w)
        if self.grow and self.wasWide and abs(self.wasWide - w) < 0.5 then return end
        self.wasWide = w
        self:Arrange()
    end)
    RN.Panes[#RN.Panes + 1] = pane
    return pane
end

local windows = {}
RN.Windows = windows
local WINDOWS = {
    main = { name = "FojjiCoreRaidNote", label = "Raid note", pos = "pos", w = "w", h = "h", default = { "LEFT", "LEFT", 24, 90 } },
    personal = { name = "FojjiCoreRaidNotePersonal", label = "Personal note", pos = "ppos", w = "pw", h = "ph", default = { "LEFT", "LEFT", 24, -80 } },
}
local MIN_W, MIN_H = 120, 40

local function place(f)
    local d, def = RN.DB(), f.def
    local s = type(d[def.pos]) == "table" and d[def.pos] or def.default
    f:ClearAllPoints()
    f:SetPoint(s[1], UIParent, s[2], s[3], s[4])
end

local function keepPlace(f)
    f:StopMovingOrSizing()
    if f.SetUserPlaced then f:SetUserPlaced(false) end
    local d, def = RN.DB(), f.def
    local cx, cy = f:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if cx and ux then d[def.pos] = { "CENTER", "CENTER", floor(cx - ux + 0.5), floor(cy - uy + 0.5) } end
    d[def.w], d[def.h] = floor(f:GetWidth() + 0.5), floor(f:GetHeight() + 0.5)
    f:SetSize(d[def.w], d[def.h])
    place(f)
    if def.mover then def.mover.w, def.mover.h = d[def.w], d[def.h] end
end

local function look(f)
    local d = RN.DB()
    f.bg:SetAlpha(d.back)
    f.edge:SetAlpha(min(1, d.back * 1.3))
    local open = not d.locked
    f:EnableMouse(open)
    f.grip:SetShown(open)
    f.pane.hidePassed = d.hidePassed
    f.pane:SetStyle(d.size, d.outline)
    f.pane.dirty = true
end

local function build(key)
    K = K or Addon.UIKit
    local def, d = WINDOWS[key], RN.DB()
    local f = CreateFrame("Frame", def.name, UIParent)
    f:Hide()
    f.def, f.key = def, key
    f:SetFrameStrata("MEDIUM")
    f:SetSize(max(MIN_W, d[def.w]), max(MIN_H, d[def.h]))
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(MIN_W, MIN_H, 1200, 1000) end
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", keepPlace)
    f.bg = K.solid(f:CreateTexture(nil, "BACKGROUND"), "frame", 1)
    f.bg:SetAllPoints()
    f.edge = CreateFrame("Frame", nil, f)
    f.edge:SetAllPoints()
    K.Border(f.edge, "border", 0.9)
    f.pane = RN.NewPane(f)
    f.pane.host = f
    f.pane:SetPoint("TOPLEFT", 8, -7)
    f.pane:SetPoint("BOTTOMRIGHT", -8, 6)
    f.flash = f:CreateTexture(nil, "OVERLAY")
    f.flash:SetAllPoints()
    f.flash:SetTexture(K.WHITE)
    f.flash:SetAlpha(0)
    local g = f.flash:CreateAnimationGroup()
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(0.32)
    a:SetToAlpha(0)
    a:SetDuration(1.4)
    a:SetSmoothing("OUT")
    if g.SetToFinalAlpha then g:SetToFinalAlpha(true) end
    g:SetScript("OnFinished", function() f.flash:SetAlpha(0) end)
    f.flashing = g
    f.grip = CreateFrame("Button", nil, f)
    f.grip:SetSize(16, 16)
    f.grip:SetPoint("BOTTOMRIGHT", -1, 1)
    f.grip:SetFrameLevel(f:GetFrameLevel() + 6)
    K.Grip(f.grip)
    f.grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    f.grip:SetScript("OnMouseUp", function() keepPlace(f) end)
    f:SetScript("OnShow", function() RN.Run() end)
    windows[key] = f
    place(f)
    look(f)
    return f
end

local function shade(key)
    local view = RN.Views[key]
    local want = RN.Wanted(view)
    local f = windows[key]
    if not want then
        if f then
            f:Hide()
            f.pane:Glow(false)
        end
        return
    end
    f = f or build(key)
    f.pane.partial = key == "main" and RN.DB().main.partial or nil
    f.pane:SetView(view)
    if f:IsShown() then f.pane:Refresh() else
        f:Show()
        f.pane:Refresh()
    end
end

function RN.ShowWindows()
    shade("main")
    shade("personal")
end

function RN.Flash()
    for _, f in pairs(windows) do
        if f:IsVisible() then
            local r, g, b = K.C("accent")
            f.flash:SetVertexColor(r, g, b)
            f.flashing:Stop()
            f.flashing:Play()
        end
    end
end

function RN.ResetPlace()
    local d = RN.DB()
    for key, def in pairs(WINDOWS) do
        d[def.pos], d[def.w], d[def.h] = nil, RN.DEFAULTS[def.w], RN.DEFAULTS[def.h]
        if def.mover then def.mover.w, def.mover.h = d[def.w], d[def.h] end
        local f = windows[key]
        if f then
            f:SetSize(d[def.w], d[def.h])
            place(f)
            f.pane:Arrange()
        end
    end
end

RN.OnChange(function(what)
    if what ~= "settings" then return end
    for _, f in pairs(windows) do
        look(f)
        if f:IsShown() then f.pane:Refresh() end
    end
end)

if Addon.Movers and Addon.Movers.Register then
    for key, def in pairs(WINDOWS) do
        def.mover = {
            id = "raidNote" .. key, label = def.label, w = RN.DEFAULTS[def.w], h = RN.DEFAULTS[def.h], order = key == "main" and 30 or 31,
            icon = "Interface\\Icons\\INV_Scroll_03", where = "Raid Note", default = def.default,
            hidden = function() return not RN.Active() or (key == "personal" and RN.DB().personalAt ~= "window") end,
            get = function()
                def.mover.w, def.mover.h = RN.DB()[def.w], RN.DB()[def.h]
                return RN.DB()[def.pos]
            end,
            set = function(v) RN.DB()[def.pos] = v end,
            apply = function() if windows[key] then place(windows[key]) end end,
            off = key == "main" and function() RN.Set("on", false) end or function() RN.Set("personalAt", "below") end,
        }
        Addon.Movers.Register(def.mover)
    end
end
