local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
local SK = Games.SkillCheck
if not (FDJ and SK and Games.Register and Games.Loop and Games.Scores and Games.Party) then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Skill Check, part two: the window, the run of rounds, and playing it with your group.
--
-- A game is a seed, a number of rounds and the list of mini-games picked. From those three every
-- player builds the same rounds for themselves and plays them on their own screen; in a group only
-- the results travel. The host keeps the pace:
--   "R~sid~round~seed~rounds~games~version"   play this round now. The version is SK.V: it goes up
--                                              whenever the list of mini-games or how a round is
--                                              dealt changes, and a player on another one is told so
--                                              and leaves the game instead of playing different rounds
--   "A~sid~round~accuracy~points~answer~shape"   my result (everyone sends their own); shape is only
--                                              sent for a drawn circle: 28 letters, see SK.Outline
--   "W~sid~round"                             time is up: show the results
--   "E~sid"                                   that was the last round
-- Opening, joining and leaving the lobby is Games.Party's own O / J / P / L / S / Z.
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
local INTRO, RESULT_T, GRACE, LEAD, QUIET = 2.5, 12, 3, 1, 40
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
    format = function(v) return ("%.1f a round"):format(v / 10) end,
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
local function enabledKeys()
    local keys, off = {}, store().off
    for _, d in ipairs(SK.List) do if not off[d.key] then keys[#keys + 1] = d.key end end
    if #keys == 0 then keys[1] = SK.List[1].key end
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
    local t = 0
    for i = 1, g.i do
        local a = g.ans[i] and g.ans[i][k]
        if a then t = t + a.pts end
    end
    return t
end
local function accOf(g, k)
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
    ui.hud:Set("score", Games.Commas(g.total))
    ui.hud:Set("streak", g.streak > 1 and ("x" .. g.streak) or "")
    ui.hud.flame:SetShown(g.streak > 1)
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
                local c = a.acc >= 80 and GOOD or a.acc >= 40 and Games.Gold or HOT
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
    ui.hud.blocks.name.value:SetWidth(max(120, SW - 220 - n * step))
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
local function streakOf(g, k)
    local s = 0
    for i = g.i, 1, -1 do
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
                -- quick at first, slowing as it nears the number; your own card ticks softly every ten
                local val = floor(c.pctTo * SK.Ease(kc) + 0.5)
                if c.pctNow ~= val then
                    if c.me and floor(val / 10) ~= floor((c.pctNow or 0) / 10) then SK.Play("count") end
                    c.pctNow = val
                    c.pct:SetText(PCT[val])
                end
            end
            if k >= 1 and kc >= 1 then
                settle(c)
                Games.Pop(c.pct, c.good and 1.35 or 1.15, 0.25)
                if c.crownOn then FX.PopIn(c.crown, 0, 1.5) end
                if c.burstOn then burst(c, c.pctTo == 100 and 1.35 or 1) end
                if c.good then FX.Flash(c.glow, 0.85, 0.7) end
                if c.poor then FX.Shake(c) end
                if c.me and not A.final then
                    fly(c)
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
        local x = x0 + (i - 1) * (w + gap) + w / 2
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
            Kit.SetFont(c.pct, narrow and 20 or 34)
            Kit.SetFont(c.pts, narrow and 12 or 15)
            Kit.SetFont(c.ans, narrow and 10 or 13)
            Kit.SetFont(c.cap, narrow and 10 or 11)
            Kit.SetFont(l.name, narrow and 11 or 14)
            Kit.SetFont(l.total, narrow and 12 or 14)
            c.pct:ClearAllPoints()
            c.pct:SetPoint("TOP", 0, narrow and -96 or -126)
            c.pts:ClearAllPoints()
            c.pts:SetPoint("TOP", 0, narrow and -122 or -162)
        end
        c.kind = drawAnswer(c, list.key, e, w, zone, narrow)
        if e.big then SK.Tone(c.pct, e.big) else c.pct:SetTextColor(1, 1, 1) end
        c.pct:SetAlpha(e.dim and 0.5 or 1)
        c.glow:SetSize(w * 1.8, 200)
        c.glow:SetVertexColor(cr, cg, cb)
        c.me = Games.Key(e.name) == (game and game.me)
        c.good = (e.big and e.big >= 80) or (e.crown and true) or false
        c.poor = e.big ~= nil and e.big < 40
        c.pctTo, c.pctNow = e.big, nil
        if e.bigText then c.pct:SetText(e.bigText) end
        c.pts:SetText(e.sub or "")
        c.h1 = floor(max(CARD_MIN, min(CARD_MAX, e.h)))
        c.w, c.x = w, x
        c.delay, c.crownOn, c.burstOn, c.fin = e.delay or 0, e.crown and true or false, e.burst and true or false, false
        c.crown:Hide()
        l.name:SetWidth(w + gap - 4)
        l.name:SetText(nameOf(e.name))
        l.total:SetText(e.total or "")
        local streak = e.streak or 0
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
            burst = acc >= 95, total = Games.Commas(totalOf(g, k)), streak = streakOf(g, k) }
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
    intro.count:SetText("")
    intro.step = nil
    -- the game's own icon does its turn at the top (see each game's intro), the name arrives under it, then 3, 2, 1
    SK.IntroReset(intro, r.key)
    if r.def.intro then r.def.intro(intro, 0) end
    FX.PopIn(intro.name, 0.05, 1.15)
    FX.PopIn(intro.say, 0.25, 1.08)
    setHead(r.def.name, "Round " .. g.i .. " of " .. g.rounds)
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
    g.r = SK.NewRound(g.list[i], roundSeed(g, i), SK.Level(g.list, i))
    g.phase, g.t, g.since, g.quiet = "intro", 0, 0, 0
    g.deadline = INTRO + g.r.limit + GRACE
    if ui then
        page("play")
        paintIntro()
        setBar(0)
        if win:IsShown() then loop:Start() end
    end
