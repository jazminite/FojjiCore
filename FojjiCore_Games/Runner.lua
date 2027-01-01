local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
local RN = Games.Runner
if not (FDJ and RN and RN.Sim and RN.Art and RN.Hero and RN.Meta and Games.Register and Games.Loop and Games.Scores) then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local Sim, Art, Hero, Meta = RN.Sim, RN.Art, RN.Hero, RN.Meta
local R = Sim.R

-- Stormwind Run: the window. The run itself is decided in RunnerSim.lua; this file only shows it.
--
-- You look down the course from behind and a little above the runner. Everything has a place in
-- the world: so far ahead (z), so far to the side (x, in pixels at full size), so high (h). The eye
-- sits camH above the ground and a little to one side (camX, trailing the runner), and a thing is
-- drawn at scale s = F / (F + z), at CX + (x - camX) * s across and HY - camH * s + h * s up. So
-- near things rush past and shift as you change lanes, far things barely move, and it all meets
-- at the horizon. The world is painted (the kr-*.tga files; RunnerArt.lua says what is where).
-- The ground is a stack of thin rows, each showing the slice of the ground texture that lies at
-- its depth. The sides of the street are whole stretches of wall, one picture each, painted as
-- they look standing along the street and laid one in front of the next, nearest last. Everything
-- else is a picture that grows as it comes closer. What lines the way is worked out from how far
-- you have run. Nothing is built until the window is first opened, and the loop only runs while
-- something moves.

local floor, ceil, min, max, sin, cos, abs, exp, pi = math.floor, math.ceil, math.min, math.max, math.sin, math.cos, math.abs, math.exp, math.pi

local W, H = 640, 400             -- playfield
local CX, HY = 320, 240           -- where everything meets
local CAM_H, CAM_F = 188, 30      -- the eye above the ground, and how far back it sits
local LANE_W, WALL_X = Art.LANE_W, Art.WALL_X
local WAG_W, WAG_H = 104, R.WAGON_H
local CAR_RB = 0.25               -- a car's far end is painted this much smaller than its near end
local TOP_W = WAG_W * 128 / 120   -- the picture of a car's top has a little clear space down each side
local SIDE_H = CAM_H - (CAM_H - WAG_H) * CAR_RB
local RAMP_W, RAMP_LIP, NPLANK = WAG_W - 14, 4, 8 -- a ramp: how wide, how thick its foot is, and its planks
local Z_VIS = R.Z_VIS
local SLICE = R.SLICE
local NOBS, NITEM, NWAG = R.NOBS, R.NITEM, R.NWAG
local ROW_H, NROW = 5, 51         -- the ground: rows this tall, from below the field up to the horizon
local NROOF = 36                  -- and the same overhead, in a tunnel
local NBLD, BLD_RB = 26, 0.80     -- a side of the street: this many houses in view; the far end of a front is painted this much smaller than the near
local BLD_K = 1 / (1 / BLD_RB - 1)
local END_W = 160                 -- how much of a house's end wall there is, going back from the street
-- The row of houses, over and over: how long each is, the gap after it (an alley), how far back
-- from the pavement it stands, and which house it is.
local ROW = {
    { len = 7, gap = 0, back = 0, var = 0 }, { len = 6, gap = 0, back = 34, var = 5 }, { len = 8, gap = 3, back = 0, var = 2 },
    { len = 6, gap = 0, back = 50, var = 7 }, { len = 7, gap = 0, back = 14, var = 1 }, { len = 9, gap = 2.5, back = 0, var = 4 },
    { len = 6, gap = 0, back = 38, var = 3 }, { len = 7, gap = 3, back = 0, var = 6 }, { len = 8, gap = 0, back = 24, var = 0 },
    { len = 6, gap = 0, back = 50, var = 2 }, { len = 7, gap = 2.5, back = 0, var = 5 }, { len = 6, gap = 0, back = 30, var = 1 },
}
local NROWS, ROW_LEN = #ROW, 0
for i = 1, NROWS do
    ROW[i].at = ROW_LEN
    ROW_LEN = ROW_LEN + ROW[i].len + ROW[i].gap
end
local PXU = 16                    -- pixels of texture to one unit of distance along the course
local NPROP, NMOTE = 9, 14
local PROP_GAP, MOTE_GAP = 19, 11
local PARTS, NSTREAK, NGHOST = 96, 10, 5
local MENU_X = 112                -- on the start screen the eye stands this far to the right of the runner

local STAGE = Art.Stages[1]
local GOLD = { 1.00, 0.84, 0.26 }
local BLUE = { 0.50, 0.78, 1.00 }
local REDC = { 1.00, 0.46, 0.40 }
local GREEN = { 0.56, 0.92, 0.50 }
local WHITE = { 1, 1, 1 }
-- pickups: name, colour, where its picture is on the icon sheet
local POWER = {
    [3] = { "Magnet", REDC, 7, 0 },
    [4] = { "Double score", GOLD, 6, 0 },
    [5] = { "Spring boots", GREEN, 4, 0 },
    [6] = { "Wings", BLUE },
}
local CAUSE = { wagon = "Cart collision", high = "Overhead barrier", full = "Blocked lane", trip = "Low barrier" }
local LESSON = {
    wagon = "Take the ramp or change lanes.",
    high = "Roll under the gold arrow.",
    full = "Change lanes at a red cross.",
    trip = "Jump at the blue arrow.",
}
local SIGNS = {
    low = Games.Media .. "kr-sign-jump", high = Games.Media .. "kr-sign-roll",
    full = Games.Media .. "kr-sign-dodge",
}

-- The people in the street are the game's own models (creature display ids, from Wowhead's
-- Classic pages): how tall each stands at full size, and which way it faces as it goes.
local ACTOR = {
    murloc = { id = 441, h = 74, w = 74, face = math.pi },
    chicken = { id = 304, h = 40, w = 46, face = 0 },
    kobold = { id = 365, h = 82, w = 70, face = math.pi },
}
local board = Games.Scores.Make("KR", "runner", {
    max = 50000000,
    note = "Points for distance and coins, multiplied in every new stage.",
})
RN.board = board

local win, world, loop, hud, card, snd, keys
local game
local acc = 0
local tab = "play"
local reset, finish, render, begin -- set below
local V = { act = {}, rows = {}, sea = {}, roof = {}, bldL = {}, bldR = {}, endL = {}, endR = {}, bunt = {}, ghosts = {}, prop = {}, mote = {}, obs = {}, wag = {}, it = {},
    parts = {}, floats = {}, streaks = {}, tints = {}, buffs = {},
    partNext = 1, shakeT = 0, shakeAmp = 0, clock = 0, hudT = 0, dustT = 0, coinAt = -9, coinN = 0,
    camX = 0, camH = CAM_H, F = CAM_F, stage = 0, stageGen = 0, px = CX, py = 0, stride = 0, squash = 0, lean = 0,
    tumble = 0, fallY = 0, fallV = 0, freeze = 0, wx = 0, wy = 0, dimA = 0, fade = 0, chaseK = 0, chaseX = 0, multShown = 0, reel = 0,
    trailT = 0, ghostT = 0, ghostN = 1, nearAt = -9, popAt = -9, streakShown = 0, bestSaid = false }
local loose = Art.Loose
RN._view = V

-- Coins banked in the mine cart game this one replaces come across once.
local function store()
    if not FojjiCoreDB then return Meta.Prep({}) end
    local st = FojjiCoreDB.runner
    if type(st) ~= "table" then
        st = {}
        FojjiCoreDB.runner = st
        local old = FojjiCoreDB.minecart
        if type(old) == "table" then st.bank = tonumber(old.bank) or 0 end
    end
    return Meta.Prep(st)
end

-- ---------------------------------------------------------------- sounds
local MEDIA = Games.Media
local function soft(name)
    if snd then snd.Play(name) end
end
local function coinSound(now)
    if now - V.coinAt < 0.11 then return end
    V.coinAt, V.coinN = now, V.coinN + 1
    soft(V.coinN % 2 == 0 and "sk-mark" or "arc-click")
end

-- ---------------------------------------------------------------- little effects
-- These never touch the run itself, so they use their own cheap random numbers.
local fxSeed = 48271
local function frand()
    fxSeed = (fxSeed * 16807) % 2147483647
    return fxSeed / 2147483647
end

-- kind 1 = sparkle (glows), 2 = puff of dust, 3 = splinter, 5 = ring, 6 = a coin, 7 = a streak of wind
local function emit(kind, x, y, vx, vy, life, size, grow, r, g, b, a, grav)
    if not win or not Games.Motion() then return end
    local p = V.parts[V.partNext]
    V.partNext = V.partNext % PARTS + 1
    local t = p.t
    if p.kind ~= kind then
        p.kind = kind
        if kind == 3 or kind == 7 then
            t:SetColorTexture(1, 1, 1, 1)
            t:SetTexCoord(0, 1, 0, 1)
        elseif kind == 6 then
            Art.ItemCell(t, 0, 0)
        elseif kind == 5 then
            t:SetTexture(Art.RING)
            t:SetTexCoord(0, 1, 0, 1)
        else
            Art.ItemCell(t, kind == 1 and 4 or 5, 1)
        end
        t:SetBlendMode((kind == 1 or kind == 5 or kind == 7) and "ADD" or "BLEND")
        if t.SetRotation then t:SetRotation(0) end
    end
    p.on, p.x, p.y, p.vx, p.vy = true, x, y, vx, vy
    p.life, p.max, p.size, p.grow, p.a, p.grav = life, life, size, grow or 0, a or 1, grav or 0
    p.rot, p.vr = frand() * 6.28, (frand() - 0.5) * 14
    t:SetVertexColor(r, g, b)
    if kind == 7 then t:SetSize(size, 46) else t:SetSize(size, kind == 3 and size * 0.38 or size) end
    t:SetAlpha(p.a)
    t:SetPoint("CENTER", world, "BOTTOMLEFT", x, y)
    t:Show()
end
local function shake(t, amp)
    if not Games.Motion() then return end
    if t > V.shakeT then V.shakeT = t end
    if amp > V.shakeAmp then V.shakeAmp = amp end
end
local function clearEffects()
    if not win then return end
    for i = 1, PARTS do
        local p = V.parts[i]
        p.on = false
        p.t:Hide()
    end
    for i = 1, #V.floats do
        V.floats[i].life = 0
        V.floats[i].chip:Hide()
    end
    for i = 1, NGHOST do
        V.ghosts[i].life = 0
        V.ghosts[i].t:Hide()
    end
    V.trailT = 0
    V.banner.life = 0
    V.banner.chip:Hide()
    V.shakeT, V.shakeAmp, V.wx, V.wy = 0, 0, 0, 0
    world:SetPoint("TOPLEFT", win.field, "TOPLEFT", 0, 0)
