local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Siegebreaker: knock down the castle wall brick by brick.
local SB = {}
Games.Siegebreaker = SB

local COLS = 12
local BW, BH, GAP = 38, 17, 2
local W, H = COLS * (BW + GAP), 520
local TOPROW = 54
local BALL_R = 6
local PADDLE_Y, PADDLE_H = H - 34, 14
local PADDLE_W = { tiny = 58, normal = 86, wide = 128 }
local SPEED0, SPEEDMAX, SPEEDSLOW = 330, 600, 290
local STEP = 1 / 240
local LIVES = 3
local floor, abs, max, min, sqrt, sin, cos = math.floor, math.abs, math.max, math.min, math.sqrt, math.sin, math.cos
local MEDIA = Games.Media or "Interface\\AddOns\\FojjiCore_Games\\media\\"

-- brick colours by character in a level map
local COLORS = {
    ["1"] = { 0.95, 0.30, 0.25 }, ["2"] = { 1.00, 0.60, 0.20 }, ["3"] = { 1.00, 0.85, 0.25 },
    ["4"] = { 0.40, 0.85, 0.35 }, ["5"] = { 0.30, 0.60, 1.00 }, ["6"] = { 0.70, 0.40, 1.00 },
}
local POWERS = {
    wide = { label = "WIDE", say = "Giant Growth!", icon = 0, col = { 0.35, 0.90, 0.40 }, good = true, w = 10 },
    tiny = { label = "TINY", say = "Shrink Ray!", icon = 1, col = { 0.95, 0.35, 0.35 }, w = 5 },
    multi = { label = "MULTI", say = "Multi-Shot!", icon = 2, col = { 0.35, 0.65, 1.00 }, good = true, w = 9 },
    fire = { label = "FIRE", say = "Fireball!", icon = 3, col = { 1.00, 0.50, 0.15 }, good = true, w = 6, secs = 10 },
    laser = { label = "LASER", say = "Death Ray! Click to fire", icon = 4, col = { 1.00, 0.30, 0.60 }, good = true, w = 6, secs = 12 },
    slow = { label = "SLOW", say = "Frost Nova!", icon = 5, col = { 0.40, 0.90, 1.00 }, good = true, w = 8 },
    fast = { label = "FAST", say = "Bloodlust!", icon = 6, col = { 1.00, 0.45, 0.25 }, w = 5 },
    grab = { label = "GRAB", say = "Net-o-Matic! Click to throw", icon = 7, col = { 1.00, 0.85, 0.25 }, good = true, w = 7, secs = 15 },
    life = { label = "LIFE", say = "Soulstone!", icon = 8, col = { 1.00, 0.45, 0.80 }, good = true, w = 2 },
    wall = { label = "WALL", say = "Ice Barrier!", icon = 9, col = { 0.90, 0.92, 1.00 }, good = true, w = 5 },
}
local LASER_COL, BARRIER_COL, GOLD_SPARK = { 1, 0.4, 0.75 }, { 0.9, 0.95, 1 }, { 1, 0.9, 0.5 }
local COMBO_COL, KEG_SPARK = { 1, 0.8, 0.3 }, { 1, 0.6, 0.2 }
local SOFT = { 0.75, 0.77, 0.81 } -- quiet text that still reads on a dark plate
local BRICK_COL = { G = { 1, 0.85, 0.3 }, S = { 0.75, 0.8, 0.9 }, H = { 0.62, 0.6, 0.58 }, X = { 1, 0.35, 0.15 }, ["?"] = { 0.95, 0.8, 0.45 } }
local GLOW = { fire = { 1, 0.5, 0.15 }, laser = { 1, 0.3, 0.6 }, grab = { 1, 0.85, 0.25 }, none = { 0.4, 0.6, 1 } }
local POWER_ORDER = { "wide", "tiny", "multi", "fire", "laser", "slow", "fast", "grab", "life", "wall" }

-- the castle, one level per map; 12 characters a row
-- 1-6 bricks, H hardened (2 hits), S steel (3 hits), G gold (unbreakable), X powder keg, ? supply crate
local LEVELS = {
    { name = "Sentinel Hill", map = {
        ".5...55...5.",
        "1X1..22..1X1",
        "111..33..111",
        "131..22..131",
        "1112.22.2111",
        "1112?33?2111",
        "1112XXXX2111",
    } },
    { name = "Stormwind Gate", map = {
        "..HH....HH..",
        "..H1....1H..",
        "..H1....1H..",
        "HHH222222HHH",
        "333333333333",
        "44.444444.44",
        "55.5....5.55",
    } },
    { name = "Shadowfang Keep", map = {
        "S.S.S.S.S.S.",
        "161616161616",
        "616161616161",
        "............",
        "252525252525",
        "525252525252",
        "............",
        "3?33333333?3",
    } },
    { name = "Stromgarde Keep", map = {
        "....GSSG....",
        "...S1111S...",
        "..S122221S..",
        ".S12333321S.",
        "S1234XX4321S",
        ".S12333321S.",
        "..S122221S..",
        "...S1111S...",
    } },
    { name = "Dark Iron Powder Store", map = {
        "XX..XX..XX..",
        "11..22..33..",
        "..XX..XX..XX",
        "..44..55..66",
        "XX..XX..XX..",
        "11..22..33..",
        "............",
        "HHHHHHHHHHHH",
    } },
    { name = "Towers of Alterac", map = {
        "S2S......S5S",
        "222......555",
        "2?2......5?5",
        "222......555",
        "222.GGGG.555",
        "222.4444.555",
        "HHH.4XX4.HHH",
        "HHH.4444.HHH",
    } },
    { name = "Scarlet Bastion", map = {
        "GGG.GGGG.GGG",
        "............",
        "6.6.6.6.6.6.",
        ".6.6.6.6.6.6",
        "6.6.6?6.6.6.",
        ".6.6.6.6.6.6",
        "............",
        "SSSS.SS.SSSS",
    } },
    { name = "Hall of Blackhand", map = {
        "111111111111",
        "1HHHHHHHHHH1",
        "1H22222222H1",
        "1H2SSSSSS2H1",
        "1H2S?33?S2H1",
        "1H2SSSSSS2H1",
        "1H22222222H1",
        "1HHHHHHHHHH1",
    } },
    { name = "Blackrock Battlements", map = {
        "S.S.S.S.S.S.",
        "SSSSSSSSSSSS",
        "............",
        "5555555555XX",
        "4444444444XX",
        "XX3333333333",
        "XX2222222222",
        "............",
        "G..G..G..G..",
    } },
    { name = "Nefarian's Gate", map = {
        "......GG....",
        ".....G11G...",
        "....G1221G..",
        "...G123321G.",
        "..G12344321G",
        "..G12X??X21G",
        "..G12344321G",
        "...G123321G.",
        "....GHHHHG..",
    } },
}
SB.LEVELS = LEVELS

-- ---------------------------------------------------------------- helpers
-- Sounds play through the shared switch on the Master channel, like the other games, so they
-- don't go quiet when the Sound Effects slider is down. The old siegeSounds switch still counts.
local sound = Games.Sound("siege")
function SB.SoundsOn() return sound.On() and not (FojjiCoreDB and FojjiCoreDB.siegeSounds == false) end
function SB.SetSounds(on)
    on = on and true or false
    sound.Set(on)
    if FojjiCoreDB then FojjiCoreDB.siegeSounds = on end
end
local win, game, world, loop
local serve -- defined further down; the Multiball power-up calls it to release a held ball
local spareCaps = {}
local function snd(name)
    if SB.SoundsOn() and win and win:IsVisible() then sound.Play(name) end
end
local function commas(n)
    local s = tostring(floor(n + 0.5))
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end
local function me() return FDJ.PlayerName() end
local plain = Games.Key
local function paintName(name) return "|cff" .. Games.ClassHex(Games.Name(name), true) .. (Games.Name(name) or "?") .. "|r" end
local function place(t, x, y)
    t:ClearAllPoints()
    t:SetPoint("CENTER", world, "TOPLEFT", x, -y)
end
-- one cell of the icon sheet (8 across, 2 down)
local function setIcon(tex, i)
    local c, r = i % 8, floor(i / 8)
    tex:SetTexture(MEDIA .. "sb-icons")
    tex:SetTexCoord(c / 8 + 0.004, (c + 1) / 8 - 0.004, r / 2 + 0.016, (r + 1) / 2 - 0.016)
end
local function outline(fs, size)
    Addon.UIKit.Type(fs, size, nil, nil, "OUTLINE")
end

local function store()
    FojjiCoreDB.siege = FojjiCoreDB.siege or {}
    local s = FojjiCoreDB.siege
    s.best = s.best or 0
    s.reached = s.reached or 1
    s.guild = s.guild or {}
    s.stars = s.stars or {}
    return s
end
local function share(force)
    if not Games.CanShare() or not (IsInGuild and IsInGuild()) then return end
    local s = store()
    if (s.best or 0) <= 0 then return end
    if not force and time() - (s.sent or 0) < 3600 then return end
    s.sent = time()
    FDJ.Comm.Send("SB", ("B~%d~%d"):format(s.best, s.bestLevel or 1), "GUILD")
end
C_Timer.After(75, function() if FojjiCoreDB then share() end end)
table.insert(Games.onOpen, function() share() end)
local refreshBoard
FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if kind ~= "SB" or channel ~= "GUILD" or type(payload) ~= "string" then return end
    if plain(who) == plain(me()) then return end
    local score, lvl = payload:match("^B~(%d+)~(%d+)$")
    score, lvl = tonumber(score), tonumber(lvl)
    if not score or score > 50000000 then return end
    local s = store()
    local k = Games.Slot(s.guild, who)
    if not k then return end
    local was = s.guild[k]
    if was and (was.s or 0) >= score then return end
    s.guild[k] = { s = score, lv = lvl, at = time(), full = Games.Fuller(was and was.full, who) }
    if refreshBoard then refreshBoard() end
end)

-- The loop only runs while something on the field is moving. wake() starts it; it puts itself
-- back to sleep (see step) when the game is over, on a menu, or waiting with the mouse elsewhere.
local function menuOpen() return win and win.levels and win.levels:IsShown() or false end
local function wake()
    if not (loop and win and game) then return end
    if win.paused or menuOpen() or not win:IsVisible() or not win.play:IsShown() then return end
    win.idle = 0
    loop:Start()
end

