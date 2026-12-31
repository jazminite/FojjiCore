local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not (FDJ and Games.Tables) then return end
local MEDIA = Games.Media
local min = math.min

local T = {}
Games.Totems = T

local COLS, ROWS = 7, 6
local EMBER, TIDE = 1, 2
local SIDE_TINT = { { 1.00, 0.58, 0.30 }, { 0.45, 0.78, 1.00 } }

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
local LINE_STEPS = { 1, 9, 10, 8 }
local function lineThrough(b, i, p)
    for _, d in ipairs(LINE_STEPS) do
        local lo, hi = i, i
        while b[lo - d] == p do lo = lo - d end
        while b[hi + d] == p do hi = hi + d end
        if (hi - lo) / d >= 3 then
            local first = math.max(lo, i - 3 * d)
            if first + 3 * d > hi then first = hi - 3 * d end
            return { first, first + d, first + 2 * d, first + 3 * d }
        end
    end
    return nil
end
local function sideToMove(pos) return pos.n % 2 == 0 and EMBER or TIDE end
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

local ORDER = { 4, 3, 5, 2, 6, 1, 7 }
local PIECE = { 1, 5 }
local WIN, INF = 100000, 1000000
local TT_OFFSET = 200000
local SLICE_MS = 5
local windows, windowCount
local zobrist
local lineValue
local sCells, sH = {}, {}
local sN, sKey, sNodes, sCap, sAbort, sT0, sSliced, sTable = 0, 0, 0, 0, false, 0, false, nil
local sDeadline
local cellLines, cellLineCount
local lineSum = {}
local oddRow
local sScore = 0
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
        pick = rootOrder[random(1, n)]
    elseif plan.depth < 10 then
        local best = rootPass(side, plan.depth, true)
        if best then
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

local Tables = Games.Tables
T.key, T.kind, T.name, T.options = "totems", "C4", "Four Totems", "7x6"
T.order, T.first, T.ranks = 3, EMBER, { "Peon", "Grunt", "Far Seer" }
T.rule = "Drop your totems. Four in a row wins."
T.help = {
    "Line up four of your totems to win.",
    "Any direction counts, even diagonal.",
    "The Searing Totem always goes first.",
    "Against a friend, each turn has 60 seconds.",
}
T.Greet, T.linger, T.above = "roar", 1.3, 0
T.New, T.Side, T.Think, T.MovesText = newPos, sideToMove, think, movesText
local FACES = { 10222, Games.Stage.DOUBLES.Orc[1], 11429 }
function T.RankName(level) return T.ranks[level] end
function T.Face(level) return FACES[level] end
function T.FoeTint(g)
    local mine = g and g.me or T.Store().botFirst and TIDE or EMBER
    return SIDE_TINT[3 - mine]
end
function T.Emblem() return 7 end
function T.Slice() sT0 = debugprofilestop() end
function T.Any(pos)
    for _, c in ipairs(ORDER) do if canPlay(pos, c) then return c end end
end
function T.Read(pos, move)
    if type(move) == "string" then
        move = move:match("^%d$") and tonumber(move)
        move = move and move + 1
    end
    return canPlay(pos, move) and move or nil
end
function T.Write(col) return ("%d"):format(col - 1) end
local function outcome(pos, ended, i, side)
    if ended == "win" then return ended, side, "four", lineThrough(pos.cells, i, side) end
    if ended then return ended, 0, "draw" end
end
function T.Apply(pos, col)
    local step = {}
    local i, ended, side = drop(pos, col)
    step.cell, step.side = i, side
    step.ended, step.winner, step.why, step.line = outcome(pos, ended, i, side)
    return step
end
function T.FromText(text)
    local pos, ended, last, side = fromText(text)
    return pos, outcome(pos, ended, last, side)
end
function T.Info(g, mine)
    local side, r = mine and g.me or 3 - g.me, T.Record(g)
    local n = mine and r.w or r.l
    return { piece = 6 + side, count = n, unit = n == 1 and "win" or "wins" }
end
function T.Mood(g, step)
    local pos, side, threats = g.pos, step.side, 0
    for c = 1, COLS do if canPlay(pos, c) and wins(pos.cells, cellIndex(c, pos.h[c] + 1), side) then threats = threats + 1 end end
    if threats > 1 then return "big" end
    return wins(pos.cells, step.cell, 3 - side) and "good" or nil
end
function T.Reason(g, foe)
    local won = g.result == "win"
    if g.why == "four" then return won and "Four in a row" or Tables.Say("%s lined up four", foe) end
    if g.why == "time" then return won and Tables.Say("%s ran out of time", foe) or "You ran out of time" end
    return "The rack is full"
end