end
local function floatText(text, x, y, color)
    local slot = V.floats[1]
    for i = 1, #V.floats do
        local f = V.floats[i]
        if f.life <= 0 then slot = f break end
        if f.life < slot.life then slot = f end
    end
    slot.life, slot.x, slot.y = 0.9, x, y
    slot.chip.text:SetText(text)
    slot.chip.text:SetTextColor(color[1], color[2], color[3])
    slot.chip:SetWidth(max(44, #text * 7 + 16))
    slot.chip:SetAlpha(1)
    slot.chip:SetPoint("CENTER", win.field, "BOTTOMLEFT", x, y)
    slot.chip:Show()
end
local function showBanner(text, color, seconds)
    local b = V.banner
    b.life = seconds or 1.8
    b.chip.text:SetText(text)
    b.chip.text:SetTextColor(color[1], color[2], color[3])
    b.chip:SetEdge(color[1], color[2], color[3], 1)
    b.chip:SetAlpha(1)
    b.chip:Show()
    if Games.Motion() then Games.Pop(b.chip, 1.12, 0.25) end
end
local function flash(r, g, b)
    local fl = V.flash
    if not (Games.Motion() and fl and fl.anim) then return end
    fl:SetColorTexture(r, g, b, 1)
    if fl.anim:IsPlaying() then fl.anim:Stop() end
    fl.anim:Play()
end
local function dust(x, y, n, c)
    c = c or STAGE.dust
    for _ = 1, n do
        emit(2, x + (frand() - 0.5) * 40, y, (frand() - 0.5) * 110, 16 + frand() * 46, 0.35 + frand() * 0.3, 12, 30,
            0.5 + c[1] * 0.3, 0.5 + c[2] * 0.3, 0.5 + c[3] * 0.3, 0.40, 0)
    end
end
local function splinters(x, y, n, r, g, b)
    for _ = 1, n do
        local a = frand() * 3.14
        emit(3, x, y + 20, cos(a) * (120 + frand() * 220), 120 + sin(a) * 280, 0.55 + frand() * 0.4, 10 + frand() * 12, 0, r, g, b, 1, -900)
    end
end

local function paintHud()
    local g = game
    if not (win and g) then return end
    hud:Set("score", Games.Commas(g.score))
    hud:Set("coins", Games.Commas(g.coins), GOLD)
    hud:Set("dist", Games.Commas(g.metres) .. " m")
    local best = board:Best()
    if not g.practice and g.state == "play" and best and g.score > best then best = g.score end
    hud:Set("best", best and Games.Commas(best) or "–")
    if g.state == "play" then
        if V.coinsShown ~= g.coins and g.time - V.popAt > 0.3 then
            V.popAt = g.time
            hud:Pop("coins")
        end
        local old = board:Best()
        if not g.practice and old and g.score > old and not V.bestSaid then
            V.bestSaid = true
            hud:Pop("best")
            if V.banner.life <= 0 then showBanner("New best", GOLD, 1.6) end
        end
    end
    V.coinsShown = g.coins
    if V.multShown ~= g.mult then
        if g.mult > V.multShown and V.multShown > 0 then
            Games.Pop(V.mult, 1.15, 0.18)
            Games.Glint(V.mult, "gold", 40, true)
        end
        V.multShown = g.mult
        V.mult.text:SetText("x" .. g.mult)
    end
end

-- a burst of sparks flying out from a point
local function burst(x, y, n, speed, c, size)
    for i = 1, n do
        local an = (i + frand()) / n * 6.2832
        emit(1, x, y, cos(an) * speed, sin(an) * speed * 0.8, 0.34 + frand() * 0.16, size, 0, c[1], c[2], c[3], 1, -260)
    end
end

-- what the run tells the window
local function onEvent(what, a, b, c)
    local g = game
    if not (win and g) then return end
    local x, y = V.px, V.py
    if what == "coin" then
        coinSound(g.time)
        local cx, cy = CX + (a * LANE_W - V.camX), HY - V.camH + b
        if g.magnet > 0 then cx, cy = x + (cx - x) * 0.3, y + 46 end
        -- the coin jumps and is gone, and leaves a glint behind
        emit(6, cx, cy, 0, 150, 0.20, 30, 20, 1, 1, 1, 1, -300)
        emit(1, cx + (frand() - 0.5) * 22, cy + 4, (frand() - 0.5) * 130, 70 + frand() * 80, 0.30, 13, 10, 1, 0.95, 0.70, 0.9, -240)
        V.hudT = 1
    elseif what == "streak" then
        floatText("+" .. Games.Commas(b), x, y + 128, GOLD)
        emit(5, x, y + 50, 0, 0, 0.36, 30, 190, GOLD[1], GOLD[2], GOLD[3], 0.8, 0)
        burst(x, y + 56, 8, 210, GOLD, 15)
        if V.streak and Games.Motion() then Games.Pop(V.streak, 1.3, 0.2) end
    elseif what == "gem" then
        soft("sk-good")
        burst(x, y + 46, 6, 150, BLUE, 12)
        Games.Glint(V.guard.gems[a], "sky", 26)
    elseif what == "shield" then
        soft("sk-perfect")
        Games.Glint(V.guard, "sky", 58, true)
        showBanner((b and "Bonus  +" or "Shield  +") .. Games.Commas(a), BLUE, 1.45)
        emit(5, x, y + 48, 0, 0, 0.45, 34, 210, 0.4, 0.85, 1, 1, 0)
        burst(x, y + 46, 12, 200, BLUE, 18)
    elseif what == "guard" then
        soft("arc-glass")
        showBanner("Shield broken", BLUE, 1.05)
        burst(x, y + 46, 12, 200, BLUE, 18)
    elseif what == "lost" then
        soft("sk-ok")
        showBanner("Escaped", GREEN, 1)
    elseif what == "power" then
        soft("da-got")
        local p = POWER[a] or POWER[3]
        local col = p[2]
        emit(5, x, y + 44, 0, 0, 0.45, 40, 280, col[1], col[2], col[3], 0.9, 0)
        emit(5, x, y + 44, 0, 0, 0.30, 20, 150, 1, 1, 1, 0.7, 0)
        burst(x, y + 50, 12, 280, col, 18)
        flash(0.6 + col[1] * 0.4, 0.6 + col[2] * 0.4, 0.6 + col[3] * 0.4)
        V.squash, V.freeze = -0.8, 0.045
        showBanner(p[1], col, 1.3)
    elseif what == "jump" then
        soft("sk-whoosh")
        dust(x, y + 2, 3)
        V.squash = -0.9
    elseif what == "land" then
        soft(a and "da-pick" or "sk-step")
        dust(x, y + 2, a and 7 or 4)
        if a then emit(5, x, y + 10, 0, 0, 0.19, 20, 84, 1, .84, .48, .6, 0) end
        V.squash = 1
    elseif what == "roll" then
        soft("da-pick")
        dust(x, y + 2, 2)
        V.squash = 0.5
    elseif what == "lane" then
        V.trailT, V.ghostT = Games.Motion() and .084 or 0, 0
    elseif what == "near" then
        -- the thing you only just missed goes by with a rush of air
        if g.time - V.nearAt > 0.5 then
            V.nearAt = g.time
            soft("sk-whoosh")
        end
        local dir = (CX + a * LANE_W - V.camX) > x and 1 or -1
        for i = 1, 5 do
            emit(7, x + dir * (46 + frand() * 30), y + 18 + i * 17, dir * 60, -420 - frand() * 200, 0.20 + frand() * 0.08, 2, 0, 1, 1, 1, 0.30, 0)
        end
        floatText("Close! +" .. b, x - dir * 24, y + 122, BLUE)
    elseif what == "trip" then
        local w = (Art.Stages[b] or STAGE).wagon.ramp
        splinters(CX + (a * LANE_W - V.camX), y, 9, w[1] + 0.1, w[2] + 0.08, w[3] + 0.05)
    elseif what == "stumble" then
        soft("sk-miss")
        shake(0.22, 4)
        flash(1, 0.9, 0.8)
        V.freeze, V.reel = 0.07, 1
        dust(x, y + 2, 5)
    elseif what == "side" then
        emit(1, x + a * 40, y + 50, a * 40, 30, 0.25, 26, 30, 1, 1, 1, 0.8, 0)
    elseif what == "edge" then
        shake(0.1, 2.5)
    elseif what == "crash" then
        soft("da-close")
        shake(0.5, 11)
        flash(1, 0.92, 0.86)
        V.freeze = 0.1
        V.fallV, V.fallY, V.spinDir = a == "caught" and 0 or 420, 0, frand() < 0.5 and -1 or 1
        dust(x, y + 2, 8)
        if a ~= "caught" then
            for _ = 1, 10 do
                local an = frand() * 3.14
                emit(1, x, y + 40, cos(an) * 260, 80 + sin(an) * 260, 0.45, 20, 0, 1, 0.9, 0.7, 1, -700)
            end
        end
    elseif what == "mile" then
        showBanner(Games.Commas(a) .. " m", GOLD, 1.6)
        hud:Pop("dist")
        -- a little gold comes down with it
        for _ = 1, 14 do
            emit(1, 30 + frand() * 580, 330 + frand() * 80, (frand() - 0.5) * 40, -70 - frand() * 90, 0.7 + frand() * 0.5, 15, 6, 1, 0.88, 0.45, 0.9, -120)
        end
    elseif what == "stage" then
        soft("sk-good")
        local Z = Art.Stages[a] or STAGE
        showBanner(Z.name, Z.banner, 1.75)
        V.fade = 1
    elseif what == "flyEnd" then
        emit(5, x, y + 44, 0, 0, 0.4, 50, 220, BLUE[1], BLUE[2], BLUE[3], 0.7, 0)
    elseif what == "event" then
        showBanner("Sapphire trail", BLUE, 1.3)
        soft("sk-good")
    end
end

-- ---------------------------------------------------------------- drawing
local function shown(f, on)
    if f.on ~= on then
        f.on = on
        f:SetShown(on)
    end
end
-- how much of a far thing shows through the haze; only told to the frame when it changes
local function fog(f, a)
    if a > 1 then a = 1 elseif a < 0 then a = 0 end
    if f.fogA ~= a then
        f.fogA = a
        f:SetAlpha(a)
    end
end
-- puts a scaled frame's bottom middle at a place in the field
local function place(f, s, x, y)
    f:SetScale(s)
    f:SetPoint("BOTTOM", world, "BOTTOMLEFT", x / s, y / s)
end

-- Nearer things are drawn over further ones. Everything that stands in the world has a frame of
-- its own, and each frame is given a level from how far off it is, counted up from the world's
-- own level: two levels to every quarter unit of distance, the odd one for whatever floats (coins,
-- the runner) so that it shows over the thing it is level with.
local function depth(z)
    if z > Z_VIS then z = Z_VIS elseif z < -14 then z = -14 end
    return 6 + 2 * floor((Z_VIS - z) * 4)
end
local DEPTH_TOP = depth(-14) + 4
local function level(f, lvl)
    if f.lvl ~= lvl then
        f.lvl = lvl
        f:SetFrameLevel(lvl)
    end
end
-- A wagon is long. It is drawn at the depth of its far end, so that whatever is on top of it or
-- beside it on your side shows; this finds the things beside it on the other side, which it hides.
local WG = { n = 0, z1 = {}, z2 = {}, x = {}, lvl = {} }
local function behind(z, x, h, lvl)
    for k = 1, WG.n do
        if z > WG.z1[k] and z < WG.z2[k] and h < WAG_H then
            local wx = WG.x[k]
            local d = x - wx
            if (wx - V.camX) * d > 0 and (d > 60 or d < -60) and WG.lvl[k] - 2 < lvl then lvl = WG.lvl[k] - 2 end
        end
    end
    return lvl
end

-- Gives the world one stage's look: its sky, its ground, its walls and roof.
local function applyStage(i)
    local Z = Art.Stages[i] or Art.Stages[1]
    V.stage, STAGE = i, Z
    for k, tile in ipairs(V.itinerary) do
        tile:SetAlpha(k == i and 1 or .30)
        tile.stripe:SetAlpha(k == i and 1 or .34)
    end
    V.itinerary.spark:SetPoint("CENTER", V.itinerary[i].stripe)
    V.stageGen = V.stageGen + 1
    V.sky:SetTexture(Z.sky, "CLAMP", "CLAMP")
    V.skyFill:SetColorTexture(Z.skyTop[1], Z.skyTop[2], Z.skyTop[3], 1)
    if Z.keep then V.keep:SetTexture(Z.keep, "CLAMP", "CLAMP") end
    if Z.city then V.city:SetTexture(Z.city, "CLAMP", "CLAMP") end
    V.keep:SetShown(Z.keep ~= nil)
    V.city:SetShown(Z.city ~= nil)
    local h = Z.haze
    if not Z.hazeLow then
        Z.hazeLow, Z.hazeHigh = { h[1], h[2], h[3], 0 }, { h[1], h[2], h[3], Z.hazeA }
    end
    -- the distance melts into the haze: a band over the far ground, and over the far roof in a tunnel
    if not Art.Grad(V.haze, "VERTICAL", Z.hazeLow, Z.hazeHigh) then V.haze:SetVertexColor(h[1], h[2], h[3], Z.hazeA * 0.4) end
    if not Art.Grad(V.hazeUp, "VERTICAL", Z.hazeHigh, Z.hazeLow) then V.hazeUp:SetVertexColor(h[1], h[2], h[3], Z.hazeA * 0.4) end
    V.hazeUp:SetShown(Z.roof ~= nil)
    -- A far row squeezes a long stretch of ground into a few pixels, and a sharp texture would
    -- swarm there, so the further rows are given softer copies of it.
    local deck = Z.deck ~= nil
    for r = 1, NROW do
        local t = V.rows[r]
        local s = (HY - (r - 1) * ROW_H + 14) / CAM_H
        t:SetTexture(s >= 0.72 and Z.ground or (s >= 0.36 and Z.groundMid or Z.groundFar), "CLAMP", "REPEAT", "TRILINEAR")
        if not deck then
            t:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", -24, (r - 1) * ROW_H - 14)
            t:SetWidth(W + 48)
        end
        local sea = V.sea[r]
        if Z.sea then sea:SetTexture(s >= 0.36 and Z.sea or Z.seaFar, "CLAMP", "REPEAT", "TRILINEAR") end
        sea:SetShown(Z.sea ~= nil)
    end
    for r = 1, NROOF do
        local t = V.roof[r]
        local s = (3 + r * ROW_H) / (Art.TOP - CAM_H)
        if Z.roof then t:SetTexture(s >= 0.36 and Z.roof or Z.roofFar, "CLAMP", "REPEAT", "TRILINEAR") end
        t:SetShown(Z.roof ~= nil)
    end
    for n = 1, NBLD do
        for side = 1, 2 do
            local a, b = (side == 1 and V.bldL or V.bldR)[n], (side == 1 and V.endL or V.endR)[n]
            if Z.wall then
                a:SetTexture(Z.wall.file, "CLAMP", "CLAMP", "TRILINEAR")
                b:SetTexture(Z.wall.ends, "CLAMP", "CLAMP", "TRILINEAR")
            end
            a.on, b.on = false, false
            a:Hide()
            b:Hide()
        end
    end
    V.bldL.first, V.bldR.first = nil, nil
    local d = Z.dust
    for n = 1, NMOTE do V.mote[n]:SetVertexColor(d[1], d[2], d[3]) end
end

-- The ground: thin rows from the bottom of the field up to the horizon. Each row lies at one
-- depth, so it shows one thin slice of the ground texture: wider the further away it is, and
-- sliding towards you as you run. The corners are given separately, so that lines along the
-- way (rails, lane marks) run straight through from row to row. The texture repeats along the way.
local function drawGround(dist)
    local F, camH, camX = V.F, V.camH, V.camX
    local deck = STAGE.deck
    local GW = deck and deck.half * 2 or 720
    local off = dist * PXU
    local xl, xr = -24 - CX, W + 24 - CX
    for r = 1, NROW do
        local t = V.rows[r]
        local y0 = (r - 1) * ROW_H - 14
        local s0, s1 = (HY - y0) / camH, (HY - y0 - ROW_H) / camH
        if s1 < 0.012 then
            if t.on ~= false then
                t.on = false
                t:Hide()
                V.sea[r]:SetAlpha(0)
            end
        else
            if t.on ~= true then
                t.on = true
                t:Show()
                V.sea[r]:SetAlpha(1)
            end
            local z0, z1 = (F / s0 - F) * PXU + off, (F / s1 - F) * PXU + off
            local v0, v1 = z0 / 256, z1 / 256
            local whole = floor(v0)
            v0, v1 = v0 - whole, v1 - whole
            if v1 - v0 > 0.75 then v1 = v0 + 0.75 end
            if deck then
                local half = deck.half
                local left = (-half - camX) * s0
                t:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", CX + left, y0)
                t:SetWidth(2 * half * s0)
                local k = s0 / s1
                local ua, ub = 0.5 + (camX + (-half - camX) * k) / GW, 0.5 + (camX + (half - camX) * k) / GW
                t:SetTexCoord(ua, v1, 0, v0, ub, v1, 1, v0)
                -- the sea below: the same trick with its own texture, drifting more slowly
                local w0, w1 = z0 / 640, z1 / 640
                whole = floor(w0)
                w0, w1 = w0 - whole, w1 - whole
                if w1 - w0 > 0.75 then w1 = w0 + 0.75 end
                V.sea[r]:SetTexCoord(0.5 + (camX + xl / s1) / 1500, w1, 0.5 + (camX + xl / s0) / 1500, w0,
                    0.5 + (camX + xr / s1) / 1500, w1, 0.5 + (camX + xr / s0) / 1500, w0)
            else
                t:SetTexCoord(0.5 + (camX + xl / s1) / GW, v1, 0.5 + (camX + xl / s0) / GW, v0,
                    0.5 + (camX + xr / s1) / GW, v1, 0.5 + (camX + xr / s0) / GW, v0)
            end
        end
    end
    -- in a tunnel, the roof is the same thing upside down
    if STAGE.roof then
        local up = Art.TOP - camH
        for r = 1, NROOF do
            local t = V.roof[r]
            local y0 = HY + 3 + (r - 1) * ROW_H
            local s0, s1 = (y0 - HY) / up, (y0 + ROW_H - HY) / up
            local v0, v1 = ((F / s0 - F) * PXU + off) / 256, ((F / s1 - F) * PXU + off) / 256
            local whole = floor(v1)
            v0, v1 = v0 - whole, v1 - whole
            if v0 - v1 > 0.75 then v0 = v1 + 0.75 end
            t:SetTexCoord(0.5 + (camX + xl / s1) / 760, v1, 0.5 + (camX + xl / s0) / 760, v0,
                0.5 + (camX + xr / s1) / 760, v1, 0.5 + (camX + xr / s0) / 760, v0)
        end
    end
end

-- The sides of the street are rows of houses, each two pictures. Its end wall faces you, so it is
-- simply drawn at its size for its distance. Its front runs away from you, and is painted that
-- way: full height at the near end, drawn in towards the horizon at the far end. Whatever part of
-- that painting is shown, its foot and roof lie along the true lines of the street; so a house a
-- long way off, whose front hardly narrows from one end to the other, is shown a narrow cut from
-- the middle of the painting, and the cut widens to the whole of it as the house comes close.
-- Houses differ in length, stand a little forward or back, and have alleys between them. The
-- nearest is drawn last. Which house stands where goes with its place along the street.
local function hideWall(t)
    if t.on then
        t.on = false
        t:Hide()
    end
end
local function showWall(t, a)
    if t.a ~= a then
        t.a = a
        t:SetAlpha(a)
    end
    if not t.on then
        t.on = true
        t:Show()
    end
end
local function drawSide(dist, gate, sg, fronts, ends, shift)
    local F, camH, camX = V.F, V.camH, V.camX
    local sFar = F / (F + Z_VIS)
    local wall = STAGE.wall
    -- A house keeps its height when the eye rises (in a tunnel that is the height of the roof). Its
    -- front is painted as seen from where the eye usually is, so from higher up the far end of the
    -- painting is pushed up by as much as the street's lines have risen there.
    local tall = wall.h
    local lift = (1 - BLD_RB) * (camH - CAM_H) / tall
    local cw = 1 / wall.n
    -- the first house not yet wholly behind the eye
    local q = dist + shift - F + 12
    local b = floor(q / ROW_LEN)
    local r = q - b * ROW_LEN
    local i = 1
    while i <= NROWS and ROW[i].at + ROW[i].len <= r do i = i + 1 end
    if i > NROWS then b, i = b + 1, 1 end
    local first = b * NROWS + i - 1
    if fronts.first ~= first then
        fronts.first = first
        for j = 1, NBLD do
            local n = first + j - 1
            local u = (ROW[n % NROWS + 1].var + (sg > 0 and 3 or 0) + floor(n / NROWS) * 3) % wall.n * cw
            ends[j].u, fronts[j].u = u, u
            if sg < 0 then ends[j]:SetTexCoord(u + cw - 0.002, u + 0.002, 0, 1) else ends[j]:SetTexCoord(u + 0.002, u + cw - 0.002, 0, 1) end
        end
    end
    local corner, away = sg < 0 and "BOTTOMLEFT" or "BOTTOMRIGHT", sg < 0 and "BOTTOMRIGHT" or "BOTTOMLEFT"
    for j = 1, NBLD do
        local n = first + j - 1
        local e = ROW[n % NROWS + 1]
        local z1 = floor(n / NROWS) * ROW_LEN + e.at - shift - dist
        local d1 = F + z1
        local front, back = fronts[j], ends[j]
        local s1 = F / d1
        local a = (s1 - sFar) * 8
        -- a house going past the eye fades out rather than fill the picture
        local near = (d1 - 14) / 8
        if near < a then a = near end
        if a > 1 then a = 1 end
        if a <= 0.01 or z1 > Z_VIS or z1 > gate then
            hideWall(front)
            hideWall(back)
        else
            local wx = WALL_X + e.back - sg * camX
            local x = CX + sg * wx * s1
            back:SetPoint(away, world, "BOTTOMLEFT", x, HY - camH * s1)
            back:SetSize(END_W * s1, tall * s1)
            showWall(back, a)
            local rho = d1 / (d1 + e.len)
            local big, u0, u1 = s1, 0, 1
            if rho >= BLD_RB then
                local ca = BLD_K * (1 + 1 / rho) / (1 + 2 * BLD_K)
                big = s1 / ca
                u0, u1 = (1 - ca) / (1 - BLD_RB), (1 - rho * ca) / (1 - BLD_RB)
            end
            front:SetPoint(corner, world, "BOTTOMLEFT", x, HY - camH * big)
            front:SetSize(wx * s1 * (1 - rho) + 0.5, tall * big)
            local u = front.u
            local v0, v1 = u0 * lift, u1 * lift
            u0, u1 = u + 0.002 + u0 * (cw - 0.004), u + 0.002 + u1 * (cw - 0.004)
            if sg < 0 then
                front:SetTexCoord(u0, v0, u0, 1 + v0, u1, v1, u1, 1 + v1)
            else
                front:SetTexCoord(u1, v1, u1, 1 + v1, u0, v0, u0, 1 + v0)
            end
            showWall(front, a)
        end
    end
end
local function drawWalls(dist, gate)
    drawSide(dist, gate, -1, V.bldL, V.endL, 0)
    drawSide(dist, gate, 1, V.bldR, V.endR, 13.5)
end

-- things standing beside the way, and whatever hangs in the air
local function drawScenery(dist, clock, gate, base)
    local F, camH, camX = V.F, V.camH, V.camX
    local sFar = F / (F + Z_VIS)
    local gen = V.stageGen
    -- on the pavement, clear of the lanes and of the house fronts
    local edge = STAGE.deck and (STAGE.deck.half - 8) or (WALL_X - 66)
    local k0 = ceil((dist - 9) / PROP_GAP)
    for j = 0, NPROP - 1 do
        local k = k0 + j
        local f = V.prop[k % NPROP + 1]
        local pos = k * PROP_GAP
        local s = F / (F + pos - dist)
        if f.idx ~= k or f.gen ~= gen then
            f.idx, f.gen = k, gen
            local which = STAGE.propOrder[(k * 7 + floor(k / 4) * 3) % 16 + 1]
            local tpl = which and STAGE.props[which] or nil
            f.has = tpl ~= nil
            if tpl and f.tpl ~= tpl then Art.Dress(f, tpl) end
            f.side = (k % 2 == 0 and 1 or -1) * edge
        end
        if s < sFar or not f.has or abs(pos - gate) < 30 then
            shown(f, false)
        else
            place(f, s, CX + (f.side - camX) * s, HY - camH * s)
            level(f, base + depth(pos - dist))
            local a = (s - sFar) * 10
            if (1.75 - s) * 2.5 < a then a = (1.75 - s) * 2.5 end
            fog(f, a)
            shown(f, true)
        end
    end
    -- strings of pennants across the street
    k0 = ceil((dist - 14) / 78)
    for j = 0, 1 do
        local k = k0 + j
        local f = V.bunt[k % 2 + 1]
        local z = k * 78 + 31 - dist
        local s = F / (F + z)
        if not STAGE.bunting or s < sFar or abs(z + dist - gate) < 40 then
            shown(f, false)
        else
            place(f, s, CX - camX * s, HY - camH * s + 262 * s)
            level(f, base + depth(z))
            local a = (s - sFar) * 8
            if (1.6 - s) * 3 < a then a = (1.6 - s) * 3 end
            fog(f, a)
            shown(f, true)
        end
    end
    local rise = clock * STAGE.rise
    k0 = ceil((dist - 5) / MOTE_GAP)
    for j = 0, NMOTE - 1 do
        local k = k0 + j
        local t = V.mote[k % NMOTE + 1]
        local s = F / (F + k * MOTE_GAP - dist)
        local a = (s - sFar) * 6
        if a > 1 then a = 1 end
        local size = 4 + 9 * s
        t:SetSize(size, size)
        t:SetPoint("CENTER", world, "BOTTOMLEFT",
            CX + (((k * 53) % 97 / 48.5 - 1) * 280 - camX) * s, HY - camH * s + (10 + ((k * 29) % 83 * 3.1 + rise) % 258) * s)
        t:SetAlpha(a > 0 and a * 0.30 or 0)
    end
end

-- A ramp is built of three-cornered pieces. A texture is always an upright box, so the box is
-- laid round the piece and shown a picture of a triangle, skewed until its corners sit where the
-- piece's should; whatever of the box is left over shows the clear part of the picture. One edge
-- of a piece always lies level (from ax to bx, at ay) and its third corner is at cx, cy. The plain
-- picture has its square corner at a. A plank is cut corner to corner into a lower and an upper
-- piece, each with its own half of the plank's picture.
local RAMP_U, RAMP_DU = 8 / 256, 240 / 256
local RAMP_V = { 46 / 128, 2 / 128, 94 / 128, 50 / 128, 126 / 128, 98 / 128 }
local function tri(t, band, ax, ay, bx, cx, cy)
    local wd, ht = bx - ax, cy - ay
    if wd * wd < 0.01 or ht * ht < 0.01 then
        shown(t, false)
        return
    end
    local x0, x1 = min(ax, bx, cx), max(ax, bx, cx)
    local b0, b1 = RAMP_U + RAMP_DU * (x0 - ax) / wd, RAMP_U + RAMP_DU * (x1 - ax) / wd
    local k = band == 3 and RAMP_DU or 0
    local c0, c1 = RAMP_U + k + RAMP_DU * (x0 - cx) / wd, RAMP_U + k + RAMP_DU * (x1 - cx) / wd
    local vb, vc = RAMP_V[band], RAMP_V[band + 1]
    if band == 3 then vb, vc = vc, vb end
    if ht > 0 then
        t:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", x0, ay)
        t:SetSize(x1 - x0, ht)
        t:SetTexCoord(c0, vc, b0, vb, c1, vc, b1, vb)
    else
        t:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", x0, cy)
        t:SetSize(x1 - x0, -ht)
        t:SetTexCoord(b0, vb, c0, vc, b1, vb, c1, vc)
    end
    shown(t, true)
end
-- a plain four-cornered piece with a level edge below (at y1) and above (at y2): two triangles
local function slab(list, i, y1, xa1, xb1, y2, xa2, xb2)
    tri(list[i], 5, xa1, y1, xb1, xa2, y2)
    tri(list[i + 1], 5, xb2, y2, xa2, xb1, y1)
end
-- gives some of a ramp's pieces their colour, when it is not the one they have
local function tint(list, i, j, c, k, a)
    for n = i, j do
        local t = list[n]
        if t.c ~= c then
            t.c = c
            t:SetVertexColor(min(1, c[1] * k), min(1, c[2] * k), min(1, c[3] * k), a)
        end
    end
end

-- A wagon: its near end is a picture, and so are the top and the side of each of its cars.
local function drawWagons(g, dist, base)
    local F, camH, camX = V.F, V.camH, V.camX
    -- a wagon is drawn until the last of it has gone off the bottom of the picture
    local near = F * (camH - WAG_H) / 290 - F
    if near < -F * 0.72 then near = -F * 0.72 end
    local list = g.wagons
    WG.n = 0
    for i = 1, NWAG do
        local w, f = list[i], V.wag[i]
        local zn, zf = w.p1 - dist, w.p2 - dist
        if not w.on or w.hit or zn > Z_VIS or zf < near + 1 then
            shown(f, false)
        else
            local Z = Art.Stages[w.stage] or STAGE
            local look = Z.wagon
            if f.gen ~= w.gen then
                f.gen = w.gen
                if f.front.tpl ~= look.front then Art.Dress(f.front, look.front) end
                -- a ramp leads onto the top, so the end it leans on is cut off level with the top
                local p, t = look.front[1], f.front.parts[1]
                local h = w.ramp and (WAG_H - p.y) or p.h
                t:SetHeight(h)
                t:SetTexCoord(p.tc[1], p.tc[2], p.tc[4] - (p.tc[4] - p.tc[3]) * h / p.h, p.tc[4])
            end
            local u0, u1 = look.tile / 4 + 0.006, (look.tile + 1) / 4 - 0.006
            local frontOn = zn > near
            if zn < near then zn = near end
            if zf > Z_VIS then zf = Z_VIS end
            local sn, sf = F / (F + zn), F / (F + zf)
            local lx = w.lane * LANE_W - camX
            -- the wagon's own frame (its shadow) lies at the depth of its far end; each car is drawn
            -- at the depth of its own far end, so a wagon beside it is ordered car by car
            local lvl = base + depth(w.p2 - dist)
            level(f, lvl)
            local frontLvl = lvl + 1
            -- Its cars, one after another. The top of a car is one picture, painted as it looks from
            -- straight behind and pushed over to one side as far as the car is from the eye's line;
            -- the side facing the eye is another, painted running away from you like a wall.
            local up = camH - WAG_H
            local e = (lx - WAG_W / 2 > 3) and (lx - WAG_W / 2) or ((lx + WAG_W / 2 < -3) and (lx + WAG_W / 2) or nil)
            local tile = look.tile * 0.25
            local long = w.p2 - w.p1 - 0.01
            for c = 1, 3 do
                local top, side, shade = f.tops[c], f.sides[c], f.shades[c]
                local za = w.p1 + (c - 1) * R.CAR_L - dist
                local zb = za + R.CAR_L
                local carLvl = base + depth(min(zb, w.p2 - dist))
                level(f.cars[c], carLvl)
                if c == 1 then frontLvl = carLvl + 1 end
                if (c - 1) * R.CAR_L <= long and za <= Z_VIS then
                    local k = WG.n + 1
                    WG.n, WG.z1[k], WG.z2[k], WG.x[k], WG.lvl[k] = k, za, min(zb, w.p2 - dist), w.lane * LANE_W, carLvl - base
                end
                if (c - 1) * R.CAR_L > long or zb < near + 0.5 or za > Z_VIS then
                    shown(top, false)
                    shown(side, false)
                    shown(shade, false)
                else
                    if za < near then za = near end
                    local sa, sb = F / (F + za), F / (F + zb)
                    local part = (1 - sb / sa) / (1 - CAR_RB)
                    if part > 1 then part = 1 end
                    do
                        -- its shadow on the ground: the same shape, lower and a little wider
                        local wd = TOP_W * 1.22 * sa
                        local d = lx * (sb - sa)
                        local lo, hi = d < 0 and d or 0, d > 0 and d or 0
                        shade:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", CX + lx * sa - wd / 2 + lo, HY - camH * sa)
                        shade:SetSize(wd + hi - lo, camH * (sa - sb) + 0.5)
                        local v1 = tile + 0.248
                        shade:SetTexCoord((lo - d) / wd, v1 - part * 0.246, lo / wd, v1, 1 + (hi - d) / wd, v1 - part * 0.246, 1 + hi / wd, v1)
                        shown(shade, true)
                    end
                    if up > 6 then
                        local wd = TOP_W * sa
                        local d = lx * (sb - sa)
                        local lo, hi = d < 0 and d or 0, d > 0 and d or 0
                        top:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", CX + lx * sa - wd / 2 + lo, HY - up * sa)
                        top:SetSize(wd + hi - lo, up * (sa - sb) + 0.5)
                        local v1 = tile + 0.248
                        local v0 = v1 - part * 0.246
                        top:SetTexCoord((lo - d) / wd, v0, lo / wd, v1, 1 + (hi - d) / wd, v0, 1 + hi / wd, v1)
                        shown(top, true)
                    else
                        shown(top, false)
                    end
                    if e then
                        local left = e < 0
                        if side.left ~= left then
                            side.left = left
                            side:ClearAllPoints()
                        end
                        local u0 = tile + 0.002
                        local u1 = u0 + part * 0.246
                        -- painted as seen from where the eye usually is: from higher up its far end
                        -- is pushed up, and the box made that much taller to hold it
                        local push = part * (1 - CAR_RB) * (camH - CAM_H) / SIDE_H
                        side:SetSize((left and -e or e) * (sa - sb) + 0.5, SIDE_H * sa * (1 + push))
                        if left then
                            side:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", CX + e * sa, HY - camH * sa)
                            side:SetTexCoord(u0, -push, u0, 1, u1, 0, u1, 1 + push)
                        else
                            side:SetPoint("BOTTOMRIGHT", world, "BOTTOMLEFT", CX + e * sa, HY - camH * sa)
                            side:SetTexCoord(u1, 0, u1, 1 + push, u0, -push, u0, 1)
                        end
                        shown(side, true)
                    else
                        shown(side, false)
                    end
                end
            end
            -- The ramp up to it: a wedge of planks leaning on the near end. From below: its shadow,
            -- the side of it that faces the eye, the thick end of its foot, and the planks.
            local ramp = f.ramps
            local za = w.p1 - R.RAMP_L - dist
            local step, rise = (zn - za) / NPLANK, (WAG_H - RAMP_LIP) / NPLANK
            local first = 1
            while first <= NPLANK and za + (first - 1) * step < near do first = first + 1 end
            local rampOn = w.ramp and frontOn and first <= NPLANK
            if rampOn then
                local c = look.ramp
                local xl, xr = lx - RAMP_W / 2, lx + RAMP_W / 2
                if ramp.c ~= c then
                    ramp.c = c
                    tint(ramp, 3, 8, c, 0.62, 1)
                    tint(ramp, 9, 9, c, 1.02, 1)
                    for r = 1, NPLANK do tint(ramp, 8 + 2 * r, 9 + 2 * r, c, r % 2 == 0 and 1.42 or 1.32, 1) end
                end
                -- the planks; one that has gone off the bottom of the picture is left out whole
                local sC = F / (F + za + (first - 1) * step)
                local hC = RAMP_LIP + (first - 1) * rise
                local s1, y1 = sC, HY - (camH - hC) * sC
                for r = 1, NPLANK do
                    local lower, upper = ramp[8 + 2 * r], ramp[9 + 2 * r]
                    if r < first then
                        shown(lower, false)
                        shown(upper, false)
                    else
                        local s2 = F / (F + za + r * step)
                        local y2 = HY - (camH - RAMP_LIP - r * rise) * s2
                        tri(lower, 1, CX + xl * s1, y1, CX + xr * s1, CX + xl * s2, y2)
                        tri(upper, 3, CX + xl * s2, y2, CX + xr * s2, CX + xr * s1, y1)
                        s1, y1 = s2, y2
                    end
                end
                -- now s1 and y1 are those of the top edge, where it meets the wagon's top
                local gc, gf = HY - camH * sC, HY - camH * s1
                local hc = HY - (camH - hC) * sC
                slab(ramp, 1, gc, CX + (lx - RAMP_W * 0.62) * sC, CX + (lx + RAMP_W * 0.62) * sC,
                    gf, CX + (lx - RAMP_W * 0.62) * s1, CX + (lx + RAMP_W * 0.62) * s1)
                -- The side is upright, with an upright edge at each end, the foot of it along the
                -- ground and the top of it along the planks. It is cut level at the two corners
                -- between, which makes three pieces with level edges.
                local ex = (xl > 3) and xl or ((xr < -3) and xr or nil)
                if ex then
                    local xc, xf = CX + ex * sC, CX + ex * s1
                    local m1, m2 = min(hc, gf), max(hc, gf)
                    local n1 = m1 <= hc and xc or xc + (xf - xc) * (m1 - hc) / (y1 - hc)
                    local n2 = m2 <= hc and xc or xc + (xf - xc) * (m2 - hc) / (y1 - hc)
                    local f1 = m1 >= gf and xf or xc + (xf - xc) * (m1 - gc) / (gf - gc)
                    local f2 = m2 >= gf and xf or xc + (xf - xc) * (m2 - gc) / (gf - gc)
                    slab(ramp, 3, gc, xc, xc, m1, f1, n1)
                    slab(ramp, 5, m1, f1, n1, m2, f2, n2)
                    slab(ramp, 7, m2, f2, n2, y1, xf, xf)
                else
                    for n = 3, 8 do shown(ramp[n], false) end
                end
                local lip = ramp[9]
                if first == 1 then
                    lip:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", CX + xl * sC, gc)
                    lip:SetSize(RAMP_W * sC, hc - gc)
                    shown(lip, true)
                else
                    shown(lip, false)
                end
            elseif ramp.on ~= false then
                for n = 1, #ramp do shown(ramp[n], false) end
            end
            ramp.on = rampOn
            level(f.front, frontLvl)
            level(f.rampF, frontLvl + 1)
            shown(f.front, frontOn)
            if frontOn then place(f.front, sn, CX + lx * sn, HY - camH * sn) end
            local a = (sn - F / (F + Z_VIS)) * 12
            local gone = 1 + (w.p2 - dist + 3) / 8
            if gone < a then a = gone end
            fog(f, a)
            shown(f, true)
        end
    end
end

local function drawObs(g, dist, clock, base)
    local F, camH, camX = V.F, V.camH, V.camX
    local sFar = F / (F + Z_VIS)
    local list = g.obs
    for i = 1, NOBS do
        local o, f = list[i], V.obs[i]
        local z = o.pos - dist
        if not o.on or z > Z_VIS or z < R.Z_GONE or (o.done and o.kind == "low") then
            shown(f, false)
        else
            if f.gen ~= o.gen then
                f.gen = o.gen
                local set = (Art.Stages[o.stage] or STAGE).obs
                local tpl = set[o.kind .. o.var] or set[o.kind .. "1"]
                if f.tpl ~= tpl then Art.Dress(f, tpl) end
            end
            local s = F / (F + z)
            level(f, base + behind(z, o.lane * LANE_W, 0, depth(z)))
            place(f, s, CX + (o.lane * LANE_W - camX) * s, HY - camH * s)
            -- once past you it thins out, so that it never stands between you and the picture
            local a = (s - sFar) * 12
            if 1 + (z + 1.5) / 5 < a then a = 1 + (z + 1.5) / 5 end
            fog(f, a)
            shown(f, true)
        end
    end
    -- the gate into the next stage
    local f = V.gate
    local z = V.gateAt - dist
    if z > Z_VIS or z < -F * 0.3 then
        shown(f, false)
    else
        local s = F / (F + z)
        level(f, base + depth(z))
        place(f, s, CX - camX * s, HY - camH * s)
        fog(f, (s - sFar) * 8)
        shown(f, true)
    end
end

local function hideItem(v)
    if v.on then
        v.on = false
        v.t:Hide()
    end
end
local function drawItems(g, dist, x, y, clock, base)
    local F, camH, camX = V.F, V.camH, V.camX
    local sFar = F / (F + Z_VIS)
    local list = g.items
    local pull = g.magnet > 0 and g.state == "play"
    local mid = y + R.MID
    local gate = V.gateAt
    local turn = clock * 11
    for i = 1, NITEM do
        local it, v = list[i], V.it[i]
        local z = it.pos - dist
        if not it.on or z > Z_VIS or it.pos > gate then
            hideItem(v)
        else
            local kind = it.kind
            if v.gen ~= it.gen or not v.on then
                v.gen, v.on, v.cell = it.gen, true, -1
                v.t:Show()
            end
            local lane, h = it.lane, it.h
            if kind == 2 and g.fly > 0 then h = R.FLY_H + R.MID end
            if pull and kind == 1 and z < R.MAG_Z then
                local w = 1 - z / R.MAG_Z
                if w > 1 then w = 1 end
                w = w * w
                lane, h = lane + (x - lane) * w, h + (mid - h) * w
            end
            local s = F / (F + z)
            level(v.f, base + behind(z, lane * LANE_W, h, depth(z)) + 1)
            local a = (s - sFar) * 12
            if a > 1 then a = 1 end
            if z < 0 then a = a * (1 + z / 4) end
            if a < 0 then a = 0 end
            local sx, sy = CX + (lane * LANE_W - camX) * s, HY - camH * s + h * s
            local t = v.t
            local size
            if kind == 1 then
                -- coins turn, each a little out of step with the next
                local c = floor(turn + it.pos * 0.35) % 8
                if v.cell ~= c then
                    v.cell = c
                    Art.ItemCell(t, c, 0)
                end
                size = 30 * s
            elseif kind == 2 then
                if v.cell ~= 22 then
                    v.cell = 22
                    t:SetTexture(Art.SAPPHIRE, nil, nil, "TRILINEAR")
                    t:SetTexCoord(0, 1, 0, 1)
                end
                size = (62 + 3 * sin(clock * 6)) * s
                sy = sy + 5 * sin(clock * 3) * s
            else
                if v.cell ~= kind + 20 then
                    v.cell = kind + 20
                    Art.ItemCell(t, kind - 3, 1)
                end
                sy = sy + sin(clock * 3 + i) * 4 * s
                size = (58 + 5 * sin(clock * 6 + i)) * s
            end
            t:SetSize(size, size)
            t:SetPoint("CENTER", world, "BOTTOMLEFT", sx, sy)
            if v.itemAlpha ~= a then v.itemAlpha = a t:SetAlpha(a) end
        end
    end
end

-- Spectators: a model each, set by depth among everything else
local function drawActors(g, dist, base)
    local F, camH, camX = V.F, V.camH, V.camX
    local sFar = F / (F + Z_VIS)
    local list = g.actors or {}
    for i = 1, #V.act do
        local a, f = list[i], V.act[i]
        local z = a and a.on and (a.pos - dist)
        if not z or z > Z_VIS or z < -8 then
            shown(f, false)
        else
            local look = ACTOR[a.kind] or ACTOR.murloc
            if f.gen ~= a.gen or f.kind ~= a.kind then
                f.gen, f.kind = a.gen, a.kind
                pcall(f.SetDisplayInfo, f, look.id)
                f.face = nil
            end
            -- which way it faces: at you, away from you, or the way it is crossing
            local face = look.face
            if a.side > 0.05 then face = math.pi / 2 elseif a.side < -0.05 then face = -math.pi / 2 end
            if f.face ~= face then
                f.face = face
                f:SetFacing(face)
                if f.SetAnimation then pcall(f.SetAnimation, f, 5) end
            end
            local s = F / (F + z)
            level(f, base + depth(z))
            f:SetSize(look.w * s, look.h * s)
            f:ClearAllPoints()
            f:SetPoint("BOTTOM", world, "BOTTOMLEFT", CX + (a.lane * LANE_W - camX) * s, HY - camH * s)
            local al = (s - sFar) * 12
            if z < 0 then al = al * (1 + z / 6) end
            fog(f, al)
            shown(f, true)
        end
    end
end

-- the runner, the shadow under them, and whoever is on their heels
local function capture(g)
    local path = g.track
    local i = floor((g.dist-g.start)*.5)+1
    if i == path.last or i > R.STAGE_LEN/2+1 then return end
    path.last, path.x[i], path.y[i] = i, g.x, g.y
    path.mode[i] = g.fly > 0 and "fly" or (g.roll > 0 or g.slam) and "roll" or g.air and "air" or "run"
    path.rise[i] = (g.fly > 0 or g.vy > 0) and 1 or -1
end

local function drawEcho(g, clock, base)
    local h, path = V.echo, g.echo
    if g.state ~= "play" or not path then
        if h.frame:IsShown() then h.frame:Hide() end
        return
    end
    local lead = 12
    local step = (g.dist-g.start+lead)*.5
    local i = floor(step)+1
    local a = step - floor(step)
    if i >= path.last then
        if h.frame:IsShown() then h.frame:Hide() end
        return
    end
    local x = path.x[i] + (path.x[i+1]-path.x[i])*a
    local y = path.y[i] + (path.y[i+1]-path.y[i])*a
    local s = V.F / (V.F+lead)
    level(h.frame,base+depth(lead))
    place(h.frame,s,CX+(x*LANE_W-V.camX)*s,HY+(y-V.camH)*s)
    h.mode,h.rise,h.phase = path.mode[i],path.rise[i],V.stride
    h.spin,h.flap = Games.Motion() and -clock*17 or 0,clock*11
    Hero.Pose(h)
    h.frame:SetAlpha(min(.50, .22+abs(x-g.x)*.5+abs(g.y-y)*.005, (path.last-i)*.1))
    if not h.frame:IsShown() then h.frame:Show() end
end

local function drawHero(g, x, y, dt, clock, base)
    local camH, camX = V.camH, V.camX
    local h = V.hero
    local play = g.state == "play"
    local sx, ground = CX + (x * LANE_W - camX), HY - camH
    local sy = ground + y
    V.px, V.py = sx, sy
    local dead = g.state == "dying" or g.state == "over"
    local caught = dead and g.cause ~= nil
    if dead and not caught and not g.cleared then
        -- knocked flat: up, over and down
        V.fallV = V.fallV - 1500 * dt
        V.fallY = max(-y, V.fallY + V.fallV * dt)
        if V.fallY > -y or V.fallV > 0 then V.tumble = V.tumble + (V.spinDir or 1) * 9 * dt end
        sy = sy + V.fallY
    end
    h.frame:SetPoint("BOTTOM", world, "BOTTOMLEFT", sx, sy)
    level(V.items, base + depth(0))
    level(h.frame, base + depth(0) + 1)

    V.stride = V.stride + dt * (play and (7.5 + g.speed * 0.13) or 2.2)
    V.squash = V.squash * (1 - min(1, dt * 9))
    V.reel = V.reel * (1 - min(1, dt * 3.2))
    local want = dead and 0 or (x - g.lane) * 0.22
    V.lean = V.lean + (want - V.lean) * min(1, dt * 16)
    if g.state == "ready" then
        h.mode = "idle"
    elseif dead then
        h.mode = caught and "reel" or "air"
    elseif g.fly > 0 then
        h.mode = "fly"
    elseif g.roll > 0 or g.slam then
        h.mode = "roll"
    elseif g.air then
        h.mode = "air"
    elseif V.reel > 0.45 then
        h.mode = "reel"
    else
        h.mode = "run"
    end
    h.phase, h.rise, h.squash = V.stride, (g.vy > 0 or g.fly > 0) and 1 or -1, V.squash
    h.lean = (dead and not caught) and V.tumble or floor(V.lean * 300 + 0.5) / 300
    h.spin, h.flap = Games.Motion() and -clock * 17 or 0, clock * 11
    Hero.Pose(h)
    -- The ward stays on the runner, even when the next gems refill the HUD.
    -- Collapse it for a roll so it never suggests a taller collision box.
    local protected = play and (g.shield or (g.invul > 0 and g.fly <= 0))
    local ward = V.ward
    shown(ward, protected)
    if protected then
        local compact = h.mode == "roll"
        if ward.compact ~= compact then
            ward.compact = compact
            local size = compact and 78 or 122
            ward:SetSize(size,size)
            ward:SetPoint("CENTER",h.frame,"BOTTOM",0,compact and 26 or 48)
        end
        local brightness = g.shield and .95 or .54 * min(1,g.invul*2)
        if ward.opacity ~= brightness then ward.opacity = brightness; ward:SetAlpha(brightness) end
    end
    -- changing lanes leaves a few fading shapes of you behind
    if V.trailT > 0 then
        V.trailT, V.ghostT = V.trailT - dt, V.ghostT - dt
        if V.ghostT <= 0 and play and dt > 0 then
            V.ghostT = 0.034
            local gh = V.ghosts[V.ghostN]
            V.ghostN = V.ghostN % NGHOST + 1
            gh.life, gh.x, gh.y = 0.2, sx, sy
            Hero.Cell(gh.t, h.cell or 0)
            gh.t:Show()
        end
    end
    for i = 1, NGHOST do
        local gh = V.ghosts[i]
        if gh.life > 0 then
            gh.life = gh.life - dt
            if gh.life <= 0 then
                gh.t:Hide()
            else
                gh.t:SetAlpha(gh.life * 1.7)
                gh.t:SetPoint("BOTTOM", world, "BOTTOMLEFT", gh.x, gh.y - Hero.FOOT)
            end
        end
    end
    local blink = play and g.invul > 0 and g.fly <= 0
    if blink then
        h.frame:SetAlpha(Games.Motion() and (0.82 + 0.16 * sin(clock * 19)) or 0.84)
        V.blink = true
    elseif V.blink then
        V.blink = false
        h.frame:SetAlpha(1)
    end

    local lift = y - g.floor
    if lift < 0 then lift = 0 end
    V.shadow:SetPoint("CENTER", world, "BOTTOMLEFT", sx, ground + g.floor + 2)
    V.shadow:SetSize(max(30, 84 - lift * 0.24), max(12, 40 - lift * 0.12))
    V.shadow:SetAlpha(max(0.2, 0.85 - lift * 0.0034))
    local mark = V.footing
    local focus
    if play then
        if g.shield then focus = 2
        elseif g.chase > 0 then focus = 1
        elseif lift > 4 or abs(x - g.lane) > .04 then focus = 3 end
    end
    if focus ~= mark.focus then
        mark.focus = focus
        mark:SetShown(focus ~= nil)
        if focus == 1 then mark:SetVertexColor(1,.31,.12)
        elseif focus == 2 then mark:SetVertexColor(.22,.86,1)
        elseif focus then mark:SetVertexColor(1,.89,.48) end
    end
    if focus then
        mark:SetPoint("CENTER", world, "BOTTOMLEFT", sx, max(14, ground + g.floor + 2))
    end
    local springy = play and g.boots > 0
    if V.bootsOn ~= springy then
        V.bootsOn = springy
        V.bootGlow:SetShown(springy)
    end
    if springy then
        V.bootGlow:SetPoint("CENTER", world, "BOTTOMLEFT", sx, sy + 6)
        V.bootGlow:SetAlpha(Games.Motion() and g.boots < 2 and (0.45 + 0.35 * sin(clock * 20)) or 0.8)
    end

    -- the chaser comes up from behind when you stumble and falls back if you keep your feet
    local near = (play and g.chase > 0 or caught) and 1 or 0
    V.chaseK = V.chaseK + (near - V.chaseK) * min(1, dt * (near > V.chaseK and 5 or 1.6))
    V.chaseX = V.chaseX + (x * LANE_W - V.chaseX) * min(1, dt * 5)
    local k = V.chaseK
    local c = V.chaser
    if k < 0.02 or g.state == "ready" then
        shown(c.frame, false)
    else
        local z = caught and -3.4 * (1 - min(1, g.deadT * 3)) - 0.6 or -8 + 3.6 * k
        local s = V.F / (V.F + z)
        local off = caught and -30 * (1 - min(1, g.deadT * 3)) - 14 or -68
        level(c.frame, base + depth(z) + 1)
        c.frame:SetScale(s * 1.1)
        c.frame:SetPoint("BOTTOM", world, "BOTTOMLEFT", (CX + (V.chaseX + off - camX) * s) / (s * 1.1), (HY - camH * s - (1 - k) * 120) / (s * 1.1))
        Hero.PoseChaser(c, STAGE.chaser, V.stride + 1.7)
        shown(c.frame, true)
    end
end

-- what you are carrying, in one corner, and what your points are multiplied by, in the other
-- Just one sign, over the nearest hazard on the lane you chose. The
-- forecast is visual only. Ramped carts are safe and need no warning.
local function drawSign(g, dist)
    local t, lane = V.sign, g.lane
    if g.state ~= "play" or g.fly > 0 then shown(t, false) return end
    local z, kind = g.speed * 1.55, nil
    local safe = g.invul * g.speed
    for i = 1, NOBS do
        local o = g.obs[i]
        if o.on and not o.done and o.lane == lane then
            local d = o.pos - dist
            if d > safe and d < z then z, kind = d, o.kind end
        end
    end
    for i = 1, NWAG do
        local w = g.wagons[i]
        if w.on and not w.ramp and not w.hit and w.lane == lane then
            local d = w.p1 - dist
            if d > safe and d < z then z, kind = d, "full" end
        end
    end
    if not kind or z < 3 then shown(t, false) return end
    local s = V.F / (V.F + z)
    local h = kind == "low" and 79 or kind == "high" and 151 or 171
    if t.kind ~= kind then
        t.kind = kind
        t:SetTexture(SIGNS[kind], nil, nil, "TRILINEAR")
    end
    -- Emphasise a cue shortly before the action, without a repeating pulse.
    local untilHit = z / max(g.speed, 1)
    local lead = kind == "low" and .32 or kind == "high" and .40 or .56
    local emphasis = Games.Motion() and max(0, 1 - abs(untilHit-lead)*5) or 0
    local size = min(32, 18 + s * 18) + emphasis * 6
    t:SetSize(size, size)
    t:SetPoint("CENTER", world, "BOTTOMLEFT", CX + (lane * LANE_W - V.camX) * s,
        max(159, HY + (h - V.camH) * s + 10))
    t:SetAlpha(min(1, (g.speed * 1.55 - z) / 10, (z - 2) / 5))
    shown(t, true)
end

local function drawRoute(g, play)
    local route, guard, alert = V.route, V.guard, V.alert
    shown(route, play)
    shown(guard, play)
    local chase = play and g.chase > 0
    shown(alert, chase)
    if not play then return end
    if route.at ~= V.stage or route.practice ~= g.practice then
        route.at, route.practice = V.stage, g.practice
        route.text:SetText((g.practice and Addon.Tr("Practice") or V.stage .. "/" .. R.NSTAGE) .. "   " .. STAGE.name)
        local col = STAGE.banner
        route.line:SetColorTexture(col[1], col[2], col[3], 1)
    end
    local width = max(1, floor(184 * (g.dist % R.STAGE_LEN) / R.STAGE_LEN))
    if route.px ~= width then route.px = width route.line:SetWidth(width) end
    if g.target and not g.beaten and g.metres > g.target then
        g.beaten = true
        route.mark:SetColorTexture(.55, 1, .60, 1)
        Games.Glint(route.mark, "gold", 34)
    end
    if guard.charge ~= g.charge or guard.has ~= g.shield then
        guard.charge, guard.has = g.charge, g.shield
        guard.text:SetText(g.shield and "Shield" or "Gems")
        guard:SetEdge(.34, .73, 1, g.shield and 1 or .38)
        for i = 1, 3 do guard.gems[i]:SetAlpha((i <= g.charge or g.shield and g.charge == 0) and 1 or .27) end
    end
    if chase then
        local n = ceil(g.chase)
        if alert.n ~= n or alert.safe ~= g.shield then
            alert.n, alert.safe = n, g.shield
            alert.text:SetText((g.shield and "Chased" or "Next hit ends run") .. "   " .. n .. "s")
        end
        alert.line:SetWidth(max(1, 190 * g.chase / R.CHASE_T))
    end
end

local function drawBuffs(g)
    local play = g.state == "play"
    drawRoute(g, play)
    local at = 0
    for i = 1, 4 do
        local chip = V.buffs[i]
        local left, full = 0, 1
        if i == 1 then left, full = g.magnet, g.magnetT
        elseif i == 2 then left, full = g.dbl, g.doubleT
        elseif i == 3 then left, full = g.boots, g.bootsT
        else left, full = g.fly, max(g.flyT, g.headStart) end
        local on = play and left > 0
        if on then
            chip.bar:SetWidth(max(1, 40 * min(1, left / full)))
            if chip.at ~= at then
                chip.at = at
                chip:SetPoint("TOPLEFT", V.over, "TOPLEFT", 10, -46 - at)
            end
            at = at + 28
            if not chip.on and Games.Motion() then Games.Pop(chip, 1.25, 0.2) end
        end
        shown(chip, on)
    end
    shown(V.mult, play and g.mult > 1)
    -- coins taken one after another without a pause
    local n = (play and g.time - g.coinT <= R.STREAK_T) and g.streak or 0
    if n >= 5 and V.streakShown ~= n then
        V.streakShown = n
        V.streak.text:SetText(n)
    end
    if n >= 5 then
        local remaining = max(0, 1-(g.time-g.coinT)/R.STREAK_T)
        local width = max(1, floor(54*remaining))
        if V.streak.width ~= width then
            V.streak.width = width
            V.streak.clock:SetWidth(width)
            V.streak.clock:SetVertexColor(1,remaining < .25 and .31 or .81,.18)
        end
        local nextCoin = n % R.STREAK_N == R.STREAK_N - 1
        if nextCoin ~= V.streak.ready then
            V.streak.ready = nextCoin
            if nextCoin then Games.Glint(V.streak.text, "gold", 32) end
        end
    end
    shown(V.streak, n >= 5)
end

-- the wind in your face: faint streaks flying out from the horizon, more of them the faster you go
local function drawStreaks(g, clock)
    local fast = (g.speed - 24) / 32
    if fast > 1.5 then fast = 1.5 end
    local on = g.state == "play" and fast > 0.2 and V.canTurn and Games.Motion()
    if not on then
        if V.streaksOn then
            V.streaksOn = false
            for i = 1, NSTREAK do V.streaks[i]:Hide() end
        end
        return
    end
    V.streaksOn = true
    local rate = 1.2 + fast * 1.2
    for i = 1, NSTREAK do
        local t = V.streaks[i]
        local ph = clock * rate + i * 0.377
        local cyc = floor(ph)
        ph = ph - cyc
        if t.cyc ~= cyc then
            t.cyc = cyc
            t.ang = (i * 2.399 + cyc * 1.7) % 6.2832
            t:SetRotation(t.ang)
            t:Show()
        end
        local r = 130 + ph * ph * 290
        t:SetSize(10 + ph * 56, 1 + ph * 1.2)
        t:SetPoint("CENTER", world, "BOTTOMLEFT", CX + cos(t.ang) * r * 1.3, HY + 10 + sin(t.ang) * r * 0.8)
        t:SetAlpha(sin(ph * pi) * min(0.34, 0.08 + fast * 0.24) * (i <= 3 + fast * 7 and 1 or 0))
    end
end

local function drawFx(g, dt, dist)
    local busy = false
    for i = 1, PARTS do
        local p = V.parts[i]
        if p.on then
            p.life = p.life - dt
            if p.life <= 0 then
                p.on = false
                p.t:Hide()
            else
                busy = true
                local t = p.t
                p.vy = p.vy + p.grav * dt
                p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                local kind = p.kind
                if kind == 3 and t.SetRotation then
                    p.rot = p.rot + p.vr * dt
                    t:SetRotation(p.rot)
                end
                local k = p.life / p.max
                t:SetAlpha(p.a * (k < 0.5 and k * 2 or 1))
                if p.grow ~= 0 then
                    local s = p.size + p.grow * (1 - k)
                    t:SetSize(s, s)
                end
                t:SetPoint("CENTER", world, "BOTTOMLEFT", p.x, p.y)
            end
        end
    end
    for i = 1, #V.floats do
        local fl = V.floats[i]
        if fl.life > 0 then
            fl.life = fl.life - dt
            if fl.life <= 0 then
                fl.chip:Hide()
            else
                busy = true
                if Games.Motion() then fl.y = fl.y + 50 * dt end
                fl.chip:SetPoint("CENTER", win.field, "BOTTOMLEFT", fl.x, fl.y)
                fl.chip:SetAlpha(min(1, fl.life * 3))
            end
        end
    end
    local b = V.banner
    if b.life > 0 then
        b.life = b.life - dt
        if b.life <= 0 then
            b.chip:Hide()
        else
            busy = true
            b.chip:SetAlpha(min(1, b.life * 2.5))
        end
    end
    local ox, oy = 0, 0
    if V.shakeT > 0 then
        V.shakeT = V.shakeT - dt
        if V.shakeT <= 0 then
            V.shakeAmp = 0
        else
            busy = true
            local k = V.shakeAmp * min(1, V.shakeT / 0.3)
            ox, oy = sin(V.shakeT * 91) * k, cos(V.shakeT * 73) * k * 0.7
        end
    end
    if ox ~= V.wx or oy ~= V.wy then
        V.wx, V.wy = ox, oy
        world:SetPoint("TOPLEFT", win.field, "TOPLEFT", ox, oy)
    end
    -- the dark of the gate, and the light going out of a fall
    if V.fade > 0 then
        V.fade = max(0, V.fade - dt * 1.7)
        busy = true
    end
    local zg = V.gateAt - dist
    local dark = g.cleared and 0 or max(V.fade, zg < 9 and (1 - zg / 9) or 0)
    if dark > 1 then dark = 1 end
    if dark ~= V.darkA then
        V.darkA = dark
        V.dark:SetAlpha(dark)
    end
    local dim = (g.state == "dying" or g.state == "over") and 0.58 or 0
    if V.dimA ~= dim then
        if dt > 0 then
            local step = dt * 0.6
            if V.dimA < dim then V.dimA = min(dim, V.dimA + step) else V.dimA = max(dim, V.dimA - step * 4) end
            busy = true
        else
            V.dimA = dim
        end
        V.dim:SetAlpha(V.dimA)
    end
    return busy
end

-- where the eye is this frame: trailing the runner across the lanes, lifting a little with a
-- jump, and pulling back as the speed builds
local function camera(g, x, y, dt)
    if g.state == "ready" then
        V.camX, V.camH, V.F = MENU_X, CAM_H, CAM_F
        return
    end
    if not Games.Motion() then
        V.camX, V.camH, V.F = 0, CAM_H, CAM_F
        return
    end
    local k = dt > 0 and (1 - exp(-5.5 * dt)) or 0
    V.camX = V.camX + (x * LANE_W * 0.56 - V.camX) * k
    -- under a roof there is less room to rise
    local wantH = CAM_H + y * (STAGE.roof and 0.16 or 0.40)
    V.camH = V.camH + (wantH - V.camH) * (dt > 0 and (1 - exp(-9 * dt)) or 0)
    -- the faster you go, the closer the eye sits and the more the street rushes at you
    local fast = (g.speed - 24) / 32
    if fast > 1.5 then fast = 1.5 elseif fast < 0 then fast = 0 end
    V.F = V.F + (CAM_F - 6.5 * fast - V.F) * k * 0.5
end

-- Draws one frame. dt only moves the effects along; the run is already decided by Sim.Step.
render = function(dt)
    local g = game
    if not (win and g) then return false end
    local live = g.state == "play" or g.state == "dying"
    local blend = live and min(1, acc / SLICE) or 1
    local dist = g.pdist + (g.dist - g.pdist) * blend
    local x = g.px + (g.x - g.px) * blend
    local y = g.py + (g.y - g.py) * blend
    if live then V.clock = V.clock + dt end
    local clock = V.clock
    camera(g, x, y, dt)
    local si = g.practice or Sim.StageAt(dist)
    if si ~= V.stage then applyStage(si) end
    V.gateAt = Sim.Gate(dist)
    -- the further off, the less it shifts as you cross the street
    V.sky:SetPoint("BOTTOM", world, "BOTTOMLEFT", CX - V.camX * 0.03, HY - 4)
    if STAGE.keep then
        V.keep:SetPoint("BOTTOM", world, "BOTTOMLEFT", CX - V.camX * 0.07, HY - 5)
        V.city:SetPoint("BOTTOM", world, "BOTTOMLEFT", CX - V.camX * 0.19, HY - 7)
    end
    -- a click on the window lifts every frame in it, so the levels are counted from the world's own
    local base = world:GetFrameLevel()
    if base ~= V.objBase then
        V.objBase = base
        for i = 1, NOBS do V.obs[i].lvl = nil end
        for i = 1, NWAG do
            local f = V.wag[i]
            f.lvl, f.front.lvl, f.rampF.lvl = nil, nil, nil
            for c = 1, 3 do f.cars[c].lvl = nil end
        end
        for i = 1, NPROP do V.prop[i].lvl = nil end
        V.bunt[1].lvl, V.bunt[2].lvl = nil, nil
        for i = 1, NITEM do V.it[i].f.lvl = nil end
        V.gate.lvl, V.items.lvl, V.hero.frame.lvl, V.chaser.frame.lvl = nil, nil, nil, nil
    end
    drawGround(dist)
    if STAGE.wall then drawWalls(dist, V.gateAt - dist) end
    drawScenery(dist, clock, V.gateAt, base)
    drawWagons(g, dist, base)
    drawObs(g, dist, clock, base)
    drawItems(g, dist, x, y, clock, base)
    drawActors(g, dist, base)
    drawHero(g, x, y, dt, clock, base)
    drawEcho(g, clock, base)
    drawBuffs(g)
    drawSign(g, dist)
    drawStreaks(g, clock)
    return drawFx(g, dt, dist)
end

-- dust kicked up by running feet
local function trail(g, dt)
    V.dustT = V.dustT + dt
    if V.dustT >= 0.14 and not g.air and g.roll <= 0 then
        V.dustT = 0
        local c = STAGE.dust
        emit(2, V.px + (frand() - 0.5) * 16, V.py + 3, (frand() - 0.5) * 30, 10 + frand() * 20, 0.32, 7, 16,
            0.5 + c[1] * 0.3, 0.5 + c[2] * 0.3, 0.5 + c[3] * 0.3, 0.30, 0)
    end
end

-- One frame: catch the run up in fixed steps, then draw.
local function tick(dt)
    local g = game
    if not g then return end
    if g.state == "play" or g.state == "dying" then
        if keys then g.holdRoll = keys:Held("DOWN") or keys:Held("S") end
        if V.freeze > 0 then
            -- a knock hangs in the air for an instant
            V.freeze = V.freeze - dt
        else
            acc = acc + dt
            local n = 0
            while acc >= SLICE - 1e-9 and n < 8 do
                g.pdist, g.px, g.py = g.dist, g.x, g.y
                if g.waitSide then
                    local d = g.waitSide
                    if g.state ~= "play" or g.time > g.sideUntil or
                        not (keys:Held(d < 0 and "LEFT" or "RIGHT") or keys:Held(d < 0 and "A" or "D")) then
                        g.waitSide = nil
                    elseif not Sim.Shut(g,g.lane+d) then
                        g.waitSide = nil
                        Sim.Steer(g,d)
                    end
                end
                Sim.Step(g, SLICE)
                if g.track and g.state == "play" then capture(g) end
                acc, n = acc - SLICE, n + 1
                if Sim.Done(g) then
                    finish()
                    break
                end
                if V.freeze > 0 then break end
            end
            if n == 8 then acc = 0 end
        end
        if g.state == "play" then
            trail(g, dt)
            V.hudT = V.hudT + dt
            if V.hudT >= 0.12 then
                V.hudT = 0
                paintHud()
            end
        end
    end
    local busy = render(dt)
    if (g.state == "over" or g.state == "ready") and not busy and loop then loop:Stop() end
end

-- ---------------------------------------------------------------- starting and ending
local function journey(g)
    local name = Art.Stages[g.stageN % R.NSTAGE + 1].name
    local lap = floor(g.stageN / R.NSTAGE)
    if lap > 0 then return Addon.Tr("%s, lap %d."):format(Addon.Tr(name), lap + 1) end
    return Addon.Tr(name) .. "   " .. (g.stageN + 1) .. "/" .. R.NSTAGE
end
RN.Journey = journey

local function retryRun(g)
    reset(g.practice and g.seed or nil, g.practice, g.practice and max(g.target or 0, g.metres) or nil)
    if g.practice then
        game.echo = g.echo and g.echo.last > g.track.last and g.echo or g.track
    end
    begin()
end

local function showCard()
    local g = game
    if not (win and g and g.state == "over") then return end
    if not (win:IsVisible() and tab == "play") then
        g.cardDue = true
        return
    end
    g.cardDue = false
    if g.practice then
        local n = g.practice
        local function retry() retryRun(g) end
        local function nextStage() reset(nil, n % R.NSTAGE + 1) begin() end
        card:Open({
            title = g.cleared and "Stage clear" or CAUSE[g.cause] or "Caught",
            tone = g.cleared and "win" or nil,
            big = Games.Commas(g.metres) .. " m",
            lines = {
                Art.Stages[n].name .. "   ·   Practice",
                g.cleared and ("Sapphires   " .. g.gems .. "/3") or LESSON[g.cause] or "Change lanes earlier.",
                g.target and (Addon.Tr("Your best: %d"):format(max(g.metres, g.target)) .. " m") or nil,
            },
            buttons = {
                { "Menu", function() reset() end },
                { g.cleared and "Retry" or "Next stage", g.cleared and retry or nextStage },
                { g.cleared and "Next stage" or "Retry", g.cleared and nextStage or retry },
            },
        })
        return
    end
    local lines = {}
    lines[1] = journey(g)
    lines[2] = Addon.Tr("%s m  ·  %s coins  ·  %s gems"):format(Games.Commas(g.metres), Games.Commas(g.coins), Games.Commas(g.gems))
    if (g.misDone or 0) > 0 then
        lines[3] = (g.misDone == 1 and "Mission done: +%s coins" or "%d missions done: +%s coins"):format(g.misDone == 1 and Games.Commas(g.misPaid) or g.misDone, Games.Commas(g.misPaid))
    elseif LESSON[g.cause] then
        lines[3] = LESSON[g.cause]
    elseif not g.newBest and g.best then
        lines[3] = "Your best: " .. Games.Commas(g.best)
    else
        lines[3] = "Banked: " .. Games.Commas(store().bank) .. " coins"
    end
    card:Open({
        title = CAUSE[g.cause or ""] or "Wiped out!",
        tone = g.newBest and "win" or nil,
        big = Games.Commas(g.score),
        lines = lines,
        best = g.newBest and true or nil,
        buttons = {
            { "Leaderboard", function() win.tabs:Select("board") end },
            { "Upgrades", function() reset() end },
            { "Run again", function() reset() begin() end },
        },
    })
end

finish = function()
    local g = game
    if not g or g.state == "over" or g.state == "ready" then return end
    g.state = "over"
    g.newBest = false
    if not g.practice then
        if g.score > 0 then g.newBest = board:Submit(g.score) and true or false end
        g.best = board:Best()
        local st = store()
        st.runs = (st.runs or 0) + 1
        st.bank = st.bank + g.coins
        if g.metres > (st.far or 0) then st.far = g.metres end
        g.misDone, g.misPaid = Meta.Apply(st, g)
    end
    if win then
        paintHud()
        win.field:EnableMouseWheel(false)
        soft((g.newBest or g.cleared) and "da-yes" or "sk-done")
        showCard()
        if win.tools then win.tools:Sync() end
    end
    if not g.practice then Games.Notify("runner") end
end

reset = function(seed, practice, target)
    seed = tonumber(seed) or (time() % 100000) * 7 + floor(frand() * 1000)
    game = Sim.New(seed, practice and { practice = practice } or Meta.Options(store()))
    if practice then
        game.track = {last=0,x={},y={},mode={},rise={}}
        capture(game)
    end
    acc = 0
    if not win then return game end
    if win.paused then win:Resume(true) end
    loop:Stop()
    card:Close()
    clearEffects()
    game.target = target
    local mark = V.route.mark
    mark:SetShown(target ~= nil)
    if target then
        mark:SetPoint("BOTTOM", V.route, "BOTTOMLEFT", min(183, 2 + floor(182 * target * R.UNIT_M / R.STAGE_LEN)), 1)
        mark:SetColorTexture(1, .79, .29, 1)
    end
    V.squash, V.lean, V.tumble, V.fallY, V.fallV, V.freeze, V.reel = 0, 0, 0, 0, 0, 0, 0
    V.chaseK, V.chaseX, V.fade, V.hudT, V.coinAt = 0, 0, 0, 0, -9
    V.nearAt, V.popAt, V.streakShown, V.bestSaid, V.coinsShown = -9, -9, 0, false, 0
    -- the pictures left over from the last run belong to other things now
    for i = 1, NOBS do V.obs[i].gen = -1 end
    for i = 1, NWAG do V.wag[i].gen = -1 end
    for i = 1, NITEM do V.it[i].gen = -1 end
    V.hero.frame:SetAlpha(1)
    V.hero.turned = nil
    win.menu:Refresh()
    win.menu:Show()
    win.again:Hide()
    win.title:Show()
    win.field:EnableMouseWheel(false)
    paintHud()
    render(0)
    if win.tools then win.tools:Sync() end
    return game
end

begin = function()
    local g = game
    if not (g and Sim.Begin(g)) then return false end
    acc = 0
    if win then
        win.menu:Hide()
        win.title:Hide()
        win.again:Show()
        win.field:EnableMouseWheel(true)
        -- off the mark: the street snaps back from far away, with a kick of dust
        V.F = CAM_F + 14
        soft("sk-whoosh")
        dust(V.px, V.py + 2, 7)
        loop:Start()
        if win.tools then win.tools:Sync() end
    end
    return true
end

-- every way of playing ends up here: "left", "right", "jump", "roll" or "go"
local function act(what)
    local g = game
    if not g or (win and (win.paused or tab ~= "play")) then return false end
    if g.state == "ready" then return begin() end
    if g.state ~= "play" then return false end
    if what == "left" or what == "right" then
        local d = what == "left" and -1 or 1
        g.waitSide = nil
        if Sim.Steer(g,d) then return true end
        if keys and abs(g.lane+d) <= 1 then
            g.waitSide, g.sideUntil = d, g.time+.115
        end
        return false
    end
    if what == "jump" then return Sim.Jump(g) end
    if what == "roll" then return Sim.Roll(g) end
    return false
end
local ACTION = { LEFT = "left", A = "left", RIGHT = "right", D = "right", UP = "jump", W = "jump", SPACE = "jump", DOWN = "roll", S = "roll" }

-- ---------------------------------------------------------------- the window
local function solid(parent, layer, sub, r, g, b, a)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
local function glow(parent, layer, sub, file, r, g, b, a, add)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(file)
    t:SetVertexColor(r, g, b, a or 1)
    if add then t:SetBlendMode("ADD") end
    return t
end

-- sky, ground, walls and roof
local function buildWorld(field)
    world = CreateFrame("Frame", nil, field)
    world:SetSize(W, H)
    world:SetPoint("TOPLEFT", field, "TOPLEFT", 0, 0)
    V.skyFill = solid(world, "BACKGROUND", -8, 0, 0, 0, 1)
    V.skyFill:SetPoint("TOPLEFT", -24, 24)
    V.skyFill:SetPoint("BOTTOMRIGHT", 24, -24)
    V.sky = loose(world:CreateTexture(nil, "BACKGROUND", nil, -7))
    V.sky:SetSize(736, 184)
    V.sky:SetPoint("BOTTOM", world, "BOTTOMLEFT", CX, HY - 4)
    -- the keep at the end of the street, and the roofs of the town in front of it
    V.keep = loose(world:CreateTexture(nil, "BACKGROUND", nil, -6))
    V.keep:SetSize(404, 202)
    V.keep:SetPoint("BOTTOM", world, "BOTTOMLEFT", CX, HY - 5)
    V.city = loose(world:CreateTexture(nil, "BACKGROUND", nil, -5))
    V.city:SetSize(900, 112)
    V.city:SetPoint("BOTTOM", world, "BOTTOMLEFT", CX, HY - 7)
    local L = world:GetFrameLevel()

    local floorF = CreateFrame("Frame", nil, world)
    floorF:SetAllPoints(world)
    floorF:SetFrameLevel(L + 2)
    for r = 1, NROW do
        local y0 = (r - 1) * ROW_H - 14
        local sea = loose(floorF:CreateTexture(nil, "BACKGROUND", nil, -8))
        sea:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", -24, y0)
        sea:SetSize(W + 48, ROW_H + 0.5)
        sea:Hide()
        V.sea[r] = sea
        local t = loose(floorF:CreateTexture(nil, "BACKGROUND", nil, -7))
        t:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", -24, y0)
        t:SetSize(W + 48, ROW_H + 0.5)
        V.rows[r] = t
    end
    for r = 1, NROOF do
        local t = loose(floorF:CreateTexture(nil, "BACKGROUND", nil, -7))
        t:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", -24, HY + 3 + (r - 1) * ROW_H)
        t:SetSize(W + 48, ROW_H + 0.5)
        t:Hide()
        V.roof[r] = t
    end
    V.haze = solid(floorF, "BACKGROUND", -5, 1, 1, 1, 1)
    V.haze:SetPoint("TOPLEFT", world, "BOTTOMLEFT", -24, HY + 1)
    V.haze:SetSize(W + 48, 44)
    V.hazeUp = solid(floorF, "BACKGROUND", -5, 1, 1, 1, 1)
    V.hazeUp:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", -24, HY)
    V.hazeUp:SetSize(W + 48, 40)

    local walls = CreateFrame("Frame", nil, world)
    walls:SetAllPoints(world)
    walls:SetFrameLevel(L + 3)
    -- the nearest house is drawn over the rest, so each place in the row has its own layer
    for side = 1, 2 do
        local fronts, ends = side == 1 and V.bldL or V.bldR, side == 1 and V.endL or V.endR
        for j = 1, NBLD do
            local rank = NBLD - j
            local layer, sub = rank < 13 and "BORDER" or "ARTWORK", rank % 13 - 6
            local t = loose(walls:CreateTexture(nil, layer, nil, sub))
            t:Hide()
            t.on = false
            ends[j] = t
            t = loose(walls:CreateTexture(nil, layer, nil, sub))
            t:Hide()
            t.on = false
            fronts[j] = t
        end
    end
    return L + 4
end

-- everything that stands up and rushes past
local function buildScenery(L)
    for i = 1, NPROP do
        local f = CreateFrame("Frame", nil, world)
        f:SetSize(2, 2)
        f:SetFrameLevel(L + 1)
        f:Hide()
        f.on, f.has, f.side = false, false, 0
        V.prop[i] = f
    end
    L = world:GetFrameLevel()
    V.objBase = L
    for i = 1, NWAG do
        local f = CreateFrame("Frame", nil, world)
        f:SetSize(2, 2)
        f:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", 0, 0)
        f:SetFrameLevel(L + 5)
        f.tops, f.sides, f.ramps, f.shades, f.cars = {}, {}, {}, {}, {}
        -- the ramp leans against the near end, so it has a frame of its own in front of it. Its
        -- pieces: two of shadow, six of the side, the end of its foot, and two to a plank.
        f.rampF = CreateFrame("Frame", nil, f)
        f.rampF:SetSize(2, 2)
        f.rampF:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", 0, 0)
        f.rampF:SetFrameLevel(L + 6)
        for n = 1, 9 + 2 * NPLANK do
            local t = loose(f.rampF:CreateTexture(nil, "ARTWORK", nil, n < 3 and 0 or (n < 9 and 1 or (n == 9 and 2 or 3))))
            t:SetTexture(Art.RAMP, "CLAMP", "CLAMP")
            t:Hide()
            t.on = false
            f.ramps[n] = t
        end
        f.ramps[1]:SetVertexColor(0, 0, 0, 0.36)
        f.ramps[2]:SetVertexColor(0, 0, 0, 0.36)
        f.ramps[9]:SetTexCoord(0.10, 0.30, 0.90, 0.95)
        for c = 1, 3 do
            local sh = loose(f:CreateTexture(nil, "BORDER"))
            sh:SetTexture(Art.CARTOP, "CLAMP", "CLAMP")
            sh:SetVertexColor(0, 0, 0, 0.42)
            sh:Hide()
            sh.on = false
            f.shades[c] = sh
            -- each car has a frame of its own, so that it takes its own place among the things around it
            local car = CreateFrame("Frame", nil, f)
            car:SetSize(2, 2)
            car:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", 0, 0)
            car:SetFrameLevel(L + 5)
            f.cars[c] = car
            local t = loose(car:CreateTexture(nil, "ARTWORK", nil, 0))
            t:SetTexture(Art.CARSIDE, "CLAMP", "CLAMP")
            t:Hide()
            t.on = false
            f.sides[c] = t
            t = loose(car:CreateTexture(nil, "ARTWORK", nil, 1))
            t:SetTexture(Art.CARTOP, "CLAMP", "CLAMP")
            t:Hide()
            t.on = false
            f.tops[c] = t
        end
        f.front = CreateFrame("Frame", nil, f)
        f.front:SetSize(2, 2)
        f.front:SetFrameLevel(L + 6)
        f.front.on = true
        f:Hide()
        f.on, f.gen = false, -1
        V.wag[i] = f
    end
    for i = 1, NOBS do
        local f = CreateFrame("Frame", nil, world)
        f:SetSize(2, 2)
        f:SetFrameLevel(L + 5)
        f:Hide()
        f.on, f.gen = false, -1
        V.obs[i] = f
    end
    for i = 1, 2 do
        local f = CreateFrame("Frame", nil, world)
        f:SetSize(2, 2)
        f:SetFrameLevel(L + 5)
        local t = loose(f:CreateTexture(nil, "ARTWORK"))
        t:SetTexture(Art.DECO)
        t:SetSize(2 * WALL_X + 60, 90)
        t:SetPoint("BOTTOM", f, "BOTTOM", 0, 0)
        f:Hide()
        f.on = false
        V.bunt[i] = f
    end
    local gate = CreateFrame("Frame", nil, world)
    gate:SetSize(2, 2)
    gate:SetFrameLevel(L + 5)
    Art.Dress(gate, Art.Gate)
    gate:Hide()
    gate.on = false
    V.gate, V.gateAt = gate, R.STAGE_LEN

    -- the runner's shadow and whatever else lies at their feet
    local items = CreateFrame("Frame", nil, world)
    items:SetAllPoints(world)
    items:SetFrameLevel(L + depth(0))
    V.items = items
    V.shadow = loose(items:CreateTexture(nil, "BACKGROUND", nil, 1))
    Art.ItemCell(V.shadow, 6, 1)
    V.footing = loose(glow(items, "BACKGROUND", 2, MEDIA .. "arc-pulse", 1,1,1,1))
    V.footing:SetSize(106,36)
    V.footing:Hide()
    V.bootGlow = glow(items, "BACKGROUND", 2, Art.GLOW, GREEN[1], GREEN[2], GREEN[3], 1, true)
    V.bootGlow:SetSize(70, 34)
    V.bootGlow:Hide()
    -- coins and pickups: a frame each, so that each can take its place among the things around it
    for i = 1, NITEM do
        local v = { on = false, gen = -1, cell = -1 }
        v.f = CreateFrame("Frame", nil, world)
        v.f:SetSize(2, 2)
        v.f:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", 0, 0)
        v.f:SetFrameLevel(L + 6)
        v.t = loose(v.f:CreateTexture(nil, "ARTWORK", nil, 1))
        v.t:Hide()
        V.it[i] = v
    end
    -- the people in the street
    for i = 1, Sim.R.NACT do
        local f = CreateFrame("PlayerModel", nil, world)
        f:SetSize(2, 2)
        f:SetFrameLevel(L + 5)
        f:Hide()
        f.on, f.gen = false, -1
        V.act[i] = f
    end
    -- what hangs in the air is over everything
    local air = CreateFrame("Frame", nil, world)
    air:SetAllPoints(world)
    air:SetFrameLevel(L + DEPTH_TOP)
    for i = 1, NMOTE do
        local t = loose(air:CreateTexture(nil, "BORDER"))
        Art.ItemCell(t, 7, 1)
        t:SetBlendMode("ADD")
        V.mote[i] = t
    end
    return L + DEPTH_TOP + 2
end

local function classColor()
    local _, class = UnitClass("player")
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if type(c) == "table" and c.r then return c.r, c.g, c.b end
    return 0.26, 0.48, 0.86
end

-- you, in your class colours, and the one who is after you
local function buildHero(L)
    local r, g, b = classColor()
    local hero = Hero.New(world, r, g, b)
    hero.frame:SetFrameLevel(world:GetFrameLevel() + depth(0) + 1)
    V.hero = hero
    V.ward = loose(hero.frame:CreateTexture(nil, "OVERLAY", nil, 2))
    V.ward:SetTexture(MEDIA.."kr-aegis", nil, nil, "TRILINEAR")
    V.ward:Hide()
    V.canTurn = hero.canTurn
    for i = 1, NGHOST do
        local t = loose(V.items:CreateTexture(nil, "OVERLAY"))
        t:SetTexture(Art.CLOAK)
        t:SetVertexColor(r, g, b)
        t:SetBlendMode("ADD")
        t:SetSize(Hero.SIZE, Hero.SIZE)
        t:Hide()
        V.ghosts[i] = { t = t, life = 0, x = 0, y = 0 }
    end
    V.echo = Hero.New(world,.34,.92,1)
    V.echo.frame:Hide()
    local chaser = Hero.NewChaser(world)
    chaser.frame:SetFrameLevel(world:GetFrameLevel() + depth(-8) + 1)
    chaser.frame:Hide()
    chaser.frame.on = false
    V.chaser = chaser
    local fx = CreateFrame("Frame", nil, world)
    fx:SetAllPoints(world)
    fx:SetFrameLevel(L + 4)
    for i = 1, NSTREAK do
        local t = solid(fx, "BACKGROUND", 0, 1, 1, 1, 1)
        t:SetBlendMode("ADD")
        t:Hide()
        V.streaks[i] = t
    end
    for i = 1, PARTS do
        local t = loose(fx:CreateTexture(nil, "ARTWORK"))
        t:Hide()
        V.parts[i] = { t = t, on = false, kind = 0 }
    end
    return L + 6
end

local function buffChip(parent, kind)
    local p = POWER[kind]
    local c = p[2]
    local chip = Games.Chip(parent, 68, 24)
    chip:SetEdge(c[1], c[2], c[3], 0.9)
    chip.text:SetText("")
    chip.icon = chip:CreateTexture(nil, "ARTWORK")
    Art.ItemCell(chip.icon, kind - 3, 1)
    chip.icon:SetSize(20, 20)
    chip.icon:SetPoint("LEFT", 3, 0)
    chip.bar = chip:CreateTexture(nil, "ARTWORK")
    chip.bar:SetColorTexture(c[1], c[2], c[3], 0.9)
    chip.bar:SetHeight(5)
    chip.bar:SetWidth(40)
    chip.bar:SetPoint("LEFT", 24, 0)
    chip:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, -46)
    chip:Hide()
    chip.on, chip.at = false, 0
    return chip
end

-- what sits over the world and doesn't shake with it
local function buildOverlay(field, level)
    local over = CreateFrame("Frame", nil, field)
    over:SetAllPoints()
    over:SetFrameLevel(level)
    V.over = over
    V.dark = solid(over, "BACKGROUND", 0, 0.012, 0.010, 0.014, 1)
    V.dark:SetAllPoints()
    V.dark:SetAlpha(0)
    V.dim = solid(over, "BACKGROUND", 1, 0, 0, 0, 1)
    V.dim:SetAllPoints()
    V.dim:SetAlpha(0)
    local vig = over:CreateTexture(nil, "BACKGROUND", nil, 2)
    vig:SetAllPoints()
    vig:SetTexture(Art.VIGNETTE)
    vig:SetAlpha(0.55)
    V.sign = Art.Loose(over:CreateTexture(nil, "ARTWORK"))
    V.sign:Hide()
    V.sign.on = false
    local route = Games.Chip(over, 186, 28)
    route:SetPoint("TOPLEFT", 10, -10)
    route.line = solid(route, "ARTWORK", 1, .45, .78, 1, 1)
    route.line:SetPoint("BOTTOMLEFT", 1, 1)
    route.line:SetHeight(2)
    route.mark = solid(route, "OVERLAY", 1, 1, .79, .29, 1)
    route.mark:SetSize(3, 6)
    route.mark:Hide()
    V.route = route
    local guard = Games.Chip(over, 114, 28)
    guard:SetPoint("TOPRIGHT", -66, -10)
    guard.text:ClearAllPoints()
    guard.text:SetPoint("LEFT", 9, 0)
    guard.gems = {}
    for i = 1, 3 do
        local gem = guard:CreateTexture(nil, "ARTWORK")
        gem:SetSize(19, 19)
        gem:SetTexture(Art.SAPPHIRE, nil, nil, "TRILINEAR")
        gem:SetPoint("RIGHT", guard, "RIGHT", -6 - (3 - i) * 19, 0)
        guard.gems[i] = gem
    end
    V.guard = guard
    local alert = Games.Chip(over, 192, 28)
    alert:SetPoint("TOP", 0, -10)
    alert:SetFill(.16, .055, .043, .96)
    alert:SetEdge(.84, .29, .17, .8)
    alert.line = solid(alert, "ARTWORK", 1, 1, .48, .29, 1)
    alert.line:SetPoint("BOTTOMLEFT", 1, 1)
    alert.line:SetHeight(2)
    V.alert = alert
    V.flash = over:CreateTexture(nil, "ARTWORK")
    V.flash:SetAllPoints()
    V.flash:SetColorTexture(1, 1, 1, 1)
    V.flash:SetAlpha(0)
    V.flash.anim = V.flash:CreateAnimationGroup()
    local fade = V.flash.anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.32)
    fade:SetToAlpha(0)
    fade:SetDuration(0.3)
    for i = 1, 3 do
        local chip = Games.Chip(over, 44, 20)
        chip.text:SetText("")
        chip:Hide()
        V.floats[i] = { chip = chip, life = 0, x = 0, y = 0 }
    end
    V.banner = { life = 0, chip = Games.Chip(over, 230, 32) }
    V.banner.chip:SetPoint("TOP", over, "TOP", 0, -45)
    Kit.SetFont(V.banner.chip.text, 15)
    V.banner.chip:Hide()
    for i = 1, 4 do V.buffs[i] = buffChip(over, i + 2) end
    local mult = Games.Chip(over, 50, 28)
    mult:SetPoint("TOPRIGHT", over, "TOPRIGHT", -10, -10)
    mult:SetEdge(GOLD[1], GOLD[2], GOLD[3], 0.9)
    Kit.SetFont(mult.text, 16)
    mult.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    mult.text:SetText("x1")
    mult:Hide()
    mult.on = false
    V.mult = mult
    local streak = Games.Chip(over, 58, 22)
    streak:SetPoint("TOPRIGHT", over, "TOPRIGHT", -10, -44)
    streak:SetEdge(GOLD[1], GOLD[2], GOLD[3], 0.6)
    streak.icon = streak:CreateTexture(nil, "ARTWORK")
    Art.ItemCell(streak.icon, 0, 0)
    streak.icon:SetSize(16, 16)
    streak.icon:SetPoint("LEFT", 5, 0)
    streak.text:ClearAllPoints()
    streak.text:SetPoint("LEFT", streak.icon, "RIGHT", 3, 0)
    streak.text:SetPoint("RIGHT", streak, "RIGHT", -5, 0)
    streak.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    streak.text:SetText("")
    streak:Hide()
    streak.on = false
    streak.clock = solid(streak,"OVERLAY",1,1,1,1,1)
    streak.clock:SetPoint("BOTTOMLEFT",2,1)
    streak.clock:SetSize(54,2)
    V.streak = streak
