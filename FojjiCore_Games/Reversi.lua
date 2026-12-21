local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not (FDJ and Games.Register and Games.Duel) then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media

-- Light and Shadow: a disc-flipping game on an 8 by 8 board. Shadow always moves first.
-- Play a friend over whispers (Games.Duel, kind "LS") or the computer at three strengths.
-- Nothing here runs until the window is opened or a friend's message arrives.
local T = {}
Games.Reversi = T

local SIZE, CELL = 8, 52
local LIGHT, SHADOW = 1, 2
local SIDE_NAME = { "Light", "Shadow" }
local LEVELS = {
    { key = 1, name = "Acolyte", blurb = "Easygoing. Makes mistakes." },
    { key = 2, name = "Exarch", blurb = "A fair fight." },
    { key = 3, name = "Prophet", blurb = "Thinks far ahead. Tough." },
}
local SUBTLE = { 0.68, 0.70, 0.74 } -- #AEB3BC, the darkest we go for secondary text
local GOLD, SOFT_RED = Games.Gold or { 1, 0.82, 0.2 }, Games.SoftRed or { 1, 0.48, 0.42 }
local SIDE_TINT = { { 1.00, 0.86, 0.45 }, { 0.72, 0.50, 1.00 } }
local floor, abs, min, max = math.floor, math.abs, math.min, math.max

Games.Themes.reversi = Games.Themes.reversi or { accent = { 0.98, 0.80, 0.38 }, head = { 0.07, 0.04, 0.11 } }

-- ---------------------------------------------------------------- the board (rules)
-- Cells live in a padded 10 x 10 grid so walks along a line never need bounds tests:
-- index = row * 10 + col + 1 with col and row 1..8 (row 1 is the bottom); the edge holds 9.
local DIRS = { 1, -1, 10, -10, 11, -11, 9, -9 }
local function cellIndex(col, row) return row * 10 + col + 1 end
local function cellCol(i) return (i - 1) % 10 end
local function cellRow(i) return floor((i - 1) / 10) end
local function onBoard(i)
    if type(i) ~= "number" or i ~= floor(i) or i < 12 or i > 89 then return false end
    local c = (i - 1) % 10
    return c >= 1 and c <= 8
end

-- the discs that a disc of this side at empty cell i would turn over, written into buf; returns how many
local function gather(b, i, me, buf)
    local opp, n = 3 - me, 0
    for k = 1, 8 do
        local d = DIRS[k]
        local j = i + d
        if b[j] == opp then
            j = j + d
            while b[j] == opp do j = j + d end
            if b[j] == me then
                j = j - d
                while j ~= i do
                    n = n + 1
                    buf[n] = j
                    j = j - d
                end
            end
        end
    end
    return n
end
local scratch = {}
local function hasMove(b, side)
    for row = 1, SIZE do
        local base = row * 10 + 1
        for col = 1, SIZE do
            local i = base + col
            if b[i] == 0 and gather(b, i, side, scratch) > 0 then return true end
        end
    end
    return false
end

local function newPos()
    local pos = { cells = {}, turn = SHADOW, n = 0, moves = {}, count = { 2, 2 }, over = false }
    for i = 1, 100 do pos.cells[i] = 9 end
    for c = 1, SIZE do
        for r = 1, SIZE do pos.cells[cellIndex(c, r)] = 0 end
    end
    pos.cells[cellIndex(4, 5)], pos.cells[cellIndex(5, 4)] = LIGHT, LIGHT
    pos.cells[cellIndex(4, 4)], pos.cells[cellIndex(5, 5)] = SHADOW, SHADOW
    return pos
end
local function canPlay(pos, i, preview)
    if pos.over or not onBoard(i) or pos.cells[i] ~= 0 then return false end
    if preview then return gather(pos.cells, i, pos.turn, preview) end
    return gather(pos.cells, i, pos.turn, scratch) > 0
end
local function legalMoves(pos, out)
    out = out or {}
    local n = 0
    if not pos.over then
        for row = 1, SIZE do
            for col = 1, SIZE do
                local i = row * 10 + col + 1
                if pos.cells[i] == 0 and gather(pos.cells, i, pos.turn, scratch) > 0 then n = n + 1 out[n] = i end
            end
        end
    end
    for k = #out, n + 1, -1 do out[k] = nil end
    return out
end
-- who has more discs: LIGHT, SHADOW, or 0 when level
local function leader(pos)
    local l, s = pos.count[LIGHT], pos.count[SHADOW]
    return l > s and LIGHT or s > l and SHADOW or 0
end
-- Places a disc for whoever is to move. Returns the cells turned over, whether the other player
-- had to skip their turn, and whether that ended the game. The side that played is the fourth value.
local function play(pos, i)
    local side = pos.turn
    local flips = {}
    local n = gather(pos.cells, i, side, flips)
    if n == 0 then return nil end
    local b = pos.cells
    b[i] = side
    for k = 1, n do b[flips[k]] = side end
    pos.count[side] = pos.count[side] + n + 1
    pos.count[3 - side] = pos.count[3 - side] - n
    pos.n = pos.n + 1
    pos.moves[pos.n] = i
    pos.last = i
    local skipped = false
    if hasMove(b, 3 - side) then
        pos.turn = 3 - side
    elseif hasMove(b, side) then
        skipped = true
    else
        pos.over = true
    end
    return flips, skipped, pos.over, side
end
local function movesText(pos)
    local out = {}
    for k = 1, pos.n do
        local i = pos.moves[k]
        out[k] = cellCol(i) .. cellRow(i)
    end
    return table.concat(out)
end
-- rebuilds a position from a move list like "5645"; stops at the first move that makes no sense
local function fromText(text)
    local pos = newPos()
    for c, r in tostring(text or ""):gmatch("(.)(.)") do
        c, r = tonumber(c), tonumber(r)
        if not c or not r or c < 1 or c > 8 or r < 1 or r > 8 then break end
        local i = cellIndex(c, r)
        if not canPlay(pos, i) then break end
        play(pos, i)
    end
    return pos
end
T._rules = { newPos = newPos, canPlay = canPlay, play = play, legalMoves = legalMoves, hasMove = hasMove, gather = gather,
    cellIndex = cellIndex, cellCol = cellCol, cellRow = cellRow, movesText = movesText, fromText = fromText, leader = leader }

-- ---------------------------------------------------------------- the computer player
-- Negamax with alpha-beta and a position table, deepened one move at a time. Positions are judged
-- by where the discs sit, how many moves each side has, and corners and the edges anchored to them.
-- Near the end it simply counts to the last disc. The search runs inside a coroutine and hands
-- control back every few milliseconds, so the game never stutters.
local INF = 1000000
local WON = 20000                  -- a finished game is worth this plus the margin, so any win beats any guess
local TT_OFFSET = 40000
local SLICE_MS = 6
local SQUARES, ORDER = {}, {}      -- all 64 cells; and the 60 playable ones, most promising first
local WEIGHT = {}                  -- what a disc is worth on each ordinary square
local CORNERS = {                  -- corner, the diagonal square beside it, its two edge neighbours, the two ways along the edges
    { 12, 23, 13, 22, 1, 10 }, { 19, 28, 18, 29, -1, 10 }, { 82, 73, 83, 72, 1, -10 }, { 89, 78, 88, 79, -1, -10 },
}
local W_CORNER, W_DIAG, W_BESIDE, W_ANCHORED, W_MOVES, W_REACH = 90, -45, -14, 18, 10, 3
local zobrist, zSwap               -- zobrist[side][i]; zSwap[side][i] = the change when cell i turns to that side
local Z_TURN = 0
local sB = {}
local sKey, sEmpty, sNodes, sCap, sAbort, sT0, sSliced, sTable = 0, 0, 0, 0, false, 0, false, nil
local sDeadline
local flipBufs = {}

