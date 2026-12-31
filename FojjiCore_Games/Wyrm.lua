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

local COLS, ROWS, CELL = 24, 18, 24
local NCELL = COLS * ROWS
local FW, FH = COLS * CELL, ROWS * CELL
local CAP = 512            -- ring buffer size for the body (the field only holds 432)
local SEG, HEAD = 29, 39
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
local ITEM_SIZE = { 28, 31, 26, 26 }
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
        q1 = 0, q2 = 0, qn = 0, acc = 0,
        meals = 0, score = 0, combo = 0, comboT = 0, bestCombo = 0, slowT = 0, longest = 4,
        time = 0, chomp = 0, ang = 0, turnX = 0, turnY = 0,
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

-- two turns can wait in line, so a quick double tap round a corner is never lost
local function pushTurn(d)
    local g = game
    if not g or g.state ~= "play" or not DX[d] then return false end
    local last = g.qn == 0 and g.dir or (g.qn == 1 and g.q1 or g.q2)
    if g.qn > 0 and d == OPP[last] then
        if g.qn == 1 then g.q1 = d else g.q2 = d end
        return true
    end
    if g.qn >= 2 or d == last or d == OPP[last] then return false end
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
    if want == OPP[d] then
        if min(ax, ay) < .35 then return end
        want = other
    end
    if want ~= d and want ~= OPP[d] then pushTurn(want) end
end

local function destination(g, d)
    local hs = g.head
    local nx, ny = bx[hs] + DX[d], by[hs] + DY[d]
    if g.mode == "sky" then
        nx, ny = (nx - 1) % COLS + 1, (ny - 1) % ROWS + 1
    elseif nx < 1 or nx > COLS or ny < 1 or ny > ROWS then
        return nx, ny, "wall"
    end
    local c = cellOf(nx, ny)
    if rock[c] == 1 then return nx, ny, "rock" end
    if occ[c] > 0 then
        local tail = (hs - g.len) % CAP + 1
        if g.grow > 0 or occ[c] > 1 or c ~= cellOf(bx[tail], by[tail]) then return nx, ny, "self" end
    end
    return nx, ny
end

local function steer(g, fresh)
    if g.mouse then mouseTurn() end
    if g.qn > 0 then
        local d = g.q1
        g.q1, g.qn = g.q2, g.qn - 1
        if not fresh then
            local _, _, blocked = destination(g, d)
            if blocked then
                g.qn = 0
                return
            end
            if g.acc > 0 and Games.Motion() then
                fx.wave((bx[g.head]-.5)*CELL, -(by[g.head]-.5)*CELL, .2, 1, .84, 55)
            end
            g.turnX, g.turnY = DX[g.dir] * g.acc * .38, DY[g.dir] * g.acc * .38
            g.acc = 0
        end
        g.dir = d
    end
    g.nextX, g.nextY, g.danger = destination(g, g.dir)
end

-- Eight turns fit in the unused end of the body ring, even on a full board.
-- Keep the food and rocks at each boundary. Rebuild occupancy only on retry.
local function remember(g)
    local i = (g.lastTurn or 0) % 8 + 1
    local h = g.echo[i]
    if not h then
        h = { items={}, times={}, rocks={}, solid={} }
        g.echo[i] = h
    end
    h.head, h.len, h.grow, h.dir = g.head, g.len, g.grow, g.dir
    h.meals, h.score, h.longest = g.meals, g.score, g.longest
    h.combo, h.comboT, h.bestCombo = g.combo, g.comboT, g.bestCombo
    h.time, h.slowT, h.speed = g.time, g.slowT, g.speed
    h.rockN, h.layout, h.arriving, h.warnT = g.rockN, g.layout, g.arriving, g.warnT
    for j = 1, 4 do h.items[j], h.times[j] = itemC[j], itemT[j] end
    for j = 1, g.rockN do h.rocks[j], h.solid[j] = rockC[j], rockS[j] end
    g.lastTurn = i
end

local function go(d)
    local g = game
    if not g or g.state ~= "ready" then return false end
    g.echo, g.lastTurn = {}, nil
    remember(g)
    g.dir = d or g.dir
    g.state = "play"
    steer(g, true)
    fx.state()
    loop:Start()
    return true
end

local endGame

local function die(cause)
    local g = game
    g.state, g.cause = "dying", cause
    g.dieT, g.dieI, g.qn = 0, 0, 0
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
    local hs = g.head
    local nx, ny, cause = destination(g, g.dir)
    if cause then return die(cause) end
    local c = cellOf(nx, ny)
    local ts = (hs - g.len) % CAP + 1
    local tx, ty = bx[ts], by[ts]
    local growing = g.grow > 0
    if abs(nx - bx[hs]) > 1 or abs(ny - by[hs]) > 1 then fx.wrap(bx[hs], by[hs], nx, ny) end
    g.acc, g.turnX, g.turnY = 0, 0, 0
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
    if g.state == "play" then
        if g.arriving > 0 and g.warnT <= 0 then settleRocks() end
        remember(g)
        steer(g, true)
    end
end

