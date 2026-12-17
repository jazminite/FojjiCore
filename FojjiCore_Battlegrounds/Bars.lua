local Addon = FojjiCoreNS
local BG = Addon and Addon.BG
if not BG then return end
local K = Addon.UIKit
local Ask = BG.Ask

-- A small stack of timer bars that is only there while one of them runs: the queue, the time left to
-- enter, the spirit healer's next wave, flags coming back, and the countdown to the start.
local Bars = { list = {}, by = {}, rows = {} }
BG.Bars = Bars
local ROW, GAP, TEXT, ICON = 26, -1, 11, 20
local LEFT = 4 + ICON + 2 + 7   -- where the name starts: past the framed icon
-- colour per kind (false: the theme accent), and a small game icon for each
local SHADE = { queue = false, enter = { 1.00, 0.80, 0.25 }, spirit = { 0.45, 0.78, 1.00 }, flag = { 0.42, 0.86, 0.52 }, start = false }
local ICONS = {
    queue = "Interface\\Icons\\INV_Misc_PocketWatch_01", enter = "Interface\\Icons\\Ability_Warrior_BattleShout",
    spirit = "Interface\\Icons\\Spell_Holy_Resurrection", flag = "Interface\\Icons\\INV_BannerPVP_02",
    start = "Interface\\Icons\\Ability_DualWield",
}

