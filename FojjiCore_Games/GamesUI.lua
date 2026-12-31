local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media

-- Shared pieces every game window is built from. Nothing here runs until a game asks for it,
-- and nothing keeps running once the game's window is closed.
--
-- One rule for windows that use these helpers: add your own OnShow / OnHide with HookScript.
-- (The helpers watch a small child frame of their own, so SetScript won't break them either.)

local PLATE = { 0.04, 0.04, 0.05 }
local GOLD = { 1.00, 0.82, 0.20 }
local SOFT_RED = { 1.00, 0.48, 0.42 }
Games.Plate, Games.Gold, Games.SoftRed = PLATE, GOLD, SOFT_RED

local function native() return Addon.Native and Addon.Skin ~= nil end

-- ---------------------------------------------------------------- Games.Loop
-- local loop = Games.Loop(f, step, hz)
--   step(dt, loop) runs every frame while the loop is started. The default step cap is 0.05.
--   With hz, step runs at that fixed rate instead (dt = 1 / hz), catching up to 5 steps a frame.
--   loop:Start()  loop:Stop()  loop:On()  loop:Tick(dt) (one manual update, for tests)
-- The loop stops itself when the window is hidden and does NOT restart on show: start it when
-- something begins to move and stop it when everything is still. The first loop made on a frame
-- is also stored as f.loop.
function Games.Loop(f, step, hz)
    local loop = { owner = f, hz = hz, acc = 0, on = false }
    local driver
    local slice = hz and 1 / hz or nil
    local function update(_, raw)
        raw = raw or 0
        local p = loop.pauser
        if p and p.pauseTick and p.pauseTick(raw) then return end
        local cap = loop.maxStep or 0.05
        local dt = raw > cap and cap or raw
        if slice then
            local acc, n = loop.acc + dt, 0
            while acc >= slice and n < 5 and loop.on do
                acc, n = acc - slice, n + 1
                step(slice, loop)
            end
            loop.acc = n == 5 and 0 or acc
        else
            step(dt, loop)
        end
    end
    function loop:Start()
        if self.on then return end
        self.on, self.acc = true, 0
        if not driver then
            driver = CreateFrame("Frame", nil, f)
            driver:SetSize(1, 1)
            driver:SetScript("OnHide", function()
                -- a game that can pause gets its pause first, so it knows the loop was running
                local p = loop.pauser
                if p and p.pauseOnHide then p.pauseOnHide() end
                loop:Stop()
            end)
            self.driver = driver
        end
        driver:SetScript("OnUpdate", update)
    end
    function loop:Stop()
        if not self.on then return end
        self.on = false
        if driver then driver:SetScript("OnUpdate", nil) end
    end
    function loop:On() return self.on end
    function loop:Tick(dt) update(driver, dt) end
    if not f.loop then
        f.loop = loop
        if f.pausable and not f.pausable.opts.loop then loop.pauser = f end
    end
    return loop
end

-- ---------------------------------------------------------------- Games.Keys
-- local keys = Games.Keys(f, onDown, onUp, wants)
--   wants(key) -> true for the keys the game uses RIGHT NOW (key names as the game client gives
--                 them: "LEFT", "A", "SPACE", "1"). Return false for everything else so those keys
--                 still reach the action bars. ESCAPE is never taken.
--   onDown(key), onUp(key) are called for wanted keys only. Held keys do not repeat by themselves:
--                 check keys:Held(key) in your loop if you need repeat.
--   keys:Held(key)   keys:Live() (false during combat)   keys.down (the held set)
-- In combat the keyboard is handed back to the game client completely (the client doesn't let an
-- addon pick and choose keys then), and comes back by itself when the fight ends. Always offer a
-- mouse way to play as well.
-- If the window can pause (Games.Pausable), P is handled here: no need to want it.
-- Calling Games.Keys again on the same frame just swaps the three functions.
local HELD = { "UP", "DOWN", "LEFT", "RIGHT", "SPACE", "TAB", "NUMPAD0", "NUMPAD1", "NUMPAD2", "NUMPAD3", "NUMPAD4", "NUMPAD5", "NUMPAD6", "NUMPAD7", "NUMPAD8", "NUMPAD9" }
for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):gmatch(".") do HELD[#HELD + 1] = c end
local function isDown(key)
    if not IsKeyDown then return nil end
    local ok, on = pcall(IsKeyDown, key)
    if not ok or FDJ.Secret(on) then return nil end
    return on and true or false
end
function Games.Keys(f, onDown, onUp, wants)
    local k = f.keys
    if k then
        k.onDown, k.onUp, k.wants = onDown, onUp, wants
        return k
    end
    k = { down = {}, passed = {}, sure = {}, onDown = onDown, onUp = onUp, wants = wants, live = false }
    f.keys = k
    local catcher = CreateFrame("Frame", nil, f)
    catcher:SetSize(1, 1)
    catcher:SetPoint("TOPLEFT")
    k.frame = catcher
    function k:Held(key) return self.down[key] == true end
    function k:Live() return self.live end
    local function lift(key)
        k.down[key] = nil
        if k.onUp then k.onUp(key) end
    end
    local function release()
        k.pauseHeld = nil
        wipe(k.passed)
        for key in pairs(k.down) do lift(key) end
    end
    local function gone(key)
        local on = isDown(key)
        if on == nil then k.sure[key] = false elseif on then k.sure[key] = true end
        return k.sure[key] and not on
    end
    local function poll(self)
        for key, at in pairs(k.passed) do
            if gone(key) or not k.sure[key] and GetTime() - at > .3 then k.passed[key] = nil end
        end
        for key in pairs(k.down) do if gone(key) then lift(key) end end
        if k.pauseHeld and gone("P") then k.pauseHeld = nil end
        if not next(k.passed) and not next(k.down) and not k.pauseHeld then self:SetScript("OnUpdate", nil) end
    end
    local function follow(key, taken)
        k.sure[key] = not taken and isDown(key) == true
        catcher:SetScript("OnUpdate", poll)
    end
    local function arm()
        if Games.Fighting() then
            catcher:EnableKeyboard(false)
            k.live = false
        else
            catcher:EnableKeyboard(true)
            if catcher.SetPropagateKeyboardInput then catcher:SetPropagateKeyboardInput(true) end
            k.live = true
            for i = 1, #HELD do
                if isDown(HELD[i]) then
                    k.passed[HELD[i]] = GetTime()
                    follow(HELD[i])
                end
            end
        end
    end
    local function onShow()
        catcher:RegisterEvent("PLAYER_REGEN_DISABLED")
        catcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        arm()
    end
    catcher:SetScript("OnShow", onShow)
    catcher:SetScript("OnHide", function()
        catcher:UnregisterAllEvents()
        catcher:EnableKeyboard(false)
        k.live = false
        release()
    end)
    catcher:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            catcher:EnableKeyboard(false)
            k.live = false
            release()
        else
            arm()
        end
    end)
    catcher:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown and InCombatLockdown() then return end
        -- Typing, invites and chat own their keystrokes (including P for pause).
        local focused = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
        if not focused and C_KeyBindings and C_KeyBindings.GetCurrentKeyBoardFocus then
            focused = C_KeyBindings.GetCurrentKeyBoardFocus()
        end
        if focused then
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(true) end
            if k.down[key] then lift(key) end
            return
        end
        if k.passed[key] or k.down[key] or key == "P" and k.pauseHeld then
            if k.passed[key] then k.passed[key] = GetTime() end
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(k.passed[key] ~= nil) end
            return
        end
        local take = false
        if key ~= "ESCAPE" then
            if key == "P" and f.pauseKey and f.TogglePause and (f.paused or f.pauseRunning()) then
                take = "pause"
            elseif not f.paused and k.wants and k.wants(key) then
                take = true
            end
        end
        if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(not take) end
        if take == "pause" then
            k.pauseHeld = true
            follow(key, true)
            f:TogglePause()
        elseif take then
            k.down[key] = true
            follow(key, true)
            if k.onDown then k.onDown(key) end
        else
            k.passed[key] = GetTime()
            follow(key)
        end
    end)
    catcher:SetScript("OnKeyUp", function(self, key)
        if self.SetPropagateKeyboardInput and not (InCombatLockdown and InCombatLockdown()) then
            self:SetPropagateKeyboardInput(not (k.down[key] or key == "P" and k.pauseHeld))
        end
        if key == "P" then k.pauseHeld = nil end
        k.passed[key] = nil
        if k.down[key] then lift(key) end
    end)
    -- test hooks: press and let go of a key as the game client would
    function k:_press(key) catcher:GetScript("OnKeyDown")(catcher, key) end
    function k:_lift(key) catcher:GetScript("OnKeyUp")(catcher, key) end
    if f:IsVisible() then onShow() end
    return k
