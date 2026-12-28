local _, Addon = ...

local Movers = {}
Addon.Movers = Movers

local list, byId = {}, {}
local ghosts, bar, guides = {}, nil, nil
local onDone

function Movers.Register(e)
    if not (e and e.id and e.get and e.set) then return end
    if byId[e.id] then for k, v in pairs(e) do byId[e.id][k] = v end return end
    list[#list + 1] = e
    byId[e.id] = e
end

function Movers.Any()
    for _, e in ipairs(list) do if not (e.hidden and e.hidden()) then return true end end
    return false
end

function Movers.IsActive() return bar and bar:IsShown() or false end

local function spotOf(e)
    local s = e.get()
    if type(s) == "table" and s[1] then return s end
    return e.default or { "CENTER", "CENTER", 0, 0 }
end

local function place(g)
    local s = spotOf(g.e)
    g:ClearAllPoints()
    g:SetPoint(s[1], UIParent, s[2] or s[1], s[3] or 0, s[4] or 0)
end

local later = {}
local laterFrame
local function apply(e)
    if not e.apply then return end
    if InCombatLockdown and InCombatLockdown() then
        later[e] = true
        if not laterFrame then
            laterFrame = CreateFrame("Frame")
            laterFrame:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                for x in pairs(later) do pcall(x.apply) end
                wipe(later)
            end)
        end
        laterFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    pcall(e.apply)
end

local function save(g)
    local cx, cy = g:GetCenter()
    local ux, uy = UIParent:GetCenter()
    if not (cx and ux) then return end
    g.e.set({ "CENTER", "CENTER", math.floor(cx - ux + 0.5), math.floor(cy - uy + 0.5) })
    apply(g.e)
end

local selected, keys, coords
local function showCoords()
    if not coords then return end
    if selected and selected:IsShown() then
        local s = spotOf(selected.e)
        coords:SetText(("|cffffffff%s|r   x %d   y %d"):format(Addon.Tr(selected.e.label), s[3] or 0, s[4] or 0))
    else
        coords:SetText("Click one to pick it, then use the arrow keys")
    end
end
local function paintGhost(g)
    local r, gr, b = Addon.UIKit.C("accent")
    local on = g == selected
    g.bd:Set(on and "white" or "accent", (on or g.hover) and 1 or 0.7)
    g.shine:SetVertexColor(r, gr, b, on and 0.24 or g.hover and 0.12 or 0.05)
    g.title:SetColorName((on or g.hover) and "white" or "text")
end
local function layGhost(g)
    local w, h = g:GetSize()
    local size = h >= 84 and 32 or 22
    g.icon:SetSize(size, size)
    g.title:SetWidth(0)
    local text = math.ceil(g.title:GetStringWidth() or 0) + 1
    g.icon:ClearAllPoints()
    g.title:ClearAllPoints()
    if h < 84 and text + size + 28 <= w then
        g.title:SetPoint("CENTER", (size + 9) / 2, 0)
        g.icon:SetPoint("RIGHT", g.title, "LEFT", -9, 0)
    else
        g.title:SetWidth(math.min(text, w - 16))
        g.icon:SetPoint("BOTTOM", g, "CENTER", 0, -3)
        g.title:SetPoint("TOP", g, "CENTER", 0, -10)
    end
end
local function select(g)
    local old = selected
    selected = g
    if old then paintGhost(old) end
    if g then paintGhost(g) end
    if keys then keys:SetShown(g ~= nil) end
    showCoords()
end
local function nudge(dx, dy)
    local g = selected
    if not (g and g:IsShown()) then return end
    local s = spotOf(g.e)
    g.e.set({ "CENTER", "CENTER", (s[3] or 0) + dx, (s[4] or 0) + dy })
    place(g)
    apply(g.e)
    showCoords()
end

