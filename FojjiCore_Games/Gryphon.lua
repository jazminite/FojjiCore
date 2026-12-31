local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not (FDJ and Games.Register and Games.Loop and Games.Scores) then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media
local GLOW = "Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft"

-- Gryphon Dash: a one-button flyer. Click or press Space to flap, thread the gaps between the rock
-- spires, ride the warm winds up and let the cold gusts carry you down.
--
-- The flight itself runs in fixed 1/120s steps, so it plays the same at any frame rate; drawing
-- happens once a frame and blends between the last two steps. Nothing is built until the window is
-- first opened, and the loop only runs while something on screen is moving.
local GD = {}
Games.Gryphon = GD

local floor, min, max, sin, cos, abs, pi = math.floor, math.min, math.max, math.sin, math.cos, math.abs, math.pi

-- ---------------------------------------------------------------- the feel of the flight
local W, H = 640, 384            -- playfield
local GROUND = 24                -- height of the ledge along the bottom
local BIRD_X = 150               -- where the gryphon sits on screen
local R = 11                     -- the gryphon's body, for bumping into things (smaller than the picture)
local SLICE = 1 / 120
local GRAVITY = 1050
local FLAP = 310                 -- a flap sets this upward speed
local FALL_MAX, RISE_MAX = -520, 380
local LIFT_MAX = 150             -- warm wind: it carries you upward at about this speed...
local LIFT_PULL = 5              -- ...and this is how quickly it catches you (a flap inside one sends you soaring)
local PUSH = 560                 -- cold gust: this much extra pull downward
local HALF = 25                  -- half a spire's width for bumping (the picture is a little wider)
local INSET = 3                  -- the gap is this much taller than it looks, top and bottom
local PICK = 23                  -- how close counts as grabbing a golden feather
local ZONE_W = 120
local ZONE_ROOM = 80
local FEATHER_POINTS = 2
local POOL = 7
local TOP = H - R + 3            -- you can brush the top of the sky without harm

local MEDALS = {
    { at = 10, name = Addon.TrAs("Bronze", "medal"), color = { 0.93, 0.64, 0.40 } },
    { at = 25, name = Addon.TrAs("Silver", "medal"), color = { 0.86, 0.89, 0.94 } },
    { at = 50, name = Addon.TrAs("Gold", "medal"), color = { 1.00, 0.82, 0.20 } },
    { at = 100, name = Addon.TrAs("Platinum", "medal"), color = { 0.66, 0.93, 0.98 } },
}
GD.Medals = MEDALS
local function tierOf(score)
    local t = 0
    for i = 1, #MEDALS do if score >= MEDALS[i].at then t = i end end
    return t
end
-- the sky turns from day to dusk to night as the medals come in
local TINTS = { [0] = { 1.00, 1.00, 1.00 }, { 1.00, 0.95, 0.86 }, { 1.00, 0.80, 0.68 }, { 0.76, 0.68, 0.94 }, { 0.50, 0.56, 0.88 } }

-- How hard gate number i is. It eases in over the first 48 gates and then stays put.
local function tune(i)
    local t = min(1, max(0, (i - 1) / 48))
    return 150 + 85 * t, 158 - 46 * t, 262 - 40 * t, t -- speed, gap height, distance to the next gate
end
GD._tune = tune

local board = Games.Scores.Make("GD", "gryphon", {
    max = 5000,
    format = function(v)
        local m = MEDALS[tierOf(v)]
        return (m and (m.name .. "   ") or "") .. Games.Commas(v)
    end,
    note = "One point per spire, two per golden feather.",
})
GD.board = board

local win, world, loop, hud, card, snd
local game
local acc = 0
local tab = "play"
local reset, flap, finish, render -- set below

-- ---------------------------------------------------------------- little effects (feathers, dust, sparks)
-- These never touch the flight itself, so they use their own cheap random numbers.
local fxSeed = 20231
local function frand()
    fxSeed = (fxSeed * 16807) % 2147483647
    return fxSeed / 2147483647
end
local PARTS = 44
local parts, partNext = {}, 1
local floats, banner
local shakeT, shakeAmp = 0, 0

-- kind 1 = feather, 2 = dust (soft puff), 3 = spark (glowing)
local function emit(kind, x, y, vx, vy, life, size, grow, r, g, b, a, grav)
    if not win or not Games.Motion() then return end
    local p = parts[partNext]
    partNext = partNext % PARTS + 1
    if p.kind ~= kind then
        p.kind = kind
        p.t:SetTexture(kind == 1 and (MEDIA .. "gd-feather") or GLOW)
        p.t:SetBlendMode(kind == 3 and "ADD" or "BLEND")
        if kind ~= 1 and p.t.SetRotation then p.t:SetRotation(0) end
    end
    p.on, p.x, p.y, p.vx, p.vy = true, x, y, vx, vy
    p.life, p.max, p.size, p.grow, p.a, p.grav = life, life, size, grow or 0, a or 1, grav or 0
    p.rot, p.vr = frand() * 6.28, (frand() - 0.5) * 9
    p.t:SetVertexColor(r, g, b)
    p.t:SetSize(size, size)
    p.t:SetAlpha(p.a)
    p.t:SetPoint("CENTER", world, "BOTTOMLEFT", x, y)
    p.t:Show()
end
local function clearEffects()
    if not win then return end
    for i = 1, PARTS do
        local p = parts[i]
        p.on = false
        p.t:Hide()
    end
    for i = 1, #floats do
        floats[i].life = 0
        floats[i].chip:Hide()
    end
    banner.life = 0
    banner.chip:Hide()
    shakeT = 0
    world:SetPoint("TOPLEFT", win.field, "TOPLEFT", 0, 0)
end
local function floatText(text, x, y, color)
    if not win then return end
    local slot = floats[1]
    for i = 1, #floats do
        if floats[i].life <= 0 then slot = floats[i] break end
        if floats[i].life < slot.life then slot = floats[i] end
    end
    slot.life, slot.x, slot.y = 0.8, x, y
    slot.chip.text:SetText(text)
    slot.chip.text:SetTextColor(color[1], color[2], color[3])
    slot.chip:SetAlpha(1)
    slot.chip:SetPoint("CENTER", world, "BOTTOMLEFT", x, y)
    slot.chip:Show()
end
local function featherBurst(x, y, n, speed, up)
    for _ = 1, n do
        local a = frand() * 6.28
        local v = speed * (0.4 + frand() * 0.6)
        local pale = frand() < 0.5
        emit(1, x, y, cos(a) * v, sin(a) * v + up, 0.7 + frand() * 0.6, 11 + frand() * 6, 0,
            pale and 0.97 or 0.86, pale and 0.94 or 0.64, pale and 0.88 or 0.36, 1, -260)
    end
end
local function fxFlap(g)
    if not win then return end
    snd.Play("arc-wing")
    local x, y = BIRD_X - 12, g.y + 2
    emit(2, x, y - 6, -50, -30, 0.28, 10, 18, 1, 1, 1, 0.30, 0)
    if frand() < 0.6 then
        emit(1, x, y, -70 - frand() * 50, 10 - frand() * 50, 0.6 + frand() * 0.3, 10, 0, 0.96, 0.92, 0.84, 0.95, -200)
    end
