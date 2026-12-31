local Addon = FojjiCoreNS
local BG = Addon and Addon.BG
if not BG then return end
local Ask = BG.Ask
local M, E, Bars, Hud = BG.Match, BG.Enemies, BG.Bars, BG.Hud

-- Decides when the HUD is up, listens to the game while it is, and keeps everything redrawn a few
-- times a second while there is something to count. Nothing runs when there is nothing to show.
local driver = CreateFrame("Frame")
driver:Hide()
local events = CreateFrame("Frame")
local acc, slow, beat = 0, 0, 0
local STEP = 0.15

function BG.Wake() driver:Show() end
function BG.Running() return driver:IsShown() end
-- Drops every window so it is built again when next shown.
function BG.Fresh()
    Hud.Reset() E.Reset() Bars.Reset() BG.Queue.Reset()
    if BG.Log then BG.Log.Reset() end
    BG.Redraw()
end
-- a change of theme or font: fit and paint everything again
Addon.UIKit.paint(function()
    if BG.state then M.dirty, M.rosterDirty = true, true end
    Bars.changed = true
end)

---------------------------------------------------------------- where things sit
local SPOTS = {
    hud = { w = 210, h = 320, default = { "CENTER", "CENTER", -440, 70 } },
    bars = { w = 210, h = 66, default = { "CENTER", "CENTER", 0, 300 } },
    enemies = { w = 150, h = 290 },
    queue = { w = 240, h = 66, default = { "CENTER", "CENTER", -250, 300 } },
}

local function dock()
    -- beside the map, until it is given a place of its own
    local db = BG.Cfg()
    local s = db.pos.hud or SPOTS.hud.default
    local scale = db.scale or 1
    local hw = ((Hud.w or SPOTS.hud.w) * scale) / 2
    return { "CENTER", "CENTER", math.floor((s[3] or 0) + hw + 6 + (E.Width() * scale) / 2 + 0.5), (s[4] or 0) + (SPOTS.hud.h - SPOTS.enemies.h) / 2 }
end

function BG.Spot(which)
    local db = BG.Cfg()
    local s = db.pos[which]
    if type(s) == "table" and s[1] then return s end
    if which == "enemies" then return dock() end
    return SPOTS[which].default
end

-- Every element hangs from the top of the box "Move Elements" shows for it, so its heading stays
-- put whatever its height is in this battleground.
function BG.Place(which)
    local frame = (which == "hud" and Hud.frame) or (which == "bars" and Bars.frame) or (which == "enemies" and E.frame)
        or (which == "queue" and BG.Queue.frame)
    if not frame then return end
    -- never pull it back while it is being dragged
    if frame.dragging then return end
    if which == "enemies" and E.sec and E.sec:IsShown() and InCombatLockdown and InCombatLockdown() then
        E.pending = true
        return
    end
    local db = BG.Cfg()
    local s = BG.Spot(which)
    -- the map's Scale is for the battleground windows; the bars and the guild queue stay at 1
    local scale = (which == "hud" or which == "enemies") and (db.scale or 1) or 1
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, s[2] or "CENTER", (s[3] or 0) / scale, ((s[4] or 0) + SPOTS[which].h / 2) / scale)
    if which == "hud" and not db.pos.enemies then BG.Place("enemies") end
    if which == "enemies" then E.needSync = true end
end

