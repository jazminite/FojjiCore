local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media
local GLOW = "Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft"

-- Runestack: falling rune stones in a 10 x 20 well.
--   Marathon  endless, faster every 10 lines, pick a start level up to the best you have reached
--   Sprint    clear 40 lines as fast as you can
--   Ultra     two minutes for the best score
-- The rules are shared; what sets the modes apart is on the left of the well: each has its own goal
-- panel (level and the climb to the next one, lines left and a race against your best time, or the
-- countdown and the score you're on pace for), its own colour, and its own shouts as the game goes.
-- The rules half of this file (everything above "the window") never touches a frame, so it can be
-- driven by hand through RS._state() and RS._step(dt). Nothing runs until the window is opened and
-- a game is under way; the loop stops when the game is paused, over, or waiting to start.
local RS = {}
Games.Runestack = RS

local floor, min, max, random = math.floor, math.min, math.max, math.random

local COLS, ROWS, HIDDEN, CELL = 10, 24, 4, 24   -- four unseen rows above the 20 you can see
local VIS = ROWS - HIDDEN
local DAS, ARR, SOFT = 0.170, 0.050, 0.030        -- hold-to-slide delay, slide repeat, soft drop seconds a row
local LOCK, MAX_RESETS = 0.5, 15
local CLEAR_TIME = 0.26
local LINE_POINTS = { 100, 300, 500, 800 }
local SPRINT_LINES, ULTRA_TIME = 40, 120
local TOP_START = 15
local I, O = 1, 2

local MODES = {
    marathon = { name = "Marathon", blurb = "Play as long as you can. It keeps getting faster.",
        accent = { 0.56, 0.72, 1.00 }, boxes = { "lines", "time", "combo" } },
    sprint = { name = "Sprint", blurb = "Clear 40 lines as fast as you can.", intro = "40 lines. Go!",
        accent = { 0.45, 0.90, 0.58 }, boxes = { "stones", "storms", "combo" } },
    ultra = { name = "Ultra", blurb = "Two minutes. Score as much as you can.", intro = "Two minutes. Go!",
        accent = { 1.00, 0.66, 0.30 }, boxes = { "level", "lines", "combo" } },
}
local MODE_ORDER = { "marathon", "sprint", "ultra" }

-- ---------------------------------------------------------------- stones, turns and wall kicks
-- Each stone is four cells in a square box (x right, y down); the box size is the first number.
-- The other three facings are made by turning the box a quarter turn to the right each time.
local BASE = {
    { 4, 0, 1, 1, 1, 2, 1, 3, 1 },   -- 1 long bar
    { 0, 1, 0, 2, 0, 1, 1, 2, 1 },   -- 2 square (never turns)
    { 3, 1, 0, 0, 1, 1, 1, 2, 1 },   -- 3 tee
    { 3, 1, 0, 2, 0, 0, 1, 1, 1 },   -- 4 right step
    { 3, 0, 0, 1, 0, 1, 1, 2, 1 },   -- 5 left step
    { 3, 0, 0, 0, 1, 1, 1, 2, 1 },   -- 6 left hook
    { 3, 2, 0, 0, 1, 1, 1, 2, 1 },   -- 7 right hook
}
local SHAPES = {}
for id, b in ipairs(BASE) do
    local n, cur, rots = b[1], { b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9] }, {}
    for r = 0, 3 do
        rots[r] = cur
        local nxt = {}
        for i = 1, 7, 2 do
            local x, y = cur[i], cur[i + 1]
            if n == 0 then nxt[i], nxt[i + 1] = x, y else nxt[i], nxt[i + 1] = n - 1 - y, x end
        end
        cur = nxt
    end
    SHAPES[id] = rots
end

-- Wall kicks: when a turn doesn't fit where the stone is, five nudges are tried in order.
-- Facings are 0 (as dealt), 1 (turned right), 2 (upside down), 3 (turned left); tables are keyed
-- by from * 4 + to and hold five x, y pairs with y pointing down.
local KICK3, KICK_I = {}, {}
do
    -- the three-wide stones: each facing has five anchor points; a kick is the gap between the
    -- anchors of the old facing and the new one (written here with y up, as on paper)
    local zero = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    local anchor = { [0] = zero, [1] = { 0, 0, 1, 0, 1, -1, 0, 2, 1, 2 }, [2] = zero, [3] = { 0, 0, -1, 0, -1, -1, 0, 2, -1, 2 } }
    for from = 0, 3 do
        for d = 1, 3, 2 do
            local to = (from + d) % 4
            local k, a, b = {}, anchor[from], anchor[to]
            for i = 1, 9, 2 do
                k[i] = a[i] - b[i]
                k[i + 1] = -(a[i + 1] - b[i + 1])
            end
            KICK3[from * 4 + to] = k
        end
    end
    -- the long bar has its own set (y up here too)
    local bar = {
        [0 * 4 + 1] = { 0, 0, -2, 0, 1, 0, -2, -1, 1, 2 },
        [1 * 4 + 0] = { 0, 0, 2, 0, -1, 0, 2, 1, -1, -2 },
        [1 * 4 + 2] = { 0, 0, -1, 0, 2, 0, -1, 2, 2, -1 },
        [2 * 4 + 1] = { 0, 0, 1, 0, -2, 0, 1, -2, -2, 1 },
        [2 * 4 + 3] = { 0, 0, 2, 0, -1, 0, 2, 1, -1, -2 },
        [3 * 4 + 2] = { 0, 0, -2, 0, 1, 0, -2, -1, 1, 2 },
        [3 * 4 + 0] = { 0, 0, 1, 0, -2, 0, 1, -2, -2, 1 },
        [0 * 4 + 3] = { 0, 0, -1, 0, 2, 0, -1, 2, 2, -1 },
    }
    for key, up in pairs(bar) do
        local k = {}
        for i = 1, 9, 2 do k[i], k[i + 1] = up[i], -up[i + 1] end
        KICK_I[key] = k
    end
end

-- seconds a row: 1.0 at level 1 down to 0.05 at level 15, an even squeeze each level
local GRAVITY = {}
for l = 1, 15 do GRAVITY[l] = 0.05 ^ ((l - 1) / 14) end
local function gravityAt(level) return GRAVITY[level > 15 and 15 or (level < 1 and 1 or level)] end
-- past level 15 the stones can't fall any faster, so they settle a little sooner instead
local function lockAt(level) return level <= 15 and LOCK or max(0.25, LOCK - (level - 15) * 0.03) end

-- ---------------------------------------------------------------- saved data and boards
local function store()
    FojjiCoreDB.runestack = FojjiCoreDB.runestack or {}
    local s = FojjiCoreDB.runestack
    s.best = s.best or {}
    return s
end
local function clock(sec, parts)
    sec = max(0, sec)
    if parts == 2 then
        local h = floor(sec * 100 + 0.5)
        return ("%d:%02d.%02d"):format(floor(h / 6000), floor(h / 100) % 60, h % 100)
    elseif parts == 1 then
        local t = floor(sec * 10)
        return ("%d:%02d.%d"):format(floor(t / 600), floor(t / 10) % 60, t % 10)
    end
    sec = floor(sec)
    return ("%d:%02d"):format(floor(sec / 60), sec % 60)
end
local boards = {
    marathon = Games.Scores.Make("RS", "runestack", { sub = "marathon", max = 99999999,
        format = function(v, x) return Games.Commas(v) .. (x and x ~= "" and ("  |cffaeb3bclevel " .. x .. "|r") or "") end,
        note = "Highest Marathon score." }),
    sprint = Games.Scores.Make("RS", "runestack", { sub = "sprint", max = 5999999,
        better = function(a, b) return a < b end,
        format = function(v) return clock(v / 100, 2) end,
        title = "YOUR BEST TIME", note = "Fastest 40 lines." }),
    ultra = Games.Scores.Make("RS", "runestack", { sub = "ultra", max = 99999999,
        note = "Highest score in two minutes." }),
}
RS.boards = boards

-- ---------------------------------------------------------------- the rules
local g            -- the game on the table
local V = {}       -- what the window wants to hear about (empty until the window is built)
local function fx(name, a, b, c)
    local h = V[name]
    if h then h(a, b, c) end
end

local function collides(id, rot, x, y, board)
    local s, b = SHAPES[id][rot], board or g.board
    for i = 1, 7, 2 do
        local c, r = x + s[i], y + s[i + 1]
        if c < 1 or c > COLS or r < 1 or r > ROWS then return true end
        if b[r][c] ~= 0 then return true end
    end
    return false
end
local function dropY()
    local p = g.piece
    local y = p.y
    while not collides(p.id, p.rot, p.x, y + 1) do y = y + 1 end
    return y
end
-- a new 7-bag goes on the end of the queue whenever fewer than seven stones are waiting
local function refill()
    local q = g.queue
    while #q < 7 do
        local n = #q
        for i = 1, 7 do q[n + i] = i end
        for i = 7, 2, -1 do
            local j = g.rand(1, i)
            q[n + i], q[n + j] = q[n + j], q[n + i]
        end
        -- be kind on the very first stone: never open with a step or the square
        if n == 0 and g.pieces == 0 and not g.hold then
            local first = q[1]
            if first == 2 or first == 4 or first == 5 then
                for i = 2, 7 do
                    local id = q[i]
                    if id ~= 2 and id ~= 4 and id ~= 5 then q[1], q[i] = id, first break end
                end
            end
        end
    end
end

local finish, spawn

-- a sideways move or a turn buys more time on the ground, up to a limit
local function touched()
    g.ghost = dropY()
    g.pdirty = true
    if g.lockT > 0 and g.resets < MAX_RESETS then
        g.lockT = 0
        g.resets = g.resets + 1
    end
end
local function deeper()
    local p = g.piece
    if p.y > g.lowest then
        g.lowest = p.y
        g.resets, g.lockT = 0, 0
    end
end
local function shift(dx)
    if g.state ~= "play" or not g.active then return false end
    local p = g.piece
    if collides(p.id, p.rot, p.x + dx, p.y) then return false end
    p.x = p.x + dx
    touched()
    return true
