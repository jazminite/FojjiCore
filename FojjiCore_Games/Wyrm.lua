local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not (FDJ and Games.Loop and Games.Pausable and Games.Scores and Games.Register) then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media
local commas = Games.Commas

-- Wyrm: steer a growing wyrm around the field, eat sheep, don't hit yourself or the walls.
--   sky (The Barrens)             the edges wrap around
--   cavern (Wailing Caverns)      the edges are solid
--   gauntlet (Blackrock Depths)   solid edges, plus rocks that move to a new layout every 5 meals
-- Nothing here runs until the window is opened, and the loop only runs while the wyrm is moving.
-- Saved in FojjiCoreDB.wyrm = { best = { [mode] = score }, longest, diff, mouse, boards (guild boards) }.
local WY = {}
Games.Wyrm = WY

local floor, min, max, abs, sin, cos, pi = math.floor, math.min, math.max, math.abs, math.sin, math.cos, math.pi
local rand = math.random

local COLS, ROWS, CELL = 24, 18, 20
local NCELL = COLS * ROWS
local FW, FH = COLS * CELL, ROWS * CELL
local CAP = 512            -- ring buffer size for the body (the field only holds 432)
local SEG, HEAD = 24, 34   -- drawn sizes
local SLOW = 0.7           -- how fast time runs after a mana crystal
local SLOW_TIME, COMBO_TIME, RAM_TIME, CRYSTAL_TIME, EGG_TIME, WARN_TIME = 6, 3, 6, 9, 10, 2
local LIFE = { 0, RAM_TIME, CRYSTAL_TIME, EGG_TIME }
local RAM_CHANCE, CRYSTAL_CHANCE = 0.12, 0.08

local RIGHT, DOWN, LEFT, UP = 1, 2, 3, 4
local DX = { 1, 0, -1, 0 }
local DY = { 0, 1, 0, -1 }
local OPP = { 3, 4, 1, 2 }
local ANG = { 0, -pi / 2, pi, pi / 2 }   -- the head art faces right
local DIRKEY = { RIGHT = RIGHT, D = RIGHT, DOWN = DOWN, S = DOWN, LEFT = LEFT, A = LEFT, UP = UP, W = UP }

local MODES = {
    sky = { name = "The Barrens", rule = "Fly off one side, come back on the other." },
    cavern = { name = "Wailing Caverns", rule = "Don't touch the walls." },
    gauntlet = { name = "Blackrock Depths", rule = "Walls, and rocks that move as you eat." },
}
local MODE_ORDER = { "sky", "cavern", "gauntlet" }
local DIFFS = {
    { name = "Hatchling", base = 6, mult = 1, note = "Nice and slow." },
    { name = "Drake", base = 8, mult = 1.5, note = "Faster. Sheep are worth more." },
    { name = "Wyrm", base = 10, mult = 2, note = "Fast. Sheep are worth double." },
}
local SHEEP, RAM, CRYSTAL, EGG = 1, 2, 3, 4
local ITEM_ART = { "wy-sheep", "wy-ram", "wy-crystal", "wy-egg" }
local ITEM_SIZE = { 25, 28, 24, 23 }
local ITEM_PTS = { 10, 50, 0, 25 }
local ITEM_GLOW = { false, { 1, 0.80, 0.25 }, { 0.35, 0.65, 1 }, { 0.70, 0.45, 1 } }
local CAUSE = { wall = "You hit the wall", rock = "You hit a rock", self = "You bit your own tail", full = "You filled the whole field!" }

-- Gauntlet rock layouts: lists of rectangles { x1, y1, x2, y2 } (columns 1-24, rows 1-18).
-- Rocks stay two cells clear of the walls so there is always a way round.
local LAYOUTS = {
    { name = "Four Stones", { 6, 5, 7, 6 }, { 18, 5, 19, 6 }, { 6, 13, 7, 14 }, { 18, 13, 19, 14 } },
    { name = "Twin Walls", { 7, 6, 18, 6 }, { 7, 13, 18, 13 } },
    { name = "Pillars", { 8, 3, 8, 7 }, { 8, 12, 8, 16 }, { 17, 3, 17, 7 }, { 17, 12, 17, 16 }, { 12, 9, 13, 10 } },
    { name = "Crossroads", { 12, 3, 13, 6 }, { 12, 13, 13, 16 }, { 4, 9, 9, 10 }, { 16, 9, 21, 10 } },
    { name = "Corners", { 4, 4, 9, 4 }, { 4, 5, 4, 7 }, { 16, 4, 21, 4 }, { 21, 5, 21, 7 }, { 4, 15, 9, 15 }, { 4, 12, 4, 14 },
        { 16, 15, 21, 15 }, { 21, 12, 21, 14 } },
    { name = "Stepping Stones", { 3, 4, 3, 4 }, { 7, 4, 7, 4 }, { 11, 4, 11, 4 }, { 14, 4, 14, 4 }, { 18, 4, 18, 4 }, { 22, 4, 22, 4 },
        { 5, 8, 5, 8 }, { 9, 8, 9, 8 }, { 16, 8, 16, 8 }, { 20, 8, 20, 8 }, { 5, 11, 5, 11 }, { 9, 11, 9, 11 }, { 16, 11, 16, 11 },
        { 20, 11, 20, 11 }, { 3, 15, 3, 15 }, { 7, 15, 7, 15 }, { 11, 15, 11, 15 }, { 14, 15, 14, 15 }, { 18, 15, 18, 15 }, { 22, 15, 22, 15 } },
    { name = "The Gates", { 9, 3, 9, 7 }, { 9, 12, 9, 16 }, { 16, 3, 16, 7 }, { 16, 12, 16, 16 }, { 3, 9, 6, 10 }, { 19, 9, 22, 10 } },
    { name = "The Winding Way", { 3, 5, 15, 5 }, { 10, 9, 22, 9 }, { 3, 14, 15, 14 }, { 19, 3, 19, 5 }, { 6, 9, 6, 11 }, { 19, 13, 19, 16 } },
}
WY.Layouts = LAYOUTS

-- ---------------------------------------------------------------- saved things and boards
local function store()
    FojjiCoreDB.wyrm = FojjiCoreDB.wyrm or {}
    local s = FojjiCoreDB.wyrm
    s.best = s.best or {}
    if not DIFFS[s.diff or 0] then s.diff = 2 end
    return s
end

local boards = {}
for _, m in ipairs(MODE_ORDER) do
    boards[m] = Games.Scores.Make("WY", "wyrm", {
        sub = m, max = 500000,
        format = function(v, x) return commas(v) .. (x and x ~= "" and ("  |cffaeb3bc" .. x .. "|r") or "") end,
        title = "YOUR BEST IN " .. MODES[m].name:upper(),
        note = "Faster speeds score more.",
    })
end
WY.boards = boards

-- ---------------------------------------------------------------- the game itself
local game                       -- the current game, or nil on the menu
local bx, by = {}, {}            -- body cells in a ring; the head is at game.head
local occ = {}                   -- cell -> how many body segments are on it
local rock = {}                  -- cell -> 0 clear, 1 solid rock, 2 a rock that is still arriving
local rockC, rockS = {}, {}      -- the rocks of the current layout: cell and state
local itemC, itemT = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }   -- where each kind of food is (0 = none) and how long it stays
local bulge = { -1, -1, -1, -1 } -- eat bulges travelling down the body, in segments from the head

local win, loop, V, snd
local forcing = false
local fx = {}                    -- drawing calls, filled in once the window exists

local function cellOf(x, y) return (y - 1) * COLS + x end
local function mouseOn() return game ~= nil and game.mouse == true end

local function freeCell()
    local g = game
    local hx, hy = bx[g.head], by[g.head]
    for _ = 1, 60 do
        local c = rand(1, NCELL)
        if occ[c] == 0 and rock[c] == 0 and c ~= itemC[1] and c ~= itemC[2] and c ~= itemC[3] and c ~= itemC[4] then
            local x = (c - 1) % COLS + 1
            local y = (c - x) / COLS + 1
            if abs(x - hx) > 2 or abs(y - hy) > 2 then return c end
        end
    end
    local start = rand(1, NCELL)
    for o = 0, NCELL - 1 do
        local c = (start + o - 1) % NCELL + 1
        if occ[c] == 0 and rock[c] == 0 and c ~= itemC[1] and c ~= itemC[2] and c ~= itemC[3] and c ~= itemC[4] then return c end
    end
    return nil