end

local function nextSolo()
    local g = game
    if not g or g.mode ~= "solo" or g.phase ~= "result" then return end
    if g.i >= g.rounds then finishSolo() else beginRound(g.i + 1) end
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
        setChip("|cff" .. hexOf(ACCENT) .. r.def.name .. "|r" .. (tr and "   Target" or target ~= "" and ("   Target " .. target) or ""), tr, tg, tb)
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
        strip(("Waiting for the others  %d/%d"):format(got, all))
    elseif g.phase == "result" then
        if g.mode == "solo" then
            strip(nil, g.i >= g.rounds and "See results" or "Next", nextSolo, g.i < g.rounds)
        elseif g.host then
            -- the host can move things on; otherwise the next round comes by itself
            strip(nil, g.i >= g.rounds and "Final scores" or "Next", hostNext)
        else
            strip(nil)
        end
        if g.mode == "party" then
            local left = RESULT_T - g.t
            ui.countN = left > 0 and min(12, floor(left) + 1) or 0
            ui.count:SetText((g.i >= g.rounds and LAST_IN or NEXT_IN)[ui.countN] or "")
        end
        paintCards(animate)
    end
end

-- The last screen: everyone's card again, tallest for the most points, the winner crowned.
function paintFinal(best)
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
        list[i] = { name = e.name, ans = solo and "Final score" or (PLACE[i] or (i .. "th")), bigText = Games.Commas(e.total),
            delay = (#order - i) * beat(#order),
            sub = e.acc .. (narrow and "%" or "% average"), h = CARD_MIN + (CARD_MAX - CARD_MIN) * e.total / top,
            crown = not solo and i == 1 and e.total > 0, burst = (not solo and i == 1 and e.total > 0 and not g.why) or best }
    end
    list.final, list.finale, list.stamp = true, not g.why, solo and best
    layCards(list, true, 0.2)
    paintPips()
    local name, acc = bestOf(g)
    local bestAt = name and ("Best at " .. name .. ", " .. acc .. "%") or ""
    setHead("Skill Check", "")
    if solo then
        setChip("Final score  |cff" .. hexOf(Games.Gold) .. Games.Commas(g.total) .. "|r")
        strip(bestAt, "Play again", function() SK._start() end, true)
    else
        local first = order[1]
        setChip(g.why and "Game over" or first and first.total > 0 and (nameOf(first.name) .. " wins!") or "Final scores")
        strip(g.why or (name and ("You were best at " .. name .. ", " .. acc .. "%") or ""), "Menu", function() toSetup() end)
    end
    -- the result as one line for guild chat
    if not g.why and IsInGuild and IsInGuild() then
        ui.shareText = SK.ShareLine(g, order, best)
        ui.share:SetLabel("Share to guild")
        ui.share:Enable()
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
    text = ("Skill Check: %s won with %s (%d%%)"):format(plainName(first.name), Games.Commas(first.total), first.acc)
    for i = 2, #order do
        local e = order[i]
        local bit = (i == 2 and ", then " or ", ") .. ("%s %s (%d%%)"):format(plainName(e.name), Games.Commas(e.total), e.acc)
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
    local best = board:Submit(floor(avg * 10 + 0.5))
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

function hostWrap()
    local g = game
    if not (g and g.host) or g.over or g.revealed == g.i then return end
    plobby:Send("W", g.i)
    reveal(g.i)
end
function hostNext()
    local g = game
    if not (g and g.host) or g.over then return end
    if g.i >= g.rounds then
        plobby:Send("E")
        endParty()
        return
    end
    plobby:Send("R", g.i + 1, g.seed, g.rounds, ("%x"):format(SK.Mask(g.keys)), SK.V)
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
    g.streak, g.total, g.accSum = streak, g.total + pts, g.accSum + r.acc
    local s = g.per[r.key]
    if not s then
        s = { sum = 0, n = 0 }
        g.per[r.key] = s
    end
    s.sum, s.n = s.sum + r.acc, s.n + 1
    g.ans[g.i] = g.ans[g.i] or {}
    g.ans[g.i][g.me] = { acc = r.acc, pts = pts, mine = r.mine, extra = r.extra }
    r.pts = pts
    SK.Play(r.acc >= 80 and "good" or r.acc >= 40 and "ok" or "miss")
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
    plobby:Send("A", g.i, r.acc, pts, (r.mine:gsub("[~|]", ""):sub(1, 20)), r.extra or "")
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
    ui.glow:SetAlpha(0.10 + 0.05 * sin(ui.clock * 1.3))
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
        setBar(g.t / INTRO)
        local r = g.r
        if r.def.intro then r.def.intro(ui.intro, g.t) end
        local step = g.t < 0.7 and 0 or g.t < 1.3 and 3 or g.t < 1.9 and 2 or 1
        if ui.intro.step ~= step then
            ui.intro.step = step
            if step > 0 then
                ui.intro.count:SetText(DIGIT[step])
                FX.PopIn(ui.intro.count, 0, 1.3)
                FX.Ripple(ui.intro.ring, 1.25, 0.5)
                SK.Play("count")
            end
        end
        if g.t >= INTRO then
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
            local left = RESULT_T - g.t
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
            if g.t >= LEAD then hostNext() end
        elseif g.phase == "result" then
            if g.t >= RESULT_T then hostNext() end
        elseif g.revealed ~= g.i then
            g.since = g.since + dt
            if g.since >= g.deadline then hostWrap() end
        end
    else
        g.quiet = g.quiet + dt
        if g.quiet >= QUIET then endParty("Lost contact with the host.") end
    end
end

-- ---------------------------------------------------------------- starting and stopping
local function startSolo(seed)
    if game and game.mode == "party" and not game.over then return end
    local g = newGame("solo")
    configure(g, seed or math.random(1, 999999999), roundsSet(), enabledKeys())
    beginRound(1)
    return g
end

local function pStart(L)
    local g = newGame("party", L:Players())
    g.host = L:IsHost() and true or false
    Games.Notify("skill")
    if g.host then
        configure(g, math.random(1, 999999999), roundsSet(), enabledKeys())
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
        if game and game.mode == "party" and not game.over then endParty(why) end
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
                    ui.setup.msg:SetText("That game has already started.")
                    ui.setup.msgFor = "group"
                    paintSetup()
                end
            end
            return
        end
        if sub == "R" and fromHost and not g.host then
            local n, seed, rounds, mask, ver = rest:match("^(%d+)~(%d+)~(%d+)~(%x+)~(%d+)$")
            n, seed, rounds, ver = tonumber(n), tonumber(seed), tonumber(rounds), tonumber(ver)
            if not n then return end
            if ver ~= SK.V then return endParty("You and the host have different versions of the addon.") end
            local keys = SK.Unmask(tonumber(mask, 16))
            if rounds < MIN_ROUNDS or rounds > MAX_ROUNDS or n < 1 or n > rounds or #keys == 0 then return end
            if g.seed ~= seed or g.rounds ~= rounds then configure(g, seed, rounds, keys) end
            if n <= g.i then return end
            beginRound(n)
        elseif sub == "W" and fromHost and not g.host then
            g.quiet = 0
            reveal(tonumber(rest:match("^(%d+)$")))
        elseif sub == "E" and fromHost and not g.host then
            endParty()
        elseif sub == "A" then
            local n, acc, pts, mine, extra = rest:match("^(%d+)~(%d+)~(%d+)~([^~]*)~?([0-9a-z]*)$")
            n, acc, pts = tonumber(n), tonumber(acc), tonumber(pts)
            local k = Games.Key(from)
            if not (n and k) or n < 1 or n > MAX_ROUNDS or acc > 100 or pts > 175 or k == g.me then return end
            local known = false
            for _, p in ipairs(g.players) do if Games.Key(p) == k then known = true break end end
            if not known then return end
            g.ans[n] = g.ans[n] or {}
            if g.ans[n][k] then return end
            g.ans[n][k] = { acc = acc, pts = pts, mine = mine:gsub("|", ""):sub(1, 20), extra = extra ~= "" and #extra <= 28 and extra or nil }
            if n == g.i and ui and (g.phase == "wait" or g.phase == "result") then paintResult() end
            hostCheck()
        end
    end,
})