local function ghost(e)
    local K = Addon.UIKit
    local g = CreateFrame("Button", nil, UIParent)
    g.e = e
    g:SetFrameStrata("DIALOG")
    g:SetClampedToScreen(true)
    g:SetMovable(true)
    g:RegisterForDrag("LeftButton")
    g:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    K.Surface(g, "frame", 0.9, "accent", 0.7)
    g.shine = g:CreateTexture(nil, "BACKGROUND", nil, 1)
    g.shine:SetTexture(K.WHITE)
    g.shine:SetAllPoints()
    g.title = K.T(g, 12, "text", "CENTER")
    g.title:SetWordWrap(true)
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    g:SetScript("OnDragStart", function(self)
        select(self)
        self:StartMoving()
        if guides then guides:Show() end
    end)
    g:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
        if guides then guides:Hide() end
        save(self)
        showCoords()
    end)
    g:SetScript("OnClick", function(self, button)
        if button ~= "RightButton" then
            select(selected ~= self and self or nil)
            return
        end
        select(self)
        local items = {
            { text = e.label, header = true },
            { text = "Reset to where it started", onClick = function()
                e.set(nil) apply(e) place(self) showCoords()
            end },
        }
        if e.off then
            items[#items + 1] = { text = "|cffff6666Turn it off|r", onClick = function()
                pcall(e.off)
                if selected == self then select(nil) end
                self:Hide()
                Addon.Print(Addon.Tr("%s is off."):format(Addon.Tr(e.label)) .. (e.where and (" " .. Addon.Tr("Turn it back on in %s."):format(Addon.Tr(e.where))) or ""))
            end }
        end
        if K.openMenu then K.openMenu(self, items) end
    end)
    g:SetScript("OnEnter", function(self) self.hover = true paintGhost(self) end)
    g:SetScript("OnLeave", function(self) self.hover = nil paintGhost(self) end)
    return g
end

local function buildBar()
    local K = Addon.UIKit
    bar = CreateFrame("Frame", "FojjiCoreMoversBar", UIParent)
    bar:SetSize(460, 46)
    bar:SetPoint("TOP", 0, -90)
    bar:SetFrameStrata("FULLSCREEN_DIALOG")
    bar:EnableMouse(true)
    K.Surface(bar, "frame", 0.97, "border", 1)
    local logo = K.Glyph(bar, "icon-unlock", 16, "accent")
    logo:SetPoint("LEFT", 14, 0)
    local t = K.T(bar, 14, "white")
    t:SetPoint("LEFT", logo, "RIGHT", 9, 0)
    t:SetText("Move elements")
    coords = K.T(bar, 11, "dim")
    coords:SetPoint("LEFT", t, "RIGHT", 14, -1)
    coords:SetPoint("RIGHT", bar, "RIGHT", -200, 0)
    coords:SetJustifyH("LEFT")
    local done = K.Button(bar, "Lock", 80, 28, "primary")
    done:SetPoint("RIGHT", -9, 0)
    done:SetScript("OnClick", function() Movers.Stop() end)
    local reset = K.Button(bar, "Reset all", 96, 28)
    reset:SetPoint("RIGHT", done, "LEFT", -8, 0)
    reset:SetScript("OnClick", function()
        for _, g in pairs(ghosts) do
            g.e.set(nil)
            apply(g.e)
            if g:IsShown() then place(g) end
        end
    end)
    bar:SetSize(620, 46)
    keys = CreateFrame("Frame", nil, bar)
    keys:EnableKeyboard(true)
    keys:SetScript("OnKeyDown", function(self, key)
        local step = IsShiftKeyDown() and 10 or 1
        local d = ({ UP = { 0, step }, DOWN = { 0, -step }, LEFT = { -step, 0 }, RIGHT = { step, 0 } })[key]
        if d then
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
            nudge(d[1], d[2])
        elseif key == "ESCAPE" and selected then
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
            select(nil)
        else
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(true) end
        end
    end)
    keys:Hide()
    bar:SetScript("OnHide", function() if Movers.active then Movers.Stop() end end)
    tinsert(UISpecialFrames, "FojjiCoreMoversBar")

    guides = CreateFrame("Frame", nil, UIParent)
    guides:SetAllPoints()
    guides:SetFrameStrata("BACKGROUND")
    local v = K.solid(guides:CreateTexture(nil, "OVERLAY"), "accent", 0.35)
    Addon.UIKit.PixelLine(v, true); v:SetPoint("TOP"); v:SetPoint("BOTTOM")
    local h = K.solid(guides:CreateTexture(nil, "OVERLAY"), "accent", 0.35)
    Addon.UIKit.PixelLine(h); h:SetPoint("LEFT"); h:SetPoint("RIGHT")
    guides:Hide()