end
local function descend()
    local p = g.piece
    if collides(p.id, p.rot, p.x, p.y + 1) then return false end
    p.y = p.y + 1
    g.pdirty = true
    deeper()
    return true
end
local function queueTap(action)
    local q = g.taps
    if #q < 5 then q[#q + 1], g.pdirty = action, true end
end
local function turnPosition(p, dir, board)
    if p.id == O then return end
    local to = (p.rot + dir) % 4
    local k = (p.id == I and KICK_I or KICK3)[p.rot * 4 + to]
    for i = 1, 9, 2 do
        local x, y = p.x + k[i], p.y + k[i + 1]
        if not collides(p.id, to, x, y, board) then return to, x, y, (i+1)/2 end
    end
end
local function rotate(dir)
    if g.state == "clear" then queueTap(dir == 1 and "cw" or "ccw") return false end
    if g.state ~= "play" or not g.active then return false end
    local p = g.piece
    local to, x, y, kick = turnPosition(p, dir)
    if not to then return false end
    p.rot, p.x, p.y, g.kick = to, x, y, kick
    touched()
    deeper()
    fx("turn")
    return true
end

-- put a stone at the top; false if there is no room for it
local function place(id)
    local p = g.piece
    p.id, p.rot, p.x, p.y = id, 0, 4, HIDDEN
    g.fall, g.lockT, g.resets = 0, 0, 0
    g.pdirty, g.qdirty = true, true
    if collides(id, 0, p.x, p.y) then
        g.active = false
        return false
    end
    -- step into view straight away
    local s = SHAPES[id][0]
    for i = 2, 8, 2 do
        if p.y + s[i] <= HIDDEN then
            if not collides(id, 0, p.x, p.y + 1) then p.y = p.y + 1 end
            break
        end
    end
    g.lowest = p.y
    g.active = true
    g.ghost = dropY()
    return true
end
local function hold()
    if g.state == "clear" then g.bufHold, g.pdirty = not g.bufHold, true return false end
    if g.state ~= "play" or not g.active or g.holdUsed then return false end
    local cur, was = g.piece.id, g.hold
    g.hold = cur
    g.holdUsed = true
    local id = was
    if not id then
        id = table.remove(g.queue, 1)
        refill()
    end
    fx("hold")
    if not place(id) then finish("top") end
    return true
end
function spawn()
    local id = table.remove(g.queue, 1)
    refill()
    g.holdUsed = false
    if not place(id) then return finish("top") end
    -- anything pressed while the rows were clearing happens now
    if g.bufHold then
        g.bufHold = false
        hold()
    end
    local q = g.taps
    for i = 1, #q do
        local action = q[i]
        q[i] = nil
        if action == "left" then shift(-1)
        elseif action == "right" then shift(1)
        elseif action == "cw" then rotate(1)
        else rotate(-1) end
    end
end

-- take the finished rows out and let everything above them down
local function collapse()
    local b, n = g.board, g.clearN
    if n == 0 then return end
    fx("collapse")
    for i = 1, n do
        local row = table.remove(b, g.clearRows[i])   -- rows are listed top to bottom
        for c = 1, COLS do row[c] = 0 end
        table.insert(b, 1, row)
    end
    g.clearN = 0
    g.dirty = true
end

function finish(why)
    if g.state == "over" then return end
    g.state, g.why, g.active = "over", why, false
    g.pdirty = true
    g.soft, g.dir = false, 0
    local s, mode, new = store(), g.mode, false
    if g.practice then
        -- An identical queue is for practice only. Never submit it or unlock a starting level.
    elseif mode == "sprint" then
        if why == "win" then
            local h = floor(g.time * 100 + 0.5)
            new = not s.sprint or h < floor(s.sprint * 100 + 0.5)
            if new then s.sprint = h / 100 end
            boards.sprint:Submit(h)
        end
    elseif g.score > 0 then
        new = g.score > (s.best[mode] or 0)
        if new then s.best[mode] = g.score end
        if mode == "marathon" then boards.marathon:Submit(g.score, tostring(g.level)) else boards.ultra:Submit(g.score) end
    end
    g.newBest = new
    fx("over", why)
    if Games.Notify then Games.Notify("runestack") end
end

local function clearPoints(n)
    local bonus = n == 4 and g.b2b
    local base = LINE_POINTS[n] * (bonus and 1.5 or 1)
    return (base + 50 * max(0, g.combo + 1)) * g.level, bonus
end

local function lock(hard)
    local p = g.piece
    local s, b = SHAPES[p.id][p.rot], g.board
    local unseen = true
    for i = 1, 7, 2 do
        local r = p.y + s[i + 1]
        b[r][p.x + s[i]] = p.id
        if r > HIDDEN then unseen = false end
    end
    g.pieces = g.pieces + 1
    g.active = false
    g.dirty, g.pdirty = true, true
    local n = 0
    for r = p.y, min(ROWS, p.y + 3) do
        if r >= 1 then
            local row, full = b[r], true
            for c = 1, COLS do if row[c] == 0 then full = false break end end
            if full then
                n = n + 1
                g.clearRows[n] = r
            end
        end
    end
    g.clearN = n
    fx("lock", hard, n)
    if n == 0 then
        g.combo = -1
        if unseen then return finish("top") end
        return spawn()
    end
    local pts, again = clearPoints(n)
    if n == 4 then
        g.b2b = true
        g.fours = g.fours + 1
    else
        g.b2b = false
    end
    g.combo = g.combo + 1
    if g.combo > g.bestCombo then g.bestCombo = g.combo end
    g.score = g.score + pts
    g.lines = g.lines + n
    g.lastGain = pts
    g.state, g.clearT = "clear", 0
    fx("clear", n, again)
    if g.mode == "sprint" then
        if g.lines >= SPRINT_LINES then g.done = "win" end
    else
        local lv = g.startLevel + floor(g.lines / 10)
        if lv > g.level then
            g.level = lv
            g.gravity, g.lockDelay = gravityAt(lv), lockAt(lv)
            if g.mode == "marathon" and not g.practice then
                local st = store()
                if lv > (st.topLevel or 1) then st.topLevel = lv end
            end
            fx("level", lv)
        end
    end
end
local function hardDrop()
    if g.state ~= "play" or not g.active then return false end
    local p = g.piece
    local d = g.ghost - p.y
    g.dropFrom = p.y
    p.y = g.ghost
    g.score = g.score + 2 * d
    lock(true)
    return true
end

-- the mouse way to steer: walk the stone toward the column the cursor is over
local function steer()
    local p = g.piece
    local s = SHAPES[p.id][p.rot]
    local lo, hi = 9, 0
    for i = 1, 7, 2 do
        local x = s[i]
        if x < lo then lo = x end
        if x > hi then hi = x end
    end
    local centre, want, n = p.x + floor((lo + hi) / 2), g.mouseCol, 0
    while centre ~= want and n < COLS do
        local d = want > centre and 1 or -1
        if not shift(d) then break end
        centre, n = centre + d, n + 1
    end
end

local function simStep(dt)
    local st = g.state
    if st == "clear" then
        if not g.done then g.time = g.time + dt end
        if g.dir ~= 0 and g.dasT < DAS then g.dasT = min(DAS, g.dasT + dt) end   -- a held key stays wound up
        g.clearT = g.clearT + dt
        if g.clearT >= CLEAR_TIME then
            collapse()
            if g.done then finish(g.done) else g.state = "play" spawn() end
        end
    elseif st == "play" then
        g.time = g.time + dt
        if g.dir ~= 0 then
            g.dasT = g.dasT + dt
            while g.dasT >= DAS do
                if not shift(g.dir) then g.dasT = DAS break end
                g.dasT = g.dasT - ARR
            end
        end
        if g.mouseCol and g.active then steer() end
        local p = g.piece
        if collides(p.id, p.rot, p.x, p.y + 1) then
            g.fall = 0
            g.lockT = g.lockT + dt
            if g.lockT >= g.lockDelay then lock(false) end
        else
            local every = g.gravity
            local soft = g.soft and SOFT < every
            if soft then every = SOFT end
            g.fall = g.fall + dt
            while g.fall >= every do
                g.fall = g.fall - every
                if not descend() then g.fall = 0 break end
                if soft then g.score = g.score + 1 end
            end
        end
    else
        return
    end
    if g.mode == "ultra" and g.time >= ULTRA_TIME and g.state ~= "over" then
        g.time = ULTRA_TIME
        collapse()
        finish("time")
    end
end

local function newGame(mode, level, rand, retrySeed)
    mode = MODES[mode] and mode or "marathon"
    local s = FojjiCoreDB and store() or {}
    if mode ~= "marathon" then
        level = 1
    else
        level = max(1, min(tonumber(level) or s.startLevel or 1, min(TOP_START, s.topLevel or 1)))
    end
    -- Keep each deal independent from sound, particles and other modules using math.random.
    local seed = retrySeed or (not rand and random(1, 999999999))
    g = {
        seed = seed, practice = retrySeed ~= nil,
        mode = mode, state = "idle", board = {}, queue = {}, piece = { id = 1, rot = 0, x = 4, y = HIDDEN },
        active = false, hold = nil, holdUsed = false, rand = rand or Games.Rng(seed),
        score = 0, lines = 0, level = level, startLevel = level, combo = -1, bestCombo = 0, b2b = false, fours = 0, pieces = 0,
        time = 0, fall = 0, lockT = 0, resets = 0, lowest = 0, ghost = 0, gravity = gravityAt(level), lockDelay = lockAt(level),
        dir = 0, dasT = 0, soft = false, taps = {}, bufHold = false, mouseCol = nil,
        clearRows = {}, clearN = 0, clearT = 0, dirty = true, pdirty = true, qdirty = true,
    }
    for r = 1, ROWS do
        local row = {}
        for c = 1, COLS do row[c] = 0 end
        g.board[r] = row
    end
    refill()
    fx("new")
    return g
end
local function begin()
    if not g or g.state ~= "idle" then newGame(g and g.mode or "marathon") end
    g.state = "play"
    spawn()
    fx("begin")
    return g
end