endGame = function()
    local g = game
    if not g or g.state == "over" then return end
    g.state = "over"
    if loop then loop:Stop() end
    local s = store()
    if g.practice then
        fx.over()
        return
    end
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
        local left = dt
        while left > 0 and g.state == "play" do
            if g.danger then steer(g, false) end
            local slow = g.slowT > 0
            local speed = g.speed * (slow and SLOW or 1)
            local target = g.danger and .5 or 1
            local span = min(left, (target - g.acc) / speed)
            if slow then span = min(span, g.slowT) end
            local sdt = slow and span * SLOW or span
            g.time = g.time + span
            if slow then
                g.slowT = g.slowT - span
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
                            local d = 28 + 26 * t / RAM_TIME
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
            end
            left = left - span
            g.acc = g.acc + span * speed
            if g.acc >= target - 1e-8 then advance() end
        end
        if g.state == "over" then return end
        if g.arriving > 0 then fx.warn() end
        for b = 1, 4 do
            local p = bulge[b]
            if p >= 0 then
                p = p + dt * 24
                bulge[b] = p > g.len + 2 and -1 or p
            end
        end
        if g.chomp > 0 then g.chomp = max(0, g.chomp - dt * 5) end
        local want = ANG[g.dir]
        if g.qn > 0 and g.acc > .64 then
            local turn = (ANG[g.q1] - want + pi) % (2 * pi) - pi
            want = want + turn * (g.acc - .64) * 1.65
        end
        local diff = (want - g.ang + pi) % (2 * pi) - pi
        if abs(diff) > .001 then
            if abs(diff) < .02 or not Games.Motion() then
                g.ang = want
            else
                g.ang = (g.ang + diff * (1 - math.exp(-40 * dt)) + pi) % (2 * pi) - pi
            end
            V.head:SetRotation(g.ang)
        end
        fx.render()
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
    fx.effects(dt)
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
        if V.bannerT <= 0 then V.banner:Hide() win.help:Show() else V.banner:SetAlpha(V.bannerT > 0.4 and 1 or V.bannerT / 0.4) end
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
    chip.flare:SetVertexColor(r, g, b, .58)
    Games.Pop(chip.text, 1.21, .22)
    chip:SetAlpha(1)
    chip:SetPoint("CENTER", V.field, "TOPLEFT", chX[k], chY[k])
    chip:Show()
end

local function banner(text, r, g, b)
    V.banner.text:SetText(text)
    V.banner.text:SetTextColor(r or 1, g or 1, b or 1)
    win.help:Hide()
    V.banner:SetAlpha(1)
    V.banner:Show()
    V.bannerT = 1.8
end

local function art(parent, name, layer, sub, add)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(MEDIA .. name, nil, nil, "TRILINEAR")
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    if add then t:SetBlendMode("ADD") end
    return t
end

local function makeSeg(k)
    local t = art(V.world, "wy-seg", "ARTWORK", 1)
    t:SetSize(SEG, SEG)
    V.links[k] = art(V.world, "wy-seg", "ARTWORK", 0)
    V.seg[k], V.segSz[k], V.segBase[k], V.segOn[k] = t, SEG, SEG, true
    return t
end

local function hideSegment(k)
    V.segOn[k] = false
    V.seg[k]:Hide()
    V.links[k]:Hide()
    if V.seg[k].echo then V.seg[k].echo:Hide() end
    if V.links[k].echo then V.links[k].echo:Hide() end
end

local function tint(t, r, g, b)
    t:SetVertexColor(r, g, b)
    if t.echo then t.echo:SetVertexColor(r, g, b) end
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
        local r, gr, b = 1 - .25 * u, .55 - .40 * u, .18 - .09 * u
        if i % 2 == 0 then r, gr, b = r * .93, gr * .86, b * .8 end
        if slow then r, gr, b = r * 0.5 + 0.18, gr * 0.5 + 0.36, b * 0.5 + 0.52 end
        local link = V.links[k]
        tint(t, r, gr, b)
        tint(link, r * .84, gr * .70, b * .75)
        if not V.segOn[k] then
            V.segOn[k] = true
            t:Show()
            link:Show()
        end
        V.segBase[k] = SEG * min(1, .60 + .12 * (k - 1))
        link:SetSize(V.segBase[k] * .92, V.segBase[k] * .92)
    end
    for k = max(1, n), V.segShown do
        if V.segOn[k] then hideSegment(k) end
    end
    V.segShown = n - 1
    g.paint = false
end

local function bodyAhead(g, c)
    if occ[c] == 0 then return false end
    local nextCell = cellOf(g.nextX, g.nextY)
    local free = g.grow == 0 and 1 or 0
    if nextCell == itemC[EGG] then
        free = free + min(3, g.len - free - 2)
    end
    if g.grow <= 1 and nextCell ~= itemC[SHEEP] and nextCell ~= itemC[RAM] then
        free = free + 1
    end
    for i = 0, free - 1 do
        local tail = (g.head - g.len + i) % CAP + 1
        if c == cellOf(bx[tail], by[tail]) then return false end
    end
    return true
end

local function showTurns(g)
    local n = g.state == "play" and not g.danger and g.qn or 0
    local x, y = g.nextX, g.nextY
    for i = 1, 2 do
        local dot, c = V.turns[i]
        local d = i == 1 and g.q1 or g.q2
        if i <= n then
            x, y = x + DX[d], y + DY[d]
            if g.mode == "sky" then x,y = (x-1)%COLS+1,(y-1)%ROWS+1 end
            if x < 1 or x > COLS or y < 1 or y > ROWS then n = 0
            else
                c = cellOf(x,y)
                if rock[c] == 1 or i == 1 and bodyAhead(g,c) then c,n = nil,0 end
            end
        end
        if c ~= dot.cell or c and dot.dir ~= d then
            dot.cell = c
            dot:SetShown(c ~= nil)
            dot.shade:SetShown(c ~= nil)
            if c then
                dot.dir = d
                if dot.SetRotation then dot:SetRotation(ANG[d]-pi/2) end
                dot:SetPoint("CENTER", V.world, "TOPLEFT", cellXY(c))
                Games.Pop(dot, 1.65, .115)
            end
        end
    end
end

local function edgeCue(g)
    local c, danger
    if g.state == "play" then
        local x, y = g.nextX, g.nextY
        if g.danger then
            danger = true
            c = cellOf(min(COLS,max(1,x)), min(ROWS,max(1,y)))
        elseif abs(x - bx[g.head]) > 1 or abs(y - by[g.head]) > 1 then
            c = cellOf(x, y)
        else
            local d = g.qn > 0 and g.q1 or g.dir
            x, y = x + DX[d], y + DY[d]
            if x < 1 or x > COLS or y < 1 or y > ROWS then
                if g.mode == "sky" then
                    c = cellOf((x - 1) % COLS + 1, (y - 1) % ROWS + 1)
                    danger = bodyAhead(g, c)
                else
                    c, danger = cellOf(g.nextX, g.nextY), true
                end
            elseif rock[cellOf(x,y)] == 1 or bodyAhead(g, cellOf(x,y)) then
                c, danger = cellOf(x,y), true
            end
        end
    end
    local v = V.exit
    if v.cell == c and v.danger == danger then return end
    v.cell, v.danger = c, danger
    v:SetShown(c ~= nil)
    V.exitLight:SetShown(c ~= nil)
    if c then
        v:SetPoint("CENTER", V.world, "TOPLEFT", cellXY(c))
        if danger then
            v:SetVertexColor(1,.27,.15)
            V.exitLight:SetVertexColor(1,.10,.01)
        else
            v:SetVertexColor(.49,1,.95)
            V.exitLight:SetVertexColor(.03,.85,1)
        end
    end
