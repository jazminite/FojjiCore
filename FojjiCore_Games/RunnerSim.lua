local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
if not (Games.Rng and Games.Register) then return end

-- Stormwind Run: the rules. You run down three lanes, away from the eye: hop low things, roll under
-- high ones, step round the rest, and run up the ramps onto the wagons. Trip and whoever is
-- chasing you closes in; trip again before he drops back and you are caught. Nothing in this file
-- draws anything. The course is laid, the runner moved and every knock decided here, in fixed
-- 1/120s steps, so the game plays the same at any frame rate. Runner.lua shows it.
--
-- Distances are in track units (3 to a metre). A thing sits at a place along the course (pos) in a
-- lane (-1, 0 or 1); its depth in front of you is pos - dist. Heights are in pixels at full size.
local RN = {}
Games.Runner = RN
local Sim = {}
RN.Sim = Sim

local floor, min, max, exp = math.floor, math.min, math.max, math.exp

local R = {
    Z_VIS = 150,            -- things come into view this far ahead
    Z_GEN = 172,            -- the course is laid this far ahead
    Z_GONE = -9,            -- and forgotten this far behind
    V0 = 34, V1 = 56,       -- speed at the start and in the long run (units a second)
    RAMP_T = 42,            -- how quickly the speed gets there
    RAMP_DIST = 7000,       -- the patterns are at their hardest from here on
    MIN_GAP = 24,           -- rows of obstacles are never closer than this
    UNIT_M = 3,
    LANE_EASE = 15, LANE_MIN = 2.2,     -- changing lanes: quick at first, settling gently
    JUMP_V = 575, BOOT_V = 800, GRAV = 2100, SLAM_V = 900,
    ROLL_T = 0.62, JUMP_BUF = 0.14, COYOTE = 0.09,
    STAND_H = 92, ROLL_H = 42, FOOT = 4,
    HIT_X = 0.42,           -- how far off a lane still counts as in it
    WAGON_H = 84, CAR_L = 22, RAMP_L = 14,
    STEP_UP = 5,            -- this close to a wagon's top and you make it onto it
    GRAB_X = 0.62, GRAB_Z = 1.9, GRAB_Y = 34, MID = 44,
    MAG_Z = 46,
    FLY_H = 176, FLY_V = 1.25,
    CHASE_T = 5,            -- after a stumble the chaser stays on your heels this long
    SLOW_T = 0.45, INVUL_T = 1.05,
    COIN_PTS = 5, MAX_STAGE_MULT = 6,
    STAGE_LEN = 1050, NSTAGE = 7,  -- 350 m per district
    STAGE_PAD = 84,         -- nothing stands this close to the gate between two stages
    MILE = 250,
    DEAD_T = 1.3,
    SLICE = 1 / 120,
    NOBS = 20, NWAG = 8, NITEM = 84, NACT = 6,
    -- now and then the street empties for a moment and something silly crosses your path
    EV_FROM = 360, EV_GAP = 170,
    T_MAGNET = 8, T_DOUBLE = 10, T_BOOTS = 10, T_FLY = 6,
}
Sim.R = R

-- lo..hi is the part of the lane an obstacle fills
local KINDS = {
    low = { lo = 0, hi = 32, zh = 1.4, act = "jump", trip = true },
    high = { lo = 54, hi = 150, zh = 1.2, act = "roll" },
    full = { lo = 0, hi = 150, zh = 1.5, act = "dodge" },
}
Sim.Kinds = KINDS
-- items: 1 coin, 2 sapphire, 3 magnet, 4 score doubler, 5 spring boots, 6 wings
local COIN, GEM, MAGNET, DOUBLE, BOOTS, WINGS = 1, 2, 3, 4, 5, 6
local NONE, LOW, HIGH, FULL, WAGON = 0, 1, 2, 3, 4
local ARC = { 52, 80, 90, 80, 52 } -- coin heights over something you jump

-- The window listens here: Sim.emit(what, a, b, c). It never changes the game.
Sim.emit = function() end
local function fire(what, a, b, c) Sim.emit(what, a, b, c) end

-- coins taken without a pause make a streak; a lane left this late before something solid is a close shave
R.STREAK_T, R.STREAK_N, R.NEAR_T, R.NEAR_PTS = 1.4, 10, 0.26, 25

function Sim.StageAt(pos)
    return floor(pos / R.STAGE_LEN) % R.NSTAGE + 1
