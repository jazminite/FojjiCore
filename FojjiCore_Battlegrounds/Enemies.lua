local Addon = FojjiCoreNS
local BG = Addon and Addon.BG
if not BG then return end
local K = Addon.UIKit
local Ask, plain = BG.Ask, BG.Plain
local M = BG.Match

-- The enemy team beside the map, and the watch that finds which of your units (your target, a
-- nameplate...) shows which enemy, so their health can be drawn.
local E = { unitOf = {}, keyOf = {}, seen = {}, order = {}, names = {}, plates = {}, rows = {}, buttons = {}, last = {}, drawnFrom = {} }
BG.Enemies = E
local ROW, HEAD, NAME, PCT = 18, BG.HEAD, 11, 10

---------------------------------------------------------------- health
-- "0%" to "100%", written once: a row's health is drawn several times a second
local PCT_TEXT = {}
for p = 0, 100 do PCT_TEXT[p] = p .. "%" end
-- Health can be secret: the bar and the text are given it unread, and show it all the same.
local EASE = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
local function setValue(bar, v, unit)
    -- eased while the same unit is drawn, so a coarse update glides; a new unit is drawn at once
    if EASE and bar.fcUnit == unit and pcall(bar.SetValue, bar, v, EASE) then return true end
    bar.fcUnit = unit
    return pcall(bar.SetValue, bar, v)
end
function BG.PaintHealth(bar, pct, unit)
    local okH, hp = pcall(UnitHealth, unit)
    local okM, max = pcall(UnitHealthMax, unit)
    if not (okH and okM) then return false end
    if not (pcall(bar.SetMinMaxValues, bar, 0, max) and setValue(bar, hp, unit)) then return false end
    local shown, p = false, nil
    if plain(hp) and plain(max) then
        if type(hp) == "number" and type(max) == "number" and max > 0 then
            p = math.floor(hp / max * 100 + 0.5)
            pct:SetText(PCT_TEXT[p] or (p .. "%"))
            shown = true
        end
    elseif UnitHealthPercent then
        local curve = CurveConstants and CurveConstants.ScaleTo100
        local ok, v = pcall(UnitHealthPercent, unit, false, curve)
        if ok then p = v shown = pcall(pct.SetFormattedText, pct, "%d%%", v) end
    end
    if not shown then pct:SetText("") end
    return true, hp, max, shown and p or nil
end

-- the last health seen for someone, drawn again (faded) while they're out of sight. Values that are
-- secret are only handed back to the bar and text, never read.
function BG.RepaintHealth(bar, pct, last)
    if not last then return false end
    bar.fcUnit = nil
    if not (pcall(bar.SetMinMaxValues, bar, 0, last.max) and pcall(bar.SetValue, bar, last.hp)) then return false end
    if last.p == nil or not pcall(pct.SetFormattedText, pct, "%d%%", last.p) then pct:SetText("") end
    return true
end

function BG.HealthBar(parent)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(K.WHITE)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    return bar
end