local function prepare()
    if zobrist then return end
    local rank = {}
    for row = 1, SIZE do
        for col = 1, SIZE do
            local i = cellIndex(col, row)
            SQUARES[#SQUARES + 1] = i
            local c, r = min(col, 9 - col), min(row, 9 - row) -- 1 is an edge, 4 is the middle
            local lo, hi = min(c, r), max(c, r)
            local w, pr
            if lo == 1 and hi == 1 then w, pr = 0, 100           -- corner
            elseif lo == 2 and hi == 2 then w, pr = 0, -50       -- diagonal to a corner
            elseif lo == 1 and hi == 2 then w, pr = 0, -20       -- beside a corner on the edge
            elseif lo == 1 then w = hi == 3 and 8 or 5 pr = w + 20
            elseif lo == 2 then w, pr = -4, -5
            elseif lo == 3 and hi == 3 then w, pr = 4, 12
            else w, pr = 1, 8 end
            WEIGHT[i], rank[i] = w, pr
        end
    end
    for _, i in ipairs(SQUARES) do
        local col, row = cellCol(i), cellRow(i)
        if not ((col == 4 or col == 5) and (row == 4 or row == 5)) then ORDER[#ORDER + 1] = i end
    end
    table.sort(ORDER, function(a, b2) if rank[a] ~= rank[b2] then return rank[a] > rank[b2] end return a < b2 end)
    -- fixed numbers (not math.random) so the computer plays the same on every machine
    local seed = 20251115
    local function rnd()
        seed = (seed * 16807) % 2147483647
        return seed
    end
    zobrist, zSwap = { {}, {} }, { {}, {} }
    for i = 1, 100 do
        zobrist[1][i] = rnd() * 4096 + rnd() % 4096
        zobrist[2][i] = rnd() * 4096 + rnd() % 4096
        zSwap[1][i] = zobrist[1][i] - zobrist[2][i]
        zSwap[2][i] = -zSwap[1][i]
    end
    Z_TURN = rnd() * 4096 + rnd() % 4096
    for ply = 0, 70 do flipBufs[ply] = {} end
end

-- the finished game, from this side's point of view
local function finalScore(me)
    local b, mine, theirs = sB, 0, 0
    for k = 1, 64 do
        local v = b[SQUARES[k]]
        if v == me then mine = mine + 1 elseif v ~= 0 then theirs = theirs + 1 end
    end
    if mine == theirs then return 0 end
    if mine > theirs then return WON + (mine - theirs) * 100 end
    return -WON - (theirs - mine) * 100
end

-- how good the position looks for this side
local function evaluate(me)
    local b = sB
    local score = 0            -- counted for Light, turned round at the end
    local discs = 0            -- Light's discs minus Shadow's
    local movesL, movesS, reachL, reachS = 0, 0, 0, 0
    for k = 1, 64 do
        local i = SQUARES[k]
        local v = b[i]
        if v == 1 then
            score = score + WEIGHT[i]
            discs = discs + 1
        elseif v == 2 then
            score = score - WEIGHT[i]
            discs = discs - 1
        else
            local canL, canS, nearL, nearS = false, false, false, false
            for q = 1, 8 do
                local d = DIRS[q]
                local j = i + d
                local n = b[j]
                if n == 1 then
                    nearL = true
                    if not canS then
                        j = j + d
                        while b[j] == 1 do j = j + d end
                        if b[j] == 2 then canS = true end
                    end
                elseif n == 2 then
                    nearS = true
                    if not canL then
                        j = j + d
                        while b[j] == 2 do j = j + d end
                        if b[j] == 1 then canL = true end
                    end
                end
            end
            if canL then movesL = movesL + 1 end
            if canS then movesS = movesS + 1 end
            -- an empty square beside your discs is somewhere the other player may get to move
            if nearS then reachL = reachL + 1 end
            if nearL then reachS = reachS + 1 end
        end
    end
    score = score + W_MOVES * (movesL - movesS) + W_REACH * (reachL - reachS)
    for k = 1, 4 do
        local cn = CORNERS[k]
        local owner = b[cn[1]]
        if owner == 0 then
            local v = b[cn[2]]
            if v == 1 then score = score + W_DIAG elseif v == 2 then score = score - W_DIAG end
            v = b[cn[3]]
            if v == 1 then score = score + W_BESIDE elseif v == 2 then score = score - W_BESIDE end
            v = b[cn[4]]
            if v == 1 then score = score + W_BESIDE elseif v == 2 then score = score - W_BESIDE end
        else
            -- a corner can never be turned, and neither can the row of the same colour that leads away from it
            local safe = 0
            local j = cn[1] + cn[5]
            while b[j] == owner do safe = safe + 1 j = j + cn[5] end
            j = cn[1] + cn[6]
            while b[j] == owner do safe = safe + 1 j = j + cn[6] end
            local worth = W_CORNER + safe * W_ANCHORED
            if owner == 1 then score = score + worth else score = score - worth end
        end
    end
    -- early on fewer discs is better (less for the other side to turn); at the end only the count matters
    local empty = sEmpty
    if empty > 40 then score = score - discs * 3
    elseif empty > 14 then score = score - discs
    else score = score + discs * 3 end
    if me == 1 then return score end
    return -score
end

local function search(me, depth, alpha, beta, ply, skipped)
    local nodes = sNodes + 1
    sNodes = nodes
    if nodes % 16 == 0 then
        if nodes > sCap then sAbort = true end
        if sSliced and debugprofilestop() - sT0 > SLICE_MS then
            coroutine.yield()
            if sDeadline and GetTime() > sDeadline then sAbort = true end
        end
    end
    if sAbort then return 0 end
    if sEmpty == 0 then return finalScore(me) end
    if depth <= 0 then return evaluate(me) end
    local b, opp = sB, 3 - me
    local key, first = sKey, 0
    if me == 1 then key = key + Z_TURN end
    local e = sTable[key]
    if e then
        first = e % 128
        local flag = floor(e / 128) % 4
        local d = floor(e / 512) % 64
        if d >= depth then
            local val = floor(e / 32768) - TT_OFFSET
            if flag == 0 then return val end
            if flag == 1 then
                if val >= beta then return val end
            elseif val <= alpha then
                return val
            end
        end
    end
    local buf = flipBufs[ply]
    local best, bestMove, a0, any = -INF, 0, alpha, false
    local swap, zs = zSwap[me], zobrist[me]
    for k = 0, 60 do
        local i = k == 0 and first or ORDER[k]
        if i ~= 0 and (k == 0 or i ~= first) and b[i] == 0 then
            local n = gather(b, i, me, buf)
            if n > 0 then
                any = true
                local keyWas = sKey
                local kk = keyWas + zs[i]
                b[i] = me
                for q = 1, n do
                    local j = buf[q]
                    b[j] = me
                    kk = kk + swap[j]
                end
                sKey, sEmpty = kk, sEmpty - 1
                local v = -search(opp, depth - 1, -beta, -alpha, ply + 1, false)
                b[i] = 0
                for q = 1, n do b[buf[q]] = opp end
                sKey, sEmpty = keyWas, sEmpty + 1
                if sAbort then return 0 end
                if v > best then
                    best, bestMove = v, i
                    if v > alpha then
                        alpha = v
                        if alpha >= beta then break end
                    end
                end
            end
        end
    end
    if not any then
        -- nowhere to go: the turn passes, and if the other side is stuck as well the game is over
        if skipped then return finalScore(me) end
        return -search(opp, depth, -beta, -alpha, ply + 1, true)
    end
    local flag = best <= a0 and 2 or best >= beta and 1 or 0
    sTable[key] = (((best + TT_OFFSET) * 64 + (depth > 63 and 63 or depth)) * 4 + flag) * 128 + bestMove
    return best
end

local function loadSearch(pos)
    prepare()
    sKey, sEmpty = 0, 0
    for i = 1, 100 do
        local v = pos.cells[i]
        sB[i] = v
        if v == 0 then sEmpty = sEmpty + 1
        elseif v == LIGHT or v == SHADOW then sKey = sKey + zobrist[v][i] end
    end
end
T._eval = function(pos, side) loadSearch(pos) return evaluate(side or pos.turn) end

-- One pass over the root moves at a fixed depth. Fills rootScores[cell]; returns the best score, with
-- the cells that reach it in rootTies. With exact = true every move gets its true score (weaker levels).
local rootScores, rootOrder, rootTies = {}, {}, {}
local function rootPass(me, depth, exact)
    local b, opp = sB, 3 - me
    local buf = flipBufs[0]
    local best = -INF
    local ties = rootTies
    for k = #ties, 1, -1 do ties[k] = nil end
    for k = 1, #rootOrder do
        local i = rootOrder[k]
        local n = gather(b, i, me, buf)
        local keyWas = sKey
        local kk = keyWas + zobrist[me][i]
        b[i] = me
        for q = 1, n do
            local j = buf[q]
            b[j] = me
            kk = kk + zSwap[me][j]
        end
        sKey, sEmpty = kk, sEmpty - 1
        local v = -search(opp, depth - 1, -INF, (exact or best == -INF) and INF or -(best - 1), 1, false)
        b[i] = 0
        for q = 1, n do b[buf[q]] = opp end
        sKey, sEmpty = keyWas, sEmpty + 1
        if sAbort then
            -- out of time part way through: what was finished still counts, as long as the move
            -- that looked best last time round was among it (it is always searched first)
            if k > 1 then return best, true end
            return nil
        end
        rootScores[i] = v
        if v > best then
            best = v
            for j = #ties, 1, -1 do ties[j] = nil end
            ties[1] = i
        elseif v == best then
            ties[#ties + 1] = i
        end
    end
    return best
end

local LEVEL_PLAN = {
    { depth = 1, slip = 0.40, noise = 60, cap = 4000 },
    { depth = 3, slip = 0.04, noise = 8, cap = 30000 },
    { depth = 60, slip = 0, noise = 0, cap = 60000, soft = 16000, seconds = 2.6 },
}
-- Picks a cell for the side to move. Runs to the end when called directly, or in slices when it
-- is the body of a coroutine started by the game loop (sliced = true).
local function think(pos, level, sliced, random)
    random = random or math.random
    local plan = LEVEL_PLAN[level] or LEVEL_PLAN[2]
    loadSearch(pos)
    local me = pos.turn
    sNodes, sCap, sAbort, sSliced, sTable = 0, plan.cap, false, sliced and true or false, {}
    sT0 = sliced and debugprofilestop() or 0
    sDeadline = sliced and plan.seconds and (GetTime() + plan.seconds) or nil
    local n = 0
    if not pos.over then
        for k = 1, #ORDER do
            local i = ORDER[k]
            if sB[i] == 0 and gather(sB, i, me, scratch) > 0 then n = n + 1 rootOrder[n] = i end
        end
    end
    for k = #rootOrder, n + 1, -1 do rootOrder[k] = nil end
    if n == 0 then sTable = nil return nil end
    local pick, depthDone, lastScore = rootOrder[1], 0, 0
    if n == 1 then
        depthDone = 0
    elseif plan.slip > 0 and random() < plan.slip then
        -- a careless move
        pick = rootOrder[random(1, n)]
    elseif plan.depth < 10 then
        local best = rootPass(me, plan.depth, true)
        if best then
            -- choose among the moves that are nearly as good as the best one
            local near, count = plan.noise, 0
            if best > WON - 100 or best < -(WON - 100) then near = 0 end
            for k = 1, n do
                local i = rootOrder[k]
                if rootScores[i] >= best - near then
                    count = count + 1
                    if random(1, count) == 1 then pick = i end
                end
            end
            depthDone, lastScore = plan.depth, best
        end
    else
        for depth = 1, min(plan.depth, sEmpty) do
            local best, partial = rootPass(me, depth, false)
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
            if sNodes > (plan.soft or plan.cap) then break end
        end
    end
    T._lastThink = { nodes = sNodes, depth = depthDone, score = lastScore, level = level, solved = depthDone >= sEmpty and depthDone > 0 }
    sTable = nil
    return pick
end
T._think = think

-- ---------------------------------------------------------------- saved numbers
local function store()
    FojjiCoreDB.reversi = FojjiCoreDB.reversi or {}
    local st = FojjiCoreDB.reversi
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
local turns, turnCount = {}, 0        -- discs that are landing or turning over
local bursts, burstLive = {}, 0
local ending = { on = false, t = 0 }  -- the short wait before the result card
local hoverCell
local snd = Games.Sound("reversi")
local paint, paintTurn, paintFooter, paintBoard, paintMarks, setStatus, startLoop, showLobby, paintLobby, landTurns, openCard

local function shortName(n) return n and Games.Name(n) or "?" end
-- who we are waiting on for an answer to a challenge or rematch, if anyone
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
local function foeText(g)
    if g.mode == "duel" then return paintName(g.foe) end
    return foeLabel(g)
end
local function myTurn()
    local g = game
    if not g or g.over or g.pos.over then return false end
    if g.pos.turn ~= g.me then return false end
    if g.mode == "duel" then return D:Session() == g.session and not g.session.over end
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

local function stopThinking()
    ai.active, ai.co, ai.move, ai.t = false, nil, nil, 0
end
local function startThinking()
    local g = game
    if not g or g.over or g.mode ~= "bot" or g.pos.turn == g.me then return end
    ai.active, ai.t, ai.move, ai.game = true, 0, nil, g
    ai.min = 0.55 + math.random() * 0.25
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
    Games.Notify("reversi")
end

-- ends the game: winner is LIGHT, SHADOW or 0 for a draw; why is "count", "resign" or "leave"
local function finish(winner, why)
    local g = game
    if not g or g.over then return end
    g.over, g.winner, g.why = true, winner, why
    g.result = winner == 0 and "draw" or winner == g.me and "win" or "lose"
    g.note = nil
    stopThinking()
    tally(g.result)
    saveSolo()
end

local function beginGame(mode, me)
    stopThinking()
    if landTurns then landTurns() end
    ending.on, ending.t = false, 0
    if win and win.card then win.card:Close() end
    game = { mode = mode, me = me, pos = newPos(), over = false }
    return game
end

-- puts a disc down for whoever is to move, and starts the turning-over if the window is open
local function place(i, quiet)
    local g = game
    local flips, skipped, ended, side = play(g.pos, i)
    if not flips then return nil end
    g.note = nil
    if skipped then
        -- the other player has nowhere to go, so the same side moves again
        if side == g.me then g.note = foeText(g) .. " can't move. You go again."
        else g.note = "You can't move. " .. foeText(g) .. " goes again." end
    end
    if win and not quiet then win.Turn(i, side, flips) end
    if ended then finish(leader(g.pos), "count") end
    return flips
end

local function afterMove()
    saveSolo()
    if win then paint() end
    Games.Notify("reversi")
end

-- the player's own click
function T.Play(i)
    local g = game
    if not g or not myTurn() or not canPlay(g.pos, i) then return false end
    place(i)
    if g.mode == "duel" then
        D:Move(cellCol(i) .. cellRow(i))
        if g.over then D:Finish(g.result) end
    elseif not g.over then
        startThinking()
    end
    afterMove()
    return true
end

local function botPlays(i)
    local g = game
    stopThinking()
    if not g or g.over or g.mode ~= "bot" or g.pos.turn == g.me then return end
    if not canPlay(g.pos, i) then
        i = legalMoves(g.pos)[1]
        if not i then return end
    end
    place(i)
    if not g.over and g.pos.turn ~= g.me then startThinking() end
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
    local g = beginGame("bot", st.botFirst and SHADOW or LIGHT)
    g.level = level
    saveSolo()
    if win then
        win.ShowGame()
        snd.Play("chess-start")
    end
    startThinking()
    Games.Notify("reversi")
    return true
end

local function resumeSolo()
    local st = store()
    local s = st.solo
    if type(s) ~= "table" or not LEVELS[tonumber(s.level) or 0] or D:Session() then st.solo = nil return false end
    local pos = fromText(s.moves)
    if pos.over then st.solo = nil return false end
    local g = beginGame("bot", s.me == LIGHT and LIGHT or SHADOW)
    g.level, g.pos = tonumber(s.level), pos
    return true
end

-- back to the menu, dropping whatever was on the board
function T.Menu()
    local g = game
    if g and g.mode == "duel" and D:Session() == g.session then D:Leave() end
    stopThinking()
    if landTurns then landTurns() end
    ending.on = false
    if win and win.card then win.card:Close() end
    game = nil
    saveSolo()
    if win then showLobby() end
    Games.Notify("reversi")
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
    -- the board that belongs to this session (made the first time we hear about it)
    if game and game.session == s then return game end
    local g = beginGame("duel", s.first and SHADOW or LIGHT)
    g.session, g.foe = s, s.foe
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

D = Games.Duel.Make("LS", "Light and Shadow", {
    store = "reversi",
    options = function() return "8x8" end,
    onStart = function(s, resumed)
        local g = duelGame(s)
        T.inviteNote = nil
        if not resumed then
            FDJ.Print(("Light and Shadow: game on with %s. %s"):format(paintName(s.foe), s.first and "You move first." or "They move first."))
        end
        if win then
            win.ShowGame()
            if not resumed then snd.Play("chess-start") end
        end
        openWhenCalm()
        Games.Notify("reversi")
        return g
    end,
    onMove = function(s, n, data)
        local g = duelGame(s)
        local c, r = tostring(data or ""):match("^(%d)(%d)$")
        local i = c and cellIndex(tonumber(c), tonumber(r))
        if g.over or g.pos.turn == g.me or not canPlay(g.pos, i) then
            -- not a move we can make: don't count it, so a fresh copy of the position can still put things right
            if s.n == n then s.n = n - 1 end
            return
        end
        place(i)
        if g.over then D:Finish(g.result) end
        afterMove()
        if not g.over and g.pos.turn == g.me and not (win and win:IsShown()) then
            FDJ.Print(("Light and Shadow: %s moved. It's your turn."):format(paintName(s.foe)))
        end
    end,
    onEnd = function(s, why, mine)
        if not (game and game.session == s) or game.over then return end
        finish(mine and (3 - game.me) or game.me, why)
        if win then paint() end
        if not mine and not (win and win:IsShown()) then
            FDJ.Print(("Light and Shadow: %s %s. You win!"):format(paintName(s.foe), why == "resign" and "gave up" or "left"))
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
        local g = duelGame(s)
        local pos = fromText(text)
        if pos.n < g.pos.n then return end -- never go backwards
        stopThinking()
        if landTurns then landTurns() end
        g.pos, g.note = pos, nil
        if pos.over then
            finish(leader(pos), "count")
            D:Finish(g.result)
        end
        if win then paint(true) end
        Games.Notify("reversi")
    end,
})
T.Duel = D

function T.Challenge(name)
    name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if name == "" then
        T.inviteNote = "Type a name first."
        if win and not game then paintLobby() end
        return false
    end
    if D:Active() then return false end
    T.inviteNote = nil
    return D:Challenge(name)
end

-- ---------------------------------------------------------------- the window
local BOARD = SIZE * CELL
local WIN_W, WIN_H = 520, 622
local BX, BY = (WIN_W - BOARD) / 2, -122
local DISC_SIZE = CELL - 6
local TURN_TIME, TURN_GAP, LAND_TIME = 0.30, 0.075, 0.16
local DISC = MEDIA .. "ls-disc"
local FX = MEDIA .. "ls-fx"

local function discCoords(tex, side) -- 1 light, 2 shadow
    tex:SetTexCoord((side - 1) * 0.5, side * 0.5, 0, 1)
end
local function fxCoords(tex, kind) -- 1 dot, 2 ring, 3 spark, 4 burst
    tex:SetTexCoord((kind - 1) * 0.25, kind * 0.25, 0, 1)
end
local function cellXY(i) return (cellCol(i) - 0.5) * CELL, (cellRow(i) - 0.5) * CELL end

local function loopNeeded()
    return turnCount > 0 or burstLive > 0 or ai.active or ending.on
end

local function burst(x, y, side)
    local s
    for k = 1, #bursts do if bursts[k].life <= 0 then s = bursts[k] break end end
    if not s then return end
    local tint = SIDE_TINT[side]
    s.life, s.full = 0.36, 0.36
    s.tex:SetVertexColor(tint[1], tint[2], tint[3])
    s.tex:ClearAllPoints()
    s.tex:SetPoint("CENTER", win.board.fx, "BOTTOMLEFT", x, y)
    s.tex:SetSize(CELL * 0.7, CELL * 0.7)
    s.tex:SetAlpha(0.9)
    s.tex:Show()
    burstLive = burstLive + 1
end

local function step(dt)
    -- discs landing and turning over, one after another outwards from the disc just played
    if turnCount > 0 then
        local notes = 0
        for k = turnCount, 1, -1 do
            local d = turns[k]
            d.t = d.t + dt
            if d.t > 0 then
                local p = d.t / d.time
                local done = p >= 1
                if d.land then
                    -- the new disc pops in a little large and settles
                    local s = done and 1 or (0.55 + 0.45 * p + 0.22 * math.sin(p * math.pi))
                    d.tex:SetAlpha(done and 1 or min(1, p * 3))
                    d.tex:SetSize(DISC_SIZE * s, DISC_SIZE * s)
                else
                    if p >= 0.5 and not d.swapped then
                        d.swapped = true
                        discCoords(d.tex, d.to)
                        burst(d.x, d.y, d.to)
                        notes = notes + 1
                        if notes == 1 then
                            if d.order == 1 then Games.Glint(d.tex, "ivory", DISC_SIZE + 5) end
                            snd.Play("sf-note" .. min(20, 3 + d.order * 2))
                        end
                    end
                    if done then
                        d.tex:SetSize(DISC_SIZE, DISC_SIZE)
                    else
                        local w = abs(math.cos(p * math.pi))
                        local lift = 1 + 0.14 * math.sin(p * math.pi)
                        d.tex:SetSize(max(1, DISC_SIZE * w * lift), DISC_SIZE * lift)
                    end
                end
                if done then
                    turns[k], turns[turnCount] = turns[turnCount], d
                    turnCount = turnCount - 1
                end
            end
        end
        if turnCount == 0 and paintMarks then paintMarks() end
    end
    if burstLive > 0 then
        for k = 1, #bursts do
            local s = bursts[k]
            if s.life > 0 then
                s.life = s.life - dt
                if s.life <= 0 then
                    s.tex:Hide()
                    burstLive = burstLive - 1
                else
                    local p = 1 - s.life / s.full
                    local size = CELL * (0.7 + 1.0 * p)
                    s.tex:SetSize(size, size)
                    s.tex:SetAlpha(0.9 * (1 - p) * (1 - p))
                end
            end
        end
    end
    -- the computer thinks a few milliseconds at a time, and never answers instantly
    if ai.active then
        ai.t = ai.t + dt
        if ai.co then
            sT0 = debugprofilestop()
            local ok, cell = coroutine.resume(ai.co)
            if not ok then
                ai.co, ai.move = nil, 0
                if Addon.Report then Addon.Report(cell) end
            elseif coroutine.status(ai.co) == "dead" then
                ai.co, ai.move = nil, cell or 0
            end
        end
        if not ai.co and ai.t >= ai.min and turnCount == 0 then
            if ai.game == game then botPlays(ai.move) else stopThinking() end
        end
    end
    -- a moment to take in the final board, then the result
    if ending.on and turnCount == 0 then
        ending.t = ending.t + dt
        if ending.t >= 0.8 then
            ending.on = false
            if game and game.over and not game.carded then openCard() end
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
    p:SetSize(200, 60)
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
    p.name:SetPoint("TOPLEFT", 58, -11)
    p.name:SetWidth(96)
    if p.name.SetWordWrap then p.name:SetWordWrap(false) end
    p.sub = Kit.Text(p.body, 11, SUBTLE)
    p.sub:SetPoint("TOPLEFT", 58, -33)
    p.sub:SetWidth(isMine and 48 or 96)
    p.count = Kit.Text(p.body, 22, C.white, "RIGHT")
    p.count:SetPoint("TOPRIGHT", -10, -8)
    p.countLabel = Kit.Text(p.body, 11, SUBTLE, "RIGHT")
    p.countLabel:SetPoint("TOPRIGHT", -10, -35)
    p.countLabel:SetText("DISCS")
    if isMine then
        p.you = Games.Chip(p.body, 30, 15)
        p.you.text:SetText("YOU")
        Kit.SetFont(p.you.text, 11)
        p.you:SetSize(34, 16)
        p.you:SetPoint("TOPLEFT", p.body, "TOPLEFT", 108, -31)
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
    p.glow = p.chip:CreateAnimationGroup()
    local fade = p.glow:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.55)
    fade:SetDuration(0.7)
    if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
    p.glow:SetLooping("BOUNCE")
    function p:Set(label, side, count, tint)
        if self.label ~= label then self.label = label self.name:SetText(label) end
        if self.side ~= side then
            self.side = side
            discCoords(self.icon, side)
            self.sub:SetText(SIDE_NAME[side])
        end
        if self.discs ~= count then
            local had = self.discs
            self.discs = count
            self.count:SetText(tostring(count))
            if had and self:IsVisible() then Games.Pop(self.count, 1.2, 0.2) end
        end
        self.rule:SetVertexColor(tint[1], tint[2], tint[3], 1)
    end
    -- cue: nil (resting), or the text for the chip; lit = gold edge; dim = fade the contents a little
    function p:Cue(text, lit, dim, pulse)
        for i = 1, 4 do self.gold[i]:SetShown(lit and true or false) end
        self.body:SetAlpha(dim and 0.7 or 1)
        if text then
            if self.cue ~= text then self.cue = text self.chip.text:SetText(text) end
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
    return p
end

local function build()
    local f = Kit.Window("FojjiCoreReversi", "Light and Shadow", WIN_W, WIN_H)
    win = f
    Games.Dress(f, "reversi")
    snd.frame = f
    -- Ending goes back to the menu, the same as the Menu button. Against the computer the game is
    -- simply dropped; against a friend it is a forfeit and they are told, as when you leave.
    Games.HeaderTools(f, { sound = "reversi", endGame = {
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
        "Finish with the most discs to win.",
        "Trap their discs between two of yours to flip them.",
        "Click a glowing dot to play there.",
        "Take the corners. They can't be flipped back.",
    } })

    -- the two players
    f.mine = makePlate(f, true)
    f.mine:SetPoint("TOPLEFT", BX, -46)
    f.theirs = makePlate(f, false)
    f.theirs:SetPoint("TOPRIGHT", -BX, -46)

    -- the menu heading takes the plates' place while no game is on
    f.banner = CreateFrame("Frame", nil, f)
    f.banner:SetSize(BOARD, 60)
    f.banner:SetPoint("TOPLEFT", BX, -46)
    Games.Panel(f.banner, "dark")
    local bi = f.banner:CreateTexture(nil, "ARTWORK")
    bi:SetSize(40, 40)
    bi:SetPoint("LEFT", 12, 0)
    bi:SetTexture(DISC, nil, nil, "TRILINEAR")
    discCoords(bi, LIGHT)
    local bi2 = f.banner:CreateTexture(nil, "ARTWORK", nil, 1)
    bi2:SetSize(40, 40)
    bi2:SetPoint("LEFT", 36, 0)
    bi2:SetTexture(DISC, nil, nil, "TRILINEAR")
    discCoords(bi2, SHADOW)
    local bt = Kit.Text(f.banner, 16, C.white)
    bt:SetPoint("TOPLEFT", 90, -12)
    bt:SetText("Turn the board your colour")
    local bs = Kit.Text(f.banner, 12, SUBTLE)
    bs:SetPoint("TOPLEFT", 90, -34)
    bs:SetText("Trap discs to flip them. Most discs wins.")

    -- the board: carved stone, the discs, then marks and sparkle on top
    local b = CreateFrame("Frame", nil, f)
    b:SetSize(BOARD, BOARD)
    b:SetPoint("TOPLEFT", BX, BY)
    f.board = b
    local stone = b:CreateTexture(nil, "BACKGROUND")
    stone:SetAllPoints()
    stone:SetTexture(MEDIA .. "ls-nocturne", nil, nil, "TRILINEAR")
    local th = Games.Themes.reversi.accent
    for i = 1, 4 do
        local t = b:CreateTexture(nil, "BORDER")
        t:SetColorTexture(th[1], th[2], th[3], 0.7)
        if i == 1 then t:SetPoint("TOPLEFT", -1, 1) t:SetPoint("TOPRIGHT", 1, 1) Addon.UIKit.PixelLine(t)
        elseif i == 2 then t:SetPoint("BOTTOMLEFT", -1, -1) t:SetPoint("BOTTOMRIGHT", 1, -1) Addon.UIKit.PixelLine(t)
        elseif i == 3 then t:SetPoint("TOPLEFT", -1, 1) t:SetPoint("BOTTOMLEFT", -1, -1) Addon.UIKit.PixelLine(t, true)
        else t:SetPoint("TOPRIGHT", 1, 1) t:SetPoint("BOTTOMRIGHT", 1, -1) Addon.UIKit.PixelLine(t, true) end
    end
    b.layer = CreateFrame("Frame", nil, b)
    b.layer:SetAllPoints()
    b.layer:SetFrameLevel(b:GetFrameLevel() + 1)
    b.discs = {}
    b.fx = CreateFrame("Frame", nil, b)
    b.fx:SetAllPoints()
    b.fx:SetFrameLevel(b:GetFrameLevel() + 3)
    -- where you can play: a small dot on each square
    b.dots = {}
    for k = 1, 32 do
        local t = b.fx:CreateTexture(nil, "ARTWORK", nil, 1)
        t:SetSize(CELL * 0.62, CELL * 0.62)
        t:SetTexture(FX, nil, nil, "TRILINEAR")
        fxCoords(t, 1)
        t:Hide()
        b.dots[k] = t
    end
    b.ghost = b.fx:CreateTexture(nil, "ARTWORK", nil, 2)
    b.ghost:SetSize(DISC_SIZE, DISC_SIZE)
    b.ghost:SetTexture(DISC, nil, nil, "TRILINEAR")
    b.ghost:SetAlpha(0.5)
    b.ghost:Hide()
    -- the disc played last wears a ring
    b.last = b.fx:CreateTexture(nil, "ARTWORK", nil, 3)
    b.last:SetSize(CELL + 2, CELL + 2)
    b.last:SetTexture(FX, nil, nil, "TRILINEAR")
    fxCoords(b.last, 2)
    b.last:SetVertexColor(1, 1, 1, 0.85)
    b.last:Hide()
    for k = 1, 24 do
        local t = b.fx:CreateTexture(nil, "OVERLAY")
        t:SetTexture(FX, nil, nil, "TRILINEAR")
        fxCoords(t, 4)
        t:SetBlendMode("ADD")
        t:Hide()
        bursts[k] = { tex = t, life = 0, full = 1 }
    end
    -- one button per square
    b.cells = {}
    for row = 1, SIZE do
        for col = 1, SIZE do
            local i = cellIndex(col, row)
            local cell = CreateFrame("Button", nil, b.fx)
            cell:SetSize(CELL, CELL)
            cell:SetPoint("BOTTOMLEFT", (col - 1) * CELL, (row - 1) * CELL)
            cell:SetFrameLevel(b:GetFrameLevel() + 4)
            cell:SetScript("OnEnter", function() hoverCell = i paintMarks() end)
            cell:SetScript("OnLeave", function() if hoverCell == i then hoverCell = nil paintMarks() end end)
            cell:SetScript("OnClick", function() T.Play(i) end)
            b.cells[i] = cell
        end
    end

    local function discAt(i)
        local tex = b.discs[i]
        if not tex then
            tex = b.layer:CreateTexture(nil, "ARTWORK", nil, 2)
            tex:SetTexture(DISC, nil, nil, "TRILINEAR")
            local x, y = cellXY(i)
            tex:SetPoint("CENTER", b.layer, "BOTTOMLEFT", x, y)
            b.discs[i] = tex
        end
        return tex
    end
    local function setDisc(i, side)
        local tex = discAt(i)
        discCoords(tex, side)
        tex:SetSize(DISC_SIZE, DISC_SIZE)
        tex:SetAlpha(1)
        tex:Show()
        return tex
    end
    local function queue(tex, i, delay, time)
        turnCount = turnCount + 1
        local d = turns[turnCount]
        if not d then d = {} turns[turnCount] = d end
        d.tex, d.t, d.time, d.swapped, d.land = tex, -delay, time, false, false
        d.x, d.y = cellXY(i)
        return d
    end
    -- a disc lands on cell i and the trapped ones turn over, nearest first
    function f.Turn(i, side, flips)
        landTurns()
        if not f:IsShown() or not Games.Motion() then
            if f:IsVisible() then snd.Play("arc-click") end
            setDisc(i, side)
            for k = 1, #flips do setDisc(flips[k], side) end
            return
        end
        local tex = setDisc(i, side)
        tex:SetSize(DISC_SIZE * 0.55, DISC_SIZE * 0.55)
        tex:SetAlpha(0)
        queue(tex, i, 0, LAND_TIME).land = true
        local c0, r0 = cellCol(i), cellRow(i)
        for k = 1, #flips do
            local j = flips[k]
            local far = max(abs(cellCol(j) - c0), abs(cellRow(j) - r0))
            local t = setDisc(j, 3 - side)
            local d = queue(t, j, LAND_TIME * 0.6 + (far - 1) * TURN_GAP, TURN_TIME)
            d.to, d.order = side, far
        end
        snd.Play("arc-click")
        startLoop()
    end
    -- everything still moving settles at once
    landTurns = function()
        for k = 1, turnCount do
            local d = turns[k]
            if not d.land and not d.swapped then discCoords(d.tex, d.to) end
            d.tex:SetSize(DISC_SIZE, DISC_SIZE)
            d.tex:SetAlpha(1)
        end
        turnCount = 0
        for k = 1, #bursts do bursts[k].life = 0 bursts[k].tex:Hide() end
        burstLive = 0
    end
    paintBoard = function()
        landTurns()
        for _, tex in pairs(b.discs) do tex:Hide() end
        local g = game
        if not g then return end
        local cells = g.pos.cells
        for row = 1, SIZE do
            for col = 1, SIZE do
                local i = cellIndex(col, row)
                if cells[i] ~= 0 then setDisc(i, cells[i]) end
            end
        end
    end
    -- the dots on the squares you can play, the ghost under the pointer, and the ring on the last disc
    -- Preview exactly the discs the rules would turn. Reuse the rings as the pointer moves.
    local spots, catch, rings = {}, {}, {}
    b.preview = Kit.Text(b.fx, 16, C.white, "CENTER")
    b.preview:Hide()
    paintMarks = function()
        local g = game
        local n = 0
        local lobby = f.lobby:IsShown()
        if g and not lobby and myTurn() then
            legalMoves(g.pos, spots)
            n = #spots
            local tint = SIDE_TINT[g.me]
            for k = 1, min(n, #b.dots) do
                local dot = b.dots[k]
                local x, y = cellXY(spots[k])
                dot:ClearAllPoints()
                dot:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
                dot:SetVertexColor(tint[1], tint[2], tint[3], spots[k] == hoverCell and 0 or 0.5)
                dot:Show()
            end
        end
        b.dotCount = min(n, #b.dots)
        for k = b.dotCount + 1, #b.dots do b.dots[k]:Hide() end
        local count = 0
        if g and not lobby and hoverCell and myTurn() and canPlay(g.pos, hoverCell) then
            if b.ghostSide ~= g.me then b.ghostSide = g.me discCoords(b.ghost, g.me) end
            local x, y = cellXY(hoverCell)
            b.ghost:ClearAllPoints()
            b.ghost:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
            b.ghost:Show()
            if turnCount == 0 then
                count = canPlay(g.pos, hoverCell, catch)
                b.preview:ClearAllPoints()
                b.preview:SetPoint("CENTER", b.ghost)
                b.preview:SetText("+" .. count)
                for i = 1, count do
                    local ring = rings[i]
                    if not ring then
                        ring = b.fx:CreateTexture(nil, "ARTWORK", nil, 4)
                        ring:SetSize(CELL, CELL)
                        ring:SetTexture(FX, nil, nil, "TRILINEAR")
                        fxCoords(ring, 2)
                        ring:SetVertexColor(.57, .93, 1, .92)
                        rings[i] = ring
                    end
                    local tx, ty = cellXY(catch[i])
                    ring:SetPoint("CENTER", b.fx, "BOTTOMLEFT", tx, ty)
                    ring:Show()
                end
            end
        else
            b.ghost:Hide()
        end
        b.preview:SetShown(count > 0)
        for i = count + 1, #rings do rings[i]:Hide() end
        if g and not lobby and g.pos.last then
            local x, y = cellXY(g.pos.last)
            b.last:ClearAllPoints()
            b.last:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
            b.last:Show()
        else
            b.last:Hide()
        end
    end

    -- the line under the board that says what is going on
    f.status = CreateFrame("Frame", nil, f)
    f.status:SetSize(BOARD, 28)
    f.status:SetPoint("TOPLEFT", BX, BY - BOARD - 6)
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

    -- the result sits over the board
    f.cardHost = CreateFrame("Frame", nil, f)
    f.cardHost:SetAllPoints(b)
    f.cardHost:SetFrameLevel(b:GetFrameLevel() + 8)
    f.card = Games.ResultCard(f.cardHost)

    -- the menu: over the board, which stays visible underneath
    local lobby = CreateFrame("Frame", nil, f)
    lobby:SetAllPoints(b)
    lobby:SetFrameLevel(b:GetFrameLevel() + 10)
    lobby:EnableMouse(true)
    local shade = lobby:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.55)
    f.lobby = lobby
    local card = CreateFrame("Frame", nil, lobby)
    card:SetSize(396, 318)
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
    lobby.level:SetSize(244, 26)
    lobby.level:SetPoint("TOPLEFT", 16, -32)
    lobby.level:Layout()
    lobby.play = Kit.Button(card, "Play", 112, 26, function() T.StartBot(lobby.level.value) end, "primary")
    lobby.play:SetPoint("TOPRIGHT", -16, -32)
    lobby.levelNote = Kit.Text(card, 12, C.text)
    lobby.levelNote:SetPoint("TOPLEFT", 16, -66)
    lobby.levelNote:SetWidth(364)
    lobby.levelRecord = Kit.Text(card, 11, SUBTLE)
    lobby.levelRecord:SetPoint("TOPLEFT", 16, -84)
    lobby.levelRecord:SetWidth(364)
    rule(-106)
    caption("PLAY A FRIEND", -118)
    lobby.name = Kit.Input(card, 244, 26, "Their name", nil, function() T.Challenge(lobby.name:GetText()) end)
    lobby.name:SetPoint("TOPLEFT", 16, -136)
    lobby.challenge = Kit.Button(card, "Challenge", 112, 26, function()
        if waitingOn() then D:Cancel() else T.Challenge(lobby.name:GetText()) end
    end)
    lobby.challenge:SetPoint("TOPRIGHT", -16, -136)
    lobby.people = Games.PeopleRow(card, function(n) lobby.name:SetText(n or "") end, function() return D:Recent() end)
    lobby.people:SetPoint("TOPLEFT", 16, -170)
    lobby.note = Kit.Text(card, 11, SUBTLE)
    lobby.note:SetPoint("TOPLEFT", 16, -200)
    lobby.note:SetWidth(364)
    rule(-224)
    caption("YOUR RECORD", -236)
    lobby.record = Kit.Text(card, 13, C.white)
    lobby.record:SetPoint("TOPLEFT", 16, -254)
    lobby.record:SetWidth(364)
    lobby.recordFriends = Kit.Text(card, 11, SUBTLE)
    lobby.recordFriends:SetPoint("TOPLEFT", 16, -276)
    lobby.recordFriends:SetWidth(364)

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
        -- nothing keeps moving behind a closed window: discs settle, and a game the computer was
        -- thinking about carries on the next time the window opens
        landTurns()
        hoverCell = nil
        loop:Stop()
    end)
    Games.Window(f, "reversi")
    return f
end

-- the result card: who won, the final count, and your record against this opponent
openCard = function()
    local f, g = win, game
    if not (f and g and g.over) then return end
    g.carded = true
    ending.on = false
    local mine, theirs = g.pos.count[g.me], g.pos.count[3 - g.me]
    local foe = foeLabel(g)
    local rec = g.mode == "bot" and botRecord(g.level) or foeRecord(g.foe)
    local spec = { big = mine .. " - " .. theirs, lines = {}, buttons = { { "See board" } } }
    if g.result == "win" then
        spec.title, spec.tone = "You win!", "win"
        if g.why == "resign" then spec.lines[1] = foe .. " gave up."
        elseif g.why ~= "count" then spec.lines[1] = foe .. " left." end
    elseif g.result == "lose" then
        spec.title, spec.tone = foe .. " wins", "lose"
        if g.why == "resign" then spec.lines[1] = "You gave up."
        elseif g.why ~= "count" then spec.lines[1] = "You left the game." end
    else
        spec.title = "It's a draw"
    end
    spec.lines[#spec.lines + 1] = ("Against %s: won %d, lost %d"):format(foe, rec.w, rec.l)
    if g.mode == "bot" then
        spec.buttons[2] = { "Play again", T.Again }
    elseif g.session == D:Session() and not g.session.gone and not (g.asked and waitingOn()) then
        spec.buttons[2] = { "Rematch", T.Again }
    end
    f.card:Open(spec)
    if g.result == "win" then snd.Play("sf-win") elseif g.result == "lose" then snd.Play("sf-lose") else snd.Play("arc-draw") end
end

paintLobby = function()
    local f = win
    if not f then return end
    local lobby = f.lobby
    local st = store()
    local level = LEVELS[tonumber(st.level) or 0] and st.level or 2
    if lobby.level.value ~= level then lobby.level:Select(level, true) end
    local r = botRecord(level)
    lobby.levelNote:SetText(LEVELS[level].name .. ": " .. LEVELS[level].blurb)
    if r.w + r.l + r.d == 0 then
        lobby.levelRecord:SetText("You haven't played " .. LEVELS[level].name .. " yet.")
    else
        lobby.levelRecord:SetText(("Against %s: won %d, lost %d, drawn %d."):format(LEVELS[level].name, r.w, r.l, r.d))
    end
    local waiting = waitingOn()
    if waiting then
        lobby.note:SetText("Waiting for " .. paintName(waiting) .. " to answer...")
        lobby.challenge:SetLabel("Cancel")
    else
        lobby.note:SetText(T.inviteNote or "They need FojjiCore too.")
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
        lobby.recordFriends:SetText(("Against %s: won %d, lost %d."):format(paintName(bestName.name), bestName.w or 0, bestName.l or 0))
    else
        lobby.recordFriends:SetText("")
    end
end

showLobby = function()
    local f = win
    if not f then return end
    if not game and resumeSolo() then
        f.ShowGame()
        if game.pos.turn ~= game.me then startThinking() end
        return
    end
    f.lobby:Show()
    f.banner:Show()
    f.mine:Hide()
    f.theirs:Hide()
    f.menuButton:Hide()
    f.mainButton:Hide()
    f.giveUp:Hide()
    f.card:Close()
    paintBoard()
    paintMarks()
    setStatus("Pick an opponent.", SUBTLE)
    paintLobby()
end

paintTurn = function()
    local f, g = win, game
    if not (f and g) then return end
    local foe = foeText(g)
    if g.over then
        local iWon, draw = g.result == "win", g.result == "draw"
        f.mine:Cue(iWon and "WINNER" or nil, iWon, not iWon and not draw, false)
        f.theirs:Cue(not iWon and not draw and "WINNER" or nil, not iWon and not draw, iWon, false)
        local mine, theirs = g.pos.count[g.me], g.pos.count[3 - g.me]
        if draw then
            setStatus(("A draw, %d each."):format(mine), C.white, true)
        elseif g.why == "count" then
            if iWon then setStatus(("You win, %d to %d!"):format(mine, theirs), GOLD, true)
            else setStatus(("%s wins, %d to %d."):format(foe, theirs, mine), SOFT_RED, true) end
        elseif g.why == "resign" then
            if iWon then setStatus(foe .. " gave up. You win!", GOLD, true) else setStatus("You gave up.", SOFT_RED, true) end
        else
            if iWon then setStatus(foe .. " left. You win!", GOLD, true) else setStatus("You left the game.", SOFT_RED, true) end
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
    local mine = g.pos.turn == g.me
    if mine then
        f.mine:Cue("YOUR TURN", true, false, true)
        f.theirs:Cue(nil, false, true, false)
        setStatus(g.note or "Hover over a marker to see which discs flip.", GOLD, g.note ~= nil)
    else
        f.mine:Cue(nil, false, true, false)
        if g.mode == "bot" then
            f.theirs:Cue("THINKING", true, false, true)
            setStatus(g.note or (foe .. " is thinking..."), C.white, g.note ~= nil)
        else
            f.theirs:Cue("THEIR TURN", true, false, true)
            setStatus(g.note or ("Waiting for " .. foe .. "."), C.white, g.note ~= nil)
        end
    end
end

paintFooter = function()
    local f, g = win, game
    if not (f and g) then return end
    f.menuButton:Show()
    f.giveUp:SetShown(not g.over)
    local again = g.over and (g.mode == "bot" or (g.session == D:Session() and not g.session.gone and not (g.asked and waitingOn())))
    f.mainButton:SetShown(again and true or false)
    if again then
        local label = g.mode == "bot" and "Play again" or "Rematch"
        if f.mainLabel ~= label then f.mainLabel = label f.mainButton:SetLabel(label) f.mainButton:SetWidth(124) end
    end
end

local function tintOf(name)
    local hex = Games.ClassHex(name, true)
    local r, g, b = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
    if r and g and b then return { r / 255, g / 255, b / 255 }, hex end
    return { 1, 1, 1 }, hex
end

-- repaints everything for the game in progress; full = rebuild the board too (nothing turning)
paint = function(full)
    local f, g = win, game
    if not (f and g) then return end
    f.lobby:Hide()
    f.banner:Hide()
    f.mine:Show()
    f.theirs:Show()
    local me = UnitName("player") or "You"
    local myTint, myHex = tintOf(me)
    local count = g.pos.count
    if g.mode == "bot" then
        f.theirs:Set(LEVELS[g.level].name, 3 - g.me, count[3 - g.me], SIDE_TINT[3 - g.me])
    else
        f.theirs:Set(paintName(g.foe), 3 - g.me, count[3 - g.me], (tintOf(shortName(g.foe))))
    end
    f.mine:Set("|cff" .. myHex .. me .. "|r", g.me, count[g.me], myTint)
    if full then paintBoard() end
    if g.over then
        if not g.carded then
            if full then openCard() elseif not ending.on then ending.on, ending.t = true, 0 startLoop() end
        elseif f.card:IsOpen() and g.asked then
            f.card:Close()
        end
    else
        f.card:Close()
    end
    paintTurn()
    paintFooter()
    paintMarks()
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
    return { game = game, ai = ai, turns = turnCount, bursts = burstLive, ending = ending, win = win,
        loop = win and win.loop and win.loop:On() or false, invite = waitingOn() }
end

-- ---------------------------------------------------------------- the games menu
Games.Register({
    key = "reversi", name = "Light and Shadow", category = "party", order = 40, players = "1-2",
    desc = "Flip their discs to your colour. Most discs wins.",
    cover = "cover-reversi", theme = "reversi",
    slash = { "reversi", "lightshadow" },
    draw = function(tile)
        if tile.lsDone then return end
        tile.lsDone = true
        local a = tile:CreateTexture(nil, "ARTWORK", nil, 1)
        a:SetSize(26, 26)
        a:SetPoint("CENTER", -6, 5)
        a:SetTexture(DISC, nil, nil, "TRILINEAR")
        discCoords(a, LIGHT)
        local b = tile:CreateTexture(nil, "ARTWORK", nil, 2)
        b:SetSize(26, 26)
        b:SetPoint("CENTER", 6, -5)
        b:SetTexture(DISC, nil, nil, "TRILINEAR")
        discCoords(b, SHADOW)
    end,
    open = function(arg) T.Toggle(arg) end,
    isOpen = function() return T.IsOpen() end,
    status = function()
        local out = {}
        local st = FojjiCoreDB and FojjiCoreDB.reversi
        if st and (st.w or 0) + (st.l or 0) + (st.d or 0) > 0 then
            out.stat = ("Won %d, lost %d"):format(st.w or 0, st.l or 0)
        end
        if game and game.mode == "duel" and not game.over then
            if myTurn() then out.badge, out.badgeText = "turn", "Your turn" else out.badge, out.badgeText = "live", "Their turn" end
        end
        return out
    end,
})