end

---------------------------------------------------------------- grid and fades
-- A fine grid over the screen while moving things, brighter every fourth line and through the middle.
local grid
local GRID = 32
local function buildGrid()
    local K = Addon.UIKit
    grid = CreateFrame("Frame", "FojjiCoreMoversGrid", UIParent)
    grid:SetAllPoints()
    grid:SetFrameStrata("BACKGROUND")
    grid:EnableMouse(false)
    grid.shade = grid:CreateTexture(nil, "BACKGROUND")
    grid.shade:SetAllPoints()
    grid.shade:SetColorTexture(0, 0, 0, 0.28)
    grid.lines = {}
    grid:Hide()
end
local function layGrid()
    local K = Addon.UIKit
    local w, h = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080
    if grid.w == w and grid.h == h then return end
    grid.w, grid.h = w, h
    for _, t in ipairs(grid.lines) do t:Hide() end
    local n = 0
    local function line(vertical, off, i)
        n = n + 1
        local t = grid.lines[n]
        if not t then
            t = grid:CreateTexture(nil, "ARTWORK")
            t:SetTexture(K.WHITE)
            grid.lines[n] = t
        end
        t:ClearAllPoints()
        if vertical then
            Addon.UIKit.PixelLine(t, true)
            t:SetPoint("TOP", grid, "TOP", off, 0)
            t:SetPoint("BOTTOM", grid, "BOTTOM", off, 0)
        else
            Addon.UIKit.PixelLine(t)
            t:SetPoint("LEFT", grid, "LEFT", 0, off)
            t:SetPoint("RIGHT", grid, "RIGHT", 0, off)
        end
        if i == 0 then
            local r, g, b = K.C("accent")
            t:SetVertexColor(r, g, b, 0.55)
        elseif i % 4 == 0 then
            t:SetVertexColor(1, 1, 1, 0.13)
        else
            t:SetVertexColor(1, 1, 1, 0.06)
        end
        t:Show()
    end
    for i = 0, math.floor(w / 2 / GRID) do
        line(true, i * GRID, i)
        if i > 0 then line(true, -i * GRID, i) end
    end
    for i = 0, math.floor(h / 2 / GRID) do
        line(false, i * GRID, i)
        if i > 0 then line(false, -i * GRID, i) end
    end
end

-- alpha (and a touch of size) eased from one value to another; then() when done. The driver is our
-- own (the settings window already has an animation of its own under another name), parented so it
-- always ticks, with a timer that forces the end in case it doesn't.
local function fade(f, from, to, secs, then_)
    local d = f.fcMoverFade
    if not d then
        d = CreateFrame("Frame", nil, UIParent)
        f.fcMoverFade = d
    end
    d:Show()
    d.token = (d.token or 0) + 1
    local token = d.token
    local t = 0
    local base = d.base or f:GetScale() or 1
    d.base = base
    f:SetAlpha(from)
    local function finish()
        if d.token ~= token then return end
        d.token = token + 1
        d:SetScript("OnUpdate", nil)
        f:SetAlpha(to)
        if f.SetScale then f:SetScale(base) end
        d.base = nil
        if then_ then then_() end
    end
    d:SetScript("OnUpdate", function(_, el)
        t = t + (el or 0)
        local p = math.min(1, t / secs)
        local e = 1 - (1 - p) * (1 - p)
        local a = from + (to - from) * e
        f:SetAlpha(a)
        if f.SetScale and to < from then f:SetScale(base * (0.97 + 0.03 * (a / math.max(from, 0.01)))) end
        if p >= 1 then finish() end
    end)
    if C_Timer and C_Timer.After then C_Timer.After(secs + 0.15, finish) end