end
local function fxPass(g, q)
    if not win then return end
    if q.centred then
        floatText(Addon.Tr("Perfect") .. (g.streak > 1 and "  x"..g.streak or ""), BIRD_X, min(H-16, g.y+40), Games.Gold)
        Games.Glint(win.bird, "gold", 52, true)
        for i = 1, 10 do
            local a = i * .6283
            emit(3,BIRD_X,g.y,cos(a)*145-g.speed*.42,sin(a)*145,.38,12,-8,.55,1,.96,.85,-50)
        end
    elseif q.closeY then
        local x = BIRD_X - HALF - R
        floatText("+1", x - 22, q.cy, Games.Gold)
        for i = 1, 4 do
            emit(3, x, q.closeY, -g.speed + i * 18, (i - 2.5) * 44, .32, 12, -9, 1, .83, .4, .94, 0)
        end
    end
    snd.Play("sf-note" .. min(20, 1 + floor((g.passed - 1) / 3)))
    for i = 1, 3 do
        emit(3, BIRD_X + 6, g.y + (i - 2) * 9, -90 - frand() * 60, (i - 2) * 30, 0.35, 9, 0, 1, 0.95, 0.75, 0.8, 0)
    end
end
local function fxPick(g, x, y)
    if not win then return end
    snd.Play("arc-coin")
    Games.Glint(win.bird, "gold", 42, true)
    for i = 1, 9 do
        local a = i / 9 * 6.28
        emit(3, x, y, cos(a) * 120, sin(a) * 120, 0.45, 12, 0, 1, 0.86, 0.35, 1, -120)
    end
    emit(3, x, y, 0, 0, 0.3, 26, 60, 1, 0.9, 0.5, 0.7, 0)
    floatText("+" .. FEATHER_POINTS, x, min(H - 12, y + 22), Games.Gold)
end
local function fxCrash(g)
    if not win then return end
    snd.Play("arc-impact")
    featherBurst(BIRD_X, g.y, 14, 230, 90)
    emit(3, BIRD_X + 8, g.y, 0, 0, 0.22, 30, 90, 1, 1, 1, 0.8, 0)
    if Games.Motion() then shakeT, shakeAmp = .23, 4 end
    if Games.Motion() and win.flash and win.flash.anim then
        if win.flash.anim:IsPlaying() then win.flash.anim:Stop() end
        win.flash.anim:Play()
    end
end
local function fxLand(g, y)
    if not win then return end
    for i = 1, 7 do
        local dir = (i % 2 == 0) and 1 or -1
        emit(2, BIRD_X + dir * frand() * 10, y - R + 3, dir * (30 + frand() * 80), 14 + frand() * 34, 0.5 + frand() * 0.3, 14, 30,
            0.80, 0.70, 0.56, 0.55, 0)
    end
    featherBurst(BIRD_X, y, 5, 120, 110)
    if Games.Motion() then shakeT, shakeAmp = max(shakeT, 0.16), max(shakeAmp, 3) end
end
local function fxMedal(t)
    if not win then return end
    local m = MEDALS[t]
    snd.Play("sf-power")
    banner.life = 2.2
    banner.chip.text:SetText(Addon.Tr("%s medal!"):format(m.name))
    banner.chip.text:SetTextColor(m.color[1], m.color[2], m.color[3])
    banner.chip:SetEdge(m.color[1], m.color[2], m.color[3], 1)
    banner.icon:SetTexCoord((t - 1) * 0.25, t * 0.25, 0, 1)
    banner.chip:SetAlpha(1)
    banner.chip:Show()
    if Games.Motion() then Games.Pop(banner.chip, 1.15, 0.25) end
end