end

-- The start screen: the runner waiting in the street on the left, and on the right what you
-- have banked, what it buys, and the three missions that are up.
local function buildMenu(f, field, level, th)
    local SOFT, DIMC = { 0.82, 0.84, 0.88 }, BLUE
    local title = CreateFrame("Frame", nil, field)
    title:SetSize(288, 151)
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetFrameLevel(level)
    local plate = solid(title, "BACKGROUND", 0, .034, .054, .092, .94)
    plate:SetAllPoints()
    title.name = Kit.Text(title, 24, C.white, "LEFT")
    title.name:SetPoint("TOPLEFT", 13, -10)
    title.name:SetText("Stormwind Run")
    title.best = Kit.Text(title, 12, GOLD, "LEFT")
    title.best:SetPoint("TOPLEFT", 14, -41)
    title.best:SetWidth(259)
    local divider = solid(title, "BORDER", 0, .46, .69, 1, .32)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", 14, -66)
    divider:SetPoint("TOPRIGHT", -14, -66)
    local caption = Kit.Text(title, 11, BLUE, "LEFT")
    caption:SetPoint("TOPLEFT", 14, -77)
    caption:SetText("PRACTICE")
    local preview = Kit.Text(title, 11, C.white, "RIGHT")
    preview:SetPoint("TOPRIGHT", -14, -77)
    preview:SetText("Choose a stage")
    title.stages = {}
    for i, zone in ipairs(Art.Stages) do
        local tile = CreateFrame("Button", nil, title)
        title.stages[i] = tile
        tile:SetSize(34, 39)
        tile:SetPoint("TOPLEFT", 13 + (i - 1) * 38, -98)
        local sky = tile:CreateTexture(nil, "ARTWORK")
        sky:SetAllPoints()
        sky:SetTexture(zone.sky, nil, nil, "TRILINEAR")
        sky:SetTexCoord(.30, .56, .08, .98)
        sky:SetAlpha(.78)
        local label = solid(tile, "OVERLAY", 0, .03, .05, .10, .77)
        label:SetPoint("BOTTOMLEFT")
        label:SetPoint("BOTTOMRIGHT")
        label:SetHeight(16)
        local index = Kit.Text(tile, 11, C.white, "CENTER")
        index:SetPoint("BOTTOM", 0, 2)
        index:SetText(i)
        local line = solid(tile, "OVERLAY", 1, zone.banner[1], zone.banner[2], zone.banner[3], .65)
        line:SetHeight(2)
        line:SetPoint("TOPLEFT")
        line:SetPoint("TOPRIGHT")
        tile:SetScript("OnEnter", function()
            sky:SetAlpha(1)
            preview:SetText(zone.name)
            preview:SetTextColor(zone.banner[1], zone.banner[2], zone.banner[3])
            Kit.Tip(tile, zone.name, "Practise this stage. No upgrades, rewards or leaderboard scores.")
        end)
        tile:SetScript("OnLeave", function()
            GameTooltip:Hide()
            sky:SetAlpha(.78)
            preview:SetText("Choose a stage")
            preview:SetTextColor(1, 1, 1)
        end)
        tile:SetScript("OnClick", function()
            GameTooltip:Hide()
            reset(nil, i)
            begin()
        end)
    end
    f.title = title

    local m = CreateFrame("Frame", nil, field)
    m:SetSize(306, 372)
    m:SetPoint("RIGHT", -14, 0)
    m:SetFrameLevel(level)
    m:EnableMouse(true)
    Games.Panel(m, "dark")
    local inset = solid(m, "BORDER", -2, .025, .047, .09, .46)
    inset:SetPoint("TOPLEFT", 2, -2)
    inset:SetPoint("BOTTOMRIGHT", -2, 2)
    local bankLabel = Kit.Text(m, 15, C.white, "LEFT")
    bankLabel:SetPoint("TOPLEFT", 14, -12)
    bankLabel:SetText("Coin bank")
    m.bank = Kit.Text(m, "large", GOLD, "RIGHT")
    m.bank:SetPoint("TOPRIGHT", -14, -12)
    m.coin = m:CreateTexture(nil, "ARTWORK")
    Art.ItemCell(m.coin, 0, 0)
    m.coin:SetSize(20, 20)
    m.coin:SetPoint("RIGHT", m.bank, "LEFT", -5, 0)
    local function heading(text, y)
        local cap = Kit.Text(m, 11, DIMC, "LEFT")
        cap:SetPoint("TOPLEFT", 14, y)
        cap:SetText(text)
        local line = m:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(th.accent[1], th.accent[2], th.accent[3], 0.35)
        Addon.UIKit.PixelLine(line)
        line:SetPoint("LEFT", cap, "RIGHT", 8, 0)
        line:SetPoint("RIGHT", m, "RIGHT", -14, 0)
        return cap
    end
    heading("UPGRADES", -42)
    m.ups = {}
    for i, u in ipairs(Meta.Upgrades) do
        local y = -60 - (i - 1) * 27
        local row = { key = u.key, pips = {} }
        row.name = Kit.Text(m, "small", C.white, "LEFT")
        row.icon = m:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("TOPLEFT", 13, y - 1)
        Art.ItemCell(row.icon, min(3, i - 1), 1)
        if i == 5 then row.icon:SetVertexColor(1, .73, .33, 1) end
        row.name:SetPoint("TOPLEFT", 36, y - 4)
        row.name:SetText(u.name)
        row.what = Kit.Text(m, 11, SOFT, "RIGHT")
        row.what:SetPoint("TOPRIGHT", -119, y - 4)
        for k = 1, #u.cost do
            local pip = m:CreateTexture(nil, "ARTWORK")
            pip:SetSize(9, 3)
            pip:SetPoint("TOPLEFT", 13 + (k - 1) * 10, y - 21)
            row.pips[k] = pip
        end
        row.buy = Kit.Button(m, "", 96, 22, function()
            if Meta.Buy(store(), u.key) then
                soft("da-got")
                reset()
            else
                soft("sk-miss")
            end
        end)
        row.buy:SetPoint("TOPRIGHT", -14, y)
        m.ups[i] = row
    end
    heading("MISSIONS", -204)
    m.mis = {}
    for i = 1, 3 do
        local y = -222 - (i - 1) * 33
        local row = {}
        row.text = Kit.Text(m, 11, C.white, "LEFT")
        row.text:SetPoint("TOPLEFT", 14, y)
        row.text:SetWidth(224)
        row.pay = Kit.Text(m, 11, GOLD, "RIGHT")
        row.pay:SetPoint("TOPRIGHT", -14, y)
        row.pay:SetWidth(50)
        row.track = m:CreateTexture(nil, "ARTWORK", nil, 0)
        row.track:SetColorTexture(1, 1, 1, 0.10)
        row.track:SetHeight(4)
        row.track:SetPoint("TOPLEFT", 14, y - 18)
        row.track:SetWidth(190)
        row.fill = m:CreateTexture(nil, "ARTWORK", nil, 1)
        row.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9)
        row.fill:SetHeight(4)
        row.fill:SetPoint("TOPLEFT", 14, y - 18)
        row.prog = Kit.Text(m, 10, SOFT, "RIGHT")
        row.prog:SetPoint("TOPRIGHT", -14, y - 14)
        row.prog:SetWidth(84)
        m.mis[i] = row
    end
    m.go = Kit.Button(m, "Start run", 278, 32, function() act("go") end, "primary")
    m.go:SetPoint("BOTTOM", 0, 14)

    function m:Refresh()
        local st = store()
        self.bank:SetText(Games.Commas(st.bank))
        for _, row in ipairs(self.ups) do
            local level, cost = Meta.Level(st, row.key), Meta.Cost(st, row.key)
            row.what:SetText(Meta.Describe(st, row.key))
            for k, pip in ipairs(row.pips) do
                if k <= level then pip:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) else pip:SetColorTexture(1, 1, 1, 0.14) end
            end
            row.buy:SetLabel(cost and (Games.Commas(cost) .. " coins") or "Full")
            if row.buy.SetEnabled then row.buy:SetEnabled(cost ~= nil and st.bank >= cost) end
        end
        local list = Meta.Missions(st)
        for i, row in ipairs(self.mis) do
            local text, prog, pay, frac = Meta.Read(list[i], Games.Commas)
            row.text:SetText(text)
            row.prog:SetText(prog)
            row.pay:SetText("+" .. Games.Commas(pay))
            row.fill:SetWidth(max(1, 190 * (frac or 0)))
        end
        local best = board:Best()
        title.best:SetText(best and ("Best " .. Games.Commas(best) .. ((st.far or 0) > 0 and ("  ·  " .. Games.Commas(st.far) .. " m") or "")) or "7 stages   ·   350 m each")
    end
    m:Hide()
    return m
