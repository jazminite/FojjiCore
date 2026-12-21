local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not (FDJ and Games.Register) then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media

-- Four Totems: four in a row on a 7 by 6 rack. Ember (fire) always moves first, Tide (water) second.
-- Play a friend over whispers (Games.Duel, kind "C4") or the computer at three strengths.
--
-- Against a friend every turn has 60 seconds. Both sides say so when the game starts ("T~id~1",
-- answered with "T~id~2"); the clock only runs once both have, so a friend on an older version
-- simply plays without one. Each player's own game keeps their own time: when it runs out it
-- drops a totem for them in a random open column, sends it as an ordinary move, and adds
-- "U~id~n" so the other side can say what happened. If nothing arrives for 20 seconds after the
-- other player's time is up they are not there, and you may claim the game ("O~id~n").
-- Nothing here runs until the window is opened or a friend's message arrives.
local T = {}
Games.Totems = T

local COLS, ROWS, CELL = 7, 6, 64
local EMBER, TIDE = 1, 2
local SIDE_NAME = { "Searing Totem", "Mana Tide Totem" }
local SIDE_ICON = { "Interface\\Icons\\Spell_Fire_SearingTotem", "Interface\\Icons\\Spell_Frost_SummonWaterElemental" }
local LEVELS = {
    { key = 1, name = "Peon", blurb = "Easygoing. Makes mistakes." },
    { key = 2, name = "Grunt", blurb = "A fair fight." },
    { key = 3, name = "Far Seer", blurb = "Thinks far ahead. Tough." },
}
local SUBTLE = { 0.68, 0.70, 0.74 } -- #AEB3BC, the darkest we go for secondary text
local GOLD, SOFT_RED = Games.Gold or { 1, 0.82, 0.2 }, Games.SoftRed or { 1, 0.48, 0.42 }
local SIDE_TINT = { { 1.00, 0.58, 0.30 }, { 0.45, 0.78, 1.00 } }

-- ---------------------------------------------------------------- the rack (rules)
-- Cells live in a padded 9 x 8 grid so line checks never need bounds tests:
-- index = row * 9 + col + 1 with col 1..7 and row 1..6; everything around the edge holds 9.
local function cellIndex(col, row) return row * 9 + col + 1 end
local function cellCol(i) return (i - 1) % 9 end
local function cellRow(i) return math.floor((i - 1) / 9) end

local function newPos()
    local pos = { cells = {}, h = {}, n = 0, moves = {} }
    for i = 1, 72 do pos.cells[i] = 9 end
    for c = 1, COLS do
        pos.h[c] = 0
        for r = 1, ROWS do pos.cells[cellIndex(c, r)] = 0 end
    end
    return pos
end
local function canPlay(pos, col)
    return type(col) == "number" and col >= 1 and col <= COLS and col == math.floor(col) and pos.h[col] < ROWS
end
-- would a piece of this kind at cell i complete four in a row? (the cell itself need not be filled)
local function wins(b, i, p)
    if b[i - 9] == p and b[i - 18] == p and b[i - 27] == p then return true end
    local n, j = 1, i + 1
    while b[j] == p do n = n + 1 j = j + 1 end
    j = i - 1
    while b[j] == p do n = n + 1 j = j - 1 end
    if n >= 4 then return true end
    n, j = 1, i + 10
    while b[j] == p do n = n + 1 j = j + 10 end
    j = i - 10
    while b[j] == p do n = n + 1 j = j - 10 end
    if n >= 4 then return true end
    n, j = 1, i + 8
    while b[j] == p do n = n + 1 j = j + 8 end
    j = i - 8
    while b[j] == p do n = n + 1 j = j - 8 end
    return n >= 4
end
-- the four cells of the line through i (for drawing it); nil if there is none
local LINE_STEPS = { 1, 9, 10, 8 }
local function lineThrough(b, i, p)
    for _, d in ipairs(LINE_STEPS) do
        local lo, hi = i, i
        while b[lo - d] == p do lo = lo - d end
        while b[hi + d] == p do hi = hi + d end
        if (hi - lo) / d >= 3 then
            -- keep four that include the cell just played
            local first = math.max(lo, i - 3 * d)
            if first + 3 * d > hi then first = hi - 3 * d end
            return { first, first + d, first + 2 * d, first + 3 * d }
        end
    end
    return nil
end
local function sideToMove(pos) return pos.n % 2 == 0 and EMBER or TIDE end
-- drops a piece for whoever is to move; returns the cell, and "win" or "draw" if that ended the game
local function drop(pos, col)
    local side = sideToMove(pos)
    local row = pos.h[col] + 1
    local i = cellIndex(col, row)
    pos.cells[i] = side
    pos.h[col] = row
    pos.n = pos.n + 1
    pos.moves[pos.n] = col
    if wins(pos.cells, i, side) then return i, "win", side end
    if pos.n == COLS * ROWS then return i, "draw", side end
    return i, nil, side
end
local function movesText(pos)
    local out = {}
    for k = 1, pos.n do out[k] = tostring(pos.moves[k] - 1) end
    return table.concat(out)
end
-- rebuilds a position from a move list like "3324"; stops at the first move that makes no sense
local function fromText(text)
    local pos = newPos()
    local ended, last, who
    for ch in tostring(text or ""):gmatch(".") do
        local col = tonumber(ch)
        if not col or ended then break end
        col = col + 1
        if not canPlay(pos, col) then break end
        last, ended, who = drop(pos, col)
    end
    return pos, ended, last, who
end
T._rules = { newPos = newPos, canPlay = canPlay, drop = drop, wins = wins, lineThrough = lineThrough,
    cellIndex = cellIndex, movesText = movesText, fromText = fromText, sideToMove = sideToMove }

-- ---------------------------------------------------------------- the computer player
-- Negamax with alpha-beta, a position table and centre-first ordering. The search runs inside a
-- coroutine and hands control back every few milliseconds, so the game never stutters.
local ORDER = { 4, 3, 5, 2, 6, 1, 7 }
local PIECE = { 1, 5 }             -- in the search, Ember cells hold 1 and Tide cells hold 5: a line's sum tells who owns it
local WIN, INF = 100000, 1000000
local TT_OFFSET = 200000
local SLICE_MS = 5
local windows, windowCount         -- every possible line of four, as flat cell indices
local zobrist                      -- zobrist[1][i], zobrist[5][i]: big random numbers, added up into a position key
local lineValue                    -- value of a line by its sum, from Ember's side
local sCells, sH = {}, {}
local sN, sKey, sNodes, sCap, sAbort, sT0, sSliced, sTable = 0, 0, 0, 0, false, 0, false, nil
local sDeadline
local cellLines, cellLineCount     -- for each cell, the lines of four that pass through it
local lineSum = {}                 -- running sum of each line
local oddRow                       -- oddRow[i]: cell i is on row 1, 3 or 5
local sScore = 0                   -- running worth of the position, from Ember's side
local PARITY = 110