end
local function settingsAlpha()
    local a = FojjiCoreDB and tonumber(FojjiCoreDB.winAlpha)
    return (a and a >= 0.3 and a <= 1) and a or 1
end
Movers.Fade = fade

function Movers.Start(done)
    if InCombatLockdown and InCombatLockdown() then
        Addon.Print("Elements can't be moved in combat.")
        return
    end
    if not bar then buildBar() end
    onDone = done
    Movers.active = true
    for _, e in ipairs(list) do
        local g = ghosts[e.id]
        if not (e.hidden and e.hidden()) then
            if not g then g = ghost(e) ghosts[e.id] = g end
            g:SetSize(e.w or 180, e.h or 92)
            g.title:SetText(e.label)
            g.icon:SetTexture(type(e.icon) == "function" and e.icon() or e.icon or 134400)
            layGhost(g)
            paintGhost(g)
            place(g)
            g:Show()
        elseif g then
            g:Hide()
        end
    end
    bar:Show()
    select(nil)
    -- the settings window steps aside, and the grid and boxes fade in
    local opt = _G.FojjiCoreOptionsFrame
    if opt and opt:IsShown() and not Movers.reopen then
        Movers.reopen = opt
        if GameTooltip then GameTooltip:Hide() end
        if opt.fcFade and opt.fcFade.Stop then opt.fcFade:Stop() end
        -- no clicks land on it while it fades
        opt.fcMouse = opt:IsMouseEnabled()
        opt:EnableMouse(false)
        fade(opt, opt:GetAlpha() or 1, 0, 0.22, function()
            if Movers.active then opt:Hide() end
            opt:SetAlpha(settingsAlpha())
            if opt.fcMouse ~= nil then opt:EnableMouse(opt.fcMouse) opt.fcMouse = nil end
        end)
    end
    if not grid then buildGrid() end
    layGrid()
    grid:Show()
    fade(grid, 0, 1, 0.3)
    for _, g in pairs(ghosts) do if g:IsShown() then fade(g, 0, 1, 0.3) end end
    fade(bar, 0, 1, 0.3)
    if not Movers.watch then
        Movers.watch = CreateFrame("Frame")
        -- a fight or a loading screen ends unlock mode, without bringing the settings back over the screen
        Movers.watch:SetScript("OnEvent", function() if Movers.active then Movers.Stop(true) end end)
    end
    Movers.watch:RegisterEvent("PLAYER_REGEN_DISABLED")
    Movers.watch:RegisterEvent("LOADING_SCREEN_ENABLED")
    Movers.watch:RegisterEvent("PLAYER_LEAVING_WORLD")
end

function Movers.Stop(quiet)
    Movers.active = false
    if selected then select(nil) end
    if Movers.watch then Movers.watch:UnregisterAllEvents() end
    for _, g in pairs(ghosts) do
        g:StopMovingOrSizing()
        g:Hide()
    end
    if bar then bar:Hide() end
    if guides then guides:Hide() end
    if grid then grid:Hide() end
    local fn = onDone
    onDone = nil
    if fn then pcall(fn) end
    local opt = Movers.reopen
    Movers.reopen = nil
    if opt then
        if opt.fcMouse ~= nil then opt:EnableMouse(opt.fcMouse) opt.fcMouse = nil end
        if not quiet then
            opt:Show()
            fade(opt, 0, settingsAlpha(), 0.22)
        end
    end
    if GameTooltip then GameTooltip:Hide() end
end

function Movers.Toggle(done)
    if Movers.active then Movers.Stop() else Movers.Start(done) end
end