-- ---------------------------------------------------------------- keys
local ACTION = {
    LEFT = "left", A = "left", RIGHT = "right", D = "right", DOWN = "soft", S = "soft",
    UP = "cw", W = "cw", X = "cw", Z = "ccw", SPACE = "drop", C = "hold", LSHIFT = "hold", RSHIFT = "hold",
}
local win, keys
local function held(a, b) return keys ~= nil and (keys:Held(a) or keys:Held(b)) end
local function go(dir)
    g.dir, g.dasT = dir, 0
    g.mouseCol = nil
    if g.state == "clear" then queueTap(dir == 1 and "right" or "left") else shift(dir) end
end
local function press(action)
    if not g then return end
    local st = g.state
    if action == "drop" and (st == "idle" or st == "over") then
        fx("start")
        return
    end
    if st ~= "play" and st ~= "clear" then return end
    if action == "left" then go(-1)
    elseif action == "right" then go(1)
    elseif action == "soft" then g.soft = true
    elseif action == "cw" then rotate(1)
    elseif action == "ccw" then rotate(-1)
    elseif action == "drop" then hardDrop()
    elseif action == "hold" then hold()
    end
end
local function release(action)
    if not g then return end
    if action == "left" or action == "right" then
        local l, r = held("LEFT", "A"), held("RIGHT", "D")
        local dir = (l and not r) and -1 or (r and not l) and 1 or (l and r) and g.dir or 0
        if dir ~= g.dir then g.dir, g.dasT = dir, 0 end
    elseif action == "soft" then
        g.soft = held("DOWN", "S")
    end
end

-- ---------------------------------------------------------------- the window
local SOFT_TEXT = { 0.72, 0.75, 0.80 }
local STONE = {   -- each stone's colour, for ghosts, trails and sparks
    { 0.34, 0.80, 0.91 }, { 0.94, 0.77, 0.28 }, { 0.69, 0.41, 0.91 }, { 0.41, 0.80, 0.41 },
    { 0.91, 0.33, 0.33 }, { 0.33, 0.49, 0.93 }, { 0.94, 0.56, 0.24 },
}
local PV = 18   -- preview cell size
local snd = Games.Sound("runestack")
local field, world, loop, card, play, page
local rowF, cellTex, shown = {}, {}, {}
local pieceTex, ghostTex, pieceId = {}, {}, {}
local bars, lockFx, trailFx, dust = {}, nil, nil, {}
local view = { drop = {}, box = {}, bounceT = nil, shakeT = 0, shakeDur = 1, shakeAmp = 0, thudT = 0, overT = nil, overRow = 0, wipe = -1, moved = false, grey = false }

local function setCell(tex, id)
    local u = (id - 1) * 0.125
    tex:SetTexCoord(u + 0.002, u + 0.123, 0.016, 0.984)
end
local function drawBoard()
    local b = g.board
    for v = 1, VIS do
        local row, sh, tx = b[v + HIDDEN], shown[v], cellTex[v]
        for c = 1, COLS do
            local id = row[c]
            if sh[c] ~= id then
                sh[c] = id
                if id == 0 then tx[c]:Hide() else setCell(tx[c], id) tx[c]:Show() end
            end
        end
    end
end
-- Only the rows touched by the landing footprint can clear. Recompute
-- after a rotation, a slide or a new piece, never on the frame clock.
local function previewRows()
    local hint = win.lineHint
    local p = g.piece
    local y = g.active and g.ghost or nil
    if y and hint.rot == p.rot and hint.id == p.id and hint.pieces == g.pieces
        and hint.x == p.x and hint.y == y then return end
    hint.y = y
    if y then hint.rot, hint.id, hint.x, hint.pieces = p.rot, p.id, p.x, g.pieces end
    local s = y and SHAPES[p.id][p.rot]
    local n = 0
    for dy=0,3 do
        local row = y and y + dy
        local v = hint[dy+1]
        local added = 0
        if row and row > HIDDEN and row <= ROWS then
            for i=2,8,2 do if s[i] == dy then added = added+1 end end
        end
        local ready = false
        if added > 0 then
            local b = g.board[row]
            for i=1,COLS do if b[i] == 0 then added = added-1 end end
            ready = added == 0
        end
        v:SetShown(ready)
        if ready then
            n = n + 1
            v:SetPoint("TOPLEFT", world, "TOPLEFT", 0, -(row-HIDDEN)*CELL+3)
        end
    end
    if n > 0 then
        local gold = n == 4 or g.combo >= 0
        local col = gold and Games.Gold or STONE[1]
        for i = 1, 4 do
            if gold then hint[i]:SetColorTexture(1, .78, .24, .98)
            else hint[i]:SetColorTexture(.56, 1, .82, .85) end
        end
        win.score.label:SetText(Addon.Tr("SCORE") .. "  +" .. Games.Commas(clearPoints(n)))
        win.score.label:SetTextColor(col[1], col[2], col[3])
    elseif hint.n and hint.n > 0 then
        win.score.label:SetText("SCORE")
        win.score.label:SetTextColor(SOFT_TEXT[1], SOFT_TEXT[2], SOFT_TEXT[3])
    end
    hint.n = n
end
local function queuedPiece()
    local p, b, empty = win.prep, win.prep.rows, win.prep.empty
    local pos, clear = ROWS, g.clearN
    for i = ROWS, 1, -1 do
        if clear > 0 and g.clearRows[clear] == i then
            clear = clear - 1
        else
            b[pos], pos = g.board[i], pos - 1
        end
    end
    for i = 1, pos do b[i] = empty end
    local id = g.bufHold and (g.hold or g.queue[2]) or g.queue[1]
    if collides(g.queue[1],0,4,HIDDEN,b) or collides(id,0,4,HIDDEN,b) then return end
    p.id,p.x,p.y,p.rot = id,4,HIDDEN,0
    local s = SHAPES[id][0]
    for i = 2,8,2 do
        if s[i] <= 0 then
            if not collides(id,0,p.x,p.y+1,b) then p.y = p.y+1 end
            break
        end
    end
    for i = 1,#g.taps do
        local a = g.taps[i]
        if a == "left" or a == "right" then
            local x = p.x + (a == "left" and -1 or 1)
            if not collides(id,p.rot,x,p.y,b) then p.x = x end
        else
            local rot,x,y = turnPosition(p, a == "cw" and 1 or -1,b)
            if rot then p.rot,p.x,p.y = rot,x,y end
        end
    end
    local ghost = p.y
    while not collides(id,p.rot,p.x,ghost+1,b) do ghost = ghost+1 end
    p.ghost = ghost
    return p
end
local function drawPiece()
    view.updateMeter = true
    previewRows()
    local p = g.active and g.piece or g.state == "clear" and not g.done and queuedPiece()
    if not p then
        for i = 1, 4 do pieceTex[i]:Hide() ghostTex[i]:Hide() end
        for i = 1, 4 do win.lanes[i]:Hide() end
        return
    end
    local s, id = SHAPES[p.id][p.rot], p.id
    local landing = g.active and g.ghost or p.ghost
    local far = landing ~= p.y
    for i = 1, 4 do
        local cx, cy = s[i * 2 - 1], s[i * 2]
        local x, v = (p.x + cx - 1) * CELL, p.y + cy - HIDDEN
        local t, gh = pieceTex[i], ghostTex[i]
        local lane = win.lanes[i]
        local top, bottom = max(v,1), landing + cy - HIDDEN - 1
        for j = 1, 4 do
            if s[j*2-1] == cx then
                if s[j*2] > cy then bottom = 0 break end
                bottom = min(bottom, landing + s[j*2] - HIDDEN - 1)
            end
        end
        if far and bottom > top then
            lane:SetPoint("TOPLEFT", world, "TOPLEFT", x + 1, -top * CELL)
            lane:SetHeight((bottom - top) * CELL)
            lane:Show()
        else
            lane:Hide()
        end
        if pieceId[i] ~= id then
            pieceId[i] = id
            setCell(t, id)
            local col = STONE[id]
            gh:SetVertexColor(col[1] * 0.7 + 0.3, col[2] * 0.7 + 0.3, col[3] * 0.7 + 0.3, 0.9)
            lane:SetVertexColor(col[1], col[2], col[3], .105)
        end
        if v < 1 then
            t:Hide()
        else
            t:SetPoint("TOPLEFT", world, "TOPLEFT", x, -(v - 1) * CELL)
            t:Show()
        end
        t:SetAlpha(g.active and 1 or .59)
        local gv = landing + cy - HIDDEN
        if far and gv >= 1 then
            gh:SetPoint("TOPLEFT", world, "TOPLEFT", x, -(gv - 1) * CELL)
            gh:Show()
        else
            gh:Hide()
        end
    end
end
-- a little picture of one stone, centred in its slot
local function preview(slot, id, dim)
    if slot.id == id and slot.dim == dim then return end
    slot.id, slot.dim = id, dim
    slot.halo:SetShown(id ~= nil and not dim)
    if id and not dim then
        local col = STONE[id]
        slot.halo:SetVertexColor(col[1],col[2],col[3],slot == win.next[1] and .42 or .20)
    end
    if not id then
        for i = 1, 4 do slot.tex[i]:Hide() end
        return
    end
    local s = SHAPES[id][0]
    local x0, x1, y0, y1 = 9, 0, 9, 0
    for i = 1, 7, 2 do
        x0, x1, y0, y1 = min(x0, s[i]), max(x1, s[i]), min(y0, s[i + 1]), max(y1, s[i + 1])
    end
    local ox = (slot.w - (x1 - x0 + 1) * PV) / 2 - x0 * PV
    local oy = (slot.h - (y1 - y0 + 1) * PV) / 2 - y0 * PV
    for i = 1, 4 do
        local t = slot.tex[i]
        setCell(t, id)
        t:SetPoint("TOPLEFT", slot, "TOPLEFT", ox + s[i * 2 - 1] * PV, -(oy + s[i * 2] * PV))
        if t.SetDesaturated then t:SetDesaturated(dim and true or false) end
        t:SetVertexColor(dim and 0.6 or 1, dim and 0.6 or 1, dim and 0.6 or 1)
        t:Show()
    end