-- ---------------------------------------------------------------- effects pools
local shards, popups, sparks = {}, {}, {}
local function takeFrom(pool, make, cap)
    for _, e in ipairs(pool) do if not e.on then e.on = true return e end end
    if #pool >= cap then return nil end
    local e = make()
    e.on = true
    pool[#pool + 1] = e
    return e
end
local function makeShard()
    local t = world:CreateTexture(nil, "OVERLAY", nil, 3)
    t:SetTexture(MEDIA .. "sb-brick")
    return { t = t }
end
local function makeSpark()
    local t = world:CreateTexture(nil, "OVERLAY", nil, 5)
    t:SetTexture(MEDIA .. "sb-spark")
    t:SetBlendMode("ADD")
    return { t = t }
end
local effectRandom = Games.Rng(314159)
local function shatter(x, y, col, n)
    if not Games.Motion() then return end
    local R = effectRandom
    for _ = 1, n do
        local s = takeFrom(shards, makeShard, 180)
        if not s then return end
        s.x, s.y = x + (R() - 0.5) * BW * 0.8, y + (R() - 0.5) * BH * 0.6
        s.vx, s.vy = (R() - 0.5) * 260, -R() * 220 - 40
        s.rot, s.vr = R() * 6, (R() - 0.5) * 14
        s.age, s.life = 0, 0.55 + R() * 0.4
        local w = 5 + R() * 8
        s.t:SetSize(w, w * 0.6)
        s.t:SetVertexColor(col[1], col[2], col[3], 1)
        s.t:Show()
    end
end
local function spark(x, y, col, n, speed)
    if not Games.Motion() then return end
    local R = effectRandom
    for _ = 1, n do
        local s = takeFrom(sparks, makeSpark, 160)
        if not s then return end
        local a = R() * 6.283
        local v = (speed or 140) * (0.3 + R() * 0.8)
        s.x, s.y, s.vx, s.vy, s.age, s.life = x, y, cos(a) * v, sin(a) * v, 0, 0.3 + R() * 0.35
        local sz = 8 + R() * 8
        s.t:SetSize(sz, sz)
        s.t:SetVertexColor(col[1], col[2], col[3], 1)
        s.t:Show()
    end
end
local function popup(x, y, text, col, big)
    local f
    for _, p in ipairs(popups) do if not p.on then f = p break end end
    if not f then
        f = Kit.Text(win.fx, 13, C.white, "CENTER")
        f:SetDrawLayer("OVERLAY", 7)
        if f.SetShadowOffset then f:SetShadowOffset(1, -1) f:SetShadowColor(0, 0, 0, 1) end
        popups[#popups + 1] = f
    end
    f.on, f.age, f.x, f.y, f.big = true, 0, x, y, big
    local size = big and 20 or 12
    if f.size ~= size then f.size = size outline(f, size) end
    f:SetText(text)
    local c = col or C.quest
    f:SetTextColor(c[1], c[2], c[3])
    place(f, max(60, min(W - 60, x)), y)
    f:SetAlpha(1)
    f:Show()
end

-- ---------------------------------------------------------------- bricks
local function brickXY(c, r) return (c - 1) * (BW + GAP) + GAP / 2 + BW / 2, TOPROW + (r - 1) * (BH + GAP) + BH / 2 end
local spareBricks = {}
local function brickArt(b)
    local a = table.remove(spareBricks)
    if not a then
        a = {}
        a.shadow = world:CreateTexture(nil, "ARTWORK", nil, 0)
        a.shadow:SetSize(BW, BH)
        a.shadow:SetColorTexture(0, 0, 0, 0.45)
        a.tex = world:CreateTexture(nil, "ARTWORK", nil, 1)
        a.tex:SetSize(BW, BH)
        a.crack = world:CreateTexture(nil, "ARTWORK", nil, 3)
        a.crack:SetSize(BW, BH)
        a.flash = world:CreateTexture(nil, "ARTWORK", nil, 4)
        a.flash:SetSize(BW + 2, BH + 2)
        a.flash:SetTexture(MEDIA .. "sb-brick")
        a.flash:SetBlendMode("ADD")
        a.glow = world:CreateTexture(nil, "ARTWORK", nil, 2)
        a.glow:SetTexture(MEDIA .. "sb-glow")
        a.glow:SetBlendMode("ADD")
        a.glow:SetSize(BW * 1.5, BH * 2.4)
        -- kegs and crates breathe by themselves; this costs nothing while they are hidden
        a.pulse = a.glow:CreateAnimationGroup()
        a.pulse:SetLooping("BOUNCE")
        local fade = a.pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.25)
        fade:SetToAlpha(0.8)
        fade:SetDuration(0.55)
        if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
    end
    b.art = a
    a.flashT = nil
    a.tex:Show()
    a.shadow:Show()
    a.tex:SetAlpha(1)
    a.shadow:SetAlpha(1)
    a.flash:SetAlpha(0)
    a.flash:Show()
    place(a.shadow, b.x + 2, b.y + 3) place(a.tex, b.x, b.y) place(a.crack, b.x, b.y) place(a.flash, b.x, b.y) place(a.glow, b.x, b.y)
end
local function freeArt(b)
    local a = b.art
    if not a then return end
    a.flashT = nil
    if a.pulse:IsPlaying() then a.pulse:Stop() end
    a.tex:Hide() a.crack:Hide() a.flash:Hide() a.glow:Hide() a.shadow:Hide()
    spareBricks[#spareBricks + 1] = a
    b.art = nil
end
local function paintBrick(b)
    local a = b.art
    if not a then return end
    local glow = false
    if b.kind == "G" then
        a.tex:SetTexture(MEDIA .. "sb-brick-gold") a.tex:SetVertexColor(1, 1, 1)
    elseif b.kind == "S" then
        a.tex:SetTexture(MEDIA .. "sb-brick-metal") a.tex:SetVertexColor(0.86, 0.90, 0.98)
    elseif b.kind == "H" then
        a.tex:SetTexture(MEDIA .. "sb-brick-hard") a.tex:SetVertexColor(0.80, 0.77, 0.73)
    elseif b.kind == "X" then
        a.tex:SetTexture(MEDIA .. "sb-brick-keg") a.tex:SetVertexColor(1, 1, 1)
        a.glow:SetVertexColor(1, 0.4, 0.1, 1)
        glow = true
    elseif b.kind == "?" then
        a.tex:SetTexture(MEDIA .. "sb-brick-crate") a.tex:SetVertexColor(1, 1, 1)
        a.glow:SetVertexColor(1, 0.85, 0.4, 0.8)
        glow = true
    else
        local c = COLORS[b.kind] or C.white
        a.tex:SetTexture(MEDIA .. "sb-brick") a.tex:SetVertexColor(c[1], c[2], c[3])
    end
    a.glow:SetShown(glow)
    if glow then
        if Games.Motion() and not a.pulse:IsPlaying() then a.pulse:Play() end
    elseif a.pulse:IsPlaying() then
        a.pulse:Stop()
    end
    local hurt = b.maxHp - b.hp
    a.crack:SetShown(hurt > 0)
    if hurt > 0 then a.crack:SetTexture(MEDIA .. (hurt >= 2 and "sb-crack2" or "sb-crack1")) end
end
local function brickCol(b) return BRICK_COL[b.kind] or COLORS[b.kind] or C.white end
local function flashBrick(b)
    local a = b.art
    if not a then return end
    a.flashT = 0
    if not a.inList then
        a.inList = true
        win.flashing[#win.flashing + 1] = a
    end
end

-- ---------------------------------------------------------------- HUD
local paintHud, syncPlate, showBanner
local function paddleW(g) return PADDLE_W[g.size] or PADDLE_W.normal end
local function freeCaps(g)
    for _, c in ipairs(g.caps or {}) do c.f:Hide() spareCaps[#spareCaps + 1] = c.f end
    g.caps = {}
end

-- ---------------------------------------------------------------- level setup
local function attachBall(g)
    g.returns = 0
    g.laserCD, g.queuedShot = 0, nil
    g.balls = { { x = g.px, y = PADDLE_Y - PADDLE_H / 2 - BALL_R - 1, vx = 0, vy = 0, stuck = true, off = 0 } }
end
local function loadLevel(g, lv)
    for _, b in ipairs(g.bricks or {}) do freeArt(b) end
    freeCaps(g)
    g.level = lv
    g.def = LEVELS[lv]
    g.bricks, g.grid, g.gold, g.left = {}, {}, {}, 0
    for r, line in ipairs(g.def.map) do
        g.grid[r] = {}
        for c = 1, COLS do
            local ch = line:sub(c, c)
            if ch ~= "." and ch ~= "" then
                local x, y = brickXY(c, r)
                local hp = ch == "S" and 3 or (ch == "H" and 2 or 1)
                local b = { c = c, r = r, x = x, y = y, kind = ch, hp = hp, maxHp = hp }
                g.bricks[#g.bricks + 1] = b
                g.grid[r][c] = b
                if ch == "G" then g.gold[#g.gold + 1] = b else g.left = g.left + 1 end
                brickArt(b)
                paintBrick(b)
                b.art.tex:SetAlpha(0)
                b.art.shadow:SetAlpha(0)
            end
        end
    end
    g.total = g.left
    g.bolts = {}
    g.size, g.fire, g.laser, g.grab, g.wall = "normal", 0, 0, 0, false
    g.speed = SPEED0
    g.combo = 0
    g.lostHere = 0
    g.introT = 0 -- the wall builds itself row by row
    attachBall(g)
    g.state = "serve"
    showBanner(Addon.Tr("LEVEL %d OF %d"):format(lv, #LEVELS), g.def.name, nil, 2.2)
    paintHud()
    syncPlate()
    wake()
end

local function newRun(startLevel)
    if not win then return end
    if win.paused then win:Resume(true) end
    if win.levels then win.levels:Hide() end
    if win.card then win.card:Close() end
    if game then
        for _, b in ipairs(game.bricks or {}) do freeArt(b) end
        freeCaps(game)
    end
    game = { lives = LIVES, score = 0, shown = -1, px = W / 2, practice = startLevel and startLevel > 1, start = startLevel or 1 }
    win.livesShown = nil
    win.lifeFx.on = false
    win.shake, win.blastAge, win.hurtAge = nil,nil,nil
    world:ClearAllPoints()
    world:SetPoint("TOPLEFT",win.field,"TOPLEFT")
    win.blast:Hide()
    win.hurt:Hide()
    loadLevel(game, startLevel or 1)
    snd("sb-launch")
end
SB.NewRun = newRun

-- ---------------------------------------------------------------- scoring and bricks breaking
local dropPower
local function addScore(g, pts, x, y, col)
    g.score = g.score + pts
    popup(x, y, commas(pts), col)
end
local hitBrick
local function destroy(g, b, why)
    if b.dead then return end
    b.dead = true
    g.grid[b.r][b.c] = nil
    local col = brickCol(b)
    shatter(b.x, b.y, col, b.kind == "S" and 10 or 7)
    spark(b.x, b.y, col, 4, 120)
    freeArt(b)
    g.returns = 0
    g.left = g.left - 1
    g.combo = g.combo + 1
    local base = b.kind == "S" and 200 or (b.kind == "H" and 100 or (b.kind == "X" and 75 or 50))
    local pts = floor(base * (1 + min(g.combo, 20) * 0.1))
    addScore(g, pts, b.x, b.y - 8, col)
    if g.combo == 8 or g.combo == 15 or g.combo == 25 then
        popup(W / 2, H * 0.55, g.combo .. " in a row!", COMBO_COL, true)
        if win and win.hud then Games.Glint(win.hud.blocks.score.value, "fire", 49, true) end
    end
    if b.kind == "?" then dropPower(g, b.x, b.y, nil)
    elseif why ~= "blast" and math.random() < 0.13 then dropPower(g, b.x, b.y, nil) end
    if b.kind == "X" then
        snd("sb-explode")
        if Games.Motion() then win.shake = .21 end
        if Games.Motion() then win.blastX, win.blastY, win.blastAge = b.x, b.y, 0 end
        spark(b.x, b.y, KEG_SPARK, 10, 220)
        for dr = -1, 1 do for dc = -1, 1 do
            local o = g.grid[b.r + dr] and g.grid[b.r + dr][b.c + dc]
            if o and not o.dead then
                if o.kind == "G" then
                    -- gold holds
                    flashBrick(o)
                elseif o.kind == "X" then
                    -- chain reactions go off a moment later
                    o.fuse = 0.12
                else
                    destroy(g, o, "blast")
                end
            end
        end end
    end
end
function hitBrick(g, b, fire)
    if b.dead then return end
    flashBrick(b)
    if b.kind == "G" then
        snd("arc-crack")
        spark(b.x, b.y, GOLD_SPARK, 3, 80)
        return
    end
    g.returns = 0
    b.hp = b.hp - (fire and 3 or 1)
    if b.hp <= 0 then
        destroy(g, b)
        snd("sb-hit" .. min(6, 1 + floor(g.combo / 3)))
    else
        snd(b.kind == "S" and "sb-metal" or "sb-hit1")
        paintBrick(b)
        spark(b.x, b.y, brickCol(b), 3, 90)
    end
end

-- ---------------------------------------------------------------- power-ups
local CAP_W, CAP_H = 58, 20
function dropPower(g, x, y, kind)
    if not kind then
        local total = 0
        for _, k in ipairs(POWER_ORDER) do total = total + POWERS[k].w end
        local roll = math.random() * total
        for _, k in ipairs(POWER_ORDER) do
            roll = roll - POWERS[k].w
            if roll <= 0 then kind = k break end
        end
        kind = kind or "wide"
    end
    local p = POWERS[kind]
    local f = table.remove(spareCaps)
    if not f then
        -- a dark pill with a coloured rim, so the label reads on any backdrop
        f = CreateFrame("Frame", nil, world)
        f:SetSize(CAP_W, CAP_H)
        f:SetFrameLevel(world:GetFrameLevel() + 6)
        f.glow = f:CreateTexture(nil, "BACKGROUND")
        f.glow:SetTexture(MEDIA .. "sb-glow")
        f.glow:SetBlendMode("ADD")
        f.glow:SetPoint("CENTER")
        f.glow:SetSize(CAP_W + 34, CAP_H + 26)
        f.bg = f:CreateTexture(nil, "BORDER")
        f.bg:SetAllPoints()
        f.bg:SetTexture(MEDIA .. "sb-capsule")
        f.bg:SetVertexColor(0.07, 0.07, 0.09, 0.96)
        f.rim = f:CreateTexture(nil, "ARTWORK")
        f.rim:SetAllPoints()
        f.rim:SetTexture(MEDIA .. "sb-cap-rim")
        f.icon = f:CreateTexture(nil, "OVERLAY")
        f.icon:SetSize(13, 13)
        f.icon:SetPoint("LEFT", 7, 0)
        f.label = Kit.Text(f, 11, C.white, "LEFT")
        f.label:SetPoint("LEFT", f.icon, "RIGHT", 3, 0)
    end
    f.rim:SetVertexColor(p.col[1], p.col[2], p.col[3])
    f.glow:SetVertexColor(p.col[1], p.col[2], p.col[3], 0.6)
    setIcon(f.icon, p.icon)
    f.icon:SetVertexColor(p.col[1], p.col[2], p.col[3])
    f.label:SetText(p.label)
    x = max(CAP_W / 2, min(W - CAP_W / 2, x))
    f:ClearAllPoints()
    f:SetPoint("CENTER", world, "TOPLEFT", x, -y)
    f:Show()
    g.caps[#g.caps + 1] = { x = x, y = y, kind = kind, f = f, t = 0 }
end

local SPLIT = { -0.45, 0.45 }
local function respeed(g)
    for _, b in ipairs(g.balls) do
        local sp = sqrt(b.vx * b.vx + b.vy * b.vy)
        if sp > 0 then b.vx, b.vy = b.vx / sp * g.speed, b.vy / sp * g.speed end
    end
end
local function applyPower(g, kind)
    local p = POWERS[kind]
    snd(p.good and "sb-power" or "sb-wall")
    popup(g.px, PADDLE_Y - 30, p.say, p.col, true)
    spark(g.px, PADDLE_Y - 6, p.col, 8, 150)
    if kind == "wide" then g.size = g.size == "tiny" and "normal" or "wide"
    elseif kind == "tiny" then g.size = g.size == "wide" and "normal" or "tiny"
    elseif kind == "multi" then
        if g.state == "serve" or g.grab > 0 then
            for _, b in ipairs(g.balls) do if b.stuck then g.grab = 0 serve() break end end
        end
        local n = #g.balls
        for i = 1, n do
            if #g.balls >= 9 then break end
            local b = g.balls[i]
            if not b.stuck then
                local sp = sqrt(b.vx * b.vx + b.vy * b.vy)
                local a = math.atan2 and math.atan2(b.vy, b.vx) or math.atan(b.vy, b.vx)
                for _, d in ipairs(SPLIT) do
                    if #g.balls >= 9 then break end
                    g.balls[#g.balls + 1] = { x = b.x, y = b.y, vx = cos(a + d) * sp, vy = sin(a + d) * sp }
                end
            end
        end
    elseif kind == "fire" then g.fire = POWERS.fire.secs
    elseif kind == "laser" then g.laser = POWERS.laser.secs
    elseif kind == "slow" then
        g.speed = SPEEDSLOW
        respeed(g)
    elseif kind == "fast" then
        g.speed = min(SPEEDMAX, g.speed + 110)
        respeed(g)
    elseif kind == "grab" then g.grab = POWERS.grab.secs
    elseif kind == "life" then g.lives = g.lives + 1
    elseif kind == "wall" then g.wall = true
    end
    paintHud()
end

-- ---------------------------------------------------------------- serving, lasers
local function shootPair(g)
    g.laserCD, g.queuedShot = 0.28, nil
    local w = paddleW(g)
    g.bolts[#g.bolts + 1] = { x = g.px - w / 2 + 8, y = PADDLE_Y - 10 }
    g.bolts[#g.bolts + 1] = { x = g.px + w / 2 - 8, y = PADDLE_Y - 10 }
    snd("sb-laser")
end
function serve()
    local g = game
    if not g or g.over or (g.state ~= "serve" and g.state ~= "play") then return end
    if win.paused or menuOpen() then return end
    local any = false
    for _, b in ipairs(g.balls) do
        if b.stuck then
            b.stuck = nil
            local off = max(-0.8, min(0.8, (b.off or 0) / (paddleW(g) / 2)))
            local a = b.aim or off * 1.05
            b.aim = nil
            b.vx, b.vy = sin(a) * g.speed, -cos(a) * g.speed
            if abs(b.vx) < 30 then b.vx = (math.random() < 0.5 and -1 or 1) * 60 end
            any = true
        end
    end
    if any then
        g.state = "play"
        win.banner.age = nil
        win.banner:Hide()
        snd("sb-paddle")
        win.paddleBump = 0
        syncPlate()
    elseif g.laser > 0 then
        if g.laserCD <= 0 then shootPair(g)
        elseif g.laserCD <= .10 then g.queuedShot = true end
    end
    wake()
end
SB.Serve = serve

-- ---------------------------------------------------------------- physics
-- circle against an axis-aligned box: returns the push-out normal when they overlap
local function circleBox(x, y, r, cx, cy, hw, hh)
    local nx = max(cx - hw, min(x, cx + hw))
    local ny = max(cy - hh, min(y, cy + hh))
    local dx, dy = x - nx, y - ny
    local d2 = dx * dx + dy * dy
    if d2 >= r * r then return nil end
    if d2 > 0.0001 then
        local d = sqrt(d2)
        return dx / d, dy / d, r - d
    end
    -- centre inside the box: push out along the shallowest side
    local px, py = hw - abs(x - cx), hh - abs(y - cy)
    if px < py then return (x < cx and -1 or 1), 0, px + r end
    return 0, (y < cy and -1 or 1), py + r
end

local function keepAngle(g, b)
    -- never let the ball travel almost flat; it would bounce side to side forever
    local sp = sqrt(b.vx * b.vx + b.vy * b.vy)
    if sp < 1 then return end
    local want = g.speed
    if abs(b.vy) < want * 0.28 then
        b.vy = (b.vy < 0 and -1 or 1) * want * 0.28
        b.vx = (b.vx < 0 and -1 or 1) * sqrt(max(0, want * want - b.vy * b.vy))
    end
    sp = sqrt(b.vx * b.vx + b.vy * b.vy)
    b.vx, b.vy = b.vx / sp * want, b.vy / sp * want
end

local function returnAngle(g, x)
    return max(-1, min(1, (x - g.px) / (paddleW(g) / 2))) * 1.05
end

-- Project the ball centre past each gold row, allowing room for the
-- full brick height and ball radius. Only run when a bonus is earned.
local function openLane(g, b, x, y, wall)
    local slope = (x - b.x) / (y - b.y)
    local margin = BW / 2 + BALL_R + abs(slope) * (BH / 2 + BALL_R)
    for _, brick in ipairs(g.gold) do
        if brick.y + BH / 2 + BALL_R >= y then
            local at = b.x + slope * (brick.y - b.y)
            if abs(at - brick.x) <= margin or wall and abs(at - (2 * wall - brick.x)) <= margin then
                return false
            end
        end
    end
    return true
end

-- Aim the extra ball alone. A bank uses the reflected brick centre and
-- tests both sides of the bounce. If gold blocks every path, keep the old shot.
local function rallyAim(g, b)
    local closest, fallback, best, tx, ty
    local inset = BW / 2 - BALL_R
    for route = 1, 3 do
        local wall = route == 2 and BALL_R or route == 3 and W - BALL_R
        for _, target in ipairs(g.bricks) do
            if not target.dead and target.kind ~= "G" and not target.fuse then
                local x = wall and 2 * wall - target.x or target.x
                local dx, dy = x - b.x, target.y - b.y
                local d = dx * dx + dy * dy
                if route == 1 and (not closest or d < closest) then closest, fallback = d, target end
                if not best or d < best then
                    -- A gap can expose only the edge of a last brick.
                    for offset = 0, (g.left <= 4 and 2 or 0) do
                        local edge = x + (offset == 0 and 0 or offset == 1 and -inset or inset)
                        if openLane(g, b, edge, target.y, wall) then
                            best, tx, ty = d, edge, target.y
                            break
                        end
                    end
                end
            end
        end
        if route == 1 and tx then return tx, ty end
    end
    if tx then return tx, ty end
    if fallback then return fallback.x, fallback.y end
end

-- Earn a split shot for keeping a rally alive without a hit.
-- The main bounce and its preview stay exact. Gold still blocks the extra ball.
local function rally(g, b)
    if g.left == 0 or #g.balls >= 3 then return end
    g.returns = g.returns + 1
    if g.returns < 3 then return end
    local x, y = rallyAim(g, b)
    if not x then return end
    g.returns = 0
    local shot = { x=b.x, y=b.y, vx=x - b.x, vy=y - b.y }
    keepAngle(g, shot)
    g.balls[#g.balls + 1] = shot
    local p = POWERS.multi
    popup(g.px, PADDLE_Y - 36, p.say, p.col, true)
    spark(b.x, b.y, p.col, 8, 118)
    snd("sb-power")
end

local function stepBall(g, b, dt, preview)
    b.x = b.x + b.vx * dt
    b.y = b.y + b.vy * dt
    if b.x < BALL_R then b.x = BALL_R b.vx = abs(b.vx) b.wallHit = true
    elseif b.x > W - BALL_R then b.x = W - BALL_R b.vx = -abs(b.vx) b.wallHit = true end
    if b.y < BALL_R then b.y = BALL_R b.vy = abs(b.vy) b.wallHit = true end
    if preview and b.y >= preview then return end
    if not preview then b.flight = (b.flight or 0) + dt end
    -- paddle
    local pw = paddleW(g)
    if b.vy > 0 and b.y + BALL_R >= PADDLE_Y - PADDLE_H / 2 and b.y - BALL_R <= PADDLE_Y + PADDLE_H / 2 and abs(b.x - g.px) <= pw / 2 + BALL_R then
        b.flight = 0
        local a = returnAngle(g, b.x)
        g.speed = min(SPEEDMAX, g.speed + 4)
        for _, o in ipairs(g.balls) do if o ~= b and not o.stuck then keepAngle(g, o) end end
        b.vx, b.vy = sin(a) * g.speed, -cos(a) * g.speed
        b.y = PADDLE_Y - PADDLE_H / 2 - BALL_R
        g.combo = 0
        win.paddleBump = 0
        if g.grab > 0 then
            b.stuck, b.off, b.vx, b.vy = true, b.x - g.px, 0, 0
        else
            snd("sb-paddle")
            spark(b.x, PADDLE_Y - PADDLE_H / 2, GLOW.none, 2, 70)
            if not preview then rally(g, b) end
        end
        return
    end
    -- bricks near the ball
    local col0 = floor((b.x - BALL_R) / (BW + GAP)) + 1
    local col1 = floor((b.x + BALL_R) / (BW + GAP)) + 1
    local row0 = floor((b.y - BALL_R - TOPROW) / (BH + GAP)) + 1
    local row1 = floor((b.y + BALL_R - TOPROW) / (BH + GAP)) + 1
    -- bounce off the deepest contact only; fireballs burn through everything but gold
    local best, bnx, bny, bpen
    for r = row0, row1 do
        local line = g.grid[r]
        if line then
            for c = col0, col1 do
                local br = line[c]
                if br and not br.dead then
                    local nx, ny, pen = circleBox(b.x, b.y, BALL_R, br.x, br.y, BW / 2, BH / 2)
                    if nx then
                        if not preview and g.fire > 0 and br.kind ~= "G" then
                            b.flight = 0
                            hitBrick(g, br, true)
                        elseif not best or pen > bpen then
                            best, bnx, bny, bpen = br, nx, ny, pen
                        end
                    end
                end
            end
        end
    end
    if preview then return best end
    if best then
        b.x, b.y = b.x + bnx * bpen, b.y + bny * bpen
        local vn = b.vx * bnx + b.vy * bny
        if vn < 0 then
            b.vx, b.vy = b.vx - 2 * vn * bnx, b.vy - 2 * vn * bny
            -- Gold can trap a ball in an exact periodic orbit above the wall.
            -- After four empty seconds glance off at a different angle, still
            -- out of the brick and at normal speed. Never skew an aim probe.
            if best.kind ~= "G" then
                b.flight = 0
            elseif b.flight >= 4 then
                local tx, ty = -bny, bnx
                local tangent = b.vx * tx + b.vy * ty
                local turn = (tangent < 0 and -1 or 1) * g.speed * .34
                if abs(tangent) > g.speed * .65 then turn = -turn end
                b.vx, b.vy = b.vx + tx * turn, b.vy + ty * turn
                b.flight = 0
            end
            hitBrick(g, best, false)
            keepAngle(g, b)
        end
    end
end

-- ---------------------------------------------------------------- end of a ball, a life, a level
local openLevels
local function finish()
    local g = game
    g.over = true
    g.state = "over"
    local s = store()
    local line, isBest
    if g.practice then
        line = "Practice run from level " .. g.start .. ". Score not saved."
    elseif g.score > (s.best or 0) then
        s.best, s.bestLevel = g.score, g.level
        share(true)
        isBest = true
        line = "Your best run so far"
    else
        line = "Your best is " .. commas(s.best or 0)
    end
    s.played = (s.played or 0) + 1
    win.card:Open({
        title = g.won and "Blackrock has fallen!" or "Game over",
        tone = g.won and "win" or "lose",
        big = commas(g.score),
        lines = { g.won and Addon.Tr("All %d levels cleared"):format(#LEVELS) or Addon.Tr("Reached level %d, %s"):format(g.level, g.def.name), line },
        best = isBest,
        buttons = { { Addon.TrAs("Levels", "stage"), function() openLevels() end }, { "Play again", function() newRun(1) end } },
    })
    if not g.won then snd("sb-lose") end
    paintHud()
    syncPlate()
    if isBest then Games.Notify("siege") end
end

local function lostBall()
    local g = game
    g.lives = g.lives - 1
    g.lostHere = (g.lostHere or 0) + 1
    snd("sb-lose")
    if Games.Motion() then win.shake = .17 end
    win.hurtAge = 0
    g.size, g.fire, g.laser, g.grab = "normal", 0, 0, 0
    g.speed = SPEED0
    freeCaps(g)
    g.bolts = {}
    if g.lives <= 0 then
        g.balls = {}
        return finish()
    end
    popup(W / 2, H * 0.55, g.lives == 1 and "Last life!" or Addon.Tr("%d lives left"):format(g.lives), C.bad, true)
    attachBall(g)
    g.state = "serve"
    paintHud()
    syncPlate()
end

local function clearedLevel()
    local g = game
    local s = store()
    local bonus = 1000 * g.level
    g.score = g.score + bonus
    local stars = g.lostHere == 0 and 3 or (g.lostHere == 1 and 2 or 1)
    if not g.practice and stars > (s.stars[g.level] or 0) then s.stars[g.level] = stars end
    showBanner("LEVEL CLEARED", "+" .. commas(bonus) .. " bonus", stars, 2.0)
    snd("sb-clear")
    spark(W / 2, H * 0.5, GOLD_SPARK, 24, 260)
    if not g.practice and g.level >= s.reached then s.reached = min(#LEVELS, g.level + 1) end
    -- anything still in the air is cleared away
    freeCaps(g)
    g.bolts = {}
    if g.level >= #LEVELS then
        g.won = true
        return finish()
    end
    g.state = "between"
    g.between = 2.0
end

-- ---------------------------------------------------------------- power-up chips under the HUD
local CHIPS = {
    { key = "fire", name = "Fire" }, { key = "laser", name = "Lasers" }, { key = "grab", name = "Grab" },
    { key = "wall", name = "Barrier", flag = 8 }, { key = "wide", name = "Wide", flag = 16 }, { key = "tiny", name = "Tiny", flag = 32 },
}
local CHIP_W, CHIP_H, CHIP_GAP = 82, 20, 6
local BAR_W = CHIP_W - 2
local function makeChip(def)
    local p = POWERS[def.key]
    local chip = Games.Chip(win.chipRow, CHIP_W, CHIP_H)
    chip:SetEdge(p.col[1], p.col[2], p.col[3], 0.75)
    chip.icon = chip:CreateTexture(nil, "ARTWORK")
    chip.icon:SetSize(13, 13)
    chip.icon:SetPoint("LEFT", 6, 1)
    setIcon(chip.icon, p.icon)
    chip.icon:SetVertexColor(p.col[1], p.col[2], p.col[3])
    chip.text:ClearAllPoints()
    chip.text:SetPoint("LEFT", chip.icon, "RIGHT", 5, 0)
    chip.text:SetJustifyH("LEFT")
    chip.text:SetText(def.name)
    if p.secs then
        chip.secs = Kit.Text(chip, 11, C.white, "RIGHT")
        chip.secs:SetPoint("RIGHT", -6, 1)
        chip.bar = chip:CreateTexture(nil, "ARTWORK")
        chip.bar:SetColorTexture(p.col[1], p.col[2], p.col[3], 1)
        chip.bar:SetHeight(2)
        chip.bar:SetPoint("BOTTOMLEFT", 1, 1)
    end
    chip:Hide()
    return chip
end
local function paintChips(g)
    local fire, laser, grab = g.fire, g.laser, g.grab
    local mask = (fire > 0 and 1 or 0) + (laser > 0 and 2 or 0) + (grab > 0 and 4 or 0)
        + (g.wall and 8 or 0) + (g.size == "wide" and 16 or 0) + (g.size == "tiny" and 32 or 0)
    if g.over then mask = 0 end
    local chips = win.chips
    if mask ~= win.chipMask then
        win.chipMask = mask
        local n, bit = 0, 1
        for i = 1, #CHIPS do
            local on = mask % (bit * 2) >= bit
            bit = bit * 2
            if on then n = n + 1 end
        end
        local x = -(n * CHIP_W + (n - 1) * CHIP_GAP) / 2
        bit = 1
        for i, def in ipairs(CHIPS) do
            local on = mask % (bit * 2) >= bit
            bit = bit * 2
            local chip = chips[i]
            if on then
                if not chip then
                    chip = makeChip(def)
                    chips[i] = chip
                end
                chip:ClearAllPoints()
                chip:SetPoint("LEFT", win.chipRow, "CENTER", x, 0)
                x = x + CHIP_W + CHIP_GAP
                if not chip:IsShown() then
                    chip.shownSecs, chip.barW = nil, nil
                    chip:Show()
                    Games.Pop(chip, 1.12, 0.2)
                end
            elseif chip then
                chip:Hide()
            end
        end
        win.chipHint:SetShown(mask == 0)
    end
    for i = 1, 3 do
        local chip = chips[i]
        local v = i == 1 and fire or (i == 2 and laser or grab)
        if chip and v > 0 then
            local secs = math.ceil(v)
            if chip.shownSecs ~= secs then
                chip.shownSecs = secs
                chip.secs:SetText(secs .. "s")
                -- the last three seconds read as a warning
                if secs <= 3 then chip.secs:SetTextColor(1, 0.55, 0.5) else chip.secs:SetTextColor(1, 1, 1) end
            end
            local w = max(1, floor(BAR_W * min(1, v / POWERS[CHIPS[i].key].secs) + 0.5))
            if chip.barW ~= w then
                chip.barW = w
                chip.bar:SetWidth(w)
            end
        end
    end
end

-- ---------------------------------------------------------------- frame loop
local function cursorX()
    local scale = win.field:GetEffectiveScale()
    local cx = GetCursorPosition()
    local left = win.field:GetLeft()
    if not (left and cx and scale and scale > 0) then return nil end
    return cx / scale - left
end

local GHOSTS, HIST = 3, 8
local function ballArt(i)
    local art = win.ballArt[i]
    if art then return art end
    art = {}
    art.glow = world:CreateTexture(nil, "OVERLAY", nil, 1)
    art.glow:SetTexture(MEDIA .. "sb-glow")
    art.glow:SetBlendMode("ADD")
    art.tex = world:CreateTexture(nil, "OVERLAY", nil, 4)
    art.tex:SetTexture(MEDIA .. "sb-ball")
    art.tex:SetSize(BALL_R * 2 + 4, BALL_R * 2 + 4)
    art.ghost = {}
    for k = 1, GHOSTS do
        local t = world:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexture(MEDIA .. "sb-ball")
        local s = (BALL_R * 2 + 4) * (1 - k * 0.14)
        t:SetSize(s, s)
        art.ghost[k] = t
    end
    art.hx, art.hy, art.head, art.count = {}, {}, 0, 0
    win.ballArt[i] = art
    return art
end

local function bankGuide(g, at, aim)
    local guide = win.bankGuide
    if at and not aim and (g.left > 5 or g.grab > 0 or #g.balls > 1 or abs(at - g.px) > paddleW(g) / 2 + BALL_R) then at = nil end
    if not at and not guide.at then return end
    if at and guide.at and abs(at - guide.at) < .1 and guide.px == g.px and guide.size == g.size and guide.left == g.left and guide.aim == aim and guide.speed == g.speed and guide.grid == g.grid then return end
    guide.at, guide.px, guide.size, guide.left = at, g.px, g.size, g.left
    guide.aim, guide.grid, guide.speed = aim, g.grid, g.speed
    local hit
    local used = 0
    if at then
        local angle = aim or returnAngle(g, at)
        local b, dist = guide.probe, 0
        local speed = aim and g.speed or min(SPEEDMAX, g.speed+4)
        b.x, b.y = at, PADDLE_Y - PADDLE_H / 2 - BALL_R - (aim and 1 or 0)
        b.vx, b.vy = sin(angle)*speed, -cos(angle)*speed
        local clear = TOPROW + #g.def.map * (BH + GAP) + BALL_R
        for i = 1, 800 do
            hit = stepBall(g,b,STEP,clear)
            if hit or b.y < TOPROW - BALL_R then break end
            dist = dist + speed*STEP
            if dist >= 20 and used < 45 then
                dist = dist-20
                used = used + 1
                local t = guide[used]
                place(t, b.x, b.y)
                if used > guide.count then t:Show() end
            end
        end
    end
    for i = used + 1, guide.count do guide[i]:Hide() end
    guide.count = used
    if guide.hit ~= hit then
        guide.hit = hit
        guide.ring:SetShown(hit ~= nil)
        for i = 1, 4 do guide.edges[i]:SetShown(hit ~= nil) end
        if hit then
            place(guide.ring,hit.x,hit.y)
            Games.Pop(guide.ring,1.08,.14)
        end
    end
end

-- moves everything drawn on the field; returns true while something is still animating
-- Show only the next return, after the ball is completely clear of
-- the last brick row. Fold the side-wall reflection into its landing x.
local function returnMark(g)
    local t, at, soon = win.returnMark, nil, .44
    if g.state == "play" then
        local clear = TOPROW + #g.def.map * (BH + GAP) + BALL_R
        for _, b in ipairs(g.balls) do
            if not b.stuck and b.vy > 0 and b.y > clear then
                local eta = (PADDLE_Y - PADDLE_H/2 - BALL_R - b.y) / b.vy
                if eta >= 0 and eta < soon then
                    local w = W - 2*BALL_R
                    local rx = (b.x + eta*b.vx - BALL_R) % (2*w)
                    at, soon = BALL_R + min(rx, 2*w-rx), eta
                end
            end
        end
    end
    local b = g.balls[1]
    if b and b.stuck and b.aim and #g.balls == 1 and (g.state == "serve" or g.state == "play") then
        bankGuide(g,b.x,b.aim)
    else
        bankGuide(g, at)
    end
    if at then
        local covered = abs(at-g.px) <= paddleW(g)/2 + BALL_R
        if t.covered ~= covered then
            t.covered = covered
            if covered then t:SetVertexColor(.46,1,.82) else t:SetVertexColor(1,.63,.2) end
        end
        place(t, at, PADDLE_Y+19)
        t:SetAlpha(min(.95, (.44-soon)*12))
        t:Show()
    elseif t:IsShown() then t:Hide() end
    if g.left ~= win.bricksLeft or g.total ~= win.bricksTotal or g.combo ~= win.chain then
        win.bricksLeft, win.bricksTotal, win.chain = g.left, g.total, g.combo
        win.chipHint:SetText((g.left==1 and Addon.Tr("1 brick left") or Addon.Tr("%d bricks left"):format(g.left)) ..
            (g.combo > 1 and Addon.Tr("    ·    Chain %d    ·    x%.1f"):format(g.combo,1+min(g.combo,20)*.1) or ""))
        win.progress:SetWidth(max(1,W * (1-g.left/max(1,g.total))))
        win.progress:SetShown(g.left<g.total)
    end
end

local function animate(g, dt)
    returnMark(g)
    local busy = false
    for _, s in ipairs(shards) do
        if s.on then
            busy = true
            s.age = s.age + dt
            s.vy = s.vy + 700 * dt
            s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
            s.rot = s.rot + s.vr * dt
            if s.t.SetRotation then s.t:SetRotation(s.rot) end
            place(s.t, s.x, s.y)
            s.t:SetAlpha(max(0, 1 - s.age / s.life))
            if s.age >= s.life then s.on = nil s.t:Hide() end
        end
    end
    for _, s in ipairs(sparks) do
        if s.on then
            busy = true
            s.age = s.age + dt
            s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
            place(s.t, s.x, s.y)
            s.t:SetAlpha(max(0, 1 - s.age / s.life))
            if s.age >= s.life then s.on = nil s.t:Hide() end
        end
    end
    for _, f in ipairs(popups) do
        if f.on then
            busy = true
            f.age = f.age + dt
            local life = f.big and 1.4 or 0.75
            place(f, max(60, min(W - 60, f.x)), Games.Motion() and f.y - f.age * (f.big and 12 or 30) or f.y)
            f:SetAlpha(max(0, 1 - max(0, f.age - life * 0.5) / (life * 0.5)))
            if f.age >= life then f.on = nil f:Hide() end
        end
    end
    -- bricks that were just hit flash white for a moment
    local fl = win.flashing
    for i = #fl, 1, -1 do
        local a = fl[i]
        if a.flashT then
            busy = true
            a.flashT = a.flashT + dt
            if a.flashT > 0.16 then
                a.flashT = nil
                a.flash:SetAlpha(0)
            else
                a.flash:SetAlpha(0.9 * (1 - a.flashT / 0.16))
            end
        end
        if not a.flashT then
            a.inList = false
            table.remove(fl, i)
        end
    end
    -- a new wall builds itself row by row
    if g.introT then
        busy = true
        g.introT = g.introT + dt
        local t, done = (Games.Motion() and g.state == "serve") and g.introT or 10, true
        for _, b in ipairs(g.bricks) do
            local a = b.art
            if a then
                local k = (t - (b.r - 1) * 0.035 - (b.c - 1) * 0.008) / 0.16
                if k < 1 then done = false end
                k = k < 0 and 0 or (k > 1 and 1 or k)
                a.tex:SetAlpha(k)
                a.shadow:SetAlpha(k)
            end
        end
        if done then g.introT = nil end
    end
    -- balls, their glow and the ghosts trailing behind
    local fire = g.fire > 0
    for i, b in ipairs(g.balls) do
        local art = ballArt(i)
        if art.owner ~= b then art.owner = b art.count = 0 art.fire = nil art.tex:Show() art.glow:Show() end
        if art.fire ~= fire then
            art.fire = fire
            art.tex:SetVertexColor(1, fire and 0.72 or 1, fire and 0.4 or 1)
            art.glow:SetVertexColor(fire and 1 or 0.6, fire and 0.45 or 0.75, fire and 0.1 or 1, fire and 0.95 or 0.5)
            art.glow:SetSize(fire and 46 or 34, fire and 46 or 34)
            for k = 1, GHOSTS do
                local t = art.ghost[k]
                t:SetBlendMode(fire and "ADD" or "BLEND")
                t:SetVertexColor(1, fire and 0.5 or 1, fire and 0.15 or 1, (fire and 0.6 or 0.42) * (1 - (k - 1) / GHOSTS))
            end
        end
        place(art.tex, b.x, b.y)
        place(art.glow, b.x, b.y)
        art.head = art.head % HIST + 1
        art.hx[art.head], art.hy[art.head] = b.x, b.y
        if art.count < HIST then art.count = art.count + 1 end
        for k = 1, GHOSTS do
            local t = art.ghost[k]
            local back = k * 2
            if back < art.count and not b.stuck and Games.Motion() then
                local j = (art.head - back - 1) % HIST + 1
                place(t, art.hx[j], art.hy[j])
                if not t.on then t.on = true t:Show() end
            elseif t.on then
                t.on = false
                t:Hide()
            end
        end
    end
    for i = #g.balls + 1, #win.ballArt do
        local art = win.ballArt[i]
        if art.owner then
            art.owner = nil
            art.tex:Hide() art.glow:Hide()
            for _, t in ipairs(art.ghost) do t.on = false t:Hide() end
        end
    end
    -- paddle: eases to its new width, and squashes for a moment when the ball lands on it
    local pw = paddleW(g)
    local wNow = win.paddleW or pw
    if Games.Motion() and abs(wNow - pw) > 0.3 then
        wNow = wNow + (pw - wNow) * min(1, dt * 12)
        busy = true
    else
        wNow = pw
    end
    win.paddleW = wNow
    local squash = 0
    if win.paddleBump and not Games.Motion() then win.paddleBump = nil end
    if win.paddleBump then
        busy = true
        win.paddleBump = win.paddleBump + dt
        squash = max(0, 1 - win.paddleBump / 0.14)
        if win.paddleBump > 0.14 then win.paddleBump = nil end
    end
    local drawW, drawH = wNow * (1 + 0.10 * squash), (PADDLE_H + 4) * (1 - 0.30 * squash)
    if abs(drawW - (win.paddleSized or 0)) > 0.2 or squash > 0 or win.squashed then
        win.paddleSized = drawW
        win.squashed = squash > 0
        win.paddle:SetSize(drawW, drawH)
        win.paddleShade:SetSize(drawW - 6, 6)
        win.paddleGlow:SetSize(drawW + 44, 44)
    end
    local py = PADDLE_Y + 3 * squash
    place(win.paddle, g.px, py)
    place(win.paddleShade, g.px + 2, PADDLE_Y + PADDLE_H / 2 + 4)
    place(win.paddleGlow, g.px, py)
    local now = GetTime()
    local glowCol = fire and GLOW.fire or (g.laser > 0 and GLOW.laser or (g.grab > 0 and GLOW.grab or GLOW.none))
    local ready = g.returns == 2 and #g.balls < 3 and g.grab <= 0
    if ready then glowCol = POWERS.multi.col end
    win.paddleGlow:SetVertexColor(glowCol[1], glowCol[2], glowCol[3], ready and .94 or .35 + .15 * sin(now * 5))
    local guns = g.laser > 0
    if guns ~= win.gunsOn then win.gunsOn = guns for _, gun in ipairs(win.guns) do gun:SetShown(guns) end end
    if guns then
        local alpha = g.queuedShot and .75 or (g.laserCD > 0 and .38 or 1)
        for i, gun in ipairs(win.guns) do
            if alpha ~= win.gunAlpha then gun:SetAlpha(alpha) end
            place(gun, g.px + (i == 1 and -1 or 1) * (wNow / 2 - 8), PADDLE_Y - 10)
        end
        win.gunAlpha = alpha
    end
    -- the barrier
    local wall = g.wall and true or false
    if wall ~= win.wallOn then
        win.wallOn = wall
        win.barrier:SetShown(wall)
        if wall and Games.Motion() then win.barrier.pulse:Play() else win.barrier.pulse:Stop() end
    end
    -- capsules
    for _, c in ipairs(g.caps) do
        c.f:ClearAllPoints()
        c.f:SetPoint("CENTER", world, "TOPLEFT", c.x, -c.y)
        c.f.glow:SetAlpha(0.45 + 0.3 * sin(now * 8 + c.x))
    end
    -- lasers
    for i, bolt in ipairs(g.bolts) do
        local t = win.boltArt[i]
        if not t then
            t = world:CreateTexture(nil, "OVERLAY", nil, 4)
            t:SetColorTexture(1, 0.75, 0.9, 1)
            t:SetSize(3, 14)
            t.glow = world:CreateTexture(nil, "OVERLAY", nil, 3)
            t.glow:SetTexture(MEDIA .. "sb-glow")
            t.glow:SetBlendMode("ADD")
            t.glow:SetVertexColor(1, 0.3, 0.65, 0.9)
            t.glow:SetSize(16, 34)
            win.boltArt[i] = t
        end
        if not t.on then t.on = true t:Show() t.glow:Show() end
        place(t, bolt.x, bolt.y)
        place(t.glow, bolt.x, bolt.y + 3)
    end
    for i = #g.bolts + 1, #win.boltArt do
        local t = win.boltArt[i]
        if t.on then t.on = false t:Hide() t.glow:Hide() end
    end
    -- explosion ring
    if win.blastAge then
        busy = true
        win.blastAge = win.blastAge + dt
        local k = min(1, win.blastAge / 0.35)
        win.blast:SetSize(40 + 170 * k, 40 + 170 * k)
        place(win.blast, win.blastX, win.blastY)
        win.blast:SetAlpha(1 - k)
        win.blast:SetShown(k < 1)
        if k >= 1 then win.blastAge = nil end
    end
    if win.shake then
        busy = true
        win.shake = win.shake - dt
        local m = win.shake > 0 and 4 * win.shake / 0.35 or 0
        world:ClearAllPoints()
        world:SetPoint("TOPLEFT", win.field, "TOPLEFT", (math.random() * 2 - 1) * m, (math.random() * 2 - 1) * m)
        if win.shake <= 0 then win.shake = nil world:ClearAllPoints() world:SetPoint("TOPLEFT", win.field, "TOPLEFT") end
    end
    -- a red wash when a ball is lost
    if win.hurtAge then
        busy = true
        win.hurtAge = win.hurtAge + dt
        local k = win.hurtAge / 0.5
        if k >= 1 then
            win.hurtAge = nil
            win.hurt:Hide()
        else
            win.hurt:SetAlpha(0.32 * (1 - k))
            win.hurt:Show()
        end
    end
    -- the life that was just lost fades off the HUD
    local lf = win.lifeFx
    if lf.on then
        busy = true
        lf.age = lf.age + dt
        local icon = win.lives[lf.i]
        local k = lf.age / 0.45
        if k >= 1 or not icon then
            lf.on = false
            if icon then icon:Hide() icon:SetSize(24, 8) icon:SetAlpha(1) end
        else
            icon:SetSize(24 * (1 + 0.9 * k), 8 * (1 + 0.9 * k))
            icon:SetAlpha(1 - k)
        end
    end
    -- the banner slides in, waits and fades
    local bn = win.banner
    if bn.age then
        busy = true
        bn.age = bn.age + dt
        local t, hold = bn.age, bn.hold
        if t >= hold + 0.4 then
            bn.age = nil
            bn:Hide()
        else
            local a = t < 0.22 and t / 0.22 or (t < hold and 1 or 1 - (t - hold) / 0.4)
            bn:SetAlpha(a)
            local slide = Games.Motion() and t < 0.22 and (1 - t / 0.22) * 14 or 0
            if slide ~= bn.slide then
                bn.slide = slide
                bn:ClearAllPoints()
                bn:SetPoint("LEFT", win.field, "LEFT", 0, 0)
                bn:SetPoint("RIGHT", win.field, "RIGHT", 0, 0)
                bn:SetPoint("TOP", win.field, "TOP", 0, -(H * 0.50) + slide)
            end
        end
    end
    if g.shown ~= g.score then
        busy = true
        local d = g.score - g.shown
        g.shown = abs(d) < 5 and g.score or g.shown + d * min(1, dt * 10)
        win.hud:Set("score", commas(g.shown))
    end
    paintChips(g)
    return busy
end

local function follow(g, x)
    local pw = paddleW(g)
    if x and not g.over then g.px = max(pw / 2, min(W - pw / 2, x)) end
    if g.state == "serve" or g.state == "play" then
        for _, b in ipairs(g.balls) do
            if b.stuck then
                b.x = max(BALL_R, min(W - BALL_R, g.px + (b.off or 0)))
                b.y = PADDLE_Y - PADDLE_H / 2 - BALL_R - 1
            end
        end
    end
    return pw
end

local function step(dt)
    local g = game
    if not g then
        loop:Stop()
        return
    end
    -- the paddle follows the mouse
    local x = cursorX()
    if SB._autopilot then
        local low
        for _, b in ipairs(g.balls) do if not low or b.y > low.y then low = b end end
        x = low and (low.x + (SB._autoOff or 0)) or x
    end
    local pw = follow(g, x)
    if g.state == "play" or g.state == "serve" then
        g.fire = max(0, g.fire - dt)
        g.laser = max(0, g.laser - dt)
        g.grab = max(0, g.grab - dt)
        if g.grab <= 0 then
            -- a ball still held when grab runs out is served for you
            for _, b in ipairs(g.balls) do if b.stuck and g.state == "play" then serve() break end end
        end
        g.laserCD = max(0, g.laserCD - dt)
        if g.laser <= 0 then g.queuedShot = nil
        elseif g.queuedShot and g.laserCD <= 0 then shootPair(g) end
        local steps = max(1, floor(dt / STEP + 0.5))
        local sdt = dt / steps
        for _ = 1, steps do
            for i = #g.balls, 1, -1 do
                local b = g.balls[i]
                if not b.stuck then
                    stepBall(g, b, sdt)
                    if g.wall and b.y > H - 10 and b.vy > 0 then
                        g.wall = false
                        b.y = H - 10
                        b.vy = -abs(b.vy)
                        snd("sb-metal")
                        spark(b.x, H - 6, BARRIER_COL, 10, 160)
                    elseif b.y > H + 10 then
                        table.remove(g.balls, i)
                    end
                end
            end
        end
        if #g.balls == 0 then
            lostBall()
        else
            -- powder kegs set off by a blast
            for _, b in ipairs(g.bricks) do
                if b.fuse and not b.dead then
                    b.fuse = b.fuse - dt
                    if b.fuse <= 0 then b.fuse = nil destroy(g, b, "blast") end
                end
            end
            -- capsules fall; catch them with the paddle
            for i = #g.caps, 1, -1 do
                local c = g.caps[i]
                c.y = c.y + 120 * dt
                if c.y > PADDLE_Y - PADDLE_H and c.y < PADDLE_Y + PADDLE_H and abs(c.x - g.px) < pw / 2 + CAP_W / 2 - 4 then
                    table.remove(g.caps, i)
                    c.f:Hide()
                    spareCaps[#spareCaps + 1] = c.f
                    applyPower(g, c.kind)
                elseif c.y > H + 20 then
                    table.remove(g.caps, i)
                    c.f:Hide()
                    spareCaps[#spareCaps + 1] = c.f
                end
            end
            -- laser bolts
            for i = #g.bolts, 1, -1 do
                local bolt = g.bolts[i]
                -- small steps so a bolt never skips a row at low frame rates
                local n = max(1, math.ceil(620 * dt / (BH + GAP)))
                local gone = false
                for _ = 1, n do
                    bolt.y = bolt.y - 620 * dt / n
                    local r = floor((bolt.y - TOPROW) / (BH + GAP)) + 1
                    local c = floor(bolt.x / (BW + GAP)) + 1
                    local br = g.grid[r] and g.grid[r][c]
                    if br and not br.dead and abs(bolt.y - br.y) < BH / 2 + 2 then
                        hitBrick(g, br, false)
                        spark(bolt.x, bolt.y, LASER_COL, 3, 90)
                        gone = true
                        break
                    elseif bolt.y < 0 then
                        gone = true
                        break
                    end
                end
                if gone then table.remove(g.bolts, i) end
            end
            if g.left <= 0 then clearedLevel() end
        end
    elseif g.state == "between" then
        g.between = g.between - dt
        if g.between <= 0 then loadLevel(g, g.level + 1) end
    end
    local busy = animate(g, dt)
    -- nothing moving and nobody steering: go back to sleep until the mouse comes back
    local st = g.state
    if st == "play" or st == "between" or busy or (st == "serve" and (SB._autopilot or win.field:IsMouseOver())) then
        win.idle = 0
    else
        win.idle = (win.idle or 0) + dt
        if win.idle >= 0.3 then loop:Stop() end
    end
end

-- ---------------------------------------------------------------- HUD
function paintHud()
    local g = game
    if not (g and win) then return end
    local n, was = g.lives, win.livesShown
    local icons = win.lives
    for i, l in ipairs(icons) do
        l:SetSize(24, 8)
        l:SetAlpha(1)
        l:SetVertexColor(1, 1, 1)
        l:SetShown(i <= n)
    end
    local lf = win.lifeFx
    lf.on = false
    if was and n < was then
        if icons[was] then
            icons[was]:Show()
            icons[was]:SetVertexColor(1, 0.45, 0.4)
            lf.on, lf.i, lf.age = true, was, 0
        else
            Games.Pop(win.livesMore)
        end
    elseif was and n > was then
        if icons[n] then Games.Pop(icons[n], 1.5, 0.3) else Games.Pop(win.livesMore, 1.4, 0.3) end
    end
    win.livesShown = n
    local more = n > #icons and ("+" .. (n - #icons)) or ""
    if win.moreShown ~= more then
        win.moreShown = more
        win.livesMore:SetText(more)
    end
    local lv = (g.level or 1) + (g.practice and 100 or 0)
    if win.levelShown ~= lv then
        win.levelShown = lv
        win.hud.blocks.level.label:SetText(Addon.Tr("LEVEL %d OF %d"):format(g.level or 1, #LEVELS) .. (g.practice and ("  ·  " .. Addon.Tr("PRACTICE")) or ""))
        win.hud:Set("level", g.def and g.def.name or "")
    end
    local s = store()
    local best = s.best or 0
    if win.bestShown ~= best then
        win.bestShown = best
        win.bestText:SetText(best > 0 and Addon.Tr("Your best: %s  ·  reached level %d"):format(commas(best), s.bestLevel or 1) or "No best score yet")
    end
    paintChips(g)
end

-- looping glows stop with the window; set them going again when it comes back
local function revive()
    if not Games.Motion() then return end
    local g = game
    if not (g and win) then return end
    for _, b in ipairs(g.bricks) do
        local a = b.art
        if a and (b.kind == "X" or b.kind == "?") and not a.pulse:IsPlaying() then a.pulse:Play() end
    end
    if win.plateOn and not win.plate.pulse:IsPlaying() then win.plate.pulse:Play() end
    if win.wallOn and not win.barrier.pulse:IsPlaying() then win.barrier.pulse:Play() end
end

-- "Click to launch" sits above the paddle whenever a ball is waiting to be served
function syncPlate()
    local g = game
    local on = g and g.state == "serve" and not g.over or false
    if win.plateOn == on then return end
    win.plateOn = on
    win.plate:SetShown(on)
    if on and Games.Motion() then win.plate.pulse:Play() else win.plate.pulse:Stop() end
end

-- the band across the field: a level's name on the way in, the stars on the way out
function showBanner(top, name, stars, hold)
    local bn = win.banner
    bn.top:SetText(top)
    bn.name:SetText(name)
    for i = 1, #LEVELS do
        local brick = bn.route[i]
        brick:SetShown(not stars)
        if i == game.level then brick:SetVertexColor(1,.78,.23,1)
        elseif i < game.level and i >= game.start then brick:SetVertexColor(.97,.42,.12,.88)
        else brick:SetVertexColor(.57,.49,.43,.45) end
    end
    for i = 1, 3 do
        local s = bn.stars[i]
        s:SetShown(stars ~= nil)
        if stars then
            if i <= stars then s:SetVertexColor(Games.Gold[1], Games.Gold[2], Games.Gold[3], 1) else s:SetVertexColor(0.32, 0.33, 0.36, 1) end
        end
    end
    bn:SetHeight(stars and 96 or 80)
    bn.age, bn.hold, bn.slide = 0, hold or 2, nil
    bn:SetAlpha(0)
    bn:Show()
end

-- ---------------------------------------------------------------- leaderboard
local ROW = 24
local lb
local function boardRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(ROW)
    r.stripe = r:CreateTexture(nil, "BACKGROUND")
    r.stripe:SetAllPoints()
    r.n = Kit.Text(r, "small", SOFT, "RIGHT") r.n:SetPoint("LEFT", 6, 0) r.n:SetWidth(22)
    r.name = Kit.Text(r, "small", C.text, "LEFT") r.name:SetPoint("LEFT", 40, 0) r.name:SetWidth(200)
    r.lv = Kit.Text(r, "small", SOFT, "RIGHT") r.lv:SetPoint("RIGHT", -140, 0) r.lv:SetWidth(70)
    r.s = Kit.Text(r, "small", C.text, "RIGHT") r.s:SetPoint("RIGHT", -12, 0) r.s:SetWidth(120)
    return r
end
function refreshBoard()
    local p = lb
    if not (p and p:IsVisible()) then return end
    local s = store()
    p.big:SetText(commas(s.best or 0))
    p.mine:SetText(Addon.Tr("Best reached level %d  ·  %d games played"):format(s.bestLevel or 1, s.played or 0))
    local guildName = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    local roster = guildName and Games.Roster() or { full = {}, firsts = {} }
    local myName = plain(me()) or "?"
    local list = { { name = Games.Name(me()) or "?", s = s.best or 0, lv = s.bestLevel, me = true } }
    for k, e in pairs(s.guild) do
        if Games.InRoster(roster, k) and k ~= myName then list[#list + 1] = { name = e.full or k, s = e.s, lv = e.lv } end
    end
    table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.name < b.name end)
    for i, e in ipairs(list) do
        local r = p.rows[i]
        if not r then
            r = boardRow(p.list.content)
            r:SetPoint("LEFT") r:SetPoint("RIGHT", p.list, "RIGHT") r:SetPoint("TOP", 0, -(i - 1) * ROW)
            p.rows[i] = r
        end
        r.stripe:SetColorTexture(e.me and C.accent[1] or 1, e.me and C.accent[2] or 1, e.me and C.accent[3] or 1, e.me and 0.16 or (i % 2 == 0 and 0.035 or 0))
        r.n:SetText(tostring(i))
        r.name:SetText(paintName(e.name) .. (e.me and "  (you)" or ""))
        r.lv:SetText(e.lv and ("level " .. e.lv) or "")
        r.s:SetText(e.s > 0 and commas(e.s) or "–")
        r:Show()
    end
    for i = #list + 1, #p.rows do p.rows[i]:Hide() end
    p.list:SetContentHeight(#list * ROW + 2)
    p.empty:SetText(not guildName and "Join a guild to see its leaderboard." or (#list <= 1 and "No one else in your guild has a score yet.") or "")
    p.note:SetText("Only runs from level 1 count here.")
end
local function buildBoard(p)
    lb = p
    local card = CreateFrame("Frame", nil, p)
    card:SetPoint("TOPLEFT", 20, -12) card:SetPoint("TOPRIGHT", -20, -12)
    card:SetHeight(58)
    Games.Panel(card)
    local cap = Kit.Text(card, 11, SOFT, "LEFT") cap:SetPoint("TOPLEFT", 16, -12) cap:SetText("YOUR BEST RUN")
    p.mine = Kit.Text(card, "small", C.text, "LEFT") p.mine:SetPoint("TOPLEFT", cap, "BOTTOMLEFT", 0, -6)
    p.big = Kit.Text(card, "huge", Games.Gold, "RIGHT") p.big:SetPoint("RIGHT", -14, 0)
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -16)
    box:SetPoint("BOTTOMRIGHT", -20, 40)
    Games.Panel(box)
    p.list = Kit.Scroller(box)
    p.list:SetPoint("TOPLEFT", 1, -1) p.list:SetPoint("BOTTOMRIGHT", -1, 1)
    p.rows = {}
    p.empty = Kit.Text(box, "small", SOFT, "CENTER") p.empty:SetPoint("CENTER") p.empty:SetWidth(320)
    local plate = p:CreateTexture(nil, "BACKGROUND")
    plate:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.85)
    plate:SetPoint("BOTTOMLEFT", 20, 8) plate:SetPoint("BOTTOMRIGHT", -20, 8)
    plate:SetHeight(24)
    p.note = Kit.Text(p, 11, SOFT, "LEFT") p.note:SetPoint("LEFT", plate, "LEFT", 8, 0) p.note:SetWidth(440)
    p:SetScript("OnShow", function() refreshBoard() end)
end

-- ---------------------------------------------------------------- the Levels view
local function levelCard(parent, i)
    local def = LEVELS[i]
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(219, 82)
    b.chip = Games.Chip(b, 219, 82)
    b.chip:SetAllPoints()
    b.chip.text:Hide()
    local host = b.chip
    -- a little picture of the wall
    local map = CreateFrame("Frame", nil, host)
    map:SetSize(64, 42)
    map:SetPoint("LEFT", 9, 0)
    local mbg = map:CreateTexture(nil, "BACKGROUND")
    mbg:SetAllPoints()
    mbg:SetColorTexture(0.10, 0.08, 0.08, 1)
    for r, line in ipairs(def.map) do
        for c = 1, COLS do
            local ch = line:sub(c, c)
            if ch ~= "." and ch ~= "" then
                local col = BRICK_COL[ch] or COLORS[ch] or C.white
                local t = map:CreateTexture(nil, "ARTWORK")
                t:SetColorTexture(col[1], col[2], col[3], 1)
                t:SetSize(4, 3)
                t:SetPoint("TOPLEFT", 2 + (c - 1) * 5, -3 - (r - 1) * 4)
            end
        end
    end
    b.map = map
    b.num = Kit.Text(host, 11, SOFT, "LEFT")
    b.num:SetPoint("TOPLEFT", 82, -11)
    b.num:SetText("LEVEL " .. i)
    b.name = Kit.Text(host, 13, C.white, "LEFT")
    b.name:SetPoint("TOPLEFT", 82, -26)
    b.name:SetWidth(132)
    b.name:SetText(def.name)
    b.stars = {}
    for k = 1, 3 do
        local s = host:CreateTexture(nil, "ARTWORK")
        s:SetTexture(MEDIA .. "gui-star", nil, nil, "TRILINEAR")
        s:SetSize(16, 16)
        s:SetPoint("BOTTOMLEFT", 82 + (k - 1) * 18, 11)
        b.stars[k] = s
    end
    b.lock = host:CreateTexture(nil, "ARTWORK")
    b.lock:SetSize(14, 14)
    b.lock:SetPoint("BOTTOMLEFT", 82, 12)
    setIcon(b.lock, 10)
    b.lock:SetVertexColor(SOFT[1], SOFT[2], SOFT[3])
    b.note = Kit.Text(host, 11, SOFT, "LEFT")
    b.note:SetPoint("LEFT", b.lock, "RIGHT", 5, 0)
    b.tag = Kit.Text(host, 11, SOFT, "RIGHT")
    b.tag:SetPoint("BOTTOMRIGHT", -9, 13)
    b.tag:SetText(i > 1 and "practice" or "full run")
    function b:Paint()
        local hot = self.hot and not self.locked
        local a = Games.Themes.siege.accent
        if hot then self.chip:SetEdge(a[1], a[2], a[3], 1) else self.chip:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1) end
        self.chip:SetFill(hot and 0.12 or 0.06, hot and 0.09 or 0.06, hot and 0.07 or 0.07, 0.96)
    end
    b:SetScript("OnEnter", function(self)
        self.hot = true
        self:Paint()
        if self.locked then
            Kit.Tip(self, def.name, "Clear level " .. (i - 1) .. " to unlock this one.")
        elseif i > 1 then
            Kit.Tip(self, def.name, "Practice run. The score isn't saved.")
        else
            Kit.Tip(self, def.name, "Full run. Your score counts.")
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.hot = false
        self:Paint()
        if GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self)
        if self.locked then return end
        newRun(i)
    end)
    return b
end
local function paintLevels()
    local ov = win.levels
    local s = store()
    local total = 0
    for i, b in ipairs(ov.cards) do
        local locked = i > (s.reached or 1)
        local got = s.stars[i] or 0
        total = total + got
        b.locked = locked
        b.map:SetAlpha(locked and 0.3 or 1)
        b.name:SetTextColor(locked and 0.72 or 1, locked and 0.74 or 1, locked and 0.78 or 1)
        for k = 1, 3 do
            local st = b.stars[k]
            st:SetShown(not locked)
            if k <= got then st:SetVertexColor(Games.Gold[1], Games.Gold[2], Games.Gold[3], 1) else st:SetVertexColor(0.30, 0.31, 0.34, 1) end
        end
        b.lock:SetShown(locked)
        b.note:SetText(locked and ("Clear level " .. (i - 1) .. " first") or "")
        b.tag:SetShown(not locked)
        b:Paint()
    end
    ov.count:SetText(Addon.Tr("%d of %d stars"):format(total, #LEVELS * 3))
end
function openLevels()
    if not win then return end
    -- a game in play waits behind the menu, paused
    if win.pauseRunning() then win:Pause("manual") end
    loop:Stop()
    local ov = win.levels
    if not ov.built then
        ov.built = true
        ov.cards = {}
        for i = 1, #LEVELS do
            local b = levelCard(ov, i)
            b:SetPoint("TOPLEFT", 16 + ((i - 1) % 2) * 229, -72 - floor((i - 1) / 2) * 88)
            ov.cards[i] = b
        end
    end
    paintLevels()
    ov:Show()
end
local function closeLevels()
    win.levels:Hide()
    wake()
end
SB.OpenLevels, SB.CloseLevels = openLevels, closeLevels

-- ---------------------------------------------------------------- window
local HELP = {
    "Break every brick to clear the level.",
    "Move the mouse to steer. Click to launch.",
    "Use the mouse wheel to fine-tune your aim.",
    "Catch the falling capsules for power-ups.",
    "Three returns without damaging a brick earn an extra ball, up to three in play.",
    "The diamond below the paddle marks the next return. Mint means you are lined up.",
    "Right-click or press P to pause.",
}

local function build()
    local f = Kit.Window("FojjiCoreSiegebreaker", "Siegebreaker", W + 48, H + 180)
    f:SetFrameStrata("DIALOG")
    win = f
    SB.win = f
    local theme = Games.Dress(f, "siege") or Games.Themes.siege
    local accent = theme.accent
    f.flashing, f.chips, f.lifeFx = {}, {}, { on = false, i = 1, age = 0 }
    local play = CreateFrame("Frame", nil, f)
    play:SetPoint("TOPLEFT", 0, -74) play:SetPoint("BOTTOMRIGHT")
    f.play = play
    local board = CreateFrame("Frame", nil, f)
    board:Hide()
    board:SetPoint("TOPLEFT", 0, -74) board:SetPoint("BOTTOMRIGHT")

    -- score, level and lives
    local hud = Games.Hud(play, { { "SCORE", "score", "LEFT" }, { "LEVEL", "level", "CENTER" }, { "LIVES", "lives", "RIGHT" } })
    hud:SetPoint("TOPLEFT", 24, 0)
    hud:SetWidth(W)
    f.hud = hud
    Kit.SetFont(hud.blocks.level.value, 16)
    hud.blocks.level.value:ClearAllPoints()
    hud.blocks.level.value:SetPoint("BOTTOM", hud, "BOTTOM", 0, 7)
    f.lives = {}
    for i = 1, 5 do
        local t = hud:CreateTexture(nil, "ARTWORK")
        t:SetTexture(MEDIA .. "sb-paddle")
        t:SetSize(24, 8)
        t:SetPoint("CENTER", hud, "BOTTOMRIGHT", -26 - (i - 1) * 28, 15)
        f.lives[i] = t
    end
    f.livesMore = Kit.Text(hud, "small", C.white, "RIGHT")
    f.livesMore:SetPoint("RIGHT", hud, "BOTTOMRIGHT", -14 - 5 * 28, 15)
    -- the row of power-up chips, on the same dark plate as the HUD
    local chipRow = CreateFrame("Frame", nil, play)
    chipRow:SetPoint("TOPLEFT", hud, "BOTTOMLEFT")
    chipRow:SetPoint("TOPRIGHT", hud, "BOTTOMRIGHT")
    chipRow:SetHeight(24)
    local rowPlate = chipRow:CreateTexture(nil, "BACKGROUND")
    rowPlate:SetAllPoints()
    rowPlate:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.85)
    f.chipRow = chipRow
    f.chipHint = Kit.Text(chipRow, 11, SOFT, "CENTER")
    f.chipHint:SetPoint("CENTER", 0, 1)
    f.progress = chipRow:CreateTexture(nil, "OVERLAY")
    f.progress:SetHeight(2)
    f.progress:SetPoint("BOTTOMLEFT")
    f.progress:SetColorTexture(1,.64,.24,.86)
    f.progress:Hide()

    local field = CreateFrame("Frame", nil, play)
    field:SetSize(W, H)
    field:SetPoint("TOPLEFT", 24, -70)
    if field.SetClipsChildren then field:SetClipsChildren(true) end
    f.field = field
    local bg = field:CreateTexture(nil, "BACKGROUND", nil, -6)
    bg:SetAllPoints()
    bg:SetTexture(MEDIA .. "sb-bg")
    local shade = field:CreateTexture(nil, "BACKGROUND", nil, -5)
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.35)
    local vig = field:CreateTexture(nil, "BACKGROUND", nil, -4)
    vig:SetAllPoints()
    vig:SetTexture(MEDIA .. "sb-vignette")
    vig:SetAlpha(0.6)
    -- the pit under the paddle glows a warning red
    local pit = field:CreateTexture(nil, "BACKGROUND", nil, -3)
    pit:SetPoint("BOTTOMLEFT") pit:SetPoint("BOTTOMRIGHT")
    pit:SetHeight(30)
    pit:SetColorTexture(1, 1, 1, 1)
    if pit.SetGradient and CreateColor then
        pcall(pit.SetGradient, pit, "VERTICAL", CreateColor(0.85, 0.16, 0.08, 0.42), CreateColor(0.85, 0.16, 0.08, 0))
    else
        pit:SetColorTexture(0.85, 0.16, 0.08, 0.14)
    end
    local edge = CreateFrame("Frame", nil, play)
    edge:SetPoint("TOPLEFT", field, -1, 1) edge:SetPoint("BOTTOMRIGHT", field, 1, -1)
    edge:SetFrameLevel(field:GetFrameLevel() + 40)
    Kit.Edge(edge, accent, 0.8)
    world = CreateFrame("Frame", nil, field)
    world:SetSize(W, H)
    world:SetPoint("TOPLEFT")
    f.world = world
    f.returnMark = world:CreateTexture(nil, "OVERLAY", nil, 5)
    f.returnMark:SetTexture(MEDIA.."sb-catch",nil,nil,"TRILINEAR")
    f.returnMark:SetSize(29,14.5)
    f.returnMark:Hide()
    local ring = world:CreateTexture(nil, "OVERLAY", nil, 2)
    ring:SetTexture(MEDIA .. "sb-brick", nil, nil, "TRILINEAR")
    ring:SetVertexColor(1,.82,.35,.25)
    ring:SetBlendMode("ADD")
    ring:SetSize(BW,BH)
    ring:Hide()
    f.bankGuide = { count = 0, ring = ring, probe = {}, edges = {} }
    for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = world:CreateTexture(nil, "OVERLAY", nil, 3)
        t:SetPoint(side, ring, side)
        t:SetSize(i <= 2 and BW or 2, i <= 2 and 2 or BH)
        t:SetColorTexture(1,.95,.58,1)
        t:Hide()
        f.bankGuide.edges[i] = t
    end
    for i = 1, 45 do
        local t = world:CreateTexture(nil, "OVERLAY", nil, 1)
        t:SetTexture(MEDIA .. "sb-ball")
        local size = i % 4 == 1 and 7 or 5
        t:SetSize(size, size)
        t:SetVertexColor(.60, 1, .89, .95)
        t:Hide()
        f.bankGuide[i] = t
    end
    f.ballArt, f.boltArt = {}, {}
    f.paddleShade = world:CreateTexture(nil, "ARTWORK", nil, 4)
    f.paddleShade:SetTexture(MEDIA .. "sb-glow")
    f.paddleShade:SetVertexColor(0, 0, 0, 0.55)
    f.paddleGlow = world:CreateTexture(nil, "ARTWORK", nil, 5)
    f.paddleGlow:SetTexture(MEDIA .. "sb-glow")
    f.paddleGlow:SetBlendMode("ADD")
    f.paddle = world:CreateTexture(nil, "ARTWORK", nil, 6)
    f.paddle:SetTexture(MEDIA .. "sb-paddle")
    f.guns = {}
    for i = 1, 2 do
        local t = world:CreateTexture(nil, "ARTWORK", nil, 7)
        t:SetColorTexture(1, 0.35, 0.7, 0.95)
        t:SetSize(4, 9)
        t:Hide()
        f.guns[i] = t
    end
    -- the barrier: a bright line with a soft glow that breathes while it is up
    local barrier = CreateFrame("Frame", nil, world)
    barrier:SetSize(W, 18)
    barrier:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", 0, -3)
    local bglow = barrier:CreateTexture(nil, "ARTWORK")
    bglow:SetTexture(MEDIA .. "sb-glow")
    bglow:SetBlendMode("ADD")
    bglow:SetVertexColor(0.55, 0.75, 1, 0.8)
    bglow:SetPoint("TOPLEFT", -40, 0) bglow:SetPoint("BOTTOMRIGHT", 40, 0)
    local bline = barrier:CreateTexture(nil, "OVERLAY")
    bline:SetColorTexture(0.85, 0.93, 1, 1)
    bline:SetPoint("LEFT") bline:SetPoint("RIGHT")
    bline:SetHeight(3)
    barrier.pulse = barrier:CreateAnimationGroup()
    barrier.pulse:SetLooping("BOUNCE")
    local bfade = barrier.pulse:CreateAnimation("Alpha")
    bfade:SetFromAlpha(1) bfade:SetToAlpha(0.55) bfade:SetDuration(0.7)
    barrier:Hide()
    f.barrier = barrier
    f.blast = world:CreateTexture(nil, "OVERLAY", nil, 6)
    f.blast:SetTexture(MEDIA .. "sb-ring")
    f.blast:SetBlendMode("ADD")
    f.blast:SetVertexColor(1, 0.55, 0.2)
    f.blast:Hide()

    -- everything written over the field lives one layer up
    local fx = CreateFrame("Frame", nil, field)
    fx:SetAllPoints()
    fx:SetFrameLevel(world:GetFrameLevel() + 30)
    f.fx = fx
    f.hurt = fx:CreateTexture(nil, "BACKGROUND")
    f.hurt:SetAllPoints()
    f.hurt:SetColorTexture(1, 0.12, 0.08, 1)
    f.hurt:SetBlendMode("ADD")
    f.hurt:Hide()

    local bn = CreateFrame("Frame", nil, fx)
    bn:SetHeight(66)
    bn:SetPoint("LEFT") bn:SetPoint("RIGHT")
    bn:SetPoint("TOP", field, "TOP", 0, -(H * 0.50))
    local bnFill = bn:CreateTexture(nil, "BACKGROUND")
    bnFill:SetAllPoints()
    bnFill:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.90)
    for _, side in ipairs({ "TOP", "BOTTOM" }) do
        local line = bn:CreateTexture(nil, "BORDER")
        line:SetColorTexture(accent[1], accent[2], accent[3], 0.9)
        Addon.UIKit.PixelLine(line)
        line:SetPoint(side .. "LEFT") line:SetPoint(side .. "RIGHT")
    end
    bn.top = Kit.Text(bn, 11, { accent[1] * 0.4 + 0.6, accent[2] * 0.4 + 0.6, accent[3] * 0.4 + 0.6 }, "CENTER")
    bn.top:SetPoint("TOP", 0, -11)
    bn.name = Kit.Text(bn, "huge", C.white, "CENTER")
    bn.name:SetPoint("TOP", 0, -28)
    bn.route = {}
    for i = 1, #LEVELS do
        local brick = bn:CreateTexture(nil, "ARTWORK")
        brick:SetTexture(MEDIA .. "sb-brick", nil, nil, "TRILINEAR")
        brick:SetPoint("BOTTOM", (i - (#LEVELS + 1) / 2) * 17, 11)
        brick:SetSize(15,7)
        bn.route[i] = brick
    end
    for _, side in ipairs({-1,1}) do
        local flame = bn:CreateTexture(nil, "BORDER")
        flame:SetTexture(MEDIA .. "sb-glow")
        flame:SetPoint("CENTER", side * 171, 0)
        flame:SetSize(128,92)
        flame:SetVertexColor(1,.31,.04,.48)
        flame:SetBlendMode("ADD")
        local crest = bn:CreateTexture(nil, "ARTWORK")
        crest:SetTexture(MEDIA .. "sb-brick-keg", nil, nil, "TRILINEAR")
        crest:SetSize(BW,BH)
        crest:SetPoint("CENTER", flame)
    end
    bn.stars = {}
    for i = 1, 3 do
        local s = bn:CreateTexture(nil, "ARTWORK")
        s:SetTexture(MEDIA .. "gui-star", nil, nil, "TRILINEAR")
        s:SetSize(24, 24)
        s:SetPoint("BOTTOM", bn, "BOTTOM", (i - 2) * 30, 9)
        s:Hide()
        bn.stars[i] = s
    end
    bn:Hide()
    f.banner = bn

    local plate = Games.Chip(fx, 214, 46)
    plate:SetPoint("CENTER", field, "TOPLEFT", W / 2, -(PADDLE_Y - 84))
    plate:SetEdge(accent[1], accent[2], accent[3], 0.9)
    plate.mouse = plate:CreateTexture(nil, "ARTWORK")
    plate.mouse:SetSize(24, 24)
    plate.mouse:SetPoint("LEFT", 14, 0)
    setIcon(plate.mouse, 11)
    plate.mouse:SetVertexColor(accent[1] * 0.3 + 0.7, accent[2] * 0.3 + 0.7, accent[3] * 0.3 + 0.7)
    Kit.SetFont(plate.text, 15)
    plate.text:ClearAllPoints()
    plate.text:SetPoint("TOPLEFT", 48, -8)
    plate.text:SetText("Click to launch")
    plate.sub = Kit.Text(plate, 11, SOFT, "LEFT")
    plate.sub:SetPoint("TOPLEFT", 48, -27)
    plate.sub:SetText("Steer with the mouse")
    local copyWidth = max(plate.text:GetStringWidth(), plate.sub:GetStringWidth())
    plate:SetWidth(68 + copyWidth)
    plate.pulse = plate.mouse:CreateAnimationGroup()
    plate.pulse:SetLooping("BOUNCE")
    local pfade = plate.pulse:CreateAnimation("Alpha")
    pfade:SetFromAlpha(1) pfade:SetToAlpha(0.35) pfade:SetDuration(0.6)
    plate:Hide()
    f.plate = plate

    field:EnableMouse(true)
    field:EnableMouseWheel(true)
    field:SetScript("OnMouseWheel", function(_, delta)
        local g = game
        if not g or g.over or f.paused or menuOpen() or delta == 0 then return end
        local b = g.balls[1]
        if not b or not b.stuck or #g.balls ~= 1 then return end
        follow(g, cursorX())
        local a = b.aim or max(-.84,min(.84,returnAngle(g,b.x)))
        a = min(.84,max(-.84,a + delta*.055))
        if abs(a) < .11 then a = delta < 0 and -.11 or .11 end
        b.aim = a
        f.banner.age = nil
        f.banner:Hide()
        if f.plateOn then
            f.plateOn = false
            f.plate.pulse:Stop()
            f.plate:Hide()
        end
        wake()
    end)
    field:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then
            if game and not f.paused and not menuOpen() then follow(game, cursorX()) end
            serve()
        elseif button == "RightButton" then
            f:Pause("manual")
        end
    end)
    field:SetScript("OnEnter", wake)

    f.card = Games.ResultCard(field)

    -- the Levels view covers the field
    local ov = CreateFrame("Frame", nil, field)
    ov:SetAllPoints()
    ov:SetFrameLevel(field:GetFrameLevel() + 80)
    ov:EnableMouse(true)
    local ovFill = ov:CreateTexture(nil, "BACKGROUND")
    ovFill:SetAllPoints()
    ovFill:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.97)
    local ovTitle = Kit.Text(ov, "large", C.white, "LEFT")
    ovTitle:SetPoint("TOPLEFT", 16, -14)
    ovTitle:SetText("Choose a level")
    ov.count = Kit.Text(ov, 11, Games.Gold, "LEFT")
    ov.count:SetPoint("LEFT", ovTitle, "RIGHT", 12, -1)
    local ovNote = Kit.Text(ov, 11, SOFT, "LEFT")
    ovNote:SetPoint("TOPLEFT", 16, -38)
    ovNote:SetText("Runs from level 1 count. Later levels are practice.")
    local ovNote2 = Kit.Text(ov, 11, SOFT, "LEFT")
    ovNote2:SetPoint("TOPLEFT", 16, -53)
    ovNote2:SetText("Lose no lives to earn three stars.")
    local back = Kit.Button(ov, "Back", 70, 24, function() closeLevels() end)
    back:SetPoint("TOPRIGHT", -16, -14)
    ov:Hide()
    f.levels = ov

    -- footer
    local foot = play:CreateTexture(nil, "BACKGROUND")
    foot:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.85)
    foot:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -6)
    foot:SetSize(296, 24)
    f.bestText = Kit.Text(play, 11, SOFT, "LEFT")
    f.bestText:SetPoint("LEFT", foot, "LEFT", 8, 0)
    f.bestText:SetWidth(282)
    local restart = Kit.Button(play, "New game", 90, 24, function() newRun(1) end, "primary")
    restart:SetPoint("TOPRIGHT", field, "BOTTOMRIGHT", 0, -6)
    local pick = Kit.Button(play, Addon.TrAs("Levels", "stage"), 74, 24, function()
        if ov:IsShown() then closeLevels() else openLevels() end
    end)
    pick:SetPoint("RIGHT", restart, "LEFT", -6, 0)

    buildBoard(board)

    loop = Games.Loop(f, step)
    Games.Pausable(f, {
        running = function()
            local g = game
            return g ~= nil and not g.over and (g.state == "play" or g.state == "between") and not ov:IsShown()
        end,
        cover = field,
        countdown = 1,
        mouseAway = 1.5,
        awayWhen = function() return game ~= nil and game.state == "play" end,
        loop = loop,
        onPause = function() if game then game.queuedShot = nil end end,
        onResume = function() win.idle = 0 end,
    })
    -- the "Paused" cover belongs to the play tab, so it never shows over the leaderboard
    local basePause = f.Pause
    function f:Pause(why)
        local paused = basePause(self, why)
        local veil = self.pausable.veil
        if veil and not veil.siegeHome then
            veil.siegeHome = true
            veil:SetParent(play)
            veil:SetFrameLevel(field:GetFrameLevel() + 60)
        end
        return paused
    end
    Games.HeaderTools(f, {
        help = HELP,
        sound = { On = SB.SoundsOn, Set = SB.SetSounds },
        pause = true,
        -- ending a run sets a fresh one up behind the level menu; the run that was ended is not scored
        endGame = {
            active = function()
                local g = game
                return g ~= nil and not g.over and f.tabs ~= nil and f.tabs.current == "play"
                    and (g.state ~= "serve" or g.score > 0 or g.lives < LIVES or g.level ~= g.start)
            end,
            finish = function()
                newRun(1)
                openLevels()
            end,
            ask = "End this run? It won't be scored.",
            tip = "Stop this run and go back to the levels. It won't be scored.",
        },
    })

    f.tabs = Kit.Tabs(f, { { "play", "Play" }, { "board", "Guild leaderboard" } }, function(k)
        if k == "board" then
            if f.pauseRunning() then f:Pause("manual") end
            loop:Stop()
        end
        play:SetShown(k == "play")
        board:SetShown(k == "board")
        if k == "board" then
            refreshBoard()
        elseif not game then
            newRun(1)
        else
            revive()
            wake()
        end
    end)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -70) rule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)
    f:HookScript("OnShow", function()
        paintHud()
        revive()
        wake()
    end)
    Games.Window(f, "siege")
    f.tabs:Select("play")
    return f
end

function SB.Toggle()
    if not win then build() win:Show() return end
    win:SetShown(not win:IsShown())
end

local function drawTile(t)
    if t.siegeArt then return end
    t.siegeArt = true
    -- a tiny wall, a ball and a paddle
    local rows = { COLORS["1"], COLORS["3"], COLORS["5"] }
    for r = 1, 3 do
        for c = 1, 3 do
            local b = t:CreateTexture(nil, "ARTWORK")
            b:SetTexture(MEDIA .. "sb-brick")
            b:SetVertexColor(rows[r][1], rows[r][2], rows[r][3])
            b:SetSize(11, 6)
            b:SetPoint("TOPLEFT", 2 + (c - 1) * 12 + (r == 2 and 0 or 0), -3 - (r - 1) * 7)
        end
    end
    local ball = t:CreateTexture(nil, "OVERLAY")
    ball:SetTexture(MEDIA .. "sb-ball")
    ball:SetSize(8, 8)
    ball:SetPoint("CENTER", 5, -6)
    local paddle = t:CreateTexture(nil, "ARTWORK")
    paddle:SetTexture(MEDIA .. "sb-paddle")
    paddle:SetSize(22, 6)
    paddle:SetPoint("BOTTOM", -2, 3)
end
Games.Register({
    key = "siege", name = "Siegebreaker", category = "arcade", order = 30, players = "1",
    desc = "Break the walls with your paddle and ball.",
    slash = { "siege", "siegebreaker", "bricks", "breakout" },
    draw = drawTile, cover = "cover-siege", theme = "siege",
    open = function() SB.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        local best = FojjiCoreDB and FojjiCoreDB.siege and FojjiCoreDB.siege.best or 0
        return { stat = best > 0 and ("Best " .. commas(best)) or nil }
    end,
})

-- test hooks
function SB._state() return game end
function SB._step(dt) if win and not win.paused and not menuOpen() then step(dt) end end
function SB._loop() return loop end
function SB._drop(kind) if game then dropPower(game, game.px, PADDLE_Y - 4, kind) end end