-- Saves where an element was dragged to, in the same form "Move Elements" uses.
function BG.Dragged(which, frame)
    local l, r, t = frame:GetLeft(), frame:GetRight(), frame:GetTop()
    if not (l and r and t and UIParent) then return end
    local k = (frame:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local ux, uy = UIParent:GetCenter()
    local spot = { "CENTER", "CENTER", math.floor((l + r) / 2 * k - ux + 0.5),
        math.floor(t * k - SPOTS[which].h / 2 - uy + 0.5) }
    -- dropped close to its place beside the map: it docks there again and follows the map
    if which == "enemies" and BG.Cfg().enemySnap ~= false then
        local d = dock()
        if math.abs(spot[3] - d[3]) <= 40 and math.abs(spot[4] - d[4]) <= 40 then spot = nil end
    end
    BG.Cfg().pos[which] = spot
    BG.Place(which)
end

if Addon.Movers then
    local function entry(id, which, label, icon, order, shown, off)
        Addon.Movers.Register({
            off = off and function() BG.Cfg()[off] = false BG.Redraw() end or nil,
            id = id, label = label, icon = icon, order = order, w = SPOTS[which].w, h = SPOTS[which].h,
            default = SPOTS[which].default, where = "Battlegrounds",
            hidden = function()
                local db = BG.Cfg()
                local inside = which == "hud" or which == "enemies"
                return not ((db.enabled or not inside) and shown(db))
            end,
            get = function() return BG.Spot(which) end,
            set = function(v) BG.Cfg().pos[which] = v end,
            apply = function() BG.Place(which) BG.Redraw() end,
        })
    end
    entry("bgHud", "hud", "Battleground map", "Interface\\Icons\\INV_Misc_Map_01", 60, function(db) return db.hud ~= false end, "hud")
    entry("bgEnemies", "enemies", "Enemy team", "Interface\\Icons\\Ability_Warrior_BattleShout", 61, function(db) return db.enemies end, "enemies")
    entry("bgBars", "bars", "Battleground timers", "Interface\\Icons\\INV_Misc_PocketWatch_01", 62, function(db) return db.bars end, "bars")
    entry("bgQueue", "queue", "Guild queue", "Interface\\Icons\\INV_Misc_GroupLooking", 63, function(db) return db.guildQueue end, "guildQueue")
end

---------------------------------------------------------------- drawing
function BG.Redraw() M.dirty, M.rosterDirty = true, true BG.Wake() end

local function draw(S, now, second)
    local db = BG.Cfg()
    local showHud = db.hud ~= false
    local full = M.dirty or M.moved or (showHud and not (Hud.frame and Hud.frame:IsShown()))
    if not showHud then
        -- the map window is hidden: the rest still runs
        if Hud.frame and Hud.frame:IsShown() then Hud.Hide() end
        M.dirty, M.moved = nil, nil
    elseif full then
        Hud.Show(S, now)
        BG.Place("hud")
    else
        Hud.Tick(S, now, second)
        Hud.Health(S, now)
    end
    local list = db.enemies and S.def.enemies
    if list then
        if M.rosterDirty or not (E.frame and E.frame:IsShown()) then
            E.Show(S, now)
            BG.Place("enemies")
            M.rosterDirty = nil
        -- while any enemy is in sight their health is drawn every tick: the game doesn't say when
        -- every unit's health changes (a team mate's target, say), so waiting on events falls behind
        elseif E.dirty or full or next(E.unitOf) then
            E.Refresh(S, now)
        end
    elseif E.frame and E.frame:IsShown() then
        E.Hide()
        E.needSync = true
    end
    if E.needSync or E.pending then E.Sync() end
end

-- While the settings page previews a battleground, its windows come up above the settings
-- window so they can be seen; otherwise they sit in their usual layer.
local function layer(S)
    local page = Addon.bgPage
    local opt = _G.FojjiCoreOptionsFrame
    local top = S and S.preview and page and page:IsVisible() and opt and opt:IsShown()
    if BG.raised == (top and true or false) and not top then return end
    BG.raised = top and true or false
    local list = { Hud.frame or false, E.frame or false, Bars.frame or false, BG.Queue and BG.Queue.frame or false }
    for _, f in ipairs(list) do
        if f then
            if top then
                if f:GetFrameStrata() ~= "DIALOG" then f:SetFrameStrata("DIALOG") end
                local want = (opt:GetFrameLevel() or 100) + 20
                if f:GetFrameLevel() < want then f:SetFrameLevel(want) end
            elseif f:GetFrameStrata() ~= "MEDIUM" then
                f:SetFrameStrata("MEDIUM")
            end
        end
    end
end
BG.Layer = layer

function BG.Tick(now, passed)
    local db = BG.Cfg()
    local S = BG.state
    layer(S)
    slow = slow + passed
    local second = slow >= 1
    if second then
        slow = 0
        beat = beat + 1
        Bars.Read(now)
        BG.Queue.Read(now)
    end
    if S and S.preview then
        for _, nd in ipairs(S.list) do
            if nd.ends and now > nd.ends then nd.ends = now + (nd.total or 60) end
        end
        if S.flagBackAt and now > S.flagBackAt then S.flagBackAt = now + 20 end
    elseif S then
        if second then
            M.Expire(now)
            if S.flagBackAt and now > S.flagBackAt + (S.def.flagResetSpan or 0) + 10 then
                for _, f in pairs(S.flags) do if f.state == "away" then M.SetFlag(f, "home") end end
                S.flagBackAt, S.flagCapAt = nil, nil
            end
            if beat % 2 == 0 or M.readSoon then BG.Read(now) end
            if beat % 10 == 0 and RequestBattlefieldScoreData then pcall(RequestBattlefieldScoreData) end
            if not S.over then M.Finish(now) end
            E.Sweep(now)
        elseif M.readSoon then
            BG.Read(now)
        end
    end
    if S and (db.enabled or S.preview) then draw(S, now, second) end
    Bars.Tick(now)
    BG.Queue.Tick(now)
    if not S and not Bars.Any() and not BG.Queue.Busy() then driver:Hide() end