end

-- a click on the field: the sides change lanes, the top of the middle jumps, the bottom rolls
local function onClick(field, button)
    if button ~= "LeftButton" then return end
    local g = game
    if not g or g.state ~= "play" then
        act("go")
        return
    end
    local scale = field:GetEffectiveScale()
    local left, bottom = field:GetLeft(), field:GetBottom()
    if not (GetCursorPosition and scale and scale > 0 and left and bottom) then return end
    local cx, cy = GetCursorPosition()
    local fx, fy = (cx / scale - left) / W, (cy / scale - bottom) / H
    if fx < 0.34 then act("left") elseif fx > 0.66 then act("right") elseif fy > 0.5 then act("jump") else act("roll") end
end

local function build()
    local f = Kit.Window("FojjiCoreRunner", "Stormwind Run", W + 48, H + 178)
    f:SetFrameStrata("DIALOG")
    win = f
    RN.win = f
    local th = Games.Dress(f, "runner") or Games.Themes.runner or Games.Themes.hub
    snd = Games.Sound("runner", f)

    local play = CreateFrame("Frame", nil, f)
    play:SetPoint("TOPLEFT", 0, -74) play:SetPoint("BOTTOMRIGHT")
    local boardPage = CreateFrame("Frame", nil, f)
    boardPage:SetPoint("TOPLEFT", 0, -74) boardPage:SetPoint("BOTTOMRIGHT")
    boardPage:Hide()
    f.play, f.boardPage = play, boardPage

    hud = Games.Hud(play, { { "SCORE", "score", "LEFT" }, { "COINS", "coins", "LEFT" }, { "BEST", "best", "RIGHT" }, { "DISTANCE", "dist", "RIGHT" } })
    hud:SetPoint("TOPLEFT", 24, -2) hud:SetPoint("TOPRIGHT", -24, -2)
    f.hud = hud

    V.itinerary = {}
    for i, zone in ipairs(Art.Stages) do
        local tile = hud:CreateTexture(nil, "ARTWORK")
        tile:SetTexture(zone.sky, nil, nil, "TRILINEAR")
        tile:SetTexCoord(.30,.62,.12,.95)
        tile:SetSize(24,18)
        tile:SetPoint("CENTER", hud, "CENTER", (i-4)*27, 2)
        local stripe = solid(hud, "ARTWORK", 1, unpack(zone.banner))
        stripe:SetPoint("TOPLEFT", tile, "BOTTOMLEFT")
        stripe:SetSize(24,2)
        tile.stripe = stripe
        V.itinerary[i] = tile
    end
    V.itinerary.spark = glow(hud, "ARTWORK", 2, MEDIA .. "arc-spark", 1,.88,.54,1,true)
    V.itinerary.spark:SetSize(17,17)

    local field = CreateFrame("Frame", nil, play)
    field:SetSize(W, H)
    field:SetPoint("TOPLEFT", 24, -50)
    if field.SetClipsChildren then field:SetClipsChildren(true) end
    f.field = field
    local back = field:CreateTexture(nil, "BACKGROUND", nil, -8)
    back:SetAllPoints()
    back:SetColorTexture(0.03, 0.03, 0.04, 1)

    local level = buildWorld(field)
    level = buildScenery(level)
    level = buildHero(level)
    f.world = world
    buildOverlay(field, level)
    applyStage(1)
    f.menu = buildMenu(f, field, level + 4, th)
    local edge = CreateFrame("Frame", nil, play)
    edge:SetPoint("TOPLEFT", field, -1, 1) edge:SetPoint("BOTTOMRIGHT", field, 1, -1)
    edge:SetFrameLevel(level + 1)
    Kit.Edge(edge, th.accent, 0.8)

    field:EnableMouse(true)
    field:SetScript("OnMouseDown", onClick)
    field:SetScript("OnMouseWheel", function(_, delta) act(delta > 0 and "jump" or "roll") end)
    field:EnableMouseWheel(false)
    -- the result and the pause veil go over everything in the world, however near
    local top = CreateFrame("Frame", nil, field)
    top:SetAllPoints(field)
    top:SetFrameLevel(level + 8)
    f.top = top
    card = Games.ResultCard(top)
    f.card = card

    local help = Kit.Text(play, 11, { 0.72, 0.74, 0.78 }, "LEFT")
    help:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 2, -9)
    help:SetText("Left / Right   Change lanes     ·     Up   Jump     ·     Down   Roll")
    local hint = Kit.Text(play, 11, BLUE, "LEFT")
    hint:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 21, -27)
    hint:SetText("3 sapphires block one hit. Two hits in 5 seconds end the run.")
    local gem = play:CreateTexture(nil, "ARTWORK")
    gem:SetSize(16, 16)
    gem:SetTexture(Art.SAPPHIRE)
    gem:SetPoint("RIGHT", hint, "LEFT", -3, 0)
    local again = Kit.Button(play, "Menu", 92, 24, function() reset() end)
    f.again = again
    again:SetPoint("BOTTOMRIGHT", -24, 12)
    help:SetWidth(520)
    help:SetJustifyV("TOP")
    help:SetWordWrap(true)
    if help.SetMaxLines then help:SetMaxLines(2) end

    local panel = board:Panel(boardPage)
    panel:SetAllPoints(boardPage)

    Sim.emit = onEvent
    loop = Games.Loop(f, tick)
    Games.Pausable(f, {
        running = function() return game ~= nil and game.state == "play" and tab == "play" end,
        cover = f.top, countdown = 3, loop = loop,
    })
    -- a paused run must not carry on behind the leaderboard
    local resume = f.Resume
    f.Resume = function(self, now)
        if tab ~= "play" then return false end
        if game then game.waitSide = nil end
        return resume(self, now)
    end
    keys = Games.Keys(f, function(key)
        local a = ACTION[key]
        if not a then return end
        if game and game.state == "over" then
            if key == "SPACE" then
                retryRun(game)
            end
        else
            act(a)
        end
    end, nil, function(key)
        if not ACTION[key] or tab ~= "play" or not game then return false end
        -- mid-run the keys are always ours; otherwise only Space, and only while the mouse is on the window
        if game.state == "play" then return true end
        return key == "SPACE" and game.state ~= "dying" and f:IsMouseOver()
    end)
    -- ending a run puts you back at the start; the run is not scored
    Games.HeaderTools(f, { sound = "runner", pause = true, help = {
        "Run as far as you can without being caught.",
        "Left and right (or A and D) change lanes.",
        "Up, W or Space jumps. Down or S rolls.",
        "Run up a ramp to get on top of the wagons.",
        "Jump at a blue arrow, roll at gold, dodge a red cross.",
        "Two hits in 5 seconds end the run. Block one hit with 3 sapphires.",
        "Practise any stage from the menu without scoring or banking coins.",
        "Coins taken in a row and last-moment dodges score extra.",
        "Or click: the sides change lanes, the top jumps, the bottom rolls.",
    }, endGame = {
        active = function() return game ~= nil and tab == "play" and (game.state == "play" or game.state == "dying") end,
        finish = function() reset() end,
        ask = "End this run? It won't be scored.",
        tip = "Stop this run. It won't be scored.",
    } })

    f.tabs = Kit.Tabs(f, { { "play", Addon.TrAs("Run", "runner") }, { "board", "Guild leaderboard" } }, function(k)
        if k == "board" and (f.paused or (game and game.state == "play")) then f:Pause("manual") end
        tab = k
        local veil = f.pausable and f.pausable.veil
        if k == "board" then
            if game and game.state == "dying" then finish() end
            play:Hide()
            boardPage:Show()
            if veil then veil:Hide() end
            board:Refresh()
        else
            boardPage:Hide()
            play:Show()
            if not game then reset() end
            if veil and f.paused then veil:Show() end
            if game.cardDue then showCard() end
        end
    end)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -70) rule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)

    f:HookScript("OnShow", function()
        if not game then reset() end
        paintHud()
        if game.state == "ready" then f.menu:Refresh() end
        if game.cardDue then showCard() end
    end)
    f:HookScript("OnHide", function()
        -- closing mid-fall: settle the run now, the result is waiting when you come back
        if game and game.state == "dying" then finish() end
        clearEffects()
    end)
    Games.Window(f, "runner")
    f.tabs:Select("play")
    return f