end

-- ---------------------------------------------------------------- Games.Pausable
-- Games.Pausable(f, {
--     running = function() return game and game.state == "play" end,   -- needed: is there something to pause
--     onPause = function(why) end,     -- freeze clocks. why: "manual" "hide" "combat" "gap" "away"
--     onResume = function() end,       -- re-base clocks
--     cover = field,                   -- region the veil covers (default: the window below its header)
--     hideBoard = true,                -- the veil hides the board completely (puzzles with a clock)
--     countdown = 3,                   -- seconds of "3 2 1" before play carries on (default 0)
--     mouseAway = 1.5,                 -- pause when the cursor has been off the window this long
--     awayWhen = function() return true end,  -- optional: only count mouseAway while this is true
--     keyboard = true,                 -- keyboard-only game: can't be resumed during combat
--     loop = loop,                     -- the loop to stop and restart (default: f.loop)
--     key = false,                     -- pass false to leave the P key alone
-- })
-- Adds f:Pause(why) -> true if now paused, f:Resume(now), f:TogglePause(), f.paused.
-- The loop is stopped on pause and started again on resume (only if it was running), so onPause /
-- onResume only have to look after clocks. Keep time as "elapsed = elapsed + dt", never as a
-- difference of GetTime(), and pausing is free.
-- Pauses by itself, when running(): the window is hidden (Esc, close button, combat hide), a fight
-- starts (if "Pause games when combat starts" is on), the loop sees a gap of 0.4s or more between
-- frames, or mouseAway runs out. Nothing ever resumes by itself.
local function tintTop(tex, c, amount)
    if tex.SetGradient and CreateColor then
        tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        tex:SetGradient("VERTICAL", CreateColor(c[1], c[2], c[3], 0), CreateColor(c[1], c[2], c[3], amount))
    else
        tex:SetColorTexture(c[1], c[2], c[3], amount * 0.5)
    end
end