end

local function placeItem(k, life)
    local c = freeCell()
    if not c then return false end
    itemC[k], itemT[k] = c, life or 0
    fx.item(k, c)
    return true
end
local function removeItem(k, fizzle)
    local c = itemC[k]
    if c == 0 then return end
    itemC[k], itemT[k] = 0, 0
    fx.itemGone(k, c, fizzle)
end

local function setLayout(n, solid)
    local g = game
    for k = 1, g.rockN do rock[rockC[k]] = 0 end
    fx.rocksGone()
    local L = LAYOUTS[n]
    local count = 0
    for _, r in ipairs(L) do
        for y = r[2], r[4] do
            for x = r[1], r[3] do
                local c = cellOf(x, y)
                if rock[c] == 0 then
                    count = count + 1
                    rockC[count], rockS[count] = c, solid and 1 or 2
                    rock[c] = solid and 1 or 2
                end
            end
        end
    end
    g.layout, g.rockN = n, count
    g.arriving = solid and 0 or count
    g.warnT = solid and 0 or WARN_TIME
    fx.rocks()
    -- food never sits under a rock
    for k = 1, 4 do
        local c = itemC[k]
        if c ~= 0 and rock[c] ~= 0 then
            local life = itemT[k]
            removeItem(k)
            placeItem(k, life)
        end
    end
end

-- arriving rocks turn solid once their warning is over, but never on top of the wyrm or right under its nose
local function settleRocks()
    local g = game
    local hx, hy = bx[g.head], by[g.head]
    for k = 1, g.rockN do
        if rockS[k] == 2 then
            local c = rockC[k]
            local x = (c - 1) % COLS + 1
            local y = (c - x) / COLS + 1
            if occ[c] == 0 and (abs(x - hx) > 2 or abs(y - hy) > 2) then
                rockS[k], rock[c] = 1, 1
                g.arriving = g.arriving - 1
                fx.rockSolid(k)
            end
        end
    end
end

local function speedFor(g)
    local base = DIFFS[g.diff].base
    return min(base + 0.25 * g.meals, base + 6)
end

local function newGame(mode, diff)
    local s = store()
    mode = MODES[mode] and mode or "sky"
    diff = DIFFS[diff or 0] and diff or s.diff
    s.diff = diff
    for c = 1, NCELL do occ[c], rock[c] = 0, 0 end
    for k = 1, 4 do itemC[k], itemT[k], bulge[k] = 0, 0, -1 end
    game = {
        mode = mode, diff = diff, state = "ready", mouse = s.mouse and true or false,
        dir = RIGHT, len = 4, head = 4, grow = 0,
        q1 = 0, q2 = 0, qn = 0, acc = 1,
        meals = 0, score = 0, combo = 0, comboT = 0, bestCombo = 0, slowT = 0, longest = 4,
        tailX = 6, tailY = 9, time = 0, chomp = 0, ang = 0,
        layout = 0, rockN = 0, arriving = 0, warnT = 0,
        dieT = 0, dieI = 0, cause = nil, newBest = false, paint = true,
    }
    local g = game
    g.speed = speedFor(g)
    for i = 1, 4 do
        bx[i], by[i] = 5 + i, 9          -- tail at column 6, head at column 9, facing right
        occ[cellOf(5 + i, 9)] = 1
    end
    fx.clear()
    if mode == "gauntlet" then setLayout(1, true) end
    placeItem(SHEEP)
    fx.newGame()
    return g
end

local function go()
    local g = game
    if not g or g.state ~= "ready" then return false end
    g.state = "play"
    g.acc = 1       -- the first move starts on the very next frame
    fx.state()
    loop:Start()
    return true
end

-- two turns can wait in line, so a quick double tap round a corner is never lost
local function pushTurn(d)
    local g = game
    if not g or g.qn >= 2 then return false end
    local last = g.qn == 0 and g.dir or (g.qn == 1 and g.q1 or g.q2)
    if d == last or d == OPP[last] then return false end
    if g.qn == 0 then g.q1 = d else g.q2 = d end
    g.qn = g.qn + 1
    return true
end

-- mouse steering: turn toward whichever way the cursor is furthest
local function mouseTurn()
    local g = game
    if g.qn > 0 or not V then return end
    local scale = V.field:GetEffectiveScale()
    local left, top = V.field:GetLeft(), V.field:GetTop()
    if not (left and top and scale and scale > 0) then return end
    local mx, my = GetCursorPosition()
    local dx = (mx / scale - left) / CELL + 0.5 - bx[g.head]
    local dy = (top - my / scale) / CELL + 0.5 - by[g.head]
    local ax, ay = abs(dx), abs(dy)
    if ax < 0.6 and ay < 0.6 then return end
    local h, v = dx > 0 and RIGHT or LEFT, dy > 0 and DOWN or UP
    local want, other
    if ax >= ay then want, other = h, v else want, other = v, h end
    local d = g.dir
    if want == d then return end
    if want == OPP[d] then want = other end
    if want ~= d and want ~= OPP[d] then pushTurn(want) end
end

local endGame

local function die(cause)
    local g = game
    g.state, g.cause = "dying", cause
    g.dieT, g.dieI, g.acc, g.qn = 0, 0, 1, 0
    fx.die()
end

local function shrink(n)
    local g = game
    while n > 0 and g.len > 3 do
        local ts = (g.head - g.len) % CAP + 1
        local x, y = bx[ts], by[ts]
        local c = cellOf(x, y)
        occ[c] = occ[c] - 1
        g.len = g.len - 1
        g.tailX, g.tailY = x, y
        fx.puff(x, y)
        n = n - 1
    end
    g.paint = true
end

