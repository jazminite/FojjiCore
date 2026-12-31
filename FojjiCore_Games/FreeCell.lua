local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Darkmoon Freecell: every card face up, four spare spaces, eight columns.
-- Nothing runs while the window is closed. While it is open there is a one-second clock, and a
-- loop that only runs while cards are moving.
local FC = {}
Games.FreeCell = FC

local CW, CH, GX = 66, 92, 14
local X0, Y0 = 16, 12
local UP_OFF = 33
local MAX_DEAL = 999999
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local MEDIA = Games.Media or "Interface\\AddOns\\FojjiCore_Games\\media\\"

-- suit: name, colour (1 red, 2 black)
local SUITS = { { "Hearts", 1 }, { "Diamonds", 1 }, { "Spades", 2 }, { "Clubs", 2 } }
local INK = { { 0.86, 0.22, 0.24 }, { 0.82, 0.80, 0.86 } }

local HELP = {
    "Sort all the cards into four suits, Ace to King.",
    "Stack cards red on black, going down.",
    "Each space top left holds one spare card.",
    "Click a card to move it, or drag it.",
}
local WIN_TITLES = { "Every card home!", "Neatly untangled.", "The Faire applauds." }
local winTitle, winTitleFor
local SOFT = { 0.74, 0.76, 0.80 }
local GOLD = { 0.86, 0.68, 0.30 }

Games.Themes = Games.Themes or {}
Games.Themes.freecell = Games.Themes.freecell or { accent = { 0.50, 0.84, 0.90 }, head = { 0.02, 0.08, 0.10 } }

local win, tbl
local sound = Games.Sound("freecell")
local function snd(name) sound.Play(name) end
local function clock(sec)
    sec = floor(sec or 0)
    return ("%d:%02d"):format(floor(sec / 60), sec % 60)
end
local function rng(seed)
    local s = seed % 2147483646 + 1
    local function r(a, b)
        s = s * 16807 % 2147483647
        return a + floor((s - 1) / 2147483646 * (b - a + 1))
    end
    for _ = 1, 4 do r(1, 2) end -- small numbers need a few turns before they mix well
    return r
end

local function store()
    FojjiCoreDB.freecell = FojjiCoreDB.freecell or { played = 0, won = 0, streak = 0, bestStreak = 0 }
    return FojjiCoreDB.freecell
end