end

local function delta(v)
    if v > 1 then return -1 elseif v < -1 then return 1 end
    return v
end

local function draw(t, x, y, depth, wrap)
    t:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
    local echo = t.echo
    if wrap then
        if not echo then
            echo = art(V.world, "wy-seg", "ARTWORK", depth)
            echo:SetVertexColor(t:GetVertexColor())
            t.echo = echo
        end
        if wrap == 1 then x = x - FW elseif wrap == -1 then x = x + FW
        elseif wrap == 2 then y = y + FH else y = y - FH end
        echo:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
        echo:SetSize(t:GetWidth(), t:GetHeight())
        if depth == 5 then echo:SetRotation(game.ang) end
        if not echo:IsShown() then echo:Show() end
    elseif echo and echo:IsShown() then echo:Hide() end
end

function fx.render()
    local g = game
    if g.paint then dressBody() end
    edgeCue(g)
    showTurns(g)
    local t = g.danger and .38 * g.acc or g.acc
    local motion = Games.Motion()
    local n, world = g.len, V.world
    local b1, b2, b3, b4 = bulge[1], bulge[2], bulge[3], bulge[4]
    local anyBulge = motion and (b1 >= 0 or b2 >= 0 or b3 >= 0 or b4 >= 0)
    local head, dx, dy = g.head, DX[g.dir], DY[g.dir]
    local turn = g.qn > 0 and g.q1 or g.dir
    local nextX, nextY = DX[turn], DY[turn]
    local early = max(0, .34 - t)^2 / 1.36
    local late = max(0, t - .66)^2 / 1.36
    local aboveX, aboveY
    for i = 0, n - 1 do
        local x, y = bx[head], by[head]
        local prev = head > 1 and head - 1 or CAP
        local lastX, lastY = dx, dy
        if i < n - 1 then
            lastX, lastY = delta(x - bx[prev]), delta(y - by[prev])
        end
        local u = x + t * dx + early * (dx - lastX) + late * (nextX - dx)
        local v = y + t * dy + early * (dy - lastY) + late * (nextY - dy)
        if i == 0 then
            local correction = max(0, 1 - t * 3)
            u, v = u + g.turnX * correction, v + g.turnY * correction
        end
        local X, Y = (u - .5) * CELL, -(v - .5) * CELL
        local warp
        if g.mode == "sky" then
            if x + dx < 1 or x + dx > COLS then warp = dx elseif y + dy < 1 or y + dy > ROWS then warp = 2 * dy end
        end
        if i == 0 then
            local hs = HEAD * (1 + (motion and .18 * g.chomp or 0))
            if hs ~= V.headSz then
                V.headSz = hs
                V.head:SetSize(hs, hs)
            end
            draw(V.head, X, Y, 5, warp)
        else
            local k = n - i
            local tex = V.seg[k]
            local size = V.segBase[k]
            if anyBulge then
                local m = 0
                if b1 >= 0 then local d = 1 - abs(i - b1) / 1.7 if d > m then m = d end end
                if b2 >= 0 then local d = 1 - abs(i - b2) / 1.7 if d > m then m = d end end
                if b3 >= 0 then local d = 1 - abs(i - b3) / 1.7 if d > m then m = d end end
                if b4 >= 0 then local d = 1 - abs(i - b4) / 1.7 if d > m then m = d end end
                if m > 0 then size = size * (1 + .26 * m) end
            end
            if size ~= V.segSz[k] then
                V.segSz[k] = size
                tex:SetSize(size, size)
            end
            draw(tex, X, Y, 1, warp)
            if warp then
                aboveX, aboveY = aboveX + dx * FW, aboveY - dy * FH
            end
            draw(V.links[k], (X + aboveX) / 2, (Y + aboveY) / 2, 0, warp)
            if i == n - 1 and g.grow > 0 then
                local z = max(1, SEG * .6 * min(1, t * 1.4))
                V.sprout:SetSize(z, z)
                V.sprout:SetPoint("CENTER", world, "TOPLEFT", (x-.5)*CELL, -(y-.5)*CELL)
            end
        end
        aboveX, aboveY = X, Y
        nextX, nextY, dx, dy = dx, dy, lastX, lastY
        head = prev
    end
    V.sprout:SetShown(g.grow > 0 and g.state == "play")
end
local COMBO_COLORS = { { 0.72, 0.74, 0.78 }, { 1, 1, 1 }, { 0.55, 0.95, 0.55 }, { 0.45, 0.80, 1 }, { 0.85, 0.60, 1 }, { 1, 0.82, 0.20 } }
function fx.combo()
    local g = game
    local c = g.combo
    for i = 1, 5 do
        V.scales[i]:SetAlpha(i <= c and 1 or .18)
    end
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
    if k == SHEEP then V.target:Show() end
    if Games.Motion() then Games.Pop(t, 1.34, .24) end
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
        glow:SetAlpha(.7)
    end
    if k == RAM then
        V.ring:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
        V.ring:SetSize(54, 54)
        V.ring:Show()
        snd.Play("jewel-swap")
    end
end
function fx.itemGone(k, c, fizzle)
    V.item[k]:Hide()
    if k == SHEEP then V.target:Hide() end
    if V.lifetime[k] then V.lifetime[k]:Hide(); V.lifetime[k].fill:Hide() end
    local glow = V.glow[k]
    if glow then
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
        t.mark:Hide()
        t.heat:Hide()
    end
    V.rockShown = 0