local function eat(k, x, y)
    local g = game
    removeItem(k)
    if g.comboT > 0 then g.combo = min(5, g.combo + 1) else g.combo = 1 end
    g.comboT = COMBO_TIME
    if g.combo > g.bestCombo then g.bestCombo = g.combo end
    local pts = floor(ITEM_PTS[k] * g.combo * DIFFS[g.diff].mult + 0.5)
    g.score = g.score + pts
    local meal = false
    if k == SHEEP then
        g.grow, meal = g.grow + 1, true
    elseif k == RAM then
        g.grow, meal = g.grow + 2, true
    elseif k == CRYSTAL then
        g.slowT = SLOW_TIME
        g.paint = true
    elseif k == EGG then
        shrink(3)
    end
    if g.len + g.grow > NCELL - 2 then g.grow = max(0, NCELL - 2 - g.len) end
    -- start a bulge at the head
    for b = 1, 4 do
        if bulge[b] < 0 then bulge[b] = 0 break end
    end
    g.chomp = 1
    fx.eat(k, x, y, pts)
    if k ~= SHEEP then Games.Glint(V.head,k==RAM and "gold" or k==CRYSTAL and "sky" or "violet",42,true) end
    if meal then
        g.meals = g.meals + 1
        g.speed = speedFor(g)
        if g.mode == "gauntlet" and g.meals % 5 == 0 then
            setLayout(g.layout % #LAYOUTS + 1, false)
            fx.shift()
        end
        if k == SHEEP and not placeItem(SHEEP) then
            g.cause = "full"
            endGame()
            return
        end
        if itemC[RAM] == 0 and rand() < RAM_CHANCE then placeItem(RAM, RAM_TIME) end
        if itemC[CRYSTAL] == 0 and g.slowT <= 0 and rand() < CRYSTAL_CHANCE then placeItem(CRYSTAL, CRYSTAL_TIME) end
        if g.meals % 10 == 0 and itemC[EGG] == 0 then placeItem(EGG, EGG_TIME) end
    end
end

-- one move
local function advance()
    local g = game
    if g.mouse then mouseTurn() end
    if g.qn > 0 then
        g.dir, g.q1, g.qn = g.q1, g.q2, g.qn - 1
    end
    local hs = g.head
    local nx, ny = bx[hs] + DX[g.dir], by[hs] + DY[g.dir]
    if g.mode == "sky" then
        if nx < 1 then nx = COLS elseif nx > COLS then nx = 1 end
        if ny < 1 then ny = ROWS elseif ny > ROWS then ny = 1 end
    elseif nx < 1 or nx > COLS or ny < 1 or ny > ROWS then
        return die("wall")
    end
    local c = cellOf(nx, ny)
    if rock[c] == 1 then return die("rock") end
    local ts = (hs - g.len) % CAP + 1
    local tx, ty = bx[ts], by[ts]
    local growing = g.grow > 0
    -- the cell the tail is leaving is safe to move into
    if occ[c] > 0 and not (not growing and occ[c] == 1 and c == cellOf(tx, ty)) then return die("self") end
    g.tailX, g.tailY = tx, ty
    if growing then
        g.grow, g.len = g.grow - 1, g.len + 1
        if g.len > g.longest then g.longest = g.len end
        g.paint = true
    else
        local tc = cellOf(tx, ty)
        occ[tc] = occ[tc] - 1
    end
    hs = hs % CAP + 1
    bx[hs], by[hs], g.head = nx, ny, hs
    occ[c] = occ[c] + 1
    for k = 1, 4 do
        if itemC[k] == c then eat(k, nx, ny) break end
    end
    if g.state == "play" and g.arriving > 0 and g.warnT <= 0 then settleRocks() end
end

endGame = function()
    local g = game
    if not g or g.state == "over" then return end
    g.state = "over"
    if loop then loop:Stop() end
    local s = store()
    local was = s.best[g.mode] or 0
    if g.score > was then s.best[g.mode] = g.score end
    if g.longest > (s.longest or 0) then s.longest = g.longest end
    g.newBest = g.score > 0 and g.score > was
    if g.score > 0 then boards[g.mode]:Submit(g.score, DIFFS[g.diff].name) end
    fx.over()
    Games.Notify("wyrm")
end

-- ---------------------------------------------------------------- every frame while something moves
local spX, spY, spVX, spVY, spL, spD = {}, {}, {}, {}, {}, {}
local chL, chX, chY = {}, {}, {}
local NSPARK, NCHIP = 40, 4

local function frame(dt)
    local g = game
    if not g then
        if loop then loop:Stop() end
        return
    end
    local st = g.state
    if st == "play" then
        local slow = g.slowT > 0
        local sdt = slow and dt * SLOW or dt
        g.time = g.time + dt
        if slow then
            g.slowT = g.slowT - dt
            if g.slowT <= 0 then
                g.slowT, g.paint = 0, true
                fx.slowEnd()
            else
                V.slowBar:SetWidth(max(1, FW * g.slowT / SLOW_TIME))
            end
        end
        if g.comboT > 0 then
            g.comboT = g.comboT - sdt
            if g.comboT <= 0 then
                g.comboT, g.combo = 0, 0
                fx.combo()
            else
                V.comboBar:SetWidth(max(1, FW * g.comboT / COMBO_TIME))
            end
        end
        for k = 2, 4 do
            if itemC[k] ~= 0 then
                local t = itemT[k] - sdt
                itemT[k] = t
                if t <= 0 then
                    removeItem(k, true)
                else
                    if k == RAM then
                        local d = 26 + 34 * t / RAM_TIME
                        V.ring:SetSize(d, d)
                    end
                    local a = V.lifetime[k]
                    local width = max(1, floor(20 * t / LIFE[k] + .5))
                    if a.width ~= width then
                        a.width = width
                        a.fill:SetWidth(width)
                        a.fill:SetVertexColor(unpack(t < 1.5 and V.urgent or ITEM_GLOW[k]))
                    end
                end
            end
        end
        if g.arriving > 0 then
            if g.warnT > 0 then
                g.warnT = g.warnT - sdt
                if g.warnT <= 0 then settleRocks() end
            end
            local a = Games.Motion() and (0.38 + 0.22 * sin(g.time * 11)) or .44
            for k = 1, g.rockN do
                if rockS[k] == 2 then V.rock[k]:SetAlpha(a) end
            end
        end
        g.acc = g.acc + dt * g.speed * (slow and SLOW or 1)
        if g.acc >= 1 then
            g.acc = g.acc - 1
            advance()
            g = game
            if not g then return end
            if g.state ~= "play" then g.acc = 1 end
        end
        -- bulges run down the body
        for b = 1, 4 do
            local p = bulge[b]
            if p >= 0 then
                p = p + dt * 24
                bulge[b] = p > g.len + 2 and -1 or p
            end
        end
        if g.chomp > 0 then g.chomp = max(0, g.chomp - dt * 5) end
        -- the head swings round to face the way it is going
        local want = ANG[g.dir]
        local diff = want - g.ang
        if diff > pi then diff = diff - 2 * pi elseif diff < -pi then diff = diff + 2 * pi end
        if diff ~= 0 then
            if abs(diff) < 0.02 or not Games.Motion() then g.ang = want else g.ang = g.ang + diff * min(1, dt * 26) end
            if g.ang > pi then g.ang = g.ang - 2 * pi elseif g.ang < -pi then g.ang = g.ang + 2 * pi end
            V.head:SetRotation(g.ang)
        end
        if g.state ~= "over" then fx.render() end
    elseif st == "dying" then
        g.dieT = g.dieT + dt
        local gap = min(0.04, 0.9 / g.len)
        while g.dieI < g.len and g.dieT >= g.dieI * gap do
            fx.burstSeg(g.dieI)
            g.dieI = g.dieI + 1
        end
        local amp = 6 * max(0, 1 - g.dieT / 0.45)
        if amp > 0 and Games.Motion() then
            V.world:SetPoint("TOPLEFT", V.field, "TOPLEFT", (rand() * 2 - 1) * amp, (rand() * 2 - 1) * amp)
        elseif V.shaken then
            V.shaken = false
            V.world:SetPoint("TOPLEFT", V.field, "TOPLEFT", 0, 0)
        end
        if g.dieI >= g.len and g.dieT >= g.len * gap + 0.45 then
            endGame()
        end
    else
        loop:Stop()
        return
    end
    -- sparks
    if V.sparkLive > 0 then
        local world, sparks = V.world, V.spark
        for k = 1, NSPARK do
            local l = spL[k]
            if l > 0 then
                l = l - dt
                spL[k] = l
                if l <= 0 then
                    sparks[k]:Hide()
                    V.sparkLive = V.sparkLive - 1
                else
                    spVY[k] = spVY[k] - 160 * dt
                    spX[k], spY[k] = spX[k] + spVX[k] * dt, spY[k] + spVY[k] * dt
                    sparks[k]:SetPoint("CENTER", world, "TOPLEFT", spX[k], spY[k])
                    sparks[k]:SetAlpha(l / spD[k])
                end
            end
        end
    end
    -- score pop-ups
    if V.chipLive > 0 then
        for k = 1, NCHIP do
            local l = chL[k]
            if l > 0 then
                l = l - dt
                chL[k] = l
                if l <= 0 then
                    V.chip[k]:Hide()
                    V.chipLive = V.chipLive - 1
                else
                    if Games.Motion() then chY[k] = min(-12,chY[k] + 34 * dt) end
                    V.chip[k]:SetPoint("CENTER", V.field, "TOPLEFT", chX[k], chY[k])
                    V.chip[k]:SetAlpha(l > 0.3 and 1 or l / 0.3)
                end
            end
        end
    end
    if V.bannerT > 0 then
        V.bannerT = V.bannerT - dt
        if V.bannerT <= 0 then V.banner:Hide() else V.banner:SetAlpha(V.bannerT > 0.4 and 1 or V.bannerT / 0.4) end
    end
end

-- ---------------------------------------------------------------- drawing
local function cellXY(c)
    local x = (c - 1) % COLS + 1
    local y = (c - x) / COLS + 1
    return (x - 0.5) * CELL, -(y - 0.5) * CELL
end

local function burst(px, py, r, g, b, count, speed, size)
    if not Games.Motion() then return end
    local sparks = V.spark
    local k = V.sparkNext
    for _ = 1, count do
        k = k % NSPARK + 1
        local t = sparks[k]
        if spL[k] <= 0 then V.sparkLive = V.sparkLive + 1 end
        local a, v = rand() * 2 * pi, speed * (0.45 + rand() * 0.75)
        spX[k], spY[k], spVX[k], spVY[k] = px, py, cos(a) * v, sin(a) * v + 30
        spD[k] = 0.35 + rand() * 0.35
        spL[k] = spD[k]
        local s = size * (0.7 + rand() * 0.7)
        t:SetSize(s, s)
        t:SetVertexColor(r, g, b)
        t:SetAlpha(1)
        t:SetPoint("CENTER", V.world, "TOPLEFT", px, py)
        t:Show()
    end
    V.sparkNext = k
end

local function floatText(px, py, text, r, g, b)
    local k = V.chipNext % NCHIP + 1
    V.chipNext = k
    local chip = V.chip[k]
    if chL[k] <= 0 then V.chipLive = V.chipLive + 1 end
    chL[k] = 0.9
    chY[k] = min(-12, py + 18)
    chip.text:SetText(text)
    chip.text:SetTextColor(r, g, b)
    local width = max(34, (chip.text:GetStringWidth() or 30) + 14)
    chX[k] = max(width/2+1, min(FW-width/2-1, px))
    chip:SetWidth(width)
    chip:SetEdge(r, g, b, 0.8)
    chip:SetAlpha(1)
    chip:SetPoint("CENTER", V.field, "TOPLEFT", chX[k], chY[k])
    chip:Show()
end

local function banner(text, r, g, b)
    V.banner.text:SetText(text)
    V.banner.text:SetTextColor(r or 1, g or 1, b or 1)
    V.banner:SetWidth(max(120, (V.banner.text:GetStringWidth() or 100) + 28))
    V.banner:SetAlpha(1)
    V.banner:Show()
    V.bannerT = 1.8
end

local function makeSeg(k)
    local t = V.world:CreateTexture(nil, "ARTWORK", nil, 1)
    t:SetTexture(MEDIA .. "wy-seg", nil, nil, "TRILINEAR")
    t:SetSize(SEG, SEG)
    V.seg[k], V.segSz[k], V.segBase[k], V.segOn[k] = t, SEG, SEG, true
    return t
end

-- colours and sizes of the body, head (ember) to tail (deep red). Texture k is the k-th segment from the tail.
local function dressBody()
    local g = game
    local n = g.len
    local slow = g.slowT > 0
    for k = 1, n - 1 do
        local t = V.seg[k] or makeSeg(k)
        local i = n - k
        local u = n > 2 and (i - 1) / (n - 2) or 0
        local r, gr, b = 1.00 - 0.42 * u, 0.50 - 0.40 * u, 0.14 - 0.08 * u
        if i % 2 == 0 then r, gr, b = r * 0.84, gr * 0.84, b * 0.84 end
        if slow then r, gr, b = r * 0.5 + 0.18, gr * 0.5 + 0.36, b * 0.5 + 0.52 end
        t:SetVertexColor(r, gr, b)
        if not V.segOn[k] then
            V.segOn[k] = true
            t:Show()
        end
        V.segBase[k] = SEG * (k >= 5 and 1 or (0.58 + 0.105 * (k - 1)))
    end
    for k = max(1, n), V.segShown do
        if V.segOn[k] then
            V.segOn[k] = false
            V.seg[k]:Hide()
        end
    end
    V.segShown = n - 1
    g.paint = false
end

-- Mark the opposite exit just before a wrap. Check the first queued turn
-- instead of suggesting a wrap the rider has already steered away from.
local function edgeCue(g)
    local v = V.exit
    local c
    if g.mode == "sky" and g.state == "play" then
        local d = g.qn > 0 and g.q1 or g.dir
        local x, y = bx[g.head]+DX[d], by[g.head]+DY[d]
        if x < 1 or x > COLS or y < 1 or y > ROWS then
            c = cellOf((x-1)%COLS+1, (y-1)%ROWS+1)
        end
    end
    if v.cell == c then return end
    v.cell = c
    v:SetShown(c ~= nil)
    if c then
        v:SetPoint("CENTER", V.world, "TOPLEFT", cellXY(c))
        local i = (g.head - g.len) % CAP + 1
        local blocked = occ[c] > 0 and not (g.grow == 0 and occ[c] == 1 and c == cellOf(bx[i],by[i]))
        if blocked then v:SetVertexColor(1,.25,.16) else v:SetVertexColor(.4,1,.88) end
    end
end

function fx.render()
    local g = game
    if g.paint then dressBody() end
    edgeCue(g)
    local t = g.acc
    if t > 1 or g.state ~= "play" then t = 1 end
    local n = g.len
    local world, segs, segSz, segBase = V.world, V.seg, V.segSz, V.segBase
    local b1, b2, b3, b4 = bulge[1], bulge[2], bulge[3], bulge[4]
    local anyBulge = Games.Motion() and (b1 >= 0 or b2 >= 0 or b3 >= 0 or b4 >= 0)
    local s = g.head
    local cx, cy = bx[s], by[s]
    local headGhost, tailGhost = false, false
    for i = 0, n - 1 do
        local px, py
        if i < n - 1 then
            s = s - 1
            if s < 1 then s = CAP end
            px, py = bx[s], by[s]
        else
            px, py = g.tailX, g.tailY
        end
        local rx, ry = px, py
        local dx, dy = cx - px, cy - py
        local wrapped = false
        -- a move across the edge comes in from just outside the field
        if dx > 1 then px, wrapped = cx + 1, true elseif dx < -1 then px, wrapped = cx - 1, true end
        if dy > 1 then py, wrapped = cy + 1, true elseif dy < -1 then py, wrapped = cy - 1, true end
        local X = (px + (cx - px) * t - 0.5) * CELL
        local Y = -(py + (cy - py) * t - 0.5) * CELL
        if i == 0 then
            V.head:SetPoint("CENTER", world, "TOPLEFT", X, Y)
            local hs = HEAD * (1 + 0.22 * g.chomp)
            if hs ~= V.headSz then
                V.headSz = hs
                V.head:SetSize(hs, hs)
            end
            if wrapped and t < 1 then
                headGhost = true
                V.headGhost:SetPoint("CENTER", world, "TOPLEFT", (rx + (px - cx) * -t - 0.5) * CELL, -(ry + (py - cy) * -t - 0.5) * CELL)
            end
        else
            local k = n - i
            local tex = segs[k]
            tex:SetPoint("CENTER", world, "TOPLEFT", X, Y)
            local size = segBase[k]
            if anyBulge then
                local m = 0
                if b1 >= 0 then local d = 1 - abs(i - b1) / 1.7 if d > m then m = d end end
                if b2 >= 0 then local d = 1 - abs(i - b2) / 1.7 if d > m then m = d end end
                if b3 >= 0 then local d = 1 - abs(i - b3) / 1.7 if d > m then m = d end end
                if b4 >= 0 then local d = 1 - abs(i - b4) / 1.7 if d > m then m = d end end
                if m > 0 then size = size * (1 + 0.42 * m) end
            end
            if size ~= segSz[k] then
                segSz[k] = size
                tex:SetSize(size, size)
            end
            if i == n - 1 and wrapped and t < 1 then
                tailGhost = true
                V.tailGhost:SetPoint("CENTER", world, "TOPLEFT", (rx + (px - cx) * -t - 0.5) * CELL, -(ry + (py - cy) * -t - 0.5) * CELL)
            end
        end
        cx, cy = bx[s], by[s]
    end
    if headGhost ~= V.headGhostOn then
        V.headGhostOn = headGhost
        V.headGhost:SetShown(headGhost)
        if headGhost then V.headGhost:SetRotation(g.ang) end
    end
    if tailGhost ~= V.tailGhostOn then
        V.tailGhostOn = tailGhost
        V.tailGhost:SetShown(tailGhost)
    end
end

local COMBO_COLORS = { { 0.72, 0.74, 0.78 }, { 1, 1, 1 }, { 0.55, 0.95, 0.55 }, { 0.45, 0.80, 1 }, { 0.85, 0.60, 1 }, { 1, 0.82, 0.20 } }
function fx.combo()
    local g = game
    local c = g.combo
    win.hud:Set("combo", c > 1 and ("x" .. c) or "x1", COMBO_COLORS[(c > 1 and c or 0) + 1])
    if c > 0 then
        local col = COMBO_COLORS[c + 1]
        V.comboBar:SetVertexColor(col[1], col[2], col[3])
        V.comboBar:SetWidth(FW)
        V.comboBar:Show()
    else
        V.comboBar:Hide()
    end
end
function fx.hud()
    local g = game
    if not g then
        win.hud:Set("score", "0")
        win.hud:Set("length", "-")
        win.hud:Set("combo", "x1", COMBO_COLORS[1])
        return
    end
    win.hud:Set("score", commas(g.score))
    win.hud:Set("length", g.len + g.grow)
end
function fx.best(mode)
    local b = store().best[mode]
    win.hud:Set("best", b and b > 0 and commas(b) or "-")
end

function fx.item(k, c)
    local t = V.item[k]
    local x, y = cellXY(c)
    t:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
    t:SetAlpha(1)
    t:Show()
    if Games.Motion() then Games.Pop(t, 1.5, 0.28) end
    local bar = V.lifetime[k]
    if bar then
        bar.width = nil
        bar.fill:SetWidth(20)
        bar.fill:SetVertexColor(unpack(ITEM_GLOW[k]))
        bar:SetPoint("CENTER", V.world, "TOPLEFT", x, y < -FH+18 and y+12 or y-12)
        bar:Show(); bar.fill:Show()
    end
    local glow = V.glow[k]
    if glow then
        glow:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
        glow:Show()
        if Games.Motion() and not glow.pulse:IsPlaying() then glow.pulse:Play() end
    end
    if k == RAM then
        V.ring:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
        V.ring:SetSize(60, 60)
        V.ring:Show()
        snd.Play("jewel-swap")
    end
end
function fx.itemGone(k, c, fizzle)
    V.item[k]:Hide()
    if V.lifetime[k] then V.lifetime[k]:Hide(); V.lifetime[k].fill:Hide() end
    local glow = V.glow[k]
    if glow then
        glow.pulse:Stop()
        glow:Hide()
    end
    if k == RAM then V.ring:Hide() end
    if fizzle then
        local x, y = cellXY(c)
        local col = ITEM_GLOW[k] or C.white
        burst(x, y, col[1], col[2], col[3], 5, 50, 9)
    end
end

function fx.rocksGone()
    for k = 1, V.rockShown do
        local t = V.rock[k]
        if t:IsShown() and game and game.state == "play" then
            local c = rockC[k]
            if c and k % 3 == 0 then
                local x, y = cellXY(c)
                burst(x, y, 0.62, 0.64, 0.66, 1, 60, 10)
            end
        end
        t:Hide()
    end
    V.rockShown = 0
end
function fx.rocks()
    local g = game
    for k = 1, g.rockN do
        local t = V.rock[k]
        if not t then
            t = V.world:CreateTexture(nil, "ARTWORK", nil, 0)
            t:SetTexture(MEDIA .. "wy-rock", nil, nil, "TRILINEAR")
            t:SetSize(CELL + 3, CELL + 3)
            V.rock[k] = t
        end
        local x, y = cellXY(rockC[k])
        t:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
        t:SetAlpha(rockS[k] == 1 and 1 or 0.4)
        t:Show()
    end
    V.rockShown = g.rockN
end
function fx.rockSolid(k)
    local t = V.rock[k]
    t:SetAlpha(1)
    if Games.Motion() then Games.Pop(t, 1.3, 0.2) end
end
function fx.shift()
    banner("The rocks are moving! " .. LAYOUTS[game.layout].name, 1, 0.82, 0.45)
    snd.Play("sb-metal")
end

function fx.puff(x, y)
    burst((x - 0.5) * CELL, -(y - 0.5) * CELL, 0.80, 0.55, 1, 4, 70, 10)
end

function fx.eat(k, x, y, pts)
    local g = game
    local px, py = (x - 0.5) * CELL, -(y - 0.5) * CELL
    if k == SHEEP then
        burst(px, py, 1, 0.96, 0.86, 7, 95, 9)
        snd.Play("jewel-match" .. min(5, g.combo))
        floatText(px, py, g.combo > 1 and ("+" .. pts .. "  x" .. g.combo) or ("+" .. pts), 1, 1, 1)
    elseif k == RAM then
        burst(px, py, 1, 0.82, 0.25, 14, 130, 11)
        snd.Play("arc-coin")
        floatText(px, py, "+" .. pts .. "  Golden ram!", 1, 0.82, 0.20)
    elseif k == CRYSTAL then
        burst(px, py, 0.45, 0.75, 1, 12, 120, 11)
        snd.Play("sf-power")
        floatText(px, py, "Time slows!", 0.55, 0.82, 1)
        V.slowBar:SetWidth(FW)
        V.slowBar:Show()
        V.slowTint:Show()
    else
        burst(px, py, 0.75, 0.50, 1, 10, 110, 10)
        snd.Play("sf-pop")
        floatText(px, py, "+" .. pts .. "  Shorter tail!", 0.82, 0.66, 1)
    end
    fx.hud()
    fx.combo()
    if Games.Motion() then win.hud:Pop("score") end
    if g.combo >= 3 and Games.Motion() then
        win.hud:Pop("combo")
        if g.combo == 3 or g.combo % 5 == 0 then Games.Glint(win.hud.blocks.combo.value, "mint", 36, true) end
    end
end
function fx.slowEnd()
    V.slowBar:Hide()
    V.slowTint:Hide()
end

function fx.die()
    V.exit:Hide(); V.exit.cell = nil
    V.shaken = true
    if V.headGhostOn then V.headGhostOn = false V.headGhost:Hide() end
    if V.tailGhostOn then V.tailGhostOn = false V.tailGhost:Hide() end
    V.comboBar:Hide()
    fx.slowEnd()
    snd.Play("sb-explode")
    fx.state()
end
-- segment i (0 = head) pops
function fx.burstSeg(i)
    local g = game
    local s = (g.head - 1 - i) % CAP + 1
    local px, py = (bx[s] - 0.5) * CELL, -(by[s] - 0.5) * CELL
    if i == 0 then
        V.head:Hide()
        burst(px, py, 1, 0.75, 0.30, 12, 150, 13)
    else
        local k = g.len - i
        if V.segOn[k] then
            V.segOn[k] = false
            V.seg[k]:Hide()
        end
        local u = i / g.len
        if g.len < 40 or i % 2 == 0 then burst(px, py, 1 - 0.3 * u, 0.45 - 0.3 * u, 0.12, 2, 90, 10) end
    end
end

-- wipe the field: used for a new game and for the menu
function fx.clear()
    V.exit:Hide(); V.exit.cell = nil
    for k = 1, V.segShown do
        if V.segOn[k] then
            V.segOn[k] = false
            V.seg[k]:Hide()
        end
    end
    V.segShown = 0
    for k = 1, 4 do
        V.item[k]:Hide()
        if V.lifetime[k] then V.lifetime[k]:Hide(); V.lifetime[k].fill:Hide() end
        if V.glow[k] then
            V.glow[k].pulse:Stop()
            V.glow[k]:Hide()
        end
    end
    V.ring:Hide()
    for k = 1, V.rockShown do V.rock[k]:Hide() end
    V.rockShown = 0
    for k = 1, NSPARK do
        spL[k] = 0
        V.spark[k]:Hide()
    end
    V.sparkLive = 0
    for k = 1, NCHIP do
        chL[k] = 0
        V.chip[k]:Hide()
    end
    V.chipLive = 0
    V.banner:Hide()
    V.bannerT = 0
    V.head:Hide()
    V.headGhost:Hide()
    V.tailGhost:Hide()
    V.headGhostOn, V.tailGhostOn = false, false
    V.comboBar:Hide()
    V.slowBar:Hide()
    V.slowTint:Hide()
    V.world:SetPoint("TOPLEFT", V.field, "TOPLEFT", 0, 0)
    V.shaken = false
end

function fx.newGame()
    local g = game
    V.head:SetRotation(0)
    V.head:Show()
    fx.render()
    fx.hud()
    fx.combo()
    fx.best(g.mode)
    fx.walls(g.mode)
    win.card:Close()
    win.menu:Hide()
    fx.state()
end

-- the frame round the field shows whether the edges are open or solid
function fx.walls(mode)
    local open = mode == "sky"
    for i = 1, 4 do
        local t = V.wall[i]
        if open then t:SetColorTexture(0.45, 0.78, 1, 0.55) else t:SetColorTexture(0.56, 0.50, 0.42, 1) end
    end
    local w = open and 1 or 4
    V.wall[1]:SetHeight(w) V.wall[2]:SetHeight(w) V.wall[3]:SetWidth(w) V.wall[4]:SetWidth(w)
end

local HINT_KEYS = "Press an arrow key or WASD to start."
local HINT_MOUSE = "Click to start. The wyrm follows your mouse."
local HINT_FIGHT = "You're in combat. Switch to mouse steering to keep playing."
-- the help line under the field and the "set off" plate follow the state of the game
function fx.state()
    local g = game
    local st = g and g.state or "menu"
    local text
    if st == "menu" then
        text = "Eat sheep to grow. Eat fast for a combo."
    elseif g.mouse then
        text = "The wyrm follows your mouse. Press P to pause."
    else
        text = "Arrow keys or WASD to steer. Press P to pause."
    end
    if win.helpShown ~= text then
        win.helpShown = text
        win.help:SetText(text)
    end
    if st == "ready" then
        local hint = g.mouse and HINT_MOUSE or (Games.Fighting() and HINT_FIGHT or HINT_KEYS)
        if win.readyShown ~= hint then
            win.readyShown = hint
            win.ready.text:SetText(hint)
                    end
        win.ready:Show()
    else
        win.ready:Hide()
    end
    win.restart:SetShown(st ~= "menu")
    win.toMenu:SetShown(st ~= "menu")
end

local function showMenu(mode)
    local m = win.menu
    win.mode = mode
    local s = store()
    m.title:SetText(MODES[mode].name)
    m.rule:SetText(MODES[mode].rule)
    m.diff:Select(s.diff, true)
    m.note:SetText(DIFFS[s.diff].note)
    local b = s.best[mode]
    m.best:SetText(b and b > 0 and ("Your best: |cffffd133" .. commas(b) .. "|r") or "No score here yet.")
    fx.walls(mode)
    fx.best(mode)
    fx.hud()
    fx.state()
    win.card:Close()
    m:Show()
end

-- drop whatever game is going and wipe the field
local function abandon()
    if win.paused then
        forcing = true
        win:Resume(true)
        forcing = false
    end
    loop:Stop()
    game = nil
    fx.clear()
end

local function toMenu(mode)
    abandon()
    showMenu(mode or win.mode or "sky")
end

local function start(mode, diff)
    abandon()
    newGame(mode or win.mode, diff)
    snd.Play(856)
end

function fx.over()
    local g = game
    V.world:SetPoint("TOPLEFT", V.field, "TOPLEFT", 0, 0)
    V.shaken = false
    for k = 1, NSPARK do
        spL[k] = 0
        V.spark[k]:Hide()
    end
    V.sparkLive = 0
    fx.best(g.mode)
    fx.state()
    local s = store()
    local full = g.cause == "full"
    if g.newBest or full then snd.Play(888) else snd.Play("sb-lose") end
    win.card:Open({
        title = CAUSE[g.cause] or "Game over",
        tone = (g.newBest or full) and "win" or "lose",
        big = commas(g.score),
        lines = {
            ("Length %d after %d %s"):format(g.longest, g.meals, g.meals == 1 and "meal" or "meals"),
            g.bestCombo > 1 and ("Best combo x" .. g.bestCombo) or "Eat fast for a combo",
            not g.newBest and (s.best[g.mode] or 0) > 0 and ("Your best in " .. MODES[g.mode].name .. ": " .. commas(s.best[g.mode])) or nil,
        },
        best = g.newBest,
        buttons = { { "Menu", function() toMenu(g.mode) end }, { "Play again", function() start(g.mode, g.diff) end } },
    })
end

-- ---------------------------------------------------------------- keys
local function wants(key)
    if not win or not win.play:IsShown() then return false end
    local g = game
    local st = g and g.state or "menu"
    if DIRKEY[key] then return st == "play" or st == "ready" end
    if key == "SPACE" then
        if st == "play" then return true end
        -- on the menu or after a game, Space only starts one while the mouse is on the window,
        -- so it still jumps your character the rest of the time
        return (st == "menu" or st == "over") and win:IsMouseOver()
    end
    return false
end
local function onKey(key)
    local g = game
    local st = g and g.state or "menu"
    local d = DIRKEY[key]
    if d then
        if st == "ready" then
            if d == LEFT then return end     -- its body is in the way
            g.dir = d
            go()
        elseif st == "play" then
            pushTurn(d)
        end
    elseif key == "SPACE" then
        if st == "play" then win:Pause("manual")
        elseif st == "over" then start(g.mode, g.diff)
        elseif st == "menu" then start(win.mode) end
    end
end

-- ---------------------------------------------------------------- the window
local function buildField(play)
    V = { seg = {}, segSz = {}, segBase = {}, segOn = {}, segShown = 0, item = {}, glow = {}, rock = {}, rockShown = 0,
        spark = {}, sparkLive = 0, sparkNext = 0, chip = {}, chipLive = 0, chipNext = 0, wall = {}, bannerT = 0, headSz = HEAD }
    WY.view = V
    for i = 1, CAP do bx[i], by[i] = 0, 0 end   -- sized once, so moving never grows a table
    local field = CreateFrame("Frame", nil, play)
    field:SetSize(FW, FH)
    field:SetPoint("TOP", play, "TOP", 0, -48)
    if field.SetClipsChildren then field:SetClipsChildren(true) end
    field:EnableMouse(true)
    V.field = field
    local bg = field:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(MEDIA .. "wy-bg")
    bg:SetTexCoord(0, FW / 512, 0, FH / 512)
    -- the frame round the field sits just outside it
    local rim = CreateFrame("Frame", nil, play)
    rim:SetPoint("TOPLEFT", field, "TOPLEFT", -4, 4)
    rim:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", 4, -4)
    for i = 1, 4 do V.wall[i] = rim:CreateTexture(nil, "ARTWORK") end
    V.wall[1]:SetPoint("BOTTOMLEFT", field, "TOPLEFT", -4, 0) V.wall[1]:SetPoint("BOTTOMRIGHT", field, "TOPRIGHT", 4, 0)
    V.wall[2]:SetPoint("TOPLEFT", field, "BOTTOMLEFT", -4, 0) V.wall[2]:SetPoint("TOPRIGHT", field, "BOTTOMRIGHT", 4, 0)
    V.wall[3]:SetPoint("TOPRIGHT", field, "TOPLEFT", 0, 0) V.wall[3]:SetPoint("BOTTOMRIGHT", field, "BOTTOMLEFT", 0, 0)
    V.wall[4]:SetPoint("TOPLEFT", field, "TOPRIGHT", 0, 0) V.wall[4]:SetPoint("BOTTOMLEFT", field, "BOTTOMRIGHT", 0, 0)

    -- everything that shakes when the wyrm dies lives in "world"
    local world = CreateFrame("Frame", nil, field)
    world:SetSize(FW, FH)
    world:SetPoint("TOPLEFT", field, "TOPLEFT", 0, 0)
    V.world = world
    V.slowTint = world:CreateTexture(nil, "BACKGROUND", nil, 2)
    V.slowTint:SetAllPoints(field)
    V.slowTint:SetColorTexture(0.25, 0.50, 1, 0.10)
    V.slowTint:Hide()
    V.lifetime, V.urgent = {}, {1, .33, .21}
    for k = 1, 4 do
        local glowCol = ITEM_GLOW[k]
        if glowCol then
            local gl = world:CreateTexture(nil, "BORDER")
            gl:SetTexture(MEDIA .. "wy-spark")
            gl:SetBlendMode("ADD")
            gl:SetVertexColor(glowCol[1], glowCol[2], glowCol[3], 0.75)
            gl:SetSize(52, 52)
            gl:Hide()
            gl.pulse = gl:CreateAnimationGroup()
            gl.pulse:SetLooping("BOUNCE")
            local a = gl.pulse:CreateAnimation("Alpha")
            a:SetFromAlpha(1)
            a:SetToAlpha(0.45)
            a:SetDuration(0.55)
            V.glow[k] = gl
            local bar = world:CreateTexture(nil, "OVERLAY", nil, 1)
            bar:SetSize(22, 4)
            bar:SetColorTexture(.03,.06,.1,.92)
            bar.fill = world:CreateTexture(nil, "OVERLAY", nil, 2)
            bar.fill:SetPoint("LEFT", bar, "LEFT", 1, 0)
            bar.fill:SetColorTexture(1,1,1,1)
            bar.fill:SetSize(20, 2)
            bar:Hide()
            bar.fill:Hide()
            V.lifetime[k] = bar
        end
        local t = world:CreateTexture(nil, "ARTWORK", nil, 2)
        t:SetTexture(MEDIA .. ITEM_ART[k], nil, nil, "TRILINEAR")
        t:SetSize(ITEM_SIZE[k], ITEM_SIZE[k])
        t:Hide()
        V.item[k] = t
    end
    V.exit = world:CreateTexture(nil, "OVERLAY", nil, 1)
    V.exit:SetTexture(MEDIA .. "wy-ring", nil, nil, "TRILINEAR")
    V.exit:SetSize(21,21)
    V.exit:Hide()
    V.ring = world:CreateTexture(nil, "ARTWORK", nil, 3)
    V.ring:SetTexture(MEDIA .. "wy-ring", nil, nil, "TRILINEAR")
    V.ring:SetVertexColor(1, 0.85, 0.30, 0.9)
    V.ring:Hide()
    V.tailGhost = world:CreateTexture(nil, "ARTWORK", nil, 1)
    V.tailGhost:SetTexture(MEDIA .. "wy-seg", nil, nil, "TRILINEAR")
    V.tailGhost:SetVertexColor(0.58, 0.10, 0.06)
    V.tailGhost:SetSize(SEG * 0.58, SEG * 0.58)
    V.tailGhost:Hide()
    V.head = world:CreateTexture(nil, "ARTWORK", nil, 5)
    V.head:SetTexture(MEDIA .. "wy-head", nil, nil, "TRILINEAR")
    V.head:SetSize(HEAD, HEAD)
    V.head:Hide()
    V.headGhost = world:CreateTexture(nil, "ARTWORK", nil, 5)
    V.headGhost:SetTexture(MEDIA .. "wy-head", nil, nil, "TRILINEAR")
    V.headGhost:SetSize(HEAD, HEAD)
    V.headGhost:Hide()
    for k = 1, NSPARK do
        local t = world:CreateTexture(nil, "OVERLAY")
        t:SetTexture(MEDIA .. "wy-spark")
        t:SetBlendMode("ADD")
        t:Hide()
        V.spark[k], spL[k], spD[k], spX[k], spY[k], spVX[k], spVY[k] = t, 0, 1, 0, 0, 0, 0
    end

    -- things that sit over the field and do not shake
    local over = CreateFrame("Frame", nil, field)
    over:SetAllPoints(field)
    over:SetFrameLevel(field:GetFrameLevel() + 8)
    V.over = over
    V.comboBar = over:CreateTexture(nil, "ARTWORK")
    V.comboBar:SetColorTexture(1, 1, 1, 0.9)
    V.comboBar:SetPoint("TOPLEFT", field, "TOPLEFT", 0, 0)
    V.comboBar:SetSize(FW, 3)
    V.comboBar:Hide()
    V.slowBar = over:CreateTexture(nil, "ARTWORK")
    V.slowBar:SetColorTexture(0.40, 0.70, 1, 0.9)
    V.slowBar:SetPoint("BOTTOMLEFT", field, "BOTTOMLEFT", 0, 0)
    V.slowBar:SetSize(FW, 3)
    V.slowBar:Hide()
    for k = 1, NCHIP do
        local chip = Games.Chip(over, 44, 20)
        chip.text:SetTextColor(1, 1, 1)
        chip:Hide()
        V.chip[k], chL[k], chX[k], chY[k] = chip, 0, 0, 0
    end
    V.banner = Games.Chip(over, 220, 26)
    Kit.SetFont(V.banner.text, 13)
    V.banner:SetPoint("BOTTOM", field, "BOTTOM", 0, 14)
    V.banner:Hide()
    return field
end

local function buildMenu(f, field)
    local m = CreateFrame("Frame", nil, field)
    m:SetSize(330, 250)
    m:SetPoint("CENTER")
    m:SetFrameLevel(field:GetFrameLevel() + 20)
    m:EnableMouse(true)
    Games.Panel(m, "dark")
    m.title = Kit.Text(m, "huge", C.white, "CENTER")
    m.title:SetPoint("TOP", 0, -16)
    m.rule = Kit.Text(m, "small", { 0.82, 0.84, 0.88 }, "CENTER")
    m.rule:SetPoint("TOP", 0, -48)
    m.rule:SetWidth(290)
    m.rule:SetWordWrap(true)
    local cap = Kit.Text(m, 11, { 0.68, 0.70, 0.74 }, "CENTER")
    cap:SetPoint("TOP", 0, -92)
    cap:SetText("HOW HARD")
    m.diff = Kit.Segmented(m, { { 1, DIFFS[1].name }, { 2, DIFFS[2].name }, { 3, DIFFS[3].name } }, function(k)
        store().diff = k
        m.note:SetText(DIFFS[k].note)
    end)
    m.diff:SetSize(280, 26)
    m.diff:SetPoint("TOP", 0, -108)
    m.diff:Layout()
    m.note = Kit.Text(m, "small", { 0.82, 0.84, 0.88 }, "CENTER")
    m.note:SetPoint("TOP", 0, -142)
    m.note:SetWidth(300)
    m.best = Kit.Text(m, "small", { 0.82, 0.84, 0.88 }, "CENTER")
    m.best:SetPoint("TOP", 0, -168)
    m.go = Kit.Button(m, "Start", 150, 28, function() start(f.mode) end, "primary")
    m.go:SetPoint("BOTTOM", 0, 16)
    m:Hide()
    return m
end

local function buildBoard(page)
    local shown
    local pick = Kit.Segmented(page, { { "sky", MODES.sky.name }, { "cavern", MODES.cavern.name }, { "gauntlet", MODES.gauntlet.name } }, function(k)
        if shown then shown:Hide() end
        shown = boards[k]:Panel(page)
        shown:ClearAllPoints()
        shown:SetPoint("TOPLEFT", 0, -34)
        shown:SetPoint("BOTTOMRIGHT")
        shown:Show()
        boards[k]:Refresh()
    end)
    pick:SetSize(420, 24)   -- room for the zone names
    pick:SetPoint("TOP", 0, -8)
    pick:Layout()
    page.pick = pick
end

local function build()
    local f = Kit.Window("FojjiCoreWyrm", "Wyrm", 544, 520)
    f:SetFrameStrata("DIALOG")
    win = f
    WY.win = f
    Games.Dress(f, "wyrm")
    snd = Games.Sound("wyrm", f)

    local play = CreateFrame("Frame", nil, f)
    play:SetPoint("TOPLEFT", 0, -74)
    play:SetPoint("BOTTOMRIGHT")
    f.play = play
    local board = CreateFrame("Frame", nil, f)
    board:SetPoint("TOPLEFT", 0, -74)
    board:SetPoint("BOTTOMRIGHT")
    board:Hide()
    f.board = board

    f.hud = Games.Hud(play, { { "SCORE", "score", "LEFT" }, { "BEST", "best", "LEFT" }, { "LENGTH", "length", "RIGHT" }, { "COMBO", "combo", "RIGHT" } })
    f.hud:SetPoint("TOPLEFT", 32, 0)
    f.hud:SetPoint("TOPRIGHT", -32, 0)

    local field = buildField(play)
    f.field = field
    f.menu = buildMenu(f, field)
    f.card = Games.ResultCard(field)

    -- "set off" plate at the foot of the field
    f.ready = CreateFrame("Frame", nil, field)
    f.ready:SetSize(430, 30)
    f.ready:SetPoint("BOTTOM", field, "BOTTOM", 0, 44)
    f.ready:SetFrameLevel(field:GetFrameLevel() + 12)
    Games.Panel(f.ready, "dark")
    f.ready.text = Kit.Text(f.ready, "small", C.white, "CENTER")
    f.ready.text:SetPoint("CENTER")
    f.ready.text:SetWidth(410)
    f.ready.text:SetWordWrap(true)
    f.ready:Hide()
    field:SetScript("OnMouseDown", function()
        if game and game.state == "ready" and game.mouse then go() end
    end)

    -- footer: a help line on its own dark plate, buttons on the right
    local foot = CreateFrame("Frame", nil, play)
    foot:SetPoint("BOTTOMLEFT", 32, 6)
    foot:SetSize(322, 30)
    local plate = foot:CreateTexture(nil, "BACKGROUND")
    plate:SetAllPoints()
    plate:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.85)
    f.help = Kit.Text(foot, 11, { 0.78, 0.80, 0.84 }, "LEFT")
    f.help:SetPoint("TOPLEFT", 6, -2)
    f.help:SetPoint("BOTTOMRIGHT", -6, 2)
    f.help:SetWordWrap(true)
    if f.help.SetMaxLines then f.help:SetMaxLines(2) end
    f.restart = Kit.Button(play, "Restart", 76, 24, function() if game then start(game.mode, game.diff) end end)
    f.restart:SetPoint("BOTTOMRIGHT", -32, 9)
    f.toMenu = Kit.Button(play, "Menu", 64, 24, function() toMenu(f.mode) end)
    f.toMenu:SetPoint("RIGHT", f.restart, "LEFT", -6, 0)

    buildBoard(board)

    loop = Games.Loop(f, frame)
    Games.Pausable(f, {
        running = function() return game ~= nil and game.state == "play" end,
        cover = field, countdown = 3, loop = loop,
        mouseAway = 1.5, awayWhen = mouseOn,
        keyboard = function() return not forcing and not mouseOn() end,
        theme = "wyrm",
    })
    -- the "Paused" veil belongs to the play page, so it never covers the leaderboard
    local basePause = f.Pause
    function f:Pause(why)
        local r = basePause(self, why)
        local v = self.pausable.veil
        if v and not v.wyrmHome then
            v.wyrmHome = true
            v:SetParent(play)
            v:ClearAllPoints()
            v:SetAllPoints(field)
            v:SetFrameLevel(min(field:GetFrameLevel() + 60, 9000))
        end
        return r
    end
    Games.Keys(f, onKey, nil, wants)

    local tools = Games.HeaderTools(f, {
        help = {
            "Eat sheep to grow. Don't bite your own tail.",
            "Arrow keys or WASD to steer.",
            "Golden rams are worth more but run off.",
            "Eat fast for a combo.",
        },
        sound = "wyrm", pause = true,
        -- ending a game goes back to the menu, the same as the Menu button; the game is not scored
        endGame = {
            active = function() return game ~= nil and (game.state == "play" or game.state == "dying") end,
            finish = function() toMenu(f.mode) end,
            ask = "End this game? It won't be scored.",
            tip = "Stop this game and go back to the menu. It won't be scored.",
        },
    })
    f.steer = tools:Add(MEDIA .. "wy-steer", function()
        local on = store().mouse
        return "Steer with the mouse: " .. (on and "on" or "off"),
            "The wyrm follows your mouse. Handy in combat."
    end, function(self)
        local s = store()
        s.mouse = not s.mouse
        if game then game.mouse = s.mouse and true or false end
        self:Sync()
        fx.state()
    end)
    function f.steer:Sync()
        self.lit = store().mouse and true or false
        self:Paint()
    end
    f.steer:Sync()

    -- fights: a keyboard game can't go on, whatever the pause setting says
    local watch = CreateFrame("Frame", nil, f)
    watch:SetSize(1, 1)
    local function watchOn()
        watch:RegisterEvent("PLAYER_REGEN_DISABLED")
        watch:RegisterEvent("PLAYER_REGEN_ENABLED")
        if game and game.state == "ready" then fx.state() end
    end
    watch:SetScript("OnShow", watchOn)
    watch:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        -- closing the window in the middle of the death burst skips to the result
        if game and game.state == "dying" then endGame() end
    end)
    watch:SetScript("OnEvent", function(_, event)
        local g = game
        if not g then return end
        if event == "PLAYER_REGEN_DISABLED" and not g.mouse and (g.state == "play" or f.paused) then f:Pause("combat") end
        if g.state == "ready" then fx.state() end
    end)
    f.watch = watch

    f.tabs = Kit.Tabs(f, { { "sky", MODES.sky.name }, { "cavern", MODES.cavern.name }, { "gauntlet", MODES.gauntlet.name }, { "board", "Guild leaderboard" } }, function(k)
        if k == "board" then
            if game and game.state == "play" then f:Pause("manual") end
            if game and game.state == "dying" then endGame() end
            play:Hide()
            board:Show()
            board.pick:Select(MODES[f.mode or ""] and f.mode or "sky")
            return
        end
        board:Hide()
        play:Show()
        if game and game.mode == k then
            f.mode = k
            return
        end
        toMenu(k)
    end)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -70)
    rule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)

    Games.Window(f, "wyrm")
    f.tabs:Select("sky")
    if f:IsVisible() then watchOn() end
    return f