end
local function drawQueue()
    for i = 1, 3 do preview(win.next[i], g.queue[i], false) end
    preview(win.holdSlot, g.hold, g.holdUsed)
    win.holdLabel:SetText(g.holdUsed and "HOLD LOCKED" or "HOLD")
end
local function bestText(mode)
    local s = store()
    if mode == "sprint" then return s.sprint and clock(s.sprint, 2) or "-" end
    return s.best[mode] and Games.Commas(s.best[mode]) or "-"
end
local function banner(text, col)
    local b = win.banner
    b.text:SetText(text)
    col = col or C.white
    b.text:SetTextColor(col[1], col[2], col[3])
    if b.anim:IsPlaying() then b.anim:Stop() end
    b.anim:Play()
    if Games.Motion() then Games.Pop(b.text, 1.3, 0.25) end
end

-- the three small boxes under the goal panel show different things in each mode
local BOX_LABEL = { lines = "LINES", time = "TIME", combo = "COMBO", stones = "STONES", storms = "RUNESTORMS", level = "LEVEL" }
local function boxValue(key)
    if key == "lines" then return g.lines
    elseif key == "time" then return floor(g.time)
    elseif key == "combo" then return g.combo > 0 and g.combo or 0
    elseif key == "stones" then return g.pieces
    elseif key == "storms" then return g.fours
    end
    return g.level
end
local function boxText(key, v)
    if key == "time" then return clock(v) end
    if key == "combo" then return v > 0 and ("x" .. v) or "-" end
    return tostring(v)
end
local GREEN = { 0.55, 0.92, 0.62 }
local function setBar(p)
    local goal = win.goal
    p = p < 0 and 0 or (p > 1 and 1 or p)
    goal.fill:SetShown(p > 0)
    if p > 0 then goal.fill:SetWidth(max(1, goal.barW * p)) end
end
local function setNote(text, col)
    if g.practice then text, col = "Practice", Games.Gold end
    local goal = win.goal
    if view.note ~= text then
        view.note = text
        goal.note:SetText(text)
        col = col or SOFT_TEXT
        goal.note:SetTextColor(col[1], col[2], col[3])
    end
end
-- The goal panel: the one thing this mode is about, in big letters. Text is only set when it changes.
local function drawGoal()
    local goal, mode = win.goal, g.mode
    local live = g.state == "play" or g.state == "clear"
    if mode == "marathon" then
        if view.big ~= g.level then
            local first = view.big == nil
            view.big = g.level
            goal.big:SetText(tostring(g.level))
            if not first then Games.Pop(goal.big, 1.4, 0.3) end
            local top = view.topStart or 1
            if g.level > top and g.level > g.startLevel then
                setNote("New top level!", Games.Gold)
            else
                setNote("Your top level: " .. top)
            end
        end
        local into = g.lines % 10
        if view.bar ~= into then
            view.bar = into
            setBar(into / 10)
            goal.sub:SetText(into == 9 and "1 line" or Addon.Tr("%d lines"):format(10 - into))
        end
    elseif mode == "sprint" then
        local left = max(0, SPRINT_LINES - g.lines)
        if view.big ~= left then
            local first = view.big == nil
            view.big = left
            goal.big:SetText(tostring(left))
            setBar(1 - left / SPRINT_LINES)
            if not first then Games.Pop(goal.big, 1.25, 0.2) end
            -- the race against your best time, judged each time a row goes
            local best = store().sprint
            if not best then
                setNote("Set a time!")
            elseif g.lines == 0 then
                setNote("Race your best.")
            else
                local d = floor((g.time - best * min(g.lines, SPRINT_LINES) / SPRINT_LINES) * 10 + 0.5) / 10
                if d <= 0 then setNote(Addon.Tr("Pace  %+.1fs"):format(d), GREEN) else setNote(Addon.Tr("Pace  %+.1fs"):format(d), Games.SoftRed) end
            end
        end
        local t = floor(g.time * 10)
        if view.time ~= t then
            view.time = t
            goal.sub:SetText(clock(g.time, 1))
        end
    else
        local t = math.ceil(ULTRA_TIME - g.time)
        if view.big ~= t then
            view.big = t
            goal.big:SetText(clock(t))
            setBar(t / ULTRA_TIME)
            local low = t <= 10 and g.state ~= "idle"
            if low ~= view.low then
                view.low = low
                local col = low and Games.SoftRed or MODES.ultra.accent
                goal.big:SetTextColor(col[1], col[2], col[3])
                goal.fill:SetVertexColor(col[1], col[2], col[3])
            end
            if live then
                if t == 60 then banner("One minute left!", MODES.ultra.accent)
                elseif t == 30 then banner("30 seconds left!", MODES.ultra.accent)
                elseif t == 10 then banner("10 seconds!", Games.SoftRed) end
                if t <= 10 and t > 0 then snd.Play("sb-hit1") end
            end
            -- the score this pace would finish on
            local best = store().best.ultra
            if g.time >= 10 and g.score > 0 then
                local pace = g.time >= ULTRA_TIME and g.score or floor(g.score * ULTRA_TIME / g.time / 100 + 0.5) * 100
                goal.sub:SetText(Games.Commas(pace))
                if not best then setNote("")
                elseif pace > best then setNote("Ahead of your best", Games.Gold)
                else setNote("Behind your best") end
            else
                goal.sub:SetText("-")
                setNote(best and "Beat your best." or "Set a score!")
            end
        end
    end
end
local function drawHud()
    local w = win
    if view.score ~= g.score then
        view.score = g.score
        w.score:Set(Games.Commas(g.score))
    end
    -- passing your old best is worth a shout, once, when the banner is free
    if view.bestAt and g.score > view.bestAt and not w.banner.anim:IsPlaying() then
        view.bestAt = nil
        banner("New best!", Games.Gold)
        snd.Play("sf-power")
    end
    local keysOf = MODES[g.mode].boxes
    for i = 1, 3 do
        local key = keysOf[i]
        local v = boxValue(key)
        if view.box[i] ~= v then
            local first = view.box[i] == nil
            view.box[i] = v
            w.box[i]:Set(boxText(key, v))
            if not first and v > 0 and key ~= "time" and key ~= "lines" and key ~= "stones" then Games.Pop(w.box[i].value) end
        end
    end
    drawGoal()
end
local GOAL_TEXT = {
    marathon = { "LEVEL", "NEXT LEVEL IN" },
    sprint = { "LINES LEFT", "TIME" },
    ultra = { "TIME LEFT", "ON PACE FOR" },
}
-- dress the window for the mode on the table: labels, and the mode's own colour on the well and the goal
local function setLabels()
    local mode = g.mode
    local m, goal = MODES[mode], win.goal
    local acc = m.accent
    goal.label:SetText(GOAL_TEXT[mode][1])
    goal.subLabel:SetText(GOAL_TEXT[mode][2])
    goal.big:SetTextColor(acc[1], acc[2], acc[3])
    goal.fill:SetVertexColor(acc[1], acc[2], acc[3])
    goal.strip:SetVertexColor(acc[1], acc[2], acc[3])
    goal.seal:SetVertexColor(acc[1],acc[2],acc[3],.39)
    win.score.value:SetTextColor(acc[1],acc[2],acc[3])
    Kit.EdgeColor(goal, acc, 0.9)
    Kit.EdgeColor(win.wellEdge, acc, 0.8)
    for i = 1, 3 do win.box[i].label:SetText(BOX_LABEL[m.boxes[i]]) end
    win.best.label:SetText(mode == "sprint" and "BEST TIME" or "BEST")
    win.best:Set(bestText(mode))
    win.foot:SetText(g.practice and "Practice  -  Same stones. Scores are not saved." or m.blurb)
    win.levelPick:SetShown(mode == "marathon")
    if mode == "marathon" then win.levelPick:SetLabel("Start level " .. g.startLevel) end
    local s = store()
    view.low = false
    view.topStart = s.topLevel or 1
    view.bestAt = not g.practice and mode ~= "sprint" and s.best[mode] or nil
end
local function hidePreviews(hide)
    local a = hide and 0 or 1
    win.nextBox.inner:SetAlpha(a)
    win.holdSlot:SetAlpha(a)
end
local function ungrey()
    if not view.grey then return end
    view.grey = false
    for v = 1, VIS do
        for c = 1, COLS do
            local t = cellTex[v][c]
            if t.SetDesaturated then t:SetDesaturated(false) end
            t:SetVertexColor(1, 1, 1)
        end
    end
end
local function greyRow(v)
    view.grey = true
    for c = 1, COLS do
        local t = cellTex[v][c]
        if t.SetDesaturated then t:SetDesaturated(true) end
        t:SetVertexColor(0.55, 0.57, 0.64)
    end
end
local function settleRows()
    for v = 1, VIS do
        if view.drop[v] ~= 0 then
            view.drop[v] = 0
            rowF[v]:SetPoint("TOPLEFT", world, "TOPLEFT", 0, -(v - 1) * CELL)
        end
    end
    view.bounceT = nil
end
local showStart, showResult, startNow