end
function fx.rocks()
    local g = game
    for k = 1, g.rockN do
        local t = V.rock[k]
        if not t then
            t = art(V.world, "wy-rock", "ARTWORK", -1)
            t:SetSize(CELL + 3, CELL + 3)
            t.heat = art(V.world, "sb-glow", "BORDER", -1, true)
            t.heat:SetVertexColor(1,.22,.025,.75)
            t.heat:SetSize(47,47)
            t.heat:SetPoint("CENTER",t,"CENTER")
            t.mark = art(V.world, "ice-brackets", "ARTWORK", -2, true)
            t.mark:SetPoint("CENTER",t,"CENTER")
            t.mark:SetSize(CELL-2,CELL-2)
            V.rock[k] = t
        end
        local x,y = cellXY(rockC[k])
        t:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
        t.heat:Show()
        t:Show()
        if rockS[k] == 1 then
            fx.rockSolid(k, true)
        else
            t:SetVertexColor(1,.57,.30)
            t:SetAlpha(.32)
            t.mark:Show()
            t.mark:SetAlpha(1)
        end
    end
    V.rockShown = g.rockN
end
function fx.warn()
    local g = game
    local motion = Games.Motion()
    local a = motion and (.55 + .35 * sin(g.time * 12)) or .86
    for k=1,g.rockN do
        if rockS[k] == 2 then
            local t = V.rock[k]
            t.mark:SetAlpha(a)
            t.heat:SetAlpha(.42*a)
        end
    end
end
function fx.rockSolid(k, initial)
    local t = V.rock[k]
    t.mark:Hide()
    t.heat:SetAlpha(.91)
    t:SetVertexColor(1, .84, .70)
    t:SetAlpha(1)
    if not initial and Games.Motion() then
        Games.Pop(t, 1.3, .2)
        if k%2 == 0 then
            local x,y = cellXY(rockC[k])
            burst(x,y,1,.55,.09,2,64,10)
        end
    end
end
function fx.shift()
    banner(Addon.Tr("The rocks are moving!") .. " " .. Addon.Tr(LAYOUTS[game.layout].name), 1, 0.82, 0.45)
    snd.Play("sb-metal")
end

function fx.puff(x, y)
    burst((x - 0.5) * CELL, -(y - 0.5) * CELL, 0.80, 0.55, 1, 4, 70, 10)
end
function fx.wave(x, y, r, g, b, size)
    if not Games.Motion() then return end
    V.waveAt = V.waveAt % #V.waves + 1
    local t = V.waves[V.waveAt]
    t.age, t.finish = 0, size
    t:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
    t:SetVertexColor(r,g,b)
    t:SetSize(16,16)
    t:SetAlpha(1)
    t:Show()
end

function fx.wrap(x, y, nx, ny)
    if not Games.Motion() then return end
    fx.wave((x-.5)*CELL, -(y-.5)*CELL, .33,.97,1,69)
    fx.wave((nx-.5)*CELL, -(ny-.5)*CELL, .33,.97,1,69)
end

function fx.resetEffects()
    V.target:Hide()
    for i=1,#V.waves do
        V.waves[i].age = nil
        V.waves[i]:Hide()
    end
    V.aura:SetSize(72,72)
    V.aura:SetVertexColor(1,.32,.05,.46)
    V.aura.slow, V.aura.d = nil, 72
    V.dust = 0
end

function fx.effects(dt)
    local g = game
    local motion = Games.Motion()
    for i=1,#V.waves do
        local t = V.waves[i]
        if t.age then
            local p = t.age + dt * 2.8
            if p >= 1 or not motion then
                t.age = nil
                t:Hide()
            else
                local d = 16 + (t.finish-16) * p * (2-p)
                t:SetSize(d,d)
                t:SetAlpha((1-p)^2)
                t.age = p
            end
        end
    end
    if g.state ~= "play" then return end
    local slow = g.slowT > 0
    if V.aura.slow ~= slow then
        if slow then V.aura:SetVertexColor(.26,.65,1,.7) else V.aura:SetVertexColor(1,.32,.05,.46) end
        V.aura.slow = slow
    end
    local d = 72 + 9 * g.combo + (motion and 32 * g.chomp or 0)
    if d ~= V.aura.d then V.aura:SetSize(d,d) V.aura.d = d end
    V.dust = V.dust - dt
    if V.dust > 0 then return end
    V.dust = .033
    if not motion then
        if not V.quiet then
            for i=1,#V.glints do V.glints[i]:SetAlpha(.36) end
            for i=2,4 do V.glow[i]:SetAlpha(.66) end
            V.target:SetAlpha(.66)
            V.quiet = true
        end
        return
    end
    V.quiet = false
    local time = g.time
    local rise = V.arena.rise
    for i=1,#V.glints do
        local t = V.glints[i]
        local q = (t.y + time * rise * (6+i%4)) % (FH-20)
        t:SetPoint("CENTER",V.field,"TOPLEFT", t.x + 7*sin(time*.8+i), -FH+10+q)
        t:SetAlpha(min(1,q*.08,(FH-20-q)*.08) * (.44+.22*sin(time*2+i)))
    end
    V.target:SetAlpha(.73 + .24 * sin(time*4))
    for k=2,4 do
        if itemC[k] ~= 0 then V.glow[k]:SetAlpha(.7+.24*sin(time*5+k)) end
    end
end
function fx.eat(k, x, y, pts)
    local g = game
    local px, py = (x - 0.5) * CELL, -(y - 0.5) * CELL
    local c = ITEM_GLOW[k] or C.white
    fx.wave(px,py,c[1],c[2],c[3], k==SHEEP and 66 + g.combo * 8 or 118)
    Games.Pop(win.hud.emblem, 1.22, .21)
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
    V.exit:Hide()
    V.exitLight:Hide()
    V.exit.cell = nil
    for i = 1, 2 do
        V.turns[i].cell = nil
        V.turns[i]:Hide()
        V.turns[i].shade:Hide()
    end
    V.shaken = true
    V.sprout:Hide()
    fx.wave((bx[game.head] - .5) * CELL, -(by[game.head] - .5) * CELL, 1, .18, .04, 124)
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
        V.headGhost:Hide()
        V.aura:Hide()
        burst(px, py, 1, 0.75, 0.30, 12, 150, 13)
    else
        local k = g.len - i
        if V.segOn[k] then hideSegment(k) end
        local u = i / g.len
        if g.len < 40 or i % 2 == 0 then burst(px, py, 1 - 0.3 * u, 0.45 - 0.3 * u, 0.12, 2, 90, 10) end
    end