local CARDS = {}
for s = 1, 4 do for r = 1, 13 do CARDS[#CARDS + 1] = { s = s, r = r, i = #CARDS + 1 } end end
local function red(c) return SUITS[c.s][2] == 1 end

local game
local function newPiles()
    local p = { cell = {}, found = {}, tab = {}, all = {} }
    for i = 1, 4 do p.cell[i] = { kind = "cell", n = i } p.all[#p.all + 1] = p.cell[i] end
    for i = 1, 4 do p.found[i] = { kind = "found", n = i } p.all[#p.all + 1] = p.found[i] end
    for i = 1, 8 do p.tab[i] = { kind = "tab", n = i } p.all[#p.all + 1] = p.tab[i] end
    return p
end

local function encode()
    local out = {}
    for k, pile in ipairs(game.p.all) do
        local s = {}
        for i, c in ipairs(pile) do s[i] = string.char(47 + c.i) end
        out[k] = table.concat(s)
    end
    return table.concat(out, "|")
end
local function decode(str)
    local parts, k = {}, 0
    for part in (str .. "|"):gmatch("([^|]*)|") do k = k + 1 parts[k] = part end
    if k ~= #game.p.all then return false end
    local seen, n = {}, 0
    for idx, pile in ipairs(game.p.all) do
        for i = #pile, 1, -1 do pile[i] = nil end
        for ch in parts[idx]:gmatch(".") do
            local c = CARDS[ch:byte() - 47]
            if not c or seen[c] then return false end
            seen[c] = true
            n = n + 1
            pile[#pile + 1] = c
        end
        if pile.kind == "cell" and #pile > 1 then return false end
    end
    return n == 52
end
local function save()
    if not game then return end
    local s = store()
    if game.won then s.game = nil return end
    s.game = { state = encode(), moves = game.moves, time = game.elapsed, seed = game.seed, started = game.started }
end

local TABLE_W = 8 * CW + 7 * GX + 2 * X0
local TAB_Y = Y0 + CH + 16
local function slotXY(n) return X0 + (n - 1) * (CW + GX), Y0 end
local function tabXY(n) return X0 + (n - 1) * (CW + GX), TAB_Y end
local function pileXY(p)
    if p.kind == "cell" then return slotXY(p.n) elseif p.kind == "found" then return slotXY(p.n + 4) end
    return tabXY(p.n)
end
local function upOffset(p)
    local n = #p
    if n <= 1 then return UP_OFF end
    local room = (tbl and tbl:GetHeight() or 480) - TAB_Y - CH - 8
    return max(10, min(UP_OFF, floor(room / (n - 1))))
end

local function layout(instant)
    if tbl.ClearGuide then tbl.ClearGuide() end
    Games.Cards.ShowRanks(tbl, game.p.found, instant)
    local level = tbl:GetFrameLevel()
    for _, p in ipairs(game.p.all) do
        local x, y = pileXY(p)
        local off = p.kind == "tab" and upOffset(p) or 0
        for i, c in ipairs(p) do
            c.tx, c.ty = x, y
            if instant or not c.x then c.x, c.y, c.goX, c.goY = x, y, nil, nil end
            c.z = 2 + i
            local stacked = p.kind == "found" and i > 1
            if c.stacked ~= stacked then
                c.stacked = stacked
                if not c.lifted then c.frame.shadow:SetShown(not stacked) end
            end
            if not c.flying then c.frame:SetFrameLevel(level + c.z) end
            y = y + off
        end
    end
end

local CARD_U = 186 / 256
-- Cards are drawn from a sheet made at their exact size on screen (see Cards.lua), one texel per
-- pixel, so the picture sits a hair inside or outside the card's frame depending on the UI scale.
local Cards = Games.Cards
local fit
local function art(t, i) Cards.Set(t, fit, i) end
local function sizeArt(t, f)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", f, "TOPLEFT", Cards.Snap(fit, (CW - fit.w) / 2), -Cards.Snap(fit, (CH - fit.h) / 2))
    t:SetSize(fit.w, fit.h)
end
local function around(t, f, grow)
    local sx, sy = CW / 150, CH / 206
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", f, "TOPLEFT", -34 * sx - (grow or 0), 24 * sy + (grow or 0))
    t:SetSize(256 * sx + 2 * (grow or 0), 256 * sy + 2 * (grow or 0))
end
-- on: false (lying on the table), true (sliding to its place), "drag" (held: a deeper, wider shadow)
local function lift(c, on)
    local sh = c.frame.shadow
    if c.lifted == on then return end
    c.lifted = on
    if c.stacked then sh:SetShown(on and true or false) end
    if on == "drag" then
        around(sh, c.frame, 7)
        sh:SetPoint("TOPLEFT", c.frame, "TOPLEFT", -34 * CW / 150 - 7 + 9, 24 * CH / 206 + 7 - 15)
        sh:SetAlpha(0.9)
    elseif on then
        around(sh, c.frame, 3)
        sh:SetPoint("TOPLEFT", c.frame, "TOPLEFT", -34 * CW / 150 - 3 + 5, 24 * CH / 206 + 3 - 9)
        sh:SetAlpha(0.8)
    else
        around(sh, c.frame)
        sh:SetPoint("TOPLEFT", c.frame, "TOPLEFT", -34 * CW / 150 + 1, 24 * CH / 206 - 2)
        sh:SetAlpha(0.40)
    end
end
local function makeCard(c)
    local f = CreateFrame("Frame", nil, tbl)
    f:SetSize(CW, CH)
    f:EnableMouse(false)
    f.shadow = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.shadow:SetTexture(TEX .. "card-shadow")
    c.frame = f
    lift(c, false)
    f.art = f:CreateTexture(nil, "ARTWORK")
    sizeArt(f.art, f)
    art(f.art, c.i)
    f.sheen = f:CreateTexture(nil, "ARTWORK", nil, 3)
    f.sheen:SetPoint("TOPLEFT", 2, -2)
    f.sheen:SetPoint("TOPRIGHT", -2, -2)
    f.sheen:SetHeight(CH * 0.45)
    f.sheen:SetTexture("Interface\\Buttons\\WHITE8X8")
    if f.sheen.SetGradient and CreateColor then
        f.sheen:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.10))
    else
        f.sheen:SetAlpha(0)
    end
    f.glow = f:CreateTexture(nil, "OVERLAY", nil, 7)
    f.glow:SetTexture(TEX .. "card-glow")
    f.glow:SetBlendMode("ADD")
    f.glow:SetVertexColor(1, 0.82, 0.36, 0.9)
    around(f.glow, f, 1)
    f.glow:Hide()
end
local function place(c)
    local f = c.frame
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", tbl, "TOPLEFT", Cards.Snap(fit, c.x + (c.shakeX or 0)), -Cards.Snap(fit, c.y))
end
-- the UI scale may have changed since the cards were made: pick the sheet again
local ghosts = {}
local function refit()
    local now = Cards.Fit(tbl, CW)
    if now == fit then return end
    fit = now
    for _, c in ipairs(CARDS) do
        if c.frame then
            sizeArt(c.frame.art, c.frame)
            art(c.frame.art, c.i)
        end
    end
    for _, g in ipairs(ghosts) do g:SetSize(fit.w, fit.h) end
end

local sparks = {}
local function sparkle(x, y, ink, n)
    if not Games.Motion() then return end
    for _ = 1, n or 12 do
        local p
        for _, q in ipairs(sparks) do if not q.on then p = q break end end
        if not p then
            if #sparks >= 160 then return end
            p = { t = tbl.fx:CreateTexture(nil, "OVERLAY") }
            p.t:SetTexture(TEX .. "ui-star-32")
            p.t:SetBlendMode("ADD")
            sparks[#sparks + 1] = p
        end
        local a = math.random() * 6.283
        local v = 60 + math.random() * 140
        p.on, p.x, p.y, p.vx, p.vy, p.age = true, x, y, math.cos(a) * v, math.sin(a) * v - 70, 0
        p.life = 0.45 + math.random() * 0.4
        p.size = 6 + math.random() * 8
        local col = math.random() < 0.65 and GOLD or ink
        p.t:SetVertexColor(col[1], col[2], col[3], 1)
        p.t:SetSize(p.size, p.size)
        p.t:Show()
    end
end
local function sparkStep(dt)
    if not Games.Motion() then Cards.Settle(tbl, sparks) return false end
    local any = false
    for _, p in ipairs(sparks) do
        if p.on then
            any = true
            p.age = p.age + dt
            p.vy = p.vy + 260 * dt
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            p.t:ClearAllPoints()
            p.t:SetPoint("CENTER", tbl, "TOPLEFT", p.x, -p.y)
            local k = p.age / p.life
            p.t:SetAlpha(max(0, 1 - k))
            if p.t.SetRotation then p.t:SetRotation(p.age * 4) end
            if k >= 1 then p.on = nil p.t:Hide() end
        end
    end
    for k = 1, 4 do
        local pl = tbl.pulse and tbl.pulse[k]
        if pl and pl.age then
            any = true
            pl.age = pl.age + dt
            local q = pl.age / 0.5
            pl:SetAlpha(max(0, 0.9 * (1 - q)))
            if q >= 1 then pl.age = nil pl:Hide() end
        end
    end
    return any
end

-- ---------------------------------------------------------------- the rules
local function top(p) return p[#p] end
local function fitsTab(c, p)
    local t = top(p)
    if not t then return true end
    return red(t) ~= red(c) and t.r == c.r + 1
end
local function fitsFound(c, p) return p.n == c.s and #p == c.r - 1 end
-- the cards from i to the top of a column make a run that may be carried together
local function isRun(p, i)
    for k = i, #p - 1 do
        if red(p[k]) == red(p[k + 1]) or p[k].r ~= p[k + 1].r + 1 then return false end
    end
    return true
end
-- how many cards can be carried to pile q in one go, using the free spaces and empty columns
local function maxMove(q)
    local free, empty = 0, 0
    for k = 1, 4 do if #game.p.cell[k] == 0 then free = free + 1 end end
    for k = 1, 8 do
        local t = game.p.tab[k]
        if #t == 0 and t ~= q then empty = empty + 1 end
    end
    return (free + 1) * 2 ^ empty
end
local function pileOf(c)
    for _, p in ipairs(game.p.all) do
        for i, x in ipairs(p) do if x == c then return p, i end end
    end
end
-- may `n` cards led by `lead` be put down on pile q (they came from pile `from`)
local function canDrop(lead, n, q, from)
    if not q or q == from then return false end
    if q.kind == "found" then return n == 1 and fitsFound(lead, q) end
    if q.kind == "cell" then return n == 1 and #q == 0 end
    return fitsTab(lead, q) and n <= maxMove(q)
end
local function allHome()
    local n = 0
    for k = 1, 4 do n = n + #game.p.found[k] end
    return n == 52
end
-- nothing is buried under a higher card any more: the rest can simply go home
local function canFinish()
    for k = 1, 8 do
        local p = game.p.tab[k]
        for i = 1, #p - 1 do if p[i].r < p[i + 1].r then return false end end
    end
    return true
end
-- a card no other card will ever need to sit on
local function safeHome(c)
    if c.r <= 2 then return true end
    local f = game.p.found
    if red(c) then return #f[3] >= c.r - 1 and #f[4] >= c.r - 1 end
    return #f[1] >= c.r - 1 and #f[2] >= c.r - 1
end
local function anyMove()
    local p = game.p
    local free, empty, cards = false, false, false
    for k = 1, 4 do if #p.cell[k] == 0 then free = true end end
    for k = 1, 8 do if #p.tab[k] == 0 then empty = true else cards = true end end
    if free and cards then return true end
    for _, src in ipairs(p.all) do
        local c = src.kind ~= "found" and top(src)
        if c then
            if fitsFound(c, p.found[c.s]) then return true end
            if empty and (src.kind == "cell" or #src > 1) then return true end
            for k = 1, 8 do
                local q = p.tab[k]
                if q ~= src and #q > 0 and fitsTab(c, q) then return true end
            end
        end
    end
    return false
end

local onUpdate
local function animate()
    if win and win.loop and win:IsVisible() then win.loop:Start() end
end

local paintHud, checkEnd
local bounce = {}
local function remember()
    Cards.Remember(game, encode())
end
local function started()
    if not game.started then
        game.started = true
        local s = store()
        s.played = (s.played or 0) + 1
    end
end
local function noteStuck()
    if not win then return end
    local stuck = game ~= nil and not game.won and not game.sweep and not anyMove()
    if game then game.stuck = stuck or nil end
    win.stuck:SetShown(stuck)
end

-- lifts the cards from i up off pile p and sets them on q
local function shift(p, i, q)
    local n = #p - i + 1
    for k = i, #p do q[#q + 1] = p[k] end
    for _ = 1, n do p[#p] = nil end
    layout()
    if q.kind == "found" then
        local c = top(q)
        c.homeAt = true
        local pl = tbl.pulse[q.n]
        pl.age = 0
        pl:SetAlpha(0.75)
        pl:Show()
        if c.r == 13 then Games.Glint(pl, "gold", 63, true) end
        snd("jewel-match" .. min(6, max(1, floor(c.r / 2))))
    else
        snd("arc-paper")
    end
    animate()
    checkEnd()
end
local function moveCards(p, i, q)
    remember()
    game.p.lastCard, game.p.lastPile = p[i], p
    started()
    game.moves = game.moves + 1
    shift(p, i, q)
    if not game.won then
        game.sweep, game.sweepIn = true, 0.22
        animate()
    end
    noteStuck()
    save()
    paintHud()
end

-- sends one card home by itself: the lowest that is free and safe to go (any that fits once the rest is easy)
local function homeOne()
    local all = canFinish()
    local best, from
    for _, p in ipairs(game.p.all) do
        local c = p.kind ~= "found" and top(p)
        if c and fitsFound(c, game.p.found[c.s]) and (all or safeHome(c)) and (not best or c.r < best.r) then best, from = c, p end
    end
    if not best then return false end
    shift(from, #from, game.p.found[best.s])
    return true
end
-- finishes any tidying at once
local function flush()
    if not (game and game.sweep) then return end
    while not game.won and homeOne() do end
    game.sweep = nil
    noteStuck()
    save()
    paintHud()
end

function checkEnd()
    if game.won or not allHome() then return end
    game.won = true
    game.sweep = nil
    local s = store()
    s.won = (s.won or 0) + 1
    s.streak = (s.streak or 0) + 1
    s.bestStreak = max(s.bestStreak or 0, s.streak)
    if not s.bestTime or game.elapsed < s.bestTime then
        game.record = s.bestTime ~= nil
        s.bestTime = floor(game.elapsed)
    end
    if not s.bestMoves or game.moves < s.bestMoves then s.bestMoves = game.moves end
    s.game = nil
    snd("arc-victory")
    win.stuck:Hide()
    bounce.pending = true -- the flourish waits for the last card to land
    animate()
    paintHud()
    Games.Notify("freecell")
end

local function home(c)
    local p, i = pileOf(c)
    if not p or p.kind == "found" or i ~= #p then return false end
    local f = game.p.found[c.s]
    if not fitsFound(c, f) then return false end
    moveCards(p, i, f)
    return true
end
-- a plain click: the card (and any cards on it) goes to the best place there is
local function smart(c, homeOnly)
    local p, i = pileOf(c)
    if not p or p.kind == "found" then return false end
    local n = #p - i + 1
    if n == 1 and home(c) then return true end
    if homeOnly then return false end
    if p.kind == "tab" and not isRun(p, i) then return false end
    local tab = game.p.tab
    for k = 1, 8 do
        local q = tab[k]
        if q ~= p and #q > 0 and canDrop(c, n, q, p) then moveCards(p, i, q) return true end
    end
    if n == 1 and p.kind == "tab" then
        for k = 1, 4 do
            local q = game.p.cell[k]
            if #q == 0 then moveCards(p, i, q) return true end
        end
    end
    -- an empty column, unless that would only shuffle a whole column sideways
    if not (p.kind == "tab" and i == 1) then
        for k = 1, 8 do
            local q = tab[k]
            if #q == 0 and canDrop(c, n, q, p) then moveCards(p, i, q) return true end
        end
    end
    return false
end

-- ---------------------------------------------------------------- the winning flourish
local flying = {}
function bounce.start()
    if not Games.Motion() then bounce.pending = nil win.showResult() return end
    flying = {}
    for r = 13, 1, -1 do
        for k = 1, 4 do
            local c = game.p.found[k][r]
            if c then flying[#flying + 1] = c end
        end
    end
    bounce.t, bounce.next, bounce.n = 0, 0.25, 0
    bounce.on, bounce.pending = true, nil
    animate()
end
local function ghost(c)
    local g
    for _, t in ipairs(ghosts) do if not t.on then g = t break end end
    if not g then
        if #ghosts >= 260 then return end
        g = tbl.trail:CreateTexture(nil, "ARTWORK")
        g:SetSize(fit.w, fit.h)
        ghosts[#ghosts + 1] = g
    end
    g.on, g.age = true, 0
    art(g, c.i)
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", tbl, "TOPLEFT", Cards.Snap(fit, c.x), -Cards.Snap(fit, c.y))
    g:SetAlpha(0.5)
    g:Show()
end
function bounce.stop()
    bounce.on, bounce.pending = false, nil
    for _, g in ipairs(ghosts) do g.on = nil g:Hide() end
    for _, c in ipairs(CARDS) do c.flying = nil c.frame:Hide() end
    win.showResult()
end
local function bounceStep(dt)
    bounce.t = bounce.t + dt
    local W, H = tbl:GetWidth(), tbl:GetHeight()
    if bounce.n < #flying and bounce.t >= bounce.next then
        bounce.n = bounce.n + 1
        bounce.next = bounce.t + 0.16
        local c = flying[bounce.n]
        c.flying = true
        c.x, c.y = c.tx, c.ty
        c.vx = (math.random() < 0.5 and -1 or 1) * (110 + math.random() * 170)
        c.vy = -(60 + math.random() * 220)
        c.frame:SetFrameLevel(tbl:GetFrameLevel() + 120 + bounce.n)
        c.trailIn = 0
    end
    local alive = false
    for k = 1, bounce.n do
        local c = flying[k]
        if c.flying then
            alive = true
            c.vy = c.vy + 1500 * dt
            c.x, c.y = c.x + c.vx * dt, c.y + c.vy * dt
            if c.y + CH > H then c.y = H - CH c.vy = -c.vy * 0.72 end
            place(c)
            c.trailIn = c.trailIn - dt
            if c.trailIn <= 0 then c.trailIn = 0.025 ghost(c) end
            if c.x > W + 4 or c.x + CW < -4 then c.flying = nil c.frame:Hide() end
        end
    end
    for _, g in ipairs(ghosts) do
        if g.on then
            g.age = g.age + dt
            g:SetAlpha(max(0, 0.5 * (1 - g.age / 0.7)))
            if g.age >= 0.7 then g.on = nil g:Hide() end
        end
    end
    if bounce.n >= #flying and not alive then bounce.stop() end
end

-- ---------------------------------------------------------------- the mouse
local drag
local last = { t = -10 } -- the last plain click, to spot a double-click
local function cursor()
    local scale = tbl:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local left, topY = tbl:GetLeft(), tbl:GetTop()
    if not (left and topY) then return nil end
    return cx / scale - left, topY - cy / scale
end
local function hit(x, y)
    local bc, bp, bi
    for _, p in ipairs(game.p.all) do
        for i = #p, 1, -1 do
            local c = p[i]
            if c.x and not c.wait and x >= c.x and x <= c.x + CW and y >= c.y and y <= c.y + CH then
                if not bc or c.z > bc.z then bc, bp, bi = c, p, i end
                break
            end
        end
    end
    return bc, bp, bi
end
local function dropPile(c)
    local mx, my = c.x + CW / 2, c.y + CH / 2
    for k = 1, 8 do
        local x = tabXY(k)
        if mx >= x - GX / 2 and mx <= x + CW + GX / 2 then
            if my >= TAB_Y - 12 then return game.p.tab[k] end
            if my >= Y0 - CH / 2 then return k <= 4 and game.p.cell[k] or game.p.found[k - 4] end
        end
    end
end

-- While a card is held, every place it may go glows softly; the one under it glows brighter.
local function glowAt(tex, q)
    local t = top(q)
    local tx, ty
    if t then tx, ty = t.tx, t.ty else tx, ty = pileXY(q) end
    around(tex, tbl, 1)
    tex:SetPoint("TOPLEFT", tbl, "TOPLEFT", tx - 34 * CW / 150 - 1, -(ty - 24 * CH / 206 - 1))
end
local function hideHints()
    for _, h in ipairs(tbl.hints) do
        if h.on then
            h.on = nil
            h.pulse:Stop()
            h:Hide()
        end
    end
    tbl.target:Hide()
    tbl.capacity:Hide()
end
local function showHints()
    local lead, n, k = drag.cards[1], #drag.cards, 0
    for _, q in ipairs(game.p.all) do
        if canDrop(lead, n, q, drag.p) then
            k = k + 1
            local h = tbl.hints[k]
            if not h then
                h = tbl.hintLayer:CreateTexture(nil, "OVERLAY")
                h:SetTexture(TEX .. "card-glow")
                h:SetBlendMode("ADD")
                h:SetVertexColor(0.55, 1, 0.62)
                h.pulse = h:CreateAnimationGroup()
                h.pulse:SetLooping("BOUNCE")
                local a = h.pulse:CreateAnimation("Alpha")
                a:SetFromAlpha(0.26)
                a:SetToAlpha(0.70)
                a:SetDuration(0.55)
                if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
                tbl.hints[k] = h
            end
            glowAt(h, q)
            h.on = true
            h:Show()
            if Games.Motion() then h.pulse:Play() else h:SetAlpha(0.58) end
        end
    end
    return k
end
local function letGo(d)
    for _, c in ipairs(d.cards) do
        c.flying = nil
        lift(c, false)
        c.frame.glow:Hide()
    end
    hideHints()
end
-- the held cards slide back to where they were
local function cancelDrag()
    local d = drag
    drag = nil
    if not d then return end
    if d.moving then
        letGo(d)
        if game then layout() animate() end
    end
end
local function shake(c)
    if not Games.Motion() then return end
    c.shake = 0
    animate()
end

local function onDown(button)
    if drag or (button ~= "LeftButton" and button ~= "RightButton") then return end
    local guide = tbl.guided
    tbl.ClearGuide()
    if bounce.on then bounce.stop() return end
    if not game or game.won or (win and win.paused) then return end
    flush()
    if game.won then return end
    local x, y = cursor()
    if not x then return end
    local c, p, i = hit(x, y)
    if button == "RightButton" then
        last.card = nil
        if c then home(c) end
        return
    end
    -- a second click in the same spot: send the card you just clicked home, and nothing else
    if not guide and last.card and GetTime() - last.t <= 0.35 and abs(x - last.x) <= 6 and abs(y - last.y) <= 6 then
        local lc = last.card
        last.card = nil
        home(lc)
        return
    end
    last.card = nil
    if not c or p.kind == "found" then return end
    if p.kind == "tab" and not isRun(p, i) then shake(c) return end
    drag = { p = p, i = i, x0 = x, y0 = y, ox = x - c.x, oy = y - c.y, cards = {} }
    tbl.PickGuide(drag, guide)
    for k = i, #p do drag.cards[#drag.cards + 1] = p[k] end
end
local function trackDrag()
    if drag and game then
        local x, y = cursor()
        if x then
            if not drag.moving and (abs(x - drag.x0) > 4 or abs(y - drag.y0) > 4) then
                drag.moving = true
                for k, c in ipairs(drag.cards) do
                    c.flying = true
                    c.frame:SetFrameLevel(tbl:GetFrameLevel() + 200 + k)
                    lift(c, "drag")
                end
                drag.cards[1].frame.glow:Show()
                drag.hints = showHints()
            end
            if drag.moving then
                local off = drag.p.kind == "tab" and upOffset(drag.p) or UP_OFF
                for k, c in ipairs(drag.cards) do
                    c.x, c.y = x - drag.ox, y - drag.oy + (k - 1) * off
                    place(c)
                end
                local lead = drag.cards[1]
                local q = dropPile(lead)
                if #drag.cards > 1 and drag.checked ~= (q or false) then
                    drag.checked = q or false
                    local maxCards = maxMove(q)
                    local chip = tbl.capacity
                    local ink = #drag.cards > maxCards and Games.SoftRed or GOLD
                    chip:SetEdge(ink[1], ink[2], ink[3], 1)
                    chip.text:SetTextColor(ink[1], ink[2], ink[3])
                    chip.text:SetText(("%d / %d"):format(#drag.cards, maxCards))
                    chip:ClearAllPoints()
                    chip:SetPoint("TOPRIGHT", lead.frame, "TOPRIGHT", -2, -2)
                    chip:Show()
                end
                if not canDrop(lead, #drag.cards, q, drag.p) then q = nil end
                if drag.over ~= q then
                    drag.over = q
                    if q then
                        glowAt(tbl.target, q)
                        tbl.target:Show()
                    else
                        tbl.target:Hide()
                    end
                end
            end
        end
        return true
    end
end
local function onUp()
    trackDrag()
    local d = drag
    drag = nil
    if not d or not game then return end
    if not d.moving then
        if d.hinted then
            moveCards(d.p, d.hinted, d.to)
            return
        end
        local c = d.p[d.i]
        if not c then return end
        if smart(c) then
            last.card, last.t, last.x, last.y = c, GetTime(), d.x0, d.y0
        else
            shake(c)
        end
        return
    end
    local lead = d.cards[1]
    letGo(d)
    local q = dropPile(lead)
    if canDrop(lead, #d.cards, q, d.p) then moveCards(d.p, d.i, q) else layout() snd("arc-paper") animate() end
end

function onUpdate(dt, loop)
    local busy = trackDrag()
    if bounce.on then
        if not Games.Motion() then bounce.stop() else bounceStep(dt) end
        busy = true
    elseif game then
        local moving = false
        for _, c in ipairs(CARDS) do
            if c.wait then
                c.wait = c.wait - dt
                moving = true
                if c.wait <= 0 then c.wait = nil if c.i % 6 == 0 then snd("arc-deal") end end
            elseif c.shake then
                c.shake = Games.Motion() and c.shake + dt or 1
                local k = c.shake / 0.22
                c.shakeX = k < 1 and math.sin(k * math.pi * 4) * 4 * (1 - k) or nil
                if k >= 1 then c.shake = nil end
                if not c.flying then place(c) end
                moving = true
            elseif c.x and not c.flying and (c.x ~= c.tx or c.y ~= c.ty) then
                if c.goX ~= c.tx or c.goY ~= c.ty then
                    c.goX, c.goY, c.fromX, c.fromY, c.tt = c.tx, c.ty, c.x, c.y, 0
                    local dist = math.sqrt((c.tx - c.x) ^ 2 + (c.ty - c.y) ^ 2)
                    c.dur = max(0.14, min(0.32, dist / 1500))
                end
                c.tt = Games.Motion() and c.tt + dt or c.dur
                local k = min(1, c.tt / c.dur)
                local e = 1 - (1 - k) ^ 3
                if k >= 1 then
                    c.x, c.y = c.tx, c.ty
                else
                    if not c.travel then
                        c.travel = true
                        c.frame:SetFrameLevel(tbl:GetFrameLevel() + 150 + c.z)
                        lift(c, true)
                    end
                    c.x, c.y = Cards.Flight(c, e)
                    moving = true
                end
                place(c)
                if c.x == c.tx and c.y == c.ty then
                    c.goX, c.goY = nil, nil
                    if c.travel then lift(c, false) end
                    c.travel = nil
                    c.frame:SetFrameLevel(tbl:GetFrameLevel() + c.z)
                    if c.homeAt then
                        c.homeAt = nil
                        sparkle(c.x + CW / 2, c.y + CH / 2, INK[SUITS[c.s][2]], 10)
                    end
                end
            elseif c.homeAt then
                c.homeAt = nil
            end
        end
        if sparkStep(dt) or moving then busy = true end
        if bounce.pending and not moving then
            bounce.start()
            busy = true
        end
        if game.sweep and not game.won then
            game.sweepIn = (game.sweepIn or 0) - dt
            if game.sweepIn <= 0 then
                game.sweepIn = 0.09
                if not homeOne() and not game.won then
                    game.sweep = nil
                    noteStuck()
                    save()
                end
            end
            busy = true
        end
    end
    if not busy then loop:Stop() end
end

local STREAK_INK = { 1.00, 0.82, 0.35 }
function paintHud()
    if not (win and game) then return end
    local s = store()
    local hud = win.hud
    hud:Set("time", clock(game.elapsed))
    hud:Set("moves", game.moves)
    hud:Set("deal", "#" .. game.seed)
    hud:Set("won", ("%d of %d"):format(s.won or 0, s.played or 0))
    hud:Set("streak", s.streak or 0, (s.streak or 0) >= 2 and STREAK_INK or C.white)
    win.undo:SetEnabled(#game.hist > 0 and not game.won)
    win.redo:SetEnabled(#game.future > 0 and not game.won)
end

local function dealNumber(n)
    n = floor(tonumber(n) or 0)
    if n < 1 or n > MAX_DEAL then return nil end
    return n
end
local function deal(seed, from)
    local s = store()
    if win.paused then win:Resume(true) end
    if game and game.started and not game.won then s.streak = 0 end
    if drag then
        local d = drag
        drag = nil
        if d.moving then letGo(d) end
    end
    hideHints()
    Cards.Settle(tbl, sparks)
    last.card = nil
    if bounce.on then for _, g in ipairs(ghosts) do g.on = nil g:Hide() end end
    bounce.on, bounce.pending = false, nil
    game = { p = newPiles(), moves = 0, elapsed = 0, hist = {}, future = {}, seed = dealNumber(seed) or floor(math.random() * MAX_DEAL) + 1 }
    win.card:Close()
    local ok = false
    if from and type(from.state) == "string" then
        ok = decode(from.state)
        if ok then
            game.moves, game.elapsed = tonumber(from.moves) or 0, tonumber(from.time) or 0
            game.seed, game.started = dealNumber(from.seed) or game.seed, from.started and true or false
        end
    end
    if not ok then
        for _, pile in ipairs(game.p.all) do for i = #pile, 1, -1 do pile[i] = nil end end
        local order = {}
        for i = 1, 52 do order[i] = CARDS[i] end
        local R = rng(game.seed)
        for i = 52, 2, -1 do
            local j = R(1, i)
            order[i], order[j] = order[j], order[i]
        end
        for k = 1, 52 do
            local col = game.p.tab[(k - 1) % 8 + 1]
            col[#col + 1] = order[k]
        end
    end
    local midX = X0 + 3.5 * (CW + GX)
    for _, c in ipairs(CARDS) do
        c.flying, c.travel, c.wait, c.shake, c.shakeX, c.homeAt = nil, nil, nil, nil, nil, nil
        c.frame:Show()
        c.frame.glow:Hide()
        lift(c, false)
        if not ok then c.x, c.y = midX, Y0 end
    end
    if not ok and Games.Motion() then
        local n = 0
        for row = 1, 7 do
            for col = 1, 8 do
                local c = game.p.tab[col][row]
                if c then n = n + 1 c.wait = n * 0.016 end
            end
        end
    end
    layout(ok or not Games.Motion())
    for _, c in ipairs(CARDS) do place(c) end
    game.sweep, game.sweepIn = true, (ok or not Games.Motion()) and 0.1 or 1.3
    win.stuck:Hide()
    save()
    paintHud()
    animate()
    if not ok then snd("arc-deal") end
    Games.Notify("freecell")
end

local function undo(forward)
    if not game or game.won or win.paused then return end
    if #(forward and game.future or game.hist) == 0 then return end
    cancelDrag()
    last.card = nil
    Cards.Settle(tbl, sparks)
    decode(Cards.Restore(game, encode(), forward))
    for _, c in ipairs(CARDS) do
        c.wait, c.homeAt, c.shake, c.shakeX = nil, nil, nil, nil
        c.travel, c.goX, c.goY = nil, nil, nil
        lift(c, false)
        place(c)
    end
    layout()
    animate()
    noteStuck()
    save()
    paintHud()
    snd("arc-paper")
end

-- a started deal that is thrown away counts as not won, so ask first
local function askDeal(n)
    if game and game.started and not game.won then
        Kit.Confirm("Deal new cards? This one counts as a loss.", function() deal(n) end)
    else
        deal(n)
    end
end
-- every deal has a number; typing one brings that deal back
local function pickDeal(text)
    local n = dealNumber(tostring(text or ""):match("^%s*#?(%d+)%s*$"))
    if not (n and win) then return false end
    askDeal(n)
    return true
end
local function giveUp()
    if not (win and game) then return end
    local function go()
        if not win then return end
        local st = store()
        if game and game.started and not game.won then st.streak = 0 end
        st.game = nil
        if win.paused then win:Resume(true) end
        cancelDrag()
        game = nil
        win:Hide()
        Games.Notify("freecell")
    end
    if game.started and not game.won then
        Kit.Confirm("Give up? This deal counts as a loss.", go)
    else
        go()
    end
end

local function priority(p, i, q)
    local score = q.kind == "cell" and -20 or q.kind == "found" and 40 or #q == 0 and 0 or 20
    if p.kind == "cell" then return score + (#q > 0 and 55 or 0) end
    if i == 1 then return score + 75 end
    local nextCard = p[i - 1]
    if fitsFound(nextCard, game.p.found[nextCard.s]) and safeHome(nextCard) then return score + 120 end
    local free = 0
    for _, t in ipairs(game.p.cell) do
        local c = top(t)
        if not c then free = free + 1
        elseif red(c) ~= red(nextCard) and c.r + 1 == nextCard.r then return score + 45 end
    end
    if q.kind == "cell" and free <= 2 then
        local opens
        for _, t in ipairs(game.p.tab) do
            if t ~= p and #t > 0 and fitsTab(nextCard, t) then opens = true break end
        end
        if not opens then score = score - 65 end
    end
    if isRun(p, i - 1) then return score - 50 end
    return score + math.max(0, 15 - nextCard.r * 3)
end

local function build()
    local f = Kit.Window("FojjiCoreFreeCell", "Darkmoon Freecell", TABLE_W + 24, 628)
    Games.Dress(f, "freecell")
    f:SetFrameStrata("DIALOG")
    win = f
    sound.frame = f

    local hud = Games.Hud(f, { { "TIME", "time", "LEFT" }, { "MOVES", "moves", "LEFT" }, { "DEAL", "deal", "CENTER" },
        { "STREAK", "streak", "RIGHT" }, { "GAMES WON", "won", "RIGHT" } })
    hud:SetPoint("TOPLEFT", 12, -44)
    hud:SetPoint("TOPRIGHT", -12, -44)
    Kit.Edge(hud, GOLD, 0.35)
    for _, b in pairs(hud.blocks) do
        Kit.SetFont(b.label, 11)
        b.label:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    end
    f.hud = hud

    -- the felt table
    local t = CreateFrame("Frame", nil, f)
    t:SetPoint("TOPLEFT", 12, -94)
    t:SetPoint("BOTTOMRIGHT", -12, 54)
    if t.SetClipsChildren then t:SetClipsChildren(true) end
    local base = t:CreateTexture(nil, "BACKGROUND", nil, -1)
    base:SetAllPoints()
    base:SetColorTexture(0.02, 0.08, 0.10, 1)
    local felt = t:CreateTexture(nil, "BACKGROUND")
    felt:SetAllPoints()
    felt:SetTexture(MEDIA .. "fc-velvet")
    felt:SetTexCoord(0, 1, 0, 1)
    Kit.Edge(t, GOLD, 0.6)
    local inner = CreateFrame("Frame", nil, t)
    inner:SetPoint("TOPLEFT", 3, -3)
    inner:SetPoint("BOTTOMRIGHT", -3, 3)
    Kit.Edge(inner, { 0, 0, 0 }, 0.45)
    tbl = t
    Cards.Inlay(t, TAB_Y - 1, Games.Themes.freecell.accent)
    t.trail = CreateFrame("Frame", nil, t)
    t.trail:SetAllPoints()
    t.trail:SetFrameLevel(t:GetFrameLevel() + 100)
    local function spot(x, y, suit)
        local e = CreateFrame("Frame", nil, t)
        e:SetSize(CW, CH)
        e:SetPoint("TOPLEFT", x, -y)
        local s = e:CreateTexture(nil, "BORDER")
        s:SetAllPoints()
        s:SetTexture(TEX .. "card-slot")
        s:SetTexCoord(0, CARD_U, 0, 1)
        s:SetAlpha(suit == 0 and 0.4 or 0.72)
        return e
    end
    t.pulse = {}
    for k = 1, 4 do Cards.SpareSlot(spot(slotXY(k))) end
    for k = 1, 4 do
        local fx, fy = slotXY(k + 4)
        local e = spot(fx, fy, k)
        local pl = t:CreateTexture(nil, "ARTWORK")
        pl:SetTexture(TEX .. "card-glow")
        pl:SetBlendMode("ADD")
        pl:SetVertexColor(1, 0.82, 0.36)
        around(pl, e, 2)
        pl:Hide()
        t.pulse[k] = pl
        Cards.Ranks(t, fx, fy + CH + 5, k, Games.Themes.freecell.accent, e)
    end
    for k = 1, 8 do local x, y = tabXY(k) spot(x, y, 0) end
    fit = Cards.Fit(t, CW)
    for _, c in ipairs(CARDS) do makeCard(c) end

    t.hintLayer = CreateFrame("Frame", nil, t)
    t.hintLayer:SetAllPoints()
    t.hintLayer:SetFrameLevel(t:GetFrameLevel() + 90)
    t.hints = {}
    t.capacity = Games.Chip(t, 48, 17)
    t.capacity:SetFrameLevel(t:GetFrameLevel() + 240)
    t.capacity:Hide()
    t.fx = CreateFrame("Frame", nil, t)
    t.fx:SetAllPoints()
    t.fx:SetFrameLevel(t:GetFrameLevel() + 270)
    for k = 1, 4 do t.pulse[k]:SetParent(t.fx) t.pulse[k]:SetDrawLayer("OVERLAY") end
    t.target = t.fx:CreateTexture(nil, "OVERLAY")
    t.target:SetTexture(TEX .. "card-glow")
    t.target:SetBlendMode("ADD")
    t.target:SetVertexColor(0.45, 1, 0.55, 0.95)
    t.target:Hide()
    -- the pause veil and the result card sit above everything on the table
    t.cover = CreateFrame("Frame", nil, t)
    t.cover:SetAllPoints()
    t.cover:SetFrameLevel(t:GetFrameLevel() + 250)
    t.top = CreateFrame("Frame", nil, t)
    t.top:SetAllPoints()
    t.top:SetFrameLevel(t:GetFrameLevel() + 290)

    -- shown when no card can go anywhere
    f.stuck = Games.Chip(t, 250, 24)
    f.stuck:SetPoint("BOTTOM", 0, 10)
    f.stuck:SetFrameLevel(t:GetFrameLevel() + 240)
    f.stuck:SetEdge(Games.SoftRed[1], Games.SoftRed[2], Games.SoftRed[3], 0.9)
    f.stuck.text:SetText("No moves left. Undo or deal again.")
    f.stuck:Hide()

    t:EnableMouse(true)
    t:SetScript("OnMouseDown", function(_, button) onDown(button) animate() end)
    t:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then onUp() end end)

    f.card = Games.ResultCard(t.top)
    function f.showResult()
        if not (game and game.won) then return end
        local s = store()
        if winTitleFor ~= game or not winTitle then
            winTitleFor = game
            winTitle = WIN_TITLES[math.random(#WIN_TITLES)]
        end
        f.card:Open({
            title = winTitle, tone = "win", big = clock(game.elapsed),
            lines = {
                Addon.Tr("Deal #%d solved in %d moves"):format(game.seed, game.moves),
                Addon.Tr("Best time %s  ·  fewest moves %s"):format(clock(s.bestTime or 0), tostring(s.bestMoves or "-")),
                Addon.Tr("Won %d of %d  ·  streak %d"):format(s.won or 0, s.played or 0, s.streak or 0),
            },
            best = game.record and "New best!" or nil,
            buttons = { { "New deal", function() deal() end } },
        })
        if not Games.Motion() then return end
        local W, H = t:GetWidth(), t:GetHeight()
        for i = 1, 6 do
            C_Timer.After((i - 1) * 0.18, function()
                if not (f.card:IsOpen() and f:IsVisible()) then return end
                local x = W / 2 + (math.random() < 0.5 and -1 or 1) * (170 + math.random() * 60)
                local y = H / 2 + (math.random() - 0.5) * 220
                sparkle(x, y, INK[math.random(2)], 18)
                animate()
            end)
        end
    end

    -- footer
    local plate = f:CreateTexture(nil, "BACKGROUND", nil, 4)
    plate:SetPoint("BOTTOMLEFT", 1, 1)
    plate:SetPoint("BOTTOMRIGHT", -1, 1)
    plate:SetHeight(52)
    plate:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.86)
    Cards.History(f, undo)
    local restart = Kit.Button(f, "Restart", 85, 26, function()
        if not game or game.won then return end
        local sd, st = game.seed, game.started
        game.started = false
        deal(sd)
        game.started = st
        save()
    end)
    restart:SetPoint("LEFT", f.redo, "RIGHT", 6, 0)
    restart.tip = "Restart"
    restart.tipBody = "Start this deal over."
    local stop = Kit.Button(f, "Give up", 72, 26, giveUp)
    stop:SetPoint("LEFT", restart, "RIGHT", 6, 0)
    stop.tip = "Give up"
    stop.tipBody = "End this deal. It counts as a loss."
    Games.Cards.Guide(t, f, stop, CW, CH, function()
        if not game or game.won or drag or f.paused then return end
        flush()
        if not game.won then return game.p end
    end, function(p, i, c)
        return (p.kind == "tab" and isRun(p, i)) or (p.kind == "cell" and i == #p)
    end, canDrop, pileXY, priority)
    local newDeal = Kit.Button(f, "New deal", 96, 26, function() askDeal() end, "primary")
    newDeal:SetPoint("BOTTOMRIGHT", -12, 14)
    Cards.Footer(f, restart, stop, newDeal)
    f.pick = Kit.Input(f, 104, 26, "Deal number", nil, function(self, text)
        if pickDeal(text) then self:SetText("") end
    end)
    f.pick:SetMaxLetters(12)
    f.pick:SetPoint("RIGHT", newDeal, "LEFT", -6, 0)
    f.pick:SetScript("OnEnter", function(self) Kit.Tip(self, "Deal number", "Type one and press Enter to play that deal.") end)
    f.pick:SetScript("OnLeave", function() GameTooltip:Hide() end)

    Games.Loop(f, onUpdate)
    -- Only the clock pauses. Cards already on the move are left to settle, so the pause is given a
    -- stand-in loop and never stops (or is tripped by) the real one.
    Games.Pausable(f, {
        running = function() return game ~= nil and game.started and not game.won and true or false end,
        loop = { On = function() return false end, Start = function() end, Stop = function() end },
        cover = t.cover,
        hideBoard = true,
        theme = "freecell",
        onPause = function() cancelDrag() last.card = nil end,
    })
    -- the same as the Give up button, which asks for itself: the deal counts as a loss
    Games.HeaderTools(f, { help = HELP, sound = sound, pause = true, endGame = {
        active = function() return game ~= nil and game.started and not game.won and true or false end,
        finish = giveUp,
        tip = "Give up this deal. It counts as a loss.",
    } })

    local function tick()
        if game and game.started and not game.won and not f.paused then
            game.elapsed = game.elapsed + 1
            hud:Set("time", clock(game.elapsed))
        end
    end
    f:HookScript("OnShow", function()
        refit()
        if not game then deal(nil, store().game) end
        if not f.ticker then f.ticker = C_Timer.NewTicker(1, tick) end
        paintHud()
        animate()
    end)
    f:HookScript("OnHide", function()
        if f.ticker then f.ticker:Cancel() f.ticker = nil end
        drag = nil
        if game then
            flush()
            layout(true)
            for _, c in ipairs(CARDS) do
                c.wait, c.shake, c.shakeX, c.homeAt = nil, nil, nil, nil
                if not game.won then
                    c.flying, c.travel, c.goX, c.goY = nil, nil, nil, nil
                    lift(c, false)
                    c.frame.glow:Hide()
                    c.frame:SetFrameLevel(t:GetFrameLevel() + (c.z or 2))
                    place(c)
                end
            end
        end
        hideHints()
        if bounce.on or bounce.pending then bounce.stop() end
        if f.loop then f.loop:Stop() end
        save()
    end)
    Games.Window(f, "freecell")
    return f
end

function FC.Toggle()
    if not win then build() win:Show() return end
    win:SetShown(not win:IsShown())
end

Games.Register({
    key = "freecell", name = "Darkmoon Freecell", category = "classic", order = 25, players = "1",
    desc = "Build each suit from Ace to King. Use the four free cells for spare cards.", cardDesc = "Build suits from Ace to King. Use four spare cells.",
    slash = { "freecell", "cells" },
    theme = "freecell",
    icon = MEDIA .. "icon-freecell",
    open = function() FC.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        local s = FojjiCoreDB and FojjiCoreDB.freecell
        if type(s) ~= "table" then return nil end
        local out = {}
        if (s.won or 0) > 0 then
            out.stat = Addon.Tr("Won %d · streak %d"):format(s.won, s.streak or 0)
        elseif (s.played or 0) > 0 then
            out.stat = Addon.Tr("Played %d"):format(s.played)
        end
        if type(s.game) == "table" and s.game.started then out.badge = "live" end
        return out
    end,
})

-- test hooks
function FC._state() return game end
function FC._win() return win end
function FC._deal(seed, from) deal(seed, from) end
function FC._smart(c, homeOnly) return smart(c, homeOnly) end
function FC._undo() undo() end
function FC._cards() return CARDS end
function FC._step(dt) if win and win.loop and win.loop:On() then win.loop:Tick(dt) end end
function FC._down(button) onDown(button or "LeftButton") animate() end
function FC._up() onUp() end
function FC._drag() return drag end
function FC._giveUp() giveUp() end
function FC._pick(text) return pickDeal(text) end
function FC._flush() flush() end
function FC._max(q) return maxMove(q) end
function FC._anyMove() return anyMove() end
function FC._encode() return encode() end
function FC._fit() return fit end
function FC._refit() refit() if game then for _, c in ipairs(CARDS) do place(c) end end end
function FC._hints() local n = 0 if tbl then for _, h in ipairs(tbl.hints) do if h.on then n = n + 1 end end end return n end
-- a move as the mouse would make it: the cards from i up on pile p go to pile q, if the rules allow
function FC._move(p, i, q)
    if not game or game.won or not p[i] or p.kind == "found" then return false end
    if p.kind == "tab" and not isRun(p, i) then return false end
    if not canDrop(p[i], #p - i + 1, q, p) then return false end
    moveCards(p, i, q)
    return true
end