local function render(dt)
    if g.dirty then g.dirty = false drawBoard() end
    if g.pdirty then g.pdirty = false drawPiece() end
    -- A stationary amber line shows the remaining time to slide a grounded piece.
    local grounded = g.active and g.lockT > 0 and g.piece.y == g.ghost
    local left = grounded and max(1, floor(CELL * (1 - g.lockT / g.lockDelay))) or 0
    if left ~= view.lockWidth or (left > 0 and view.updateMeter) then
        view.updateMeter = nil
        view.lockWidth = left
        for i = 1, 4 do
            local meter = win.lockMeter[i]
            meter:SetShown(left > 0 and pieceTex[i]:IsShown())
            if left > 0 then meter:SetWidth(left) end
        end
    end
    if g.qdirty then g.qdirty = false drawQueue() end
    drawHud()
    -- The row stays lit without a wipe in reduced motion mode.
    if g.state == "clear" and view.sweep then
        local p = min(1, g.clearT / CLEAR_TIME)
        local k = floor(p * 6)
        for i = 1, g.clearN do
            local v = g.clearRows[i] - HIDDEN
            local bar = bars[i]
            bar:SetWidth(max(1, COLS * CELL * (1 - p * p)))
            bar:SetAlpha(0.88 - 0.61 * p)
            if k ~= view.wipe and v >= 1 then
                local sh, tx = shown[v], cellTex[v]
                for c = 1, COLS do
                    if min(c - 1, COLS - c) < k and sh[c] ~= -1 then
                        sh[c] = -1
                        tx[c]:Hide()
                    end
                end
            end
        end
        view.wipe = k
    end
    -- rows landing after a clear: a quick fall and a tiny hop
    if view.bounceT then
        local t = view.bounceT + dt
        view.bounceT = t
        local p = t / 0.15
        if p >= 1 then
            settleRows()
        else
            local fall = p < 0.7 and (1 - p / 0.7) * (1 - p / 0.7) or 0
            local hop = p >= 0.7 and 2.5 * math.sin((p - 0.7) / 0.3 * math.pi) or 0
            for v = 1, VIS do
                local d = view.drop[v]
                if d ~= 0 then rowF[v]:SetPoint("TOPLEFT", world, "TOPLEFT", 0, -(v - 1) * CELL + d * fall + hop) end
            end
        end
    end
    -- shake (a four-line clear) and thud (a hard drop)
    if view.moved or view.shakeT > 0 or view.thudT > 0 then
        local sx, sy = 0, 0
        if view.shakeT > 0 then
            view.shakeT = view.shakeT - dt
            if view.shakeT > 0 then
                local a = view.shakeAmp * view.shakeT / view.shakeDur
                sx, sy = (random() * 2 - 1) * a, (random() * 2 - 1) * a
            end
        end
        if view.thudT > 0 then
            view.thudT = view.thudT - dt
            if view.thudT > 0 then sy = sy - 3 * view.thudT / 0.09 end
        end
        view.moved = sx ~= 0 or sy ~= 0
        world:SetPoint("TOPLEFT", field, "TOPLEFT", sx, sy)
    end
    -- the end: the pile turns to grey stone from the bottom up, then the card
    if view.overT then
        local t = Games.Motion() and view.overT + dt or 1
        view.overT = t
        if g.why == "top" then
            local upto = min(VIS, floor(t / 0.55 * VIS))
            while view.overRow < upto do
                view.overRow = view.overRow + 1
                greyRow(VIS + 1 - view.overRow)
            end
        end
        if t >= (g.why == "top" and 0.85 or 0.4) then
            view.overT = nil
            showResult()
        end
    end
end
local function busy()
    return view.bounceT ~= nil or view.shakeT > 0 or view.thudT > 0 or view.moved or view.overT ~= nil
end
-- the column the cursor is over, or nil when it is off the well
local function cursorCol()
    if not (GetCursorPosition and field:IsMouseOver()) then return nil end
    local x = GetCursorPosition()
    local left, scale = field:GetLeft(), field:GetEffectiveScale()
    if not (x and left and scale and scale > 0) then return nil end
    view.cursorX = x
    return max(1, min(COLS, floor((x / scale - left) / CELL) + 1))
end
-- the stone only follows the cursor once the cursor has actually moved, so a mouse resting on the
-- well never fights the keyboard
local function sampleMouse()
    if not (GetCursorPosition and field:IsMouseOver()) then view.cursorX = nil; return end
    local x = GetCursorPosition()
    if x == view.cursorX then return end
    local had = view.cursorX
    view.cursorX = x
    if not had then return end   -- the first reading isn't a move
    local col = cursorCol()
    if col then g.mouseCol = col end
end
local function step(dt)
    if not g then loop:Stop() return end
    if g.state == "play" then sampleMouse() end
    simStep(dt)
    render(dt)
    if g.state ~= "play" and g.state ~= "clear" and not busy() then loop:Stop() end
end

-- a hard drop's streak: solid at the stone, fading out above it, in the stone's colour
local trailTint = {}
local function tintTrail(t, id)
    local col = STONE[id]
    if t.SetGradient and CreateColor then
        local pair = trailTint[id]
        if not pair then
            pair = { CreateColor(col[1], col[2], col[3], 0.9), CreateColor(col[1], col[2], col[3], 0) }
            trailTint[id] = pair
        end
        if pcall(t.SetGradient, t, "VERTICAL", pair[1], pair[2]) then return end
    end
    t:SetVertexColor(col[1], col[2], col[3], 0.5)
end

-- what the rules tell the window
local function hookView()
    V.new = function()
        win.crown:Hide()
        win.lineHint.y = nil
        ungrey()
        settleRows()
        view.shakeT, view.thudT, view.overT, view.overRow, view.wipe = 0, 0, nil, 0, -1
        view.score, view.big, view.bar, view.time, view.note = nil, nil, nil, nil, nil
        view.box[1], view.box[2], view.box[3] = nil, nil, nil
        view.moved = true
        for i = 1, 4 do bars[i]:Hide() end
        if card then card:Close() end
        setLabels()
        g.dirty, g.pdirty, g.qdirty = true, true, true
        render(0)
    end
    V.begin = function()
        win.crown:Hide()
        view.cursorX = nil
        hidePreviews(false)
        snd.Play("sf-launch")
        -- each mode opens with its own call
        local m = MODES[g.mode]
        banner(g.practice and "Practice" or m.intro or ("Level " .. g.level), m.accent)
        loop:Start()
    end
    V.start = function()
        -- Space starts a game, but not in the moment after one ends (you were probably still dropping stones)
        if g.state == "over" and (view.overT or (GetTime and view.cardAt and GetTime() - view.cardAt < 0.6)) then return end
        startNow()
    end
    V.turn = function()
        snd.Play("arc-click")
        if g.kick > 1 then Games.Glint(pieceTex[2], "sky", 45) end
    end
    V.hold = function()
        snd.Play("arc-glide")
        if win then Games.Glint(win.holdSlot, "sky", 44) end
    end
    V.lock = function(hard, n)
        if not Games.Motion() then
            if n == 0 then snd.Play("arc-stone") end
            return
        end
        local p = g.piece
        local s, col = SHAPES[p.id][p.rot], STONE[p.id]
        for i = 1, 4 do
            local t = lockFx.tex[i]
            local v = p.y + s[i * 2] - HIDDEN
            t:SetPoint("TOPLEFT", world, "TOPLEFT", (p.x + s[i * 2 - 1] - 1) * CELL, -(v - 1) * CELL)
            t:SetShown(v >= 1)
        end
        if lockFx.anim:IsPlaying() then lockFx.anim:Stop() end
        lockFx.anim:Play()
        if hard then
            local dist = p.y - (g.dropFrom or p.y)
            view.thudT = 0.09
            -- a streak down each column the stone fell through, and a puff of dust where it landed
            local n4 = 0
            for i = 1, 4 do trailFx.tex[i]:Hide() end
            for cx = 0, 3 do
                local top, bottom
                for i = 1, 7, 2 do
                    if s[i] == cx then
                        if not top or s[i + 1] < top then top = s[i + 1] end
                        if not bottom or s[i + 1] > bottom then bottom = s[i + 1] end
                    end
                end
                if top then
                    n4 = n4 + 1
                    local x = (p.x + cx - 1) * CELL
                    if dist >= 2 then
                        local t = trailFx.tex[n4]
                        local y1 = (p.y + top - HIDDEN - 1) * CELL
                        local h = min(dist, 12) * CELL
                        tintTrail(t, p.id)
                        t:SetSize(CELL, h)
                        t:SetPoint("TOPLEFT", world, "TOPLEFT", x, -(y1 - h))
                        t:Show()
                    end
                    local d = dust[n4]
                    d:SetPoint("CENTER", world, "TOPLEFT", x + CELL / 2, -(p.y + bottom - HIDDEN) * CELL + 2)
                    if d.anim:IsPlaying() then d.anim:Stop() end
                    d.anim:Play()
                end
            end
            if dist >= 2 then
                if trailFx.anim:IsPlaying() then trailFx.anim:Stop() end
                trailFx.anim:Play()
            end
        end
        if n == 0 then snd.Play("arc-stone") end
    end
    V.clear = function(n, again)
        view.wipe, view.sweep = -1, Games.Motion()
        for i = 1, 4 do
            local bar = bars[i]
            if i <= n then
                local v = g.clearRows[i] - HIDDEN
                bar:SetPoint("CENTER", world, "TOPLEFT", COLS * CELL / 2, -(v - 0.5) * CELL)
                bar:SetWidth(COLS * CELL)
                if n == 4 then bar:SetVertexColor(1, .78, .37) else bar:SetVertexColor(.66, .95, 1) end
                bar:SetAlpha(view.sweep and .88 or .38)
                bar:SetShown(v >= 1)
            else
                bar:Hide()
            end
        end
        if g.combo > 0 and Games.Motion() then
            for i = 1,n do
                local v = g.clearRows[i]-HIDDEN
                if v >= 1 then Games.Glint(bars[i], "gold", 65, true) end
            end
        end
        if n < 4 then snd.Play(g.combo > 0 and "sf-note" .. min(20, g.combo + 2) or "arc-resolve") end
        Games.Glint(win.score.value, n == 4 and "gold" or "sky", 48, n >= 3)
        if Games.Motion() then Games.Pop(win.score.value, 1.18, 0.2) end
        if n == 4 then
            if Games.Motion() then
                view.shakeT, view.shakeDur, view.shakeAmp = .23, .23, 3
                if win.flash.anim:IsPlaying() then win.flash.anim:Stop() end
                win.flash.anim:Play()
            end
            banner(again and "Back-to-back Runestorm!" or "Runestorm!", Games.Gold)
            snd.Play("sf-power")
        elseif g.mode == "sprint" then
            -- the home straight
            local was = g.lines - n
            if was < 20 and g.lines >= 20 then banner("Halfway!", MODES.sprint.accent)
            elseif was < 30 and g.lines >= 30 and g.lines < SPRINT_LINES then banner("10 to go!", MODES.sprint.accent)
            elseif was < 35 and g.lines >= 35 and g.lines < SPRINT_LINES then banner("5 to go!", MODES.sprint.accent) end
        elseif g.mode == "ultra" and g.combo >= 2 then
            banner("Combo x" .. g.combo .. "!", MODES.ultra.accent)
        end
    end
    V.collapse = function()
        for i = 1, 4 do bars[i]:Hide() end
        if not Games.Motion() then return end
        -- how far each row is about to come down
        local old, n = ROWS, g.clearN
        for r = ROWS, 1, -1 do
            local again = true
            while again do
                again = false
                for i = 1, n do if g.clearRows[i] == old then old, again = old - 1, true end end
            end
            local v = r - HIDDEN
            if v >= 1 then view.drop[v] = old >= 1 and (r - old) * CELL or 0 end
            old = old - 1
        end
        view.bounceT = 0
    end
    V.level = function(lv)
        if g.clearN < 4 then banner("Level " .. lv .. "!", MODES[g.mode].accent) end   -- a Runestorm keeps the banner to itself
        snd.Play("sf-fever")
    end
    V.over = function(why)
        view.overT, view.overRow = 0, 0
        for i = 1, 4 do bars[i]:Hide() end
        snd.Play(why == "top" and "sb-lose" or "sf-win")
        if loop and win:IsVisible() and not win.paused then loop:Start() end
    end
