local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
local SK = Games.SkillCheck
if not (FDJ and SK and Games.Register and Games.Loop and Games.Scores and Games.Party) then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Skill Check, part two: the window, the run of rounds, and playing it with your group.
--
-- R sets the plan and seed. J advertises support for the full rotation.
-- With v4 each guest whispers a single A to the host, who returns a W in seat order.
-- Old hosts and mixed lobbies keep the original v3 rotation and broadcast format.
-- Nothing runs unless the window is open and a round or a countdown is on screen.

local floor, min, max, sin = math.floor, math.min, math.max, math.sin
local SW, SH = SK.SW, SK.SH
local W, H = SW + 32, 566
local FX = SK.FX
local GLOW = "Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft"
local DIGIT = { "1", "2", "3" }
local HOT = { 1.00, 0.48, 0.42 }
local ACCENT, GOOD = SK.Accent, SK.Good
local SOFT = { 0.70, 0.72, 0.77 }
local INTRO, RESULT_T, GRACE, LEAD, QUIET = 2.5, 6, 3, 1, 40
local MEDIA = Games.Media
local CARD_MAX, CARD_MIN, CARD_BASE = 300, 180, 58   -- a result card's height at 100% and at 0%, and the room under it for the name
local RISE, COUNT, HOLD, HOLD_GROUP, FLY = 0.5, 0.9, 0.8, 0.3, 0.4
local DEG = "\194\176"
local INK = { 0.90, 0.92, 0.96 }
local SECS, NEXT_IN, LAST_IN = {}, {}, {}
for i = 0, 30 do SECS[i] = tostring(i) end
for i = 1, 12 do NEXT_IN[i], LAST_IN[i] = "Next round in " .. i, "Final scores in " .. i end
local PCT = {}
for i = 0, 100 do PCT[i] = i .. "%" end
local PLACE = { "1st", "2nd", "3rd" }
local CONFETTI = { { 1.00, 0.82, 0.20 }, ACCENT, GOOD, { 0.45, 0.75, 1.00 }, { 1, 1, 1 } }
local MIN_ROUNDS, MAX_ROUNDS, MAX_PLAYERS = 3, 20, 10

Games.Themes.skill = Games.Themes.skill or { accent = ACCENT, head = { 0.04, 0.05, 0.11 } }

local board = Games.Scores.Make("SK", "skillcheck", {
    max = 1750,
    format = function(v) return Addon.Tr("%.1f a round"):format(v / 10) end,
    title = "YOUR BEST",
    note = "Average points a round.",
})
SK.board = board

local win, ui, loop, snd, plobby
local game
local toSetup, paintSetup, paintResult, paintFinal, beginRound -- set below

local function me() return Games.Wire(FDJ.PlayerName()) end
local function store()
    FojjiCoreDB.skillcheck = FojjiCoreDB.skillcheck or {}
    local s = FojjiCoreDB.skillcheck
    s.off = s.off or {}
    return s
end
local function roundsSet()
    local n = floor(tonumber(store().rounds) or 9)
    return max(MIN_ROUNDS, min(MAX_ROUNDS, n))
end
local function version(L)
    if L and L:IsHost() then
        for _, p in ipairs(L:Players()) do
            if not Games.Same(p, me()) and (not L.hello or L.hello[Games.Key(p)] ~= SK.V) then return 3 end
        end
    end
    return SK.V
end
local function enabledKeys(ver)
    local keys, off = {}, store().off
    for _, d in ipairs(SK.List) do if (ver ~= 3 or d.n <= 17) and not off[d.key] then keys[#keys + 1] = d.key end end
    if #keys == 0 and ver ~= 3 then keys[1] = SK.List[1].key end
    return keys
end
local function nameOf(n)
    local short = Games.Name(n) or "?"
    return "|cff" .. Games.ClassHex(short, true) .. short .. "|r"
end
local function hexOf(c) return ("%02x%02x%02x"):format(floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5)) end

-- ---------------------------------------------------------------- the game
local function configure(g, seed, rounds, keys)
    g.seed, g.rounds, g.keys = seed, rounds, keys
    g.list = SK.Plan(seed, rounds, keys)
end
local function newGame(mode, players)
    local g = { mode = mode, i = 0, total = 0, streak = 0, accSum = 0, per = {}, ans = {}, gone = {},
        phase = "idle", t = 0, redo = 0, since = 0, quiet = 0, players = {}, me = Games.Key(me()) }
    for _, n in ipairs(players or { me() }) do
        if #g.players < MAX_PLAYERS then g.players[#g.players + 1] = n end
    end
    game = g
    return g
end
local function roundSeed(g, i) return (g.seed % 1000003) * 131 + i * 7919 + g.redo * 104729 end
local function totalOf(g, k)
    if g.final and g.final[k] then return g.final[k].total end
    local t = 0
    for i = 1, g.i do
        local a = g.ans[i] and g.ans[i][k]
        if a then t = t + a.pts end
    end
    return t
end
local function accOf(g, k)
    if g.final and g.final[k] then return g.final[k].acc end
    local t = 0
    for i = 1, g.i do
        local a = g.ans[i] and g.ans[i][k]
        if a then t = t + a.acc end
    end
    return g.i > 0 and floor(t / g.i + 0.5) or 0
end
-- the mini-game this player did best at: name, average accuracy
local function bestOf(g)
    local name, top
    for _, d in ipairs(SK.List) do
        local s = g.per[d.key]
        if s and s.n > 0 and (not top or s.sum / s.n > top) then name, top = d.name, s.sum / s.n end
    end
    return name, top and floor(top + 0.5) or 0