end
-- where the next gate is
function Sim.Gate(pos)
    return (floor(pos / R.STAGE_LEN) + 1) * R.STAGE_LEN
end
local function nearGate(pos, pad)
    local gate = floor(pos / R.STAGE_LEN + 0.5) * R.STAGE_LEN
    if gate < R.STAGE_LEN then return nil end
    local d = pos - gate
    if d < 0 then d = -d end
    return d < pad and gate or nil
end

local function addObs(g, kind, lane, pos)
    local K = KINDS[kind]
    local list = g.obs
    for i = 1, R.NOBS do
        local o = list[i]
        if not o.on then
            o.on, o.kind, o.lane, o.pos = true, kind, lane, pos
            o.lo, o.hi, o.zh = K.lo, K.hi, K.zh
            o.z = pos - g.dist
            o.gen = o.gen + 1
            o.stage, o.var, o.done = Sim.StageAt(pos), g.rng(1, 2), false
            return o
        end
    end
end
local function addWagon(g, lane, p1, p2, ramp)
    local list = g.wagons
    for i = 1, R.NWAG do
        local w = list[i]
        if not w.on then
            w.on, w.lane, w.p1, w.p2, w.ramp = true, lane, p1, p2, ramp
            w.gen = w.gen + 1
            w.stage, w.hit = Sim.StageAt(p1), false
            return w
        end
    end
end
-- A spectator at the side of a sapphire trail.
local function addActor(g, kind, lane, pos)
    local list = g.actors
    for i = 1, R.NACT do
        local a = list[i]
        if not a.on then
            a.on, a.kind, a.lane, a.pos, a.side = true, kind, lane, pos, 0
            a.gen, a.gone = a.gen + 1, false
            return a
        end
    end
end
local function addItem(g, kind, lane, pos, h)
    if nearGate(pos, 30) then return end
    local list = g.items
    -- Flight can fill the pool with coins. Leave three places for the
    -- next sapphire trail rather than making a perfect stage impossible.
    local limit = kind == GEM and R.NITEM or R.NITEM - 3
    for i = 1, limit do
        local it = list[i]
        if not it.on then
            it.on, it.kind, it.lane, it.pos, it.h = true, kind, lane, pos, h
            it.gen = it.gen + 1
            return it
        end
    end
end