end

function showStart()
    if not (card and g) then return end
    local m = MODES[g.mode]
    local best = bestText(g.mode)
    card:Open({
        title = m.name,
        lines = { m.blurb, best ~= "-" and ("Your best: " .. best) or "Clear four rows for a Runestorm.", "Press Space or click Play." },
        buttons = { { "Play", function() startNow() end } },
    })
    win.crown:Show()
    win.crown.light:SetVertexColor(unpack(m.accent))
end
function showResult()
    if not (card and g) or g.state ~= "over" then return end
    local mode, why = g.mode, g.why
    view.cardAt = GetTime and GetTime() or nil
    local again = { "Play again", function() newGame(mode) startNow() end }
    local board = { "Guild", function() win.tabs:Select("board") end }
    local choices = { board, again }
    if g.seed then
        local level, seed = g.startLevel, g.seed
        local retry = { "Retry deal", function() newGame(mode, level, nil, seed) startNow() end }
        choices = { board, retry, again }
    end
    local note = g.practice and "Practice. Scores are not saved." or (g.seed and "Retry deal repeats these stones for practice." or nil)
    win.best:Set(bestText(mode))
    if mode == "sprint" then
        if why == "win" then
            card:Open({ title = "40 lines cleared!", tone = "win", big = clock(g.time, 2), best = g.newBest and "New best!" or nil,
                lines = { Addon.Tr("%d stones placed"):format(g.pieces), g.fours > 0 and ("Runestorms: " .. g.fours) or nil, note }, buttons = choices })
        else
            card:Open({ title = "The well filled up", tone = "lose",
                lines = { Addon.Tr("You cleared %d of %d lines."):format(g.lines, SPRINT_LINES), "Finish all 40 to set a time.", note }, buttons = choices })
        end
    else
        card:Open({ title = why == "time" and "Time's up!" or "The well filled up", tone = (why == "time" or g.newBest) and "win" or "lose",
            big = Games.Commas(g.score), best = g.newBest and "New best!" or nil,
            lines = { Addon.Tr("Level %d, %d lines"):format(g.level, g.lines), g.fours > 0 and ("Runestorms: " .. g.fours) or ("Best combo: " .. g.bestCombo), note },
            buttons = choices })
    end
end
function startNow()
    if not win or (g and (g.state == "play" or g.state == "clear")) then return end
    if win.paused then return end
    if card then card:Close() end
    begin()
end