function Games.Pausable(f, opts)
    opts = opts or {}
    local P = { opts = opts }
    f.pausable = P
    f.paused = false
    f.pauseKey = opts.key ~= false
    f.pauseRunning = function() return opts.running and opts.running() and true or false end
    local veil, counter, away = nil, nil, 0

    local function theLoop()
        local loop = opts.loop or f.loop
        if loop and not loop.pauser then loop.pauser = f end
        return loop
    end
    local function keyboardOnly()
        local kb = opts.keyboard
        if type(kb) == "function" then kb = kb() end
        return kb and true or false
    end
    local function sync()
        local t = f.tools
        if t and t.pause then t.pause:Sync() end
    end

    local function paintVeil()
        if not veil then return end
        local locked = Games.Fighting()
        veil.mark:SetShown(not P.count)
        if not P.count then Kit.SetGlyph(veil.mark, locked and "icon-shield" or "gui-pause") end
        veil.title:SetTone(P.count and veil.accent or C.white)
        if P.count then
            veil.title:SetText(tostring(P.count))
            veil.sub:SetText("Get ready")
        elseif locked then
            veil.title:SetText("Paused for combat")
            veil.sub:SetText(keyboardOnly() and "Carries on after the fight" or "Click to carry on")
        else
            veil.title:SetText("Paused")
            veil.sub:SetText(f.pauseKey and "Press P or click to carry on" or "Click to carry on")
        end
        local n = tonumber(opts.countdown) or 0
        veil.line:SetWidth(P.count and n > 0 and math.floor(300 * P.count / n) or 300)
        veil.title:ClearAllPoints()
        veil.title:SetPoint("CENTER", P.count and 0 or 13, 12)
    end
    local function showVeil()
        if not veil then
            local host = opts.cover
            veil = CreateFrame("Button", nil, f)
            if host then
                veil:SetAllPoints(host)
            else
                veil:SetPoint("TOPLEFT", 1, -39)
                veil:SetPoint("BOTTOMRIGHT", -1, 1)
            end
            veil:SetFrameLevel(math.min((host and host.GetFrameLevel and host:GetFrameLevel() or f:GetFrameLevel()) + 60, 9000))
            veil.bg = veil:CreateTexture(nil, "BACKGROUND")
            veil.bg:SetAllPoints()
            if opts.hideBoard then
                local th = Games.Themes[opts.theme or f.dressed or ""]
                local hd = th and th.head or PLATE
                veil.bg:SetColorTexture(hd[1], hd[2], hd[3], 1)
            else
                veil.bg:SetColorTexture(0, 0, 0, 0.6)
            end
            local plate = veil:CreateTexture(nil, "BORDER")
            plate:SetColorTexture(PLATE[1], PLATE[2], PLATE[3], 0.94)
            plate:SetPoint("CENTER")
            plate:SetSize(300, 82)
            local th = Games.Themes[opts.theme or f.dressed or ""]
            local color = th and th.accent or C.accent
            veil.accent = color
            local wash = veil:CreateTexture(nil, "ARTWORK")
            wash:SetAllPoints(plate)
            tintTop(wash, color, 0.17)
            veil.line = veil:CreateTexture(nil, "OVERLAY")
            veil.line:SetPoint("BOTTOM", plate, "BOTTOM")
            Addon.UIKit.PixelLine(veil.line, false, 2)
            veil.line:SetColorTexture(color[1], color[2], color[3], 0.9)
            veil.title = Kit.Text(veil, "huge", C.white, "CENTER")
            veil.mark = Kit.Glyph(veil, "gui-pause", 18, color, "OVERLAY")
            veil.mark:SetPoint("RIGHT", veil.title, "LEFT", -8, 0)
            veil.sub = Kit.Text(veil, "small", { 0.78, 0.80, 0.84 }, "CENTER")
            veil.sub:SetPoint("CENTER", 0, -16)
            veil.sub:SetWidth(280)
            veil:RegisterForClicks("LeftButtonUp")
            veil:SetScript("OnClick", function() f:Resume() end)
            P.veil = veil
        end
        paintVeil()
        veil:Show()
    end
    local function stopCount()
        if counter then counter:Cancel() end
        counter, P.count = nil, nil
    end
    local function finish()
        stopCount()
        f.paused, P.why = false, nil
        away = 0
        if veil then veil:Hide() end
        local loop = theLoop()
        if loop and P.wasLooping then loop:Start() end
        P.wasLooping = nil
        if opts.onResume then opts.onResume() end
        sync()
    end
    local function tick()
        if not P.count then return end
        P.count = P.count - 1
        if P.count <= 0 then finish() else paintVeil() end
    end
    P._tick = tick

    function f:Pause(why)
        if P.count then
            stopCount()
            paintVeil()
            sync()
            return true
        end
        if self.paused or not f.pauseRunning() then return false end
        self.paused, P.why = true, why or "manual"
        local loop = theLoop()
        P.wasLooping = loop and loop:On() or false
        if loop then loop:Stop() end
        if opts.onPause then opts.onPause(P.why) end
        showVeil()
        sync()
        return true
    end
    -- f:Resume() honours the countdown; f:Resume(true) carries on at once
    function f:Resume(now)
        if not self.paused then return false end
        if P.count then
            if now then finish() end
            return true
        end
        if keyboardOnly() and Games.Fighting() then
            paintVeil()
            return false
        end
        local n = (not now) and tonumber(opts.countdown) or 0
        if n > 0 and f:IsVisible() then
            P.count = n
            paintVeil()
            counter = C_Timer.NewTicker(1, tick, n)
            sync()
        else
            finish()
        end
        return true
    end
    function f:TogglePause()
        if self.paused and not P.count then return self:Resume() end
        return self:Pause("manual")
    end
    -- called by the linked loop every frame it runs; true means "paused, skip this frame"
    f.pauseTick = function(raw)
        if raw >= 0.4 and f:Pause("gap") then return true end
        local limit = opts.mouseAway
        if limit then
            if f:IsMouseOver() or (opts.awayWhen and not opts.awayWhen()) then
                away = 0
            else
                away = away + raw
                if away >= limit then
                    away = 0
                    if f:Pause("away") then return true end
                end
            end
        end
        return false
    end
    f.pauseOnHide = function()
        if P.count then stopCount() paintVeil() sync() return end
        if not f.paused and f.pauseRunning() then f:Pause("hide") end
    end

    local sentinel = CreateFrame("Frame", nil, f)
    sentinel:SetSize(1, 1)
    sentinel:SetPoint("TOPLEFT")
    local function onShow()
        sentinel:RegisterEvent("PLAYER_REGEN_DISABLED")
        sentinel:RegisterEvent("PLAYER_REGEN_ENABLED")
        if f.paused then showVeil() end
        sync()
    end
    sentinel:SetScript("OnShow", onShow)
    sentinel:SetScript("OnHide", function()
        sentinel:UnregisterAllEvents()
        f.pauseOnHide()
    end)
    sentinel:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" and Games.CombatPauseOn() then
            if P.count then
                stopCount()
                sync()
            elseif not f.paused and f.pauseRunning() then
                f:Pause("combat")
            end
        end
        if veil and veil:IsShown() then paintVeil() end
    end)
    P.sentinel = sentinel
    theLoop()
    if opts.key ~= false and not f.keys then Games.Keys(f) end
    if f:IsVisible() then onShow() end
    return P