-- ---------------------------------------------------------------- the setup page
function paintSetup(fresh)
    if not ui then return end
    local s = ui.setup
    local L = plobby
    local inLobby = L:Active() and not L.started
    local host = inLobby and L:IsHost()
    local guest = inLobby and not host
    for i, c in ipairs(s.checks) do
        s.rows[i]:SetShown(not guest)
        c:Sync()
    end
    s.pick:SetText(guest and (nameOf(L.host) .. " picks the games.") or "Mini-games")
    s.roundsLabel:SetShown(not guest)
    s.less:SetShown(not guest)
    s.more:SetShown(not guest)
    s.rounds:SetShown(not guest)
    s.rounds:SetText(tostring(roundsSet()))
    s.start:SetShown(not inLobby)
    s.hostBtn:SetShown(not inLobby)
    s.hostBtn:SetLabel(FDJ.GroupChannel() and "Play with your group" or "Invite players")
    local inviting = host and #(L:Players()) < MAX_PLAYERS
    s.inviteRow:SetShown(inviting and true or false)
    s.go:SetShown(host and true or false)
    s.leave:SetShown(inLobby and true or false)
    s.leave:SetLabel(host and "Close lobby" or "Leave")
    s.lobbyTitle:SetShown(inLobby and true or false)
    local players = inLobby and L:Players() or {}
    for i = 1, MAX_PLAYERS do
        local row = s.names[i]
        row:SetShown(players[i] ~= nil)
        if players[i] then
            row:SetText(nameOf(players[i]) .. (Games.Same(players[i], L.host) and "  |cffaeb3bchost|r" or ""))
            -- someone new in the lobby pops in
            if i > (s.seen or 0) then FX.PopIn(row, 0, 1.2) end
        end
    end
    s.seen = #players
    local best = board:Best()
    s.best:SetText(best and ("Best  " .. ("%.1f a round"):format(best / 10)) or "")
    if s.msgFor ~= "group" or inLobby then s.msg:SetText("") end
    s.msgFor = nil
    -- the list arrives one switch after another when the screen opens
    if fresh then
        for i, row in ipairs(s.rows) do FX.Fade(row, 0.18, 0.02 + (i - 1) * 0.025) end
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
    hud.blocks = {}
    local function block(key, size, color, side, x)
        local fs = Kit.Text(hud, size, color, side)
        fs:SetPoint(side, hud, side, x, 0)
        hud.blocks[key] = { value = fs }
    end
    block("name", 15, { 0.86, 0.88, 0.92 }, "LEFT", 4)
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
            b.value:SetText(text)
        end
    end
    function hud:Pop(key) Games.Pop(self.blocks[key].value, 1.3, 0.22) end
    ui.hud = hud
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
    ui.quit = Kit.Button(res, "Menu", 96, 38, function() toSetup() end)
    ui.quit:SetPoint("RIGHT", ui.next, "LEFT", -8, 0)
    ui.quit:Hide()
    ui.share = Kit.Button(res, "Share to guild", nil, 38, function()
        if ui.shareText and IsInGuild and IsInGuild() and FDJ.Say(ui.shareText, "GUILD") then
            ui.share:SetLabel("Shared")
            ui.share:Disable()
        end
    end)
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
    s.pick = Kit.Text(plate, 16, C.white, "LEFT")
    s.pick:SetPoint("TOPLEFT", 28, -18)
    s.best = Kit.Text(plate, 14, Games.Gold, "RIGHT")
    s.best:SetPoint("TOPRIGHT", -28, -20)
    s.checks, s.rows = {}, {}
    -- three columns, filled downwards
    local COLS, ROW_H = 3, 42
    local ROW_W = floor((SW - 56 - (COLS - 1) * 12) / COLS)
    local half = math.ceil(#SK.List / COLS)
    for i, d in ipairs(SK.List) do
        local key = d.key
        local row = CreateFrame("Button", nil, plate)
        row:SetSize(ROW_W, ROW_H)
        row:SetPoint("TOPLEFT", 28 + floor((i - 1) / half) * (ROW_W + 12), -50 - ((i - 1) % half) * (ROW_H + 4))
        row.fill = row:CreateTexture(nil, "BACKGROUND")
        row.fill:SetAllPoints()
        row.fill:SetColorTexture(1, 1, 1, 0.04)
        row.dot = row:CreateTexture(nil, "ARTWORK")
        row.dot:SetTexture(MEDIA .. "sk-i-" .. key, nil, nil, "TRILINEAR")
        row.dot:SetSize(26, 26)
        row.dot:SetPoint("LEFT", 10, 0)
        row.dot:SetVertexColor(th.accent[1], th.accent[2], th.accent[3])
        row.name = Kit.Text(row, 18, C.white, "LEFT")
        row.name:SetPoint("LEFT", 48, 0)
        row.name:SetText(d.name)
        local c = Kit.Check(row, "", function() return not store().off[key] end, function(on)
            -- at least one stays on
            if not on and #enabledKeys() <= 1 then return end
            store().off[key] = (not on) and true or nil
        end, d.prompt)
        c:SetScale(1.5)
        c:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        c:HookScript("OnClick", function()
            Games.Pop(row.name, 1.12, 0.16)
            row.dot:SetAlpha(store().off[key] and 0.25 or 1)
            row.name:SetAlpha(store().off[key] and 0.5 or 1)
        end)
        -- the whole row is the switch
        row:SetScript("OnClick", function() c:Click() end)
        row:SetScript("OnEnter", function(self) self.fill:SetColorTexture(1, 1, 1, 0.09) end)
        row:SetScript("OnLeave", function(self) self.fill:SetColorTexture(1, 1, 1, 0.04) end)
        row.dot:SetAlpha(store().off[key] and 0.25 or 1)
        row.name:SetAlpha(store().off[key] and 0.5 or 1)
        s.checks[i], s.rows[i] = c, row
    end
    local y = -62 - half * (ROW_H + 4)
    local function bump(by)
        store().rounds = max(MIN_ROUNDS, min(MAX_ROUNDS, roundsSet() + by))
        s.rounds:SetText(tostring(roundsSet()))
        Games.Pop(s.rounds, 1.3, 0.18)
    end
    s.less = Kit.Button(plate, "-", 46, 46, function() bump(-1) end)
    s.less:SetPoint("TOPLEFT", 28, y)
    if s.less.label then Kit.SetFont(s.less.label, 22) end
    s.rounds = Kit.Text(plate, 32, C.white, "CENTER")
    s.rounds:SetPoint("LEFT", s.less, "RIGHT", 0, 4)
    s.rounds:SetWidth(64)
    s.roundsLabel = Kit.Text(plate, 11, SOFT, "CENTER")
    s.roundsLabel:SetPoint("TOP", s.rounds, "BOTTOM", 0, 0)
    s.roundsLabel:SetText("Rounds")
    s.more = Kit.Button(plate, "+", 46, 46, function() bump(1) end)
    s.more:SetPoint("LEFT", s.less, "RIGHT", 64, 0)
    if s.more.label then Kit.SetFont(s.more.label, 22) end

    s.start = Kit.Button(plate, "Start", 230, 46, function() startSolo() end, "primary")
    s.start:SetPoint("LEFT", s.more, "RIGHT", 20, 0)
    if s.start.label then Kit.SetFont(s.start.label, 20) end
    s.hostBtn = Kit.Button(plate, "Play with your group", 210, 46, function()
        if game and not game.over then return end
        plobby:Host(true)
        paintSetup()
    end)
    s.hostBtn:SetPoint("LEFT", s.start, "RIGHT", 12, 0)
    if s.hostBtn.label then Kit.SetFont(s.hostBtn.label, 15) end
    s.go = Kit.Button(plate, "Start for everyone", 230, 46, function()
        if plobby:Active() and plobby:IsHost() and not plobby.started then plobby:Start() end
    end, "primary")
    s.go:SetPoint("LEFT", s.more, "RIGHT", 20, 0)
    if s.go.label then Kit.SetFont(s.go.label, 18) end
    s.leave = Kit.Button(plate, "Leave", 150, 46, function()
        plobby:Leave()
        paintSetup()
    end)
    s.leave:SetPoint("TOPLEFT", 28 + 46 + 64 + 46 + 20 + 230 + 12, y)
    if s.leave.label then Kit.SetFont(s.leave.label, 15) end
    s.msg = Kit.Text(plate, 14, Games.SoftRed, "LEFT")
    s.msg:SetPoint("TOPLEFT", 28, y - 58)
    s.lobbyTitle = Kit.Text(plate, 16, C.white, "LEFT")
    s.lobbyTitle:SetPoint("TOPLEFT", 28, y - 58)
    s.lobbyTitle:SetText("In the lobby")
    -- the host can ask anyone in the guild or group by name
    s.inviteRow = Games.InviteRow(plate, plobby, 480)
    s.inviteRow:SetPoint("TOPLEFT", 200, y - 54)
    s.names = {}
    for i = 1, MAX_PLAYERS do
        local n = Kit.Text(plate, 15, C.white, "LEFT")
        n:SetPoint("TOPLEFT", 28 + ((i - 1) % 5) * 140, y - 84 - floor((i - 1) / 5) * 24)
        n:SetWidth(134)
        s.names[i] = n
    end

    loop = Games.Loop(f, tick)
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
        if not (g and g.mode == "party") then return end
        if not g.over and plobby:Active() then plobby:Leave() end
        g.over = true
        loop:Stop()
        toSetup()
        Games.Notify("skill")
    end
    Games.HeaderTools(f, {
        help = { "A run of quick rounds, one skill each.", "The closer you get, the more points.", "80% or better in a row adds a little extra." },
        sound = "skill", pause = true,
        -- Ending goes back to the menu. A run on your own is dropped unscored, the same as its Menu
        -- button; a group game is left the same way as closing the window.
        endGame = {
            active = function() return game ~= nil and not game.over end,
            finish = function()
                local g = game
                if g.mode == "party" then return leaveParty() end
                local r = g.r
                if r and not r.done then r.done = true end
                game = nil
                if f.paused then f:Resume(true) end
                toSetup()
                Games.Notify("skill")
            end,
            ask = function()
                if game.mode == "party" then return game.host and "End this game for everyone?" or "Leave this game?" end
                return "End this run? It won't be scored."
            end,
            tip = function()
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
    theme = "skill", cover = false,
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
function SK._start(seed) return startSolo(seed) end
function SK._next() nextSolo() end
function SK._ui() return ui end
function SK._loop() return loop end
function SK._plobby() return plobby end
function SK._store() return store() end
SK._rules = { INTRO = INTRO, RESULT_T = RESULT_T, GRACE = GRACE, LEAD = LEAD, QUIET = QUIET, MIN_ROUNDS = MIN_ROUNDS, MAX_ROUNDS = MAX_ROUNDS }
