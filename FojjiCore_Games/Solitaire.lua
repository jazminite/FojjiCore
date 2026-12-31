local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Darkmoon Solitaire: classic patience on a felt table.
-- Nothing runs while the window is closed. While it is open there is a one-second clock, and a
-- loop that only runs while cards are moving.
local Sol = {}
Games.Solitaire = Sol

local CW, CH, GX = 66, 92, 24
local X0, Y0 = 16, 12
local DOWN_OFF, UP_OFF, FAN = 10, 32, 22
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local MEDIA = Games.Media or "Interface\\AddOns\\FojjiCore_Games\\media\\"

local SUITS = {
    { "Hearts", 1, 0 },
    { "Diamonds", 1, 1 },
    { "Spades", 2, 2 },
    { "Clubs", 2, 3 },
}
local INK = { { 0.86, 0.22, 0.24 }, { 0.82, 0.80, 0.86 } }
local RANKS = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K" }
local RANK_NAMES = { "Ace", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Jack", "Queen", "King" }

local HELP = {
    "Sort all the cards into four suits, Ace to King.",
    "Stack cards red on black, going down.",
    "Click a card to move it, or drag it.",
    "Click the deck for more cards.",
}
local WIN_TITLES = { "The Faire salutes you!", "Silas Darkmoon tips his hat.", "Worth a Faire ticket or two." }
local winTitle, winTitleFor
local SOFT = { 0.74, 0.76, 0.80 }

-- the window's own colours (the table itself is felt)
Games.Themes = Games.Themes or {}
Games.Themes.solitaire = Games.Themes.solitaire or { accent = { 0.90, 0.74, 0.36 }, head = { 0.03, 0.09, 0.06 } }

local win, tbl
local sound = Games.Sound("solitaire")
local function snd(name) sound.Play(name) end
local function clock(sec)
    sec = floor(sec or 0)
    return ("%d:%02d"):format(floor(sec / 60), sec % 60)
end
local function rng(seed)
    local s = seed % 2147483646 + 1
    return function(a, b)
        s = s * 16807 % 2147483647
        local r = (s - 1) / 2147483646
        if a then return a + floor(r * (b - a + 1)) end
        return r
    end
end

local function store()
    FojjiCoreDB.solitaire = FojjiCoreDB.solitaire or { played = 0, won = 0, streak = 0, bestStreak = 0 }
    return FojjiCoreDB.solitaire
end

local CARDS = {}
for s = 1, 4 do for r = 1, 13 do CARDS[#CARDS + 1] = { s = s, r = r, i = #CARDS + 1 } end end
local function red(c) return SUITS[c.s][2] == 1 end

local game
local function newPiles()
    local p = { stock = { kind = "stock" }, waste = { kind = "waste" }, found = {}, tab = {} }
    for i = 1, 4 do p.found[i] = { kind = "found", n = i } end
    for i = 1, 7 do p.tab[i] = { kind = "tab", n = i } end
    p.all = { p.stock, p.waste }
    for i = 1, 4 do p.all[#p.all + 1] = p.found[i] end
    for i = 1, 7 do p.all[#p.all + 1] = p.tab[i] end
    return p
end

local function encode()
    local out = {}
    for k, pile in ipairs(game.p.all) do
        local s = {}
        for _, c in ipairs(pile) do s[#s + 1] = (c.up and "!" or "") .. string.char(47 + c.i) end
        out[k] = table.concat(s)
    end
    return table.concat(out, "|")
end
local function decode(str)
    local parts, k = {}, 0
    for part in (str .. "|"):gmatch("([^|]*)|") do k = k + 1 parts[k] = part end
    if k ~= #game.p.all then return false end
    local seen = {}
    for idx, pile in ipairs(game.p.all) do
        for i = #pile, 1, -1 do pile[i] = nil end
        local up = false
        for ch in parts[idx]:gmatch(".") do
            if ch == "!" then up = true
            else
                local c = CARDS[ch:byte() - 47]
                if not c or seen[c] then return false end
                seen[c] = true
                c.up = up
                pile[#pile + 1] = c
                up = false
            end
        end
    end
    for _, c in ipairs(CARDS) do if not seen[c] then return false end end
    return true
end
local function save()
    if not game then return end
    local s = store()
    if game.won then s.game = nil return end
    s.game = { state = encode(), moves = game.moves, time = game.elapsed, seed = game.seed, draw3 = game.draw3, started = game.started }
end

local TABLE_W = 7 * CW + 6 * GX + 2 * X0
local TAB_Y = Y0 + CH + 16
local function stockXY() return X0, Y0 end
local function wasteXY() return X0 + CW + GX, Y0 end
local function foundXY(n) return X0 + (n + 2) * (CW + GX), Y0 end
local function tabXY(n) return X0 + (n - 1) * (CW + GX), TAB_Y end
local function pileXY(p)
    if p.kind == "stock" then return stockXY() elseif p.kind == "waste" then return wasteXY()
    elseif p.kind == "found" then return foundXY(p.n) end
    return tabXY(p.n)
end
local function upOffset(p)
    local downs, ups = 0, 0
    for _, c in ipairs(p) do if c.up then ups = ups + 1 else downs = downs + 1 end end
    if ups <= 1 then return UP_OFF end
    local room = (tbl and tbl:GetHeight() or 460) - TAB_Y - CH - 8 - downs * DOWN_OFF
    return max(10, min(UP_OFF, floor(room / (ups - 1))))
end

local function layout(instant)
    if tbl.ClearGuide then tbl.ClearGuide() end
    Games.Cards.ShowRanks(tbl, game.p.found, instant)
    local level = tbl:GetFrameLevel()
    local function put(c, x, y, z, stacked)
        if c.stacked ~= stacked then
            c.stacked = stacked
            if not c.lifted then c.frame.shadow:SetShown(not stacked) end
        end
        c.tx, c.ty = x, y
        if instant or not c.x then c.x, c.y, c.goX, c.goY = x, y, nil, nil end
        c.z = z
        if not c.flying then c.frame:SetFrameLevel(level + z) end
    end
    local p = game.p
    for i, c in ipairs(p.stock) do put(c, X0, Y0, 2 + i, i > 1) end
    local wx, wy = wasteXY()
    local first = max(1, #p.waste - 2)
    for i, c in ipairs(p.waste) do
        local fan = game.draw3 and max(0, i - first) or 0
        put(c, wx + fan * FAN, wy, 2 + i, fan == 0 and i > 1)
    end
    for k = 1, 4 do
        local fx, fy = foundXY(k)
        for i, c in ipairs(p.found[k]) do put(c, fx, fy, 2 + i, i > 1) end
    end
    for k = 1, 7 do
        local col = p.tab[k]
        local x, y = tabXY(k)
        local off = upOffset(col)
        for i, c in ipairs(col) do
            put(c, x, y, 2 + i)
            y = y + (c.up and off or DOWN_OFF)
        end
    end
end

local CARD_U = 186 / 256
local ICON = "Interface\\Icons\\"
local GOLD = { 0.86, 0.68, 0.30 }
local BACK = 53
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
local function side(c, up)
    local f = c.frame
    c.shown = up
    art(f.art, up and c.i or BACK)
end
local function paintCard(c, instant)
    if c.shown == c.up then return end
    if instant or not Games.Motion() or c.shown == nil or not (c.frame:IsVisible() and c.frame.flip) then side(c, c.up) return end
    if not c.frame.flip:IsPlaying() then c.frame.flip:Play() end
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
    local ag = f:CreateAnimationGroup()
    local a1 = ag:CreateAnimation("Scale")
    local a2 = ag:CreateAnimation("Scale")
    if a1.SetScaleFrom then
        a1:SetScaleFrom(1, 1) a1:SetScaleTo(0.04, 1)
        a2:SetScaleFrom(0.04, 1) a2:SetScaleTo(1, 1)
    else
        a1:SetScale(0.04, 1) a2:SetScale(25, 1)
    end
    a1:SetDuration(0.09) a1:SetOrder(1)
    a2:SetDuration(0.11) a2:SetOrder(2)
    if a1.SetSmoothing then a1:SetSmoothing("IN") a2:SetSmoothing("OUT") end
    if a1.SetOrigin then a1:SetOrigin("CENTER", 0, 0) a2:SetOrigin("CENTER", 0, 0) end
    a1:SetScript("OnFinished", function() side(c, c.up) end)
    ag:SetScript("OnFinished", function() if c.shown ~= c.up then side(c, c.up) end end)
    f.flip = ag
    side(c, false)
end
local function place(c)
    local f = c.frame
    local dx = c.shakeX or 0
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", tbl, "TOPLEFT", Cards.Snap(fit, c.x + dx), -Cards.Snap(fit, c.y))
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
        local gold = math.random() < 0.65
        local col = gold and GOLD or ink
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

local function top(p) return p[#p] end
local function fitsTab(c, p)
    local t = top(p)
    if not t then return c.r == 13 end
    return t.up and red(t) ~= red(c) and t.r == c.r + 1
end
local function fitsFound(c, p)
    local t = top(p)
    if not t then return c.r == 1 end
    return t.s == c.s and c.r == t.r + 1
end
local function pileOf(c)
    for _, p in ipairs(game.p.all) do
        for i, x in ipairs(p) do if x == c then return p, i end end
    end
end

local onUpdate
local function animate()
    if win and win.loop and win:IsVisible() then win.loop:Start() end
end

local paintHud, checkEnd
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

local function moveCards(p, i, q)
    remember()
    game.p.lastCard, game.p.lastPile = p[i], p
    started()
    local moving = {}
    for k = i, #p do moving[#moving + 1] = p[k] end
    for _ = i, #p do table.remove(p) end
    for _, c in ipairs(moving) do q[#q + 1] = c end
    if p.kind == "tab" and top(p) and not top(p).up then top(p).up = true paintCard(top(p)) end
    game.moves = game.moves + 1
    layout()
    snd(q.kind == "found" and "jewel-match" .. min(6, max(1, floor(top(q).r / 2))) or "arc-paper")
    if q.kind == "found" then
        local c = top(q)
        c.homeAt = { q.n }
        local pl = tbl.pulse[q.n]
        pl.age = 0
        pl:SetAlpha(0.75)
        pl:Show()
        if c.r == 13 then Games.Glint(pl, "gold", 63, true) end
    end
    animate()
    checkEnd()
    save()
    paintHud()
end

local function draw()
    local p = game.p
    if #p.stock == 0 and #p.waste == 0 then return end
    p.lastCard, p.lastPile = nil, nil
    remember()
    started()
    if #p.stock > 0 then
        for _ = 1, game.draw3 and 3 or 1 do
            local c = table.remove(p.stock)
            if not c then break end
            c.up = true
            paintCard(c)
            p.waste[#p.waste + 1] = c
        end
    else
        for i = #p.waste, 1, -1 do
            local c = p.waste[i]
            c.up = false
            paintCard(c)
            p.stock[#p.stock + 1] = c
        end
        for i = #p.waste, 1, -1 do p.waste[i] = nil end
    end
    game.moves = game.moves + 1
    layout()
    snd("arc-deal")
    animate()
    save()
    paintHud()
end

local function smart(c, homeOnly)
    local p, i = pileOf(c)
    if not p then return false end
    if p.kind == "stock" then draw() return true end
    if not c.up then return false end
    if p.kind == "waste" and i ~= #p then return false end
    if i == #p and p.kind ~= "found" then
        for k = 1, 4 do
            local f = game.p.found[k]
            if top(f) and fitsFound(c, f) then moveCards(p, i, f) return true end
        end
        if c.r == 1 then
            -- an Ace goes to the space marked with its suit when that one is free
            if #game.p.found[c.s] == 0 then moveCards(p, i, game.p.found[c.s]) return true end
            for k = 1, 4 do
                if #game.p.found[k] == 0 then moveCards(p, i, game.p.found[k]) return true end
            end
        end
    end
    if homeOnly then return false end
    for k = 1, 7 do
        local q = game.p.tab[k]
        if q ~= p and #q > 0 and fitsTab(c, q) then moveCards(p, i, q) return true end
    end
    if c.r == 13 and not (p.kind == "tab" and i == 1) then
        for k = 1, 7 do
            local q = game.p.tab[k]
            if q ~= p and #q == 0 then moveCards(p, i, q) return true end
        end
    end
    return false
end

local bounce
local function allHome()
    local n = 0
    for k = 1, 4 do n = n + #game.p.found[k] end
    return n == 52
end
local function canFinish()
    local p = game.p
    if #p.stock > 0 or #p.waste > 0 then return false end
    for k = 1, 7 do for _, c in ipairs(p.tab[k]) do if not c.up then return false end end end
    return true
end
function checkEnd()
    if game.won then return end
    if allHome() then
        game.won = true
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
        win.finish:Hide()
        bounce.start()
        Games.Notify("solitaire")
        return
    end
    win.finish:SetShown(canFinish() and not game.auto)
end

local function autoStep()
    local tops = {}
    for _, p in ipairs(game.p.tab) do if top(p) then tops[#tops + 1] = top(p) end end
    table.sort(tops, function(a, b) return a.r < b.r end)
    for _, c in ipairs(tops) do if smart(c, true) then return true end end
    return false
end

bounce = {}
local ghosts, flying = {}, {}
function bounce.start()
    if not Games.Motion() then bounce.pending = nil win.showResult() return end
    flying = {}
    for r = 13, 1, -1 do
        for k = 1, 4 do
            local p = game.p.found[k]
            for _, c in ipairs(p) do if c.r == r then flying[#flying + 1] = c end end
        end
    end
    bounce.t, bounce.next, bounce.n = 0, 0, 0
    bounce.on = true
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
    g:SetVertexColor(1, 1, 1)
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", tbl, "TOPLEFT", Cards.Snap(fit, c.x), -Cards.Snap(fit, c.y))
    g:SetAlpha(0.5)
    g:Show()
end
function bounce.stop()
    bounce.on = false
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
            if c.x and x >= c.x and x <= c.x + CW and y >= c.y and y <= c.y + CH then
                if not bc or c.z > bc.z then bc, bp, bi = c, p, i end
                break
            end
        end
    end
    if bc then return bc, bp, bi end
    for _, p in ipairs(game.p.all) do
        local px, py = pileXY(p)
        if #p == 0 and x >= px and x <= px + CW and y >= py and y <= py + CH then return nil, p end
    end
    return nil
end
local function dropPile(c)
    local mx, my = c.x + CW / 2, c.y + CH / 2
    for k = 1, 4 do
        local fx, fy = foundXY(k)
        if mx >= fx and mx <= fx + CW and my >= fy and my <= fy + CH then return game.p.found[k] end
    end
    local _, ty0 = tabXY(1)
    if my >= ty0 - 12 then
        for k = 1, 7 do
            local x = tabXY(k)
            if mx >= x - GX / 2 and mx <= x + CW + GX / 2 then return game.p.tab[k] end
        end
    end
end
-- may `n` cards led by `lead` be put down on pile q (they came from pile `from`)
local function canDrop(lead, n, q, from)
    if not q or q == from then return false end
    if q.kind == "found" then return n == 1 and fitsFound(lead, q) end
    if q.kind == "tab" then return fitsTab(lead, q) end
    return false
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

local function onDown(button)
    if drag or (button ~= "LeftButton" and button ~= "RightButton") then return end
    local guide = tbl.guided
    tbl.ClearGuide()
    if bounce.on then bounce.stop() return end
    if not game or game.won or game.auto or (win and win.paused) then return end
    local x, y = cursor()
    if not x then return end
    local c, p, i = hit(x, y)
    if button == "RightButton" then
        last.card = nil
        if c then smart(c, true) end
        return
    end
    -- a second click in the same spot: send the card you just clicked home, and nothing else
    if not guide and last.card and GetTime() - last.t <= 0.35 and abs(x - last.x) <= 6 and abs(y - last.y) <= 6 then
        local lc = last.card
        last.card = nil
        local lp = pileOf(lc)
        if lp and lp.kind == "tab" then smart(lc, true) end
        return
    end
    last.card = nil
    if not c then
        if p and p.kind == "stock" then draw() end
        return
    end
    if p.kind == "stock" then draw() return end
    if not c.up then return end
    if p.kind == "waste" and i ~= #p then return end
    if p.kind == "found" and i ~= #p then return end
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
        if smart(c) then
            last.card, last.t, last.x, last.y = c, GetTime(), d.x0, d.y0
        else
            c.shake = 0
            animate()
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
        for _, c in ipairs(CARDS) do
            if c.wait then
                c.wait = c.wait - dt
                busy = true
                if c.wait <= 0 then c.wait = nil if c.r % 3 == 0 then snd("arc-deal") end end
            elseif c.shake then
                c.shake = Games.Motion() and c.shake + dt or 1
                local k = c.shake / 0.22
                c.shakeX = k < 1 and math.sin(k * math.pi * 4) * 4 * (1 - k) or nil
                if k >= 1 then c.shake = nil end
                place(c)
                busy = true
            elseif c.x and not c.flying and (c.x ~= c.tx or c.y ~= c.ty) then
                if c.goX ~= c.tx or c.goY ~= c.ty then
                    c.goX, c.goY, c.fromX, c.fromY, c.tt = c.tx, c.ty, c.x, c.y, 0
                    local dist = math.sqrt((c.tx - c.x) ^ 2 + (c.ty - c.y) ^ 2)
                    c.dur = math.max(0.14, math.min(0.32, dist / 1500))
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
                    busy = true
                end
                place(c)
                if c.x == c.tx and c.y == c.ty then
                    c.goX, c.goY = nil, nil
                    if c.travel then lift(c, false) end
                    c.travel = nil
                    c.frame:SetFrameLevel(tbl:GetFrameLevel() + c.z)
                    if c.shown ~= c.up then paintCard(c) end
                    if c.homeAt then
                        c.homeAt = nil
                        sparkle(c.x + CW / 2, c.y + CH / 2, INK[SUITS[c.s][2]], 12)
                        busy = true
                    end
                end
            elseif c.shown ~= c.up and not c.wait and not c.frame.flip:IsPlaying() then
                paintCard(c)
            end
        end
        if sparkStep(dt) then busy = true end
        if game.auto and not game.won then
            game.autoIn = (game.autoIn or 0) - dt
            if game.autoIn <= 0 then
                game.autoIn = 0.09
                if not autoStep() then game.auto = nil end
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
    hud:Set("won", ("%d of %d"):format(s.won or 0, s.played or 0))
    hud:Set("streak", s.streak or 0, (s.streak or 0) >= 2 and STREAK_INK or C.white)
    if tbl.draw3 ~= game.draw3 then
        tbl.draw3 = game.draw3
        tbl.wasteSlot:SetWidth(CW + (game.draw3 and 2 * FAN or 0))
        for _, mark in ipairs(tbl.fanMarks) do mark:SetShown(game.draw3) end
    end
    local n = #game.p.stock
    if tbl.stockN ~= n then
        tbl.stockN = n
        tbl.count.text:SetText(n)
        tbl.count:SetShown(n > 0)
    end
    tbl.recycle:SetShown(n == 0 and #game.p.waste > 0)
    win.undo:SetEnabled(#game.hist > 0 and not game.won and not game.auto)
    win.redo:SetEnabled(#game.future > 0 and not game.won and not game.auto)
    win.three:SetEnabled(game.moves == 0 or game.won == true)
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
    if bounce.on then bounce.on = false for _, g in ipairs(ghosts) do g.on = nil g:Hide() end end
    game = { p = newPiles(), moves = 0, elapsed = 0, hist = {}, future = {}, seed = seed or floor(math.random() * 2000000000), draw3 = s.draw3 and true or false }
    win.card:Close()
    win.finish:Hide()
    local ok = false
    if from and type(from.state) == "string" then
        ok = decode(from.state)
        if ok then
            game.moves, game.elapsed, game.seed = tonumber(from.moves) or 0, tonumber(from.time) or 0, tonumber(from.seed) or game.seed
            game.draw3, game.started = from.draw3 and true or false, from.started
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
        local k = 0
        for col = 1, 7 do
            for row = 1, col do
                k = k + 1
                local c = order[k]
                c.up = row == col
                game.p.tab[col][row] = c
            end
        end
        for i = 52, k + 1, -1 do
            local c = order[i]
            c.up = false
            game.p.stock[#game.p.stock + 1] = c
        end
    end
    for _, c in ipairs(CARDS) do
        c.flying, c.travel, c.wait, c.shake, c.shakeX, c.homeAt = nil, nil, nil, nil, nil, nil
        c.frame:Show()
        c.frame.glow:Hide()
        lift(c, false)
        if ok or not Games.Motion() then
            side(c, c.up)
        else
            side(c, false)
            c.x, c.y = X0, Y0
        end
    end
    if not ok and Games.Motion() then
        local n = 0
        for row = 1, 7 do
            for col = row, 7 do
                n = n + 1
                game.p.tab[col][row].wait = n * 0.035
            end
        end
    end
    layout(ok or not Games.Motion())
    for _, c in ipairs(CARDS) do place(c) end
    win.three:Sync()
    save()
    paintHud()
    checkEnd()
    animate()
    if not ok then snd("arc-deal") end
    Games.Notify("solitaire")
end

local function undo(forward)
    if not game or game.won or game.auto or win.paused then return end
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
        paintCard(c)
    end
    layout()
    animate()
    save()
    paintHud()
    win.finish:SetShown(canFinish())
    snd("arc-paper")
end

-- a started deal that is thrown away counts as not won, so ask first
local function askDeal()
    if game and game.started and not game.won then
        Kit.Confirm("Deal new cards? This one counts as a loss.", function() deal() end)
    else
        deal()
    end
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
        Games.Notify("solitaire")
    end
    if game.started and not game.won then
        Kit.Confirm("Give up? This deal counts as a loss.", go)
    else
        go()
    end
end

local function priority(p, i, q)
    local score = q.kind == "found" and 45 or 0
    if p.kind == "waste" then return score + 60 end
    local nextCard = p[i - 1]
    if nextCard and not nextCard.up then return score + 120 end
    if not nextCard then
        local waste = top(game.p.waste)
        if waste and waste.r == 13 then return score + 65 end
        for _, t in ipairs(game.p.tab) do
            for k, c in ipairs(t) do
                if c.up and c.r == 13 and k > 1 then return score + 65 end
            end
        end
        return score + 30
    end
    for _, f in ipairs(game.p.found) do
        if fitsFound(nextCard, f) or (q == f and p[i].s == nextCard.s and p[i].r + 1 == nextCard.r) then
            return score + 80
        end
    end
    local waste = top(game.p.waste)
    if waste and red(waste) ~= red(nextCard) and waste.r + 1 == nextCard.r then return score + 55 end
    return score
end

local function hideTable(f)
    if f.ticker then f.ticker:Cancel() f.ticker = nil end
    if drag then drag = nil end
    if game then
        layout(true)
        for _, c in ipairs(CARDS) do
            if not game.won then
                c.flying, c.travel, c.goX, c.goY = nil, nil, nil, nil
                lift(c, false)
                c.frame.glow:Hide()
                c.frame:SetFrameLevel(tbl:GetFrameLevel() + (c.z or 2))
                place(c)
            end
        end
    end
    hideHints()
    if bounce.on then bounce.stop() end
    if f.loop then f.loop:Stop() end
    save()
end

local function build()
    local f = Kit.Window("FojjiCoreSolitaire", "Darkmoon Solitaire", TABLE_W + 24, 628)
    Games.Dress(f, "solitaire")
    f:SetFrameStrata("DIALOG")
    win = f
    sound.frame = f

    local hud = Games.Hud(f, { { "TIME", "time", "LEFT" }, { "MOVES", "moves", "LEFT" }, { "STREAK", "streak", "RIGHT" }, { "GAMES WON", "won", "RIGHT" } })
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
    base:SetColorTexture(0.03, 0.10, 0.06, 1)
    local felt = t:CreateTexture(nil, "BACKGROUND")
    felt:SetAllPoints()
    felt:SetTexture(MEDIA .. "sol-emerald")
    felt:SetTexCoord(0, 1, 0, 1)
    Kit.Edge(t, GOLD, 0.6)
    local inner = CreateFrame("Frame", nil, t)
    inner:SetPoint("TOPLEFT", 3, -3)
    inner:SetPoint("BOTTOMRIGHT", -3, 3)
    Kit.Edge(inner, { 0, 0, 0 }, 0.45)
    tbl = t
    Cards.Inlay(t, TAB_Y - 1, Games.Themes.solitaire.accent)
    t.trail = CreateFrame("Frame", nil, t)
    t.trail:SetAllPoints()
    t.trail:SetFrameLevel(t:GetFrameLevel() + 100)
    local function spot(x, y, label)
        local e = CreateFrame("Frame", nil, t)
        e:SetSize(CW, CH)
        e:SetPoint("TOPLEFT", x, -y)
        local s = e:CreateTexture(nil, "BORDER")
        s:SetAllPoints()
        s:SetTexture(TEX .. "card-slot")
        s:SetTexCoord(0, CARD_U, 0, 1)
        s:SetAlpha(0.72)
        if label == "reset" then
            local g = Kit.Glyph(e, "fc:icon-reset", 22, { 0.95, 0.80, 0.50 })
            g:SetPoint("CENTER")
            g:SetAlpha(0.92)
            t.recycle = g
        elseif label then
            local l = Kit.Text(e, 22, { 0.95, 0.80, 0.50 }, "CENTER")
            l:SetPoint("CENTER")
            l:SetText(label)
            l:SetAlpha(0.32)
        end
        return e
    end
    spot(X0, Y0, "reset")
    t.wasteSlot = spot(wasteXY())
    t.fanMarks = {}
    for i = 1, 2 do
        local notch = t.wasteSlot:CreateTexture(nil, "ARTWORK")
        notch:SetPoint("TOPLEFT", FAN * i, -3)
        notch:SetPoint("BOTTOMLEFT", FAN * i, 3)
        notch:SetWidth(1)
        notch:SetColorTexture(.91, .82, .57, .21)
        t.fanMarks[i] = notch
    end
    t.pulse = {}
    for k = 1, 4 do
        local fx, fy = foundXY(k)
        local e = spot(fx, fy)
        local pl = t:CreateTexture(nil, "ARTWORK")
        pl:SetTexture(TEX .. "card-glow")
        pl:SetBlendMode("ADD")
        pl:SetVertexColor(1, 0.82, 0.36)
        around(pl, e, 2)
        pl:Hide()
        t.pulse[k] = pl
        Cards.Ranks(t, fx, fy + CH + 5, k, Games.Themes.solitaire.accent, e)
    end
    for k = 1, 7 do local x, y = tabXY(k) spot(x, y, "K") end
    fit = Cards.Fit(t, CW)
    for _, c in ipairs(CARDS) do makeCard(c) end

    -- how many cards are left in the deck
    t.count = Games.Chip(t, 33, 18)
    Kit.SetFont(t.count.text, 12)
    t.count:SetPoint("TOP", t, "TOPLEFT", X0 + CW / 2, -(Y0 + CH - 8))
    t.count:SetFrameLevel(t:GetFrameLevel() + 58)
    t.count:SetEdge(GOLD[1], GOLD[2], GOLD[3], 0.7)
    t.count:Hide()

    t.hintLayer = CreateFrame("Frame", nil, t)
    t.hintLayer:SetAllPoints()
    t.hintLayer:SetFrameLevel(t:GetFrameLevel() + 90)
    t.hints = {}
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
                Addon.Tr("Solved in %d moves"):format(game.moves),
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

    f.finish = Kit.Button(t, "Finish", 90, 24, function()
        if game and canFinish() and not f.paused then
            remember()
            game.auto = true
            f.finish:Hide()
            animate()
        end
    end, "primary")
    f.finish:SetPoint("BOTTOMRIGHT", -10, 10)
    f.finish:SetFrameLevel(t:GetFrameLevel() + 240)
    f.finish.tip = "Finish"
    f.finish.tipBody = "The rest plays itself."
    f.finish:Hide()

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
        if game and not (game.won or game.auto or drag or f.paused) then return game.p end
    end, function(p, i, c)
        return (p.kind == "tab" and c.up) or (p.kind == "waste" and i == #p)
    end, canDrop, pileXY, priority)
    f.hint.tipBody = Addon.Tr(f.hint.tipBody) .. " " .. Addon.Tr("A single 1 means draw or recycle the stock.")
    local newDeal = Kit.Button(f, "New deal", 96, 26, askDeal, "primary")
    newDeal:SetPoint("BOTTOMRIGHT", -12, 14)
    Cards.Footer(f, restart, stop, newDeal)
    f.three = Kit.Check(f, "Draw three", function()
        if game and not game.won then return game.draw3 end
        return store().draw3 and true or false
    end, function(on)
        store().draw3 = on and true or nil
        if game and game.moves == 0 then
            game.draw3 = on
            wipe(game.future)
            paintHud()
            save()
        end
    end, "Turn over three cards at a time.")
    f.three:SetPoint("RIGHT", newDeal, "LEFT", -9, 0)

    Games.Loop(f, onUpdate)
    -- Only the clock pauses. Cards already on the move are left to settle, so the pause is given a
    -- stand-in loop and never stops (or is tripped by) the real one.
    Games.Pausable(f, {
        running = function() return game ~= nil and game.started and not game.won and true or false end,
        loop = { On = function() return false end, Start = function() end, Stop = function() end },
        cover = t.cover,
        hideBoard = true,
        theme = "solitaire",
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
        -- the UI scale may have changed since the cards were made: pick the sheet again
        local now = Cards.Fit(t, CW)
        if now ~= fit then
            fit = now
            for _, c in ipairs(CARDS) do
                sizeArt(c.frame.art, c.frame)
                if c.shown ~= nil then art(c.frame.art, c.shown and c.i or BACK) end
            end
            for _, g in ipairs(ghosts) do g:SetSize(fit.w, fit.h) end
        end
        if not game then deal(nil, store().game) end
        if not f.ticker then f.ticker = C_Timer.NewTicker(1, tick) end
        paintHud()
        animate()
    end)
    f:HookScript("OnHide", hideTable)
    Games.Window(f, "solitaire")
    return f
end

function Sol.Toggle()
    if not win then build() win:Show() return end
    win:SetShown(not win:IsShown())
end

local function drawTile(t)
    if t.solArt then return end
    local card = t:CreateTexture(nil, "ARTWORK")
    card:SetTexture(ICON .. "INV_Misc_Ticket_Tarot_Stack_01")
    card:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card:SetSize(28, 28)
    card:SetPoint("CENTER")
    t.solArt = true
end

Games.Register({
    key = "solitaire", name = "Darkmoon Solitaire", category = "classic", order = 20, players = "1",
    desc = "Classic patience on the Faire's felt table.",
    slash = { "solitaire", "sol", "cards" },
    theme = "solitaire", cover = "cover-solitaire",
    draw = drawTile,
    open = function() Sol.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        local s = FojjiCoreDB and FojjiCoreDB.solitaire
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
function Sol._state() return game end
function Sol._win() return win end
function Sol._deal(seed, from) deal(seed, from) end
function Sol._smart(c, homeOnly) return smart(c, homeOnly) end
function Sol._draw() draw() end
function Sol._undo() undo() end
function Sol._cards() return CARDS end
function Sol._fit() return fit end
function Sol._finish() if game and canFinish() then game.auto = true animate() end end
function Sol._step(dt) if win and win.loop and win.loop:On() then win.loop:Tick(dt) end end
Sol._tick = Sol._step
function Sol._down(button) onDown(button or "LeftButton") animate() end
function Sol._up() onUp() end
function Sol._drag() return drag end
function Sol._giveUp() giveUp() end
function Sol._hints() local n = 0 if tbl then for _, h in ipairs(tbl.hints) do if h.on then n = n + 1 end end end return n end