end

-- Games.Wyrm.Open("cavern") opens on that mode; with nothing, it shows the window as it was left.
function WY.Open(mode)
    if not FojjiCoreDB then return end
    if not win then build() end
    win:Show()
    mode = type(mode) == "string" and mode:lower() or nil
    if mode == "open" or mode == "opensky" then mode = "sky" end
    if mode and MODES[mode] and win.tabs.current ~= mode then win.tabs:Select(mode) end
end
function WY.Toggle()
    if win and win:IsShown() then win:Hide() else WY.Open() end
end

local function drawTile(t)
    if t.wyrmArt then return end
    t.wyrmArt = true
    local spots = { { -11, -8, 11, 0.62, 0.12, 0.07 }, { -3, -9, 13, 0.76, 0.22, 0.08 }, { 5, -5, 14, 0.90, 0.34, 0.10 } }
    for _, s in ipairs(spots) do
        local seg = t:CreateTexture(nil, "ARTWORK", nil, 1)
        seg:SetTexture(MEDIA .. "wy-seg", nil, nil, "TRILINEAR")
        seg:SetSize(s[3], s[3])
        seg:SetPoint("CENTER", s[1], s[2])
        seg:SetVertexColor(s[4], s[5], s[6])
    end
    local head = t:CreateTexture(nil, "ARTWORK", nil, 3)
    head:SetTexture(MEDIA .. "wy-head", nil, nil, "TRILINEAR")
    head:SetSize(22, 22)
    head:SetPoint("CENTER", 8, 5)
    if head.SetRotation then head:SetRotation(pi / 3) end