local function levelMenu(anchor)
    local s = store()
    local top = max(1, min(TOP_START, s.topLevel or 1))
    local items = { { title = true, text = "Start Marathon at" } }
    for i = 1, top do
        items[#items + 1] = { text = "Level " .. i, checked = (s.startLevel or 1) == i, onClick = function()
            s.startLevel = i
            if g and g.mode == "marathon" then
                if g.state == "idle" then
                    newGame("marathon")
                    showStart()
                else
                    win.levelPick:SetLabel("Start level " .. i)
                end
            end
        end }
    end
    if top < TOP_START then items[#items + 1] = { text = "Reach a level to unlock it", disabled = true } end
    Kit.Menu(anchor, items, 210)
end

local function statBox(parent, label, x, y, w, size, h)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(w, h or 52)
    p:SetPoint("TOPLEFT", x, y)
    Games.Panel(p, "dark")
    p.label = Kit.Text(p, 11, SOFT_TEXT, "CENTER")
    p.label:SetPoint("TOP", 0, -7)
    p.label:SetText(label)
    p.value = Kit.Text(p, size or 20, C.white, "CENTER")
    p.value:SetPoint("BOTTOM", 0, 7)
    function p:Set(text)
        if self.text ~= text then
            self.text = text
            self.value:SetText(text)
        end
    end
    return p
end
local function slotFrame(parent, w, h)
    local slot = CreateFrame("Frame", nil, parent)
    slot:SetSize(w, h)
    slot.w, slot.h, slot.tex = w, h, {}
    slot.halo = slot:CreateTexture(nil, "BACKGROUND")
    slot.halo:SetTexture(GLOW)
    slot.halo:SetAllPoints()
    slot.halo:SetBlendMode("ADD")
    slot.halo:Hide()
    for i = 1, 4 do
        local t = slot:CreateTexture(nil, "ARTWORK")
        t:SetTexture(MEDIA .. "rs-blocks")
        t:SetSize(PV, PV)
        t:Hide()
        slot.tex[i] = t
    end
    return slot
end
local function fadeGroup(region, from, to, secs)
    local a = region:CreateAnimationGroup()
    local f = a:CreateAnimation("Alpha")
    f:SetFromAlpha(from)
    f:SetToAlpha(to)
    f:SetDuration(secs)
    if f.SetSmoothing then f:SetSmoothing("OUT") end
    return a
end

local function selectTab(k)
    local f = win
    view.tab = k
    if k == "board" then
        if f.pauseRunning() then f:Pause("manual") end   -- also stops a countdown that was under way
        play:Hide()
        if not page.built then
            page.built = true
            for _, key in ipairs(MODE_ORDER) do
                local p = boards[key]:Panel(page)
                p:SetPoint("TOPLEFT", 0, -40)
                p:SetPoint("BOTTOMRIGHT")
                p:Hide()
            end
        end
        page:Show()
        page.pick:Select(g and g.mode or "marathon")
        return
    end
    page:Hide()
    play:Show()
    if not g or g.mode ~= k then
        -- a different mode: the game on the table (if any) is put away
        if f.paused then
            g.state = "idle"
            f:Resume(true)
        end
        loop:Stop()
        newGame(k)
        hidePreviews(false)
        showStart()
    else
        if g.state == "idle" then showStart() elseif g.state == "over" and not view.overT and not card:IsOpen() then showResult() end
    end
    store().mode = k
end

local function build()
    local f = Kit.Window("FojjiCoreRunestack", "Runestack", 540, 600)
    f:SetFrameStrata("DIALOG")
    win = f
    RS.win = f
    Games.Dress(f, "runestack")

    play = CreateFrame("Frame", nil, f)
    play:SetPoint("TOPLEFT", 0, -74)
    play:SetPoint("BOTTOMRIGHT")
    page = CreateFrame("Frame", nil, f)
    page:SetPoint("TOPLEFT", 0, -74)
    page:SetPoint("BOTTOMRIGHT")
    page:Hide()

    -- the well
    field = CreateFrame("Frame", nil, play)
    field:SetSize(COLS * CELL, VIS * CELL)
    field:SetPoint("TOPLEFT", 148, -4)
    if field.SetClipsChildren then field:SetClipsChildren(true) end
    f.field = field
    f.crown = CreateFrame("Frame", nil, field)
    f.crown:SetSize(216,50)
    f.crown:SetPoint("TOP", 0,-68)
    f.crown.light = f.crown:CreateTexture(nil, "BACKGROUND")
    f.crown.light:SetTexture(MEDIA .. "arc-sheen",nil,nil,"TRILINEAR")
    f.crown.light:SetAllPoints()
    f.crown.light:SetBlendMode("ADD")
    for i, stone in ipairs({5,7,2,4,1,6,3}) do
        local rune = f.crown:CreateTexture(nil, "ARTWORK")
        rune:SetTexture(MEDIA .. "rs-blocks")
        local d = math.abs(i-4)
        rune:SetSize(30-d*3,30-d*3)
        rune:SetPoint("CENTER", (i-4)*30, 8-d*d*2)
        setCell(rune,stone)
    end
    f.crown:Hide()
    local bg = field:CreateTexture(nil, "BACKGROUND", nil, -6)
    bg:SetAllPoints()
    bg:SetTexture(MEDIA .. "rs-well")
    bg:SetTexCoord(0, 1, 0, 1)
    local edge = CreateFrame("Frame", nil, play)
    edge:SetPoint("TOPLEFT", field, -1, 1)
    edge:SetPoint("BOTTOMRIGHT", field, 1, -1)
    edge:SetFrameLevel(field:GetFrameLevel() + 40)
    Kit.Edge(edge, MODES.marathon.accent, 0.8)   -- repainted in the mode's colour by setLabels
    f.wellEdge = edge
    world = CreateFrame("Frame", nil, field)
    world:SetSize(COLS * CELL, VIS * CELL)
    world:SetPoint("TOPLEFT")
    for v = 1, VIS do
        local row = CreateFrame("Frame", nil, world)
        row:SetSize(COLS * CELL, CELL)
        row:SetPoint("TOPLEFT", world, "TOPLEFT", 0, -(v - 1) * CELL)
        rowF[v], cellTex[v], shown[v] = row, {}, {}
        view.drop[v] = 0
        for c = 1, COLS do
            local t = row:CreateTexture(nil, "ARTWORK")
            t:SetTexture(MEDIA .. "rs-blocks")
            t:SetSize(CELL, CELL)
            t:SetPoint("TOPLEFT", (c - 1) * CELL, 0)
            t:Hide()
            cellTex[v][c], shown[v][c] = t, 0
        end
    end
    local live = CreateFrame("Frame", nil, world)
    live:SetAllPoints()
    live:SetFrameLevel(world:GetFrameLevel() + 3)
    win.lockMeter, win.lineHint = {}, {}
    win.lanes = {}
    for i = 1, 4 do
        local lane = world:CreateTexture(nil, "BACKGROUND")
        lane:SetColorTexture(1,1,1,1)
        lane:SetWidth(CELL-2)
        lane:SetBlendMode("ADD")
        lane:Hide()
        win.lanes[i] = lane
    end
    win.prep = {rows={}, empty={}}
    for c = 1,COLS do win.prep.empty[c] = 0 end
    for i = 1, 4 do
        local rune = live:CreateTexture(nil, "OVERLAY", nil, 2)
        rune:SetColorTexture(.56,1,.82,.85)
        rune:SetSize(COLS*CELL,2)
        rune:Hide()
        win.lineHint[i] = rune
        local gh = live:CreateTexture(nil, "ARTWORK", nil, 1)
        gh:SetTexture(MEDIA .. "rs-blocks")
        gh:SetTexCoord(0.877, 0.998, 0.016, 0.984)
        gh:SetSize(CELL, CELL)
        gh:Hide()
        ghostTex[i] = gh
        local t = live:CreateTexture(nil, "ARTWORK", nil, 3)
        t:SetTexture(MEDIA .. "rs-blocks")
        t:SetSize(CELL, CELL)
        t:Hide()
        pieceTex[i] = t
        local meter = live:CreateTexture(nil, "OVERLAY")
        meter:SetHeight(2)
        meter:SetPoint("BOTTOM", t, "BOTTOM")
        meter:SetColorTexture(1, .79, .31, .97)
        meter:Hide()
        win.lockMeter[i] = meter
    end
    -- effects: all of these play themselves and cost nothing when still
    local fxLayer = CreateFrame("Frame", nil, world)
    fxLayer:SetAllPoints()
    fxLayer:SetFrameLevel(world:GetFrameLevel() + 5)
    for i = 1, 4 do
        local bar = fxLayer:CreateTexture(nil, "OVERLAY")
        bar:SetTexture(MEDIA .. "rs-sweep", nil, nil, "TRILINEAR")
        bar:SetBlendMode("ADD")
        bar:SetSize(COLS * CELL, CELL)
        bar:Hide()
        bars[i] = bar
    end
    lockFx = CreateFrame("Frame", nil, fxLayer)
    lockFx:SetAllPoints()
    lockFx:SetAlpha(0)
    lockFx.tex = {}
    trailFx = CreateFrame("Frame", nil, fxLayer)
    trailFx:SetAllPoints()
    trailFx:SetAlpha(0)
    trailFx.tex = {}
    for i = 1, 4 do
        local t = lockFx:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(1, 1, 1, 1)
        t:SetBlendMode("ADD")
        t:SetSize(CELL, CELL)
        lockFx.tex[i] = t
        local s = trailFx:CreateTexture(nil, "ARTWORK")
        s:SetColorTexture(1, 1, 1, 1)
        s:SetBlendMode("ADD")
        s:Hide()
        trailFx.tex[i] = s
        local d = fxLayer:CreateTexture(nil, "OVERLAY")
        d:SetTexture(GLOW)
        d:SetBlendMode("ADD")
        d:SetVertexColor(0.85, 0.88, 1)
        d:SetSize(34, 18)
        d:SetAlpha(0)
        d.anim = fadeGroup(d, 0.7, 0, 0.3)
        local grow = d.anim:CreateAnimation("Scale")
        if grow.SetScaleFrom then grow:SetScaleFrom(0.6, 0.6) grow:SetScaleTo(1.7, 1.2) else grow:SetScale(1.7, 1.2) end
        grow:SetDuration(0.3)
        dust[i] = d
    end
    lockFx.anim = fadeGroup(lockFx, 0.55, 0, 0.16)
    trailFx.anim = fadeGroup(trailFx, 0.4, 0, 0.24)
    f.flash = field:CreateTexture(nil, "OVERLAY", nil, 6)
    f.flash:SetAllPoints()
    f.flash:SetColorTexture(1, 1, 1, 1)
    f.flash:SetBlendMode("ADD")
    f.flash:SetAlpha(0)
    f.flash.anim = fadeGroup(f.flash, 0.5, 0, 0.35)
    -- the banner sits on its own dark plate so it reads over the stones
    local bn = CreateFrame("Frame", nil, field)
    bn:SetSize(COLS * CELL - 16, 40)
    bn:SetPoint("TOP", 0, -96)
    bn:SetFrameLevel(world:GetFrameLevel() + 12)
    bn:SetAlpha(0)
    local plate = bn:CreateTexture(nil, "BACKGROUND")
    plate:SetAllPoints()
    plate:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.9)
    bn.text = Kit.Text(bn, 18, Games.Gold, "CENTER")
    bn.text:SetPoint("CENTER")
    bn.anim = bn:CreateAnimationGroup()
    local a1 = bn.anim:CreateAnimation("Alpha") a1:SetFromAlpha(0) a1:SetToAlpha(1) a1:SetDuration(0.1) a1:SetOrder(1)
    local a2 = bn.anim:CreateAnimation("Alpha") a2:SetFromAlpha(1) a2:SetToAlpha(1) a2:SetDuration(0.75) a2:SetOrder(2)
    local a3 = bn.anim:CreateAnimation("Alpha") a3:SetFromAlpha(1) a3:SetToAlpha(0) a3:SetDuration(0.3) a3:SetOrder(3)
    f.banner = bn

    -- the mouse way to play
    field:EnableMouse(true)
    field:SetScript("OnMouseDown", function(_, button)
        if not g or f.paused then return end
        if button == "LeftButton" then
            if g.state == "play" and g.active then
                -- make sure the stone is under the cursor before it drops
                local col = cursorCol()
                if col then
                    g.mouseCol = col
                    steer()
                end
                hardDrop()
            end
        elseif button == "RightButton" then
            rotate(1)
        elseif button == "MiddleButton" then
            hold()
        end
    end)
    if field.EnableMouseWheel then field:EnableMouseWheel(true) end
    field:SetScript("OnMouseWheel", function(_, delta)
        if g and not f.paused then rotate(delta > 0 and 1 or -1) end
    end)

    -- left column: hold, this mode's goal, and three small numbers
    local LW = 120
    local holdBox = CreateFrame("Button", nil, play)
    holdBox:SetSize(LW, 92)
    holdBox:SetPoint("TOPLEFT", 16, -4)
    Games.Panel(holdBox, "dark")
    local hl = Kit.Text(holdBox, 11, SOFT_TEXT, "CENTER")
    hl:SetPoint("TOP", 0, -7)
    f.holdLabel = hl
    hl:SetText("HOLD")
    f.holdSlot = slotFrame(holdBox, LW, 64)
    f.holdSlot:SetPoint("TOPLEFT", 0, -24)
    holdBox:SetScript("OnClick", function() if g and not f.paused then hold() end end)
    holdBox:SetScript("OnEnter", function(self) Kit.Tip(self, "Hold", "Save this stone for later. Click, or press C.") end)
    holdBox:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    local goal = CreateFrame("Frame", nil, play)
    goal:SetSize(LW, 208)
    goal:SetPoint("TOPLEFT", 16, -102)
    Games.Panel(goal, "dark")
    goal.strip = goal:CreateTexture(nil, "ARTWORK")
    goal.strip:SetColorTexture(1, 1, 1, 1)
    goal.strip:SetPoint("TOPLEFT", 1, -1)
    goal.strip:SetPoint("TOPRIGHT", -1, -1)
    goal.strip:SetHeight(3)
    goal.seal = goal:CreateTexture(nil, "ARTWORK")
    goal.seal:SetTexture(MEDIA .. "su-rune",nil,nil,"TRILINEAR")
    goal.seal:SetBlendMode("ADD")
    goal.seal:SetSize(54,54)
    goal.seal:SetPoint("TOP", 0,-26)
    goal.label = Kit.Text(goal, 11, SOFT_TEXT, "CENTER")
    goal.label:SetPoint("TOP", 0, -13)
    goal.big = Kit.Text(goal, 34, C.white, "CENTER")
    goal.big:SetPoint("TOP", 0, -32)
    goal.barW = LW - 20
    local track = goal:CreateTexture(nil, "ARTWORK")
    track:SetColorTexture(1, 1, 1, 0.12)
    track:SetSize(goal.barW, 6)
    track:SetPoint("TOPLEFT", 10, -80)
    goal.fill = goal:CreateTexture(nil, "ARTWORK", nil, 1)
    goal.fill:SetColorTexture(1, 1, 1, 1)
    goal.fill:SetSize(1, 6)
    goal.fill:SetPoint("TOPLEFT", track, "TOPLEFT")
    goal.fill:Hide()
    goal.subLabel = Kit.Text(goal, 11, SOFT_TEXT, "CENTER")
    goal.subLabel:SetPoint("TOP", 0, -91)
    goal.subLabel:SetSize(LW-8,30)
    goal.subLabel:SetJustifyV("MIDDLE")
    goal.subLabel:SetWordWrap(true)
    goal.subLabel:SetSpacing(3)
    goal.sub = Kit.Text(goal, 20, C.white, "CENTER")
    goal.sub:SetPoint("TOP", 0, -124)
    goal.note = Kit.Text(goal, 11, SOFT_TEXT, "CENTER")
    goal.note:SetPoint("TOP", 0, -158)
    goal.note:SetWidth(LW - 20)
    goal.note:SetWordWrap(true)
    if goal.note.SetMaxLines then goal.note:SetMaxLines(2) end
    f.goal = goal
    f.box = {}
    for i = 1, 3 do f.box[i] = statBox(play, "", 16, -316 - (i - 1) * 58, LW, 18) end

    -- right column: what's coming, the score, the keys
    local RX = 400
    local nextBox = CreateFrame("Frame", nil, play)
    nextBox:SetSize(124, 212)
    nextBox:SetPoint("TOPLEFT", RX, -4)
    Games.Panel(nextBox, "dark")
    local nl = Kit.Text(nextBox, 11, SOFT_TEXT, "CENTER")
    nl:SetPoint("TOP", 0, -7)
    nl:SetText("NEXT")
    nextBox.inner = CreateFrame("Frame", nil, nextBox)
    nextBox.inner:SetAllPoints()
    f.nextBox, f.next = nextBox, {}
    for i = 1, 3 do
        local slot = slotFrame(nextBox.inner, 124, 60)
        slot:SetPoint("TOPLEFT", 0, -24 - (i - 1) * 60)
        if i > 1 then slot:SetAlpha(0.8) end
        f.next[i] = slot
    end
    f.score = statBox(play, "SCORE", RX, -222, 124, 22, 64)
    f.best = statBox(play, "BEST", RX, -292, 124, 18, 58)
    local keyBox = CreateFrame("Frame", nil, play)
    keyBox:SetSize(124, 128)
    keyBox:SetPoint("TOPLEFT", RX, -356)
    Games.Panel(keyBox, "dark")
    local kl = Kit.Text(keyBox, 11, SOFT_TEXT, "CENTER")
    kl:SetPoint("TOP", 0, -7)
    kl:SetText("KEYS")
    local rows = { { "Move", "A D" }, { "Turn", "W or Z" }, { "Faster", "S" }, { Addon.TrAs("Drop", "stone"), "Space" }, { "Hold", "C" } }
    for i, r in ipairs(rows) do
        local a = Kit.Text(keyBox, 11, SOFT_TEXT, "LEFT")
        a:SetPoint("TOPLEFT", 8, -7 - i * 15)
        a:SetText(r[1])
        local b = Kit.Text(keyBox, 11, C.white, "RIGHT")
        b:SetPoint("TOPRIGHT", -8, -7 - i * 15)
        b:SetText(r[2])
    end
    local arrows = Kit.Text(keyBox, 11, SOFT_TEXT, "CENTER")
    arrows:SetPoint("BOTTOM", 0, 5)
    arrows:SetWidth(110)
    arrows:SetWordWrap(true)
    arrows:SetText("Arrow keys work too")

    -- footer
    f.foot = Kit.Text(play, 11, SOFT_TEXT, "LEFT")
    f.foot:SetPoint("BOTTOMLEFT", 16, 8)
    f.foot:SetJustifyV("MIDDLE")
    f.foot:SetWordWrap(true)
    if f.foot.SetMaxLines then f.foot:SetMaxLines(2) end
    f.foot:SetHeight(28)
    -- puts the game on the table away, unscored, and shows the start card again
    local function startOver()
        if f.paused then
            g.state = "idle"
            f:Resume(true)
        end
        loop:Stop()
        newGame(g and g.mode or "marathon")
        hidePreviews(false)
        showStart()
    end
    local fresh = Kit.Button(play, "New game", 86, 24, startOver)
    fresh:SetPoint("BOTTOMRIGHT", -16, 10)
    f.levelPick = Kit.Button(play, "Start level 1", 104, 24, function(self) levelMenu(self) end)
    f.levelPick:SetPoint("RIGHT", fresh, "LEFT", -6, 0)
    f.foot:SetPoint("RIGHT", f.levelPick, "LEFT", -10, 0)

    -- start and result cards sit over the well and its side panels, leaving the footer free
    local stage = CreateFrame("Frame", nil, play)
    stage:SetPoint("TOPLEFT", 1, 0)
    stage:SetPoint("BOTTOMRIGHT", play, "TOPRIGHT", -1, -488)
    stage:SetFrameLevel(field:GetFrameLevel() + 45)
    card = Games.ResultCard(stage)
    f.card = card

    -- leaderboards
    page.pick = Kit.Segmented(page, { { "marathon", "Marathon" }, { "sprint", "Sprint" }, { "ultra", "Ultra" } }, function(k)
        for _, key in ipairs(MODE_ORDER) do
            local p = boards[key].panel
            if p then p:SetShown(key == k) end
        end
    end)
    page.pick:SetSize(300, 24)
    page.pick:SetPoint("TOP", 0, -10)
    page.pick:Layout()

    loop = Games.Loop(f, step)
    keys = Games.Keys(f, function(key)
        local a = ACTION[key]
        if a then press(a) end
    end, function(key)
        local a = ACTION[key]
        if a then release(a) end
    end, function(key)
        local a = ACTION[key]
        if not a or not g or view.tab == "board" then return false end
        local st = g.state
        if st == "play" or st == "clear" then return true end
        -- waiting to start: Space begins, but only while the cursor is on the window
        return a == "drop" and (st == "idle" or st == "over") and f:IsMouseOver() and true or false
    end)
    Games.Pausable(f, {
        running = function() return g ~= nil and (g.state == "play" or g.state == "clear") end,
        onPause = function() hidePreviews(true) end,
        onResume = function()
            hidePreviews(false)
            if g then
                -- pick the held keys up again as they are now
                local l, r = held("LEFT", "A"), held("RIGHT", "D")
                local dir = (l and not r) and -1 or (r and not l) and 1 or 0
                if dir ~= g.dir then g.dir, g.dasT = dir, 0 end
                g.soft = held("DOWN", "S")
                view.cursorX = nil
            end
        end,
        cover = field, hideBoard = true, countdown = 3, loop = loop, theme = "runestack",
    })
    -- the veil belongs to the play page, so it goes away with it when the leaderboard is up
    local pause = f.Pause
    function f:Pause(why)
        local r = pause(self, why)
        local veil = self.pausable.veil
        if veil and not veil.homed then
            veil.homed = true
            veil:SetParent(play)
            veil:SetFrameLevel(field:GetFrameLevel() + 60)
        end
        return r
    end
    -- nothing carries on while the leaderboard page is up
    local resume = f.Resume
    function f:Resume(now)
        if view.tab == "board" and not now then return false end
        return resume(self, now)
    end
    Games.HeaderTools(f, { sound = "runestack", pause = true, endGame = {
        active = function() return g ~= nil and (g.state == "play" or g.state == "clear") end,
        finish = startOver,
        ask = "End this game? It won't be scored.",
        tip = "Stop this game and go back to the start. It won't be scored.",
    }, help = {
        "Stack the rune stones. Fill a row to clear it.",
        "Clear four rows at once for a Runestorm.",
        "Press C to save a stone for later.",
        "Mint lines mark rows your drop will clear.",
        "The amber line shows how long you can still move.",
        "Retry deal repeats the stones without scoring.",
        "Or use the mouse. Click drops, right-click turns.",
    } })

    f.tabs = Kit.Tabs(f, { { "marathon", "Marathon" }, { "sprint", "Sprint" }, { "ultra", "Ultra" }, { "board", "Guild leaderboard" } }, selectTab)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -70)
    rule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)

    hookView()
    Games.Window(f, "runestack")
    -- coming back to a finished game whose card never got to open
    f:HookScript("OnShow", function()
        if not g or view.tab == "board" then return end
        if g.state == "over" and not card:IsOpen() then
            view.overT = nil
            g.dirty = true
            render(0)
            showResult()
        elseif g.state == "idle" and not card:IsOpen() then
            showStart()
        end
    end)
    local mode = store().mode
    f.tabs:Select(MODES[mode] and mode or "marathon")
    return f