end

-- wipe the field: used for a new game and for the menu
function fx.clear()
    V.exit:Hide()
    V.exitLight:Hide()
    V.exit.cell = nil
    for i = 1, 2 do
        V.turns[i].cell = nil
        V.turns[i]:Hide()
        V.turns[i].shade:Hide()
    end
    for k = 1, V.segShown do
        if V.segOn[k] then hideSegment(k) end
    end
    V.segShown = 0
    for k = 1, 4 do
        V.item[k]:Hide()
        if V.lifetime[k] then V.lifetime[k]:Hide(); V.lifetime[k].fill:Hide() end
        if V.glow[k] then
            V.glow[k]:Hide()
        end
    end
    V.ring:Hide()
    for k=1,V.rockShown do
        local t = V.rock[k]
        t:Hide()
        t.mark:Hide()
        t.heat:Hide()
    end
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
    V.sprout:Hide()
    V.aura:Hide()
    fx.resetEffects()
    for i = 1, 5 do V.scales[i]:SetAlpha(.18) end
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
    V.aura:Show()
    fx.render()
    fx.hud()
    fx.combo()
    fx.best(g.mode)
    fx.walls(g.mode)
    win.card:Close()
    win.menu:Hide()
    fx.state()
end

local ARENAS = {
    sky = { light = {.39, .87, 1}, glint = {1, .77, .35}, bg = "kr-sky-bb", tone = {.54, .50, .72}, rise = 0.6 },
    cavern = { light = {.25, .96, .72}, glint = {.33, 1, .74}, bg = "ice-world", tone = {.32, .91, .67}, rise = 1 },
    gauntlet = { light = {1, .47, .12}, glint = {1, .42, .04}, bg = "sb-bg", tone = {.58,.36,.33}, rise = 2.4 },
}