-- Each district opens on a short phrase. 0 means an open lane, 1 a jump,
-- 2 a roll. The side the route starts on changes with the seed. After that
-- we mix free runs, slaloms and alternate lines up onto cart roofs.
local ROUTES = {
    { turns = .42, jump = .54, carts = .19, beat = { NONE, NONE, LOW, HIGH } }, -- city
    { turns = .68, jump = .78, carts = .08, beat = { NONE, LOW, NONE, LOW, NONE } }, -- forest
    { turns = .32, jump = .34, carts = .52, beat = { HIGH, NONE, HIGH, LOW } }, -- mine
    { turns = .81, jump = .50, carts = .07, beat = { NONE, NONE, NONE, NONE, LOW } }, -- snow
    { turns = .46, jump = .70, carts = .28, beat = { LOW, LOW, HIGH, NONE } }, -- docks
    { turns = .58, jump = .30, carts = .14, beat = { HIGH, LOW, HIGH, NONE, LOW } }, -- grove
    { turns = .57, jump = .53, carts = .39, beat = { LOW, HIGH, LOW, HIGH, NONE } }, -- foundry
}
-- One row of obstacles across the three lanes. There is always a way through: a lane (the path)
-- that is clear or needs one hop or one roll, that never has a wagon standing in it, and that
-- never moves more than one lane between rows.
local function genRow(g)
    local rng, pos = g.rng, g.genPos
    local gate = nearGate(pos, R.STAGE_PAD)
    if gate then pos = gate + R.STAGE_PAD end
    -- the patterns start a fair way up the scale: the first half minute should not be a stroll
    local ramp = min(1, 0.22 + (pos - g.start) / R.RAMP_DIST)
    local n = g.rows
    local cells, block = g.cells, g.block
    if pos >= g.nextEvent and n >= 6 and Sim.StartEvent(g, pos) then return end

    local zone = Sim.StageAt(pos)
    local route = ROUTES[zone]
    if g.zone ~= zone then
        g.zone, g.zoneRow = zone, 0
    end
    g.zoneRow = g.zoneRow + 1
    local beat = route.beat[g.zoneRow]
    local slalom = beat and (zone == 2 or zone == 4)
    local old, path = g.path, g.path
    if n >= 2 and (slalom or rng() < route.turns) then
        local dir = rng() < 0.5 and -1 or 1
        if old + dir < -1 or old + dir > 1 then dir = -dir end
        if block[old + dir + 2] <= pos then
            path = old + dir
        elseif old - dir >= -1 and old - dir <= 1 and block[old - dir + 2] <= pos then
            path = old - dir
        end
    end

    local pc = NONE
    if n >= 2 then
        if beat then
            pc = beat
        elseif rng() >= 0.42 - 0.24 * ramp then
            pc = rng() < route.jump and LOW or HIGH
        end
        -- the same move three times running gets dull
        if pc ~= NONE and pc == g.last1 and pc == g.last2 then pc = pc == LOW and HIGH or LOW end
    end
    local others = 0
    local pEmpty = n < 3 and 0.66 or (0.50 - 0.32 * ramp)
    local toGate = Sim.Gate(pos) - pos
    for lane = -1, 1 do
        local c = NONE
        if lane == path then
            c = pc
        elseif block[lane + 2] <= pos then
            -- a lane you have just been steered out of is often shut behind you
            local shut = lane == old and path ~= old and n >= 3 and rng() < 0.6
            if slalom or shut or rng() >= pEmpty then
                local r = rng()
                if slalom then c = FULL
                elseif r < route.carts and n >= 3 and toGate > R.STAGE_PAD + 3 * R.CAR_L then c = WAGON
                elseif shut or r < 0.58 then c = FULL
                elseif r < 0.80 then c = LOW
                else c = HIGH end
            end
        end
        cells[lane + 2] = c
        if c ~= NONE and lane ~= path then others = others + 1 end
    end
    -- never an empty row
    if others == 0 and pc == NONE and n >= 1 then
        local lane = path + (rng() < 0.5 and -1 or 1)
        if lane < -1 or lane > 1 then lane = path - (lane - path) end
        if block[lane + 2] <= pos then
            cells[lane + 2] = FULL
        elseif n >= 2 then
            pc = LOW
            cells[path + 2] = LOW
        end
    end

    for lane = -1, 1 do
        local c = cells[lane + 2]
        if c == LOW then
            addObs(g, "low", lane, pos)
        elseif c == HIGH then
            addObs(g, "high", lane, pos)
        elseif c == FULL then
            addObs(g, "full", lane, pos)
        elseif c == WAGON then
            local cars = rng(1, 3)
            local p2 = pos + cars * R.CAR_L
            local up = rng() < (zone == 3 and 0.92 or 0.58)
            if addWagon(g, lane, pos, p2, up) then
                -- nothing else in this lane until you are well clear of the far end
                block[lane + 2] = p2 + (up and 32 or 20)
                if up then
                    for q = pos + 4, p2 - 3, 3.6 do addItem(g, COIN, lane, q, R.WAGON_H + 26) end
                    -- and three more to follow down off the far end
                    addItem(g, COIN, lane, p2 + 3, R.WAGON_H + 20)
                    addItem(g, COIN, lane, p2 + 6, R.WAGON_H + 4)
                    addItem(g, COIN, lane, p2 + 9, R.WAGON_H - 22)
                end
            end
        end
    end

    local gap = pos - g.lastPos
    local mid = pos - gap * 0.5
    local midUsed = false
    if pos >= g.nextPick and n >= 4 then
        local r = rng()
        local kind = r < 0.30 and MAGNET or r < 0.56 and DOUBLE or r < 0.80 and BOOTS or WINGS
        -- the first one of a run is always the magnet, and comes early
        if g.picked == 0 then kind = MAGNET end
        g.picked = g.picked + 1
        addItem(g, kind, path, mid, 44)
        g.nextPick = pos + 480 + rng(0, 380)
        midUsed = true
    end
    if beat or rng() < 0.78 then
        local step = max(3.2, g.pace * 0.105)
        if pc == LOW then
            for i = -2, 2 do addItem(g, COIN, path, pos + i * step, ARC[i + 3]) end
        elseif pc == HIGH then
            for i = -1, 1 do addItem(g, COIN, path, pos + i * step, 22) end
        elseif not midUsed then
            local k = 3 + rng(0, 3)
            -- where the way through changes lane, the coins lead you across
            local from = n >= 2 and old or path
            for i = 1, k do
                addItem(g, COIN, from + (path - from) * (i - 1) / (k - 1), mid + (i - (k + 1) / 2) * 3.6, 26)
            end
        end
    end

    if g.trace then g.trace[#g.trace + 1] = { pos = pos, path = path, pc = pc } end
    g.last2, g.last1 = g.last1, pc
    g.path, g.rows, g.lastPos = path, n + 1, pos
    local gapT = (1.12 - 0.40 * ramp) * (0.95 + 0.34 * rng())
    -- Allow a full ordinary jump and time to steer; keep the opening beats regular.
    if beat then gapT = 1.06 - 0.23 * ramp end
    g.genPos = pos + max(R.MIN_GAP, (g.pace + 2) * gapT)
end

-- The street empties from pos for a stretch, and something happens in it. Returns false when it
-- can't (too near a gate). The things in it are started from triggers as you come up to them, so
-- that they meet you inside the empty stretch whatever your speed.
function Sim.StartEvent(g, pos)
    local rng, start = g.rng, pos
    for i = 1, 3 do start = max(start, g.block[i] + 8) end
    local gate = Sim.Gate(pos)
    -- Three sapphires through a clear stretch. Never put them behind a gate
    -- or on a ramp. The trails alternate between a sweep, a feint and a fork.
    local gap = max(28, g.pace * 0.68)
    local len = 52 + gap * 2
    g.nextEvent = gate + R.EV_FROM + rng(0, R.EV_GAP)
    if start + len + R.STAGE_PAD > gate then return false end
    local lane, from, entry = g.path, g.path, g.path
    local dir = lane ~= 0 and -lane or (rng() < 0.5 and -1 or 1)
    local pattern = (g.events + g.routeSeed) % 3
    for i = 1, 3 do
        if (i == 2 and pattern ~= 2) or (i == 1 and pattern == 2) then
            lane = from + dir
        elseif i == 3 then
            if pattern == 1 then lane = lane == 0 and dir or 0
            else lane = entry end
        end
        local q = start + 18 + (i - 1) * gap
        if i > 1 then
            for k = 1, 5 do
                addItem(g, COIN, from + (lane - from) * k / 6, q - gap + gap * k / 6, 26)
            end
        end
        addItem(g, GEM, lane, q, 46)
        from = lane
    end
    g.path = lane
    -- Street scenes are decorative. A slow or unavailable model must never
    -- be capable of hurting the runner. Keep the centre of the route clear.
    local kind = (g.events + g.sceneSeed) % 3
    local actor = kind == 0 and "murloc" or (kind == 1 and "chicken" or "kobold")
    local side = rng() < .5 and 1 or -1
    for k = 1, (kind == 2 and 1 or 3) do
        g.trig[#g.trig + 1] = {
            at = start + k * 6 - R.Z_VIS + 24, kind = actor,
            lane = side * (1.67 + k * .09),
            first = k == 1, event = "gems",
        }
    end
    g.events = g.events + 1
    g.genPos, g.lastPos = start + len, start + len - R.MIN_GAP
    return true
end

function Sim.Fill(g)
    while g.genPos - g.dist < R.Z_GEN do genRow(g) end
end

-- opts (all optional): magnetT, doubleT, bootsT, flyT seconds each pickup lasts,
-- headStart seconds on the wing at the off, trace = {} to have every row noted in it (for tests)
function Sim.New(seed, opts)
    opts = opts or {}
    local head = tonumber(opts.headStart) or 0
    local practice = opts.practice and max(1, min(R.NSTAGE, floor(tonumber(opts.practice) or 1)))
    local offset = practice and (practice - 1) * R.STAGE_LEN or 0
    local g = {
        state = "ready", seed = seed, rng = Games.Rng(seed),
        time = 0, start = offset, dist = offset, pdist = offset, speed = R.V0, pace = R.V0, practice = practice,
        gems = 0, charge = 0, shield = false, shields = 0, stageN = practice and practice - 1 or 0,
        lane = 0, from = 0, x = 0, px = 0, y = 0, py = 0, vy = 0, air = false, slam = false,
        floor = 0, coyote = 0, roll = 0, jumpBuf = 0, holdRoll = false,
        magnet = 0, dbl = 0, boots = 0, fly = 0, invul = 0, chase = 0, slow = 0,
        magnetT = tonumber(opts.magnetT) or R.T_MAGNET, doubleT = tonumber(opts.doubleT) or R.T_DOUBLE,
        bootsT = tonumber(opts.bootsT) or R.T_BOOTS, flyT = tonumber(opts.flyT) or R.T_FLY, headStart = head,
        flyNext = 0, flyEnd = 0, flyLane = 0, flyRun = 0,
        coins = 0, pts = 0, score = 0, metres = 0, mile = 0, mult = 1,
        stages = 0, picks = 0, jumps = 0, rolls = 0, stumbles = 0, flights = 0, topM = 0, top = 0,
        obs = {}, wagons = {}, items = {}, cells = { 0, 0, 0 }, block = { 0, 0, 0 },
        genPos = offset + (practice and R.STAGE_PAD or 80), lastPos = offset + 36, path = 0, rows = 0, last1 = 0, last2 = 0,
        nextPick = offset + 150, picked = 0, deadT = 0, trace = opts.trace, clean = 0, cleanFrom = offset,
        streak = 0, coinT = -9, bestStreak = 0, nears = 0, laneT = -9,
        actors = {}, trig = {}, events = 0,
    }
    g.nextEvent = offset + R.EV_FROM + g.rng(0, R.EV_GAP)
    g.routeSeed, g.sceneSeed = g.rng(0, 2), g.rng(0, 2)
    for i = 1, R.NACT do
        g.actors[i] = { on = false, gen = 0, kind = "murloc", lane = 0, pos = 0, side = 0 }
    end
    for i = 1, R.NOBS do
        g.obs[i] = { on = false, gen = 0, kind = "low", lane = 0, pos = 0, z = 0, lo = 0, hi = 0, zh = 1, stage = 1, var = 1, done = false }
    end
    for i = 1, R.NWAG do g.wagons[i] = { on = false, gen = 0, lane = 0, p1 = 0, p2 = 0, ramp = false, stage = 1 } end
    for i = 1, R.NITEM do g.items[i] = { on = false, gen = 0, kind = COIN, lane = 0, pos = 0, h = 0 } end
    for i = 0, 9 do addItem(g, COIN, 0, offset + 24 + i * 3.6, 26) end
    Sim.Fill(g)
    return g
end

local function takeOff(g, seconds)
    g.fly, g.air, g.vy, g.roll, g.slam = seconds, true, 0, 0, false
    g.flights = g.flights + 1
    g.flyNext, g.flyLane, g.flyRun = g.dist + 26, g.lane, 0
    g.flyEnd = g.dist + seconds * g.speed * R.FLY_V - 30
end

function Sim.Begin(g)
    if g.state ~= "ready" then return false end
    g.state = "play"
    g.pdist, g.px, g.py = g.dist, g.x, g.y
    if g.headStart > 0 then takeOff(g, g.headStart) end
    return true
end

local function crash(g, why, lane, stage)
    g.state, g.deadT, g.cause, g.causeStage = "dying", 0, why, stage or Sim.StageAt(g.dist)
    g.jumpBuf, g.roll, g.slam, g.fly = 0, 0, false, 0
    fire("crash", why, lane or g.lane, g.causeStage)
end
-- Every real impact passes through this one rule. A blocked turn is just
-- refused. A new, distinct hit during a chase is the only lethal contact.
local function stumble(g, why, lane, stage)
    if g.invul > 0 or g.fly > 0 or g.state ~= "play" then return end
    if g.shield then
        g.shield, g.invul = false, R.INVUL_T
        fire("guard", why, lane)
        return
    end
    if g.chase > 0 then return crash(g, why, lane, stage) end
    g.chase, g.invul, g.slow = R.CHASE_T, R.INVUL_T, R.SLOW_T
    g.stumbles = g.stumbles + 1
    g.cleanFrom = g.dist
    g.streak, g.coinT = 0, -9
    fire("stumble", why, lane or g.lane)
end

-- is there something standing right beside you in that lane?
local function sideShut(g, lane)
    local dist, y = g.dist, g.y
    for i = 1, R.NWAG do
        local w = g.wagons[i]
        if w.on and not w.hit and w.lane == lane and dist > w.p1 - (w.ramp and 0 or 1.2) and dist < w.p2 and y < R.WAGON_H - R.STEP_UP then return true end
    end
    for i = 1, R.NOBS do
        local o = g.obs[i]
        if o.on and o.kind == "full" and o.lane == lane and not o.done then
            local z = o.pos - dist
            if z < o.zh + 0.6 and z > -o.zh and y < o.hi then return true end
        end
    end
    return false
end

Sim.Shut = sideShut

-- ---------------------------------------------------------------- the controls
function Sim.Steer(g, dir)
    if g.state ~= "play" then return false end
    local to = g.lane + dir
    if to < -1 or to > 1 then
        fire("edge", dir)
        return false
    end
    if g.fly <= 0 and sideShut(g, to) then
        fire("side", dir)
        return false
    end
    g.from, g.lane, g.laneT = g.lane, to, g.time
    fire("lane", dir)
    return true
end
function Sim.Jump(g)
    if g.state ~= "play" or g.fly > 0 then return false end
    g.jumpBuf = R.JUMP_BUF
    return true
end
-- on the ground this rolls; in the air it drops you straight back down, already rolling
function Sim.Roll(g)
    if g.state ~= "play" or g.fly > 0 then return false end
    g.jumpBuf = 0
    if g.air then
        if g.vy > -R.SLAM_V then g.vy = -R.SLAM_V end
        g.slam = true
    else
        g.roll = R.ROLL_T
        g.rolls = g.rolls + 1
        fire("roll")
    end
    return true
end

-- you left that lane only just in time
local function shave(g, lane)
    if g.lane == lane or g.from ~= lane or g.time - g.laneT > R.NEAR_T then return end
    g.nears = g.nears + 1
    local bonus = R.NEAR_PTS * g.mult
    g.pts = g.pts + bonus
    fire("near", lane, bonus)
end

local function take(g, it)
    it.on = false
    local kind = it.kind
    if kind == COIN then
        g.coins = g.coins + 1
        g.pts = g.pts + R.COIN_PTS * g.mult
        local n = (g.time - g.coinT <= R.STREAK_T) and g.streak + 1 or 1
        g.streak, g.coinT = n, g.time
        if n > g.bestStreak then g.bestStreak = n end
        fire("coin", it.lane, it.h, n)
        if n % R.STREAK_N == 0 then
            -- every tenth coin in a row is worth the whole run of them again
            local bonus = n * g.mult
            g.pts = g.pts + bonus
            fire("streak", n, bonus)
        end
        return
    end
    if kind == GEM then
        g.gems, g.charge = g.gems + 1, g.charge + 1
        if g.charge >= 3 then
            g.charge = 0
            local bonus = (g.shield and 250 or 100) * g.mult
            g.pts = g.pts + bonus
            local held = g.shield
            g.shield, g.shields = true, g.shields + 1
            fire("shield", bonus, held)
        else
            fire("gem", g.charge)
        end
        return
    end
    g.picks = g.picks + 1
    if kind == MAGNET then
        g.magnet = g.magnetT
    elseif kind == DOUBLE then
        g.dbl = g.doubleT
    elseif kind == BOOTS then
        g.boots = g.bootsT
    else
        takeOff(g, g.flyT)
    end
    fire("power", kind)
end

-- One fixed step. Everything that decides the game happens here and nowhere else.
function Sim.Step(g, dt)
    g.time = g.time + dt
    if g.state == "dying" then
        g.deadT = g.deadT + dt
        g.speed = g.speed * (1 - min(1, 5 * dt))
        g.dist = g.dist + g.speed * dt
        if g.y > g.floor then
            g.vy = g.vy - R.GRAV * dt
            g.y = g.y + g.vy * dt
            if g.y < g.floor then g.y = g.floor end
        end
        return
    end
    if g.state ~= "play" then return end

    local flying = g.fly > 0
    local speed = R.V0 + (R.V1 - R.V0) * (1 - exp(-g.time / R.RAMP_T))
    -- Course spacing follows the underlying pace, never the temporary
    -- slowdown on a hit or the boost during flight.
    g.pace = speed
    if flying then speed = speed * R.FLY_V end
    if g.slow > 0 then
        g.slow = g.slow - dt
        speed = speed * (1 - 0.45 * max(0, g.slow) / R.SLOW_T)
    end
    g.speed = speed
    local step = speed * dt
    local was = g.dist
    local dist = was + step
    g.dist = dist

    -- across the lanes: most of the way quickly, the last of it gently
    local x, want = g.x, g.lane
    if x ~= want then
        local d = want - x
        local move = d * (1 - exp(-R.LANE_EASE * dt))
        local least = R.LANE_MIN * dt
        if d > 0 then
            if move < least then move = least end
            if move > d then move = d end
        else
            if move > -least then move = -least end
            if move < d then move = d end
        end
        x = x + move
        g.x = x
    end

    -- what is underfoot: the ground, a ramp, or the top of a wagon
    local y = g.y
    local ground = 0
    local list = g.wagons
    for i = 1, R.NWAG do
        local w = list[i]
        if w.on then
            if w.p2 < dist - 14 then
                w.on = false
            else
                local dx = x - w.lane
                if dx < 0 then dx = -dx end
                if was < w.p1 and dist >= w.p1 and not flying and y < R.WAGON_H - R.STEP_UP then shave(g, w.lane) end
                if dx < 0.5 and not flying and not w.hit then
                    if w.ramp and dist >= w.p1 - R.RAMP_L and dist < w.p1 then
                        -- Sample right up to the lip. The old half-unit gap left
                        -- the feet just below step height on some fast steps.
                        local h = R.WAGON_H * (dist - w.p1 + R.RAMP_L) / R.RAMP_L
                        if h > ground then ground = h end
                    elseif dist >= w.p1 and dist <= w.p2 then
                        if y >= R.WAGON_H - R.STEP_UP or (w.ramp and was < w.p1 and not g.air) then
                            ground = R.WAGON_H
                        elseif g.lane == w.lane then
                            -- Consume the whole wagon, not one hit per physics step.
                            -- This also covers landing inside one as wings expire.
                            if was < w.p1 then
                                w.hit = true
                                stumble(g, "wagon", w.lane, w.stage)
                                if g.state ~= "play" then return end
                            elseif g.invul > 0 then
                                w.hit = true
                            elseif g.from ~= w.lane then
                                g.lane = g.from
                            end
                        end
                    end
                end
            end
        end
    end
    g.floor = ground

    -- up and down
    if g.jumpBuf > 0 then g.jumpBuf = g.jumpBuf - dt end
    if flying then
        g.fly = g.fly - dt
        y = y + (R.FLY_H - y) * (1 - exp(-6 * dt))
        if g.fly <= 0 then
            g.fly, g.air, g.vy = 0, true, 0
            if g.invul < 1.1 then g.invul = 1.1 end
            fire("flyEnd")
        elseif g.flyNext < g.flyEnd and g.flyNext < dist + R.Z_VIS then
            -- a trail of coins to follow through the air
            addItem(g, COIN, g.flyLane, g.flyNext, R.FLY_H + R.MID)
            g.flyNext, g.flyRun = g.flyNext + 3.6, g.flyRun + 1
            if g.flyRun >= 9 then
                g.flyRun = 0
                local to = g.flyLane + (g.rng() < 0.5 and -1 or 1)
                if to < -1 or to > 1 then to = g.flyLane - (to - g.flyLane) end
                g.flyLane = to
                g.flyNext = g.flyNext + 5
            end
        end
    elseif g.air then
        g.vy = g.vy - R.GRAV * dt
        y = y + g.vy * dt
        if y <= ground and g.vy <= 0 then
            y, g.vy, g.air = ground, 0, false
            local slam = g.slam
            if slam then
                g.slam = false
                g.roll = R.ROLL_T
                g.rolls = g.rolls + 1
            end
            fire("land", slam)
        end
    else
        if ground < y - 3 then
            -- ran off the end of something
            g.air, g.vy, g.coyote = true, 0, R.COYOTE
        else
            y = ground
        end
    end
    if g.coyote > 0 then g.coyote = g.coyote - dt end
    if g.jumpBuf > 0 and not flying and (not g.air or g.coyote > 0) then
        g.air, g.vy, g.jumpBuf, g.roll, g.slam, g.coyote = true, g.boots > 0 and R.BOOT_V or R.JUMP_V, 0, 0, false, 0
        g.jumps = g.jumps + 1
        fire("jump")
    end
    g.y = y
    if not g.air and ground > R.WAGON_H - 1 then g.top = g.top + step end
    if g.roll > 0 then
        g.roll = g.roll - dt
        if g.roll <= 0 then g.roll = g.holdRoll and 0.05 or 0 end
    end
    if g.magnet > 0 then g.magnet = max(0, g.magnet - dt) end
    if g.dbl > 0 then g.dbl = max(0, g.dbl - dt) end
    if g.boots > 0 then g.boots = max(0, g.boots - dt) end
    if g.invul > 0 then g.invul = max(0, g.invul - dt) end
    if g.chase > 0 then
        g.chase = g.chase - dt
        if g.chase <= 0 then
            g.chase = 0
            fire("lost")
        end
    end

    -- obstacles
    local low = y + R.FOOT
    local high = y + ((g.roll > 0 or g.slam) and R.ROLL_H or R.STAND_H)
    list = g.obs
    for i = 1, R.NOBS do
        local o = list[i]
        if o.on then
            local z = o.pos - dist
            o.z = z
            if z < R.Z_GONE then
                o.on = false
            elseif z < o.zh and z > -o.zh and not o.done and not flying then
                local dx = x - o.lane
                if dx < 0 then dx = -dx end
                -- Respect an accepted dodge straight away. The visible model eases
                -- across the lane for a few more frames. Never hit from behind.
                if dx < R.HIT_X and g.lane == o.lane and z >= -0.25 and high > o.lo and low < o.hi then
                    o.done = true
                    if o.kind == "low" then fire("trip", o.lane, o.stage, i) end
                    stumble(g, o.kind == "low" and "trip" or o.kind, o.lane, o.stage)
                    if g.state ~= "play" then return end
                end
            elseif z <= -o.zh and not o.done and o.kind == "full" then
                o.done = true
                if not flying then shave(g, o.lane) end
            end
        end
    end

    -- what moves about in the street
    local tl = g.trig
    for i = #tl, 1, -1 do
        local t = tl[i]
        if dist >= t.at then
            table.remove(tl, i)
            addActor(g, t.kind, t.lane, dist + R.Z_VIS - 2)
            if t.first then fire("event", t.event, t.lane) end
        end
    end
    list = g.actors
    for i = 1, R.NACT do
        local a = list[i]
        if a.on then
            a.lane = a.lane + a.side * dt
            local z = a.pos - dist
            if z < R.Z_GONE - 4 or z > R.Z_VIS + 20 or a.lane > 2.8 or a.lane < -2.8 then
                a.on = false
            elseif not a.gone and z < 16 then
                -- whatever is only passing through gets out of your way
                a.gone = true
                a.side = a.lane < 0 and -3.4 or 3.4
            end
        end
    end

    -- coins and pickups
    local mid = y + R.MID
    local pull = g.magnet > 0
    list = g.items
    for i = 1, R.NITEM do
        local it = list[i]
        if it.on then
            local z = it.pos - dist
            if z < -6 then
                it.on = false
            elseif z < R.GRAB_Z and z > -R.GRAB_Z then
                -- Sapphires test steering, even mid-jump or as flight ends.
                if (pull and it.kind == COIN) or (it.kind == GEM and math.abs(x - it.lane) < R.GRAB_X) then
                    take(g, it)
                else
                    local dx, dy = x - it.lane, mid - it.h
                    if dx < 0 then dx = -dx end
                    if dy < 0 then dy = -dy end
                    if dx < R.GRAB_X and dy < R.GRAB_Y then take(g, it) end
                end
            end
        end
    end

    if g.genPos - dist < R.Z_GEN then Sim.Fill(g) end

    local sn = floor(dist / R.STAGE_LEN)
    if sn ~= g.stageN and g.practice then
        g.state, g.cleared, g.deadT = "dying", true, R.DEAD_T
        g.dist = g.start + R.STAGE_LEN
        dist = g.dist
    elseif sn ~= g.stageN then
        g.stageN, g.stages = sn, g.stages + 1
        fire("stage", sn % R.NSTAGE + 1)
    end
    local mult = min(R.MAX_STAGE_MULT, 1 + g.stages) * (g.dbl > 0 and 2 or 1)
    g.mult = mult
    g.pts = g.pts + step / R.UNIT_M * mult
    local m = floor((dist - g.start) / R.UNIT_M)
    g.metres = m
    g.topM = floor(g.top / R.UNIT_M)
    local clean = floor((dist - g.cleanFrom) / R.UNIT_M)
    if clean > g.clean then g.clean = clean end
    g.score = floor(g.pts)
    if m >= g.mile + R.MILE then
        g.mile = g.mile + R.MILE
        fire("mile", g.mile)
    end
end

-- true once the fall is over and the run can be scored
function Sim.Done(g) return g.state == "dying" and g.deadT >= R.DEAD_T end