-- ---------------------------------------------------------------- the HUD
local function paintHud()
    if not (win and game) then return end
    local g = game
    hud:Set("score", g.score)
    local m = MEDALS[g.tier + 1]
    local label = hud.blocks.next.label
    if m then
        if hud.nextLabel ~= 1 then hud.nextLabel = 1 label:SetText("NEXT MEDAL") end
        hud:Set("next", Addon.Tr("%s at %d"):format(m.name, m.at), m.color)
    else
        if hud.nextLabel ~= 2 then hud.nextLabel = 2 label:SetText("MEDAL") end
        hud:Set("next", MEDALS[#MEDALS].name, MEDALS[#MEDALS].color)
    end
    local goal = m or MEDALS[#MEDALS]
    local base = g.tier > 0 and MEDALS[g.tier].at or 0
    for i = 1, #MEDALS do
        hud.medals[i]:SetAlpha(i <= g.tier and 1 or i == g.tier + 1 and .78 or .22)
    end
    hud.track:SetShown(not m or g.score > base)
    hud.track:SetWidth(m and max(1, 148 * (g.score - base) / (goal.at - base)) or 148)
    hud.track:SetVertexColor(unpack(goal.color))
    win.flightStats:SetText(("%d %s   ·   %d %s"):format(g.passed, g.passed == 1 and "spire" or "spires", g.feathers, g.feathers == 1 and "feather" or "feathers"))
    local stats = win.flightStats
    local width = stats.GetUnboundedStringWidth and stats:GetUnboundedStringWidth() or stats:GetStringWidth()
    stats:SetWidth(width + 16)
    local best = g.practice or board:Best()
    if g.state == "play" and best and g.score > best then best = g.score end
    hud:Set("best", best and Games.Commas(best) or "–")
end

-- ---------------------------------------------------------------- the course
-- Gates live in a small pool of records that are reused as they scroll away.
local function laneOf(gap)
    return GROUND + gap / 2 + 26, H - gap / 2 - 22 -- lowest and highest a gap's middle may sit
end
local function spawnGate(g)
    local slot
    for i = 1, POOL do if not g.gates[i].on then slot = g.gates[i] break end end
    if not slot then return false end
    local i = g.nextGate
    local rng = g.rng
    local _, gap, spacing, t = tune(i)
    local lo, hi = laneOf(gap)
    local zone, cy, wx = 0, nil, nil
    if i == 1 then
        wx, cy = 330, floor((lo + hi) / 2 + 0.5) + 6
    else
        local last = g.lastCy
        -- winds turn up from the fourth gate, never two in a row, and always blow towards the next gap
        if i >= 4 and g.lastZone ~= i - 1 and rng() < min(0.5, 0.22 + i * 0.008) then
            local wantUp = rng() < 0.5
            if wantUp and last + 70 > hi then wantUp = false end
            if not wantUp and last - 70 < lo then wantUp = last + 70 <= hi end
            zone = wantUp and 1 or 2
            if zone == 2 and last - 70 < lo then zone = 0 end
        end
        if zone == 1 then
            cy = last + rng(62, 122)
        elseif zone == 2 then
            cy = last - rng(62, 128)
        else
            local up, down = 150 - 46 * t, 162 - 56 * t
            cy = last + rng(-floor(down), floor(up))
        end
        cy = max(lo, min(hi, cy))
        if zone > 0 then spacing = spacing + ZONE_ROOM end -- room to settle after the wind lets go
        wx = g.lastWx + spacing
    end
    slot.on, slot.i, slot.wx, slot.cy, slot.gap, slot.passed = true, i, wx, cy, gap, false
    slot.zone, slot.zx = zone, zone > 0 and (g.lastWx + HALF + 34 + ZONE_W / 2) or 0 -- a wind starts just past the last spire
    slot.closeY, slot.centred = nil, false
    slot.feather, slot.fx, slot.fy = false, 0, 0
    if i > 1 then
        local midX, midY = (g.lastWx + wx) / 2, (g.lastCy + cy) / 2
        local roll, off = rng(), rng(30, 56)
        if zone == 1 and roll < 0.7 then
            slot.feather, slot.fx, slot.fy = true, slot.zx + 40, g.lastCy + off + 10
        elseif zone == 2 and roll < 0.6 then
            slot.feather, slot.fx, slot.fy = true, slot.zx + 40, g.lastCy - off - 10
        elseif zone == 0 and roll < 0.3 then
            slot.feather, slot.fx, slot.fy = true, midX, midY + (rng() < 0.5 and off or -off)
        end
        if slot.feather then slot.fy = max(GROUND + 34, min(H - 30, slot.fy)) end
    end
    if zone > 0 then g.lastZone = i end
    g.lastWx, g.lastCy, g.nextGate = wx, cy, i + 1
    slot.fresh = true -- the picture needs setting up
    return true
end
local function fillCourse(g)
    while g.lastWx - g.dist + BIRD_X < W + 90 do
        if not spawnGate(g) then break end
    end
end

local function addScore(g, n)
    g.score = g.score + n
    local t = tierOf(g.score)
    if t > g.tier then
        g.tier = t
        fxMedal(t)
    end
    paintHud()
    if hud and Games.Motion() then hud:Pop("score") end
end

local function crash(g, cause)
    g.lastX, g.lastY = g.dist, g.y
    g.state, g.cause, g.deadT = "dying", cause, 0
    g.queued = false
    if cause == "ground" then
        g.landed, g.dvx, g.vy = true, g.speed * 0.4, 0
        g.y = GROUND + R
        fxCrash(g)
        fxLand(g, g.y)
    else
        g.landed, g.dvx, g.vy = false, -70, 190
        fxCrash(g)
    end
end

-- One fixed step of the flight. Everything that decides the game happens here and nowhere else.
local function sim(g, dt)
    g.time = g.time + dt
    g.wing = g.wing + dt
    if g.state == "play" then
        local track = g.track
        if g.dist >= track.next or g.queued then
            local k = floor(g.dist / 15)
            local slot = k % 96 + 1
            if track.at[slot] ~= k or g.queued then
                track.at[slot], track.x[slot], track.y[slot], track.flap[slot] = k, g.dist, g.y, g.queued
            end
            track.next = (k+1)*15
        end
        if g.queued then
            g.queued = false
            g.vy = FLAP
            g.wing = 0
            g.flaps = g.flaps + 1
            fxFlap(g)
        end
        g.speed = tune(g.passed + 1)
        local oldDist = g.dist
        g.dist = g.dist + g.speed * dt
        local dist = g.dist
        -- which wind are we in?
        local wind = 0
        for i = 1, POOL do
            local q = g.gates[i]
            if q.on and q.zone > 0 and abs(dist - q.zx) < ZONE_W / 2 then wind = q.zone end
        end
        g.wind = wind
        local vy = g.vy
        if wind == 1 then
            vy = vy + (LIFT_MAX - vy) * LIFT_PULL * dt
        elseif wind == 2 then
            vy = vy - (GRAVITY + PUSH) * dt
        else
            vy = vy - GRAVITY * dt
        end
        if vy < FALL_MAX then vy = FALL_MAX elseif vy > RISE_MAX then vy = RISE_MAX end
        local y = g.y + vy * dt
        if y > TOP then
            y = TOP
            if vy > 0 then vy = 0 end
        end
        g.vy, g.y = vy, y
        if y - R <= GROUND then return crash(g, "ground") end
        for i = 1, POOL do
            local q = g.gates[i]
            if q.on then
                local dx = dist - q.wx
                if dx >= 0 and oldDist < q.wx then q.centred = abs(y-vy*dx/g.speed-q.cy) <= 14 end
                if dx > -(HALF + R) and dx < HALF + R then
                    local nx = dx < -HALF and -HALF or (dx > HALF and HALF or dx)
                    local ex = dx - nx
                    local lowTop, upBottom = q.cy - q.gap / 2 - INSET, q.cy + q.gap / 2 + INSET
                    local ey = y > lowTop and (y - lowTop) or 0
                    if ex * ex + ey * ey < R * R then return crash(g, "spire") end
                    ey = y < upBottom and (upBottom - y) or 0
                    if ex * ex + ey * ey < R * R then return crash(g, "spire") end
                    local margin = min(y - lowTop, upBottom - y)
                    if ex * ex + margin * margin < (R + 6) ^ 2 then
                        q.closeY = y < q.cy and lowTop + INSET or upBottom - INSET
                    end
                elseif dx >= HALF + R and not q.passed then
                    q.passed = true
                    g.passed = g.passed + 1
                    g.streak = q.centred and g.streak+1 or 0
                    g.record = max(g.record,g.streak)
                    addScore(g, 1)
                    fxPass(g, q)
                end
                if q.feather then
                    local fx, fy = dist - q.fx, y - q.fy
                    if fx * fx + fy * fy < PICK * PICK then
                        q.feather = false
                        g.feathers = g.feathers + 1
                        fxPick(g, BIRD_X - fx, q.fy)
                        addScore(g, FEATHER_POINTS)
                    end
                end
                if dx > BIRD_X + 60 then q.on = false end -- off the left edge
            end
        end
        fillCourse(g)
    elseif g.state == "dying" then
        g.deadT = g.deadT + dt
        g.dist = g.dist + g.dvx * dt
        g.dvx = g.dvx * (1 - 3.5 * dt)
        if not g.landed then
            g.vy = max(FALL_MAX, g.vy - GRAVITY * dt)
            g.y = g.y + g.vy * dt
            g.angle = g.angle - 8 * dt
            -- come to rest on the ledge, or on top of a spire if that's what is underneath
            local rest = GROUND
            for i = 1, POOL do
                local q = g.gates[i]
                if q.on and abs(g.dist - q.wx) < HALF + 4 then rest = max(rest, q.cy - q.gap / 2) end
            end
            if g.y - R <= rest and g.vy <= 0 then
                g.y, g.landed, g.vy = rest + R, true, 0
                fxLand(g, g.y)
            end
        end
        if g.deadT >= 1.0 and (g.landed or g.deadT >= 2.4) then finish() end
    end
end

-- ---------------------------------------------------------------- starting, flapping, ending
local function newGame(seed)
    local g = {
        state = "ready", seed = seed, rng = Games.Rng(seed),
        y = 214, vy = 0, dist = 0, py = 214, pdist = 0, time = 0, wing = 1, angle = 0,
        score = 0, passed = 0, feathers = 0, flaps = 0, tier = 0, wind = 0,
        speed = tune(1), queued = false, gates = {}, nextGate = 1, lastWx = 0, lastCy = 0, lastZone = 0,
        tint = { 1, 1, 1 },
        streak = 0, record = 0, track = {at={}, x={}, y={}, flap={}, next=0},
    }
    for i = 1, POOL do g.gates[i] = { on = false } end
    fillCourse(g)
    return g
end

local function showCard()
    local g = game
    if not (win and g and g.state == "over") then return end
    if not (win:IsVisible() and tab == "play") then
        g.cardDue = true
        return
    end
    g.cardDue = false
    local m, nextM = MEDALS[g.tier], MEDALS[g.tier + 1]
    local lines = {}
    -- the card holds three lines: where you got to, the tally, then your best (or the next medal on a new best)
    lines[1] = GD.Journey(g.tier)
    if g.record > 0 then lines[1] = lines[1] .. "   ·   " .. Addon.Tr("Perfect") .. "  x" .. g.record end
    lines[2] = Addon.Tr(g.passed == 1 and "%d spire" or "%d spires"):format(g.passed) .. "  ·  " .. Addon.Tr(g.feathers == 1 and "%d golden feather" or "%d golden feathers"):format(g.feathers)
    if g.practice then
        lines[3] = "Practice. Scores are not saved."
    elseif not g.newBest and g.best then
        lines[3] = "Your best: " .. Games.Commas(g.best)
    else
        lines[3] = nextM and Addon.Tr("%s medal at %d"):format(nextM.name, nextM.at) or "Every medal earned!"
    end
    card:Open({
        title = m and Addon.Tr("%s medal"):format(m.name) or (g.cause == "ground" and "Grounded" or "Flight over"),
        tone = m and "win" or nil,
        big = Games.Commas(g.score),
        lines = lines,
        best = g.newBest and true or nil,
        buttons = {
            { "Guild", function() win.tabs:Select("board") end },
            { "Practice", function() reset(g.seed, g) flap() end },
            { "Fly again", function() reset() flap() end },
        },
    })
    local box = card.box
    if box then
        if not box.gdMedal then
            box.gdMedal = box:CreateTexture(nil, "ARTWORK")
            box.gdMedal:SetTexture(MEDIA .. "gd-medals")
            box.gdMedal:SetSize(40, 40)
        end
        box.gdMedal:SetShown(m ~= nil)
        if m then
            box.gdMedal:SetTexCoord((g.tier - 1) * 0.25, g.tier * 0.25, 0, 1)
            box.gdMedal:ClearAllPoints()
            box.gdMedal:SetPoint("RIGHT", box.big, "LEFT", -8, 0)
        end
    end
end

finish = function()
    local g = game
    if not g or g.state == "over" or g.state == "ready" then return end
    g.state = "over"
    g.queued = false
    g.newBest = false
    if not g.practice and g.score > 0 then g.newBest = board:Submit(g.score) and true or false end
    if g.practice then g.practice = max(g.practice, g.score) end
    g.best = g.practice or board:Best()
    paintHud()
    if win then
        snd.Play(g.newBest and "sf-win" or "sf-lose")
        showCard()
    end
    Games.Notify("gryphon")
end

reset = function(seed, previous)
    seed = tonumber(seed) or (time() % 100000) * 7 + floor(frand() * 1000)
    game = newGame(seed)
    if previous then
        game.practice = max(previous.practice or 0, previous.score)
        game.markX, game.markY = previous.lastX, previous.lastY
        game.echo = previous.track
    end
    acc = 0
    if not win then return game end
    if win.paused then win:Resume(true) end
    loop:Stop()
    card:Close()
    clearEffects()
    win.hint:Show()
    hud.blocks.score.label:SetText(game.practice and "Practice" or "SCORE")
    for i = 1, 2 do
        win.sky[i]:SetVertexColor(1, 1, 1)
        win.mountains[i]:SetVertexColor(1, 1, 1)
        win.spires[i]:SetVertexColor(1, 1, 1)
    end
    for i = 1, 3 do win.ground[i]:SetVertexColor(1, 1, 1) end
    for i = 1, POOL do
        local a = win.gateArt[i]
        a.low:SetVertexColor(1, 1, 1)
        a.up:SetVertexColor(0.90, 0.88, 0.92)
    end
    paintHud()
    render(0)
    if Games.Motion() and win.bob and not win.bob:IsPlaying() then win.bob:Play() end
    if win.tools then win.tools:Sync() end
    return game
end

local function begin()
    local g = game
    g.state = "play"
    g.py, g.pdist = g.y, g.dist
    acc = 0
    if win then
        if win.bob and win.bob:IsPlaying() then win.bob:Stop() end
        win.hint:Hide()
        loop:Start()
        if win.tools then win.tools:Sync() end
    end
end

flap = function()
    local g = game
    if not g or (win and (win.paused or tab ~= "play")) then return false end
    if g.state == "ready" then begin() end
    if g.state == "play" then
        g.queued = true
        return true
    end
    return false
end

-- ---------------------------------------------------------------- drawing
local function drawBird(tex, frame, a)
    -- turn the picture by sampling a turned square out of the sprite sheet (works on every client)
    if tex.SetRotation then
        local left = (frame * 128 + 18) / 512
        tex:SetTexCoord(left, left + 92/512, 18/128, 110/128)
        tex:SetRotation(a)
        return
    end
    local c, s = cos(a), sin(a)
    local cx, hu, hv = (frame * 128 + 64) / 512, 45 / 512, 45 / 128
    tex:SetTexCoord(cx + (s - c) * hu, 0.5 - (s + c) * hv, cx - (c + s) * hu, 0.5 - (s - c) * hv,
        cx + (c + s) * hu, 0.5 - (c - s) * hv, cx + (c - s) * hu, 0.5 + (s + c) * hv)
end

local function dressGate(a, q)
    local lowH = q.cy - q.gap / 2
    local upH = H - (q.cy + q.gap / 2)
    a.low:SetHeight(lowH)
    a.low:SetTexCoord(0, 1, 0, lowH / 512)
    a.up:SetHeight(max(1, upH))
    a.up:SetTexCoord(0, 1, max(1, upH) / 512, 0)
    a.low:Show()
    a.up:Show()
    local z = q.zone
    a.beam:SetShown(z > 0)
    for k = 1, 6 do a.chev[k]:SetShown(z > 0) end
    if z == 1 then
        a.beam:SetVertexColor(1.00, 0.80, 0.40, 0.34)
        for k = 1, 6 do
            a.chev[k]:SetVertexColor(1.00, 0.88, 0.50)
            a.chev[k]:SetTexCoord(0, 1, 0, 1)
        end
    elseif z == 2 then
        a.beam:SetVertexColor(0.50, 0.78, 1.00, 0.34)
        for k = 1, 6 do
            a.chev[k]:SetVertexColor(0.70, 0.90, 1.00)
            a.chev[k]:SetTexCoord(0, 1, 1, 0)
        end
    end
    a.pick:SetShown(q.feather)
    a.glow:SetShown(q.feather)
    a.hadFeather = q.feather
end

local SPAN = H - GROUND
local function scrollLayer(list, n, width, offset, y)
    offset = offset % width
    for k = 1, n do
        list[k]:SetPoint("BOTTOMLEFT", world, "BOTTOMLEFT", (k - 1) * (width - 1) - offset, y)
    end
end

-- Draws one frame. dt only moves the effects along; the flight is already decided by sim().
render = function(dt)
    local g = game
    if not (win and g) then return false end
    local blend = (g.state == "play" or g.state == "dying") and min(1, acc / SLICE) or 1
    local y = g.py + (g.y - g.py) * blend
    local dist = g.pdist + (g.dist - g.pdist) * blend
    local busy = false
    -- A short updraft / downdraft wake, sampled on the flight clock.
    -- It stays behind the rider, leaving the next spire unobstructed.
    if g.wind > 0 and g.state == "play" and Games.Motion() and g.time >= (g.nextWake or 0) then
        g.nextWake = g.time + .036
        local hot = g.wind == 1
        for j=-1,1,2 do
            emit(3, BIRD_X-12, y+8*j, -g.speed, hot and -55 or 55, .32, 9, -6, hot and 1 or .23, .8, hot and .23 or 1, .87, 0)
        end
    end

    scrollLayer(win.sky, 2, 1024, dist * 0.05, 0)
    scrollLayer(win.mountains, 2, 1024, dist * 0.16, GROUND - 6)
    scrollLayer(win.spires, 2, 1024, dist * 0.40, GROUND - 8)
    scrollLayer(win.ground, 3, 512, dist, -4)

    -- gates, winds and golden feathers
    local now = Games.Motion() and g.time or 0
    local target
    for i = 1, POOL do
        local q, a = g.gates[i], win.gateArt[i]
        if q.on then
            if q.fresh then
                q.fresh = false
                dressGate(a, q)
            end
            local sx = q.wx - dist + BIRD_X
            local line = (g.state == "play" or g.state == "ready") and not q.passed and q.i == g.passed+1 and sx < W+20 and sx > BIRD_X
            if line then
                local align = abs(y-q.cy) <= 14
                if a.align ~= align then
                    a.align = align
                    if align then a.centre:SetVertexColor(.32,1,.75) else a.centre:SetVertexColor(.80,.92,1) end
                end
                target = a
                local fade = min(1, (sx - BIRD_X) / 44)
                a.centre:SetPoint("CENTER",world,"BOTTOMLEFT",sx,q.cy)
                a.centre:SetAlpha(fade)
                if win.sight.gate ~= a then
                    win.sight.gate = a
                    win.sight:SetPoint("CENTER", a.centre)
                end
                if win.sight.fade ~= fade or win.sight.align ~= align then
                    win.sight.fade, win.sight.align = fade, align
                    win.sight:SetAlpha(fade * .48)
                    for j = 1, 2 do
                        win.sight[j]:SetAlpha(fade * (align and 1 or .28))
                    end
                end
            end
            if a.centre:IsShown() ~= line then a.centre:SetShown(line) end
            a.low:SetPoint("TOP", world, "BOTTOMLEFT", sx, q.cy - q.gap / 2)
            a.up:SetPoint("BOTTOM", world, "BOTTOMLEFT", sx, q.cy + q.gap / 2)
            if q.zone > 0 then
                local zx = q.zx - dist + BIRD_X
                a.beam:SetPoint("BOTTOM", world, "BOTTOMLEFT", zx, GROUND - 4)
                local dir = q.zone == 1 and 1 or -1
                for k = 1, 6 do
                    local col = k % 2
                    local frac = (floor((k - 1) / 2) / 3 + col / 6 + dir * now * 0.42) % 1
                    local ch = a.chev[k]
                    ch:SetPoint("CENTER", world, "BOTTOMLEFT", zx + (col == 0 and -27 or 27), GROUND + frac * SPAN)
                    ch:SetAlpha(sin(frac * pi) * 0.9)
                end
            end
            if q.feather then
                local fx, fy = q.fx - dist + BIRD_X, q.fy
                a.pick:SetPoint("CENTER", world, "BOTTOMLEFT", fx, fy)
                a.glow:SetPoint("CENTER", world, "BOTTOMLEFT", fx, fy)
                a.glow:SetAlpha(0.55 + 0.25 * sin(now * 6 + i))
            elseif a.hadFeather then
                a.hadFeather = false
                a.pick:Hide()
                a.glow:Hide()
            end
        elseif a.shown ~= false then
            a.centre:Hide()
            a.low:Hide() a.up:Hide() a.beam:Hide() a.pick:Hide() a.glow:Hide()
            for k = 1, 6 do a.chev[k]:Hide() end
        end
        a.shown = q.on
    end

    if win.sight:IsShown() ~= (target ~= nil) then
        win.sight:SetShown(target ~= nil)
        for j = 1, 2 do win.sight[j]:SetShown(target ~= nil) end
    end

    local path, trace = win.path, g.echo
    local used = 0
    if trace and g.state == "play" then
        local start = floor(dist/15)
        for k = start, start + 32 do
            local slot = k % 96 + 1
            if trace.at[slot] == k then
                local dx = trace.x[slot]-dist
                if dx > 20 and dx < W-BIRD_X-8 then
                    used = used+1
                    local t = path[used]
                    local lifted = trace.flap[slot]
                    if t.lifted ~= lifted then
                        t.lifted = lifted
                        t:SetTexture(MEDIA .. (lifted and "gd-chevron" or "sb-ball"))
                        local size = lifted and 18 or 6
                        t:SetSize(size,size)
                        if lifted then t:SetVertexColor(.35,1,1) else t:SetVertexColor(.79,.92,1) end
                    end
                    t:SetAlpha((lifted and .94 or .51) * min(1,(dx-20)/22))
                    t:SetPoint("CENTER",world,"BOTTOMLEFT",BIRD_X+dx,trace.y[slot])
                    if used > path.count then t:Show() end
                end
            end
        end
        if g.markX and not g.beyond and dist > g.markX then
            g.beyond = true
            Games.Glint(win.bird, "sky", 55, true)
            Games.Pop(hud.blocks.score.label, 1.26, .24)
        end
    end
    for i = used+1, path.count do path[i]:Hide() end
    path.count = used
    local mark = win.retryMark
    local target = g.markX and g.markX - dist + BIRD_X
    if target and target > -20 and target < W + 20 then
        mark:SetPoint("CENTER", world, "BOTTOMLEFT", target, g.markY)
        if not mark:IsShown() then mark:Show() end
    elseif mark:IsShown() then mark:Hide() end

    -- the gryphon
    local frame
    if g.state == "dying" or g.state == "over" then
        frame = 3
    else
        local target = max(-0.62, min(0.36, g.vy / 640))
        g.angle = g.angle + (target - g.angle) * min(1, dt * 11)
        local w = g.wing
        if g.state == "ready" then
            frame = 1
        elseif w < 0.10 then
            frame = 2
        elseif g.vy < -300 then
            frame = 0
        else
            local ph = (w - 0.10) % 0.5
            frame = ph < 0.12 and 1 or ph < 0.27 and 0 or ph < 0.38 and 1 or 2
        end
    end
    drawBird(win.bird, frame, Games.Motion() and g.angle or 0)
    win.bird:SetPoint("CENTER", world, "BOTTOMLEFT", BIRD_X, y)
    win.shadow:SetPoint("CENTER", world, "BOTTOMLEFT", BIRD_X, GROUND - 3)
    local high = min(1, max(0, (y - GROUND) / 300))
    win.shadow:SetSize(44 - high * 20, 9 - high * 3)
    win.shadow:SetAlpha(0.42 - high * 0.30)

    -- effects
    for i = 1, PARTS do
        local p = parts[i]
        if p.on then
            p.life = p.life - dt
            if p.life <= 0 then
                p.on = false
                p.t:Hide()
            else
                busy = true
                p.vy = p.vy + p.grav * dt
                if p.kind == 1 then
                    p.vx = p.vx * (1 - 1.6 * dt)
                    if p.vy < -70 then p.vy = -70 end -- feathers drift down, they don't drop
                    p.rot = p.rot + p.vr * dt
                    if p.t.SetRotation then p.t:SetRotation(p.rot) end
                end
                p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                local k = p.life / p.max
                p.t:SetAlpha(p.a * (k < 0.5 and k * 2 or 1))
                if p.grow ~= 0 then
                    local s = p.size + p.grow * (1 - k)
                    p.t:SetSize(s, s)
                end
                p.t:SetPoint("CENTER", world, "BOTTOMLEFT", p.x, p.y)
            end
        end
    end
    for i = 1, #floats do
        local fl = floats[i]
        if fl.life > 0 then
            fl.life = fl.life - dt
            if fl.life <= 0 then
                fl.chip:Hide()
            else
                busy = true
                if Games.Motion() then fl.y = min(H - 12, fl.y + 46 * dt) end
                fl.chip:SetPoint("CENTER", world, "BOTTOMLEFT", fl.x, fl.y)
                fl.chip:SetAlpha(min(1, fl.life * 3))
            end
        end
    end
    if banner.life > 0 then
        banner.life = banner.life - dt
        if banner.life <= 0 then
            banner.chip:Hide()
        else
            busy = true
            banner.chip:SetAlpha(min(1, banner.life * 2.5))
        end
    end
    if shakeT > 0 then
        shakeT = shakeT - dt
        if shakeT <= 0 then
            world:SetPoint("TOPLEFT", win.field, "TOPLEFT", 0, 0)
        else
            busy = true
            local k = shakeAmp * shakeT / 0.32
            world:SetPoint("TOPLEFT", win.field, "TOPLEFT", sin(shakeT * 91) * k, cos(shakeT * 73) * k * 0.7)
        end
    end

    -- the time of day follows your medals
    local want, cur = TINTS[g.tier], g.tint
    local dr, dg, db = want[1] - cur[1], want[2] - cur[2], want[3] - cur[3]
    if abs(dr) + abs(dg) + abs(db) > 0.004 then
        busy = true
        local k = min(1, dt * 1.2)
        cur[1], cur[2], cur[3] = cur[1] + dr * k, cur[2] + dg * k, cur[3] + db * k
        local r, gg, b = cur[1], cur[2], cur[3]
        for i = 1, 2 do
            win.sky[i]:SetVertexColor(r, gg, b)
            win.mountains[i]:SetVertexColor(r, gg, b)
            win.spires[i]:SetVertexColor(r, gg, b)
        end
        -- the things you can hit keep most of their daylight so they always stand out
        local r2, g2, b2 = 0.55 + r * 0.45, 0.55 + gg * 0.45, 0.55 + b * 0.45
        for i = 1, 3 do win.ground[i]:SetVertexColor(r2, g2, b2) end
        for i = 1, POOL do
            win.gateArt[i].low:SetVertexColor(r2, g2, b2)
            win.gateArt[i].up:SetVertexColor(r2 * 0.90, g2 * 0.88, b2 * 0.92)
        end
    end
    return busy
end

-- One frame: catch the flight up in fixed steps, then draw.
local function tick(dt)
    local g = game
    if not g then return end
    if g.state == "play" or g.state == "dying" then
        acc = acc + dt
        local n = 0
        while acc >= SLICE - 1e-9 and n < 8 do
            g.py, g.pdist = g.y, g.dist
            sim(g, SLICE)
            acc, n = acc - SLICE, n + 1
            if g.state == "over" then break end
        end
        if n == 8 then acc = 0 end
    end
    local busy = render(dt)
    -- once the flight is over and the last feather has settled, there is nothing left to move
    if (g.state == "over" or g.state == "ready") and not busy and loop then loop:Stop() end
end

-- ---------------------------------------------------------------- the window
local function layer(parent, n, file, w, h, drawLayer, sub)
    local list = {}
    for i = 1, n do
        local t = parent:CreateTexture(nil, drawLayer, nil, sub)
        t:SetTexture(MEDIA .. file)
        t:SetSize(w, h)
        list[i] = t
    end
    return list
end

-- Horde players fly a wind rider. Asked when the window is built or a flight ends, never at file load.
local function horde() return UnitFactionGroup ~= nil and UnitFactionGroup("player") == "Horde" end
local function helpLines()
    return {
        horde() and "Fly your wind rider through the gaps in the spires." or "Fly your gryphon through the gaps in the spires.",
        "Click or press Space to flap.",
        "Warm winds lift you. Cold gusts push you down.",
        "Grab golden feathers for bonus points.",
    }
end
-- how far that flight would have taken you on a real flight path, by medal (index 0 is no medal)
local JOURNEY = {
    Alliance = { [0] = "Barely out of Ironforge.", "As far as Loch Modan.", "All the way to Menethil Harbor.", "Stormwind in sight!", "Ironforge to Booty Bay without a rest." },
    Horde = { [0] = "Barely out of Orgrimmar.", "As far as the Crossroads.", "All the way to Thunder Bluff.", "Gadgetzan in sight!", "Orgrimmar to Booty Bay without a rest." },
}
function GD.Journey(tier) return JOURNEY[horde() and "Horde" or "Alliance"][tier or 0] end

local function build()
    local f = Kit.Window("FojjiCoreGryphon", "Gryphon Dash", W + 48, H + 178)
    f:SetFrameStrata("DIALOG")
    win = f
    GD.win = f
    local th = Games.Dress(f, "gryphon") or Games.Themes.gryphon
    snd = Games.Sound("gryphon", f)

    local play = CreateFrame("Frame", nil, f)
    play:SetPoint("TOPLEFT", 0, -74) play:SetPoint("BOTTOMRIGHT")
    local boardPage = CreateFrame("Frame", nil, f)
    boardPage:SetPoint("TOPLEFT", 0, -74) boardPage:SetPoint("BOTTOMRIGHT")
    boardPage:Hide()
    f.play, f.boardPage = play, boardPage

    hud = Games.Hud(play, { { "SCORE", "score", "LEFT" }, { "NEXT MEDAL", "next", "CENTER" }, { "BEST", "best", "RIGHT" } })
    hud:SetPoint("TOPLEFT", 24, -2) hud:SetPoint("TOPRIGHT", -24, -2)
    f.hud = hud
    hud.medals = {}
    for i = 1, #MEDALS do
        local t = hud:CreateTexture(nil, "ARTWORK")
        t:SetTexture(MEDIA .. "gd-medals", nil, nil, "TRILINEAR")
        t:SetSize(28,28)
        t:SetTexCoord((i - 1) * .25, i * .25, 0, 1)
        local inset = (i == 1 or i == 4) and 175 or 141
        t:SetPoint("CENTER", hud, "CENTER", i <= 2 and -inset or inset, 0)
        hud.medals[i] = t
    end
    local rail = hud:CreateTexture(nil, "ARTWORK")
    rail:SetPoint("BOTTOM", 0, 0)
    rail:SetSize(148, 2)
    rail:SetColorTexture(.18,.22,.28,.9)
    hud.track = hud:CreateTexture(nil, "OVERLAY")
    hud.track:SetPoint("LEFT",rail);hud.track:SetHeight(2);hud.track:SetColorTexture(1,1,1,1)

    local field = CreateFrame("Frame", nil, play)
    field:SetSize(W, H)
    field:SetPoint("TOPLEFT", 24, -50)
    if field.SetClipsChildren then field:SetClipsChildren(true) end
    f.field = field
    local back = field:CreateTexture(nil, "BACKGROUND", nil, -8)
    back:SetAllPoints()
    back:SetColorTexture(0.18, 0.38, 0.66, 1)
    local edge = CreateFrame("Frame", nil, play)
    edge:SetPoint("TOPLEFT", field, -1, 1) edge:SetPoint("BOTTOMRIGHT", field, 1, -1)
    edge:SetFrameLevel(field:GetFrameLevel() + 40)
    Kit.Edge(edge, th.accent, 0.8)

    world = CreateFrame("Frame", nil, field)
    world:SetSize(W, H)
    world:SetPoint("TOPLEFT", field, "TOPLEFT", 0, 0)
    f.world = world
    f.sky = layer(world, 2, "gd-sky", 1024, H, "BACKGROUND", -7)
    f.mountains = layer(world, 2, "gd-mountains", 1024, 256, "BACKGROUND", -5)
    f.spires = layer(world, 2, "gd-spires", 1024, 256, "BACKGROUND", -3)
    f.ground = layer(world, 3, "gd-ground", 512, 32, "ARTWORK", 3)
    f.gateArt = {}
    for i = 1, POOL do
        local a = { chev = {} }
        a.centre = world:CreateTexture(nil, "ARTWORK", nil, 1)
        a.centre:SetTexture(MEDIA .. "arc-pulse",nil,nil,"TRILINEAR")
        a.centre:SetSize(38,38)
        a.centre:Hide()
        a.beam = world:CreateTexture(nil, "BORDER", nil, 0)
        a.beam:SetTexture(MEDIA .. "gd-beam")
        a.beam:SetSize(ZONE_W, H)
        for k = 1, 6 do
            local ch = world:CreateTexture(nil, "BORDER", nil, 2)
            ch:SetTexture(MEDIA .. "gd-chevron")
            ch:SetSize(26, 26)
            a.chev[k] = ch
        end
        a.low = world:CreateTexture(nil, "ARTWORK", nil, 0)
        a.low:SetTexture(MEDIA .. "gd-skygate", nil, nil, "TRILINEAR")
        a.low:SetWidth(64)
        a.up = world:CreateTexture(nil, "ARTWORK", nil, 0)
        a.up:SetTexture(MEDIA .. "gd-skygate", nil, nil, "TRILINEAR")
        a.up:SetWidth(64)
        a.up:SetVertexColor(0.90, 0.88, 0.92)
        a.glow = world:CreateTexture(nil, "ARTWORK", nil, 5)
        a.glow:SetTexture(GLOW)
        a.glow:SetBlendMode("ADD")
        a.glow:SetVertexColor(1, 0.84, 0.35)
        a.glow:SetSize(46, 46)
        a.pick = world:CreateTexture(nil, "ARTWORK", nil, 6)
        a.pick:SetTexture(MEDIA .. "gd-feather")
        a.pick:SetVertexColor(1, 0.86, 0.30)
        a.pick:SetSize(30, 30)
        if a.pick.SetRotation then a.pick:SetRotation(0.9) end
        a.low:Hide() a.up:Hide() a.beam:Hide() a.pick:Hide() a.glow:Hide()
        for k = 1, 6 do a.chev[k]:Hide() end
        a.shown = false
        f.gateArt[i] = a
    end
    f.sight = world:CreateTexture(nil, "ARTWORK", nil, 0)
    f.sight:SetTexture(GLOW)
    f.sight:SetVertexColor(.01,.08,.18)
    f.sight:SetSize(90,64)
    for i = 1, 2 do
        local t = world:CreateTexture(nil, "ARTWORK", nil, 2)
        t:SetTexture(MEDIA .. "arc-sheen",nil,nil,"TRILINEAR")
        t:SetPoint("CENTER", f.sight, "CENTER", i == 1 and -21 or 21, 0)
        t:SetSize(29,10)
        t:SetVertexColor(.89,.99,1)
        f.sight[i] = t
    end
    f.shadow = world:CreateTexture(nil, "ARTWORK", nil, 4)
    f.shadow:SetTexture(GLOW)
    f.shadow:SetVertexColor(0, 0, 0)
    for i = 1, PARTS do
        local t = world:CreateTexture(nil, "OVERLAY", nil, 1)
        t:Hide()
        parts[i] = { t = t, on = false, kind = 0 }
    end
    f.path = {count=0}
    for i = 1, 33 do
        local t = world:CreateTexture(nil, "OVERLAY")
        t:Hide()
        f.path[i] = t
    end
    f.retryMark = world:CreateTexture(nil, "OVERLAY", nil, 2)
    f.retryMark:SetTexture(MEDIA .. (horde() and "gd-rider" or "gd-falcon"), nil, nil, "TRILINEAR")
    f.retryMark:SetSize(48, 48)
    f.retryMark:SetVertexColor(.65, .88, 1, .52)
    drawBird(f.retryMark, 1, 0)
    f.retryMark:Hide()
    f.bird = world:CreateTexture(nil, "OVERLAY", nil, 3)
    f.bird:SetTexture(MEDIA .. (horde() and "gd-rider" or "gd-falcon"), nil, nil, "TRILINEAR")
    f.bird:SetSize(64, 64)
    -- a gentle bob while waiting for the first flap (an animation, so no loop needs to run)
    f.bob = f.bird:CreateAnimationGroup()
    local lift = f.bob:CreateAnimation("Translation")
    lift:SetOffset(0, 9)
    lift:SetDuration(0.55)
    if lift.SetSmoothing then lift:SetSmoothing("IN_OUT") end
    f.bob:SetLooping("BOUNCE")

    local fx = CreateFrame("Frame", nil, field)
    fx:SetAllPoints()
    fx:SetFrameLevel(world:GetFrameLevel() + 20)
    f.fx = fx
    f.flash = fx:CreateTexture(nil, "OVERLAY")
    f.flash:SetAllPoints()
    f.flash:SetColorTexture(1, 1, 1, 1)
    f.flash:SetAlpha(0)
    f.flash.anim = f.flash:CreateAnimationGroup()
    local fade = f.flash.anim:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.5)
    fade:SetToAlpha(0)
    fade:SetDuration(0.28)
    floats = {}
    for i = 1, 3 do
        local chip = Games.Chip(fx, 34, 20)
        chip.text:SetText("")
        chip:Hide()
        floats[i] = { chip = chip, life = 0, x = 0, y = 0 }
    end
    banner = { life = 0, chip = Games.Chip(fx, 196, 30) }
    banner.chip:SetPoint("TOP", fx, "TOP", 0, -16)
    banner.chip.text:ClearAllPoints()
    banner.chip.text:SetPoint("CENTER", 13, 0)
    Kit.SetFont(banner.chip.text, 14)
    banner.icon = banner.chip:CreateTexture(nil, "ARTWORK")
    banner.icon:SetTexture(MEDIA .. "gd-medals")
    banner.icon:SetSize(26, 26)
    banner.icon:SetPoint("LEFT", 8, 0)
    banner.chip:Hide()
    f.banner = banner
    f.hint = Games.Chip(fx, 250, 28)
    Kit.SetFont(f.hint.text, 13)
    f.hint.text:SetText("Click or press Space to flap")
    local hintW = max(250, f.hint.text:GetStringWidth() + 30)
    f.hint:SetWidth(hintW)
    f.hint:SetPoint("CENTER", fx, "BOTTOMLEFT", min(W / 2, 436 - hintW / 2), 96)
    f.hint:SetEdge(th.accent[1], th.accent[2], th.accent[3], 0.9)

    field:EnableMouse(true)
    field:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then flap() end end)
    card = Games.ResultCard(field)
    f.card = card

    local help = Kit.Text(play, 11, { 0.72, 0.74, 0.78 }, "LEFT")
    help:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 2, -9)
    help:SetText("Warm winds lift you. Cold gusts push you down.")
    local again = Kit.Button(play, "Start again", nil, 24, function() reset() end)
    again:SetPoint("BOTTOMRIGHT", -24, 12)
    f.flightStats = Kit.Text(play, 11, Games.Gold, "LEFT")
    f.flightStats:SetPoint("TOPRIGHT",field,"BOTTOMRIGHT",-again:GetWidth()-12,-9)
    help:SetPoint("TOPRIGHT", f.flightStats, "TOPLEFT", -8, 0)
    help:SetJustifyV("TOP")
    help:SetWordWrap(true)
    if help.SetMaxLines then help:SetMaxLines(2) end

    local panel = board:Panel(boardPage)
    panel:SetAllPoints(boardPage)

    loop = Games.Loop(f, tick)
    Games.Pausable(f, {
        running = function() return game ~= nil and game.state == "play" and tab == "play" end,
        cover = field, countdown = 3, loop = loop,
    })
    -- a paused flight must not carry on behind the leaderboard
    local resume = f.Resume
    f.Resume = function(self, now)
        if tab ~= "play" then return false end
        return resume(self, now)
    end
    Games.Keys(f, function(key)
        if key ~= "SPACE" then return end
        if game and game.state == "over" then reset() end
        flap()
    end, nil, function(key)
        if key ~= "SPACE" or tab ~= "play" or not game then return false end
        -- mid-flight Space is always ours; otherwise only while the mouse is on the window, so you can still jump
        return game.state == "play" or f:IsMouseOver()
    end)
    -- ending a flight puts the gryphon back at the start; the flight is not scored
    Games.HeaderTools(f, { help = helpLines(), sound = "gryphon", pause = true, endGame = {
        active = function() return game ~= nil and tab == "play" and (game.state == "play" or game.state == "dying") end,
        finish = function() reset() end,
        ask = "End this flight? It won't be scored.",
        tip = "Stop this flight. It won't be scored.",
    } })

    f.tabs = Kit.Tabs(f, { { "play", "Fly" }, { "board", "Guild leaderboard" } }, function(k)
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
        if game.state == "ready" and Games.Motion() and f.bob and not f.bob:IsPlaying() then f.bob:Play() end
        if game.cardDue then showCard() end
    end)
    f:HookScript("OnHide", function()
        -- closing mid-tumble: settle the flight now, the result is waiting when you come back
        if game and game.state == "dying" then finish() end
        if f.bob and f.bob:IsPlaying() then f.bob:Stop() end
        clearEffects()
    end)
    Games.Window(f, "gryphon")
    f.tabs:Select("play")
    return f