local function prepare()
    if windows then return end
    windows = {}
    local function add(c, r, dc, dr)
        for k = 0, 3 do windows[#windows + 1] = cellIndex(c + dc * k, r + dr * k) end
    end
    for r = 1, ROWS do
        for c = 1, COLS do
            if c <= 4 then add(c, r, 1, 0) end
            if r <= 3 then add(c, r, 0, 1) end
            if c <= 4 and r <= 3 then add(c, r, 1, 1) end
            if c >= 4 and r <= 3 then add(c, r, -1, 1) end
        end
    end
    windowCount = #windows
    cellLines, cellLineCount, oddRow = {}, {}, {}
    for i = 1, 72 do cellLines[i] = {} cellLineCount[i] = 0 oddRow[i] = cellRow(i) % 2 == 1 end
    for k = 1, windowCount do
        local i, w = windows[k], math.floor((k + 3) / 4)
        cellLineCount[i] = cellLineCount[i] + 1
        cellLines[i][cellLineCount[i]] = w
    end
    lineValue = {}
    for s = 0, 40 do lineValue[s] = 0 end
    lineValue[1], lineValue[2], lineValue[3] = 1, 7, 34
    lineValue[5], lineValue[10], lineValue[15] = -1, -7, -34
    -- fixed numbers (not math.random) so the computer plays the same on every machine
    local seed = 20240917
    local function rnd()
        seed = (seed * 16807) % 2147483647
        return seed
    end
    zobrist = { [1] = {}, [5] = {} }
    for i = 1, 72 do
        zobrist[1][i] = rnd() * 4096 + rnd() % 4096
        zobrist[5][i] = rnd() * 4096 + rnd() % 4096
    end
end

-- How good the position looks: lines that only one player can still finish count, more the fuller
-- they are. A gap that completes three is worth extra on the rows where that player gets the last
-- word (odd rows for Ember, even rows for Tide), because those tend to decide the endgame.
-- The worth is kept up to date as pieces go on (put) and come off (take), so reading it is free.
local function put(i, pv)
    sCells[i] = pv
    local score = sScore
    local L, S, V = cellLines[i], lineSum, lineValue
    for k = 1, cellLineCount[i] do
        local w = L[k]
        local old = S[w]
        local new = old + pv
        S[w] = new
        score = score + V[new] - V[old]
        if old == 3 then
            if oddRow[i] then score = score - PARITY end
        elseif old == 15 then
            if not oddRow[i] then score = score + PARITY end
        elseif new == 3 or new == 15 then
            local base = w * 4 - 3
            local W, b = windows, sCells
            local gap = W[base]
            if b[gap] ~= 0 then
                gap = W[base + 1]
                if b[gap] ~= 0 then
                    gap = W[base + 2]
                    if b[gap] ~= 0 then gap = W[base + 3] end
                end
            end
            if new == 3 then
                if oddRow[gap] then score = score + PARITY end
            elseif not oddRow[gap] then
                score = score - PARITY
            end
        end
    end
    sScore = score
end
local function take(i, pv, scoreBefore)
    sCells[i] = 0
    local L, S = cellLines[i], lineSum
    for k = 1, cellLineCount[i] do
        local w = L[k]
        S[w] = S[w] - pv
    end
    sScore = scoreBefore
end
-- the same worth worked out from scratch (only the tests use this, to check the running total)
local function evaluateSlow()
    local b, W, V = sCells, windows, lineValue
    local score = 0
    for k = 1, windowCount, 4 do
        local i1, i2, i3, i4 = W[k], W[k + 1], W[k + 2], W[k + 3]
        local sum = b[i1] + b[i2] + b[i3] + b[i4]
        score = score + V[sum]
        if sum == 3 or sum == 15 then
            local gap = b[i1] == 0 and i1 or b[i2] == 0 and i2 or b[i3] == 0 and i3 or i4
            if sum == 3 then
                if oddRow[gap] then score = score + PARITY end
            elseif not oddRow[gap] then
                score = score - PARITY
            end
        end
    end
    return score
end

local function search(side, depth, alpha, beta, ply)
    local nodes = sNodes + 1
    sNodes = nodes
    if nodes % 64 == 0 then
        if nodes > sCap then sAbort = true end
        if sSliced and debugprofilestop() - sT0 > SLICE_MS then
            coroutine.yield()
            if sDeadline and GetTime() > sDeadline then sAbort = true end
        end
    end
    if sAbort then return 0 end
    local b, h = sCells, sH
    local pv, ov = PIECE[side], PIECE[3 - side]
    -- a win right now? and how many places must be blocked?
    -- (a line through an empty cell that sums to three of one kind is completed by playing there)
    local block, threats = 0, 0
    local S, mine3, theirs3 = lineSum, pv * 3, ov * 3
    for c = 1, 7 do
        local hc = h[c]
        if hc < 6 then
            local i = hc * 9 + c + 10
            local L, threat = cellLines[i], false
            for k = 1, cellLineCount[i] do
                local sum = S[L[k]]
                if sum == mine3 then return WIN - ply - 1 end
                if sum == theirs3 then threat = true end
            end
            if threat then threats = threats + 1 block = c end
        end
    end
    if threats > 1 then return -(WIN - ply - 2) end
    if sN >= 41 then return 0 end
    if threats == 1 then
        -- only one move doesn't lose on the spot: play it without spending depth
        local i = h[block] * 9 + block + 10
        local z, was = zobrist[pv][i], sScore
        put(i, pv) h[block] = h[block] + 1 sN = sN + 1 sKey = sKey + z
        local v = -search(3 - side, depth, -beta, -alpha, ply + 1)
        take(i, pv, was) h[block] = h[block] - 1 sN = sN - 1 sKey = sKey - z
        return v
    end
    if depth <= 0 then
        if side == EMBER then return sScore end
        return -sScore
    end
    local key, first = sKey, 0
    local e = sTable[key]
    if e then
        first = e % 8
        local flag = math.floor(e / 8) % 4
        local d = math.floor(e / 32) % 64
        if d >= depth then
            local val = math.floor(e / 2048) - TT_OFFSET
            if val > WIN - 100 then val = val - ply elseif val < -(WIN - 100) then val = val + ply end
            if flag == 0 then return val end
            if flag == 1 then
                if val >= beta then return val end
            elseif val <= alpha then
                return val
            end
        end
    end
    local best, bestMove, a0 = -INF, 0, alpha
    local Z, was = zobrist[pv], sScore
    for k = 0, 7 do
        local c = k == 0 and first or ORDER[k]
        if c ~= 0 and (k == 0 or c ~= first) and h[c] < 6 then
            local i = h[c] * 9 + c + 10
            -- a move that lets the other player win right on top of it is not worth a look
            local poisoned = false
            if h[c] < 5 then
                local L = cellLines[i + 9]
                for q = 1, cellLineCount[i + 9] do
                    if S[L[q]] == theirs3 then poisoned = true break end
                end
            end
            if poisoned then
                if best == -INF then best, bestMove = -(WIN - ply - 2), c end
            else
                local z = Z[i]
                put(i, pv) h[c] = h[c] + 1 sN = sN + 1 sKey = sKey + z
                local v = -search(3 - side, depth - 1, -beta, -alpha, ply + 1)
                take(i, pv, was) h[c] = h[c] - 1 sN = sN - 1 sKey = sKey - z
                if sAbort then return 0 end
                if v > best then
                    best, bestMove = v, c
                    if v > alpha then
                        alpha = v
                        if alpha >= beta then break end
                    end
                end
            end
        end
    end
    local flag = best <= a0 and 2 or best >= beta and 1 or 0
    local val = best
    if val > WIN - 100 then val = val + ply elseif val < -(WIN - 100) then val = val - ply end
    sTable[key] = (val + TT_OFFSET) * 2048 + depth * 32 + flag * 8 + bestMove
    return best
end

local function loadSearch(pos)
    prepare()
    sKey, sN, sScore = 0, pos.n, 0
    for w = 1, windowCount / 4 do lineSum[w] = 0 end
    for i = 1, 72 do sCells[i] = pos.cells[i] == 9 and 99 or 0 end
    for i = 1, 72 do
        local v = pos.cells[i]
        if v == EMBER or v == TIDE then
            put(i, PIECE[v])
            sKey = sKey + zobrist[PIECE[v]][i]
        end
    end
    for c = 1, COLS do sH[c] = pos.h[c] end
end
T._eval = function(pos) loadSearch(pos) return sScore, evaluateSlow() end

-- One pass over the root moves at a fixed depth. Fills scores[col]; returns the best score and the
-- columns that reach it. With exact = true every move gets its true score (for the weaker levels).
local rootScores, rootOrder, rootTies = {}, {}, {}
local function rootPass(side, depth, exact)
    local pv = PIECE[side]
    local best = -INF
    local ties = rootTies
    for k = #ties, 1, -1 do ties[k] = nil end
    for k = 1, #rootOrder do
        local c = rootOrder[k]
        local i = sH[c] * 9 + c + 10
        local z = zobrist[pv][i]
        local v
        if wins(sCells, i, pv) then
            v = WIN - 1
        else
            local was = sScore
            put(i, pv) sH[c] = sH[c] + 1 sN = sN + 1 sKey = sKey + z
            if sN >= 42 then v = 0 else v = -search(3 - side, depth - 1, -INF, (exact or best == -INF) and INF or -(best - 1), 1) end
            take(i, pv, was) sH[c] = sH[c] - 1 sN = sN - 1 sKey = sKey - z
        end
        if sAbort then
            -- out of time part way through: what was finished still counts, as long as the move
            -- that looked best last time round was among it (it is always searched first)
            if k > 1 then return best, true end
            return nil
        end
        rootScores[c] = v
        if v > best then
            best = v
            for j = #ties, 1, -1 do ties[j] = nil end
            ties[1] = c
        elseif v == best then
            ties[#ties + 1] = c
        end
    end
    return best
end

local LEVEL_PLAN = {
    { depth = 2, slip = 0.30, noise = 12, cap = 4000 },
    { depth = 4, slip = 0, noise = 4, cap = 40000 },
    { depth = 42, slip = 0, noise = 0, cap = 420000, soft = 110000, seconds = 2.4 },
}
-- Picks a column for the side to move. Runs to the end when called directly, or in slices when it
-- is the body of a coroutine started by the game loop (sliced = true).
local function think(pos, level, sliced, random)
    random = random or math.random
    local plan = LEVEL_PLAN[level] or LEVEL_PLAN[2]
    loadSearch(pos)
    local side = sideToMove(pos)
    sNodes, sCap, sAbort, sSliced, sTable = 0, plan.cap, false, sliced and true or false, {}
    sT0 = sliced and debugprofilestop() or 0
    sDeadline = sliced and plan.seconds and (GetTime() + plan.seconds) or nil
    local n = 0
    for k = 1, 7 do
        local c = ORDER[k]
        if sH[c] < 6 then n = n + 1 rootOrder[n] = c end
    end
    for k = #rootOrder, n + 1, -1 do rootOrder[k] = nil end
    if n == 0 then sTable = nil return nil end
    local pick, depthDone, lastScore = rootOrder[1], 0, 0
    if plan.slip > 0 and random() < plan.slip then
        -- a careless move
        pick = rootOrder[random(1, n)]
    elseif plan.depth < 10 then
        local best = rootPass(side, plan.depth, true)
        if best then
            -- choose among the moves that are nearly as good as the best one
            local near, count = plan.noise, 0
            if best > WIN - 100 or best < -(WIN - 100) then near = 0 end
            for k = 1, n do
                local c = rootOrder[k]
                if rootScores[c] >= best - near and rootScores[c] > -(WIN - 100) or rootScores[c] == best then
                    count = count + 1
                    if random(1, count) == 1 then pick = c end
                end
            end
            depthDone, lastScore = plan.depth, best
        end
    else
        local left = 42 - pos.n
        for depth = 1, math.min(plan.depth, left) do
            local best, partial = rootPass(side, depth, false)
            if not best then break end
            pick = rootTies[random(1, #rootTies)]
            if partial then break end
            depthDone, lastScore = depth, best
            -- search the best move first next time round
            for k = 1, n do
                if rootOrder[k] == pick then
                    for j = k, 2, -1 do rootOrder[j] = rootOrder[j - 1] end
                    rootOrder[1] = pick
                    break
                end
            end
            if best > WIN - 100 or best < -(WIN - 100) then break end
            if sNodes > (plan.soft or plan.cap) then break end
        end
    end
    T._lastThink = { nodes = sNodes, depth = depthDone, score = lastScore, level = level }
    sTable = nil
    return pick
end
T._think = think

-- ---------------------------------------------------------------- saved numbers
local function store()
    FojjiCoreDB.totems = FojjiCoreDB.totems or {}
    local st = FojjiCoreDB.totems
    st.w, st.l, st.d = st.w or 0, st.l or 0, st.d or 0
    st.vs = st.vs or {}
    st.bot = st.bot or {}
    return st
end
local function botRecord(level)
    local st = store()
    st.bot[level] = st.bot[level] or { w = 0, l = 0, d = 0 }
    local r = st.bot[level]
    r.w, r.l, r.d = r.w or 0, r.l or 0, r.d or 0
    return r
end
local function foeRecord(name)
    local st = store()
    local k = Games.Slot(st.vs, name)
    if not k then return { w = 0, l = 0, d = 0 } end
    st.vs[k] = st.vs[k] or { w = 0, l = 0, d = 0 }
    local r = st.vs[k]
    r.w, r.l, r.d = r.w or 0, r.l or 0, r.d or 0
    r.name = Games.Fuller(r.name, name)
    return r
end

-- ---------------------------------------------------------------- the game in progress
local game            -- nil while the menu is showing
local D               -- the two-player link (made further down)
local win             -- the window, built on first open
local ai = { active = false, co = nil, t = 0, min = 0.5, move = nil }
local drops, dropCount = {}, 0
local sparks, sparkLive = {}, 0
local reveal = { on = false, t = 0 }
local hoverCol
local snd = Games.Sound("totems")
local paint, paintTurn, paintFooter, paintBoard, setStatus, startLoop, showLobby, paintLobby, landDrops, paintHover
local TURN, TURN_GRACE, TURN_LOW = 60, 20, 10
local startClock, stopClock, paintClock

local function shortName(n) return n and Games.Name(n) or "?" end
-- who we are waiting on for an answer to a challenge or rematch, if anyone
local CLOCK = {}
for i = 0, TURN do CLOCK[i] = ("%d:%02d"):format(math.floor(i / 60), i % 60) end
local function waitingOn()
    local inv = D and D.invite
    return inv and inv.to or nil
end
local function paintName(n) return "|cff" .. Games.ClassHex(shortName(n), true) .. shortName(n) .. "|r" end
local function foeLabel(g)
    g = g or game
    if not g then return "" end
    if g.mode == "bot" then return LEVELS[g.level].name end
    return shortName(g.foe)
end
local function myTurn()
    local g = game
    if not g or g.over then return false end
    if sideToMove(g.pos) ~= g.me then return false end
    if g.mode == "duel" then return D:Session() == g.session and D:MyTurn() end
    return not ai.active
end
function T.MyTurn() return myTurn() end

local function saveSolo()
    local st = store()
    local g = game
    if g and g.mode == "bot" and not g.over then
        st.solo = { level = g.level, me = g.me, moves = movesText(g.pos) }
    else
        st.solo = nil
    end
end

-- ---------------------------------------------------------------- the turn clock
local function timedGame(g)
    return g ~= nil and g.mode == "duel" and g.timed == true and not g.over and D:Session() == g.session
end
local function turnLeft(g) return TURN - (GetTime() - (g.turnAt or GetTime())) end
-- the turn in progress is written down, so a reload doesn't hand the time back
local function saveTurn()
    local g = game
    local st = store()
    if timedGame(g) then
        st.turn = { id = g.session.id, n = g.pos.n, at = time() - math.floor(GetTime() - g.turnAt + 0.5) }
    else
        st.turn = nil
    end
end
local function newTurn(g, at)
    g.turnAt, g.warned, g.late = at or GetTime(), nil, nil
    saveTurn()
    if g.timed and not g.over then startClock() end
end
local function setTimed(g)
    if g.timed then return end
    g.timed = true
    saveTurn()
    startClock()
    if win and game == g then paint() end
end
local function sayTimed(g, answer)
    if D:Session() ~= g.session then return end
    g.said = true
    D:Send("T", answer and 2 or 1)
end

local function stopThinking()
    ai.active, ai.co, ai.move, ai.t = false, nil, nil, 0
end
local function startThinking()
    local g = game
    if not g or g.over or g.mode ~= "bot" or sideToMove(g.pos) == g.me then return end
    ai.active, ai.t, ai.move, ai.game = true, 0, nil, g
    ai.min = 0.5 + math.random() * 0.25
    local pos, level = g.pos, g.level
    ai.co = coroutine.create(function() return think(pos, level, true) end)
    if startLoop then startLoop() end
end

local function tally(result)
    local g = game
    if not g or g.counted then return end
    g.counted = true
    local st = store()
    local field = result == "win" and "w" or result == "lose" and "l" or "d"
    st[field] = st[field] + 1
    local r = g.mode == "bot" and botRecord(g.level) or foeRecord(g.foe)
    r[field] = r[field] + 1
    Games.Notify("totems")
end

-- ends the game: winner is EMBER, TIDE or 0 for a draw; why is "four", "draw", "resign" or "leave"
local function finish(winner, why, line)
    local g = game
    if not g or g.over then return end
    g.over, g.winner, g.why, g.line = true, winner, why, line
    g.result = winner == 0 and "draw" or winner == g.me and "win" or "lose"
    stopThinking()
    tally(g.result)
    saveSolo()
    store().turn = nil
end

local function beginGame(mode, me)
    stopThinking()
    if landDrops then landDrops() end
    reveal.on, reveal.t = false, 0
    game = { mode = mode, me = me, pos = newPos(), over = false }
    return game
end

-- puts a piece on the rack for whoever is to move, and starts its fall if the window is open
local function place(col, quiet)
    local g = game
    local i, ended, side = drop(g.pos, col)
    if win and not quiet then win.Drop(i, side) end
    if ended == "win" then
        finish(side, "four", lineThrough(g.pos.cells, i, side))
    elseif ended == "draw" then
        finish(0, "draw")
    end
    return i
end

local function afterMove()
    saveSolo()
    if win then paint() end
    Games.Notify("totems")
end

-- the player's own click
function T.Play(col)
    local g = game
    if not g or not myTurn() or not canPlay(g.pos, col) then return false end
    place(col)
    if g.mode == "duel" then
        D:Move(tostring(col - 1))
        if g.over then D:Finish(g.result) else newTurn(g) end
    elseif not g.over then
        startThinking()
    end
    afterMove()
    return true
end

local function botPlays(col)
    local g = game
    stopThinking()
    if not g or g.over or g.mode ~= "bot" or sideToMove(g.pos) == g.me then return end
    if not canPlay(g.pos, col) then
        col = nil
        for k = 1, 7 do if canPlay(g.pos, ORDER[k]) then col = ORDER[k] break end end
        if not col then return end
    end
    place(col)
    afterMove()
end

function T.StartBot(level)
    level = LEVELS[tonumber(level) or 0] and tonumber(level) or 2
    if D:Active() then return false end
    if D:Session() then D:Leave() end
    local st = store()
    st.level = level
    -- take turns going first: you start the very first game
    st.botFirst = not st.botFirst
    local g = beginGame("bot", st.botFirst and EMBER or TIDE)
    g.level = level
    saveSolo()
    if win then
        win.ShowGame()
        snd.Play("chess-start")
    end
    startThinking()
    Games.Notify("totems")
    return true
end

local function resumeSolo()
    local st = store()
    local s = st.solo
    if type(s) ~= "table" or not LEVELS[tonumber(s.level) or 0] or D:Session() then st.solo = nil return false end
    local pos, ended = fromText(s.moves)
    if ended then st.solo = nil return false end
    local g = beginGame("bot", s.me == TIDE and TIDE or EMBER)
    g.level, g.pos = tonumber(s.level), pos
    return true
end

-- back to the menu, dropping whatever was on the rack
function T.Menu()
    local g = game
    if g and g.mode == "duel" and D:Session() == g.session then D:Leave() end
    stopThinking()
    if landDrops then landDrops() end
    game = nil
    saveSolo()
    if win then showLobby() end
    Games.Notify("totems")
end

-- your time ran out: a totem goes into a random open column, as an ordinary move
local function timeOut(g)
    if not myTurn() then return false end
    local open = {}
    for c = 1, COLS do if canPlay(g.pos, c) then open[#open + 1] = c end end
    if #open == 0 then return false end
    if not T.Play(open[math.random(#open)]) then return false end
    g.note = { n = g.pos.n, mine = true }
    D:Send("U", g.pos.n)
    if win then paintTurn() end
    if not (win and win:IsShown()) then FDJ.Print("Four Totems: you ran out of time, so a totem was dropped for you.") end
    return true
end
T._timeOut = function() return game ~= nil and timeOut(game) end

local function clockTick()
    local g = game
    if not timedGame(g) then stopClock() return end
    local left = turnLeft(g)
    if sideToMove(g.pos) == g.me then
        if left <= TURN_LOW and not g.warned then
            g.warned = true
            if win and win:IsShown() then snd.Play("chess-lowtime") end
        end
        if left <= 0 then timeOut(g) end
    else
        local late = left <= -TURN_GRACE
        if late ~= (g.late or false) then
            g.late = late
            if win then
                paintTurn()
                paintFooter()
            end
        end
    end
    if paintClock then paintClock() end
end
T._clockTick = clockTick
local clockTicker
startClock = function()
    if not clockTicker then clockTicker = C_Timer.NewTicker(0.25, clockTick) end
end
stopClock = function()
    if clockTicker then
        clockTicker:Cancel()
        clockTicker = nil
    end
    if paintClock then paintClock() end
end

-- the other player's time ran out long ago and nothing has come from them: take the game
function T.Claim()
    local g = game
    if not (timedGame(g) and g.late) or sideToMove(g.pos) == g.me then return false end
    D:Send("O", g.pos.n)
    finish(g.me, "time")
    D:Finish(g.result)
    if win then paint() end
    return true
end

function T.GiveUp()
    local g = game
    if not g or g.over then return end
    if g.mode == "duel" then
        if D:Session() == g.session then D:Resign() end
    else
        finish(3 - g.me, "resign")
        if win then paint() end
    end
end

function T.Again()
    local g = game
    if not g or not g.over then return end
    if g.mode == "bot" then
        T.StartBot(g.level)
    elseif D:Session() == g.session and not g.session.gone then
        if D:Rematch() then
            g.asked = true
            if win then paint() end
        end
    end
end

-- ---------------------------------------------------------------- playing a friend
local function duelGame(s)
    -- the rack that belongs to this session (made the first time we hear about it)
    if game and game.session == s then return game end
    local g = beginGame("duel", s.first and EMBER or TIDE)
    g.session, g.foe = s, s.foe
    g.turnAt = GetTime()
    store().solo = nil
    return g
end
local function openWhenCalm()
    if Games.Fighting() and Games.CombatHideOn() then
        Games.AfterCombat(function() if game and not (win and win:IsShown()) then T.Show() end end)
        return
    end
    T.Show()
end

D = Games.Duel.Make("C4", "Four Totems", {
    store = "totems",
    options = function() return "7x6" end,
    onStart = function(s, resumed)
        local g = duelGame(s)
        T.inviteNote = nil
        if not resumed then
            FDJ.Print(("Four Totems with %s has begun. %s"):format(paintName(s.foe), s.first and "You move first." or "They move first."))
            store().turn = nil
            sayTimed(g)
        end
        if win then
            win.ShowGame()
            if not resumed then snd.Play("chess-start") end
        end
        openWhenCalm()
        Games.Notify("totems")
        return g
    end,
    onMove = function(s, n, data)
        local g = duelGame(s)
        local col = tonumber(data)
        col = col and col + 1
        if g.over or sideToMove(g.pos) == g.me or not canPlay(g.pos, col) then
            -- not a move we can make: don't count it, so a fresh copy of the position can still put things right
            if s.n == n then s.n = n - 1 end
            return
        end
        place(col)
        if g.over then D:Finish(g.result) else newTurn(g) end
        if not g.over and not g.said then sayTimed(g) end
        afterMove()
        if not g.over and not (win and win:IsShown()) then
            FDJ.Print(("Four Totems: %s made a move. It's your turn."):format(paintName(s.foe)))
        end
    end,
    onMessage = function(s, sub, rest)
        local g = game
        if not (g and g.session == s) then return end
        if sub == "T" then
            if g.over then return end
            if rest == "1" then sayTimed(g, true) end
            setTimed(g)
        elseif sub == "U" then
            local n = tonumber(rest)
            if n and n == g.pos.n and not g.over then
                g.note = { n = n }
                if win then paintTurn() end
            end
        elseif sub == "O" then
            if g.over or not g.timed then return end
            finish(3 - g.me, "time")
            D:Finish(g.result)
            if win then paint() end
            if not (win and win:IsShown()) then
                FDJ.Print(("Four Totems: you ran out of time against %s."):format(paintName(s.foe)))
            end
        end
    end,
    onEnd = function(s, why, mine)
        if not (game and game.session == s) or game.over then return end
        finish(mine and (3 - game.me) or game.me, why)
        if win then paint() end
        if not mine and not (win and win:IsShown()) then
            FDJ.Print(("Four Totems: %s %s. You win!"):format(paintName(s.foe), why == "resign" and "gave up" or "left the game"))
        end
    end,
    onGone = function(s)
        if game and game.session == s and win then paint() end
    end,
    onInvite = function(_, state, name)
        T.inviteNote = state == "declined" and (shortName(name) .. " said no this time.")
            or state == "expired" and (shortName(name) .. " didn't answer.") or nil
        if game and game.over and state ~= "sent" then game.asked = nil end
        if win then
            if game then paint() else paintLobby() end
        end
    end,
    snapshot = function(s)
        if game and game.session == s then return movesText(game.pos) end
        return ""
    end,
    restore = function(s, text)
        local had = game ~= nil and game.session == s
        local g = duelGame(s)
        local pos, ended, last, who = fromText(text)
        if pos.n < g.pos.n then return end -- never go backwards
        stopThinking()
        if landDrops then landDrops() end
        local moved = pos.n ~= g.pos.n
        g.pos = pos
        if not had then
            -- back after a reload: the turn carries on from where its clock was, with a moment to settle in
            local t = store().turn
            if type(t) == "table" and tostring(t.id) == s.id and not ended then
                local gone = t.n == pos.n and math.max(0, time() - (tonumber(t.at) or time())) or 0
                g.timed = true
                newTurn(g, GetTime() - math.min(gone, TURN - TURN_LOW))
            end
        elseif not ended then
            if moved then newTurn(g) end
            if not g.said then sayTimed(g) end
        end
        if ended == "win" then
            finish(who, "four", lineThrough(pos.cells, last, who))
        elseif ended == "draw" then
            finish(0, "draw")
        end
        if g.over then D:Finish(g.result) end
        if win then paint(true) end
        Games.Notify("totems")
    end,
})
T.Duel = D

function T.Challenge(name)
    name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if name == "" then
        T.inviteNote = "Type a name, or pick someone from the lists."
        if win and not game then paintLobby() end
        return false
    end
    if D:Active() then return false end
    T.inviteNote = nil
    return D:Challenge(name)
end

-- ---------------------------------------------------------------- the window
local BOARD_W, BOARD_H = COLS * CELL, ROWS * CELL
local WIN_W, WIN_H = 520, 582
local BX, BY = 36, -122
local GRAVITY = 4200
local DISC = MEDIA .. "ft-disc"
local GLOW = "Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft"

local function discCoords(tex, kind) -- 1 ember, 2 tide, 3 ring, 4 spark
    tex:SetTexCoord((kind - 1) * 0.25, kind * 0.25, 0, 1)
end
local function cellXY(i) return (cellCol(i) - 0.5) * CELL, (cellRow(i) - 0.5) * CELL end

local function loopNeeded()
    return dropCount > 0 or sparkLive > 0 or reveal.on or ai.active
end

local function burst(x, y, tint)
    if not Games.Motion() then return end
    for _ = 1, 4 do
        local s
        for k = 1, #sparks do if sparks[k].life <= 0 then s = sparks[k] break end end
        if not s then return end
        local a, v = math.random() * 6.283, 60 + math.random() * 120
        s.x, s.y, s.vx, s.vy, s.life, s.full = x, y, math.cos(a) * v, math.sin(a) * v + 50, 0.55 + math.random() * 0.35, 0.9
        s.tex:SetVertexColor(tint[1], tint[2], tint[3])
        s.tex:Show()
        sparkLive = sparkLive + 1
    end
end

-- shows the finished game: the line, the glow on the four, the loser's totems dimmed
local function showEnding(now)
    local g = game
    if not (win and g and g.over) or g.shown then return end
    g.shown = true
    local b = win.board
    if g.line then
        local loser = 3 - g.winner
        for i, tex in pairs(b.discs) do
            if g.pos.cells[i] == loser then
                tex:SetVertexColor(0.42, 0.42, 0.44)
                if tex.SetDesaturated then tex:SetDesaturated(true) end
            end
        end
        local tint = SIDE_TINT[g.winner]
        for k = 1, 4 do
            local x, y = cellXY(g.line[k])
            local ring = b.rings[k]
            ring:ClearAllPoints()
            ring:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
            ring:Show()
            if not now then burst(x, y, tint) end
        end
        if Games.Motion() and not b.pulse:IsPlaying() then b.pulse:Play() end
        reveal.on = not now and Games.Motion()
        reveal.t = reveal.on and 0 or 1
        win.DrawLine(reveal.t)
        if not now then startLoop() end
    end
    if not now then
        if g.result == "win" then snd.Play("sf-win") elseif g.result == "lose" then snd.Play("sf-lose") else snd.Play("arc-draw") end
    end
end

local function step(dt)
    -- falling totems
    if dropCount > 0 then
        local n = dropCount
        for k = n, 1, -1 do
            local d = drops[k]
            d.v = d.v - GRAVITY * dt
            d.y = d.y + d.v * dt
            local done = false
            if d.y <= d.target then
                d.y = d.target
                if d.bounces == 0 then
                    Games.Glint(d.tex, "ivory", 48, false, true)
                    snd.Play("arc-stone")
                end
                if d.bounces < 2 and d.v < -160 and Games.Motion() then
                    d.v = -d.v * (d.bounces == 0 and 0.30 or 0.22)
                    d.bounces = d.bounces + 1
                else
                    done = true
                end
            end
            d.tex:SetPoint("CENTER", win.board.layer, "BOTTOMLEFT", d.x, d.y)
            if done then
                drops[k], drops[dropCount] = drops[dropCount], d
                dropCount = dropCount - 1
            end
        end
        if dropCount == 0 then
            if game and game.over then showEnding() end
            if paintHover then paintHover() end
        end
    end
    -- the line through the winning four grows from one end to the other
    if reveal.on then
        if reveal.t < 1 then
            reveal.t = math.min(1, reveal.t + dt / 0.35)
            win.DrawLine(reveal.t)
        end
        if reveal.t >= 1 then reveal.on = false end
    end
    if sparkLive > 0 then
        for k = 1, #sparks do
            local s = sparks[k]
            if s.life > 0 then
                s.life = s.life - dt
                if s.life <= 0 then
                    s.tex:Hide()
                    sparkLive = sparkLive - 1
                else
                    s.vy = s.vy - 260 * dt
                    s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
                    s.tex:SetPoint("CENTER", win.board.fx, "BOTTOMLEFT", s.x, s.y)
                    s.tex:SetAlpha(math.min(1, s.life * 2.5))
                end
            end
        end
    end
    -- the computer thinks a few milliseconds at a time, and never answers instantly
    if ai.active then
        ai.t = ai.t + dt
        if ai.co then
            sT0 = debugprofilestop()
            local ok, col = coroutine.resume(ai.co)
            if not ok then
                ai.co, ai.move = nil, 0
                if Addon.Report then Addon.Report(col) end
            elseif coroutine.status(ai.co) == "dead" then
                ai.co, ai.move = nil, col or 0
            end
        end
        if not ai.co and ai.t >= ai.min and dropCount == 0 then
            if ai.game == game then botPlays(ai.move) else stopThinking() end
        end
    end
    if not loopNeeded() and win.loop then win.loop:Stop() end
end
function T._step(dt)
    if not win then return end
    step(dt or 0.016)
end

local function makePlate(parent, isMine)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(218, 60)
    p.fill = Kit.Fill(p, C.field, 0.96)
    Kit.Edge(p, C.borderDim)
    p.body = CreateFrame("Frame", nil, p)
    p.body:SetAllPoints()
    p.rule = p:CreateTexture(nil, "ARTWORK")
    p.rule:SetPoint("TOPLEFT", 1, -1)
    p.rule:SetPoint("TOPRIGHT", -1, -1)
    p.rule:SetHeight(3)
    p.rule:SetColorTexture(1, 1, 1, 1)
    p.icon = p.body:CreateTexture(nil, "ARTWORK")
    p.icon:SetSize(44, 44)
    p.icon:SetPoint("LEFT", 8, -1)
    p.icon:SetTexture(DISC, nil, nil, "TRILINEAR")
    p.name = Kit.Text(p.body, 14, C.white)
    p.name:SetPoint("TOPLEFT", 60, -11)
    p.name:SetWidth(isMine and 82 or 112)
    -- the side's own spell icon, cropped so the built-in border doesn't show
    p.sideIcon = p.body:CreateTexture(nil, "ARTWORK")
    p.sideIcon:SetSize(16, 16)
    p.sideIcon:SetPoint("TOPLEFT", 60, -32)
    p.sideIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    p.sub = Kit.Text(p.body, 11, SUBTLE)
    p.sub:SetPoint("LEFT", p.sideIcon, "RIGHT", 4, 0)
    p.sub:SetWidth(100)
    p.wins = Kit.Text(p.body, 20, C.white, "RIGHT")
    p.wins:SetPoint("TOPRIGHT", -10, -9)
    p.winsLabel = Kit.Text(p.body, 11, SUBTLE, "RIGHT")
    p.winsLabel:SetPoint("TOPRIGHT", -10, -34)
    p.winsLabel:SetText("WINS")
    if isMine then
        p.you = Games.Chip(p.body, 30, 15)
        p.you.text:SetText("YOU")
        Kit.SetFont(p.you.text, 11)
        p.you:SetSize(34, 16)
        p.you:SetPoint("LEFT", p.name, "RIGHT", 2, 0)
    end
    -- the turn cues: a gold edge, and a chip that hangs from the plate's lower edge
    p.gold = {}
    for i = 1, 4 do
        local t = p:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        t:Hide()
        p.gold[i] = t
    end
    p.gold[1]:SetPoint("TOPLEFT") p.gold[1]:SetPoint("TOPRIGHT") p.gold[1]:SetHeight(2)
    p.gold[2]:SetPoint("BOTTOMLEFT") p.gold[2]:SetPoint("BOTTOMRIGHT") p.gold[2]:SetHeight(2)
    p.gold[3]:SetPoint("TOPLEFT") p.gold[3]:SetPoint("BOTTOMLEFT") p.gold[3]:SetWidth(2)
    p.gold[4]:SetPoint("TOPRIGHT") p.gold[4]:SetPoint("BOTTOMRIGHT") p.gold[4]:SetWidth(2)
    p.chip = Games.Chip(p, 104, 18)
    p.chip:SetPoint("TOP", p, "BOTTOM", 0, 6)
    p.chip:SetFrameLevel(p:GetFrameLevel() + 4)
    p.chip:SetEdge(GOLD[1], GOLD[2], GOLD[3], 1)
    p.chip:SetFill(0.04, 0.04, 0.05, 1)
    p.chip.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    p.chip:Hide()
    -- the time left this turn, along the foot of the plate
    p.timeTrack = p:CreateTexture(nil, "ARTWORK", nil, 1)
    p.timeTrack:SetPoint("BOTTOMLEFT", 2, 3)
    p.timeTrack:SetPoint("BOTTOMRIGHT", -2, 3)
    p.timeTrack:SetHeight(4)
    p.timeTrack:SetColorTexture(0, 0, 0, 0.6)
    p.timeTrack:Hide()
    p.time = p:CreateTexture(nil, "ARTWORK", nil, 2)
    p.time:SetPoint("BOTTOMLEFT", 2, 3)
    p.time:SetHeight(4)
    p.time:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    p.time:Hide()
    p.glow = p.chip:CreateAnimationGroup()
    local fade = p.glow:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.55)
    fade:SetDuration(0.7)
    if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
    p.glow:SetLooping("BOUNCE")
    function p:Set(label, side, wins, tint)
        if self.label ~= label then self.label = label self.name:SetText(label) end
        if self.side ~= side then
            self.side = side
            discCoords(self.icon, side)
            self.sideIcon:SetTexture(SIDE_ICON[side])
            self.sub:SetText(SIDE_NAME[side])
        end
        if self.winCount ~= wins then self.winCount = wins self.wins:SetText(tostring(wins)) end
        self.rule:SetVertexColor(tint[1], tint[2], tint[3], 1)
    end
    -- cue: nil (resting), or the text for the chip; lit = gold edge; dim = fade the contents a little;
    -- clock = the time left as text, written after the cue; hot = time is nearly up
    function p:Cue(text, lit, dim, pulse, clock, hot)
        for i = 1, 4 do self.gold[i]:SetShown(lit and true or false) end
        self.body:SetAlpha(dim and 0.7 or 1)
        if text then
            if clock then text = text .. "   " .. clock end
            if self.cue ~= text then
                self.cue = text
                self.chip.text:SetText(text)
                self.chip:SetWidth(math.max(104, math.ceil((self.chip.text:GetStringWidth() or 0) + 22)))
            end
            hot = hot and true or false
            if self.hot ~= hot then
                self.hot = hot
                local c = hot and SOFT_RED or GOLD
                self.chip:SetEdge(c[1], c[2], c[3], 1)
                self.chip.text:SetTextColor(c[1], c[2], c[3])
            end
            self.chip:Show()
        else
            self.cue = nil
            self.chip:Hide()
        end
        if pulse and text then
            if Games.Motion() and not self.glow:IsPlaying() then self.glow:Play() end
        elseif self.glow:IsPlaying() then
            self.glow:Stop()
        end
    end
    -- frac of the turn left (nil hides the bar)
    function p:Time(frac, hot)
        if not frac then
            if self.timeW then
                self.timeW = nil
                self.time:Hide()
                self.timeTrack:Hide()
            end
            return
        end
        local w = math.floor(214 * math.max(0, math.min(1, frac)) + 0.5)
        if self.timeW ~= w then
            if not self.timeW then self.timeTrack:Show() end
            self.timeW = w
            self.time:SetShown(w > 0)
            if w > 0 then self.time:SetWidth(w) end
        end
        hot = hot and true or false
        if self.timeHot ~= hot then
            self.timeHot = hot
            local c = hot and SOFT_RED or GOLD
            self.time:SetColorTexture(c[1], c[2], c[3], 1)
        end
    end
    return p
end

local function build()
    local f = Kit.Window("FojjiCoreTotems", "Four Totems", WIN_W, WIN_H)
    win = f
    Games.Dress(f, "totems")
    snd.frame = f
    -- Ending goes back to the menu, the same as the Menu button. Against the computer the game is
    -- simply dropped; against a friend it is a forfeit and they are told, as when you leave.
    Games.HeaderTools(f, { sound = "totems", endGame = {
        active = function() return game ~= nil and not game.over end,
        finish = function() T.Menu() end,
        ask = function()
            local g = game
            if g.mode == "duel" then return ("Leave your game with %s? You'll forfeit."):format(shortName(g.foe)) end
            return g.pos.n >= 2 and ("End this game against %s?"):format(foeLabel(g)) or nil
        end,
        tip = function()
            return game and game.mode == "duel" and "Leave this game. You'll forfeit." or "Stop this game and go back to the menu."
        end,
    }, help = {
        "Line up four of your totems to win.",
        "Click a column to drop a totem.",
        "Any direction counts, even diagonal.",
        "The Searing Totem always goes first.",
        "Against a friend, each turn has 60 seconds.",
    } })

    -- the two players
    f.mine = makePlate(f, true)
    f.mine:SetPoint("TOPLEFT", BX, -46)
    f.theirs = makePlate(f, false)
    f.theirs:SetPoint("TOPRIGHT", -BX, -46)

    -- the menu heading takes the plates' place while no game is on
    f.banner = CreateFrame("Frame", nil, f)
    f.banner:SetSize(BOARD_W, 60)
    f.banner:SetPoint("TOPLEFT", BX, -46)
    Games.Panel(f.banner, "dark")
    local bi = f.banner:CreateTexture(nil, "ARTWORK")
    bi:SetSize(40, 40)
    bi:SetPoint("LEFT", 12, 0)
    bi:SetTexture(DISC, nil, nil, "TRILINEAR")
    discCoords(bi, EMBER)
    local bi2 = f.banner:CreateTexture(nil, "ARTWORK", nil, 1)
    bi2:SetSize(40, 40)
    bi2:SetPoint("LEFT", 36, 0)
    bi2:SetTexture(DISC, nil, nil, "TRILINEAR")
    discCoords(bi2, TIDE)
    local bt = Kit.Text(f.banner, 16, C.white)
    bt:SetPoint("TOPLEFT", 90, -12)
    bt:SetText("Line up four totems")
    local bs = Kit.Text(f.banner, 12, SUBTLE)
    bs:SetPoint("TOPLEFT", 90, -34)
    bs:SetText("Take turns. Four in a row wins.")

    -- the rack: a dark back, the totems, then the carved front with its holes on top
    local b = CreateFrame("Frame", nil, f)
    b:SetSize(BOARD_W, BOARD_H)
    b:SetPoint("TOPLEFT", BX, BY)
    f.board = b
    local back = b:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.045, 0.032, 0.026, 0.96)
    b.layer = CreateFrame("Frame", nil, b)
    b.layer:SetAllPoints()
    b.layer:SetFrameLevel(b:GetFrameLevel() + 1)
    if b.layer.SetClipsChildren then b.layer:SetClipsChildren(true) end
    b.discs = {}
    b.ghost = b.layer:CreateTexture(nil, "ARTWORK", nil, 1)
    b.ghost:SetSize(CELL, CELL)
    b.ghost:SetTexture(DISC, nil, nil, "TRILINEAR")
    b.ghost:SetAlpha(0.42)
    b.ghost:Hide()
    b.rack = CreateFrame("Frame", nil, b)
    b.rack:SetAllPoints()
    b.rack:SetFrameLevel(b:GetFrameLevel() + 3)
    local front = b.rack:CreateTexture(nil, "ARTWORK")
    front:SetAllPoints()
    front:SetTexture(MEDIA .. "ft-bronze", nil, nil, "TRILINEAR")
    front:SetTexCoord(0, BOARD_W / 512, 0, BOARD_H / 512)
    local th = Games.Themes.totems.accent
    for i = 1, 4 do
        local t = b.rack:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(th[1], th[2], th[3], 0.8)
        if i == 1 then t:SetPoint("TOPLEFT", -1, 1) t:SetPoint("TOPRIGHT", 1, 1) Addon.UIKit.PixelLine(t)
        elseif i == 2 then t:SetPoint("BOTTOMLEFT", -1, -1) t:SetPoint("BOTTOMRIGHT", 1, -1) Addon.UIKit.PixelLine(t)
        elseif i == 3 then t:SetPoint("TOPLEFT", -1, 1) t:SetPoint("BOTTOMLEFT", -1, -1) Addon.UIKit.PixelLine(t, true)
        else t:SetPoint("TOPRIGHT", 1, 1) t:SetPoint("BOTTOMRIGHT", 1, -1) Addon.UIKit.PixelLine(t, true) end
    end
    -- above the rack: the light on the chosen column, the winning line, its glow and sparks
    b.fx = CreateFrame("Frame", nil, b)
    b.fx:SetAllPoints()
    b.fx:SetFrameLevel(b:GetFrameLevel() + 5)
    b.colGlow = b.fx:CreateTexture(nil, "BACKGROUND")
    b.colGlow:SetSize(CELL, BOARD_H)
    b.colGlow:SetColorTexture(1, 0.80, 0.45, 0.13)
    b.colGlow:SetBlendMode("ADD")
    b.colGlow:Hide()
    b.ringHost = CreateFrame("Frame", nil, b.fx)
    b.ringHost:SetAllPoints()
    b.rings = {}
    for k = 1, 4 do
        local ring = b.ringHost:CreateTexture(nil, "ARTWORK", nil, 2)
        ring:SetSize(CELL + 6, CELL + 6)
        ring:SetTexture(DISC, nil, nil, "TRILINEAR")
        discCoords(ring, 3)
        ring:SetBlendMode("ADD")
        ring:SetVertexColor(1, 0.88, 0.45)
        ring:Hide()
        b.rings[k] = ring
    end
    b.pulse = b.ringHost:CreateAnimationGroup()
    local pa = b.pulse:CreateAnimation("Alpha")
    pa:SetFromAlpha(1)
    pa:SetToAlpha(0.6)
    pa:SetDuration(0.55)
    if pa.SetSmoothing then pa:SetSmoothing("IN_OUT") end
    b.pulse:SetLooping("BOUNCE")
    if b.fx.CreateLine then
        b.lineGlow = b.fx:CreateLine(nil, "ARTWORK", nil, 3)
        b.lineGlow:SetColorTexture(1, 0.70, 0.25, 0.45)
        b.lineGlow:SetThickness(13)
        b.lineGlow:Hide()
        b.line = b.fx:CreateLine(nil, "ARTWORK", nil, 4)
        b.line:SetColorTexture(1, 0.95, 0.72, 0.95)
        b.line:SetThickness(5)
        b.line:Hide()
    end
    for k = 1, 16 do
        local t = b.fx:CreateTexture(nil, "OVERLAY")
        t:SetSize(22, 22)
        t:SetTexture(DISC, nil, nil, "TRILINEAR")
        discCoords(t, 4)
        t:SetBlendMode("ADD")
        t:Hide()
        sparks[k] = { tex = t, life = 0, x = 0, y = 0, vx = 0, vy = 0 }
    end
    -- one tall button per column
    b.cols = {}
    for c = 1, COLS do
        local col = CreateFrame("Button", nil, b.fx)
        col:SetSize(CELL, BOARD_H)
        col:SetPoint("BOTTOMLEFT", (c - 1) * CELL, 0)
        col:SetFrameLevel(b:GetFrameLevel() + 6)
        col:SetScript("OnEnter", function() hoverCol = c paintHover() end)
        col:SetScript("OnLeave", function() if hoverCol == c then hoverCol = nil paintHover() end end)
        col:SetScript("OnClick", function() T.Play(c) end)
        b.cols[c] = col
    end

    function f.DrawLine(t)
        local g = game
        if not (b.line and g and g.line) then return end
        local x1, y1 = cellXY(g.line[1])
        local x2, y2 = cellXY(g.line[4])
        local ex, ey = x1 + (x2 - x1) * t, y1 + (y2 - y1) * t
        local on = t > 0.02
        b.lineGlow:SetStartPoint("BOTTOMLEFT", b.fx, x1, y1)
        b.lineGlow:SetEndPoint("BOTTOMLEFT", b.fx, ex, ey)
        b.lineGlow:SetShown(on)
        b.line:SetStartPoint("BOTTOMLEFT", b.fx, x1, y1)
        b.line:SetEndPoint("BOTTOMLEFT", b.fx, ex, ey)
        b.line:SetShown(on)
    end

    local function discAt(i)
        local tex = b.discs[i]
        if not tex then
            tex = b.layer:CreateTexture(nil, "ARTWORK", nil, 2)
            tex:SetSize(CELL, CELL)
            tex:SetTexture(DISC, nil, nil, "TRILINEAR")
            b.discs[i] = tex
        end
        return tex
    end
    local function setDisc(i, side)
        local tex = discAt(i)
        discCoords(tex, side)
        tex:SetVertexColor(1, 1, 1)
        if tex.SetDesaturated then tex:SetDesaturated(false) end
        local x, y = cellXY(i)
        tex:ClearAllPoints()
        tex:SetPoint("CENTER", b.layer, "BOTTOMLEFT", x, y)
        tex:Show()
        return tex, x, y
    end
    -- a totem falls into cell i
    function f.Drop(i, side)
        local tex, x, y = setDisc(i, side)
        if not f:IsShown() then return end
        dropCount = dropCount + 1
        local d = drops[dropCount]
        if not d then d = {} drops[dropCount] = d end
        local startY = Games.Motion() and BOARD_H + CELL * 0.5 or y
        d.tex, d.x, d.target, d.y, d.v, d.bounces = tex, x, y, startY, -120, 0
        tex:ClearAllPoints()
        tex:SetPoint("CENTER", b.layer, "BOTTOMLEFT", x, d.y)
        startLoop()
    end
    -- everything still in the air lands at once
    landDrops = function()
        for k = 1, dropCount do
            local d = drops[k]
            d.tex:ClearAllPoints()
            d.tex:SetPoint("CENTER", b.layer, "BOTTOMLEFT", d.x, d.target)
        end
        dropCount = 0
        for k = 1, #sparks do sparks[k].life = 0 sparks[k].tex:Hide() end
        sparkLive = 0
    end
    paintBoard = function()
        landDrops()
        for _, tex in pairs(b.discs) do tex:Hide() end
        for k = 1, 4 do b.rings[k]:Hide() end
        if b.pulse:IsPlaying() then b.pulse:Stop() end
        if b.line then b.line:Hide() b.lineGlow:Hide() end
        reveal.on = false
        local g = game
        if not g then return end
        g.shown = nil
        for c = 1, COLS do
            for r = 1, g.pos.h[c] do
                local i = cellIndex(c, r)
                setDisc(i, g.pos.cells[i])
            end
        end
        if g.over then showEnding(true) end
    end
    -- Trace the drop lane through open slots. A connected four lights up before committing.
    local route, link = {}, {}
    for i = 1, ROWS - 1 do
        local t = b.layer:CreateTexture(nil, "ARTWORK")
        t:SetTexture(GLOW)
        t:SetSize(16, 16)
        t:SetVertexColor(.87, .91, 1, .75)
        t:Hide()
        route[i] = t
    end
    for i = 1, 4 do
        local ring = b.fx:CreateTexture(nil, "ARTWORK")
        ring:SetSize(CELL, CELL)
        ring:SetTexture(DISC, nil, nil, "TRILINEAR")
        discCoords(ring, 3)
        ring:SetVertexColor(1, .85, .35, .9)
        ring:Hide()
        link[i] = ring
    end
    b.landing = link
    b.recent = b.fx:CreateTexture(nil, "ARTWORK")
    b.recent:SetSize(CELL - 8, CELL - 8)
    b.recent:SetTexture(MEDIA .. "board-reticle", nil, nil, "TRILINEAR")
    b.recent:SetVertexColor(1, .87, .59, .74)
    b.recent:Hide()
    paintHover = function()
        local g = game
        for _, dot in ipairs(route) do dot:Hide() end
        for _, ring in ipairs(link) do ring:Hide() end
        if g and not g.over and not f.lobby:IsShown() and dropCount == 0 and g.pos.n > 0 then
            local last = g.pos.moves[g.pos.n]
            local x, y = cellXY(cellIndex(last, g.pos.h[last]))
            b.recent:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
            b.recent:Show()
        else
            b.recent:Hide()
        end
        local c = hoverCol
        if c and g and myTurn() and canPlay(g.pos, c) and not f.lobby:IsShown() then
            local row = g.pos.h[c] + 1
            local id = cellIndex(c, row)
            local x, y = cellXY(id)
            if dropCount == 0 then
                for k = 1, ROWS - row do
                    local dot = route[k]
                    dot:SetPoint("CENTER", b.layer, "BOTTOMLEFT", x, y + k * CELL)
                    dot:Show()
                end
                local line = lineThrough(g.pos.cells, id, g.me)
                if line then
                    b.recent:Hide()
                    for i, slot in ipairs(line) do
                        local tx, ty = cellXY(slot)
                        link[i]:SetPoint("CENTER", b.fx, "BOTTOMLEFT", tx, ty)
                        link[i]:Show()
                    end
                end
            end
            b.colGlow:ClearAllPoints()
            b.colGlow:SetPoint("BOTTOMLEFT", (c - 1) * CELL, 0)
            b.colGlow:Show()
            if b.ghostSide ~= g.me then b.ghostSide = g.me discCoords(b.ghost, g.me) end
            b.ghost:ClearAllPoints()
            b.ghost:SetPoint("CENTER", b.layer, "BOTTOMLEFT", x, y)
            b.ghost:Show()
        else
            b.colGlow:Hide()
            b.ghost:Hide()
        end
    end

    -- the line under the rack that says what is going on
    f.status = CreateFrame("Frame", nil, f)
    f.status:SetSize(BOARD_W, 28)
    f.status:SetPoint("TOPLEFT", BX, BY - BOARD_H - 6)
    Games.Panel(f.status, "dark")
    f.status.text = Kit.Text(f.status, 13, C.white, "CENTER")
    f.status.text:SetPoint("LEFT", 8, 0)
    f.status.text:SetPoint("RIGHT", -8, 0)
    setStatus = function(text, tone, pop)
        local s = f.status
        if s.shown ~= text then
            s.shown = text
            s.text:SetText(text or "")
            if pop then Games.Pop(s.text, 1.12, 0.22) end
        end
        tone = tone or C.white
        if s.tone ~= tone then s.tone = tone s.text:SetTextColor(tone[1], tone[2], tone[3]) end
    end

    f.menuButton = Kit.Button(f, "Menu", 96, 24, function()
        local g = game
        if g and g.mode == "duel" and not g.over then
            Kit.Confirm(("Leave your game with %s? You'll forfeit."):format(shortName(g.foe)), T.Menu)
        else
            T.Menu()
        end
    end)
    f.menuButton:SetPoint("BOTTOMLEFT", BX, 10)
    f.mainButton = Kit.Button(f, "Play again", 124, 24, function() T.Again() end, "primary")
    f.mainButton:SetPoint("BOTTOMRIGHT", -BX, 10)
    f.giveUp = Kit.Button(f, "Give up", 96, 24, function()
        local g = game
        if not g or g.over then return end
        if g.pos.n < 2 and g.mode == "bot" then T.GiveUp() return end
        Kit.Confirm(("Give up this game against %s?"):format(foeLabel(g)), T.GiveUp)
    end)
    f.giveUp:SetPoint("BOTTOMRIGHT", -BX, 10)
    f.claim = Kit.Button(f, "Claim win", 124, 24, function() T.Claim() end, "primary")
    f.claim:SetPoint("BOTTOM", 0, 10)
    f.claim:Hide()

    -- the menu: over the rack, which stays visible underneath
    local lobby = CreateFrame("Frame", nil, f)
    lobby:SetAllPoints(b)
    lobby:SetFrameLevel(b:GetFrameLevel() + 10)
    lobby:EnableMouse(true)
    local shade = lobby:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.55)
    f.lobby = lobby
    local card = CreateFrame("Frame", nil, lobby)
    card:SetSize(404, 318)
    card:SetPoint("CENTER")
    Games.Panel(card)
    lobby.card = card
    local function caption(text, y)
        local t = Kit.Text(card, 11, SUBTLE)
        t:SetPoint("TOPLEFT", 16, y)
        t:SetText(text)
        return t
    end
    local function rule(y)
        local t = card:CreateTexture(nil, "ARTWORK")
        t:SetPoint("TOPLEFT", 16, y)
        t:SetPoint("TOPRIGHT", -16, y)
        Addon.UIKit.PixelLine(t)
        t:SetColorTexture(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
    end
    caption("PLAY THE COMPUTER", -14)
    lobby.level = Kit.Segmented(card, { { 1, LEVELS[1].name }, { 2, LEVELS[2].name }, { 3, LEVELS[3].name } }, function(k)
        store().level = k
        paintLobby()
    end)
    lobby.level:SetSize(252, 26)
    lobby.level:SetPoint("TOPLEFT", 16, -32)
    lobby.level:Layout()
    lobby.play = Kit.Button(card, "Play", 112, 26, function() T.StartBot(lobby.level.value) end, "primary")
    lobby.play:SetPoint("TOPRIGHT", -16, -32)
    lobby.levelNote = Kit.Text(card, 12, C.text)
    lobby.levelNote:SetPoint("TOPLEFT", 16, -66)
    lobby.levelNote:SetWidth(372)
    lobby.levelRecord = Kit.Text(card, 11, SUBTLE)
    lobby.levelRecord:SetPoint("TOPLEFT", 16, -84)
    lobby.levelRecord:SetWidth(372)
    rule(-106)
    caption("PLAY A FRIEND", -118)
    lobby.name = Kit.Input(card, 252, 26, "Their name", nil, function() T.Challenge(lobby.name:GetText()) end)
    lobby.name:SetPoint("TOPLEFT", 16, -136)
    lobby.challenge = Kit.Button(card, "Challenge", 112, 26, function()
        if waitingOn() then D:Cancel() else T.Challenge(lobby.name:GetText()) end
    end)
    lobby.challenge:SetPoint("TOPRIGHT", -16, -136)
    lobby.people = Games.PeopleRow(card, function(n) lobby.name:SetText(n or "") end, function() return D:Recent() end)
    lobby.people:SetPoint("TOPLEFT", 16, -170)
    lobby.note = Kit.Text(card, 11, SUBTLE)
    lobby.note:SetPoint("TOPLEFT", 16, -200)
    lobby.note:SetWidth(372)
    rule(-224)
    caption("YOUR RECORD", -236)
    lobby.record = Kit.Text(card, 13, C.white)
    lobby.record:SetPoint("TOPLEFT", 16, -254)
    lobby.record:SetWidth(372)
    lobby.recordFriends = Kit.Text(card, 11, SUBTLE)
    lobby.recordFriends:SetPoint("TOPLEFT", 16, -276)
    lobby.recordFriends:SetWidth(372)

    function f.ShowGame()
        if game then paint(true) end
    end
    local loop = Games.Loop(f, step)
    startLoop = function()
        if f:IsShown() and loopNeeded() then loop:Start() end
    end
    f:HookScript("OnShow", function()
        if game then paint(true) else showLobby() end
        startLoop()
    end)
    f:HookScript("OnHide", function()
        -- nothing keeps moving behind a closed window: pieces land, and a game the computer was
        -- thinking about carries on the next time the window opens
        landDrops()
        hoverCol = nil
        if game and game.over then showEnding(true) end
        loop:Stop()
    end)
    Games.Window(f, "totems")
    return f
end

paintLobby = function()
    local f = win
    if not f then return end
    local lobby = f.lobby
    local st = store()
    local level = LEVELS[tonumber(st.level) or 0] and st.level or 2
    if lobby.level.value ~= level then lobby.level:Select(level, true) end
    local r = botRecord(level)
    lobby.levelNote:SetText(LEVELS[level].blurb)
    if r.w + r.l + r.d == 0 then
        lobby.levelRecord:SetText("You haven't played " .. LEVELS[level].name .. " yet.")
    else
        lobby.levelRecord:SetText(("Against %s you have won %d, lost %d and drawn %d."):format(LEVELS[level].name, r.w, r.l, r.d))
    end
    local waiting = waitingOn()
    if waiting then
        lobby.note:SetText("Waiting for " .. paintName(waiting) .. " to answer...")
        lobby.challenge:SetLabel("Cancel")
    else
        lobby.note:SetText(T.inviteNote or "Pick a friend from your group or guild.")
        lobby.challenge:SetLabel("Challenge")
    end
    lobby.challenge:SetWidth(112)
    lobby.record:SetText(("Won %d  |cffaeb3bc·|r  Lost %d  |cffaeb3bc·|r  Drawn %d"):format(st.w, st.l, st.d))
    local best, bestName
    for _, v in pairs(st.vs) do
        local total = (v.w or 0) + (v.l or 0) + (v.d or 0)
        if v.name and (not best or total > best) then best, bestName = total, v end
    end
    if bestName then
        lobby.recordFriends:SetText(("Most played friend: %s, %d won and %d lost."):format(paintName(bestName.name), bestName.w or 0, bestName.l or 0))
    else
        lobby.recordFriends:SetText("")
    end
end

showLobby = function()
    local f = win
    if not f then return end
    if not game and resumeSolo() then
        f.ShowGame()
        if sideToMove(game.pos) ~= game.me then startThinking() end
        return
    end
    f.lobby:Show()
    f.banner:Show()
    f.mine:Hide()
    f.theirs:Hide()
    f.menuButton:Hide()
    f.mainButton:Hide()
    f.giveUp:Hide()
    f.claim:Hide()
    f.mine:Time(nil)
    f.theirs:Time(nil)
    paintBoard()
    paintHover()
    setStatus("Pick an opponent to begin.", SUBTLE)
    paintLobby()
end

paintTurn = function()
    local f, g = win, game
    if not (f and g) then return end
    local foe = foeLabel(g)
    if g.over then
        local iWon, draw = g.result == "win", g.result == "draw"
        f.mine:Cue(iWon and "WINNER" or nil, iWon, not iWon and not draw, false)
        f.theirs:Cue(not iWon and not draw and "WINNER" or nil, not iWon and not draw, iWon, false)
        local foeText = g.mode == "duel" and paintName(g.foe) or foe
        if draw then
            setStatus("The spirits call it even.", C.white, true)
        elseif g.why == "four" then
            if iWon then setStatus("Four in a row. You win!", GOLD, true) else setStatus(foeText .. " lined up four. You lose this one.", SOFT_RED, true) end
        elseif g.why == "resign" then
            if iWon then setStatus(foeText .. " gave up. You win!", GOLD, true) else setStatus("You gave up this game.", SOFT_RED, true) end
        elseif g.why == "time" then
            if iWon then setStatus(foeText .. " ran out of time. You win!", GOLD, true) else setStatus("You ran out of time.", SOFT_RED, true) end
        else
            if iWon then setStatus(foeText .. " left the game. You win!", GOLD, true) else setStatus("You left the game.", SOFT_RED, true) end
        end
        if g.mode == "duel" then
            if g.session.gone then
                setStatus((f.status.shown or "") .. "  They've gone.", f.status.tone)
            elseif g.asked and waitingOn() then
                setStatus("Asked " .. paintName(g.foe) .. " for a rematch...", C.white)
            elseif T.inviteNote and g.session == D:Session() then
                setStatus(T.inviteNote, SUBTLE)
            end
        end
        return
    end
    local mine = sideToMove(g.pos) == g.me
    -- the clock on the chip of whoever is to move
    local clock, hot
    if timedGame(g) then
        local secs = math.max(0, math.ceil(turnLeft(g)))
        clock, hot = CLOCK[secs] or CLOCK[TURN], secs <= TURN_LOW
        f.clockSecs = secs
    else
        f.clockSecs = nil
    end
    local note = g.note and g.note.n == g.pos.n and g.note or nil
    if mine then
        f.mine:Cue("YOUR TURN", true, false, true, clock, hot)
        f.theirs:Cue(nil, false, true, false)
        if note and not note.mine then
            setStatus(paintName(g.foe) .. " ran out of time. Your turn.", GOLD)
        else
            setStatus("Your turn. Pick a column.", GOLD)
        end
    else
        f.mine:Cue(nil, false, true, false)
        if g.mode == "bot" then
            f.theirs:Cue("THINKING", true, false, true)
            setStatus(foe .. " is thinking...", C.white)
        else
            f.theirs:Cue("THEIR TURN", true, false, true, clock, hot)
            if g.late and clock then
                setStatus(paintName(g.foe) .. " is out of time.", C.white)
            elseif note and note.mine then
                setStatus("Out of time. A totem was dropped for you.", SOFT_RED)
            else
                setStatus("Waiting for " .. paintName(g.foe) .. " to move.", C.white)
            end
        end
    end
end

-- the bar under the plate drains every tick; the chip is rewritten once a second
paintClock = function()
    local f, g = win, game
    if not (f and f:IsShown()) then return end
    if not timedGame(g) then
        f.mine:Time(nil)
        f.theirs:Time(nil)
        if f.clockSecs then
            f.clockSecs = nil
            if g then paintTurn() end
        end
        return
    end
    local left = turnLeft(g)
    local mine = sideToMove(g.pos) == g.me
    local frac, hot = left / TURN, left <= TURN_LOW
    f.mine:Time(mine and frac or nil, hot)
    f.theirs:Time(not mine and frac or nil, hot)
    if f.clockSecs ~= math.max(0, math.ceil(left)) then paintTurn() end
end

paintFooter = function()
    local f, g = win, game
    if not (f and g) then return end
    f.menuButton:Show()
    f.giveUp:SetShown(not g.over)
    f.claim:SetShown(timedGame(g) and g.late == true and sideToMove(g.pos) ~= g.me)
    local again = g.over and (g.mode == "bot" or (g.session == D:Session() and not g.session.gone and not (g.asked and waitingOn())))
    f.mainButton:SetShown(again and true or false)
    if again then
        local label = g.mode == "bot" and "Play again" or "Rematch"
        if f.mainLabel ~= label then f.mainLabel = label f.mainButton:SetLabel(label) f.mainButton:SetWidth(124) end
    end
end

-- repaints everything for the game in progress; full = rebuild the rack too (no falling pieces)
paint = function(full)
    local f, g = win, game
    if not (f and g) then return end
    f.lobby:Hide()
    f.banner:Hide()
    f.mine:Show()
    f.theirs:Show()
    local myTint, foeTint = { 1, 1, 1 }, { 1, 1, 1 }
    local me = UnitName("player") or "You"
    local myHex = Games.ClassHex(me, true)
    local mr, mg, mb = tonumber(myHex:sub(1, 2), 16), tonumber(myHex:sub(3, 4), 16), tonumber(myHex:sub(5, 6), 16)
    if mr then myTint = { mr / 255, mg / 255, mb / 255 } end
    local rec
    if g.mode == "bot" then
        rec = botRecord(g.level)
        foeTint = Games.Themes.totems.accent
        f.theirs:Set(LEVELS[g.level].name, 3 - g.me, rec.l, foeTint)
    else
        rec = foeRecord(g.foe)
        local hex = Games.ClassHex(shortName(g.foe), true)
        local r, gg, bb = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
        if r then foeTint = { r / 255, gg / 255, bb / 255 } end
        f.theirs:Set(paintName(g.foe), 3 - g.me, rec.l, foeTint)
    end
    f.mine:Set("|cff" .. myHex .. me .. "|r", g.me, rec.w, myTint)
    if full then paintBoard() end
    if g.over and dropCount == 0 then showEnding() end
    paintTurn()
    paintFooter()
    paintHover()
    paintClock()
end

function T.Show(name)
    local f = win or build()
    if not f:IsShown() then
        f:Show()
    elseif game then
        paint(true)
    else
        showLobby()
    end
    if name and not game and f.lobby.name then
        f.lobby.name:SetText(name)
        if not waitingOn() then T.Challenge(name) end
    end
    if f.Raise then f:Raise() end
end
function T.Toggle(name)
    if win and win:IsShown() and not name then win:Hide() else T.Show(name) end
end
function T.IsOpen() return win ~= nil and win:IsShown() end

-- test hooks
function T._state()
    return { game = game, ai = ai, drops = dropCount, sparks = sparkLive, reveal = reveal, win = win, clock = clockTicker ~= nil,
        loop = win and win.loop and win.loop:On() or false, invite = waitingOn() }
end

-- ---------------------------------------------------------------- the games menu
Games.Register({
    key = "totems", name = "Four Totems", category = "party", order = 30, players = "1-2",
    desc = "Drop totems and line up four before your rival does.",
    cover = "cover-totems", theme = "totems",
    slash = { "totems", "totem", "four" },
    draw = function(tile)
        if tile.ftDone then return end
        tile.ftDone = true
        local a = tile:CreateTexture(nil, "ARTWORK", nil, 1)
        a:SetSize(26, 26)
        a:SetPoint("CENTER", -6, 5)
        a:SetTexture(DISC, nil, nil, "TRILINEAR")
        discCoords(a, EMBER)
        local b = tile:CreateTexture(nil, "ARTWORK", nil, 2)
        b:SetSize(26, 26)
        b:SetPoint("CENTER", 6, -5)
        b:SetTexture(DISC, nil, nil, "TRILINEAR")
        discCoords(b, TIDE)
    end,
    open = function(arg) T.Toggle(arg) end,
    isOpen = function() return T.IsOpen() end,
    status = function()
        local out = {}
        local st = FojjiCoreDB and FojjiCoreDB.totems
        if st and (st.w or 0) + (st.l or 0) + (st.d or 0) > 0 then
            out.stat = ("Won %d, lost %d"):format(st.w or 0, st.l or 0)
        end
        if game and game.mode == "duel" and not game.over then
            if myTurn() then out.badge, out.badgeText = "turn", "Your turn" else out.badge, out.badgeText = "live", "Their turn" end
        end
        return out
    end,
})