end

function RS.Open(arg)
    local mode = type(arg) == "string" and arg:lower() or nil
    if mode and not MODES[mode] then mode = nil end
    if not win then
        if mode then store().mode = mode end
        build()
        win:Show()
        return
    end
    if mode then
        win:Show()
        if win.tabs.current ~= mode then win.tabs:Select(mode) end
    else
        win:SetShown(not win:IsShown())
    end
end
RS.Toggle = RS.Open

-- the games menu tile: a little tee of rune stones
local function drawTile(t)
    if t.runestackArt then return end
    t.runestackArt = true
    local spots = { { 0, 0 }, { 1, 0 }, { 2, 0 }, { 1, 1 } }
    for i, s in ipairs(spots) do
        local b = t:CreateTexture(nil, "ARTWORK")
        b:SetTexture(MEDIA .. "rs-blocks")
        setCell(b, i == 4 and 2 or 3)
        b:SetSize(11, 11)
        b:SetPoint("TOPLEFT", 3.5 + s[1] * 11, -9 - s[2] * 11)
    end
end

Games.Register({
    key = "runestack", name = "Runestack", category = "arcade", order = 50, players = "1",
    desc = "Stack falling rune stones and clear full rows.",
    slash = { "runestack", "runes", "blocks" },
    theme = "runestack", cover = "cover-runestack",
    draw = drawTile,
    open = function(arg) RS.Open(arg) end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        if not FojjiCoreDB then return nil end
        local best = store().best.marathon
        local live = g ~= nil and (g.state == "play" or g.state == "clear")
        return { stat = best and ("Best " .. Games.Commas(best)) or nil, badge = live and "live" or nil }
    end,
})

-- test hooks
function RS._state() return g end
function RS._step(dt)
    if win then
        if loop:On() then loop:Tick(dt) end   -- with a window, time only passes while its loop runs
    elseif g then
        simStep(dt)
    end
end
function RS._new(mode, level, rand) return newGame(mode, level, rand) end
function RS._begin() return begin() end
function RS._press(action) press(action) end
function RS._release(action) release(action) end
function RS._mouse(col) if g then g.mouseCol = col end end
RS._rules = { shapes = SHAPES, kick3 = KICK3, kickI = KICK_I, gravity = gravityAt, lockDelay = lockAt, collides = function(...) return collides(...) end,
    rotate = function(d) return rotate(d) end, shift = function(d) return shift(d) end, hardDrop = function() return hardDrop() end,
    hold = function() return hold() end, place = function(id) return place(id) end, dropY = function() return dropY() end, sim = function(dt) return simStep(dt) end, COLS = COLS, ROWS = ROWS, HIDDEN = HIDDEN }