end

function GD.Toggle()
    if not win then
        build()
        win:Show()
        return
    end
    win:SetShown(not win:IsShown())
end

local function drawTile(tile, size)
    if tile.gryphonArt then return end
    tile.gryphonArt = true
    local t = tile:CreateTexture(nil, "ARTWORK")
    t:SetTexture(MEDIA .. (horde() and "gd-rider" or "gd-falcon"), nil, nil, "TRILINEAR")
    t:SetTexCoord(18 / 512, 110 / 512, 18 / 128, 110 / 128)
    t:SetPoint("CENTER")
    t:SetSize(36, 36)
end

Games.Register({
    key = "gryphon", name = "Gryphon Dash", category = "arcade", order = 70, players = "1",
    desc = "Flap through the spires and ride the warm winds.",
    draw = drawTile, cover = "cover-gryphon", theme = "gryphon",
    slash = { "gryphon", "dash", "flap" },
    open = function() GD.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        local best = board:Best()
        if not best then return { stat = "No flights yet" } end
        local m = MEDALS[tierOf(best)]
        return { stat = Addon.Tr("Best %s"):format(Games.Commas(best)) .. (m and ("  " .. m.name) or "") }
    end,
})

-- test hooks
function GD._state() return game end
function GD._step(dt) tick(dt) end
function GD._new(seed) return reset(seed) end
function GD._flap() return flap() end
function GD._finish() finish() end
function GD._loop() return loop end
-- runs n fixed steps of a flight without drawing (g defaults to the current flight)
function GD._sim(n, g)
    g = g or game
    for _ = 1, n or 1 do
        if g.state ~= "play" and g.state ~= "dying" then break end
        g.py, g.pdist = g.y, g.dist
        sim(g, SLICE)
    end
    return g
end
GD._rules = { W = W, H = H, GROUND = GROUND, R = R, HALF = HALF, INSET = INSET, SLICE = SLICE, GRAVITY = GRAVITY, FLAP = FLAP,
    BIRD_X = BIRD_X, ZONE_W = ZONE_W, LIFT_MAX = LIFT_MAX, POOL = POOL, TOP = TOP, PICK = PICK, FEATHER_POINTS = FEATHER_POINTS }
