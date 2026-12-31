local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not (FDJ and Games.Tables) then return end
local Kit, C = FDJ.Kit, FDJ.Colors

local T = {}
Games.Reversi = T

local SIZE = 8
local LIGHT, SHADOW = 1, 2
local SIDE_TINT = { { 1.00, 0.86, 0.45 }, { 0.72, 0.50, 1.00 } }
local floor, abs, min, max = math.floor, math.abs, math.min, math.max

local DIRS = { 1, -1, 10, -10, 11, -11, 9, -9 }
local function cellIndex(col, row) return row * 10 + col + 1 end
local function cellCol(i) return (i - 1) % 10 end
local function cellRow(i) return floor((i - 1) / 10) end
local function onBoard(i)
    if type(i) ~= "number" or i ~= floor(i) or i < 12 or i > 89 then return false end
    local c = (i - 1) % 10
    return c >= 1 and c <= 8
end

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
local function leader(pos)
    local l, s = pos.count[LIGHT], pos.count[SHADOW]
    return l > s and LIGHT or s > l and SHADOW or 0
end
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

local INF = 1000000
local WON = 20000
local TT_OFFSET = 40000
local SLICE_MS = 6
local SQUARES, ORDER = {}, {}
local WEIGHT = {}
local CORNERS = {
    { 12, 23, 13, 22, 1, 10 }, { 19, 28, 18, 29, -1, 10 }, { 82, 73, 83, 72, 1, -10 }, { 89, 78, 88, 79, -1, -10 },
}
local W_CORNER, W_DIAG, W_BESIDE, W_ANCHORED, W_MOVES, W_REACH = 90, -45, -14, 18, 10, 3
local zobrist, zSwap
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
            local c, r = min(col, 9 - col), min(row, 9 - row)
            local lo, hi = min(c, r), max(c, r)
            local w, pr
            if lo == 1 and hi == 1 then w, pr = 0, 100
            elseif lo == 2 and hi == 2 then w, pr = 0, -50
            elseif lo == 1 and hi == 2 then w, pr = 0, -20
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

local function evaluate(me)
    local b = sB
    local score = 0
    local discs = 0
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
            local safe = 0
            local j = cn[1] + cn[5]
            while b[j] == owner do safe = safe + 1 j = j + cn[5] end
            j = cn[1] + cn[6]
            while b[j] == owner do safe = safe + 1 j = j + cn[6] end
            local worth = W_CORNER + safe * W_ANCHORED
            if owner == 1 then score = score + worth else score = score - worth end
        end
    end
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
        pick = rootOrder[random(1, n)]
    elseif plan.depth < 10 then
        local best = rootPass(me, plan.depth, true)
        if best then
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

local Tables = Games.Tables
T.key, T.kind, T.name, T.options = "reversi", "LS", "Light and Shadow", "8x8"
T.order, T.first, T.skips, T.ranks = 2, SHADOW, true, { "Acolyte", "Exarch", "Prophet" }
T.rule = "Trap their discs to turn them. Most discs wins."
T.help = {
    "Trap their discs between two of yours to turn them.",
    "You can only play where at least one disc turns.",
    "A disc in a corner can never be turned back.",
    "Most discs at the end wins.",
}
T.Greet = "bow"
T.New, T.Think, T.MovesText = newPos, think, movesText
local FACES = { 2605, 2043, 6708 }
local CORNER = { [12] = true, [19] = true, [82] = true, [89] = true }
function T.RankName(level) return T.ranks[level] end
function T.Face(level) return FACES[level] end
function T.FoeTint(g)
    local mine = g and g.me or T.Store().botFirst and LIGHT or SHADOW
    return SIDE_TINT[3 - mine]
end
function T.Emblem() return 5 end
function T.Side(pos) return pos.turn end
function T.Slice() sT0 = debugprofilestop() end
function T.Any(pos) return legalMoves(pos)[1] end
function T.Read(pos, move)
    if type(move) == "string" then
        local c, r = move:match("^(%d)(%d)$")
        move = c and cellIndex(tonumber(c), tonumber(r))
    end
    return canPlay(pos, move) and move or nil
end
function T.Write(i) return ("%d%d"):format(cellCol(i), cellRow(i)) end
local function outcome(pos)
    if not pos.over then return end
    local winner = leader(pos)
    return winner == 0 and "draw" or "win", winner, "count"
end
function T.Apply(pos, i)
    local step = { cell = i }
    step.flips, step.skipped, step.over, step.side = play(pos, i)
    step.ended, step.winner, step.why = outcome(pos)
    return step
end
function T.FromText(text)
    local pos = fromText(text)
    return pos, outcome(pos)
end
function T.Note(g, step)
    if not step.skipped or step.ended then return end
    return Tables.Say(step.side == g.me and "%s can't move. You go again" or "You can't move. %s goes again", T.FoeText(g))