end
local function ranked(g)
    local list = {}
    for _, n in ipairs(g.players) do
        local k = Games.Key(n)
        list[#list + 1] = { name = n, key = k, total = totalOf(g, k), acc = accOf(g, k), now = g.ans[g.i] and g.ans[g.i][k] }
    end
    table.sort(list, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        return (a.key or "") < (b.key or "")
    end)
    local rank
    for i, e in ipairs(list) do
        if i == 1 or e.total ~= list[i - 1].total then rank = i end
        e.rank = rank
    end
    return list
end
SK._ranked = ranked

-- ---------------------------------------------------------------- painting the play page
local function setBar(frac)
    local w = floor(max(0, min(1, frac)) * SW)
    if ui.barW ~= w then
        ui.barW = w
        ui.bar:SetShown(w > 0)
        if w > 0 then ui.bar:SetWidth(w) end
    end
end
local function paintHud()
    local g = game
    if not (g and ui) then return end
    ui.hud:Set("round", g.rounds and (max(1, g.i) .. "/" .. g.rounds) or "")
    ui.hud:Set("score", g.phase == "final" and g.mode == "solo" and "" or Games.Commas(g.total))
    ui.hud:Set("streak", not g.lives and g.streak > 1 and ("x" .. g.streak) or "")
    ui.hud.flame:SetShown(not g.lives and g.streak > 1)
    for i, gem in ipairs(ui.shields) do
        gem:SetShown(g.lives ~= nil)
        if g.lives then
            local lit = i <= g.lives
            gem:SetAlpha(lit and 1 or .24)
            gem:SetDesaturated(not lit)
        end
    end
end
-- the top strip, left: which mini-game, and its one line
local function setHead(name, line)
    ui.hud:Set("name", "|cff" .. ("%02x%02x%02x"):format(floor(ACCENT[1] * 255 + 0.5), floor(ACCENT[2] * 255 + 0.5), floor(ACCENT[3] * 255 + 0.5))
        .. (name or "") .. "|r" .. (line and line ~= "" and ("   " .. line) or ""))
end
-- one pip a round: coloured by how each went, the round being played a little bigger
local function paintPips()
    local g = game
    local n = g and g.rounds or 0
    local step = n > 12 and 11 or 14
    for i = 1, MAX_ROUNDS do
        local p = ui.pips[i]
        p:SetShown(i <= n)
        if i <= n then
            local a = g.ans[i] and g.ans[i][g.me]
            local now = i == g.i and not g.over
            local size = now and 11 or 8
            p:SetSize(size, size)
            p:ClearAllPoints()
            p:SetPoint("CENTER", ui.hud, "RIGHT", -196 - (n - i) * step, 0)
            if a then
                local c = a.broke and HOT or a.acc >= 80 and GOOD or a.acc >= 40 and Games.Gold or HOT
                p:SetVertexColor(c[1], c[2], c[3], 1)
            elseif now then
                p:SetVertexColor(1, 1, 1, 1)
            elseif i < g.i then
                p:SetVertexColor(HOT[1], HOT[2], HOT[3], 0.6)
            else
                p:SetVertexColor(1, 1, 1, 0.22)
            end
        end
    end
    local name = ui.hud.blocks.name
    name.value:SetWidth(max(120, SW - 220 - n * step))
    if name.shown then Games.Stage.Fit(name.value, Addon.TrText(name.shown), 15, name.value:GetWidth() - 4, 10) end
end
local function showView(r)
    for _, v in pairs(ui.views) do v:Hide() end
    ui.view = nil
    if not r then return end
    local v = ui.views[r.key]
    if not v then
        v = CreateFrame("Frame", nil, ui.stage)
        v:SetAllPoints(ui.stage)
        v.def = r.def
        r.def.build(v)
        ui.views[r.key] = v
    end
    v.r, v.live = r, true
    v:Show()
    r.def.paint(v, r)
    FX.Fade(v, 0.18)
    ui.view = v
end
local function page(which)
    if ui.drills then ui.drills:Hide() end
    ui.setup:SetShown(which == "setup")
    ui.play:SetShown(which == "play")
    if ui.page ~= which then
        ui.page = which
        FX.Fade(which == "setup" and ui.setup or ui.play, 0.16)
    end
end
-- ---------------------------------------------------------------- result cards
-- When a round ends the stage clears and every player gets a card standing on it: who they are, what
-- they answered (drawn, where a picture says it better), their percentage and points. The better the
-- answer the taller the card. The window's loop moves them and goes back to sleep when they are up.
local function classOf(name)
    local short = Games.Name(name)
    Games.ClassHex(short) -- looks the class up if we have not met this player yet
    local known = FojjiCoreDB and FojjiCoreDB.gameClasses
    return known and Games.Find(known, short) or nil
end
local function rgbOf(name)
    local hex = Games.ClassHex(Games.Name(name) or "?", true)
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255, (tonumber(hex:sub(3, 4), 16) or 255) / 255, (tonumber(hex:sub(5, 6), 16) or 255) / 255
end
-- rounds in a row at 80% or better, up to the round on screen
local function streakOf(g, k, n)
    local s = 0
    for i = n or g.i, 1, -1 do
        local a = g.ans[i] and g.ans[i][k]
        if not (a and a.acc >= 80) then break end
        s = s + 1
    end
    return s
end
-- How n cards share the stage: width of one, the gap, and where the first starts. They never touch,
-- never leave the stage, and never get wider than is comfortable to read.
function SK.CardLayout(n)
    n = max(1, n)
    local gap = n > 6 and 6 or 14
    local w = min(160, floor((SW - 32 - (n - 1) * gap) / n))
    return w, gap, floor((SW - (n * w + (n - 1) * gap)) / 2)
end
SK.CardSizes = { max = CARD_MAX, min = CARD_MIN, base = CARD_BASE }
local function showCards(on)
    ui.res:SetShown(on)
    if ui.share and ui.share:IsShown() then Games.RefreshHeader(win) end
    for i, c in ipairs(ui.cards) do c.label:SetShown(on and i <= ui.anim.n) end
end
local function hideCards()
    local A = ui.anim
    A.on, A.landAt, A.finale, A.stamp = false, nil, nil, nil
    ui.stamp:Hide()
    showCards(false)
end
local function strip(note, label, fn, quit)
    ui.note:SetText(note or "")
    ui.sub:SetText(note or "")
    ui.next:SetShown(label ~= nil)
    if label then ui.next:SetLabel(label) end
    ui.nextFn = fn
    ui.risk:Hide()
    ui.quit:SetLabel(game and game.returnTo and "Results" or "Menu")
    ui.quit:SetShown(quit and true or false)
    ui.share:Hide()
    ui.count:SetText("")
    ui.countN = nil
end
-- the line at the top of the results: what was asked for
local function setChip(text, r, g, b)
    ui.chip.text:SetText(text or "")
    ui.chipSw:SetShown(r ~= nil)
    if r then ui.chipSw:SetColorTexture(r, g, b, 1) end
end
local function card(i)
    local c = ui.cards[i]
    if c then return c end
    c = CreateFrame("Frame", nil, ui.res)
    c.fill = c:CreateTexture(nil, "BACKGROUND")
    c.fill:SetAllPoints()
    local shadow = Kit.Gradient(c, "VERTICAL", { .015, .02, .058 }, .79, 0, "BACKGROUND", 1)
    shadow:SetAllPoints()
    c.track = c:CreateTexture(nil, "BORDER")
    c.track:SetSize(1, 4)
    c.track:SetPoint("BOTTOMLEFT", 0, 0)
    c.track:SetColorTexture(.92, .93, 1, .17)
    c.level = c:CreateTexture(nil, "BORDER", nil, 1)
    c.level:SetPoint("LEFT", c.track)
    c.level:SetSize(1, 4)
    c.band = c:CreateTexture(nil, "BORDER")
    c.band:SetPoint("TOPLEFT")
    c.band:SetPoint("TOPRIGHT")
    c.band:SetHeight(6)
    c.disc = c:CreateTexture(nil, "ARTWORK")
    c.disc:SetTexture(MEDIA .. "sk-disc-big", nil, nil, "TRILINEAR")
    c.icon = c:CreateTexture(nil, "ARTWORK", nil, 1)
    c.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    c.icon:SetPoint("CENTER", c.disc, "CENTER")
    c.letter = Kit.Text(c, 18, { 0.06, 0.06, 0.08 }, "CENTER")
    c.letter:SetPoint("CENTER", c.disc, "CENTER")
    c.letter:SetShadowColor(0, 0, 0, 0)
    -- the answer: words, a colour, or a small drawing
    local art = CreateFrame("Frame", nil, c)
    c.art = art
    c.ans = Kit.Text(art, 13, INK, "CENTER")
    c.ans:SetPoint("CENTER")
    c.ans:SetWordWrap(true)
    c.cap = Kit.Text(art, 11, INK, "CENTER")
    c.cap:SetPoint("BOTTOM", 0, 0)
    c.sw = art:CreateTexture(nil, "ARTWORK")
    c.sw:SetPoint("CENTER")
    c.g1 = art:CreateTexture(nil, "ARTWORK")
    c.g2 = art:CreateTexture(nil, "ARTWORK", nil, 2)
    c.gd = art:CreateTexture(nil, "ARTWORK", nil, 1)
    c.gd:SetTexture(MEDIA .. "sk-disc", nil, nil, "TRILINEAR")
    c.gr = art:CreateTexture(nil, "ARTWORK", nil, 2)
    c.gr:SetTexture(MEDIA .. "sk-ring", nil, nil, "TRILINEAR")
    c.lines = {}
    c.pct = Kit.Text(c, 34, C.white, "CENTER")
    c.pts = Kit.Text(c, 15, Games.Gold, "CENTER")
    c.crown = ui.res:CreateTexture(nil, "OVERLAY")
    c.crown:SetTexture(MEDIA .. "sk-crown", nil, nil, "TRILINEAR")
    c.crown:SetVertexColor(Games.Gold[1], Games.Gold[2], Games.Gold[3])
    c.crown:SetSize(30, 30)
    c.crown:SetPoint("BOTTOM", c, "TOP", 0, 3)
    c.crown:Hide()
    c.glow = ui.res:CreateTexture(nil, "BORDER")
    c.glow:SetTexture(GLOW)
    c.glow:SetBlendMode("ADD")
    c.glow:SetPoint("CENTER", c, "TOP", 0, -60)
    c.glow:SetAlpha(0)
    -- under the card: name, running total, and a flame for a run of good rounds
    local l = CreateFrame("Frame", nil, ui.res)
    l:SetHeight(CARD_BASE - 4)
    l.name = Kit.Text(l, 14, C.white, "CENTER")
    l.name:SetPoint("TOP", 0, -2)
    l.total = Kit.Text(l, 14, INK, "CENTER")
    l.total:SetPoint("TOP", 0, -19)
    l.flame = l:CreateTexture(nil, "ARTWORK")
    l.flame:SetTexture(MEDIA .. "hl-flame")
    l.flame:SetSize(14, 14)
    l.flame:SetPoint("TOP", -9, -36)
    l.streak = Kit.Text(l, 12, { 1.00, 0.66, 0.30 }, "LEFT")
    l.streak:SetPoint("LEFT", l.flame, "RIGHT", 1, 0)
    c.label = l
    ui.cards[i] = c
    return c
end
-- What the player answered, on their card. A drawn circle is redrawn from its outline, a colour is a
-- swatch, an angle, a cut or a size gets a little diagram; anything else is said in words.
local PX, PY = {}, {}
local function artLine(c, i, thick)
    local l = c.lines[i]
    if not l then
        l = c.art:CreateLine(nil, "ARTWORK")
        l:SetColorTexture(INK[1], INK[2], INK[3], 1)
        c.lines[i] = l
    end
    l:SetThickness(thick)
    l:Show()
    return l
end
local function drawAnswer(c, key, e, w, zone, narrow)
    local art = c.art
    c.sw:Hide()
    c.g1:Hide()
    c.g2:Hide()
    c.gd:Hide()
    c.gr:Hide()
    for i = 1, #c.lines do c.lines[i]:Hide() end
    c.cap:SetText("")
    c.ans:SetText("")
    local mine = e.mine
    local sr, sg, sb = SK.Unhex(mine)
    if sr then
        c.sw:SetSize(min(zone - 6, w - 16), zone - 6)
        c.sw:SetColorTexture(sr, sg, sb, 1)
        c.sw:Show()
        return "swatch"
    end
    if type(mine) ~= "string" then
        c.ans:SetText(e.ans or "")
        return "words"
    end
    local num = tonumber(mine:match("%d+%.?%d*"))
    if key == "circle" and e.extra then
        local n = SK.Inline(e.extra, PX, PY)
        if n >= 2 then
            local side = min(zone - 6, w - 16)
            for k = 2, n do
                local l = artLine(c, k - 1, narrow and 2 or 3)
                l:SetStartPoint("CENTER", art, (PX[k - 1] - 0.5) * side, (PY[k - 1] - 0.5) * side)
                l:SetEndPoint("CENTER", art, (PX[k] - 0.5) * side, (PY[k] - 0.5) * side)
            end
            return "shape"
        end
    elseif key == "angle" and num and mine:find(DEG, 1, true) then
        local len = min(zone - 24, (w - 16) / 2)
        local a = num * math.pi / 180
        c.g1:SetSize(len * 2, 3)
        c.g1:SetColorTexture(INK[1], INK[2], INK[3], 0.8)
        c.g1:ClearAllPoints()
        c.g1:SetPoint("CENTER", art, "BOTTOM", 0, 16)
        c.g1:Show()
        local l = artLine(c, 1, 3)
        l:SetStartPoint("BOTTOM", art, 0, 16)
        l:SetEndPoint("BOTTOM", art, math.cos(a) * len, 16 + math.sin(a) * len)
        c.cap:SetText(mine)
        return "angle"
    elseif key == "split" and num and mine:find("cut at", 1, true) then
        local bw = w - 18
        c.g1:SetSize(bw, 14)
        c.g1:SetColorTexture(0.42, 0.46, 0.56, 1)
        c.g1:ClearAllPoints()
        c.g1:SetPoint("CENTER", art, "CENTER", 0, 8)
        c.g1:Show()
        c.g2:SetSize(3, 26)
        c.g2:SetColorTexture(1, 1, 1, 1)
        c.g2:ClearAllPoints()
        c.g2:SetPoint("CENTER", art, "CENTER", (min(100, num) / 100 - 0.5) * bw, 8)
        c.g2:Show()
        c.cap:SetText(num .. "%")
        return "split"
    elseif key == "size" and (mine == "spot on" or mine:find("too ", 1, true)) then
        local off = mine == "spot on" and 0 or (mine:find("big", 1, true) and (num or 0) or -(num or 0))
        local base = (zone - 16) * 0.6
        local size = max(6, min(zone - 16, base * (1 + off / 100)))
        c.gd:SetSize(size, size)
        c.gd:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
        c.gd:ClearAllPoints()
        c.gd:SetPoint("CENTER", art, "CENTER", 0, 7)
        c.gd:Show()
        c.gr:SetSize(base, base)
        c.gr:SetVertexColor(GOOD[1], GOOD[2], GOOD[3], 1)
        c.gr:ClearAllPoints()
        c.gr:SetPoint("CENTER", art, "CENTER", 0, 7)
        c.gr:Show()
        c.cap:SetText(mine)
        return "size"
    end
    c.ans:SetText(e.ans or mine)
    return "words"
end
-- a few coloured specks flying off the top of a card; plain animations, gone in under a second
local function burst(c, far)
    if not c.bits then
        c.bits = {}
        for i = 1, 14 do
            local t = ui.res:CreateTexture(nil, "OVERLAY", nil, 2)
            local col = CONFETTI[(i - 1) % #CONFETTI + 1]
            t:SetColorTexture(col[1], col[2], col[3], 1)
            t:SetSize(7, 7)
            t:SetAlpha(0)
            local g = t:CreateAnimationGroup()
            local mv = g:CreateAnimation("Translation")
            mv:SetDuration(0.9)
            if mv.SetSmoothing then mv:SetSmoothing("OUT") end
            local fade = g:CreateAnimation("Alpha")
            fade:SetFromAlpha(1)
            fade:SetToAlpha(0)
            fade:SetDuration(0.9)
            if fade.SetSmoothing then fade:SetSmoothing("IN") end
            c.bits[i] = { t = t, g = g, mv = mv }
        end
    end
    for i, b in ipairs(c.bits) do
        local a = i / 14 * 2 * math.pi + math.random() * 0.4
        local d = (50 + math.random() * 60) * (far or 1)
        b.t:ClearAllPoints()
        b.t:SetPoint("CENTER", c, "TOP", 0, -30)
        b.mv:SetOffset(math.cos(a) * d, math.sin(a) * d * 0.7 + 30)
        if b.g:IsPlaying() then b.g:Stop() end
        b.g:Play()
    end
end
local function settle(c)
    c.fin = true
    c:SetHeight(c.h1)
    if c.pctTo then c.pct:SetText(PCT[c.pctTo]) end
    c.crown:SetShown(c.crownOn)
    c.track:Show()
    c.level:SetShown(c.accuracy > 0)
end
-- the points leave the card and arrive in the total at the top
local function fly(c)
    local score = ui.hud.blocks.score.value
    local x1, y1 = c.pts:GetCenter()
    local x2, y2 = score:GetCenter()
    if not (x1 and y1 and x2 and y2) then return end
    local f = ui.fly
    f:SetText(c.pts:GetText() or "")
    f:ClearAllPoints()
    f:SetPoint("CENTER", c.pts, "CENTER", 0, 0)
    f.move:SetOffset(x2 - x1, y2 - y1)
    if f.group:IsPlaying() then f.group:Stop() end
    f.group:Play()
end
local function snapCards()
    local A = ui.anim
    for i = 1, A.n do settle(ui.cards[i]) end
    A.on, A.landAt, A.finale = false, nil, nil
    ui.stamp:SetShown(A.stamp and true or false)
    showCards(true)
    paintHud()
end
-- up past its height by a few per cent, then back: the card arrives with some weight
local function back(k)
    local t = k - 1
    return 1 + 2.4 * t * t * t + 1.4 * t * t
end
-- one frame of the cards coming up; false once they are all in place
local function animStep(dt)
    local A = ui.anim
    if not A.on then return false end
    A.t = A.t + dt
    local t = A.t - A.hold
    if t < 0 then return true end
    if not ui.res:IsShown() then
        -- the stage clears, and what was asked for is written across the top
        showCards(true)
        FX.Fade(ui.res, 0.25)
        FX.PopIn(ui.chip, 0.1, 1.08)
        SK.Play("whoosh")
    end
    local busy = false
    for i = 1, A.n do
        local c = ui.cards[i]
        if not c.fin then
            local k = (t - c.delay) / RISE
            k = k < 0 and 0 or k > 1 and 1 or k
            c:SetHeight(max(1, c.h1 * back(k)))
            local kc = (t - c.delay - 0.2) / COUNT
            kc = kc < 0 and 0 or kc > 1 and 1 or kc
            if c.pctTo then
                -- quick at first, slowing as it nears the number; three spaced ticks on your own card
                local val = floor(c.pctTo * SK.Ease(kc) + 0.5)
                if c.pctNow ~= val then
                    if c.me and val > 0 and kc >= c.tickAt then
                        c.tickAt = kc + 0.36
                        SK.Play("sk-mark")
                    end
                    c.pctNow = val
                    c.pct:SetText(PCT[val])
                end
            end
            if k >= 1 and kc >= 1 then
                settle(c)
                Games.Pop(c.pct, c.good and 1.35 or 1.15, 0.25)
                if c.crownOn then
                    FX.PopIn(c.crown, 0, 1.24)
                    if A.finale then Games.Glint(c.crown, "gold", 46, true) end
                end
                if c.burstOn and Games.Motion() then burst(c, c.pctTo == 100 and 1.35 or 1) end
                if c.good then FX.Flash(c.glow, 0.85, 0.7) end
                if c.poor then FX.Shake(c) end
                if c.me and not A.final then
                    if Games.Motion() then fly(c) end
                    A.landAt = A.t + FLY
                end
            else
                busy = true
            end
        end
    end
    if A.landAt then
        if A.t >= A.landAt then
            A.landAt = nil
            paintHud()
            ui.hud:Pop("score")
        else
            busy = true
        end
    end
    if not busy then
        A.on = false
        if A.finale then
            A.finale = nil
            SK.Play("done")
            if A.stamp then
                ui.stamp:Show()
                FX.PopIn(ui.stamp, 0, 1.4)
            end
        end
    end
    return busy
end
-- list: { name, ans, mine, extra, big (0..100, counts up) or bigText, sub, h, crown, burst, total, streak, delay }, best first
local function layCards(list, animate, hold)
    local n = #list
    local w, gap, x0 = SK.CardLayout(n)
    local narrow = w < 100
    local zone = narrow and 46 or 62
    local A = ui.anim
    A.n = n
    for i, e in ipairs(list) do
        local c = card(i)
        local l = c.label
        local x = list.drills and 168 or x0 + (i - 1) * (w + gap) + w / 2
        c:ClearAllPoints()
        c:SetPoint("BOTTOM", ui.stage, "BOTTOMLEFT", x, CARD_BASE)
        c:SetWidth(w)
        l:ClearAllPoints()
        l:SetPoint("TOP", ui.stage, "BOTTOMLEFT", x, CARD_BASE - 4)
        l:SetWidth(w + gap - 2)
        local cr, cg, cb = rgbOf(e.name)
        c.fill:SetColorTexture(0.13 + cr * 0.12, 0.14 + cg * 0.12, 0.18 + cb * 0.12, 1)
        c.band:SetColorTexture(cr, cg, cb, 1)
        local face = narrow and 30 or 42
        c.disc:SetSize(face, face)
        c.icon:SetSize(face + 2, face + 2)
        c.disc:ClearAllPoints()
        c.disc:SetPoint("TOP", 0, narrow and -12 or -14)
        local class = classOf(e.name)
        local coords = class and type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[class]
        if type(coords) == "table" and coords[4] then
            c.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
            c.icon:Show()
            c.disc:Hide()
            c.letter:SetText("")
        else
            c.icon:Hide()
            c.disc:Show()
            c.disc:SetVertexColor(cr, cg, cb)
            c.letter:SetText(((Games.Name(e.name) or "?"):match("^[\1-\127\194-\244][\128-\191]*") or "?"):upper())
        end
        c.art:ClearAllPoints()
        c.art:SetPoint("TOP", 0, narrow and -46 or -60)
        c.art:SetSize(w - 6, zone)
        c.ans:SetWidth(w - 8)
        c.cap:SetWidth(w - 6)
        if c.narrow ~= narrow then
            c.narrow = narrow
            Kit.SetFont(c.pct, narrow and 20 or 29)
            Kit.SetFont(c.pts, narrow and 12 or 14)
            Kit.SetFont(c.ans, narrow and 10 or 13)
            Kit.SetFont(c.cap, narrow and 10 or 11)
            Kit.SetFont(l.name, narrow and 11 or 14)
            Kit.SetFont(l.total, narrow and 12 or 14)
        end
        c.kind = drawAnswer(c, list.key, e, w, zone, narrow)
        if e.big then SK.Tone(c.pct, e.big) else c.pct:SetTextColor(1, 1, 1) end
        c.pct:SetAlpha(e.dim and 0.5 or 1)
        c.glow:SetSize(w * 1.8, 200)
        c.glow:SetVertexColor(cr, cg, cb)
        c.me = Games.Key(e.name) == (game and game.me)
        c.good = (e.big and e.big >= 80) or (e.crown and true) or false
        c.poor = e.big ~= nil and e.big < 40
        c.pctTo, c.pctNow, c.tickAt = e.big, nil, 0.04
        if e.bigText then c.pct:SetText(e.bigText) end
        c.pts:SetText(e.sub or "")
        c.h1 = floor(max(CARD_MIN, min(CARD_MAX, e.h)))
        local extra = floor((c.h1 - CARD_MIN) * .50)
        c.pct:ClearAllPoints()
        c.pct:SetPoint("TOP", 0, -(narrow and 110 or 123) - extra)
        c.pts:ClearAllPoints()
        c.pts:SetPoint("TOP", 0, -(narrow and 140 or 159) - extra)
        c.accuracy = min(100, max(0, e.acc or 0))
        local tone = c.accuracy >= 80 and GOOD or c.accuracy >= 40 and Games.Gold or HOT
        c.track:SetWidth(w)
        c.track:Hide()
        c.level:SetWidth(max(1, floor(w * c.accuracy / 100 + .5)))
        c.level:SetColorTexture(unpack(tone))
        c.level:Hide()
        c.w, c.x = w, x
        c.delay, c.crownOn, c.burstOn, c.fin = e.delay or 0, e.crown and true or false, e.burst and true or false, false
        c.crown:Hide()
        l.name:SetWidth(w + gap - 4)
        l.name:SetWordWrap(true)
        l.name:SetSpacing(2)
        l.name:SetText(nameOf(e.name))
        local font = narrow and 11 or 14
        Kit.SetFont(l.name, font)
        while font > 8 and l.name:GetStringHeight() > 31 do
            font = font - 1
            Kit.SetFont(l.name, font)
        end
        local tall = narrow or l.name:GetStringHeight() > 19
        l.total:ClearAllPoints()
        l.total:SetPoint("TOP", 0, tall and -34 or -19)
        l.total:SetText(e.total or "")
        local streak = not tall and e.streak or 0
        local flame = 12 + 2 * min(streak, 6)   -- the flame grows with the run
        l.flame:SetSize(flame, flame)
        l.flame:SetShown(streak > 1)
        l.streak:SetText(streak > 1 and ("x" .. streak) or "")
        c:Show()
    end
    for i = n + 1, #ui.cards do
        ui.cards[i]:Hide()
        ui.cards[i].crown:Hide()
        ui.cards[i].label:Hide()
    end
    A.final, A.stamp, A.landAt = list.final, list.stamp, nil
    ui.stamp:Hide()
    if not animate then return snapCards() end
    A.t, A.hold, A.on, A.finale = 0, hold or 0, true, list.finale
    for i = 1, n do
        local c = ui.cards[i]
        c:SetHeight(1)
        if c.pctTo then c.pct:SetText(PCT[0]) end
    end
    showCards((hold or 0) <= 0)
    if win:IsShown() then loop:Start() end
end
-- how long between one card and the next: a real beat with a few players, quicker with a crowd
local function beat(n) return n <= 4 and 0.45 or n <= 6 and 0.3 or 0.2 end
-- this round's cards: best on the left, and they come up from the other end, so the best is last
local function paintCards(animate)
    local g = game
    local list, top = { key = g.r and g.r.key }, 0
    for seat, n in ipairs(g.players) do
        local k = Games.Key(n)
        local a = g.ans[g.i] and g.ans[g.i][k]
        local acc = a and a.acc or 0
        if a and acc > top then top = acc end
        list[#list + 1] = { name = n, seat = seat, acc = acc, got = a ~= nil, mine = a and a.mine, extra = a and a.extra,
            ans = a and a.mine or (g.gone[k] and "Left" or "No answer"),
            big = acc, dim = not a, sub = "+" .. (a and a.pts or 0), h = CARD_MIN + (CARD_MAX - CARD_MIN) * acc / 100,
            burst = acc == 100 and k == g.me, total = Games.Commas(totalOf(g, k)), streak = streakOf(g, k) }
    end
    table.sort(list, function(a, b)
        if a.acc ~= b.acc then return a.acc > b.acc end
        return a.seat < b.seat
    end)
    for i, e in ipairs(list) do
        e.crown = #list > 1 and e.got and e.acc > 0 and e.acc == top
        e.delay = (#list - i) * beat(#list)
    end
    -- a beat before they rise; alone it is a longer one, so you see how the round went first
    -- (each game's reveal gets to finish first; none is long)
    local reveal = g.r and g.r.def.revealTime or 0.45
    layCards(list, animate, animate and (g.mode == "solo" and max(HOLD, reveal + 0.25) or HOLD_GROUP) or 0)
end

local function paintIntro()
    local g = game
    local r = g.r
    showView(nil)
    hideCards()
    ui.badge:Hide()
    local intro = ui.intro
    intro:Show()
    intro.name:SetText(r.def.name)
    intro.say:SetText(r.def.promptFor and r.def.promptFor(r.p) or r.def.prompt)
    for _, line in ipairs({ intro.name, intro.say }) do
        local size, width = line == intro.name and 64 or 22, line == intro.name and 634 or 668
        Kit.SetFont(line, size)
        local actual = line:GetStringWidth()
        if actual > width then Kit.SetFont(line, max(11, floor(size * width / actual) - 1)) end
    end
    intro.count:SetText("")
    intro.step = nil
    -- the game's own icon does its turn at the top (see each game's intro), the name arrives under it, then 3, 2, 1
    SK.IntroReset(intro, r.key)
    if r.def.intro then r.def.intro(intro, 0) end
    FX.PopIn(intro.name, 0.05, 1.15)
    FX.PopIn(intro.say, 0.25, 1.08)
    local title = g.lives and (g.risk and "Risk +100" or "Survival") or g.replayRound and Addon.Tr("Replay round %d"):format(g.replayRound) or g.practice and "Practice"
    setHead(r.def.name, title or ("Round " .. g.i .. " of " .. g.rounds))
    setChip("")
    strip("")
    paintHud()
    paintPips()
end

-- ---------------------------------------------------------------- rounds
local hostNext, hostWrap, hostCheck, endParty, finishSolo

function beginRound(i)
    local g = game
    if not g or g.over then return end
    local old = g.r
    if old and not old.done then old.done = true end
    g.i = i
    local seed = g.replaySeed or roundSeed(g, i)
    g.r = SK.NewRound(g.list[i], seed, g.practiceLevel or SK.Level(g.list, i), g.ver == 3)
    g.r.seed = seed
    g.phase, g.t, g.since, g.quiet = "intro", 0, 0, 0
    g.deadline = INTRO + g.r.limit + GRACE
    g.rev = nil
    if ui then
        page("play")
        paintIntro()
        setBar(0)
        if win:IsShown() then loop:Start() end
    end
end

local function practice(key, result, level, replay)
    if not key or plobby:Active() then return end
    local g = newGame("solo")
    g.practice, g.returnTo, g.practiceLevel = true, result, level
    if replay then
        local prior = result.ans[replay][result.me]
        g.replaySeed, g.replayRound, g.before = prior.seed, replay, prior.acc
    end
    configure(g, math.random(1, 999999999), 1, { key })
    beginRound(1)
end

local function nextSolo()
    local g = game
    if not g or g.mode ~= "solo" or g.phase ~= "result" then return end
    if g.practice then practice(g.r.key, g.returnTo, g.practiceLevel) elseif g.lives == 0 or g.i >= g.rounds then finishSolo() else beginRound(g.i + 1) end
end

function paintResult(animate)
    local g = game
    if not (g and ui) then return end
    local r = g.r
    ui.intro:Hide()
    ui.badge:Hide()
    setBar(0)
    if r then
        -- the line across the top says what was asked for; each card says what its player did
        local target = r.target or ""
        local tr, tg, tb = SK.Unhex(target)
        setChip("|cff" .. hexOf(ACCENT) .. Addon.Tr(r.def.name) .. "|r" .. (tr and "   " .. Addon.Tr("Target") or target ~= "" and ("   " .. Addon.Tr("Target") .. " " .. Addon.TrText(target)) or ""), tr, tg, tb)
    end
    if g.phase == "wait" then
        hideCards()
        local got, all = 0, 0
        for _, n in ipairs(g.players) do
            local k = Games.Key(n)
            if not g.gone[k] then
                all = all + 1
                if g.ans[g.i] and g.ans[g.i][k] then got = got + 1 end
            end
        end
        strip(g.ver == SK.V and not g.host and "Waiting for results" or Addon.Tr("Answers  %d / %d"):format(got, all))
    elseif g.phase == "result" then
        if g.mode == "solo" then
            local comparison = g.before and Addon.Tr("Before %d%%  ·  Now %d%%"):format(g.before, r.acc)
            local last = g.i >= g.rounds or g.lives == 0
            if g.lives then
                local info = last and (g.lives == 0 and Addon.Tr("Game over") or Addon.Tr("Survival"))
                    or (Addon.Tr("Next") .. "   " .. Addon.Tr(SK.ByKey[g.list[g.i + 1]].name))
                comparison = (g.verdict or "") .. info
            end
            strip(comparison, g.replayRound and "New round" or g.practice and "Try again" or last and "See results" or "Next", nextSolo, g.practice or not last)
            if g.lives and not last then
                ui.risk:Show()
                if animate and g.verdict ~= "" then Games.Pop(ui.sub, 1.08, .20) end
            end
        elseif g.host then
            -- the host can move things on; otherwise the next round comes by itself
            strip(nil, g.i >= g.rounds and "Final scores" or "Next", hostNext)
        else
            strip(nil)
        end
        if g.mode == "party" then
            local left = (g.interval or RESULT_T) - g.t
            ui.countN = left > 0 and min(12, floor(left) + 1) or 0
            ui.count:SetText((g.i >= g.rounds and LAST_IN or NEXT_IN)[ui.countN] or "")
        end
        paintCards(animate)
    end
end

-- Build the shortlist only at the end of solo play. Practice never changes the selected mix.
local function drills(g)
    local rows = {}
    for i, d in ipairs(SK.List) do
        local p = g.per[d.key]
        if p and p.n > 0 then
            rows[#rows + 1] = { d = d, order = i, avg = p.sum / p.n, n = p.n }
        end
    end
    if #rows == 0 then return end
    table.sort(rows, function(a, b)
        if a.avg == b.avg then return a.order < b.order end
        return a.avg < b.avg
    end)
    local box = ui.drills
    if not box then
        box = CreateFrame("Frame", nil, ui.res)
        ui.drills, box.rows = box, {}
        box:SetPoint("BOTTOMLEFT", 278, CARD_BASE)
        box:SetSize(395, CARD_MAX)
        local title = Kit.Text(box, 18, C.white, "LEFT")
        title:SetPoint("TOPLEFT", 0, -3)
        title:SetText("Practice")
        box.note = Kit.Text(box, 12, SOFT, "LEFT")
        box.note:SetPoint("TOPLEFT", 0, -30)
    end
    box.note:SetText("Replay your lowest round. Practice is unranked.")
    for i = 1, 5 do
        local entry, b = rows[i], box.rows[i]
        if entry and not b then
            b = CreateFrame("Button", nil, box)
            box.rows[i] = b
            b:SetPoint("TOPLEFT", 0, -55 - (i - 1) * 50)
            b:SetSize(395, 44)
            Kit.Fill(b, {.20, .23, .30}, .50)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetSize(23, 23)
            b.icon:SetPoint("LEFT", 12, 0)
            b.name = Kit.Text(b, 14, C.white, "LEFT")
            b.name:SetPoint("LEFT", 47, 0)
            b.rail = b:CreateTexture(nil, "BORDER")
            b.rail:SetPoint("LEFT", 194, 0)
            b.rail:SetSize(128, 6)
            b.rail:SetColorTexture(.06, .07, .11, 1)
            b.score = b:CreateTexture(nil, "ARTWORK")
            b.score:SetPoint("LEFT", b.rail, "LEFT")
            b.score:SetHeight(6)
            b.pct = Kit.Text(b, 15, C.white, "RIGHT")
            b.pct:SetPoint("RIGHT", -16, 0)
            local shine = b:CreateTexture(nil, "HIGHLIGHT")
            shine:SetAllPoints()
            shine:SetColorTexture(.72, .84, 1, .11)
            b:SetScript("OnEnter", function(self)
                Kit.Tip(self, self.def.name, {self.def.prompt, self.rounds == 1 and "1 round" or (self.rounds .. " rounds")})
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            b:SetScript("OnClick", function(self)
                if game and game.mode == "solo" and game.phase == "final" then
                    GameTooltip:Hide()
                    SK.Play("sk-join")
                    -- Rehearse at the difficulty of the weakest attempt in this run.
                    local low, replay
                    for i, key in ipairs(game.list) do
                        local answer = key == self.def.key and game.ans[i] and game.ans[i][game.me]
                        if answer and (not low or answer.acc < low) then
                            low, replay = answer.acc, i
                        end
                    end
                    if replay then practice(self.def.key, game, SK.Level(game.list, replay), replay) end
                end
            end)
        end
        if b then b:SetShown(entry ~= nil) end
        if entry then
            b.def, b.rounds = entry.d, entry.n
            local v = math.max(0, math.min(100, entry.avg))
            local tint = v >= 85 and {.32,.89,.62} or v >= 60 and Games.Gold or {1,.49,.42}
            b.icon:SetTexture(MEDIA .. "sk-i-" .. entry.d.key, nil, nil, "TRILINEAR")
            b.icon:SetVertexColor(unpack(ui.setup.rows[entry.d.n].tint))
            b.name:SetText(entry.d.name)
            b.pct:SetText(floor(v + .5) .. "%")
            b.score:SetColorTexture(unpack(tint))
            b.score:SetWidth(max(.01, 1.28 * v))
            b.score:SetShown(v > 0)
        end
    end
    box:Show()
    if Games.Motion() then FX.Fade(box, .2) end
    return true
end

-- The last screen: everyone's card again, tallest for the most points, the winner crowned.
function paintFinal(best, revisiting)
    local g = game
    if not (g and ui) then return end
    page("play")
    showView(nil)
    ui.intro:Hide()
    ui.badge:Hide()
    setBar(0)
    local solo = g.mode == "solo"
    local order = ranked(g)
    local top = max(1, order[1] and order[1].total or 0)
    local narrow = #order > 6
    local list = {}
    for i, e in ipairs(order) do
        -- last place comes up first, the winner last
        list[i] = { name = e.name, acc = e.acc, ans = solo and "Accuracy" or (PLACE[e.rank] or (e.rank .. "th")), bigText = solo and (e.acc .. "%") or Games.Commas(e.total),
            delay = (#order - i) * beat(#order),
            sub = solo and (g.i .. " rounds") or e.acc .. (narrow and "%" or "% average"), h = CARD_MIN + (CARD_MAX - CARD_MIN) * e.total / top,
            crown = not solo and e.rank == 1 and e.total > 0, burst = (not solo and e.rank == 1 and e.total > 0 and not g.why) or best }
    end
    list.drills = solo and drills(g)
    list.final, list.finale, list.stamp = true, not g.why, solo and best
    g.personalBest = best
    layCards(list, not revisiting, 0.2)
    paintPips()
    local name, acc = bestOf(g)
    local bestAt = name and Addon.Tr("Best at %s, %d%%"):format(Addon.Tr(name), acc) or ""
    setHead(g.lives and "Survival" or "Final scores", "")
    if solo then
        setChip("Final score  |cff" .. hexOf(Games.Gold) .. Games.Commas(g.total) .. "|r")
        if g.lives then
            bestAt = (g.lives == 0 and Addon.Tr("Game over") or Addon.Tr("Survival")) .. "    " .. g.i .. "/" .. g.rounds
                .. "      " .. Addon.Tr("Best") .. "   |cffffd55c" .. Games.Commas(g.record) .. "|r"
        end
        strip(bestAt, "Play again", function() SK._start(nil, g.lives ~= nil) end, true)
    else
        local first = order[1]
        local tied = order[2] and order[2].rank == 1
        setChip(g.why and "Game over" or tied and "Tied for first" or first and first.total > 0 and Addon.Tr("%s wins!"):format(nameOf(first.name)) or "Final scores")
        strip(g.why or (name and Addon.Tr("You were best at %s, %d%%"):format(Addon.Tr(name), acc) or ""), "Menu", function() toSetup() end)
    end
    -- the result as one line for guild chat
    if not g.why and not g.lives and IsInGuild and IsInGuild() then
        ui.shareText = SK.ShareLine(g, order, best)
        ui.share:SetLabel(g.shared and "Shared" or "Share to guild")
        ui.share:SetEnabled(not g.shared)
        ui.share:ClearAllPoints()
        ui.share:SetPoint("RIGHT", ui.quit:IsShown() and ui.quit or ui.next, "LEFT", -8, 0)
        ui.share:Show()
    end
    paintHud()
end

SK._paintFinal = function(best) paintFinal(best) end

-- "Skill Check: Fojji Riya won with 972 (71%), then Doney Burger 857 (63%)", kept inside one chat line
function SK.ShareLine(g, order, best)
    local function plainName(n) return Games.Name(n) or "?" end
    local text
    if g.mode == "solo" then
        local e = order[1]
        text = ("Skill Check: %s points, %d%% average"):format(Games.Commas(e and e.total or g.total or 0), e and e.acc or 0)
        local name, acc = bestOf(g)
        if name then text = text .. (", best at %s (%d%%)"):format(name, acc) end
        if best then text = text .. ". A new best!" end
        return text
    end
    local first = order[1]
    if not first then return nil end
    local tied = order[2] and order[2].total == first.total
    if tied then
        text = ("Skill Check: tied for first at %s. %s (%d%%)"):format(Games.Commas(first.total), plainName(first.name), first.acc)
    else
        text = ("Skill Check: %s won with %s (%d%%)"):format(plainName(first.name), Games.Commas(first.total), first.acc)
    end
    for i = 2, #order do
        local e = order[i]
        local bit = (i == 2 and not tied and ", then " or ", ") .. ("%s %s (%d%%)"):format(plainName(e.name), Games.Commas(e.total), e.acc)
        if #text + #bit > 240 then
            text = text .. (", and %d more"):format(#order - i + 1)
            break
        end
        text = text .. bit
    end
    return text
end

function finishSolo()
    local g = game
    if not g or g.over then return end
    g.over, g.phase = true, "final"
    local avg = g.rounds > 0 and g.total / g.rounds or 0
    local best
    if g.lives then
        local saved = store()
        -- Keep a bounded set of personal scores, compared only with the same mix.
        local records = saved.survival or {}
        saved.survival = records
        local mask, previous = SK.Mask(g.keys), 0
        for i = #records, 1, -1 do
            if records[i].mask == mask then
                previous = records[i].total
                table.remove(records, i)
                break
            end
        end
        best = g.total > previous
        g.record = max(previous, g.total)
        table.insert(records, 1, {mask=mask, total=g.record})
        if #records > 12 then table.remove(records) end
    else
        best = board:Submit(floor(avg * 10 + 0.5))
    end
    paintFinal(best)
    Games.Notify("skill")
end

function endParty(why)
    local g = game
    if not g or g.mode ~= "party" or g.over then return end
    g.over, g.phase, g.why = true, "final", why
    local r = g.r
    if r and not r.done then r.done = true end
    if plobby:Active() then plobby:Leave(true) end
    -- a game played to the end counts towards your best
    if not why and g.rounds and g.i >= g.rounds then board:Submit(floor(g.total / g.rounds * 10 + 0.5)) end
    Games.Notify("skill")
    if ui then paintFinal() end
end

local function reveal(n)
    local g = game
    if not g or g.over or g.mode ~= "party" or n ~= g.i or g.revealed == n then return end
    g.revealed = n
    local r = g.r
    if r and not r.done then
        -- out of time on this screen too: score whatever is there
        if g.phase == "play" then r.def.timeout(r) else SK.Done(r, 0, "No answer", "") end
    end
    if game ~= g or g.over then return end
    g.phase, g.t = "result", 0
    paintResult(true)
end

-- Only results cross the wire. Derive the score locally, including the streak.
local function answer(g, k, acc, mine, extra)
    local pts = SK.Points(acc, streakOf(g, k, g.i - 1))
    return { acc = acc, pts = pts, mine = mine:gsub("[|~;%c]", ""):sub(1, 20),
        extra = extra and #extra == 28 and extra:match("^[0-9a-z]+$") or nil }
end
local function writeResults(g)
    local out, row = {}, g.ans[g.i] or {}
    for i, player in ipairs(g.players) do
        local a = row[Games.Key(player)]
        out[i] = a and (a.acc .. ";" .. a.mine:gsub("[|~;%c]", ""):sub(1, 20) .. ";" .. (a.extra or "")) or "-"
    end
    return table.concat(out, "~")
end
local function readResults(g, text)
    local row, i = {}, 0
    for data in text:gmatch("[^~]+") do
        i = i + 1
        if i > #g.players then return end
        if data ~= "-" then
            local acc, mine, extra = data:match("^(%d+);([^;]*);([0-9a-z]*)$")
            acc = tonumber(acc)
            if not acc or acc > 100 or #mine > 20 or #extra > 28 then return end
            local k = Games.Key(g.players[i])
            row[k] = answer(g, k, acc, mine, extra)
        end
    end
    if i ~= #g.players then return end
    g.ans[g.i] = row
    g.streak = streakOf(g, g.me)
    if not row[g.me] and g.r.pts then
        g.total = max(0, g.total - g.r.pts)
        local record = g.per[g.r.key]
        if record then record.sum = record.sum - g.r.acc end
    end
    return true
end

function hostWrap()
    local g = game
    if not (g and g.host) or g.over or g.revealed == g.i then return end
    if g.ver == SK.V then plobby:Send("W", g.i, writeResults(g))
    else plobby:Send("W", g.i) end
    reveal(g.i)
end
-- The last packet also settles missed reveals, without another round trip.
local function finalScores(g)
    local scores = {}
    for i, n in ipairs(g.players) do
        local k = Games.Key(n)
        scores[i] = totalOf(g, k) .. ":" .. accOf(g, k)
    end
    return table.concat(scores, ",")
end
local function settleScores(g, text)
    local row, i = {}, 0
    if not g.rounds then return end
    for pair in text:gmatch("[^,]+") do
        local t, a = pair:match("^(%d+):(%d+)$")
        t, a = tonumber(t), tonumber(a)
        i = i + 1
        if not g.players[i] or not t or t > g.rounds * 175 or a > 100 then return end
        row[Games.Key(g.players[i])] = { total = t, acc = a }
    end
    if i ~= #g.players or not row[g.me] then return end
    g.final, g.i = row, g.rounds
    -- A remote scoreboard cannot create a personal best on this character.
    g.total = min(g.total, row[g.me].total)
end

function hostNext()
    local g = game
    if not (g and g.host) or g.over or (g.phase ~= "lead" and g.phase ~= "result") then return end
    if g.i >= g.rounds then
        plobby:Send("E", finalScores(g))
        endParty()
        return
    end
    plobby:Send("R", g.i + 1, g.seed, g.rounds, ("%x"):format(SK.Mask(g.keys)), g.ver)
    beginRound(g.i + 1)
end
-- everyone still here has answered: no need to wait out the clock
function hostCheck()
    local g = game
    if not (g and g.host) or g.over or g.i < 1 or g.revealed == g.i then return end
    local got = g.ans[g.i] or {}
    for _, n in ipairs(g.players) do
        local k = Games.Key(n)
        if not g.gone[k] and not got[k] then return end
    end
    hostWrap()
end

SK.onDone = function(r)
    local g = game
    if not g or g.r ~= r or g.over then return end
    local v = ui and ui.view
    if v and v.r == r then
        v.live = false
        r.def.paint(v, r)
    end
    local pts, streak = SK.Points(r.acc, g.streak)
    -- Solo survival runs never submit a leaderboard score. Risk applies to one round.
    if g.lives then
        local broke = r.acc < (g.risk and 80 or 60)
        r.broke = broke
        local restore = streak > 0 and streak % 3 == 0 and g.lives < 3
        g.verdict = ""
        if broke then
            g.lives = g.lives - 1
            g.verdict = "|cffff8370" .. Addon.Tr("Shield broken") .. "|r     "
        elseif restore then
            g.lives = g.lives + 1
            g.verdict = "|cff77ffad" .. Addon.Tr("Shield  +%d"):format(1) .. "|r     "
        end
        if g.risk and not broke then
            pts = pts + 100
            g.verdict = "|cffffd55c+100|r    " .. g.verdict
        end
        if ui then
            paintHud()
            if broke or restore then Games.Pop(ui.shields[broke and g.lives + 1 or g.lives], 1.65, .25) end
        end
        g.risk = nil
    end
    g.streak, g.total, g.accSum = streak, g.total + pts, g.accSum + r.acc
    local s = g.per[r.key]
    if not s then
        s = { sum = 0, n = 0 }
        g.per[r.key] = s
    end
    s.sum, s.n = s.sum + r.acc, s.n + 1
    g.ans[g.i] = g.ans[g.i] or {}
    g.ans[g.i][g.me] = { acc = r.acc, pts = pts, mine = r.mine, extra = r.extra, seed = r.seed, broke = r.broke }
    r.pts = pts
    SK.Play(r.acc == 100 and "sk-perfect" or r.acc >= 80 and "good" or r.acc >= 40 and "ok" or "miss")
    if ui then
        -- the answer plays out on the stage; the points reach the total when your card lands
        g.rev = 0
        if v and v.r == r and r.def.reveal then r.def.reveal(v, r, 0) end
        paintPips()
        Games.Pop(ui.pips[g.i], 1.7, 0.25)
    end
    if g.mode == "solo" then
        -- a moment to see how it went on the stage, then the card comes up
        g.phase = "result"
        paintResult(true)
        return
    end
    local short = r.mine:gsub("[~|;%c]", ""):sub(1, 20)
    if g.ver == SK.V then
        if not g.host and g.revealed ~= g.i then
            local round = g.i
            local function submit()
                plobby:Whisper(plobby.host, "A", round, r.acc, pts, short, r.extra or "")
            end
            submit()
            C_Timer.After(1.6, function()
                if game == g and not g.over and g.i == round and g.phase == "wait" and g.revealed ~= round then submit() end
            end)
        end
    else
        plobby:Send("A", g.i, r.acc, pts, short, r.extra or "")
    end
    if g.revealed ~= g.i then g.phase = "wait" end
    paintResult()
    hostCheck()
end

local function tick(dt)
    local g = game
    if not g then
        loop:Stop()
        return
    end
    -- a slow glow at the foot of the stage, for as long as anything is going on
    ui.clock = ui.clock + dt
    ui.glow:SetAlpha((g.phase == "play" or not Games.Motion()) and 0.08 or 0.10 + 0.04 * sin(ui.clock * 1.3))
    if g.over then
        -- only the last cards coming up are left to do
        if not animStep(dt) then loop:Stop() end
        return
    end
    g.t = g.t + dt
    if g.rev and (g.phase == "result" or g.phase == "wait") then
        -- the round's answer playing out on the stage
        local r, v = g.r, ui.view
        g.rev = g.rev + dt / (r and r.def.revealTime or 0.45)
        if r and v and v.r == r and r.def.reveal then r.def.reveal(v, r, g.rev >= 1 and 1 or g.rev) end
        if g.rev >= 1 then g.rev = nil end
    end
    if g.phase == "intro" then
        local elapsed = g.lives and g.i > 1 and g.t * 1.5 or g.t
        setBar(elapsed / INTRO)
        local r = g.r
        if r.def.intro then r.def.intro(ui.intro, elapsed) end
        local step = elapsed < 0.7 and 0 or elapsed < 1.3 and 3 or elapsed < 1.9 and 2 or 1
        if ui.intro.step ~= step then
            ui.intro.step = step
            if step > 0 then
                ui.intro.count:SetText(DIGIT[step])
                FX.PopIn(ui.intro.count, 0, 1.3)
                FX.Ripple(ui.intro.ring, 1.25, 0.5)
                SK.Play("count")
            end
        end
        if elapsed >= INTRO then
            local r = g.r
            g.phase, g.t = "play", 0
            ui.barSec = nil
            ui.bar:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
            ui.intro:Hide()
            setHead(r.def.name, r.def.promptFor and r.def.promptFor(r.p) or r.def.prompt)
            ui.badgeN = nil
            strip(nil)
            r.def.start(r)
            showView(r)
        end
    elseif g.phase == "play" then
        local r = g.r
        r.t = r.t + dt
        if r.def.step then r.def.step(r, dt) end
        if not r.done and r.t >= r.limit then r.def.timeout(r) end
        if game ~= g or g.over then return end
        if not r.done then
            r.def.paint(ui.view, r)
            if r.def.idle then r.def.idle(ui.view, r) end
            if r.def.noTimer then
                setBar(0)
            else
                local left = r.limit - r.t
                setBar(left / r.limit)
                -- the round badge in the corner counts the seconds down
                local n = left > 0 and floor(left) + 1 or 0
                if ui.badgeN ~= n then
                    if not ui.badgeN then
                        ui.badge:Show()
                        FX.PopIn(ui.badge)
                    end
                    ui.badgeN = n
                    ui.badge.num:SetText(SECS[n] or "")
                    if n <= 3 then
                        ui.badge.ring:SetVertexColor(HOT[1], HOT[2], HOT[3], 1)
                        Games.Pop(ui.badge.num, 1.4, 0.2)
                    else
                        ui.badge.ring:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
                    end
                end
                -- the last three seconds: the bar turns warm and ticks softly
                local sec = left <= 3 and floor(left) + 1 or 0
                if ui.barSec ~= sec then
                    ui.barSec = sec
                    if sec > 0 then
                        ui.bar:SetColorTexture(HOT[1], HOT[2], HOT[3], 1)
                        if not r.def.quiet then SK.Play("count") end
                    else
                        ui.bar:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
                    end
                end
            end
        end
    elseif g.phase == "result" then
        -- alone, the loop sleeps as soon as the card is up; in a group it also counts down to the next round
        if not animStep(dt) and g.mode == "solo" then loop:Stop() end
        if g.mode == "party" then
            local left = (g.interval or RESULT_T) - g.t
            local n = left > 0 and min(12, floor(left) + 1) or 0
            if ui.countN ~= n then
                ui.countN = n
                ui.count:SetText((g.i >= g.rounds and LAST_IN or NEXT_IN)[n] or "")
            end
        end
    end
    if g.mode ~= "party" then return end
    if g.host then
        if g.phase == "lead" then
            -- Finish delivering a split roster before starting the first clock.
            if g.t >= LEAD and (not plobby.fast or (FDJ.Comm.Busy() == 0 and plobby:Room(60) >= 1)) then
                hostNext()
            elseif g.t >= 25 then
                plobby:Leave()
                endParty("Chat is busy. Try again in a moment.")
            end
        elseif g.phase == "result" then
            if g.t >= (g.interval or RESULT_T) then hostNext() end
        elseif g.revealed ~= g.i then
            g.since = g.since + dt
            if g.since >= g.deadline then hostWrap() end
        end
    else
        g.quiet = g.quiet + dt
        if g.ver == SK.V and g.i == g.rounds and g.phase == "result" and g.t >= RESULT_T + 4 then
            endParty()
        elseif g.quiet >= QUIET then endParty("Lost contact with the host.") end
    end
end

-- ---------------------------------------------------------------- starting and stopping
local function startSolo(seed, survival)
    if game and game.mode == "party" and not game.over then return end
    local g = newGame("solo")
    if survival then g.lives = 3 end
    configure(g, seed or math.random(1, 999999999), survival and MAX_ROUNDS or roundsSet(), enabledKeys())
    beginRound(1)
    return g
end

local function pStart(L)
    local g = newGame("party", L:Players())
    g.host = L:IsHost() and true or false
    Games.Notify("skill")
    if g.host then
        g.ver = version(L)
        g.interval = g.ver == 3 and 12 or RESULT_T
        configure(g, math.random(1, 999999999), roundsSet(), enabledKeys(g.ver))
        g.phase = "lead"
    else
        g.phase = "sync"
    end
    if not ui then return end
    page("play")
    showView(nil)
    ui.intro:Hide()
    hideCards()
    setBar(0)
    ui.badge:Hide()
    setChip("")
    setHead("Skill Check", "")
    strip("Starting...")
    ui.hud:Set("round", "")
    ui.hud:Set("score", "0")
    ui.hud:Set("streak", "")
    ui.hud.flame:Hide()
    for _, gem in ipairs(ui.shields) do gem:Hide() end
    paintPips()
    loop:Start()
end

function toSetup()
    game = nil
    if not ui then return end
    if loop then loop:Stop() end
    hideCards()
    showView(nil)
    page("setup")
    paintSetup(true)
end

plobby = Games.Party.Make("SKP", "Skill Check", {
    hello = SK.V, fastRelay = true,
    guildBusy = function() return game and not game.over end,
    canStart = function(L) return #L:Players() >= 2 and #enabledKeys(version(L)) > 0 end,
    onLobby = function() if paintSetup and ui and not (game and game.mode == "party") then paintSetup() end end,
    onJoined = function()
        if game and game.mode == "solo" then game = nil end
        SK.Show()
        toSetup()
    end,
    onStart = function(L)
        SK.Show()
        pStart(L)
    end,
    onLeft = function(_, who)
        local g = game
        if not (g and g.mode == "party") or g.over then return end
        local k = Games.Key(who)
        if k then g.gone[k] = true end
        if g.phase == "wait" or g.phase == "result" then paintResult() end
        hostCheck()
    end,
    onClosed = function(_, why)
        if game and game.mode == "party" and not game.over then endParty(why)
        elseif ui and not game then ui.setup.notice = why end
        Games.Notify("skill")
    end,
    onMessage = function(L, sub, rest, from)
        local g = game
        local fromHost = Games.Same(from, L.host)
        if not (g and g.mode == "party") or g.over then
            -- joined after the start: step back out and wait for the next game
            if fromHost and (sub == "R" or sub == "W") and L:Active() and not L.started and not L:IsHost() then
                L:Leave(true)
                if ui then
                    ui.setup.notice = "That game has already started."
                    paintSetup()
                end
            end
            return
        end
        if sub == "R" and fromHost and not g.host then
            local n, seed, rounds, mask, ver = rest:match("^(%d+)~(%d+)~(%d+)~(%x+)~(%d+)$")
            n, seed, rounds, ver = tonumber(n), tonumber(seed), tonumber(rounds), tonumber(ver)
            if not n then return end
            if ver ~= SK.V and ver ~= 3 then return endParty("You and the host have different versions of the addon.") end
            if #mask > 5 or seed > 999999999 or tonumber(mask, 16) >= 2 ^ (ver == 3 and 17 or #SK.List) then return end
            local keys = SK.Unmask(tonumber(mask, 16))
            if rounds < MIN_ROUNDS or rounds > MAX_ROUNDS or n < 1 or n > rounds or #keys == 0 then return end
            if n <= g.i then return end
            if g.seed and (g.seed ~= seed or g.rounds ~= rounds or g.ver ~= ver or g.mask ~= mask) then return end
            if not g.seed then
                configure(g, seed, rounds, keys)
                g.ver, g.mask, g.interval = ver, mask, ver == 3 and 12 or RESULT_T
            end
            beginRound(n)
        elseif sub == "W" and fromHost and not g.host then
            local n, data = rest:match("^(%d+)~?(.*)$")
            if tonumber(n) ~= g.i or g.i < 1 or g.revealed == g.i then return end
            if g.ver == SK.V then
                if not readResults(g, data) then return end
                -- A late client must not overwrite the accepted result with its local timeout.
                if not g.r.done then
                    g.r.done, g.r.acc, g.r.mine = true, 0, "No answer"
                    if ui.view then ui.view.live = false end
                    g.rev = nil
                end
                paintHud()
                paintPips()
            end
            g.quiet = 0
            reveal(g.i)
        elseif sub == "E" and fromHost and not g.host then
            if rest ~= "" then settleScores(g, rest) end
            if not g.rounds then return endParty("Missed the start of the game.") end
            endParty()
        elseif sub == "A" then
            local n, acc, pts, mine, extra = rest:match("^(%d+)~(%d+)~(%d+)~([^~]*)~?([0-9a-z]*)$")
            n, acc, pts = tonumber(n), tonumber(acc), tonumber(pts)
            local k = Games.Key(from)
            if not (n and k) or n < 1 or n ~= g.i or acc > 100 or pts > 175 or k == g.me or g.gone[k] then return end
            if g.ver == SK.V and (not g.host or g.revealed == n) then return end
            local known = false
            for _, p in ipairs(g.players) do if Games.Key(p) == k then known = true break end end
            if not known then return end
            g.ans[n] = g.ans[n] or {}
            if g.ans[n][k] then return end
            g.ans[n][k] = answer(g, k, acc, mine, extra)
            if n == g.i and ui and (g.phase == "wait" or g.phase == "result") then paintResult() end
            hostCheck()
        end
    end,
})

-- ---------------------------------------------------------------- the setup page
-- Display order is independent of the wire bit order.
local groups = {
    { "Timing", {1, .74, .39}, "reaction", "stop", "rhythm", "aim", "orbit" },
    { "Memory", {.42, .84, .82}, "sequence", "chimp", "digits", "pattern", "track" },
    { "Precision", {.70, .66, 1}, "angle", "circle", "split", "size", "colour" },
    { "Focus", {.54, .76, 1}, "ink", "count", "class", "typing", "pairs" },
}
local function paintTile(b)
    local on = not b.off
    local a = b.tint
    local k = b.hover and .22 or on and .105 or .018
    b.fill:SetColorTexture(.065 + a[1] * k, .075 + a[2] * k, .105 + a[3] * k, 1)
    b.pip:SetAlpha(on and 1 or .18)
    b.dot:SetVertexColor(a[1], a[2], a[3], on and 1 or .4)
    b.name:SetAlpha((on or b.hover) and 1 or .66)
    b.mark:SetVertexColor(a[1], a[2], a[3], on and 1 or .32)
    b.mark:SetTexCoord(on and .5 or 0, on and 1 or .5, 0, 1)
end

function paintSetup(fresh)
    if not ui then return end
    local s, L = ui.setup, plobby
    local lobby = L:Active() and not L.started
    local host = lobby and L:IsHost()
    local guest = lobby and not host
    local players = lobby and L:Players() or {}
    local count = #players
    local ver = version(L)
    local keys = enabledKeys(ver)
    s.grid:SetShown(not guest)
    s.guest:SetShown(guest and true or false)
    if not guest then
        local off = store().off
        for i, b in ipairs(s.rows) do
            b.locked = ver == 3 and i > 17
            b.off = off[b.key] or b.locked
            b.rail:SetShown(not lobby and s.focus == b)
            paintTile(b)
        end
        s.pick:SetText("Skill mix   |cffb2baca" .. #keys .. " / " .. (ver == 3 and 17 or #SK.List) .. "|r")
        s.all:SetEnabled(#keys < (ver == 3 and 17 or #SK.List))
        local best = board:Best()
        s.best:SetText(ver == 3 and "Classic mix  ·  Someone has an older version" or best and Addon.Tr("Best   %.1f pts per round"):format(best / 10) or "")
        local room = max(125, 500 - s.pick:GetStringWidth())
        s.best:SetWidth(room)
        s.best:SetWordWrap(true)
        s.rounds:SetText(tostring(roundsSet()))
        s.less:SetEnabled(roundsSet() > MIN_ROUNDS)
        s.more:SetEnabled(roundsSet() < MAX_ROUNDS)
        if fresh and Games.Motion() then FX.Fade(s.grid, .15) end
    else
        s.wait:SetText(Addon.Tr("Waiting for %s to start"):format(nameOf(L.host)))
    end
    local group = FDJ.GroupChannel()
    s.hostBtn:SetLabel(group == "RAID" and "Invite raid" or group and "Invite group" or "Play together")
    s.start:SetShown(not lobby)
    s.hostBtn:SetShown(not lobby)
    local guild = not lobby and Games.Party.CanAskGuild(L.kind)
    s.ask:SetShown(guild)
    if s.guild ~= guild or s.group ~= group then
        s.guild, s.group = guild, group
        s.survival:SetWidth(guild and 115 or 156)
        s.msg:SetWidth(guild and 115 or 162)
        s.hostBtn:SetWidth(guild and 144 or 164)
        s.hostBtn:SetPoint("TOPLEFT", guild and 468 or 392, -445)
        s.start:SetWidth(guild and 118 or 172)
        s.start:SetPoint("TOPLEFT", guild and 620 or 566, -445)
        for _, b in ipairs(s.playButtons) do
            for size = guild and 14 or 15, 10, -1 do
                Kit.SetFont(b.label, size)
                if b.label:GetStringWidth() <= b:GetWidth() - 10 then break end
            end
        end
    end
    s.inviteRow:SetShown(host and count < MAX_PLAYERS or false)
    s.go:SetShown(host and true or false)
    s.go:SetEnabled(host and count >= 2 and #keys > 0 or false)
    s.go:SetLabel(count < 2 and "Waiting for players" or #keys == 0 and "Select a skill" or "Start game")
    s.leave:SetShown(lobby and true or false)
    s.leave:SetLabel(host and "Close lobby" or "Leave lobby")
    s.leave:ClearAllPoints()
    s.leave:SetPoint("TOPLEFT", s, "TOPLEFT", guest and 606 or 408, -453)
    s.lobbyTitle:SetShown(host and true or false)
    s.lobbyTitle:SetText(Addon.Tr("Lobby   |cffb2baca%d / %d|r"):format(count, MAX_PLAYERS))
    s.practice:SetShown(not lobby)
    local nextSeen = {}
    for i = 1, MAX_PLAYERS do
        local n, row, seat = players[i], s.names[i], s.seats[i]
        row:SetShown(host and n ~= nil or false)
        local leader = n and Games.Same(n, L.host)
        local label = n and nameOf(n) or ""
        seat.text:SetText(n and label or "|cff818995Open seat|r")
        seat.role:SetText(leader and "Host" or n and Games.Same(n, me()) and "You" or "")
        seat.num:SetText(("%02d"):format(i))
        seat.fill:SetAlpha(n and 1 or .34)
        if n then
            nextSeen[n] = true
            row:SetText((leader and "|cffffce7a* |r" or "") .. label)
            if s.seen and not s.seen[n] then
                FX.Fade(guest and seat or row, .18)
                if not fresh and not Games.Same(n, me()) then SK.Play("sk-join") end
            end
        end
    end
    s.seen = nextSeen
    if lobby then s.notice = nil end
    s.msg:SetText(s.notice or "")
    s.survival:SetShown(not lobby and not s.notice)
    if s.notice and not lobby and not s.noticeTimer then
        s.noticeTimer = C_Timer.NewTimer(5, function()
            s.notice, s.noticeTimer = nil, nil
            s.msg:SetText("")
            s.survival:SetShown(not plobby:Active())
        end)
    end
end

local function build()
    local f = Kit.Window("FojjiCoreSkillCheck", "Skill Check", W, H)
    f:SetFrameStrata("DIALOG")
    win = f
    SK.win = f
    ui = { views = {}, cards = {} }
    local th = Games.Dress(f, "skill") or Games.Themes.skill
    snd = Games.Sound("skill", f)
    SK.snd = snd

    -- the play page: one light strip along the top, and the stage
    local play = CreateFrame("Frame", nil, f)
    play:SetPoint("TOPLEFT", 0, -40)
    play:SetPoint("BOTTOMRIGHT")
    ui.play = play
    local hud = CreateFrame("Frame", nil, play)
    hud:SetPoint("TOPLEFT", 16, -2)
    hud:SetPoint("TOPRIGHT", -16, -2)
    hud:SetHeight(32)
    local tint = Kit.Gradient(hud, "HORIZONTAL", { .14, .20, .32 }, .8, .19)
    tint:SetAllPoints()
    hud.blocks = {}
    local function block(key, size, color, side, x)
        local fs = Kit.Text(hud, size, color, side)
        fs:SetPoint(side, hud, side, x, 0)
        hud.blocks[key] = { value = fs }
    end
    block("name", 15, { 0.86, 0.88, 0.92 }, "LEFT", 10)
    block("score", 22, Games.Gold, "RIGHT", -4)
    block("streak", 14, { 1.00, 0.66, 0.30 }, "RIGHT", -96)
    block("round", 12, SOFT, "RIGHT", -150)
    hud.flame = hud:CreateTexture(nil, "ARTWORK")
    hud.flame:SetTexture(MEDIA .. "hl-flame")
    hud.flame:SetSize(18, 18)
    hud.flame:SetPoint("RIGHT", hud.blocks.streak.value, "LEFT", -1, 0)
    hud.flame:Hide()
    function hud:Set(key, text)
        local b = self.blocks[key]
        text = tostring(text == nil and "" or text)
        if b.shown ~= text then
            b.shown = text
            if key == "name" then
                Games.Stage.Fit(b.value, Addon.TrText(text), 15, math.max(120, b.value:GetWidth() - 4), 10)
            else b.value:SetText(text) end
        end
    end
    function hud:Pop(key) Games.Pop(self.blocks[key].value, 1.3, 0.22) end
    ui.hud = hud
    ui.shields = {}
    for i = 1, 3 do
        local gem = hud:CreateTexture(nil, "ARTWORK")
        gem:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\DungeonJournal\\mark-shield")
        gem:SetVertexColor(.49, .85, 1)
        gem:SetSize(17, 17)
        gem:SetPoint("RIGHT", hud, "RIGHT", -123 + (i - 1) * 17, 0)
        gem:Hide()
        ui.shields[i] = gem
    end
    ui.pips = {}
    for i = 1, MAX_ROUNDS do
        local t = hud:CreateTexture(nil, "ARTWORK")
        t:SetTexture(MEDIA .. "sk-disc", nil, nil, "TRILINEAR")
        t:Hide()
        ui.pips[i] = t
    end

    local stage = CreateFrame("Frame", nil, play)
    stage:SetSize(SW, SH)
    stage:SetPoint("TOPLEFT", 16, -36)
    if stage.SetClipsChildren then stage:SetClipsChildren(true) end
    stage:EnableMouse(true) -- a stray drag on the stage must not move the window mid-round
    ui.glow = stage:CreateTexture(nil, "BACKGROUND", nil, -7)
    ui.glow:SetTexture(GLOW)
    ui.glow:SetBlendMode("ADD")
    ui.glow:SetVertexColor(th.accent[1], th.accent[2], th.accent[3])
    ui.glow:SetSize(SW * 1.2, 360)
    ui.glow:SetPoint("CENTER", stage, "BOTTOM", 0, 0)
    ui.glow:SetAlpha(0.10)
    ui.clock = 0
    local back = stage:CreateTexture(nil, "BACKGROUND", nil, -8)
    back:SetAllPoints()
    back:SetColorTexture(0.06, 0.06, 0.09, 0.96)
    ui.stage = stage

    -- the seconds left, in a ring in the corner
    local badge = CreateFrame("Frame", nil, stage)
    badge:SetSize(56, 56)
    badge:SetPoint("TOPRIGHT", -12, -12)
    badge:SetFrameLevel(stage:GetFrameLevel() + 20)
    badge.back = badge:CreateTexture(nil, "BACKGROUND")
    badge.back:SetTexture(MEDIA .. "sk-disc-big", nil, nil, "TRILINEAR")
    badge.back:SetAllPoints()
    badge.back:SetVertexColor(0.04, 0.04, 0.06, 0.9)
    badge.ring = badge:CreateTexture(nil, "ARTWORK")
    badge.ring:SetTexture(MEDIA .. "sk-ring", nil, nil, "TRILINEAR")
    badge.ring:SetAllPoints()
    badge.num = Kit.Text(badge, 24, C.white, "CENTER")
    badge.num:SetPoint("CENTER")
    badge:Hide()
    ui.badge = badge

    local intro = CreateFrame("Frame", nil, stage)
    intro:SetAllPoints()
    local light = intro:CreateTexture(nil, "BACKGROUND")
    light:SetTexture(MEDIA .. "cover-skill", nil, nil, "TRILINEAR")
    light:SetSize(SW, SW / 2)
    light:SetPoint("TOP")
    light:SetAlpha(.15)
    local cover = Kit.Gradient(intro, "VERTICAL", { .06, .06, .09 }, 1, 0, "BACKGROUND", 1)
    cover:SetAllPoints(light)
    intro.ring = intro:CreateTexture(nil, "BORDER")
    intro.ring:SetTexture(MEDIA .. "sk-ring-bold", nil, nil, "TRILINEAR")
    intro.ring:SetVertexColor(th.accent[1], th.accent[2], th.accent[3])
    intro.ring:SetSize(150, 150)
    intro.ring:SetPoint("CENTER", 0, -150)
    intro.ring:SetAlpha(0)
    -- top: the icon and its bit of theatre (SK.IntroZone); middle: name and line; foot: the countdown
    intro.name = Kit.Text(intro, 64, C.white, "CENTER")
    intro.name:SetPoint("CENTER", 0, 8)
    intro.say = Kit.Text(intro, 22, INK, "CENTER")
    intro.say:SetPoint("CENTER", 0, -48)
    intro.count = Kit.Text(intro, 96, th.accent, "CENTER")
    intro.count:SetPoint("CENTER", 0, -150)
    SK.IntroKit(intro)
    intro:Hide()
    ui.intro = intro

    -- "Get ready", "Waiting for the others": a quiet line at the foot of the stage, under the results layer
    local low = CreateFrame("Frame", nil, stage)
    low:SetAllPoints()
    low:SetFrameLevel(stage:GetFrameLevel() + 20)
    ui.note = Kit.Text(low, 16, INK, "CENTER")
    ui.note:SetPoint("BOTTOM", 0, 12)

    -- the results: the stage clears and the cards stand on it
    local res = CreateFrame("Frame", nil, stage)
    res:SetAllPoints()
    res:SetFrameLevel(stage:GetFrameLevel() + 30)
    res:EnableMouse(true)
    local clear = res:CreateTexture(nil, "BACKGROUND")
    clear:SetAllPoints()
    clear:SetColorTexture(0.06, 0.06, 0.09, 1)
    res.glow = res:CreateTexture(nil, "BACKGROUND", nil, 1)
    res.glow:SetTexture(GLOW)
    res.glow:SetBlendMode("ADD")
    res.glow:SetVertexColor(th.accent[1], th.accent[2], th.accent[3])
    res.glow:SetSize(SW * 1.2, 360)
    res.glow:SetPoint("CENTER", res, "BOTTOM", 0, 0)
    res.glow:SetAlpha(0.12)
    res:Hide()
    ui.res = res
    ui.anim = { n = 0, t = 0, hold = 0, on = false }
    ui.chip = CreateFrame("Frame", nil, res)
    ui.chip:SetSize(480, 30)
    ui.chip:SetPoint("TOPLEFT", 18, -12)
    ui.chip.text = Kit.Text(ui.chip, 22, C.white, "LEFT")
    ui.chip.text:SetPoint("LEFT", 0, 0)
    ui.chipSw = ui.chip:CreateTexture(nil, "ARTWORK")
    ui.chipSw:SetSize(60, 22)
    ui.chipSw:SetPoint("LEFT", ui.chip.text, "RIGHT", 10, 0)
    ui.chipSw:Hide()
    ui.sub = Kit.Text(res, 14, INK, "LEFT")
    ui.sub:SetPoint("TOPLEFT", 18, -46)
    ui.next = Kit.Button(res, "Next", 140, 38, function() if ui.nextFn then ui.nextFn() end end, "primary")
    ui.next:SetPoint("TOPRIGHT", res, "TOPRIGHT", -12, -10)
    if ui.next.label then Kit.SetFont(ui.next.label, 16) end
    ui.next:Hide()
    ui.quit = Kit.Button(res, "Menu", 96, 38, function()
        if game and game.returnTo and game.phase == "result" then
            game = game.returnTo
            paintFinal(game.personalBest, true)
        else
            toSetup()
        end
    end)
    ui.quit:SetPoint("RIGHT", ui.next, "LEFT", -8, 0)
    ui.quit:Hide()
    ui.risk = Kit.Button(res, "Risk +100", 140, 32, function()
        if game and game.phase == "result" and game.lives and game.lives > 0 and game.i < game.rounds then
            game.risk = true
            nextSolo()
        end
    end)
    ui.risk:SetPoint("TOPRIGHT", ui.next, "BOTTOMRIGHT", 0, -6)
    if ui.risk.label then Kit.SetFont(ui.risk.label, 14) end
    ui.risk:HookScript("OnEnter", function(b)
        Kit.Tip(b, "Risk +100", "Risk a shield for 100 extra points. Score at least 80%.")
    end)
    ui.risk:HookScript("OnLeave", function() GameTooltip:Hide() end)
    ui.risk:Hide()
    local function canPost()
        return game and game.over and game.phase == "final" and not game.why and not game.shared
            and ui.shareText and ui.share and ui.share:IsVisible() and IsInGuild and IsInGuild() or false
    end
    local function post()
        if not canPost() then return end
        if not FDJ.Say(ui.shareText, "GUILD") then FDJ.Print("Guild chat unavailable.") return end
        game.shared = true
        ui.share:SetLabel("Shared")
        ui.share:SetEnabled(false)
        Games.RefreshHeader(f)
    end
    ui.share = Kit.Button(res, "Share to guild", nil, 38, post)
    ui.share:RegisterForClicks("LeftButtonUp")
    ui.share:HookScript("OnShow", function() Games.RefreshHeader(f) end)
    ui.share:HookScript("OnHide", function() Games.RefreshHeader(f) end)
    ui.share:Hide()
    ui.count = Kit.Text(res, 13, SOFT, "RIGHT")
    ui.count:SetPoint("TOPRIGHT", -14, -54)
    ui.stamp = Games.Chip(res, 150, 34)
    ui.stamp:SetPoint("TOP", 0, -52)
    ui.stamp:SetEdge(Games.Gold[1], Games.Gold[2], Games.Gold[3], 1)
    ui.stamp.text:SetTextColor(Games.Gold[1], Games.Gold[2], Games.Gold[3])
    ui.stamp.text:SetText("New best!")
    Kit.SetFont(ui.stamp.text, 18)
    ui.stamp:Hide()
    -- the "+points" that travels from your card up to the total
    local sky = CreateFrame("Frame", nil, play)
    sky:SetAllPoints()
    sky:SetFrameLevel(stage:GetFrameLevel() + 50)
    ui.fly = Kit.Text(sky, 20, Games.Gold, "CENTER")
    ui.fly:SetAlpha(0)
    ui.fly.group = ui.fly:CreateAnimationGroup()
    ui.fly.move = ui.fly.group:CreateAnimation("Translation")
    ui.fly.move:SetDuration(FLY)
    if ui.fly.move.SetSmoothing then ui.fly.move:SetSmoothing("IN") end
    local seen = ui.fly.group:CreateAnimation("Alpha")
    seen:SetFromAlpha(1)
    seen:SetToAlpha(0.6)
    seen:SetDuration(FLY)

    -- the time left, as a bar along the foot of the stage
    local track = play:CreateTexture(nil, "ARTWORK")
    track:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 0, -3)
    track:SetSize(SW, 8)
    track:SetColorTexture(1, 1, 1, 0.08)
    ui.bar = play:CreateTexture(nil, "ARTWORK", nil, 1)
    ui.bar:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 0, -3)
    ui.bar:SetSize(1, 8)
    ui.bar:SetColorTexture(th.accent[1], th.accent[2], th.accent[3], 1)
    ui.bar:Hide()

    -- the setup page: one big row a mini-game, the rounds, and a big Start
    local s = CreateFrame("Frame", nil, f)
    s:SetPoint("TOPLEFT", 0, -40)
    s:SetPoint("BOTTOMRIGHT")
    ui.setup = s
    local plate = CreateFrame("Frame", nil, s)
    plate:SetPoint("TOPLEFT", 16, -8)
    plate:SetPoint("BOTTOMRIGHT", -16, 12)
    Games.Panel(plate, "dark")
    local function label(parent, size, tint, x, y, text)
        local t = Kit.Text(parent, size, tint, "LEFT")
        t:SetPoint("TOPLEFT", x, -y)
        t:SetText(text or "")
        return t
    end
    local function rule(parent, y)
        local line = parent:CreateTexture(nil, "BORDER")
        line:SetPoint("TOPLEFT", 22, -y)
        line:SetSize(716, 1)
        line:SetColorTexture(.6, .68, .85, .17)
    end
    local function control(parent, x, y, w, h, name, fn, kind)
        local b = Kit.Button(parent, name, w, h, fn, kind)
        b:SetPoint("TOPLEFT", x, -y)
        return b
    end
    local grid = CreateFrame("Frame", nil, plate)
    grid:SetAllPoints()
    s.grid, s.rows = grid, {}
    local banner = grid:CreateTexture(nil, "BACKGROUND")
    banner:SetTexture(MEDIA .. "cover-skill", nil, nil, "TRILINEAR")
    banner:SetPoint("TOPLEFT", 21, -2)
    banner:SetSize(100, 50)
    local veil = Kit.Gradient(grid, "HORIZONTAL", { .052, .055, .077 }, 0, 1, "BACKGROUND", 1)
    veil:SetPoint("TOPRIGHT", banner)
    veil:SetSize(32, 50)
    s.pick = label(grid, 18, C.white, 117, 19)
    s.best = Kit.Text(grid, 13, SOFT, "RIGHT")
    s.best:SetPoint("RIGHT", grid, "TOPRIGHT", -129, -28)
    s.all = control(grid, 648, 14, 90, 28, "Select all", function()
        for _, b in ipairs(s.rows) do if not b.locked then store().off[b.key] = nil end end
        SK.Play("sk-join")
        paintSetup()
    end)
    rule(grid, 53)
    local function toggle(b, button)
        if button == "RightButton" then
            if not plobby:Active() then s.explain(b) practice(b.key) end
            return
        end
        if b.locked then return end
        if not b.off and #enabledKeys(version(plobby)) <= 1 then
            SK.Play("sk-edge")
            Games.Pop(b.mark, 1.2, .18)
            return
        end
        store().off[b.key] = not b.off or nil
        SK.Play(b.off and "sk-on" or "sk-off")
        Games.Pop(b.mark, 1.25, .16)
        paintSetup()
    end
    local function highlight(b)
        b.hover = true
        paintTile(b)
        if plobby:Active() then
            Kit.Tip(b, b.def.name, b.locked and "Everyone needs the latest Skill Check for this round." or b.def.prompt)
        else
            local hover = (b.ticket or 0) + 1
            b.ticket = hover
            C_Timer.After(.22, function()
                if b.hover and b.ticket == hover and b:IsVisible() and not plobby:Active() then s.explain(b) end
            end)
        end
    end
    local function unhighlight(b)
        b.hover = nil
        paintTile(b)
        if GameTooltip:GetOwner() == b then GameTooltip:Hide() end
    end
    local function selectColumn(header)
        for _, b in ipairs(s.rows) do
            if not b.locked then store().off[b.key] = b.tint ~= header.tint or nil end
        end
        if not plobby:Active() then s.explain(s.rows[SK.ByKey[header.first].n]) end
        SK.Play("sk-on")
        paintSetup()
    end
    s.columns = {}
    for col, group in ipairs(groups) do
        local x = 22 + (col - 1) * 181
        local head = CreateFrame("Button", nil, grid)
        head:SetPoint("TOPLEFT", x, -55)
        head:SetSize(173, 29)
        head.tint, head.title, head.first = group[2], group[1], group[3]
        head.name = label(head, 14, head.tint, 1, 7, head.title)
        head:SetScript("OnClick", selectColumn)
        head:SetScript("OnEnter", function(self)
            self.name:SetTextColor(1, 1, 1)
            Kit.Tip(self, self.title, "Click to pick just these skills.")
        end)
        head:SetScript("OnLeave", function(self)
            self.name:SetTextColor(unpack(self.tint))
            if GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
        s.columns[col] = head
        for j = 3, #group do
            local d = SK.ByKey[group[j]]
            local b = CreateFrame("Button", nil, grid)
            b:SetPoint("TOPLEFT", x, -85 - (j - 3) * 42)
            b:SetSize(173, 37)
            b.def, b.key, b.tint = d, d.key, group[2]
            b.fill = b:CreateTexture(nil, "BACKGROUND")
            b.fill:SetAllPoints()
            b.pip = head:CreateTexture(nil, "ARTWORK")
            b.pip:SetColorTexture(unpack(head.tint))
            b.pip:SetSize(6, 4)
            b.pip:SetPoint("RIGHT", -(#group - j) * 9 - 3, 0)
            b.dot = b:CreateTexture(nil, "ARTWORK")
            b.dot:SetTexture(MEDIA .. "sk-i-" .. d.key, nil, nil, "TRILINEAR")
            b.dot:SetSize(21, 21)
            b.dot:SetPoint("LEFT", 10, 0)
            b.name = Kit.Text(b, 14, INK, "LEFT")
            b.name:SetPoint("LEFT", 40, 0)
            b.name:SetText(d.name)
            local function fitName()
                for size = 14, 11, -1 do
                    Kit.SetFont(b.name, size)
                    if b.name:GetStringWidth() <= 103 then return end
                end
                b.name:SetWidth(103)
                b.name:SetWordWrap(true)
            end
            fitName()
            C_Timer.After(0, fitName)
            b.mark = b:CreateTexture(nil, "ARTWORK")
            b.mark:SetTexture(MEDIA .. "sk-select", nil, nil, "TRILINEAR")
            b.mark:SetSize(16, 16)
            b.mark:SetPoint("RIGHT", -9, 0)
            b.rail = b:CreateTexture(nil, "ARTWORK")
            b.rail:SetColorTexture(group[2][1], group[2][2], group[2][3], .85)
            b.rail:SetSize(2, 37)
            b.rail:SetPoint("LEFT")
            b.rail:Hide()
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", toggle)
            b:SetScript("OnEnter", highlight)
            b:SetScript("OnLeave", unhighlight)
            s.rows[d.n] = b
        end
    end
    local preview = CreateFrame("Frame", nil, grid)
    s.practice = preview
    preview:SetSize(716, 105)
    preview:SetPoint("TOPLEFT", 22, -309)
    local art = preview:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture(MEDIA .. "sk-panel", nil, nil, "TRILINEAR")
    local beam = preview:CreateTexture(nil, "BORDER")
    beam:SetTexture(GLOW)
    beam:SetBlendMode("ADD")
    beam:SetSize(102, 102)
    beam:SetPoint("LEFT")
    local rim = preview:CreateTexture(nil, "BORDER")
    rim:SetPoint("LEFT", 11, 0)
    rim:SetSize(80, 80)
    rim:SetTexture(MEDIA .. "sk-ring", nil, nil, "TRILINEAR")
    local symbol = preview:CreateTexture(nil, "ARTWORK")
    symbol:SetSize(48, 48)
    symbol:SetPoint("LEFT", 29, 0)
    local title = label(preview, 17, C.white, 107, 28)
    local prompt = label(preview, 14, INK, 107, 55)
    prompt:SetWidth(452)
    prompt:SetWordWrap(true)
    local rehearse
    local try = control(preview, 585, 36, 111, 32, "Practice", function()
        practice(rehearse)
    end)
    try:HookScript("OnEnter", function(b) Kit.Tip(b, "Practice", "One unranked round. You can also right-click any skill to practise it.") end)
    try:HookScript("OnLeave", function() GameTooltip:Hide() end)
    function s.explain(b)
        if rehearse == b.key then return end
        if s.focus then s.focus.rail:Hide() end
        s.focus = b
        b.rail:Show()
        rehearse = b.key
        symbol:SetTexture(MEDIA .. "sk-i-" .. b.key, nil, nil, "TRILINEAR")
        symbol:SetVertexColor(b.tint[1], b.tint[2], b.tint[3])
        beam:SetVertexColor(b.tint[1], b.tint[2], b.tint[3], .22)
        rim:SetVertexColor(b.tint[1], b.tint[2], b.tint[3], .56)
        title:SetTextColor(unpack(b.tint))
        title:SetText(b.def.name)
        prompt:SetText(b.def.prompt)
        FX.Fade(symbol, .12)
    end
    s.explain(s.rows[SK.ByKey[not store().off.orbit and "orbit" or enabledKeys()[1]].n])
    s.lobbyTitle = label(plate, 16, C.white, 23, 317)
    s.inviteRow = Games.InviteRow(plate, plobby, 530)
    s.inviteRow:SetPoint("TOPLEFT", 208, -312)
    s.guest = CreateFrame("Frame", nil, plate)
    s.guest:SetAllPoints()
    label(s.guest, 21, C.white, 36, 32, "Skill Check lobby")
    s.wait = label(s.guest, 15, SOFT, 36, 65)
    s.names, s.seats = {}, {}
    for i = 1, MAX_PLAYERS do
        local n = label(plate, 13, C.white, 23 + (i - 1) % 5 * 145, 348 + floor((i - 1) / 5) * 37)
        n:SetWidth(138)
        n:SetWordWrap(true)
        if n.SetMaxLines then n:SetMaxLines(2) end
        s.names[i] = n
        local seat = CreateFrame("Frame", nil, s.guest)
        seat:SetPoint("TOPLEFT", 36 + floor((i - 1) / 5) * 350, -108 - (i - 1) % 5 * 62)
        seat:SetSize(338, 55)
        seat.fill = seat:CreateTexture(nil, "BACKGROUND")
        seat.fill:SetAllPoints()
        seat.fill:SetColorTexture(.13,.15,.20,.8)
        seat.num = label(seat, 13, SOFT, 14, 20)
        seat.text = Kit.Text(seat, 15, C.white, "LEFT")
        seat.text:SetPoint("LEFT", 48, 0)
        seat.text:SetWidth(225)
        seat.text:SetWordWrap(true)
        seat.role = label(seat, 13, ACCENT, 283, 20)
        s.seats[i] = seat
    end
    rule(plate, 430)
    s.msg = label(grid, 12, Games.SoftRed, 225, 450)
    s.msg:SetWidth(162)
    s.msg:SetWordWrap(true)
    local function bump(by)
        store().rounds = max(MIN_ROUNDS, min(MAX_ROUNDS, roundsSet() + by))
        SK.Play("sk-mark")
        paintSetup()
        Games.Pop(s.rounds, 1.14, .14)
    end
    s.roundsLabel = label(grid, 15, SOFT, 22, 456, "Rounds")
    s.less = Kit.IconButton(grid, "fc:icon-minus", 36, nil, function() bump(-1) end, "ghost")
    s.less:SetPoint("TOPLEFT", 92, -447)
    s.rounds = Kit.Text(grid, 21, C.white, "CENTER")
    s.rounds:SetPoint("LEFT", s.less, "RIGHT", 0, 0)
    s.rounds:SetWidth(52)
    s.more = Kit.IconButton(grid, "fc:icon-plus", 36, nil, function() bump(1) end, "ghost")
    s.more:SetPoint("TOPLEFT", 180, -447)
    s.start = control(grid, 566, 445, 172, 40, "Play solo", function() startSolo() end, "primary")
    s.survival = control(grid, 226, 445, 156, 40, "Survival", function() startSolo(nil, true) end)
    s.survival:HookScript("OnEnter", function(b)
        Kit.Tip(b, "Survival", "Solo, 20 rounds, three shields. Lose one below 60%. Recover one with three scores in a row of at least 80%.")
    end)
    s.survival:HookScript("OnLeave", function() GameTooltip:Hide() end)
    s.ask = control(grid, 349, 445, 111, 40, "Ask guild", function() plobby:AskGuild() end)
    s.ask:RegisterForClicks("LeftButtonUp")
    s.hostBtn = control(grid, 392, 445, 164, 40, "Play together", function()
        if game and not game.over then return end
        plobby:Host(true)
    end)
    s.hostBtn:HookScript("OnEnter", function(b)
        Kit.Tip(b, "Play together", FDJ.GroupChannel() and "Invite your current group and open a lobby for up to 10 players." or "Open a lobby and invite up to 9 players by name.")
    end)
    s.hostBtn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    s.go = control(grid, 550, 445, 188, 40, "Start game", function() plobby:Start() end, "primary")
    s.leave = control(plate, 392, 445, 148, 40, "Leave", function() plobby:Leave() end)

    s.playButtons = { s.start, s.survival, s.ask, s.hostBtn }
    for _, b in ipairs({ s.start, s.survival, s.hostBtn, s.go, s.leave }) do if b.label then Kit.SetFont(b.label, 15) end end
    if try.label then Kit.SetFont(try.label, 13) end
    loop = Games.Loop(f, tick)
    -- The host has a real deadline. Let a 15 fps client advance by the full frame.
    loop.maxStep = .1
    -- Only a game on your own can pause. The round you paused on is dealt again, so a pause is never a peek.
    Games.Pausable(f, {
        running = function() return game ~= nil and game.mode == "solo" and not game.over and (game.phase == "intro" or game.phase == "play") end,
        onPause = function()
            local g = game
            local r = g.r
            if r and not r.done then r.done = true end
            if ui.view then ui.view.live = false end
            g.redo, g.phase = g.redo + 1, "held"
        end,
        onResume = function()
            if game and game.phase == "held" then beginRound(game.i) end
        end,
        cover = stage, hideBoard = true, loop = loop, theme = "skill",
    })
    -- A round that can be played from the keyboard says which keys it wants right now (wantsKey) and
    -- gets them as act(r, "key", name). Every such round has buttons too, for when a fight takes the keys.
    Games.Keys(f, function(key)
        local g = game
        local r = g and not g.over and g.phase == "play" and g.r
        if r and not r.done then r.def.act(r, "key", key) end
    end, nil, function(key)
        local g = game
        local r = g and not g.over and g.phase == "play" and g.r
        if not (r and not r.done and r.def.wantsKey) then return false end
        return r.def.wantsKey(r, key) and true or false
    end)
    -- Leaving a group game: the others are told (and it ends for everyone if you are the host).
    local function leaveParty()
        local g = game
        if not g and plobby:Active() then plobby:Leave() return end
        if not (g and g.mode == "party") then return end
        if not g.over and plobby:Active() then plobby:Leave() end
        g.over = true
        loop:Stop()
        toSetup()
        Games.Notify("skill")
    end
    Games.HeaderTools(f, {
        help = { "A run of quick rounds, one skill each.", "The closer you get, the more points.", "80% or better in a row adds a little extra." },
        sound = "skill", pause = true, share = { can = canPost, run = post },
        -- Ending goes back to the menu. A run on your own is dropped unscored, the same as its Menu
        -- button; a group game is left the same way as closing the window.
        endGame = {
            active = function() return game ~= nil and not game.over end,
            finish = function()
                local g = game
                if g.mode == "party" then return leaveParty() end
                local r = g.r
                if r and not r.done then r.done = true end
                game = g.returnTo
                if f.paused then f:Resume(true) end
                if game then paintFinal(game.personalBest, true) else toSetup() end
                Games.Notify("skill")
            end,
            ask = function()
                if game.mode == "party" then return game.host and "End this game for everyone?" or "Leave this game?" end
                if game.practice then return "End practice?" end
                return "End this run? It won't be scored."
            end,
            tip = function()
                if game and game.returnTo then return "Results" end
                return game and game.mode == "party" and "Leave this game." or "Stop this run and go back to the menu. It won't be scored."
            end,
        },
    })

    f:HookScript("OnShow", function()
        if not game then
            page("setup")
            paintSetup(true)
        else
            -- closed while something was still moving: it is simply in place now
            if ui.anim.on then snapCards() end
            local g = game
            if g.rev then
                local r, v = g.r, ui.view
                if r and v and v.r == r and r.def.reveal then r.def.reveal(v, r, 1) end
                g.rev = nil
            end
        end
    end)
    -- a group game can't wait for you: closing the window leaves it (and ends it, if you are the host)
    Games.LeaveOnHide(f, leaveParty)
    Games.Window(f, "skill")
    page("setup")
    paintSetup()
    return f
end

function SK.Show()
    if not win then build() end
    win:Show()
end
function SK.Toggle()
    if not win then
        build()
        win:Show()
        return
    end
    win:SetShown(not win:IsShown())
end

Games.Register({
    key = "skill", name = "Skill Check", category = "party", order = 25, players = "1+",
    desc = "Quick rounds of reflex, memory and a steady hand.",
    theme = "skill",
    slash = { "skill", "skillcheck", "skills" },
    open = function() SK.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        if not FojjiCoreDB then return nil end
        local best = board:Best()
        local playing = game ~= nil and game.mode == "party" and not game.over
        local live = playing or plobby:Active()
        return { stat = best and ("Best " .. ("%.1f a round"):format(best / 10)) or nil, badge = live and "live" or nil,
            badgeText = live and (playing and "Playing" or "In a lobby") or nil }
    end,
})

-- test hooks
function SK._state() return game end
function SK._step(dt) if loop and loop:On() then loop:Tick(dt or 0.016) end end
function SK._start(seed, survival) return startSolo(seed, survival) end
function SK._next() nextSolo() end
function SK._ui() return ui end
function SK._loop() return loop end
function SK._plobby() return plobby end
function SK._store() return store() end
SK._rules = { INTRO = INTRO, RESULT_T = RESULT_T, GRACE = GRACE, LEAD = LEAD, QUIET = QUIET, MIN_ROUNDS = MIN_ROUNDS, MAX_ROUNDS = MAX_ROUNDS }