end

Games.Register({
    key = "wyrm", name = "Wyrm", category = "arcade", order = 50, players = "1",
    desc = "Steer a hungry wyrm. Eat, grow, and don't bite your tail.",
    icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", draw = drawTile, cover = "cover-wyrm", theme = "wyrm",
    slash = { "wyrm", "snake" },
    open = function(arg) if arg then WY.Open(arg) else WY.Toggle() end end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        local s = FojjiCoreDB and FojjiCoreDB.wyrm
        local top = 0
        if s and s.best then
            for _, v in pairs(s.best) do
                if type(v) == "number" and v > top then top = v end
            end
        end
        local live = game ~= nil and game.state == "play"
        return { stat = top > 0 and ("Best " .. commas(top)) or nil, badge = live and "live" or nil,
            badgeText = live and (win and win.paused and "Paused" or "Playing") or nil }
    end,
})

-- test hooks
function WY._state() return game end
function WY._step(dt) frame(dt or 0.016) end
function WY._tick() if game and game.state == "play" then advance() end return game end
function WY._new(mode, diff) if not win then WY.Open() end start(mode, diff) return game end
function WY._go(dir) if game then game.dir = dir or game.dir end return go() end
function WY._turn(dir) return pushTurn(dir) end
function WY._rand(fn) rand = fn or math.random end
function WY._grid() return bx, by, occ, rock, itemC, itemT end
function WY._put(k, x, y, life)
    removeItem(k)
    itemC[k], itemT[k] = cellOf(x, y), life or 0
    fx.item(k, itemC[k])
end
function WY._loop() return loop end
