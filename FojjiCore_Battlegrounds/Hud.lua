local Addon = FojjiCoreNS
local BG = Addon and Addon.BG
if not BG then return end
local K = Addon.UIKit
local Ask = BG.Ask
local M, E, Bars = BG.Match, BG.Enemies, BG.Bars

-- The window that comes up in a battleground: the FojjiCore heading with its name and clock, a score strip
-- (points with a bar towards the goal, flag captures as pips, towers and graveyards as counts),
-- who has the flags, the map, and in Alterac Valley the generals.
local Hud = {}
BG.Hud = Hud
local PAD, HEAD, CELL, GEN = 5, BG.HEAD, 20, 20
local STRIP = { bases = 37, flags = 24, siege = 24 }
local ROW1, ROW2, BAR = -10, -30, -20
local PIPS = 5
local hud, chart

local function cell(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(CELL - 2)
    K.Surface(c, "field", 0.9, "borderDim", 1)
    c.bar = BG.HealthBar(c)
    c.bar:SetPoint("TOPLEFT", 1, -1)
    c.bar:SetPoint("BOTTOMRIGHT", -1, 1)
    local top = CreateFrame("Frame", nil, c)
    top:SetAllPoints()
    top:SetFrameLevel(c.bar:GetFrameLevel() + 2)
    c.icon = top:CreateTexture(nil, "ARTWORK")
    c.icon:SetTexture(BG.MEDIA .. "flag")
    c.icon:SetSize(13, 13)
    c.icon:SetPoint("LEFT", 4, 0)
    c.name = Addon.BG.T(top, 11, "text", "LEFT", true)
    c.name:SetPoint("LEFT", 20, 0)
    c.pct = Addon.BG.T(top, 10, "white", "RIGHT", true)
    c.pct:SetPoint("RIGHT", -5, 0)
    return c
end

-- a general: a thin bar with a stripe in his side's colour
local function slim(parent)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(GEN - 2)
    c.bg = K.solid(c:CreateTexture(nil, "BACKGROUND"), "field", 0.9)
    c.bg:SetAllPoints()
    c.bar = BG.HealthBar(c)
    c.bar:SetPoint("TOPLEFT", 2, 0)
    c.bar:SetPoint("BOTTOMRIGHT", 0, 0)
    local top = CreateFrame("Frame", nil, c)
    top:SetAllPoints()
    top:SetFrameLevel(c.bar:GetFrameLevel() + 2)
    c.side = top:CreateTexture(nil, "ARTWORK")
    c.side:SetTexture(K.WHITE)
    c.side:SetPoint("TOPLEFT")
    c.side:SetPoint("BOTTOMLEFT")
    c.side:SetWidth(2)
    -- each general's face, in a fine dark frame
    c.ring = top:CreateTexture(nil, "ARTWORK")
    c.ring:SetTexture(K.WHITE)
    c.ring:SetVertexColor(0, 0, 0, 0.9)
    c.ring:SetSize(GEN - 4, GEN - 4)
    c.ring:SetPoint("LEFT", 5, 0)
    c.face = top:CreateTexture(nil, "OVERLAY")
    c.face:SetPoint("TOPLEFT", c.ring, "TOPLEFT", 1, -1)
    c.face:SetPoint("BOTTOMRIGHT", c.ring, "BOTTOMRIGHT", -1, 1)
    c.face:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.name = Addon.BG.T(top, 11, "white", "LEFT", true)
    c.name:SetPoint("LEFT", c.ring, "RIGHT", 5, 0)
    c.pct = Addon.BG.T(top, 11, "white", "RIGHT", true)
    c.pct:SetPoint("RIGHT", -5, 0)
    -- a dark edge on the text, so it reads on any colour of bar
    for _, fs in ipairs({ c.name, c.pct }) do
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(1, -1)
    end
    return c
end

local function build()
    hud = CreateFrame("Frame", "FojjiCoreBattlegroundHUD", UIParent)
    Hud.frame = hud
    hud:SetFrameStrata("MEDIUM")
    hud:SetClampedToScreen(true)
    hud:Hide()
    hud:EnableMouse(true)
    K.Surface(hud, "frame", 0.95, "border", 1)
    -- the heading: dragged to move the window, clicked (or its chevron) to fold it to this one line
    BG.Header(hud, {
        which = "hud",
        fold = function()
            local db = BG.Cfg()
            db.mapMini = not db.mapMini or nil
            BG.Redraw()
        end,
        foldTip = function() return BG.Cfg().mapMini and "Expand" or "Minimise" end,
        cog = function(self) Hud.Menu(self) end,
    })
    hud.mini = hud.fold
    hud.clock = Addon.BG.T(hud.head, 11, "dim", "RIGHT", true)
    hud.clock:SetPoint("RIGHT", hud.cog, "LEFT", -4, 0)
    -- the score beside the clock while the window is folded
    hud.brief = Addon.BG.T(hud.head, 11, "dim", "RIGHT", true)
    hud.brief:SetPoint("RIGHT", hud.clock, "LEFT", -8, 0)

    local s = CreateFrame("Frame", nil, hud)
    hud.score = s
    s:SetHeight(STRIP.bases)
    s:SetPoint("TOPLEFT", PAD, -HEAD)
    s:SetPoint("TOPRIGHT", -PAD, -HEAD)
    s.a = Addon.BG.T(s, 15, "white", "LEFT", true)
    s.h = Addon.BG.T(s, 15, "white", "RIGHT", true)
    s.a2 = Addon.BG.T(s, 10, "dim", "LEFT", true)
    s.h2 = Addon.BG.T(s, 10, "dim", "RIGHT", true)
    s.a3 = Addon.BG.T(s, 15, "white", "LEFT", true)
    s.h3 = Addon.BG.T(s, 15, "white", "RIGHT", true)
    s.mid = Addon.BG.T(s, 11, "white", "CENTER", true)
    s.mid2 = Addon.BG.T(s, 10, "dim", "CENTER", true)
    local ar, ag, ab = BG.SideColor("A")
    local hr, hg, hb = BG.SideColor("H")
    s.a:SetTextColor(ar, ag, ab) s.a3:SetTextColor(ar, ag, ab)
    s.h:SetTextColor(hr, hg, hb) s.h3:SetTextColor(hr, hg, hb)
    -- small marks beside the counts: the same shapes as the pins on the map
    local function mark(r, g, b)
        local t = s:CreateTexture(nil, "ARTWORK")
        t:SetVertexColor(r, g, b, 1)
        return t
    end
    s.ia, s.ia2 = mark(ar, ag, ab), mark(ar, ag, ab)
    s.ih, s.ih2 = mark(hr, hg, hb), mark(hr, hg, hb)
    -- points towards the goal: each side fills its half of the line, from its own edge
    s.track = K.solid(s:CreateTexture(nil, "BACKGROUND"), "field", 1)
    s.track:SetHeight(2)
    s.track:SetPoint("TOPLEFT", 0, BAR)
    s.track:SetPoint("TOPRIGHT", 0, BAR)
    s.barA = s:CreateTexture(nil, "ARTWORK")
    s.barA:SetTexture(K.WHITE)
    s.barA:SetVertexColor(ar, ag, ab, 0.9)
    s.barA:SetHeight(2)
    s.barA:SetPoint("TOPLEFT", 0, BAR)
    s.barH = s:CreateTexture(nil, "ARTWORK")
    s.barH:SetTexture(K.WHITE)
    s.barH:SetVertexColor(hr, hg, hb, 0.9)
    s.barH:SetHeight(2)
    s.barH:SetPoint("TOPRIGHT", 0, BAR)
    -- flag captures, one pip each
    s.pips = { A = {}, H = {} }
    for i = 1, PIPS do
        for _, side in ipairs({ "A", "H" }) do
            local t = s:CreateTexture(nil, "ARTWORK")
            t:SetTexture(BG.MEDIA .. "node")
            t:SetSize(7, 7)
            s.pips[side][i] = t
        end
    end

    hud.cells = { cell(hud), cell(hud) }
    hud.generals = {}
    for i = 1, 4 do hud.generals[i] = slim(hud) end
    chart = BG.Chart.New(hud)
    Hud.chart = chart
end

-- The map's cog: what it shows, its names, look and size.
function Hud.MenuItems()
    local db = BG.Cfg()
    local S = BG.state
    local def = S and S.def
    local items = {
        { head = "Show" },
        BG.Switch("Map", "map"),
        BG.Switch("Capture timers", "captureTimers"),
        (not def or def.predict) and BG.Switch("Win prediction", "predict") or nil,
        BG.Switch("Team mates", "teamDots"),
        (not def or def.flag) and BG.Switch("Flags", "flagsOnMap") or nil,
        (not def or def.flag) and BG.Switch("Flag carriers", "carriers") or nil,
        (not def or def.generals) and BG.Switch("Generals", "generals") or nil,
        { head = "Names on the map" },
        BG.Choice("Auto", "names", "auto"),
        BG.Choice("All", "names", "all"),
        BG.Choice("Off", "names", "off"),
        { head = "Map" },
        BG.Choice("Dark", "mapStyle", "dark"),
        BG.Choice("Colour", "mapStyle", "colour"),
        { head = "Size" },
        BG.Choice("Small", "mapSize", 170),
        BG.Choice("Medium", "mapSize", 200),
        BG.Choice("Large", "mapSize", 250),
        { head = "More" },
        BG.SettingsItem(),
        BG.HideItem("Hide the map window", "hud", "The map window is"),
    }
    return items
end
function Hud.Menu(owner) BG.Menu(owner, Hud.MenuItems(), 200) end

function Hud.MapSize(S)
    local db = BG.Cfg()
    local w = math.max(170, math.min(440, db.mapSize or 200))
    return w, math.floor(w * (S.def.aspect or 1) + 0.5)
end

---------------------------------------------------------------- the score strip
local function at(o, point, x, y)
    o:ClearAllPoints()
    o:SetPoint(point, hud.score, (point == "RIGHT" and "TOPRIGHT") or (point == "CENTER" and "TOP") or "TOPLEFT", x, y)
end

local function showAll(shown, ...)
    for i = 1, select("#", ...) do select(i, ...):SetShown(shown) end
end

-- Arranges the strip for this kind of battleground; done again only when the kind changes.
local function arrange(style)
    local s = hud.score
    if s.style == style then return end
    s.style = style
    local row = style == "bases" and ROW1 or -STRIP[style] / 2
    at(s.a, "LEFT", style == "siege" and 15 or 1, row)
    at(s.h, "RIGHT", style == "siege" and -15 or -1, row)
    at(s.mid, "CENTER", 0, row)
    at(s.mid2, "CENTER", 0, ROW2)
    showAll(style == "bases", s.a2, s.h2, s.mid2, s.track)
    showAll(style == "siege", s.a3, s.h3, s.ia2, s.ih2)
    showAll(style ~= "flags", s.ia, s.ih)
    if style ~= "bases" then s.barA:Hide() s.barH:Hide() end
    if style == "bases" then
        s.ia:SetTexture(BG.MEDIA .. "node") s.ih:SetTexture(BG.MEDIA .. "node")
        s.ia:SetSize(8, 8) s.ih:SetSize(8, 8)
        at(s.ia, "LEFT", 1, ROW2) at(s.ih, "RIGHT", -1, ROW2)
        at(s.a2, "LEFT", 12, ROW2) at(s.h2, "RIGHT", -12, ROW2)
    elseif style == "siege" then
        -- towers, then graveyards, mirrored on the other side
        s.ia:SetTexture(BG.MEDIA .. "tower") s.ih:SetTexture(BG.MEDIA .. "tower")
        s.ia2:SetTexture(BG.MEDIA .. "node") s.ih2:SetTexture(BG.MEDIA .. "node")
        s.ia:SetSize(11, 11) s.ih:SetSize(11, 11) s.ia2:SetSize(11, 11) s.ih2:SetSize(11, 11)
        at(s.ia, "LEFT", 1, row) at(s.ih, "RIGHT", -1, row)
        s.ia2:ClearAllPoints() s.ia2:SetPoint("LEFT", s.a, "RIGHT", 9, 0)
        s.a3:ClearAllPoints() s.a3:SetPoint("LEFT", s.ia2, "RIGHT", 3, 0)
        s.ih2:ClearAllPoints() s.ih2:SetPoint("RIGHT", s.h, "LEFT", -9, 0)
        s.h3:ClearAllPoints() s.h3:SetPoint("RIGHT", s.ih2, "LEFT", -3, 0)
    end
end

-- Fills the strip and returns how tall it is.
local function scoreLines(S, now, room)
    local s = hud.score
    local def = S.def
    local style = STRIP[def.style] and def.style or "bases"
    arrange(style)
    local a, h = M.Scores()
    local goal = M.Goal()
    local pips = style == "flags" and goal and goal <= PIPS and goal or 0
    for i = 1, PIPS do s.pips.A[i]:SetShown(i <= pips) s.pips.H[i]:SetShown(i <= pips) end
    if style == "siege" then
        s.a:SetText(tostring(M.Count("A", "tower"))) s.a3:SetText(tostring(M.Count("A", "gy")))
        s.h:SetText(tostring(M.Count("H", "tower"))) s.h3:SetText(tostring(M.Count("H", "gy")))
        s.mid:SetText("")
        return STRIP.siege
    end
    s.a:SetText(a and tostring(math.floor(a)) or "-")
    s.h:SetText(h and tostring(math.floor(h)) or "-")
    local wide = math.max(K.TextWidth(s.a:GetText(), 15), K.TextWidth(s.h:GetText(), 15))
    if style == "flags" then
        local ar, ag, ab = BG.SideColor("A")
        local hr, hg, hb = BG.SideColor("H")
        for i = 1, pips do
            local x = 1 + wide + 4 + (i - 1) * 10
            at(s.pips.A[i], "LEFT", x, -STRIP.flags / 2)
            at(s.pips.H[i], "RIGHT", -x, -STRIP.flags / 2)
            s.pips.A[i]:SetVertexColor(ar, ag, ab, i <= (a or 0) and 1 or 0.22)
            s.pips.H[i]:SetVertexColor(hr, hg, hb, i <= (h or 0) and 1 or 0.22)
        end
        local mid = room - 2 * (wide + (pips > 0 and 4 + pips * 10 or 0)) - 12
        s.mid:SetTextColor(K.C("text"))
        s.mid:SetText(K.PickFit(mid, 11, "First to " .. (goal or 3), "to " .. (goal or 3)))
        return STRIP.flags
    end
    -- the line towards the goal
    local half = math.floor((room - 2) / 2)
    local function fill(bar, score)
        local f = (goal and goal > 0 and score) and math.max(0, math.min(1, score / goal)) or 0
        local px = math.floor(half * f + 0.5)
        bar:SetShown(px >= 1)
        bar:SetWidth(math.max(1, px))
        bar.frac = f
    end
    fill(s.barA, a) fill(s.barH, h)
    local mid = room - 2 * wide - 12
    local ba, bh = M.Held("A"), M.Held("H")
    s.a2:SetText(tostring(ba))
    s.h2:SetText(tostring(bh))
    local p = BG.Cfg().predict and M.Predict(now)
    Hud.pred = p and { side = p.side, at = now + p.left, A = p.A, H = p.H, done = p.done, need = p.need } or nil
    Hud.midRoom = mid
    local low = room - 2 * (12 + math.max(K.TextWidth(s.a2:GetText(), 10), K.TextWidth(s.h2:GetText(), 10))) - 12
    if p then
        s.mid2:SetText(K.PickFit(low, 10, Addon.Tr("Final %d : %d"):format(p.A, p.H), ("%d : %d"):format(p.A, p.H)))
    else
        s.mid:SetText("")
        s.mid2:SetText("")
    end
    return STRIP.bases
end

local function predictionText(now)
    local p, s = Hud.pred, hud.score
    if not p then return end
    local name, short = Addon.Tr(BG.SideName(p.side)), p.side == "A" and "A" or "H"
    local t = BG.Clock(p.at - now)
    s.mid:SetTextColor(BG.SideColor(p.side))
    if p.done then
        s.mid:SetText(K.PickFit(Hud.midRoom, 11, Addon.Tr("%s wins"):format(name), name, short))
    else
        -- the room is judged with the widest clock so the wording doesn't flip as the seconds change
        local pick = K.PickFit(Hud.midRoom, 11, Addon.Tr("%s wins in 00:00"):format(name), Addon.Tr("%s in 00:00"):format(name), Addon.Tr("%s in 00:00"):format(short), "00:00")
        s.mid:SetText((pick:gsub("00:00", t)))
    end
end

---------------------------------------------------------------- the title line
local function hex(side)
    local r, g, b = BG.SideColor(side)
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- What the clock's place says, and the widest it gets (so the name beside it keeps still).
local function clockText(S, now)
    local over = S.over
    if over then
        local t = over.winner == "draw" and "Draw" or Addon.Tr("%s won"):format(Addon.Tr(BG.SideName(over.winner)))
        return t, t
    elseif S.preview then
        return "Preview", "Preview"
    end
    return BG.Clock(M.Duration(now)), "00:00"
end

-- The name, and while the window is folded the score beside the clock. The room is judged with the
-- widest score this battleground can show, so the name doesn't change as the points come in. A name
-- too long for its room gives way to the battleground's short one.
local function titleLine(S, w, mini, now)
    local def = S.def
    local _, widest = clockText(S, now)
    local room = BG.TitleRoom(w + 2 * PAD, 2, K.TextWidth(widest, 11) + 4)
    local name = def.name
    local score
    if mini and not S.over and def.style ~= "siege" then
        local a, h = M.Scores()
        if a and h then
            local top = tostring(math.max(M.Goal() or 0, a, h, 0))
            local need = K.TextWidth(top .. " : " .. top, 11) + 10
            if K.TextWidth(name, BG.TITLE) <= room - need then
                room = room - need
            elseif not def.other and K.TextWidth(def.key, BG.TITLE) <= room - need then
                name, room = def.key, room - need
            else
                a = nil
            end
            if a then score = ("%s%d|r : %s%d|r"):format(hex("A"), math.floor(a), hex("H"), math.floor(h)) end
        end
    end
    if not def.other and K.TextWidth(name, BG.TITLE) > room then name = def.key end
    hud.title:SetText(BG.Fit(name, BG.TITLE, room))
    hud.brief:SetText(score or "")
    hud.brief:SetShown(score and true or false)
end

---------------------------------------------------------------- flag carriers and generals
local function paintCell(c, S, f, flagSide, now, w)
    local db = BG.Cfg()
    local fr, fg, fb = BG.SideColor(flagSide or (f.state == "held" and f.side) or "C")
    c.icon:SetVertexColor(fr, fg, fb, 1)
    local pctW = K.TextWidth("100%", 10)
    local room = w - 20 - pctW - 9
    local live = false
    if f.state == "held" then
        local r, g, b = BG.ClassColor(f.class)
        c.name:SetText(BG.Fit(f.name or "Someone", 11, room))
        c.name:SetTextColor(r, g, b, 1)
        if S.preview then
            if f.hp then
                c.bar:SetMinMaxValues(0, 100)
                c.bar:SetValue(f.hp)
                c.pct:SetText(f.hp .. "%")
                live = true
            end
        else
            local unit = f.side == BG.MySide() and E.FriendUnit(f.key) or E.unitOf[f.key or ""]
            live = unit and BG.PaintHealth(c.bar, c.pct, unit) or false
        end
        c.bar:SetStatusBarColor(r, g, b, 0.30)
    else
        local word = (f.state == "down" and "Dropped") or (f.state == "away" and "Returning") or "At base"
        c.name:SetText(K.PickFit(room + pctW, 11, word))
        c.name:SetTextColor(K.C("dim"))
    end
    if not live then c.pct:SetText("") end
    c.bar:SetShown(live)
    c.live = live
end

local function carriers(S, now, w, y)
    local db = BG.Cfg()
    local kind = db.carriers and S.def.flag
    local c1, c2 = hud.cells[1], hud.cells[2]
    c1:SetShown(kind and true or false)
    c2:SetShown(kind == "two")
    if not kind then return y end
    c1:ClearAllPoints() c2:ClearAllPoints()
    if kind == "one" then
        c1:SetPoint("TOPLEFT", PAD, -y)
        c1:SetWidth(w)
        paintCell(c1, S, S.flags.M, nil, now, w)
    else
        -- the flag our side is after first, our own second: side by side when the window has room
        -- for two full names, otherwise one above the other
        local mine = BG.MySide()
        local cw = math.floor((w - 4) / 2)
        local beside = cw - 20 - K.TextWidth("100%", 10) - 9 >= K.TextWidth(("n"):rep(12), 11)
        local w1, w2 = beside and cw or w, beside and (w - cw - 4) or w
        c1:SetPoint("TOPLEFT", PAD, -y)
        c1:SetWidth(w1)
        if beside then c2:SetPoint("TOPLEFT", PAD + cw + 4, -y) else c2:SetPoint("TOPLEFT", PAD, -(y + CELL)) end
        c2:SetWidth(w2)
        paintCell(c1, S, S.flags[BG.Other(mine)], BG.Other(mine), now, w1)
        paintCell(c2, S, S.flags[mine], mine, now, w2)
        if not beside then return y + 2 * CELL + 2 end
    end
    return y + CELL + 2
end

-- Alliance on the left and Horde on the right, as in the score strip; one above another when the
-- window is too narrow for a name and its health side by side.
local function generals(S, now, w, y)
    local db = BG.Cfg()
    local list = db.generals and S.def.generals
    for i = 1, 4 do hud.generals[i]:SetShown(list and list[i] and true or false) end
    if not list then return y end
    local cw = math.floor((w - 4) / 2)
    local pctW = K.TextWidth("100%", 11)
    local lead = 5 + GEN - 4 + 5
    local two = true
    for _, g in ipairs(list) do
        if K.TextWidth(g.name, 11) > cw - lead - pctW - 8 then two = false end
    end
    local rows = { A = 0, H = 0 }
    for i, g in ipairs(list) do
        local c = hud.generals[i]
        local col, rowN = 0, i - 1
        if two then
            col, rowN = g.side == "H" and 1 or 0, rows[g.side]
            rows[g.side] = rowN + 1
        end
        local width = (not two and w) or (col == 0 and cw) or (w - cw - 4)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", PAD + col * (cw + 4), -(y + rowN * GEN))
        c:SetWidth(width)
        c.name:SetText(BG.Fit(g.name, 11, width - lead - pctW - 8))
        if c.faceFor ~= g.key then
            c.faceFor = g.key
            c.face:SetTexture(g.face or "Interface\\Icons\\INV_Misc_QuestionMark")
        end
        local seen = S.generals[g.key]
        local r, gg, b = BG.SideColor(g.side)
        local live, stale = false, false
        if S.preview then
            if seen then
                c.bar:SetMinMaxValues(0, 100)
                c.bar:SetValue(seen.hp)
                c.pct:SetText(seen.hp .. "%")
                live, stale = not seen.stale, seen.stale or false
            end
        elseif seen and seen.unit and BG.PaintHealth(c.bar, c.pct, seen.unit) then
            live = true
        elseif seen and now - seen.at <= (db.keepSeen or 0) then
            stale = true
        end
        if not (live or stale) then c.pct:SetText("") end
        c.bar:SetShown(live or stale)
        c.bar:SetStatusBarColor(r, gg, b, live and 0.6 or 0.25)
        c.side:SetVertexColor(r, gg, b, (live or stale) and 1 or 0.55)
        c.pct:SetAlpha(live and 1 or 0.55)
        c.name:SetAlpha((live or stale) and 1 or 0.7)
        c.face:SetDesaturated(not (live or stale))
        c.face:SetAlpha((live or stale) and 1 or 0.7)
    end
    Hud.genRows = two and math.max(rows.A, rows.H) or #list
    return y + Hud.genRows * GEN - 2
end

---------------------------------------------------------------- putting it together
function Hud.Refresh(S, now)
    if not hud then build() end
    local db = BG.Cfg()
    local def = S.def
    local w, h = Hud.MapSize(S)
    if not hud.dragging and hud:GetScale() ~= (db.scale or 1) then hud:SetScale(db.scale or 1) end
    hud.bg:SetAlpha(db.backdrop or 0.92)
    local mini = db.mapMini and true or false
    titleLine(S, w, mini, now)
    hud.fold:SetIcon(mini and "icon-chevron-right" or "icon-chevron-down")
    hud.score:SetShown(not mini)
    if mini then
        for _, c in ipairs(hud.cells) do c:Hide() end
        for _, c in ipairs(hud.generals) do c:Hide() end
        chart.frame:Hide()
        chart.over:Hide()
        hud:SetSize(w + 2 * PAD, HEAD + 1)
        Hud.w, Hud.h = w + 2 * PAD, HEAD + 1
        Hud.Tick(S, now)
        M.dirty, M.moved = nil, nil
        return
    end
    local strip = scoreLines(S, now, w)
    hud.score:SetHeight(strip)
    predictionText(now)
    local y = HEAD + strip
    Hud.cellY = y
    y = carriers(S, now, w, y)
    chart.frame:SetShown(db.map and true or false)
    chart.over:SetShown(db.map and true or false)
    if db.map then
        chart:Resize(w, h)
        chart.frame:ClearAllPoints()
        chart.frame:SetPoint("TOPLEFT", PAD, -y)
        chart:Refresh(S, now)
        y = y + h + PAD
    else
        y = y + 2
    end
    Hud.genY = y
    y = generals(S, now, w, y)
    if def.generals and db.generals then y = y + PAD end
    hud:SetSize(w + 2 * PAD, y)
    Hud.w, Hud.h = w + 2 * PAD, y
    Hud.Tick(S, now)
    M.dirty, M.moved = nil, nil
end

function Hud.Tick(S, now, second)
    local db = BG.Cfg()
    local mini = db.mapMini and true or false
    if second and S.def.predict and not S.preview and not mini then
        scoreLines(S, now, (Hud.MapSize(S)))
    end
    local t = clockText(S, now)
    if S.over then hud.clock:SetTextColor(BG.SideColor(S.over.winner)) else hud.clock:SetTextColor(K.C("dim")) end
    hud.clock:SetText(t)
    if mini then
        if second then titleLine(S, (Hud.MapSize(S)), true, now) end
        return
    end
    predictionText(now)
    if db.map then
        -- the mouse coming onto the map, or leaving it, can change which names are shown
        local on = chart.frame:IsMouseOver() and true or false
        if on ~= (chart.hover or false) then
            chart.hover = on
            if chart:HoverNames(S) then chart:Refresh(S, now) else chart:Tick(S, now) end
        else
            chart:Tick(S, now)
        end
        -- team mates under the mouse
        if on and GameTooltip then
            local names = (not GameTooltip:IsShown() or Hud.tipOurs) and chart:Hover()
            if names then
                GameTooltip:SetOwner(chart.over, "ANCHOR_CURSOR")
                for _, n in ipairs(names) do GameTooltip:AddLine(Addon.TrText(n), 1, 1, 1) end
                GameTooltip:Show()
                Hud.tipOurs = true
            elseif Hud.tipOurs then
                GameTooltip:Hide()
                Hud.tipOurs = nil
            end
        elseif Hud.tipOurs then
            if GameTooltip then GameTooltip:Hide() end
            Hud.tipOurs = nil
        end
    end
end

-- Health in the flag and general cells, a few times a second (cheap: at most six bars).
function Hud.Health(S, now)
    local db = BG.Cfg()
    if db.mapMini then return end
    local w = Hud.MapSize(S)
    if S.def.flag and db.carriers and Hud.cellY then carriers(S, now, w, Hud.cellY) end
    if S.def.generals and db.generals and Hud.genY then generals(S, now, w, Hud.genY) end
end

function Hud.Show(S, now)
    Hud.Refresh(S, now)
    hud:Show()
end

-- Builds the window afresh the next time it is needed.
function Hud.Reset()
    if hud then hud:Hide() end
    hud, chart, Hud.frame, Hud.chart = nil, nil, nil, nil
end

function Hud.Hide()
    if hud then
        hud:Hide()
        chart:Clear()
        Hud.pred = nil
    end
end