end

driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < STEP then return end
    local passed = acc
    acc = 0
    BG.Tick(GetTime(), passed)
end)

---------------------------------------------------------------- reading the game
-- The map the client reports isn't always the battleground's own (some spots belong to the zone
-- outside), so until objectives have been found on one, each likely map is tried in turn.
local function maps(S)
    local list, seen = {}, {}
    local function add(id) if type(id) == "number" and id > 0 and not seen[id] then seen[id] = true list[#list + 1] = id end end
    add(C_Map and Ask(C_Map.GetBestMapForUnit, "player"))
    add(BG.Cfg().learned.mapID[S.key])
    add(S.def.map)
    return list
end

function BG.Read(now)
    local S = BG.state
    if not S or S.preview then return end
    M.readSoon = nil
    if S.firstRead and #S.def.nodes > 0 and S.def.style ~= "flags" then
        for _, id in ipairs(maps(S)) do
            S.mapID = id
            M.ReadNodes(now)
            if not S.firstRead then
                if not S.def.other then BG.Cfg().learned.mapID[S.key] = id end
                M.dirty = true
                break
            end
        end
        if S.firstRead then S.mapID = maps(S)[1] end
    else
        if not S.mapID then S.mapID = maps(S)[1] M.dirty = true end
        M.ReadNodes(now)
    end
    M.ReadScore(now)
end

local function defHere()
    local inside, kind = Ask(IsInInstance)
    if not (inside and kind == "pvp") then return nil end
    local name, _, _, _, _, _, _, id = Ask(GetInstanceInfo)
    id = BG.Plain(id) and id or nil
    local here = C_Map and Ask(C_Map.GetBestMapForUnit, "player")
    local names = { BG.Lower(name), BG.Lower(Ask(GetRealZoneText)) }
    local max = Ask(GetMaxBattlefieldID) or 3
    for i = 1, math.min(8, type(max) == "number" and max or 3) do
        local status, field = Ask(GetBattlefieldStatus, i)
        if status == "active" then names[#names + 1] = BG.Lower(field) end
    end
    for _, key in ipairs(BG.Order) do
        local def = BG.Defs[key]
        if def.instance and def.instance == id then return def end
        if here and BG.Cfg().learned.mapID[key] == here then return def end
        for _, text in ipairs(names) do
            for _, word in ipairs(def.match) do
                if text ~= "" and text:find(word, 1, true) then return def end
            end
        end
    end
    if not BG.Cfg().others then return nil end
    return BG.OtherDef(type(name) == "string" and BG.Plain(name) and name or nil)
end

local LIVE = {
    "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_BG_SYSTEM_NEUTRAL", "CHAT_MSG_MONSTER_YELL",
    "AREA_POIS_UPDATED", "UPDATE_UI_WIDGET", "UPDATE_BATTLEFIELD_SCORE", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED",
    "PLAYER_FOCUS_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "UNIT_HEALTH", "ARENA_OPPONENT_UPDATE", "START_TIMER", "PVP_MATCH_COMPLETE",
}
local function listen(on)
    for _, ev in ipairs(LIVE) do
        if on then pcall(events.RegisterEvent, events, ev) else pcall(events.UnregisterEvent, events, ev) end
    end
end

function BG.Leave()
    local S = BG.state
    if not S then return end
    listen(false)
    M.Clear()
    E.Forget()
    Hud.Hide()
    E.Hide()
    E.needSync = true
    E.Sync()
    Bars.Sample(false)
    BG.Queue.Sample(false)
    Bars.Read(GetTime())
    BG.Wake()
end

function BG.Enter(def)
    local db = BG.Cfg()
    if BG.state then BG.Leave() end
    if not db.enabled then return end
    local S = M.New(def)
    S.mapID = maps(S)[1]
    E.Forget()
    listen(true)
    if RequestBattlefieldScoreData then pcall(RequestBattlefieldScoreData) end
    local now = GetTime()
    BG.Read(now)
    M.ReadRoster()
    M.dirty, M.rosterDirty = true, true
    BG.Wake()
end

-- In a battleground, out of one, or a different one from before.
function BG.Check()
    local def = defHere()
    local S = BG.state
    if S and S.preview then
        if not def then return end
        BG.Leave()
        S = nil
    end
    if def and BG.Cfg().enabled then
        if not S or S.key ~= def.key then BG.Enter(def) end
    elseif S then
        BG.Leave()
    end
end

events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("UPDATE_BATTLEFIELD_STATUS")
events:RegisterEvent("PLAYER_DEAD")
events:RegisterEvent("PLAYER_ALIVE")
events:RegisterEvent("PLAYER_UNGHOST")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, a, b, c)
    local now = GetTime()
    local S = BG.state
    if event == "PLAYER_ENTERING_WORLD" then
        -- a loading screen is the only way in or out, so a match never carries over one
        if S and not S.preview and not defHere() then BG.Leave() end
        BG.Check()
        Bars.Read(now)
        BG.Queue.Read(now)
        if Bars.Any() then BG.Wake() end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        BG.Check()
    elseif event == "UPDATE_BATTLEFIELD_STATUS" then
        BG.Check()
        Bars.Read(now)
        BG.Queue.Read(now)
        if Bars.Any() then BG.Wake() end
        if BG.state and not BG.state.preview and not BG.state.over then M.Finish(now) end
    elseif event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        if S then Bars.Read(now) end
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- what waited for the fight to end goes out now
        if BG.Queue.Busy() then BG.Wake() end
        if S and E.pending then
            E.Bind(S)
            M.rosterDirty = true
            BG.Place("enemies")
            E.Sync()
        elseif E.pending then
            E.Sync()
        end
    elseif not S or S.preview then
        return
    elseif event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" then M.Line("A", a, now)
    elseif event == "CHAT_MSG_BG_SYSTEM_HORDE" then M.Line("H", a, now)
    elseif event == "CHAT_MSG_BG_SYSTEM_NEUTRAL" or event == "CHAT_MSG_MONSTER_YELL" then M.Line(nil, a, now)
    elseif event == "AREA_POIS_UPDATED" or event == "UPDATE_UI_WIDGET" then M.readSoon = true
    elseif event == "UPDATE_BATTLEFIELD_SCORE" then
        M.ReadRoster()
        if not S.over then M.Finish(now) end
    elseif event == "PVP_MATCH_COMPLETE" then
        if RequestBattlefieldScoreData then pcall(RequestBattlefieldScoreData) end
        M.Finish(now)
    elseif event == "START_TIMER" then
        if type(b) == "number" and BG.Plain(b) and b > 0 then M.StartsIn(b, now, type(c) == "number" and c or nil) end
    elseif event == "GROUP_ROSTER_UPDATE" then
        M.dirty = true
    elseif event == "PLAYER_TARGET_CHANGED" then E.Resolve("target", now) E.dirty = true
    elseif event == "PLAYER_FOCUS_CHANGED" then E.Resolve("focus", now)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then E.Resolve("mouseover", now)
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        if type(a) == "string" then E.plates[a] = true E.Resolve(a, now) end
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if type(a) == "string" then E.plates[a] = nil E.Resolve(a, now) end
    elseif event == "ARENA_OPPONENT_UPDATE" then
        if type(a) == "string" then E.Resolve(a, now) end
    elseif event == "UNIT_HEALTH" then
        if E.keyOf[a] then E.dirty = true end
    end
end)