---------------------------------------------------------------- the watch
-- Several units can show the same enemy. Only your own are used (target, focus, nameplates, mouseover,
-- and the game's own flag carrier units): what a team mate has targeted holds old health.
local function rank(unit)
    if unit == "target" then return 6 end
    if unit == "focus" or unit:sub(1, 9) == "nameplate" then return 5 end
    if unit == "mouseover" or unit:sub(1, 5) == "arena" then return 4 end
    return 1
end
E.Rank = rank

-- /fc bg debug: every change in who is read from which unit, printed as it happens
local function said(v)
    if issecretvalue ~= nil and issecretvalue(v) == true then return "secret" end
    return tostring(v)
end
function E.Trace(fmt, ...)
    if not BG.debug then return end
    Addon.Print(("|cff8a8f98%s|r " .. fmt):format(date("%H:%M:%S"), ...))
end
local function nameOf(unit)
    local ok, n, sur = pcall(UnitName, unit)
    if not ok then return "error" end
    return said(n) .. " / " .. said(sur)
end
E.NameOf = nameOf

local function best(key)
    local pick, r = E.unitOf[key], -1
    if pick and E.keyOf[pick] == key then r = rank(pick) else pick = nil end
    for unit, k in pairs(E.keyOf) do
        if k == key and rank(unit) > r then pick, r = unit, rank(unit) end
    end
    return pick
end

local function drop(unit)
    local key = E.keyOf[unit]
    if not key then return end
    E.keyOf[unit] = nil
    E.Trace("%s no longer %s (now %s)", unit, key, nameOf(unit))
    if E.unitOf[key] == unit then
        E.unitOf[key] = best(key)
        E.Trace("%s now read from %s", key, tostring(E.unitOf[key]))
    end
    local S = BG.state
    local g = S and key:sub(1, 1) == "!" and S.generals[key:sub(2)]
    if g and g.unit == unit then g.unit = nil end
    E.dirty = true
end

local function general(S, unit)
    local list = S.def.generals
    if not list then return nil end
    local guid = Ask(UnitGUID, unit)
    if type(guid) == "string" then
        local kind, _, _, _, _, id = strsplit("-", guid)
        if kind == "Player" then return nil end
        id = tonumber(id)
        if id then
            for _, g in ipairs(list) do if g.npc == id then return g end end
            return nil
        end
    end
    local name = BG.Lower(Ask(UnitName, unit))
    if name ~= "" then
        for _, g in ipairs(list) do if name:find(g.name:lower(), 1, true) then return g end end
    end
    return nil
end

function E.Resolve(unit, now)
    local S = BG.state
    if not S or S.preview or type(unit) ~= "string" then return end
    if Ask(UnitExists, unit) ~= true then drop(unit) return end
    local g = general(S, unit)
    if g then
        local was = S.generals[g.key]
        S.generals[g.key] = { unit = unit, at = now }
        if was and was.unit and was.unit ~= unit then E.keyOf[was.unit] = nil end
        E.keyOf[unit] = "!" .. g.key
        E.dirty = true
        return
    end
    if rank(unit) == 1 then drop(unit) return end
    local key = BG.UnitKeyIn(unit, S.foes)
    if key and unit:sub(1, 5) == "arena" then M.SeenCarrier(key) end
    if key and S.foes and S.foes[key] then
        if E.keyOf[unit] ~= key then
            drop(unit)
            E.Trace("%s is %s (read %s)", unit, key, nameOf(unit))
        end
        E.keyOf[unit], E.seen[key] = key, now
        local was = E.unitOf[key]
        E.unitOf[key] = best(key)
        if E.unitOf[key] ~= was then E.Trace("%s now read from %s", key, tostring(E.unitOf[key])) end
        E.dirty = true
    else
        drop(unit)
    end
end

local FIXED = { "arena1", "arena2", "target", "focus", "mouseover" }
-- Once a second: nameplates up before we listened, and a check that every unit still shows who it did.
function E.Sweep(now)
    local S = BG.state
    if not S or S.preview then return end
    if not (S.def.enemies or S.def.generals) then return end
    for _, unit in ipairs(FIXED) do E.Resolve(unit, now) end
    -- nameplates already up before we started listening (after a reload, say)
    local okP, plates = pcall(C_NamePlate and C_NamePlate.GetNamePlates or function() end)
    if okP and type(plates) == "table" then
        for _, plate in ipairs(plates) do
            local token = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if type(token) == "string" and plain(token) then E.plates[token] = true end
        end
    end
    for unit in pairs(E.plates) do E.Resolve(unit, now) end
    for unit in pairs(E.keyOf) do E.Resolve(unit, now) end
    for key, unit in pairs(E.unitOf) do if unit then E.seen[key] = now end end
    for _, g in pairs(S.generals) do if g.unit then g.at = now end end
    E.dirty = true
end

function E.Forget()
    for _, t in ipairs({ E.unitOf, E.keyOf, E.seen, E.order, E.names, E.plates, E.last, E.drawnFrom }) do wipe(t) end
    E.dirty = true
end

-- The group unit of a team mate, by name (for our own flag carrier's health).
function E.FriendUnit(key)
    if not key then return nil end
    if BG.UnitIs("player", key) then return "player" end
    local n = Ask(GetNumGroupMembers) or 0
    local raid = Ask(IsInRaid) and true or false
    for i = 1, raid and math.min(40, n) or math.min(4, math.max(0, n - 1)) do
        local unit = (raid and "raid" or "party") .. i
        if BG.UnitIs(unit, key) then return unit end
    end
    return nil
end

-- With debug on: the raw health the game gives the row's unit, beside the row. The values may be
-- secret, so they're only handed to the text, never read.
function E.DebugRow(r, unit)
    if not r.dbg then
        r.dbg = BG.T(r, 10, "white", "LEFT", true)
        r.dbg:SetPoint("LEFT", r, "RIGHT", 6, 0)
        r.dbg:SetWordWrap(false)
    end
    r.dbg:Show()
    if not unit then r.dbg:SetText("-") return end
    local okH, hp = pcall(UnitHealth, unit)
    local okM, max = pcall(UnitHealthMax, unit)
    local pct = "?"
    if UnitHealthPercent then
        local ok, v = pcall(UnitHealthPercent, unit, false, CurveConstants and CurveConstants.ScaleTo100)
        if ok then pct = v end
    end
    if not pcall(r.dbg.SetFormattedText, r.dbg, "%s  %s / %s  %s%%", unit, okH and hp or "?", okM and max or "?", pct) then
        r.dbg:SetText(unit .. "  (can't show)")
    end
end

---------------------------------------------------------------- the list
local function build()
    local f = CreateFrame("Frame", "FojjiCoreBattlegroundEnemies", UIParent)
    E.frame = f
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:Hide()
    K.Surface(f, "frame", 0.95, "border", 1)
    -- dragged by its heading, but not in combat while the click-to-target buttons are up: they can't follow then
    BG.Header(f, {
        which = "enemies",
        canDrag = function() return not (E.sec and E.sec:IsShown() and InCombatLockdown and InCombatLockdown()) end,
        cog = function(self) E.Menu(self) end,
    })
    f.title:SetText("Enemy team")
    f.count = Addon.BG.T(f.head, 11, "dim", "RIGHT", true)
    f.count:SetPoint("RIGHT", f.cog, "LEFT", -4, 0)
end

local function row(i)
    local r = E.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, E.frame)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 1, -(HEAD + 1 + (i - 1) * ROW))
    r:SetPoint("TOPRIGHT", -1, -(HEAD + 1 + (i - 1) * ROW))
    r.bar = BG.HealthBar(r)
    r.bar:SetPoint("TOPLEFT", 0, -1)
    r.bar:SetPoint("BOTTOMRIGHT", 0, 0)
    r.hl = r:CreateTexture(nil, "BACKGROUND")
    r.hl:SetAllPoints()
    r.hl:SetTexture(K.WHITE)
    r.hl:SetVertexColor(1, 1, 1, 0)
    local top = CreateFrame("Frame", nil, r)
    top:SetAllPoints()
    top:SetFrameLevel(r.bar:GetFrameLevel() + 2)
    r.flag = top:CreateTexture(nil, "ARTWORK")
    r.flag:SetTexture(BG.MEDIA .. "flag")
    r.flag:SetSize(13, 13)
    r.flag:SetPoint("LEFT", 4, 0)
    r.flag:SetVertexColor(BG.SideColor("C"))
    r.name = Addon.BG.T(top, NAME, "text", "LEFT", true)
    r.pct = Addon.BG.T(top, PCT, "white", "RIGHT", true)
    r.pct:SetPoint("RIGHT", -5, 0)
    r.edge = K.Border(top, "accent", 0)
    E.rows[i] = r
    return r