end

-- ---------------------------------------------------------------- Games.HeaderTools
-- local tools = Games.HeaderTools(f, { help = "How to play, in a line or two.", sound = "wyrm", pause = true })
--   help   a string, a list of lines, or a function to call on click. Shown as a tooltip on the "?".
--   sound  a Games.Sound key (the speaker flips that switch), or a table { On = fn, Set = fn(on) }.
--   pause  true adds the pause button; it calls f:TogglePause(), so make the window Games.Pausable.
--   endGame  { active = function() return true while a game is under way end,
--              finish = function() stop it and go back to the start; never scores it end,
--              ask = "End this game?" (or a function giving the question; nil means don't ask),
--              tip = "A line for the tooltip." (or a function giving one) }
--            adds the End game button. It is only there while active() says so. Games.EndGame(f)
--            does the same as a click; Games.EndGame(f, true) skips the question.
--   share { can = fn(), run = fn(), tip = "Share result to guild" }. Manual only, never on sync.
-- Keep sound next to close. Show match actions only where they make sense.
-- From the left: help, share, stop, pause, sound, close. Extra controls go before help.
-- tools:Add(texture, tip, onClick) puts one more icon button to the left of them and returns it.
-- tools.help / tools.sound / tools.pause are the buttons; tools:Sync() repaints them.
local function toolButton(parent, glyph, tip, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(22, 22)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(1, 1, 1, 0)
    b.icon = Kit.Glyph(b, glyph, 14, C.tab)
    b.icon:SetPoint("CENTER")
    b.glyph = glyph
    b.idle = native() and C.tab or C.muted
    function b:SetGlyph(name)
        if self.glyph == name then return end
        self.glyph = name
        Kit.SetGlyph(self.icon, name)
    end
    function b:Paint()
        local c = self.hot and (self.hover or C.white) or (self.lit and C.accent or self.idle)
        self.icon:SetVertexColor(c[1], c[2], c[3])
        self.bg:SetColorTexture(c[1], c[2], c[3], self.hot and .14 or self.lit and .09 or 0)
    end
    b.tip = tip
    b:SetScript("OnEnter", function(self)
        self.hot = true
        self:Paint()
        local title, body = self.tip, nil
        if type(title) == "function" then title, body = title(self) end
        if title then Kit.Tip(self, title, body, "ANCHOR_BOTTOMRIGHT") end
    end)
    b:SetScript("OnLeave", function(self)
        self.hot = false
        self:Paint()
        if GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self)
        if onClick then onClick(self) end
        if self.icon and self:IsVisible() then Games.Pop(self.icon, 1.11, .15) end
        if self.hot and self:IsVisible() and self:GetScript("OnEnter") then self:GetScript("OnEnter")(self) end
    end)
    b:HookScript("OnHide", function(self)
        if self.hot then
            self.hot = nil
            if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
            self:Paint()
        end
    end)
    b:Paint()
    return b
end
Games.ToolButton = toolButton

-- One quiet invitation at the screen edge. Reuse its buttons and release all
-- callbacks when it closes, even if a guild plays back-to-back rounds.
local sideNotice
function Games.SpectatorNotice(text, actions, lifetime, opts)
    local f = sideNotice
    if not f then
        f = FDJ.NewFrame("Frame", nil, UIParent)
        sideNotice = f
        f:Hide()
        f:SetFrameStrata("HIGH")
        f:SetSize(380, 100)
        local function resetPosition()
            FojjiCoreDB.spectatorNoticePos = nil
            f:ClearAllPoints()
            f:SetPoint("RIGHT", UIParent, "RIGHT", -24, 0)
        end
        local pos = FojjiCoreDB.spectatorNoticePos
        if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y)
        else resetPosition() end
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        local dragging
        f:SetScript("OnDragStart", function(self)
            dragging = true
            Kit.BeginDrag(self)
        end)
        f.OnMoved = function(self)
            dragging = nil
            local _, _, _, x, y = self:GetPoint(1)
            FojjiCoreDB.spectatorNoticePos = { x = x, y = y }
        end
        local function stopDrag()
            if dragging then Kit.EndDrag() end
        end
        f:SetScript("OnDragStop", stopDrag)
        Addon.FreeWindow(f, "FojjiCoreSpectatorNotice", resetPosition, { keepClamp = true })
        Kit.Fill(f, C.panel, .98)
        Kit.Edge(f, C.border)
        Kit.Line(f, "TOP", C.accent, .85)
        local icon = f:CreateTexture(nil, "ARTWORK")
        icon:SetSize(36, 36)
        icon:SetPoint("TOPLEFT", 12, -12)
        f.icon = icon
        local title = Kit.Text(f, "tiny", C.accent, "LEFT")
        title:SetPoint("TOPLEFT", 60, -11)
        f.title = title
        local body = Kit.Text(f, "small", C.text, "LEFT")
        body:SetPoint("TOPLEFT", 60, -29)
        body:SetWidth(290)
        body:SetWordWrap(true)
        f.body = body
        f.Dismiss = function() f:Hide() end
        local x = Games.ToolButton(f, "ui-close", "Dismiss", f.Dismiss)
        x.hover = SOFT_RED
        x:SetPoint("TOPRIGHT", -3, -3)
        f.buttons = {}
        f:SetScript("OnHide", function(self)
            stopDrag()
            self.actions = nil
        end)
    end
    f.actions = actions
    f.title:SetText(opts.title)
    f.icon:SetTexture(opts.icon)
    f.body:SetText(text)
    f:SetHeight(math.max(94, math.ceil(f.body:GetStringHeight() or 0) + 77))
    for i, action in ipairs(actions) do
        local b = f.buttons[i]
        if not b then
            b = Kit.Button(f, action[1], 114, 26, function()
                local fn = f.actions and f.actions[i] and f.actions[i][2]
                f:Hide()
                if fn then fn() end
            end, i == #actions and "primary" or nil)
            b:SetPoint("BOTTOMLEFT", 12 + (i - 1) * 121, 10)
            f.buttons[i] = b
        end
        b:SetLabel(action[1])
        b:SetWidth(114)
        b:Show()
    end
    for i = #actions + 1, #f.buttons do f.buttons[i]:Hide() end
    f:Show()
    C_Timer.After(lifetime or 20, function()
        if f.actions == actions then f:Hide() end
    end)
    return f
end

function Games.RefreshHeader(f)
    local tools = f and f.tools
    if not tools then return end
    if tools.endGame then tools.endGame:Sync() end
    if tools.share then tools.share:Sync() end
end

function Games.HeaderTools(f, opts)
    opts = opts or {}
    local tools = f.tools
    if tools then return tools end
    tools = { list = {}, close = f.close }
    f.tools = tools
    local head = f.head or f
    local compact = f:GetWidth() < 450
    local unit = compact and 22 or 26
    if f.close and not f.nativeChrome then
        local close = f.close
        close:SetSize(unit, unit)
        close:HookScript("OnEnter", function(self)
            local note
            if opts.closeTip then note = opts.closeTip()
            elseif f.leavesGroupOnClose then note = "Closing during a group game leaves the table."
            elseif f.endGame and f.endGame.active() then note = "Use Stop to end the game." end
            Kit.Tip(self, "Close", note, "ANCHOR_BOTTOMRIGHT")
        end)
        close:HookScript("OnLeave", function(self)
            if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
    end
    -- hidden buttons leave no gap: each one hangs off the nearest shown one to its right
    local function layout()
        local last
        for _, b in ipairs(tools.list) do
            if not b.away then
                b:ClearAllPoints()
                if last then
                    b:SetPoint("RIGHT", last, "LEFT", -2, 0)
                elseif f.nativeChrome or not f.close then
                    b:SetPoint("RIGHT", head, "RIGHT", -10, 0)
                else
                    b:SetPoint("RIGHT", f.close, "LEFT", -2, 0)
                end
                last = b
            end
        end
    end
    local function place(b)
        b:SetSize(unit, unit)
        Kit.Crisp(b.icon, b.glyph, 16)
        b.idle = C.tab
        b:Paint()
        tools.list[#tools.list + 1] = b
        layout()
        return b
    end
    if opts.sound then
        local snd = opts.sound
        if type(snd) == "string" then
            snd = Games.Sound(snd)
            if not snd.frame then snd.frame = f end
        end
        local b = place(toolButton(head, "gui-sound", function()
            return "Sound: " .. (snd.On() and "on" or "off"), (snd.On() and "Click to mute." or "Click to unmute.")
        end, function(self)
            snd.Set(not snd.On())
            self:Sync()
        end))
        function b:Sync()
            local on = snd.On()
            self.idle = on and C.tab or C.dim
            self:SetGlyph(on and "gui-sound" or "gui-mute")
            self:Paint()
        end
        tools.sound = b
        tools.snd = snd
    end
    if opts.pause then
        local b = place(toolButton(head, "gui-pause", function()
            if f.paused then return "Resume", f.pauseKey and "Or press P." or nil end
            return "Pause", f.pauseKey and "Or press P." or nil
        end, function() if f.TogglePause then f:TogglePause() end end))
        function b:Sync()
            self:SetGlyph(f.paused and "gui-play" or "gui-pause")
            self.lit = f.paused and true or false
            self:Paint()
        end
        tools.pause = b
    end
    if opts.endGame then
        local e = opts.endGame
        f.endGame = e
        local b = place(toolButton(head, "gui-stop", function()
            local body = e.tip
            if type(body) == "function" then body = body() end
            return "End game", body
        end, function() Games.EndGame(f) end))
        b.away = true
        b:Hide()
        function b:Sync()
            local away = not e.active()
            if away ~= self.away then
                self.away = away
                self:SetShown(not away)
                layout()
            end
        end
        b.hover = SOFT_RED
        tools.endGame = b
        layout()
    end
    if opts.share then
        local share = opts.share
        local function available()
            return f:IsShown() and IsInGuild and IsInGuild() and share.can() and true or false
        end
        local b = place(toolButton(head, "fc:icon-export", function()
            return share.tip or "Share result to guild", "Post this result in guild chat."
        end, function(self)
            if available() then share.run() end
            self:Sync()
        end))
        b.idle = GOLD
        b:Paint()
        function b:Sync()
            local away = not available()
            if self.away == away then return end
            self.away = away
            self:SetShown(not away)
            layout()
        end
        tools.share = b
        if FDJ.On then FDJ:On("PLAYER_GUILD_UPDATE", function() if f:IsShown() then b:Sync() end end) end
    end
    if opts.help then
        local help = opts.help
        local b = place(toolButton(head, "gui-help", type(help) ~= "function" and function()
            return "How to play", help
        end or "How to play", type(help) == "function" and help or nil))
        function b:Sync() end
        tools.help = b
    end
    function tools:Add(texture, tip, onClick)
        local b = place(toolButton(head, texture, tip, onClick))
        function b:Sync() end
        return b
    end
    function tools:Sync()
        for _, b in ipairs(self.list) do b:Sync() end
    end
    tools:Sync()
    -- the speaker can be flipped from the settings page while the window is closed
    local watcher = CreateFrame("Frame", nil, head)
    watcher:SetSize(1, 1)
    watcher:SetScript("OnShow", function() tools:Sync() end)
    tools.watcher = watcher
    -- Games start and stop in many places, so the End game button looks for itself a few times a
    -- second. Only while the window is open: closed, nothing of it is left running.
    if tools.endGame and not opts.endGame.manualSync then
        local wait, button = 0, tools.endGame
        local function watch(_, dt)
            wait = wait + dt
            if wait >= 0.25 then
                wait = 0
                button:Sync()
            end
        end
        f:HookScript("OnShow", function()
            button:Sync()
            watcher:SetScript("OnUpdate", watch)
        end)
        f:HookScript("OnHide", function() watcher:SetScript("OnUpdate", nil) end)
        if f:IsVisible() then watcher:SetScript("OnUpdate", watch) end
    end
    return tools
end

-- What a click on the End game button does. Asks first when the game says there is something to
-- lose (pausing the game while the question is up); sure = true skips the question.
function Games.EndGame(f, sure)
    local e = f and f.endGame
    if not (e and e.active()) then return false end
    local function go()
        if e.active() then e.finish() end
        local b = f.tools and f.tools.endGame
        if b then b:Sync() end
    end
    local text = not sure and e.ask or nil
    if type(text) == "function" then text = text() end
    if text then
        if f.Pause then f:Pause("manual") end
        Kit.Confirm(text, go)
    else
        go()
    end
    return true
end

-- ---------------------------------------------------------------- Games.Hud
-- local hud = Games.Hud(parent, { { "SCORE", "score", "LEFT" }, { "LEVEL", "level", "CENTER" }, { "LIVES", "lives", "RIGHT" } })
-- A 44px strip (you anchor it): small caption over a big value, on a dark plate so it reads on any
-- backdrop. Several blocks on one side line up next to each other.
--   hud:Set(key, value [, color])   only touches the text when the value changed (safe every frame)
--   hud:Pop(key)                    a little bounce on that value
--   hud.blocks[key].value / .label  the font strings, hud.plate the backing
function Games.Hud(parent, defs)
    local hud = CreateFrame("Frame", nil, parent)
    hud:SetHeight(44)
    hud.plate = hud:CreateTexture(nil, "BACKGROUND")
    hud.plate:SetAllPoints()
    hud.plate:SetColorTexture(PLATE[1], PLATE[2], PLATE[3], 0.85)
    hud.blocks = {}
    local used = { LEFT = 0, RIGHT = 0, CENTER = 0 }
    local STEP = 118
    for _, d in ipairs(defs or {}) do
        local side = d[3] or "LEFT"
        if not used[side] then side = "LEFT" end
        local n = used[side]
        used[side] = n + 1
        local x = side == "LEFT" and (14 + n * STEP) or side == "RIGHT" and -(14 + n * STEP) or (n == 0 and 0 or (n % 2 == 1 and 1 or -1) * math.ceil(n / 2) * STEP)
        local label = Kit.Text(hud, "tiny", C.muted, side)
        label:SetPoint("TOP" .. (side == "CENTER" and "" or side), hud, "TOP" .. (side == "CENTER" and "" or side), x, -3)
        label:SetText(d[1] or "")
        local value = Kit.Text(hud, "huge", C.white, side)
        value:SetPoint("BOTTOM" .. (side == "CENTER" and "" or side), hud, "BOTTOM" .. (side == "CENTER" and "" or side), x, 2)
        value:SetText("")
        hud.blocks[d[2]] = { label = label, value = value }
    end
    function hud:Set(key, text, color)
        local b = self.blocks[key]
        if not b then return end
        text = tostring(text == nil and "" or text)
        if b.shown ~= text then
            b.shown = text
            b.value:SetText(text)
        end
        if color and b.color ~= color then
            b.color = color
            b.value:SetTextColor(color[1], color[2], color[3])
        end
    end
    function hud:Pop(key)
        local b = self.blocks[key]
        if b then Games.Pop(b.value) end
    end
    return hud
end

-- ---------------------------------------------------------------- Games.Pop
-- Games.Pop(region [, scale, seconds]) plays a quick grow-and-settle on a frame, texture or text.
-- The animation is made once per region and reused.
function Games.Pop(region, scale, seconds)
    if not Games.Motion() then return end
    if not (region and region.CreateAnimationGroup) then return end
    local g = region.gamesPop
    if not g then
        g = region:CreateAnimationGroup()
        g.up = g:CreateAnimation("Scale")
        g.up:SetOrder(1)
        g.down = g:CreateAnimation("Scale")
        g.down:SetOrder(2)
        region.gamesPop = g
    end
    scale, seconds = scale or 1.25, seconds or 0.18
    if g.scale ~= scale or g.seconds ~= seconds then
        g.scale, g.seconds = scale, seconds
        if g.up.SetScaleFrom then
            g.up:SetScaleFrom(1, 1) g.up:SetScaleTo(scale, scale)
            g.down:SetScaleFrom(scale, scale) g.down:SetScaleTo(1, 1)
        else
            g.up:SetScale(scale, scale)
            g.down:SetScale(1 / scale, 1 / scale)
        end
        g.up:SetDuration(seconds * 0.4)
        g.down:SetDuration(seconds * 0.6)
        if g.down.SetSmoothing then g.down:SetSmoothing("OUT") end
    end
    if g:IsPlaying() then g:Stop() end
    g:Play()
    return g
end

-- ---------------------------------------------------------------- Games.Panel and Games.Chip
-- Games.Panel(frame [, tone]) gives a side panel or card its backing in the current look.
--   tone: nil (the usual field colour), "dark" (a near-black plate for text over art), "raised".
-- Never draw a window border by hand; use this.
function Games.Panel(frame, tone)
    if frame.gamesPanel then return frame end
    frame.gamesPanel = true
    if tone == "dark" then
        frame.fill = frame:CreateTexture(nil, "BACKGROUND")
        frame.fill:SetAllPoints()
        frame.fill:SetColorTexture(PLATE[1], PLATE[2], PLATE[3], 0.88)
    else
        frame.fill = Kit.Fill(frame, tone == "raised" and C.panel or C.field, 0.96)
    end
    Kit.Edge(frame, C.borderDim)
    if native() and Addon.Skin.Panel then Addon.Skin.Panel(frame) end
    return frame
end

-- local chip = Games.Chip(parent, w, h): a small dark plate with a 1px edge and centred text.
--   chip.text (font string)   chip:SetEdge(r, g, b [, a])   chip:SetFill(r, g, b [, a])
-- Looks the same in both looks. It is a plain Frame; turn the mouse on yourself for tooltips.
function Games.Chip(parent, w, h)
    local chip = CreateFrame("Frame", nil, parent)
    chip:SetSize(w or 36, h or 20)
    chip.fill = chip:CreateTexture(nil, "BACKGROUND")
    chip.fill:SetAllPoints()
    chip.fill:SetColorTexture(PLATE[1], PLATE[2], PLATE[3], 0.92)
    chip.lines = {}
    for i = 1, 4 do
        local t = chip:CreateTexture(nil, "BORDER")
        t:SetColorTexture(1, 1, 1, 1)
        chip.lines[i] = t
    end
    local l = chip.lines
    l[1]:SetPoint("TOPLEFT") l[1]:SetPoint("TOPRIGHT")
    l[2]:SetPoint("BOTTOMLEFT") l[2]:SetPoint("BOTTOMRIGHT")
    Addon.UIKit.Edges(l[1], l[2], l[3], l[4])
    function chip:SetEdge(r, g, b, a)
        for i = 1, 4 do self.lines[i]:SetVertexColor(r, g, b, a or 1) end
    end
    function chip:SetFill(r, g, b, a) self.fill:SetColorTexture(r, g, b, a or 0.92) end
    chip:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
    chip.text = Kit.Text(chip, 11, C.white, "CENTER")
    chip.text:SetPoint("CENTER", 0, 0)
    return chip
end

-- ---------------------------------------------------------------- Games.ResultCard
-- local card = Games.ResultCard(parent)      -- parent is the playfield; nothing is built until Open
-- card:Open{ title = "You win!", tone = "win" | "lose" | nil, big = "12,400",
--            lines = { "Level 7", "Time 3:12" },        -- up to three
--            stars = 2,                                 -- 0 to 3, leave out for none
--            best = true or "New best!",                -- a small ribbon
--            buttons = { { "Menu", fn }, { "Play again", fn } } }   -- up to three, the last is the main one
-- card:Close()   card:IsOpen()
-- A click on a button closes the card and then calls its function.
function Games.ResultCard(parent)
    local card = { parent = parent }
    local scrim
    local function build()
        scrim = CreateFrame("Frame", nil, parent)
        scrim:SetAllPoints(parent)
        scrim:SetFrameLevel(math.min(parent:GetFrameLevel() + 70, 9000))
        scrim:EnableMouse(true)
        local shade = scrim:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        shade:SetColorTexture(0, 0, 0, 0.45)
        local box = CreateFrame("Frame", nil, scrim)
        box:SetSize(300, 190)
        box:SetPoint("CENTER")
        box.fill = box:CreateTexture(nil, "BACKGROUND")
        box.fill:SetAllPoints()
        box.fill:SetColorTexture(C.frame[1], C.frame[2], C.frame[3], 0.96)
        box.lines = {}
        for i = 1, 4 do
            local t = box:CreateTexture(nil, "BORDER")
            t:SetColorTexture(1, 1, 1, 1)
            box.lines[i] = t
        end
        local l = box.lines
        l[1]:SetPoint("TOPLEFT") l[1]:SetPoint("TOPRIGHT")
        l[2]:SetPoint("BOTTOMLEFT") l[2]:SetPoint("BOTTOMRIGHT")
        Addon.UIKit.Edges(l[1], l[2], l[3], l[4])
        box.wash = box:CreateTexture(nil, "BACKGROUND", nil, 1)
        box.wash:SetPoint("TOPLEFT", 1, -1)
        box.wash:SetPoint("TOPRIGHT", -1, -1)
        box.wash:SetHeight(84)
        box.divider = box:CreateTexture(nil, "BORDER")
        box.divider:SetPoint("BOTTOMLEFT", 12, 49)
        box.divider:SetPoint("BOTTOMRIGHT", -12, 49)
        Addon.UIKit.PixelLine(box.divider)
        box.divider:SetColorTexture(1, 1, 1, 0.09)
        box.title = Kit.Text(box, "huge", C.white, "CENTER")
        box.big = Kit.Text(box, 28, GOLD, "CENTER")
        box.rows = {}
        for i = 1, 3 do
            box.rows[i] = Kit.Text(box, "small", { 0.82, 0.84, 0.88 }, "CENTER")
            box.rows[i]:SetWidth(270)
        end
        box.stars = {}
        for i = 1, 3 do
            local s = box:CreateTexture(nil, "ARTWORK")
            s:SetTexture(MEDIA .. "gui-star", nil, nil, "TRILINEAR")
            s:SetSize(26, 26)
            box.stars[i] = s
        end
        box.ribbon = Games.Chip(box, 92, 20)
        box.ribbon:SetEdge(GOLD[1], GOLD[2], GOLD[3], 1)
        box.ribbon.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        box.ribbon:SetPoint("TOP", box, "TOP", 0, 10)
        box.ribbon.mark = Kit.Glyph(box.ribbon, "da-i-crown", 13, GOLD, "OVERLAY")
        box.ribbon.mark:SetPoint("LEFT", 7, 0)
        box.ribbon.text:ClearAllPoints()
        box.ribbon.text:SetPoint("CENTER", 8, 0)
        box.buttons = {}
        for i = 1, 3 do
            local b
            b = Kit.Button(box, "", 86, 26, function()
                local fn = b.onPick
                card:Close()
                if fn then fn() end
            end, i == 1 and "primary" or nil)
            box.buttons[i] = b
        end
        box.anim = box:CreateAnimationGroup()
        local grow = box.anim:CreateAnimation("Scale")
        if grow.SetScaleFrom then grow:SetScaleFrom(0.9, 0.9) grow:SetScaleTo(1, 1) else grow:SetScale(1.1, 1.1) end
        grow:SetDuration(0.18)
        if grow.SetSmoothing then grow:SetSmoothing("OUT") end
        local fade = box.anim:CreateAnimation("Alpha")
        fade:SetFromAlpha(0)
        fade:SetToAlpha(1)
        fade:SetDuration(0.18)
        scrim.box = box
        scrim:Hide()
        card.frame, card.box = scrim, box
    end
    function card:Open(spec)
        spec = spec or {}
        if not scrim then build() end
        local box = scrim.box
        local tone = spec.tone == "win" and GOLD or spec.tone == "lose" and SOFT_RED or C.accent
        local host = parent
        while host and not host.dressed do host = host:GetParent() end
        local theme = host and Games.Themes[host.dressed]
        if not spec.tone and theme then tone = theme.accent or tone end
        tintTop(box.wash, tone, 0.17)
        for i = 1, 4 do box.lines[i]:SetVertexColor(tone[1], tone[2], tone[3], i == 1 and 1 or 0.32) end
        local y = spec.best and -23 or -17
        box.title:ClearAllPoints()
        box.title:SetPoint("TOP", 0, y)
        Games.Stage.Fit(box.title, Addon.Tr(spec.title or ""), 21, 276, 15)
        y = y - 30
        local stars = tonumber(spec.stars)
        for i = 1, 3 do
            local s = box.stars[i]
            s:SetShown(stars ~= nil)
            if stars then
                s:ClearAllPoints()
                local size = i == 2 and 29 or 23
                s:SetSize(size, size)
                s:SetPoint("TOP", box, "TOP", (i - 2) * 32, y - (i == 2 and 0 or 5))
                if i <= stars then s:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1) else s:SetVertexColor(0.30, 0.31, 0.34, 1) end
            end
        end
        if stars then y = y - 35 end
        box.big:ClearAllPoints()
        box.big:SetPoint("TOP", 0, y)
        Games.Stage.Fit(box.big, spec.big ~= nil and tostring(spec.big) or "", 28, 270, 16)
        if spec.big ~= nil then y = y - 36 end
        for i = 1, 3 do
            local row, text = box.rows[i], spec.lines and spec.lines[i]
            row:ClearAllPoints()
            row:SetPoint("TOP", 0, y)
            Games.Stage.Fit(row, text and Addon.Tr(tostring(text)) or "", 12, 270, 11)
            row:SetWordWrap(true)
            if text and text ~= "" then y = y - math.max(17, math.ceil(row:GetStringHeight() + 3)) end
        end
        box.ribbon:SetShown(spec.best and true or false)
        if spec.best then
            box.ribbon.text:SetText(type(spec.best) == "string" and spec.best or "New best!")
            box.ribbon:SetWidth(math.max(94, math.ceil(Addon.UIKit.FullWidth(box.ribbon.text)) + 34))
        end
        local defs = spec.buttons or {}
        local n = math.min(#defs, 3)
        if n == 0 then defs, n = { { "Close" } }, 1 end
        local gap = 8
        local base = n == 1 and 140 or n == 2 and 128 or 86
        local total = (n - 1) * gap
        -- the main button is the last one given and sits on the right
        for i = 1, 3 do
            local b = box.buttons[i]
            local d = i <= n and defs[n - i + 1] or nil
            if d then
                b:SetLabel(d[1] or "")
                b:SetWidth(math.max(base, math.ceil(Addon.UIKit.FullWidth(b.label)) + 20))
                total = total + b:GetWidth()
                b.onPick = d[2]
                b:Show()
            else
                b.onPick = nil
                b:Hide()
            end
        end
        local x = total / 2
        for i = 1, n do
            local b = box.buttons[i]
            b:ClearAllPoints()
            b:SetPoint("BOTTOMRIGHT", box, "BOTTOM", x, 12)
            x = x - b:GetWidth() - gap
        end
        box:SetWidth(math.max(300, total + 24))
        box:SetHeight(math.max(126, -y + 60))
        scrim:Show()
        if box.anim:IsPlaying() then box.anim:Stop() end
        if Games.Motion() then
            box.anim:Play()
            if spec.best or spec.tone == "win" then
                Games.Glint(spec.best and box.ribbon.text or stars and stars > 0 and box.stars[math.min(3, stars)] or box.title, "gold", 51, true)
            end
        end
        self.open = true
    end
    function card:Close()
        self.open = false
        if scrim then
            if scrim.box.anim:IsPlaying() then scrim.box.anim:Stop() end
            scrim:Hide()
        end
    end
    function card:IsOpen() return self.open == true end
    return card
end