local TURN, GRACE, LOW = 60, 20, 10
local CLOCK, ticker = {}, nil
for i = 0, TURN do CLOCK[i] = ("%d:%02d"):format(math.floor(i / 60), i % 60) end
local function timed(g) return g ~= nil and g.mode == "duel" and g.timed == true and not g.over and T.Duel:Session() == g.session end
local function left(g) return TURN - (GetTime() - (g.turnAt or GetTime())) end
local function saveTurn(g)
    T.Store().turn = timed(g) and { id = g.session.id, n = g.pos.n, at = g.began } or nil
end
local function runOut(g)
    if not T.MyTurn() then return false end
    local open = {}
    for c = 1, COLS do if canPlay(g.pos, c) then open[#open + 1] = c end end
    if #open == 0 or not T.Play(open[math.random(#open)]) then return false end
    g.note = "Out of time. A totem was dropped for you"
    T.Send("U", g.pos.n)
    Tables.Changed(T)
    if not Tables.Seen(T) then Games.Base.Print(Tables.Say("%s: you ran out of time, so a totem was dropped for you.", T.name)) end
    return true
end
local function tick()
    local g = T.game
    if not timed(g) then
        if ticker then ticker:Cancel() ticker = nil end
        return
    end
    local secs = left(g)
    if T.OwnTurn() then
        if secs <= LOW and not g.warned then
            g.warned = true
            if Tables.Seen(T) then Tables.snd.Play("chess-lowtime") end
        end
        if secs <= 0 then runOut(g) return end
    elseif (secs <= -GRACE) ~= (g.late or false) then
        g.late = secs <= -GRACE
        Tables.Changed(T)
    end
    Tables.Ticked(T)
end
local function run() if not ticker then ticker = C_Timer.NewTicker(.25, tick) end end
local function newTurn(g, since, began)
    g.turnAt, g.warned, g.late = since or GetTime(), nil, nil
    g.began = began or time()
    saveTurn(g)
    if timed(g) then run() end
end
local function sayTimed(g, answer)
    if T.Duel:Session() ~= g.session then return end
    g.said = true
    T.Send("T", answer and 2 or 1)
end
function T.Clock(g)
    if not timed(g) then return end
    local secs = math.max(0, math.ceil(left(g)))
    return CLOCK[secs] or CLOCK[TURN], secs <= LOW, math.max(0, math.min(1, left(g) / TURN))
end
function T.OnBegin(g) g.turnAt, g.began = GetTime(), time() end
function T.OnStart(g)
    T.Store().turn = nil
    sayTimed(g)
end
function T.OnTurn(g, theirs)
    newTurn(g)
    if theirs and not g.said then sayTimed(g) end
end
function T.OnFinish() T.Store().turn = nil end
function T.OnMessage(g, s, sub, rest)
    if g.over then return end
    if sub == "T" then
        if rest == "1" then sayTimed(g, true) end
        if not g.timed then
            g.timed = true
            saveTurn(g)
            run()
        end
    elseif sub == "U" then
        if tonumber(rest) == g.pos.n then g.note = Tables.Say("%s ran out of time", Tables.Paint(g.foe)) end
    elseif sub == "O" and g.timed then
        if tonumber(rest) ~= g.pos.n or not T.OwnTurn() or time() - (g.began or time()) < TURN then return end
        T.End(3 - g.me, "time")
        if not Tables.Seen(T) then Games.Base.Print(Tables.Say("%s: you ran out of time against %s.", T.name, Tables.Paint(s.foe))) end
    end
end
function T.OnRestore(g, s, had, moved, ended)
    if ended then return end
    if had then
        if moved then newTurn(g) end
        if not g.said then sayTimed(g) end
        return
    end
    local t = T.Store().turn
    if type(t) ~= "table" or tostring(t.id) ~= s.id then return end
    local at = t.n == g.pos.n and tonumber(t.at) or time()
    g.timed = true
    newTurn(g, GetTime() - math.min(math.max(0, time() - at), TURN - LOW), at)
end
function T.Resend(g) if g.why == "time" and g.result == "win" then T.Send("O", g.pos.n) end end
function T.CanClaim(g) return timed(g) and g.late == true and not T.OwnTurn() end
function T.Claim()
    local g = T.game
    if not T.CanClaim(g) then return false end
    T.Send("O", g.pos.n)
    T.End(g.me, "time")
    return true
end
T._clockTick = tick
T._timeOut = function() return T.game ~= nil and runOut(T.game) end

local CELL, POST, DISC = 60, 28, 60
local HELD, GRAVITY = 432, 4200
local GILT = { 1, .88, .45 }
local hover, rest = nil, 4

local function xy(i) return POST + (cellCol(i) - .5) * CELL, POST + (cellRow(i) - .5) * CELL end

function T.Build(host)
    local f = CreateFrame("Frame", nil, host)
    local view = { frame = f }
    local function layer(up)
        local l = CreateFrame("Frame", nil, f)
        l:SetAllPoints()
        l:SetFrameLevel(f:GetFrameLevel() + up)
        return l
    end
    local body, rack, over = layer(1), layer(3), layer(5)
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("BOTTOMLEFT", POST - 6, POST - 6)
    back:SetSize(COLS * CELL + 12, ROWS * CELL + 12)
    back:SetColorTexture(.040, .028, .024, .97)
    local front = rack:CreateTexture(nil, "ARTWORK")
    front:SetAllPoints()
    front:SetTexture(MEDIA .. "tt-totem", nil, nil, "TRILINEAR")
    view.guides = Tables.Guides(over, CELL - 5)
    local discs, falling, count, link, trail = {}, {}, 0, {}, {}
    local held, ghost = Tables.NewPiece(body, DISC, 7, 3), Tables.NewPiece(body, DISC, 7, 1)
    local landing = Tables.NewMark(over, "ring", CELL, true)
    view.landing, view.held = landing, held
    ghost:SetAlpha(.58)
    held:Hide()
    ghost:Hide()
    for k = 1, ROWS - 1 do
        trail[k] = Tables.NewMark(body, "halo", 27 - k * 3, false, "ARTWORK", 1)
    end
    local beam = over:CreateTexture(nil, "BACKGROUND")
    beam:SetSize(CELL, ROWS * CELL)
    beam:SetColorTexture(1, .82, .50, .12)
    beam:SetBlendMode("ADD")
    beam:Hide()
    local linkHost = CreateFrame("Frame", nil, over)
    linkHost:SetAllPoints()
    for k = 1, 4 do
        link[k] = Tables.NewMark(linkHost, "ring", CELL + 8, true, "ARTWORK", 2)
        link[k]:SetVertexColor(GILT[1], GILT[2], GILT[3])
    end
    local beat = Tables.Pulse(linkHost, .55, .55)
    local recent = Tables.NewMark(over, "ring", CELL - 2, true)
    recent:SetVertexColor(1, .95, .82, .9)
    local glow, bar
    if over.CreateLine then
        glow, bar = over:CreateLine(nil, "ARTWORK", nil, 3), over:CreateLine(nil, "ARTWORK", nil, 4)
        glow:SetColorTexture(1, .70, .25, .45)
        glow:SetThickness(13)
        bar:SetColorTexture(1, .95, .72, .95)
        bar:SetThickness(5)
        glow:Hide()
        bar:Hide()
    end
    local sparks = Tables.Sparks(over, 20, 22)
    local grow

    local function put(t, x, y)
        t:SetPoint("CENTER", f, "BOTTOMLEFT", x, y)
        t:Show()
    end
    local function lay(i, side)
        local t = discs[i]
        if not t then
            t = Tables.NewPiece(body, DISC, 7)
            discs[i] = t
        end
        Tables.Piece(t, 6 + side)
        t:SetVertexColor(1, 1, 1)
        t:SetDesaturated(false)
        put(t, xy(i))
        return t
    end
    local function draw(line, u)
        if not bar then return end
        local x1, y1 = xy(line[1])
        local x2, y2 = xy(line[4])
        for _, l in ipairs({ glow, bar }) do
            l:SetStartPoint("BOTTOMLEFT", f, x1, y1)
            l:SetEndPoint("BOTTOMLEFT", f, x1 + (x2 - x1) * u, y1 + (y2 - y1) * u)
            l:SetShown(u > .02)
        end
    end
    local function clear()
        for k = 1, 4 do link[k]:Hide() end
        beat:Set(false)
        if bar then glow:Hide() bar:Hide() end
        grow = nil
    end

    function view:Step(dt)
        if count > 0 then
            for k = count, 1, -1 do
                local d = falling[k]
                d.v = d.v - GRAVITY * dt
                d.y = d.y + d.v * dt
                local done = false
                if d.y <= d.to then
                    d.y = d.to
                    if d.hits == 0 then
                        Games.Glint(d.t, "ivory", 48, false, true)
                        Tables.snd.Play("arc-stone")
                    end
                    if d.hits < 2 and d.v < -160 and Games.Motion() then
                        d.v = -d.v * (d.hits == 0 and .30 or .22)
                        d.hits = d.hits + 1
                    else done = true end
                end
                put(d.t, d.x, d.y)
                if done then
                    falling[k], falling[count] = falling[count], d
                    count = count - 1
                end
            end
            if count == 0 then self:Marks(T.game) end
        end
        if grow then
            grow.u = min(1, grow.u + dt / .35)
            draw(grow.line, grow.u)
            if grow.u >= 1 then grow = nil end
        end
        local busy = sparks:Step(dt)
        return busy or grow ~= nil or count > 0, count > 0
    end
    function view:Settle(away)
        landing:Hide()
        self.guides:Clear()
        for k = 1, count do put(falling[k].t, falling[k].x, falling[k].to) end
        count = 0
        sparks:Clear()
        if grow then draw(grow.line, 1) grow = nil end
        if away then hover = nil end
    end
    function view:Paint(g)
        self:Settle()
        clear()
        for _, t in pairs(discs) do t:Hide() end
        for c = 1, g and COLS or 0 do
            for r = 1, g.pos.h[c] do lay(cellIndex(c, r), g.pos.cells[cellIndex(c, r)]) end
        end
    end
    function view:Move(_, step)
        self:Settle()
        local t = lay(step.cell, step.side)
        count = count + 1
        local d = falling[count] or {}
        falling[count] = d
        d.t, d.v, d.hits = t, 0, 0
        d.x, d.to = xy(step.cell)
        d.y = Games.Motion() and HELD or d.to
        put(t, d.x, d.y)
    end
    function view:End(g, now)
        if not g.line then return end
        for i, t in pairs(discs) do
            if g.pos.cells[i] == 3 - g.winner then
                t:SetVertexColor(.42, .42, .44)
                t:SetDesaturated(true)
            end
        end
        for k = 1, 4 do
            local x, y = xy(g.line[k])
            put(link[k], x, y)
            if not now then sparks:Burst(x, y, SIDE_TINT[g.winner], 5) end
        end
        beat:Set(true)
        if now or not Games.Motion() then draw(g.line, 1) else grow = { line = g.line, u = 0 } end
    end
    function view:Marks(g)
        g = g and (g.review or g)
        self.guides:Clear()
        local ready = g ~= nil and T.MyTurn()
        local c = hover
        local on = c and ready and canPlay(g.pos, c)
        if on then rest = c end
        local m = g and g.pos.n > 0 and count == 0 and not g.line and g.pos.moves[g.pos.n]
        if m then put(recent, xy(cellIndex(m, g.pos.h[m]))) else recent:Hide() end
        if not (g and g.over) then for k = 1, 4 do link[k]:Hide() end end
        beam:SetShown(on)
        held:SetShown(ready)
        if ready then
            Tables.Piece(held, 6 + g.me)
            held:SetDesaturated(c and not on or false)
            held:SetAlpha(on and 1 or c and .38 or .75)
            put(held, POST + ((c or rest) - .5) * CELL, HELD)
        end
        ghost:SetShown(on)
        landing:SetShown(on)
        local rows = 0
        if on then
            local i = cellIndex(c, g.pos.h[c] + 1)
            local x, y = xy(i)
            local tint = SIDE_TINT[g.me]
            beam:SetPoint("BOTTOMLEFT", x - CELL * .5, y - CELL * .5)
            beam:SetHeight((ROWS - g.pos.h[c]) * CELL)
            beam:SetColorTexture(tint[1], tint[2], tint[3], .15)
            Tables.Piece(ghost, 6 + g.me)
            put(ghost, x, y)
            landing:SetVertexColor(tint[1], tint[2], tint[3])
            put(landing, x, y)
            if count == 0 then
                rows = ROWS - g.pos.h[c] - 1
                for k = 1, rows do
                    trail[k]:SetVertexColor(tint[1], tint[2], tint[3], .95)
                    put(trail[k], x, y + k * CELL)
                end
                local line = lineThrough(g.pos.cells, i, g.me)
                for k = 1, line and 4 or 0 do put(link[k], xy(line[k])) end
                if not line and g.mode == "bot" and (g.practice or g.level == 1) then
                    for column = 1, COLS do
                        local row = g.pos.h[column] + (column == c and 2 or 1)
                        if row <= ROWS then
                            local nextCell = cellIndex(column, row)
                            if wins(g.pos.cells, nextCell, 3 - g.me) then
                                local tx, ty = xy(nextCell)
                                self.guides:Add(nextCell, true, tx, ty, 6 + 3 - g.me)
                            end
                        end
                    end
                end
            end
        end
        for k = rows + 1, #trail do trail[k]:Hide() end
    end

    for c = 1, COLS do
        local b = CreateFrame("Button", nil, over)
        b:SetSize(CELL, 476 - POST)
        b:SetPoint("BOTTOMLEFT", POST + (c - 1) * CELL, POST)
        b:SetFrameLevel(f:GetFrameLevel() + 7)
        b:SetScript("OnEnter", function() hover = c if T.game then view:Marks(T.game) end end)
        b:SetScript("OnLeave", function() if hover == c then hover = nil if T.game then view:Marks(T.game) end end end)
        b:SetScript("OnClick", function() T.Play(c) end)
    end
    return view
end

Tables.Add(T)