-- b: label, kind, and either ends (+ total) to count down or began (+ estimate) to count up.
function Bars.Set(key, b)
    local old = Bars.by[key]
    if old then
        for k, v in pairs(b) do old[k] = v end
        if old.estimate and not b.estimate then old.estimate = nil end
        return old
    end
    b.key = key
    Bars.by[key] = b
    Bars.list[#Bars.list + 1] = b
    Bars.changed = true
    if BG.Wake then BG.Wake() end
    return b
end

function Bars.Drop(key)
    local b = Bars.by[key]
    if not b then return end
    Bars.by[key] = nil
    for i, x in ipairs(Bars.list) do if x == b then table.remove(Bars.list, i) break end end
    Bars.changed = true
end

function Bars.Any() return #Bars.list > 0 end

---------------------------------------------------------------- what the game says is running
local warned = {}
local function queues(db, inside)
    local max = Ask(GetMaxBattlefieldID) or 3
    for i = 1, math.min(8, type(max) == "number" and max or 3) do
        local status, name = Ask(GetBattlefieldStatus, i)
        name = type(name) == "string" and BG.Plain(name) and name or "Battleground"
        local qk, ek = "queue" .. i, "enter" .. i
        if status == "confirm" and db.enterBar then
            Bars.Drop(qk)
            local left = Ask(GetBattlefieldPortExpiration, i)
            if type(left) == "number" and left > 0 then
                local b = Bars.by[ek]
                local now = GetTime()
                if not b then
                    b = Bars.Set(ek, { kind = "enter", label = "Enter " .. name, name = name, bg = BG.KeyFor and BG.KeyFor(name), index = i, total = left, ends = now + left })
                    warned[i] = nil
                end
                b.ends = now + left
                if left <= 10 and not warned[i] then
                    warned[i] = true
                    if db.enterSound and PlaySound then pcall(PlaySound, type(SOUNDKIT) == "table" and SOUNDKIT.MAP_PING or 3175, "Master") end
                end
            end
        elseif status == "queued" and db.queueBar and not inside then
            Bars.Drop(ek)
            local waited = Ask(GetBattlefieldTimeWaited, i)
            if type(waited) == "number" then
                local est = Ask(GetBattlefieldEstimatedWaitTime, i)
                Bars.Set(qk, { kind = "queue", label = name, bg = BG.KeyFor and BG.KeyFor(name), index = i, began = GetTime() - waited / 1000,
                    estimate = type(est) == "number" and est > 0 and est / 1000 or nil })
            end
        else
            Bars.Drop(qk) Bars.Drop(ek)
            warned[i] = nil
        end
    end
end

-- The game's own countdown to the start, in the middle of the screen: hidden while our bar shows
-- the same thing (ours is the accurate one). Only faded out, so nothing of the game's is changed.
local gameHidden = false
local function gameCountdown(hide)
    if not hide and not gameHidden then return end
    gameHidden = hide
    local T = _G.TimerTracker
    if not (T and type(T.timerList) == "table") then return end
    for _, t in ipairs(T.timerList) do
        if type(t) == "table" and t.SetAlpha then pcall(t.SetAlpha, t, hide and 0 or 1) end
    end
end
Bars.GameCountdown = gameCountdown
-- straight away when the game starts its countdown, so it doesn't flash up first
if _G.TimerTracker and _G.TimerTracker.HookScript then
    _G.TimerTracker:HookScript("OnEvent", function(_, event)
        if event ~= "START_TIMER" or not BG.state then return end
        local db = BG.Cfg()
        if db.bars and db.startBar and db.hideGameStart then gameCountdown(true) end
    end)
end

function Bars.Read(now)
    local db = BG.Cfg()
    -- the queue bars work whether or not the windows inside battlegrounds are on
    if not db.bars then
        gameCountdown(false)
        for i = #Bars.list, 1, -1 do Bars.Drop(Bars.list[i].key) end
        Bars.sample = nil
        return
    end
    if Bars.sample then return end
    local S = BG.state
    -- turned back on during the preview: the sample bars come back
    if S and S.preview then Bars.Sample(true) return end
    queues(db, S ~= nil)
    -- the spirit healer
    local wave = db.spiritBar and S and Ask(UnitIsDeadOrGhost, "player") == true and Ask(GetAreaSpiritHealerTime)
    if type(wave) == "number" and wave > 0 then
        Bars.Set("spirit", { kind = "spirit", label = "Spirit healer", total = math.max(30, wave), ends = now + wave })
    else
        Bars.Drop("spirit")
    end
    -- flags coming back after a capture
    if S and db.flagBar and S.flagBackAt and S.flagBackAt + (S.def.flagResetSpan or 0) > now - 1 then
        local total, known = BG.Match.FlagTime()
        Bars.Set("flag", { kind = "flag", label = S.def.flag == "one" and "Flag returns" or "Flags return", total = total, ends = S.flagBackAt, rough = not known })
    else
        Bars.Drop("flag")
    end
    -- the gates
    if S and db.startBar and S.startAt and not S.begun and S.startAt > now - 1 then
        Bars.Set("start", { kind = "start", label = "Battle begins", total = S.startTotal or 120, ends = S.startAt })
        gameCountdown(db.hideGameStart and true or false)
    else
        Bars.Drop("start")
        gameCountdown(false)
    end
end

---------------------------------------------------------------- the stack
local function build()
    local f = CreateFrame("Frame", "FojjiCoreBattlegroundBars", UIParent)
    Bars.frame = f
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:Hide()
    -- the fills run down every frame, so they move smoothly; the text and the rest keep to the
    -- addon's slower tick. Only bars with an end time move, and only while the bars are shown.
    f:SetScript("OnUpdate", function()
        local now, span = GetTime(), Bars.Width() - ICON - 8
        for i, b in ipairs(Bars.list) do
            local r = Bars.rows[i]
            local part
            if b.ends then
                if b.total and b.total > 0 then part = (b.ends - now) / b.total end
            elseif b.estimate and b.estimate > 0 then
                part = (now - (b.began or now)) / b.estimate
            end
            if r and r.bar == b and part then
                -- only when it has moved far enough to see: a long queue bar creeps along
                local w = math.max(0.5, span * math.max(0, math.min(1, part)))
                if not r.fillW or w - r.fillW >= 0.2 or r.fillW - w >= 0.2 then
                    r.fillW = w
                    r.fill:SetWidth(w)
                end
            end
        end
    end)
end

-- the bars drag the whole stack with them
local function dragStart()
    local f = Bars.frame
    if not f or (Addon.Movers and Addon.Movers.IsActive()) then return end
    f.dragging = true
    f:StartMoving()
end
local function dragStop()
    local f = Bars.frame
    if not (f and f.dragging) then return end
    f.dragging = nil
    f:StopMovingOrSizing()
    if f.SetUserPlaced then pcall(f.SetUserPlaced, f, false) end
    if BG.Dragged then BG.Dragged("bars", f) end
end

-- Right-click on a bar: which bars there are, their width, and hiding them.
function Bars.MenuItems()
    return {
        { head = "Timer bars" },
        BG.Switch("Queue", "queueBar"),
        BG.Switch("Time left to enter", "enterBar"),
        BG.Switch("Sound at 10 seconds", "enterSound"),
        BG.Switch("Spirit healer", "spiritBar"),
        BG.Switch("Flags returning", "flagBar"),
        BG.Switch("Start of the battle", "startBar"),
        BG.Switch("Hide the game's countdown", "hideGameStart"),
        { head = "Width" },
        BG.Choice("Narrow", "barWidth", 180),
        BG.Choice("Normal", "barWidth", 210),
        BG.Choice("Wide", "barWidth", 260),
        { head = "More" },
        BG.SettingsItem(),
        BG.HideItem("Hide the timer bars", "bars", "The timer bars are"),
    }
end



local function row(i)
    local r = Bars.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, Bars.frame)
    r:SetHeight(ROW)
    r:EnableMouse(true)
    r:RegisterForDrag("LeftButton")
    r:SetScript("OnDragStart", dragStart)
    r:SetScript("OnDragStop", dragStop)
    r:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then BG.Menu(self, Bars.MenuItems(), 200) end
    end)
    -- a plain solid bar: a dark track, the icon in a fine dark frame, and a solid fill in the
    -- bar's colour that runs down with the time
    K.Surface(r, "frame", 0.94, "borderDim", 1)
    r.ring = r:CreateTexture(nil, "ARTWORK", nil, 1)
    r.ring:SetTexture(K.WHITE)
    r.ring:SetVertexColor(0, 0, 0, 0.9)
    r.ring:SetSize(ICON + 2, ICON + 2)
    r.ring:SetPoint("LEFT", 3, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK", nil, 2)
    r.icon:SetSize(ICON, ICON)
    r.icon:SetPoint("CENTER", r.ring, "CENTER")
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.track = r:CreateTexture(nil, "BORDER", nil, 1)
    r.track:SetTexture(K.WHITE)
    r.track:SetVertexColor(0, 0, 0, 0.35)
    r.track:SetPoint("TOPLEFT", ICON + 6, -2)
    r.track:SetPoint("BOTTOMRIGHT", -2, 2)
    r.fill = r:CreateTexture(nil, "BORDER", nil, 2)
    r.fill:SetTexture(K.WHITE)
    r.fill:SetPoint("TOPLEFT", r.track, "TOPLEFT")
    r.fill:SetPoint("BOTTOMLEFT", r.track, "BOTTOMLEFT")
    r.time = Addon.BG.T(r, TEXT, "white", "RIGHT", true)
    r.time:SetPoint("RIGHT", -8, 0)
    -- the name sits between the icon and the time, on the row itself so it can't be lost
    r.label = Addon.BG.T(r, TEXT, "white", "LEFT", true)
    r.label:SetPoint("LEFT", r, "LEFT", LEFT, 0)
    Bars.rows[i] = r
    return r
end

function Bars.Reset()
    if Bars.frame then Bars.frame:Hide() end
    Bars.frame, Bars.rows, Bars.changed = nil, {}, true
end

function Bars.Width() return BG.Cfg().barWidth or 210 end

function Bars.Tick(now)
    if not Bars.Any() then
        if Bars.frame and Bars.frame:IsShown() then Bars.frame:Hide() end
        Bars.changed = nil
        return
    end
    if not Bars.frame then build() end
    local f = Bars.frame
    local w = Bars.Width()
    for i = #Bars.list, 1, -1 do
        local b = Bars.list[i]
        if b.ends and now > b.ends + (b.kind == "flag" and 8 or 0.6) and not Bars.sample then Bars.Drop(b.key) end
    end
    local n = #Bars.list
    if n == 0 then f:Hide() return end
    if Bars.changed or f.w ~= w then
        f.w = w
        f:SetSize(w, n * ROW + (n - 1) * GAP)
        for i = 1, n do
            local r = row(i)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(i - 1) * (ROW + GAP))
            r:SetPoint("TOPRIGHT", 0, -(i - 1) * (ROW + GAP))
            r:Show()
        end
        for i = n + 1, #Bars.rows do Bars.rows[i]:Hide() end
        Bars.changed = nil
        if BG.Place then BG.Place("bars") end
    end
    for i = 1, n do
        local b, r = Bars.list[i], Bars.rows[i]
        local text, part, shown
        if b.ends then
            local left = math.max(0, b.ends - now)
            text = (b.rough and "~" or "") .. BG.Clock(left)
            part = b.total and b.total > 0 and left / b.total or 0
        else
            local waited = math.max(0, now - (b.began or now))
            if b.estimate then
                text = K.PickFit(w * 0.5, TEXT, BG.Clock(waited) .. " / " .. BG.Clock(b.estimate), BG.Clock(waited))
                shown = text:gsub(" / ", "|cffb4b4b4 / ", 1) .. "|r"
                part = waited / b.estimate
            else
                text, part = BG.Clock(waited), 0
            end
        end
        part = math.max(0, math.min(1, part))
        r.time:SetText(shown or text)
        r.bar = b
        -- the label gets what the time leaves (measured on a stand-in of the same shape, so it doesn't jitter)
        local shape = text:gsub("%d", "0")
        if r.shown ~= b.label or r.forW ~= w or r.shape ~= shape or r.font ~= K.FONT then
            r.shown, r.forW, r.shape, r.font = b.label, w, shape, K.FONT
            local room = w - LEFT - 6 - K.TextWidth(shape, TEXT) - 8
            -- "Enter Arathi Basin", then just the battleground, before anything is cut
            local fit = b.name and K.PickFit(room, TEXT, b.label, b.name) or ""
            if fit == "" or K.TextWidth(fit, TEXT) > room then fit = BG.Fit(b.name or b.label, TEXT, room) end
            -- never blank: if measuring went wrong, show the name anyway
            r.label:SetText(fit ~= "" and fit or tostring(b.label or ""))
        end
        local c = SHADE[b.kind]
        local cr, cg, cb
        if c then cr, cg, cb = c[1], c[2], c[3] else cr, cg, cb = K.C("accent") end
        local span = math.max(0.5, (w - ICON - 8) * part)
        -- a queue or an entry shows its battleground's Mark of Honor
        local icon = ((b.kind == "queue" or b.kind == "enter") and BG.MarkIcon and BG.MarkIcon(b.bg)) or ICONS[b.kind] or ICONS.queue
        if r.iconPath ~= icon then r.iconPath = icon r.icon:SetTexture(icon) end
        if r.tint ~= cr + cg * 10 + cb * 100 then
            r.tint = cr + cg * 10 + cb * 100
            r.fill:SetVertexColor(cr, cg, cb, 0.55)
        end
        r.fill:SetWidth(span)
        r.fillW = span
        r.time:SetTextColor(1, 1, 1, 1)
        if b.kind == "enter" and b.ends and b.ends - now <= 10 then r.time:SetTextColor(1, 0.45, 0.4, 1) end
    end
    if not f:IsShown() then f:Show() end
end

-- Sample bars, for the preview.
function Bars.Sample(on)
    for i = #Bars.list, 1, -1 do Bars.Drop(Bars.list[i].key) end
    Bars.sample = on or nil
    if not on then return end
    local now = GetTime()
    Bars.Set("s1", { kind = "queue", label = "Arathi Basin", bg = "AB", began = now - 95, estimate = 240 })
    Bars.Set("s2", { kind = "enter", label = "Enter Warsong Gulch", name = "Warsong Gulch", bg = "WSG", total = 80, ends = now + 54 })
    Bars.Set("s3", { kind = "spirit", label = "Spirit healer", total = 30, ends = now + 17 })
    Bars.Set("s4", { kind = "flag", label = "Flags return", total = 12, ends = now + 8, rough = true })
    Bars.Set("s5", { kind = "start", label = "Battle begins", total = 120, ends = now + 46 })
end