end

function E.Width() return BG.Cfg().enemyWidth or 150 end

-- The enemy team's cog. Its click-to-target buttons can't change in combat, so neither can these.
function E.MenuItems()
    local function calmOnly(item)
        local fn = item.fn
        item.fn = function()
            if InCombatLockdown and InCombatLockdown() then
                Addon.Print("The enemy team can't be changed in combat.")
                return
            end
            fn()
        end
        return item
    end
    local items = {
        { head = "Enemy team" },
        BG.Switch("Health", "enemyHealth"),
        calmOnly(BG.Switch("Click a name to target", "clickTarget")),
        BG.Switch("Snap to Map Popout", "enemySnap"),
        { head = "Keep last health" },
        BG.Choice("Off", "keepSeen", 0),
        BG.Choice("5 seconds", "keepSeen", 5),
        BG.Choice("10 seconds", "keepSeen", 10),
        { head = "Width" },
        calmOnly(BG.Choice("Narrow", "enemyWidth", 130)),
        calmOnly(BG.Choice("Normal", "enemyWidth", 150)),
        calmOnly(BG.Choice("Wide", "enemyWidth", 190)),
        { head = "More" },
        BG.SettingsItem(),
        calmOnly(BG.HideItem("Hide the enemy team", "enemies", "The enemy team is")),
    }
    return items