local function arena(field, rim)
    V.scene = art(field, "kr-sky-bb", "BACKGROUND")
    V.scene:SetAllPoints()
    V.furnace = art(field, "kr-sky-br", "BACKGROUND", 1, true)
    V.furnace:SetAllPoints()
    V.furnace:SetVertexColor(.27,.20,.11,.73)
    V.ridge = art(field, "gd-mountains", "BACKGROUND", 1)
    V.ridge:SetPoint("BOTTOM", 0, 0)
    V.ceiling = art(field, "gd-spires", "BACKGROUND", 2)
    V.ceiling:SetPoint("TOP", 0, 0)
    V.ceiling:SetSize(FW, 92)
    V.ceiling:SetTexCoord(0, 1, 1, 0)
    V.ceiling:SetVertexColor(.06,.18,.20,.67)
    local shade = art(field, "sb-vignette", "BACKGROUND", 3)
    shade:SetAllPoints()
    shade:SetAlpha(.72)
    for i = 1, COLS - 1 do
        local line = field:CreateTexture(nil, "BORDER")
        line:SetColorTexture(1,1,1,i%4==0 and .06 or .03)
        line:SetPoint("TOPLEFT", i * CELL, 0)
        line:SetSize(1, FH)
    end
    for i = 1, ROWS - 1 do
        local line = field:CreateTexture(nil, "BORDER")
        line:SetColorTexture(1,1,1,i%3==0 and .06 or .03)
        line:SetPoint("TOPLEFT", 0, -i * CELL)
        line:SetSize(FW, 1)
    end
    V.corners, V.gates, V.glints = {}, {}, {}
    for i, side in ipairs({"TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT"}) do
        local left, top = i%2 == 1, i <= 2
        local t = art(rim, "arc-spark", "OVERLAY", 1, true)
        t:SetSize(22,22)
        t:SetPoint("CENTER", field, side, left and -2 or 2, top and 2 or -2)
        V.corners[i] = t
    end
    for i, side in ipairs({"TOP", "RIGHT", "BOTTOM", "LEFT"}) do
        for j = -1, 1 do
            local t = art(rim, "gd-chevron", "OVERLAY", 2, true)
            local x, y = 0, 0
            if i%2==1 then x,y = j * FW/3, i==1 and 2 or -2
            else x,y = i==2 and 2 or -2, j * FH/3 end
            t:SetPoint("CENTER", field, side, x, y)
            t:SetSize(12,12)
            t:SetRotation((1-i)*pi*.5)
            t:SetVertexColor(.34,.91,1,.95)
            V.gates[#V.gates+1] = t
        end
    end
    for k=1,16 do
        local t = art(field, k%3 == 0 and "arc-spark" or "wy-spark", "BORDER", 1, true)
        t.x, t.y = 12 + (k * 73) % (FW - 24), 12 + (k * 127) % (FH - 24)
        t:SetPoint("CENTER", field, "TOPLEFT", t.x, -t.y)
        local d = 3 + k % 5
        t:SetSize(d,d)
        V.glints[k] = t
    end
end

function fx.walls(mode)
    local open, cave = mode == "sky", mode == "cavern"
    local a = ARENAS[mode]
    V.arena = a
    V.scene:SetTexture(MEDIA .. a.bg, nil, nil, "TRILINEAR")
    V.scene:SetTexCoord(open and .08 or 0, open and .92 or 1, cave and .15 or 0, open and .86 or 1)
    V.scene:SetVertexColor(unpack(a.tone))
    V.furnace:SetShown(mode == "gauntlet")
    V.ridge:SetShown(open or cave)
    V.ceiling:SetShown(cave)
    if open then
        V.ridge:SetTexture(MEDIA .. "gd-mountains")
        V.ridge:SetVertexColor(.26,.17,.35)
        V.ridge:SetSize(FW,145)
    elseif cave then
        V.ridge:SetTexture(MEDIA .. "gd-spires")
        V.ridge:SetVertexColor(.05,.21,.23)
        V.ridge:SetSize(FW,74)
    end
    local c = a.light
    for i=1,4 do
        local t = V.wall[i]
        t:SetColorTexture(c[1],c[2],c[3],open and .60 or .82)
        if i<=2 then t:SetHeight(open and 1 or 3) else t:SetWidth(open and 1 or 3) end
        V.corners[i]:SetVertexColor(unpack(c))
    end
    for _, t in ipairs(V.gates) do t:SetShown(open) end
    for _, t in ipairs(V.glints) do
        t:SetVertexColor(unpack(a.glint))
        t:SetAlpha(.42)
    end
    win.menu.title:SetTone(c)
    win.menu.line:SetVertexColor(unpack(c))
    win.hud.seal:SetVertexColor(unpack(c))
    win.hud.crest:SetVertexColor(c[1],c[2],c[3],.54)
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
    if g and g.practice then text = Addon.Tr("Practice") .. "   ·   " .. Addon.Tr(text) end
    if V.route and (st ~= "ready" or not g.practice) then
        for _, dot in ipairs(V.route) do dot:Hide() end
    end
    if win.helpShown ~= text then
        win.helpShown = text
        win.help:SetText(text)
    end
    win.help:SetShown(st ~= "ready" and V.bannerT <= 0)
    if st == "ready" then
        local hint = g.mouse and HINT_MOUSE or (Games.Fighting() and HINT_FIGHT or HINT_KEYS)
        if g.practice then hint = Addon.Tr("Practice") .. "   ·   " .. Addon.Tr(hint) end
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

-- Replay the last turn locally. The fatal path is visible until the first input.
local function rehearse(g)
    if g ~= game or g.state ~= "over" or not g.lastTurn then return end
    local n = #g.echo
    local i = g.lastTurn % n + 1
    local h = g.echo[i]
    fx.clear()
    g.state, g.cause, g.practice, g.newBest = "ready", nil, true, false
    g.acc, g.turnX, g.turnY, g.qn, g.chomp = 0, 0, 0, 0, 0
    g.head, g.len, g.grow, g.dir = h.head, h.len, h.grow, h.dir
    g.meals, g.score, g.longest = h.meals, h.score, h.longest
    g.combo, g.comboT, g.bestCombo = h.combo, h.comboT, h.bestCombo
    g.time, g.slowT, g.speed = h.time, h.slowT, h.speed
    g.rockN, g.layout, g.arriving, g.warnT = h.rockN, h.layout, h.arriving, h.warnT
    g.paint, g.ang, g.danger = true, ANG[g.dir], nil
    for c = 1, NCELL do occ[c], rock[c] = 0, 0 end
    for j = 1, g.len do
        local slot = (g.head - j) % CAP + 1
        local c = cellOf(bx[slot], by[slot])
        occ[c] = occ[c] + 1
    end
    for j = 1, g.rockN do
        rockC[j], rockS[j] = h.rocks[j], h.solid[j]
        rock[rockC[j]] = rockS[j]
    end
    fx.rocks()
    for j = 1, 4 do
        itemC[j], itemT[j], bulge[j] = h.items[j], h.times[j], -1
        if itemC[j] ~= 0 then fx.item(j, itemC[j]) end
    end
    if g.slowT > 0 then
        V.slowTint:Show()
        V.slowBar:SetWidth(max(1, FW * g.slowT / SLOW_TIME))
        V.slowBar:Show()
    end
    g.nextX, g.nextY = bx[g.head], by[g.head]
    fx.newGame()
    V.head:SetRotation(g.ang)
    V.route = V.route or {}
    for j = 1, n - 1 do
        local dot = V.route[j]
        if not dot then
            dot = V.world:CreateTexture(nil, "OVERLAY", nil, 6)
            dot:SetTexture(Games.Media .. "sk-disc")
            V.route[j] = dot
        end
        local slot = g.echo[(i - 1 + j) % n + 1].head
        local x, y = cellXY(cellOf(bx[slot], by[slot]))
        dot:SetPoint("CENTER", V.world, "TOPLEFT", x, y)
        local fell = j == n - 1
        dot:SetSize(fell and 12 or 6, fell and 12 or 6)
        dot:SetVertexColor(1, fell and .27 or .82, fell and .22 or .45, .90)
        dot:Show()
    end
end

function fx.over()
    local g = game
    V.world:SetPoint("TOPLEFT", V.field, "TOPLEFT", 0, 0)
    V.shaken = false
    fx.resetEffects()
    V.banner:Hide()
    V.bannerT = 0
    for k=1,NCHIP do
        chL[k] = 0
        V.chip[k]:Hide()
    end
    V.chipLive = 0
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
    local buttons = { { "Menu", function() toMenu(g.mode) end } }
    if g.lastTurn and not full then buttons[2] = { "Practice", function() rehearse(g) end } end
    buttons[#buttons + 1] = { "Play again", function() start(g.mode, g.diff) end }
    win.card:Open({
        title = CAUSE[g.cause] or "Game over",
        tone = (g.newBest or full) and "win" or "lose",
        big = commas(g.score),
        lines = {
            Addon.Tr(g.meals == 1 and "Length %d after %d meal" or "Length %d after %d meals"):format(g.longest, g.meals),
            g.bestCombo > 1 and ("Best combo x" .. g.bestCombo) or "Eat fast for a combo",
            g.practice and Addon.Tr("Practice") or not g.newBest and (s.best[g.mode] or 0) > 0 and Addon.Tr("Your best in %s: %s"):format(Addon.Tr(MODES[g.mode].name), commas(s.best[g.mode])) or nil,
        },
        best = g.newBest,
        buttons = buttons,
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
            if d == OPP[g.dir] then return end
            go(d)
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
    field:SetPoint("TOP", play, "TOP", 0, -58)
    if field.SetClipsChildren then field:SetClipsChildren(true) end
    field:EnableMouse(true)
    V.field = field
    local rim = CreateFrame("Frame", nil, play)
    rim:SetPoint("TOPLEFT", field, "TOPLEFT", -4, 4)
    rim:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", 4, -4)
    for i = 1, 4 do V.wall[i] = rim:CreateTexture(nil, "ARTWORK") end
    V.wall[1]:SetPoint("BOTTOMLEFT", field, "TOPLEFT", -4, 0) V.wall[1]:SetPoint("BOTTOMRIGHT", field, "TOPRIGHT", 4, 0)
    V.wall[2]:SetPoint("TOPLEFT", field, "BOTTOMLEFT", -4, 0) V.wall[2]:SetPoint("TOPRIGHT", field, "BOTTOMRIGHT", 4, 0)
    V.wall[3]:SetPoint("TOPRIGHT", field, "TOPLEFT", 0, 0) V.wall[3]:SetPoint("BOTTOMRIGHT", field, "BOTTOMLEFT", 0, 0)
    V.wall[4]:SetPoint("TOPLEFT", field, "TOPRIGHT", 0, 0) V.wall[4]:SetPoint("BOTTOMLEFT", field, "BOTTOMRIGHT", 0, 0)
    arena(field, rim)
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
            local gl = art(world, "wy-spark", "BORDER", 0, true)
            gl:SetVertexColor(glowCol[1], glowCol[2], glowCol[3], 0.75)
            gl:SetSize(57, 57)
            gl:Hide()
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
        local t = art(world, ITEM_ART[k], "ARTWORK", 2)
        t:SetSize(ITEM_SIZE[k], ITEM_SIZE[k])
        t:Hide()
        V.item[k] = t
    end
    V.turns = {}
    for i = 1, 2 do
        local dot = art(world,"gd-chevron","OVERLAY",2)
        dot:SetVertexColor(.55,1,1,i == 1 and 1 or .82)
        dot:SetSize(26-i*3,26-i*3)
        dot.shade = art(world, "sb-glow", "OVERLAY", 1)
        dot.shade:SetPoint("CENTER", dot)
        dot.shade:SetSize(32,32)
        dot.shade:SetVertexColor(.01,.06,.14,.82)
        dot.shade:Hide()
        dot:Hide()
        V.turns[i] = dot
    end
    V.exit = art(world, "arc-pulse", "OVERLAY", 1, true)
    V.exit:SetSize(38,38)
    V.exit:Hide()
    V.exitLight = art(world, "sb-glow", "BORDER", 1, true)
    V.exitLight:SetSize(74,74)
    V.exitLight:SetPoint("CENTER", V.exit, "CENTER")
    V.exitLight:Hide()
    V.waves, V.waveAt = {}, 0
    for i=1,5 do
        local t = art(world, "arc-pulse", "OVERLAY", 2, true)
        t:Hide()
        V.waves[i] = t
    end
    V.target = art(world, "sb-glow", "BORDER", 1, true)
    V.target:SetVertexColor(.65,1,.62,.34)
    V.target:SetPoint("CENTER", V.item[SHEEP], "CENTER")
    V.target:SetSize(60,60)
    V.target:Hide()
    V.ring = world:CreateTexture(nil, "ARTWORK", nil, 3)
    V.ring:SetTexture(MEDIA .. "wy-ring", nil, nil, "TRILINEAR")
    V.ring:SetVertexColor(1, 0.85, 0.30, 0.9)
    V.ring:Hide()
    V.links = {}
    V.sprout = art(world, "wy-seg", "ARTWORK", 0)
    V.sprout:SetVertexColor(.75,.15,.09)
    V.sprout:Hide()
    V.head = art(world, "wy-head", "ARTWORK", 5)
    V.head:SetSize(HEAD, HEAD)
    V.head:Hide()
    V.headGhost = art(world, "wy-head", "ARTWORK", 5)
    V.headGhost:Hide()
    V.head.echo = V.headGhost
    V.aura = art(world, "sb-glow", "BORDER", -1, true)
    V.aura:SetSize(72,72)
    V.aura:SetVertexColor(1,.32,.05,.46)
    V.aura:SetPoint("CENTER", V.head, "CENTER")
    V.aura:Hide()
    for k = 1, NSPARK do
        local t = art(world, k % 3 == 0 and "arc-spark" or "wy-spark", "OVERLAY", 3, true)
        t:Hide()
        V.spark[k], spL[k], spD[k], spX[k], spY[k], spVX[k], spVY[k] = t, 0, 1, 0, 0, 0, 0
    end

    -- things that sit over the field and do not shake
    local over = CreateFrame("Frame", nil, field)
    over:SetAllPoints(field)
    over:SetFrameLevel(field:GetFrameLevel() + 8)
    V.over = over
    V.scales = {}
    for i = 1, 5 do
        local gem = art(win.hud, "wy-seg", "ARTWORK")
        gem:SetPoint("RIGHT", win.hud.blocks.combo.value, "LEFT", -5 - 12 * (5-i), 0)
        gem:SetSize(14,14)
        gem:SetVertexColor(1,.34 + .105 * i,.10 + .04 * i)
        gem:SetAlpha(.18)
        V.scales[i] = gem
    end
    V.comboBar = play:CreateTexture(nil, "ARTWORK")
    V.comboBar:SetColorTexture(1, 1, 1, .95)
    V.comboBar:SetPoint("TOPLEFT", win.hud, "BOTTOMLEFT", 0, 0)
    V.comboBar:SetSize(FW, 3)
    V.comboBar:Hide()
    V.slowBar = play:CreateTexture(nil, "ARTWORK")
    V.slowBar:SetColorTexture(.40, .80, 1, .95)
    V.slowBar:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -5)
    V.slowBar:SetSize(FW, 2)
    V.slowBar:Hide()
    for k = 1, NCHIP do
        local chip = CreateFrame("Frame", nil, over)
        chip:SetSize(44,20)
        local shadow = art(chip, "sb-glow", "BACKGROUND")
        shadow:SetPoint("TOPLEFT",-18,12)
        shadow:SetPoint("BOTTOMRIGHT",18,-12)
        shadow:SetVertexColor(.01,.01,.03,.92)
        chip.flare = art(chip, "arc-sheen", "BORDER", 1, true)
        chip.flare:SetPoint("BOTTOMLEFT",-7,-3)
        chip.flare:SetPoint("BOTTOMRIGHT",7,-3)
        chip.flare:SetHeight(8)
        chip.text = Kit.Text(chip, 14, C.white, "CENTER")
        chip.text:SetPoint("CENTER")
        chip.text:SetShadowColor(0,0,0,1)
        chip.text:SetShadowOffset(1,-1)
        chip:Hide()
        V.chip[k], chL[k], chX[k], chY[k] = chip, 0, 0, 0
    end
    V.banner = CreateFrame("Frame", nil, play)
    V.banner:SetPoint("BOTTOMLEFT", 24, 6)
    V.banner:SetSize(FW - 206, 34)
    V.banner.text = Kit.Text(V.banner, 12, {1,.8,.42}, "LEFT")
    V.banner.text:SetAllPoints()
    V.banner.text:SetWordWrap(true)
    V.banner:Hide()
    return field
end

local function buildMenu(f, field)
    local m = CreateFrame("Frame", nil, field)
    m:SetSize(348, 268)
    m:SetPoint("CENTER")
    m:SetFrameLevel(field:GetFrameLevel() + 20)
    m:EnableMouse(true)
    Games.Panel(m, "dark")
    local light = art(m, "sb-glow", "BORDER", 1, true)
    light:SetPoint("TOP",0,16)
    light:SetSize(218,98)
    light:SetVertexColor(1,.26,.06,.36)
    local icon = art(m, "wy-head", "ARTWORK", 3)
    icon:SetSize(54,54)
    icon:SetPoint("TOP",4,0)
    icon:SetRotation(-.12)
    for i = 1, 4 do
        local seg = art(m, "wy-seg", "ARTWORK", 2)
        local d = 34 - i*4
        seg:SetSize(d,d)
        seg:SetVertexColor(1 - i*.07,.59-i*.10,.16-i*.02)
        seg:SetPoint("CENTER", icon, "CENTER", -14 - 18*i, -6 + 5*sin(1.5*i))
    end
    local sheep = art(m, "wy-sheep", "ARTWORK", 3)
    sheep:SetSize(29,29)
    sheep:SetPoint("CENTER", icon, "CENTER", 76, -4)
    for i=1,2 do
        local t = art(m, "arc-sheen", "BORDER", 2, true)
        t:SetPoint("TOP", i==1 and -108 or 104,-23)
        t:SetSize(88,9)
        t:SetVertexColor(1,.61,.15,.86)
    end
    m.line = m:CreateTexture(nil,"OVERLAY")
    m.line:SetPoint("TOPLEFT",1,-1)
    m.line:SetPoint("TOPRIGHT",-1,-1)
    m.line:SetHeight(2)
    m.line:SetColorTexture(1,1,1,.84)
    m.title = Kit.Text(m, "huge", C.white, "CENTER")
    m.title:SetPoint("TOP",0,-55)
    m.rule = Kit.Text(m, "small", { .86,.88,.92 }, "CENTER")
    m.rule:SetPoint("TOP",0,-82)
    m.rule:SetWidth(324)
    m.rule:SetWordWrap(true)
    m.diff = Kit.Segmented(m, { { 1, DIFFS[1].name }, { 2, DIFFS[2].name }, { 3, DIFFS[3].name } }, function(k)
        store().diff = k
        m.note:SetText(DIFFS[k].note)
    end)
    m.diff:SetSize(310, 28)
    m.diff:SetPoint("TOP", 0, -122)
    m.diff:Layout()
    m.note = Kit.Text(m, "small", { .82,.84,.88 }, "CENTER")
    m.note:SetPoint("TOP", 0, -159)
    m.note:SetWidth(320)
    m.note:SetWordWrap(true)
    m.best = Kit.Text(m, "small", { .82,.84,.88 }, "CENTER")
    m.best:SetPoint("TOP", 0, -194)
    m.go = Kit.Button(m, "Start", 170, 30, function() start(f.mode) end, "primary")
    m.go:SetPoint("BOTTOM", 0, 15)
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
    local f = Kit.Window("FojjiCoreWyrm", "Wyrm", FW + 48, FH + 180)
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
    f.hud:SetPoint("TOPLEFT", 24, -4)
    f.hud:SetPoint("TOPRIGHT", -24, -4)
    f.hud.crest = art(f.hud, "arc-sheen", "BACKGROUND", 2, true)
    f.hud.crest:SetPoint("CENTER")
    f.hud.crest:SetSize(132,30)
    local seal = art(f.hud, "su-rune", "BORDER", 1, true)
    seal:SetSize(40,40)
    seal:SetPoint("CENTER")
    seal:SetAlpha(.62)
    f.hud.seal = seal
    local emblem = art(f.hud, "wy-head", "ARTWORK", 1)
    emblem:SetPoint("CENTER",1,0)
    emblem:SetSize(28,28)
    emblem:SetRotation(.4)
    f.hud.emblem = emblem
    local field = buildField(play)
    f.field = field
    f.menu = buildMenu(f, field)
    f.card = Games.ResultCard(field)

    field:SetScript("OnMouseDown", function()
        if game and game.state == "ready" and game.mouse then go() end
    end)

    local foot = CreateFrame("Frame", nil, play)
    foot:SetPoint("BOTTOMLEFT", 24, 6)
    foot:SetSize(FW - 206, 34)
    f.help = Kit.Text(foot, 12, { .78,.80,.84 }, "LEFT")
    f.help:SetAllPoints()
    f.help:SetWordWrap(true)
    f.ready = CreateFrame("Frame", nil, foot)
    f.ready:SetAllPoints()
    f.ready.text = Kit.Text(f.ready, 12, {1,.86,.54}, "LEFT")
    f.ready.text:SetAllPoints()
    f.ready.text:SetWordWrap(true)
    f.ready:Hide()
    f.restart = Kit.Button(play, "Restart", 108, 26, function() if game then start(game.mode, game.diff) end end)
    f.restart:SetPoint("BOTTOMRIGHT", -24, 10)
    f.toMenu = Kit.Button(play, "Menu", 80, 26, function() toMenu(f.mode) end)
    f.toMenu:SetPoint("RIGHT", f.restart, "LEFT", -6, 0)

    buildBoard(board)

    loop = Games.Loop(f, frame)
    loop.maxStep = .125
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
            "After a crash, choose Practice to retry the last few turns without changing your score.",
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
    f.steer = tools:Add("fc:icon-mouse", function()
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
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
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
function WY._go(dir) return go(dir) end
function WY._turn(dir) return pushTurn(dir) end
function WY._rand(fn) rand = fn or math.random end
function WY._grid() return bx, by, occ, rock, itemC, itemT end
function WY._put(k, x, y, life)
    removeItem(k)
    itemC[k], itemT[k] = cellOf(x, y), life or 0
    fx.item(k, itemC[k])
end
function WY._loop() return loop end