end

function RN.Toggle()
    if not FojjiCoreDB then return end
    if not win then
        build()
        win:Show()
        return
    end
    win:SetShown(not win:IsShown())
end

-- the games menu tile: the runner in mid stride, with a coin ahead
local function drawTile(tile)
    if tile.runnerArt then return end
    tile.runnerArt = true
    local function part(file, r, g, b)
        local t = tile:CreateTexture(nil, "ARTWORK", nil, 1)
        t:SetTexture(file, nil, nil, "TRILINEAR")
        t:SetTexCoord(0.251, 0.499, 0.001, 0.249)
        t:SetVertexColor(r, g, b)
        t:SetSize(40, 40)
        t:SetPoint("CENTER", tile, "CENTER", -5, 0)
        return t
    end
    part(Art.HERO, 1, 1, 1)
    part(Art.CLOAK, 0.26, 0.56, 0.96):SetDrawLayer("ARTWORK", 2)
    local coin = tile:CreateTexture(nil, "ARTWORK", nil, 3)
    coin:SetTexture(Art.ITEMS, nil, nil, "TRILINEAR")
    coin:SetTexCoord(0.002, 0.123, 0.008, 0.492)
    coin:SetSize(13, 13)
    coin:SetPoint("CENTER", tile, "CENTER", 11, 4)
end

Games.Register({
    key = "runner", name = "Stormwind Run", category = "arcade", order = 80, players = "1",
    desc = "Dodge carts and collect sapphires across seven stages.",
    icon = "Interface\\Icons\\Ability_Rogue_Sprint", draw = drawTile, theme = "runner",
    slash = { "run", "runner", "stormwind", "swrun", "kingdomrun", "minecart", "cart" },
    open = function() RN.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        local best = board:Best()
        if not best then return { stat = "No runs yet" } end
        return { stat = "Best " .. Games.Commas(best) }
    end,
})

-- test hooks
function RN._state() return game end
function RN._step(dt) tick(dt) end
function RN._new(seed, practice) return reset(seed, practice) end
function RN._act(what) return act(what) end
function RN._finish() finish() end
function RN._loop() return loop end