end
function E.Menu(owner) BG.Menu(owner, E.MenuItems(), 200) end
function E.Rows(S) return math.max(1, math.min(S.def.team or 15, #E.order)) end
function E.Height(S) return HEAD + 2 + E.Rows(S) * ROW end

-- Which enemy each row (and the secure button under it) stands for. The order may only change out
-- of combat, because that is when the buttons can be told who to target; in combat newcomers are
-- added at the end and wait for their button.
function E.Bind(S)
    local locked = not S.preview and InCombatLockdown and InCombatLockdown()
    for _, e in ipairs(S.enemies) do E.names[e.key] = e.name end
    if not locked then
        local list = {}
        for _, e in ipairs(S.enemies) do list[#list + 1] = e end
        table.sort(list, function(a, b)
            if (a.class or "~") ~= (b.class or "~") then return (a.class or "~") < (b.class or "~") end
            return a.key < b.key
        end)
        wipe(E.order)
        for i, e in ipairs(list) do E.order[i] = e.key end
        E.needSync = true
        return
    end
    local have = {}
    for _, key in ipairs(E.order) do have[key] = true end
    for _, e in ipairs(S.enemies) do
        if not have[e.key] then E.order[#E.order + 1] = e.key E.needSync = true end
    end
end

function E.Refresh(S, now)
    local db = BG.Cfg()
    local f = E.frame
    local w = E.Width()
    local n = E.Rows(S)
    f:SetSize(w, E.Height(S))
    f.count:SetText(tostring(#S.enemies))
    f.title:SetText(K.PickFit(BG.TitleRoom(w, 1, K.TextWidth(f.count:GetText(), 11) + 4), BG.TITLE, "Enemy team", "Enemies", "Foes"))
    local target = BG.UnitKeyIn("target", S.foes)
    local pctW = K.TextWidth("100%", PCT)
    for i = 1, n do
        local r = row(i)
        local key = E.order[i]
        local e = key and S.foes[key]
        local carried = key and M.CarriedBy(key)
        r.key = key
        r.flag:SetShown(carried and true or false)
        r.name:ClearAllPoints()
        r.name:SetPoint("LEFT", carried and 20 or 6, 0)
        local room = w - 2 - (carried and 20 or 6) - pctW - 9
        local cr, cg, cb = BG.ClassColor(e and e.class)
        local live, stale = false, false
        if key and db.enemyHealth then
            local unit = E.unitOf[key]
            if S.preview then
                local hp = e and e.hp
                if hp then
                    r.bar:SetMinMaxValues(0, 100)
                    r.bar:SetValue(hp)
                    r.pct:SetText(hp .. "%")
                    live, stale = not e.stale, e.stale or false
                end
            else
                local ok, hp, max, p
                -- a unit such as a nameplate can have moved on to someone else since it was
                -- matched: only paint it while it still shows this enemy
                if unit and not BG.UnitIs(unit, key) then
                    E.Trace("%s: %s shows %s now, dropped", key, unit, nameOf(unit))
                    E.Resolve(unit, now)
                    unit = nil
                end
                if unit then ok, hp, max, p = BG.PaintHealth(r.bar, r.pct, unit) end
                if BG.debug then E.DebugRow(r, ok and unit or nil) elseif r.dbg then r.dbg:Hide() end
                if BG.debug and E.drawnFrom[key] ~= (ok and unit or false) then
                    E.drawnFrom[key] = ok and unit or false
                    if ok then E.Trace("row %d %s drawn from %s (reads %s)", i, key, unit, nameOf(unit))
                    else E.Trace("row %d %s: no unit, %s", i, key, E.last[key] and "last health kept" or "blank") end
                end
                if ok then
                    live = true
                    local last = E.last[key]
                    if last then last.hp, last.max, last.p = hp, max, p else E.last[key] = { hp = hp, max = max, p = p } end
                -- out of sight: this enemy's own last health, not whatever the row showed before
                elseif E.seen[key] and now - E.seen[key] <= (db.keepSeen or 0) then
                    stale = BG.RepaintHealth(r.bar, r.pct, E.last[key])
                end
            end
        end
        if not (live or stale) then r.pct:SetText("") end
        r.bar:SetShown(live or stale)
        r.bar:SetStatusBarColor(cr, cg, cb, live and 0.34 or 0.14)
        r.pct:SetAlpha(live and 1 or 0.45)
        if not key then
            r.name:SetText("")
        elseif e then
            r.name:SetText(BG.Fit(e.name, NAME, room))
            r.name:SetTextColor(cr, cg, cb, (live or carried) and 1 or 0.72)
        else
            r.name:SetText(K.PickFit(room, NAME, Addon.Tr("%s (left)"):format(E.names[key] or "?"), "(left)"))
            r.name:SetTextColor(0.45, 0.47, 0.5, 1)
        end
        local isTarget
        if S.preview then isTarget = e and e.target else isTarget = key and target == key end
        -- your target wears the theme colour, a flag carrier amber: never the same, so you can tell at a glance
        if isTarget then r.edge:Set("accent", 1)
        elseif carried then
            local fr, fg, fb = BG.SideColor("C")
            for k = 1, 4 do r.edge[k]:SetVertexColor(fr, fg, fb, 0.95) end
        else r.edge:Set("accent", 0) end
        r.hl:SetVertexColor(1, 1, 1, r.hover and 0.07 or 0)
        r:Show()
    end
    for i = n + 1, #E.rows do E.rows[i]:Hide() end
    E.dirty = nil
end

---------------------------------------------------------------- click to target
-- Each row has a secure button over it that targets its enemy by name. Secure frames can't be shown,
-- moved or told anything in combat, so they live on a layer of their own that is only ever touched
-- out of combat; whatever changes in combat waits here until it ends.
local function button(i)
    local b = E.buttons[i]
    if b then return b end
    b = CreateFrame("Button", "FojjiCoreBattlegroundTarget" .. i, E.sec, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetHeight(ROW)
    b:SetPoint("TOPLEFT", 1, -(HEAD + 1 + (i - 1) * ROW))
    b:SetPoint("TOPRIGHT", -1, -(HEAD + 1 + (i - 1) * ROW))
    b:HookScript("OnEnter", function(self)
        local r = E.rows[i]
        if r then r.hover = true r.hl:SetVertexColor(1, 1, 1, 0.07) end
    end)
    b:HookScript("OnLeave", function()
        local r = E.rows[i]
        if r then r.hover = nil r.hl:SetVertexColor(1, 1, 1, 0) end
        if GameTooltip then GameTooltip:Hide() end
    end)
    E.buttons[i] = b
    return b
end

function E.Sync()
    if InCombatLockdown and InCombatLockdown() then E.pending = true return false end
    E.pending, E.needSync = nil, nil
    local S = BG.state
    local db = BG.Cfg()
    local f = E.frame
    local on = S and not S.preview and S.def.enemies and db.enemies and db.clickTarget and f and f:IsShown()
    if not E.sec then
        if not on then return true end
        E.sec = CreateFrame("Frame", "FojjiCoreBattlegroundTargets", UIParent)
        E.sec:SetFrameStrata("MEDIUM")
    end
    local sec = E.sec
    if not on then sec:Hide() return true end
    local left, top = f:GetLeft(), f:GetTop()
    sec:SetScale(f:GetScale())
    sec:SetFrameLevel(f:GetFrameLevel() + 30)
    sec:SetSize(f:GetWidth(), f:GetHeight())
    sec:ClearAllPoints()
    -- never anchored to the list itself: that would stop the list moving in combat
    if not (left and top) then sec:Hide() E.needSync = true return false end
    sec:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    local n = E.Rows(S)
    for i = 1, math.max(n, #E.buttons) do
        local key = i <= n and E.order[i]
        local e = key and S.foes[key]
        if e or E.buttons[i] then
            local b = button(i)
            if e then
                b:SetAttribute("type", "macro")
                b:SetAttribute("macrotext", "/targetexact " .. e.name)
                b:Show()
            else
                b:SetAttribute("macrotext", nil)
                b:Hide()
            end
        end
    end
    sec:Show()
    return true
end

function E.Reset()
    if E.frame then E.frame:Hide() end
    E.frame, E.rows = nil, {}
end

function E.Show(S, now)
    if not E.frame then build() end
    E.Bind(S)
    E.Refresh(S, now)
    E.frame:Show()
end

function E.Hide()
    if E.frame then E.frame:Hide() end
end