---------------------------------------------------------------- preview
local SAMPLE = {
    { "Kazrok", "ROGUE", 57 }, { "Morgash", "WARLOCK" }, { "Nightwhisper", "PRIEST", 91, "target" }, { "Thunderhoof", "SHAMAN", 34 },
    { "Zulrajin", "HUNTER" }, { "Grimtusk", "WARRIOR", 78, "stale" }, { "Sylvesse", "MAGE", 100 }, { "Bloodmane", "DRUID" },
    { "Vexxa", "ROGUE" }, { "Ragefang", "WARRIOR", 12 }, { "Oakenshade", "DRUID" }, { "Hexweaver", "SHAMAN", 66, "stale" },
    { "Embertongue", "MAGE" }, { "Skarn", "HUNTER", 45 }, { "Wraithe", "PRIEST" },
}

function BG.Preview(key, force)
    local S = BG.state
    if S and not S.preview then
        Addon.Print("Leave the battleground to start a preview.")
        return false
    end
    if S then BG.Leave() end
    local def = key and BG.Defs[key]
    if not def then return false end
    local db = BG.Cfg()
    -- the settings page previews whatever is switched on or off; /fc bg says when it is off
    if not db.enabled and not force then
        Addon.Print("Battlegrounds is turned off.")
        return false
    end
    S = M.New(def, db.learned.mapID[key] or def.map, true)
    local now = GetTime()
    local function set(k, owner, by, left, burnt)
        local nd = S.nodes[k]
        nd.owner = owner
        if burnt then nd.destroyed, nd.by, nd.owner = true, burnt, nil end
        if by then nd.assault, nd.contested, nd.ends, nd.total = by, true, now + left, S.def.capture end
    end
    local mine = BG.MySide()
    local foe = BG.Other(mine)
    for i = 1, def.team < 40 and def.team or 0 do
        local p = SAMPLE[i]
        if p then
            local e = { name = p[1], key = BG.NameKey(p[1]), class = p[2], side = foe, hp = p[3], target = p[4] == "target", stale = p[4] == "stale" }
            S.enemies[i] = e
        end
    end
    S.foes = {}
    for _, e in ipairs(S.enemies) do S.foes[e.key] = e S.who[e.key] = e end
    local function carry(id, e, side, hp, x, y)
        local f = S.flags[id]
        f.state, f.name, f.key, f.side, f.class, f.hp = "held", e.name, e.key, side, e.class, hp
        f.px, f.py = x, y
        f.r, f.g, f.b = BG.SideColor(id == "M" and side or id)
    end
    if key == "AB" then
        set("stables", "A") set("mine", "H") set("smith", "A", "H", 38) set("mill", "A") set("farm", "H", "A", 52)
        S.nodes.smith.owner, S.nodes.farm.owner = nil, nil
        S.score.A, S.score.H = 1240, 1010
        S.dots = { { 0.385, 0.31, "PALADIN" }, { 0.45, 0.44, "MAGE" }, { 0.47, 0.47, "PRIEST" }, { 0.41, 0.54, "HUNTER" }, { 0.55, 0.56, "WARRIOR" },
            { 0.54, 0.59, "DRUID" }, { 0.50, 0.38, "ROGUE" }, { 0.44, 0.47, "MAGE", true } }
    elseif key == "DS" then
        set("cove", "A") set("tower", nil, "A", 41) set("camp", "H") set("ruins", "A")
        S.score.A, S.score.H = 880, 940
        carry("M", S.enemies[1], foe, 57, 0.42, 0.55)
        S.dots = { { 0.30, 0.38, "PALADIN" }, { 0.70, 0.40, "MAGE" }, { 0.66, 0.42, "PRIEST" }, { 0.46, 0.52, "HUNTER" }, { 0.71, 0.61, "WARRIOR" }, { 0.48, 0.50, "ROGUE", true } }
    elseif key == "WSG" then
        S.caps.A, S.caps.H = 1, 2
        carry(mine, S.enemies[1], foe, 57, 0.47, 0.52)
        carry(foe, { name = "Aldric", key = "aldric", class = "PALADIN" }, mine, 83, 0.55, 0.36)
        S.dots = { { 0.50, 0.20, "PRIEST" }, { 0.53, 0.34, "MAGE" }, { 0.56, 0.38, "WARRIOR" }, { 0.44, 0.50, "HUNTER" }, { 0.46, 0.54, "DRUID" }, { 0.49, 0.49, "ROGUE", true } }
    elseif key == "AV" then
        set("irondeep", "A") set("coldtooth", "H") set("snowfall", "H")
        set("icewing", nil, nil, nil, "H") set("towerpoint", nil, nil, nil, "A")
        set("shgy", "A", "H", 192) set("shbunker", "A", "H", 65) set("ibtower", "H", "A", 260) set("fwgy", "H", "A", 118)
        S.generals.vanndar = { hp = 100, at = now }
        S.generals.balinda = { hp = 64, at = now, stale = true }
        S.generals.drekthar = { hp = 82, at = now }
        S.dots = { { 0.50, 0.33, "PALADIN" }, { 0.515, 0.37, "MAGE" }, { 0.52, 0.43, "PRIEST" }, { 0.49, 0.57, "HUNTER" }, { 0.485, 0.60, "WARRIOR" },
            { 0.495, 0.75, "DRUID" }, { 0.49, 0.78, "ROGUE" }, { 0.45, 0.46, "WARLOCK" }, { 0.49, 0.585, "MAGE", true } }
    end
    for i, d in ipairs(S.dots or {}) do d[5] = d[4] and "You" or ({ "Aldric", "Maribel", "Tomas", "Wren", "Hollis", "Sefa", "Brannoc", "Ines" })[i] end
    Bars.Sample(db.bars)
    BG.Queue.Sample(true)
    M.dirty, M.rosterDirty = true, true
    BG.Wake()
    return true