end
function T.Info(g, mine)
    local side = mine and g.me or 3 - g.me
    return { piece = 4 + side, count = g.pos.count[side] }
end
function T.Mood(_, step)
    if #step.flips >= 8 or CORNER[step.cell] then return "big" end
    return #step.flips >= 5 and "good" or nil
end
function T.Reason(g) return Tables.Say("%d discs to %d", g.pos.count[g.me], g.pos.count[3 - g.me]) end

local CELL, RIM, DISC = 56, 14, 53
local TURN, GAP, LAND = .30, .075, .16
local hover

local function xy(i) return RIM + (cellCol(i) - .5) * CELL, RIM + (cellRow(i) - .5) * CELL end

function T.Build(host)
    local f = CreateFrame("Frame", nil, host)
    local view = { frame = f }
    local art = f:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture(Games.Media .. "tt-light", nil, nil, "TRILINEAR")
    local function layer(up)
        local l = CreateFrame("Frame", nil, f)
        l:SetAllPoints()
        l:SetFrameLevel(f:GetFrameLevel() + up)
        return l
    end
    local body, over = layer(1), layer(3)
    view.guides = Tables.Guides(over, CELL - 6)
    local forecast = {}
    local discs, open, rings, spots, catch = {}, {}, {}, {}, {}
    local turning, count, bursts, live = {}, 0, {}, 0
    local ghost = Tables.NewPiece(over, DISC, 5, 2)
    ghost:SetVertexColor(.93, .93, .95)
    ghost:Hide()
    local last = Tables.NewMark(over, "frame", CELL, false, "ARTWORK", 3)
    last:SetVertexColor(1, .95, .82, .98)
    local worth = Tables.Badge(over, 40, 19)
    worth:SetPoint("CENTER", ghost)
    view.worth = worth

    local function put(t, i)
        local x, y = xy(i)
        t:SetPoint("CENTER", f, "BOTTOMLEFT", x, y)
        t:Show()
    end
    local function lay(i, side)
        local t = discs[i]
        if not t then
            t = Tables.NewPiece(body, DISC, 5)
            discs[i] = t
        end
        Tables.Piece(t, 4 + side)
        t:SetSize(DISC, DISC)
        t:SetAlpha(1)
        put(t, i)
        return t
    end
    local function enqueue(t, i, delay, secs, side, far)
        count = count + 1
        local d = turning[count] or {}
        turning[count] = d
        d.t, d.i, d.age, d.secs, d.side, d.far = t, i, -delay, secs, side, far
    end
    local function flare(i, side)
        local s
        for _, b in ipairs(bursts) do if b.life <= 0 then s = b break end end
        if not s then
            if #bursts >= 24 then return end
            s = { t = Tables.NewMark(over, "burst", CELL, true, "OVERLAY") }
            bursts[#bursts + 1] = s
        end
        local tint = SIDE_TINT[side]
        s.life, live = .36, live + 1
        s.t:SetVertexColor(tint[1], tint[2], tint[3])
        s.t:SetAlpha(.9)
        put(s.t, i)
    end
    local function turn(d, p, done, first)
        if not d.side then
            local size = DISC * (done and 1 or .55 + .45 * p + .22 * math.sin(p * math.pi))
            d.t:SetSize(size, size)
            d.t:SetAlpha(done and 1 or min(1, p * 3))
            return
        end
        if p >= .5 and not d.shown then
            d.shown = true
            Tables.Piece(d.t, 4 + d.side)
            flare(d.i, d.side)
            if first then Tables.snd.Play("sf-note" .. min(20, 3 + d.far * 2)) end
        end
        local lift = done and 1 or 1 + .14 * math.sin(p * math.pi)
        d.t:SetSize(done and DISC or max(1, DISC * abs(math.cos(p * math.pi)) * lift), DISC * lift)
    end

    function view:Step(dt)
        if count > 0 then
            local first = true
            for k = count, 1, -1 do
                local d = turning[k]
                d.age = d.age + dt
                if d.age > 0 then
                    local p = min(1, d.age / d.secs)
                    local was = d.shown
                    turn(d, p, p >= 1, first)
                    if d.shown ~= was then first = false end
                    if p >= 1 then
                        turning[k], turning[count] = turning[count], d
                        d.shown = nil
                        count = count - 1
                    end
                end
            end
            if count == 0 then self:Marks(T.game) end
        end
        for k = 1, live > 0 and #bursts or 0 do
            local s = bursts[k]
            if s.life > 0 then
                s.life = s.life - dt
                local p = 1 - s.life / .36
                if s.life <= 0 then
                    s.t:Hide()
                    live = live - 1
                else
                    s.t:SetSize(CELL * (.7 + p), CELL * (.7 + p))
                    s.t:SetAlpha(.9 * (1 - p) * (1 - p))
                end
            end
        end
        return count > 0 or live > 0, count > 0
    end
    function view:Settle(away)
        worth:Hide()
        self.guides:Clear()
        for k = 1, count do
            local d = turning[k]
            if d.side then Tables.Piece(d.t, 4 + d.side) end
            d.t:SetSize(DISC, DISC)
            d.t:SetAlpha(1)
            d.shown = nil
        end
        for _, s in ipairs(bursts) do s.life = 0 s.t:Hide() end
        count, live = 0, 0
        if away then hover = nil end
    end
    function view:Paint(g)
        self:Settle()
        for _, t in pairs(discs) do t:Hide() end
        for k = 1, 64 do
            local i = cellIndex((k - 1) % 8 + 1, floor((k - 1) / 8) + 1)
            if g and g.pos.cells[i] ~= 0 then lay(i, g.pos.cells[i]) end
        end
    end
    function view:Move(_, step)
        self:Settle()
        Tables.snd.Play("arc-click")
        local i, side = step.cell, step.side
        local t = lay(i, side)
        if not Games.Motion() then
            for _, j in ipairs(step.flips) do lay(j, side) end
            return
        end
        t:SetSize(DISC * .55, DISC * .55)
        t:SetAlpha(0)
        enqueue(t, i, 0, LAND)
        for _, j in ipairs(step.flips) do
            local far = max(abs(cellCol(j) - cellCol(i)), abs(cellRow(j) - cellRow(i)))
            enqueue(lay(j, 3 - side), j, LAND * .6 + (far - 1) * GAP, TURN, side, far)
        end
    end
    local function place(k)
        local o = open[k]
        if not o then
            o = { disc = Tables.NewPiece(over, DISC, 5, 1), ring = Tables.NewMark(over, "ring", DISC + 6, true, "ARTWORK", 2) }
            open[k] = o
        end
        return o
    end
    function view:End() end
    function view:Marks(g)
        g = g and (g.review or g)
        self.guides:Clear()
        local n, turned = 0, 0
        if T.MyTurn() then
            legalMoves(g.pos, spots)
            local tint = SIDE_TINT[g.me]
            n = #spots
            for k = 1, n do
                local o, lit = place(k), spots[k] == hover
                Tables.Piece(o.disc, 4 + g.me)
                o.disc:SetAlpha(lit and 0 or .16)
                o.ring:SetVertexColor(tint[1], tint[2], tint[3], lit and 1 or .60)
                put(o.disc, spots[k])
                put(o.ring, spots[k])
            end
            if hover and canPlay(g.pos, hover) then
                Tables.Piece(ghost, 4 + g.me)
                put(ghost, hover)
                if count == 0 then turned = canPlay(g.pos, hover, catch) end
            else ghost:Hide() end
        else ghost:Hide() end
        for k = n + 1, #open do
            open[k].disc:Hide()
            open[k].ring:Hide()
        end
        for k = 1, turned do
            if not rings[k] then
                rings[k] = Tables.NewMark(over, "ring", DISC + 9, false, "ARTWORK", 4)
                rings[k]:SetVertexColor(.51, .98, 1)
            end
            put(rings[k], catch[k])
        end
        for k = turned + 1, #rings do rings[k]:Hide() end
        if turned > 0 and g.mode == "bot" and (g.practice or g.level == 1) then
            for i = 1, 100 do forecast[i] = g.pos.cells[i] end
            forecast[hover] = g.me
            for k = 1, turned do forecast[catch[k]] = g.me end
            for corner in pairs(CORNER) do
                if corner == hover then self.guides:Add(corner, false, xy(corner))
                elseif forecast[corner] == 0 and gather(forecast, corner, 3 - g.me, scratch) > 0 then
                    local x, y = xy(corner)
                    self.guides:Add(corner, true, x, y, 4 + 3 - g.me)
                end
            end
        end
        worth:SetShown(turned > 0)
        if turned > 0 then worth.value:SetText("+" .. turned) end
        if g and g.pos.last and turned == 0 then put(last, g.pos.last) else last:Hide() end
    end

    for k = 1, 64 do
        local i = cellIndex((k - 1) % 8 + 1, floor((k - 1) / 8) + 1)
        local b = CreateFrame("Button", nil, over)
        b:SetSize(CELL, CELL)
        b:SetPoint("CENTER", f, "BOTTOMLEFT", xy(i))
        b:SetFrameLevel(f:GetFrameLevel() + 5)
        b:SetScript("OnEnter", function() hover = i if T.game then view:Marks(T.game) end end)
        b:SetScript("OnLeave", function() if hover == i then hover = nil if T.game then view:Marks(T.game) end end end)
        b:SetScript("OnClick", function() T.Play(i) end)
    end
    return view
end

Tables.Add(T)