end

function BG.Previewing() return BG.state and BG.state.preview and BG.state.key or nil end

---------------------------------------------------------------- /fc bg health
-- What the game hands over for your target and every enemy matched to a unit, as read.
local function show(v)
    if issecretvalue ~= nil and issecretvalue(v) == true then return "secret" end
    if type(v) == "number" then return ("%.1f"):format(v) end
    return tostring(v)
end
local function unitLine(unit)
    local okN, name, surname = pcall(UnitName, unit)
    local okH, hp = pcall(UnitHealth, unit)
    local okM, max = pcall(UnitHealthMax, unit)
    local pct = "-"
    if UnitHealthPercent then
        local ok, v = pcall(UnitHealthPercent, unit, false, CurveConstants and CurveConstants.ScaleTo100)
        pct = ok and show(v) or "error"
    end
    local okV, vis = pcall(UnitIsVisible, unit)
    return ("%s: name %s / %s, health %s of %s, percent %s, visible %s, key %s"):format(unit,
        okN and show(name) or "error", okN and show(surname) or "error", okH and show(hp) or "error",
        okM and show(max) or "error", pct, okV and show(vis) or "error", tostring(BG.UnitKeyIn(unit, BG.state and BG.state.foes)))
end
function BG.HealthReport()
    local E, S = BG.Enemies, BG.state
    Addon.Print("Battlegrounds health check")
    if not S then Addon.Print("Not in a battleground.") return end
    Addon.Print(unitLine("target"))
    local n = 0
    for key, unit in pairs(E.unitOf) do
        n = n + 1
        local row
        for _, r in ipairs(E.rows) do if r:IsShown() and r.key == key then row = r end end
        Addon.Print(("%s -> %s (rank %d), row shows %s"):format(key, unit, E.Rank(unit), row and show(row.pct:GetText()) or "no row"))
        Addon.Print("  " .. unitLine(unit))
    end
    local others = {}
    for unit, key in pairs(E.keyOf) do if E.unitOf[key] ~= unit then others[#others + 1] = unit .. "=" .. key end end
    Addon.Print(("%d enemies matched. Also seen: %s"):format(n, #others > 0 and table.concat(others, ", ") or "none"))
    local plates = 0
    for _ in pairs(E.plates) do plates = plates + 1 end
    local cv = C_CVar and C_CVar.GetCVar
    Addon.Print(("Nameplates known: %d. Enemy nameplates setting: %s"):format(plates, cv and show(cv("nameplateShowEnemies")) or "?"))
end

---------------------------------------------------------------- /fc bg
function BG.Slash(msg)
    local cmd, rest = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
    local db = BG.Cfg()
    if cmd == "" or cmd == "settings" or cmd == "options" then
        if FojjiCore and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("battlegrounds") end
    elseif cmd == "history" or cmd == "log" then
        if BG.Log then BG.Log.Toggle() end
    elseif cmd == "preview" then
        local key = ({ ab = "AB", arathi = "AB", ds = "DS", darkspear = "DS", wsg = "WSG", warsong = "WSG", av = "AV", alterac = "AV" })[rest]
        if key then BG.Preview(key)
        elseif BG.Previewing() then BG.Leave()
        else Addon.Print("/fc bg preview ab, ds, wsg or av. The same again turns it off.") end
    elseif cmd == "off" or cmd == "hide" then
        if BG.Previewing() then BG.Leave() end
    elseif cmd == "health" then
        BG.HealthReport()
    elseif cmd == "debug" then
        BG.debug = not BG.debug
        Addon.Print(BG.debug and "Battlegrounds debug on: enemy matching is printed as it changes." or "Battlegrounds debug off.")
    elseif cmd == "move" then
        if Addon.Movers then Addon.Movers.Toggle() end
    elseif cmd == "on" or cmd == "enable" or cmd == "disable" then
        db.enabled = cmd ~= "disable"
        if db.enabled then BG.Check() else BG.Leave() end
        Addon.Print(db.enabled and "Battlegrounds is on." or "Battlegrounds is off.")
    else
        Addon.Print("/fc bg  [history | preview ab/ds/wsg/av | health | debug | move | enable | disable]")
    end
end
SlashCmdList["FOJJIBATTLEGROUNDS"] = BG.Slash
