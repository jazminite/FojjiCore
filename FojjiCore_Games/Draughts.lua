local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not (FDJ and Games.Tables) then return end
local MEDIA = Games.Media
local floor, max = math.floor, math.max

local W = {}
Games.Draughts = W

local NAME = "War Table"
local HORDE, ALLIANCE = 1, 2
local FACTION_TINT = { { 1.00, 0.36, 0.26 }, { 0.42, 0.68, 1.00 } }
local RANKS = { { "Scout", "Legionnaire", "High Warlord" }, { "Private", "Knight", "Grand Marshal" } }
local QUIET_PLIES = 80

local function myFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Horde" and HORDE or ALLIANCE
end
local function levelName(level) return RANKS[3 - myFaction()][level] or RANKS[1][2] end

local SQ, NUM, ROW, COL, IDX, CROWN = {}, {}, {}, {}, {}, {}
local CHARS = "abcdefghijklmnopqrstuvwxyzABCDEF"
local CH, UNCH = {}, {}
for i = 1, 55 do CROWN[i] = 0 end
for r = 0, 7 do
    for k = 0, 3 do
        local i = r * 4 + k + 11 + floor(r / 2)
        local c = r % 2 == 0 and 2 * k + 1 or 2 * k
        local q = r * 4 + k + 1
        SQ[q], NUM[i], ROW[i], COL[i] = i, q, r, c
        IDX[r * 8 + c] = i
        CH[i] = CHARS:sub(q, q)
        UNCH[CH[i]] = i
        if r == 7 then CROWN[i] = 1 elseif r == 0 then CROWN[i] = 2 end
    end
end
local DIRS = { { 4, 5 }, { 4, 5, -4, -5 }, { -4, -5 }, { 4, 5, -4, -5 } }

local Z, ZSIDE
local function prepare()
    if Z then return end
    local seed = 20251115
    local function rnd()
        seed = (seed * 16807) % 2147483647
        return seed
    end
    Z = {}
    for kind = 1, 4 do
        Z[kind] = {}
        for i = 1, 55 do Z[kind][i] = rnd() * 4096 + rnd() % 4096 end
    end
    ZSIDE = rnd() * 4096 + rnd() % 4096
end
local function keyOf(cells, side)
    prepare()
    local key = side == 2 and ZSIDE or 0
    for q = 1, 32 do
        local i = SQ[q]
        local v = cells[i]
        if v ~= 0 then key = key + Z[v][i] end
    end
    return key
end

local function emptyPos(side)
    local pos = { cells = {}, side = side or 1, n = 0, quiet = 0, moves = {}, seen = {} }
    for i = 1, 55 do pos.cells[i] = 9 end
    for q = 1, 32 do pos.cells[SQ[q]] = 0 end
    return pos
end
local function note(pos)
    local key = keyOf(pos.cells, pos.side)
    local times = (pos.seen[key] or 0) + 1
    pos.seen[key] = times
    return times
end
local function newPos()
    local pos = emptyPos(1)
    for q = 1, 32 do
        local i = SQ[q]
        pos.cells[i] = ROW[i] <= 2 and 1 or ROW[i] >= 5 and 3 or 0
    end
    note(pos)
    return pos
end
local function setup(list, side)
    local pos = emptyPos(side)
    for _, p in ipairs(list) do pos.cells[IDX[p[1] * 8 + p[2]]] = p[3] end
    note(pos)
    return pos
end

local function newMove(path, caps, crown)
    local m = { path = {}, caps = {}, crown = crown and true or false }
    local text = {}
    for k = 1, #path do m.path[k] = path[k] text[k] = CH[path[k]] end
    for k = 1, #caps do m.caps[k] = caps[k] end
    m.text = table.concat(text)
    return m
end
local function ruleJumps(cells, i, kind, side, path, caps, out)
    local found = false
    local dirs = DIRS[kind]
    local e1, e2 = 3, 4
    if side == 2 then e1, e2 = 1, 2 end
    for d = 1, #dirs do
        local mid = i + dirs[d]
        local to = mid + dirs[d]
        local v = cells[mid]
        if (v == e1 or v == e2) and cells[to] == 0 then
            found = true
            cells[mid] = 8
            path[#path + 1], caps[#caps + 1] = to, mid
            local crown = kind % 2 == 1 and CROWN[to] == side
            if crown or not ruleJumps(cells, to, kind, side, path, caps, out) then
                out[#out + 1] = newMove(path, caps, crown)
            end
            path[#path], caps[#caps] = nil, nil
            cells[mid] = v
        end
    end
    return found
end
local function legal(pos)
    if pos.legal then return pos.legal end
    local out, cells, side = {}, pos.cells, pos.side
    for q = 1, 32 do
        local i = SQ[q]
        local v = cells[i]
        if v ~= 0 and (v <= 2 and 1 or 2) == side then
            cells[i] = 0
            ruleJumps(cells, i, v, side, { i }, {}, out)
            cells[i] = v
        end
    end
    pos.forced = #out > 0
    if not pos.forced then
        for q = 1, 32 do
            local i = SQ[q]
            local v = cells[i]
            if v ~= 0 and (v <= 2 and 1 or 2) == side then
                local dirs = DIRS[v]
                for d = 1, #dirs do
                    local to = i + dirs[d]
                    if cells[to] == 0 then
                        out[#out + 1] = newMove({ i, to }, {}, v % 2 == 1 and CROWN[to] == side)
                    end
                end
            end
        end
    end
    pos.legal = out
    return out
end
local function findMove(pos, text)
    if type(text) ~= "string" then return nil end
    local list = legal(pos)
    for k = 1, #list do if list[k].text == text then return list[k] end end
    return nil
end
local function countPieces(pos)
    local a, b = 0, 0
    for q = 1, 32 do
        local v = pos.cells[SQ[q]]
        if v == 1 or v == 2 then a = a + 1 elseif v == 3 or v == 4 then b = b + 1 end
    end
    return a, b
end
local function apply(pos, m)
    local cells = pos.cells
    local path = m.path
    local from, to = path[1], path[#path]
    local kind = cells[from]
    cells[from] = 0
    for k = 1, #m.caps do cells[m.caps[k]] = 0 end
    cells[to] = m.crown and kind + 1 or kind
    pos.n = pos.n + 1
    pos.moves[pos.n] = m.text
    local mover = pos.side
    pos.side = 3 - mover
    pos.legal, pos.forced, pos.last = nil, nil, m
    if #m.caps > 0 or kind % 2 == 1 then
        pos.quiet, pos.seen = 0, {}
    else
        pos.quiet = pos.quiet + 1
    end
    local times = note(pos)
    if #legal(pos) == 0 then
        local a, b = countPieces(pos)
        return "win", mover, (mover == 1 and b or a) == 0 and "wiped" or "stuck"
    end
    if times >= 3 then return "draw", 0, "repeat" end
    if pos.quiet >= QUIET_PLIES then return "draw", 0, "quiet" end
    return nil, mover
end
local function movesText(pos) return table.concat(pos.moves, ",", 1, pos.n) end
local function fromText(text)
    local pos = newPos()
    local ended, winner, why
    for word in tostring(text or ""):gmatch("[^,]+") do
        if ended then break end
        local m = findMove(pos, word)
        if not m then break end
        ended, winner, why = apply(pos, m)
    end
    return pos, ended, winner, why
end
W._rules = { newPos = newPos, setup = setup, legal = legal, apply = apply, findMove = findMove, fromText = fromText,
    movesText = movesText, countPieces = countPieces, keyOf = keyOf, IDX = IDX, SQ = SQ, ROW = ROW, COL = COL, CH = CH }

local WIN, INF = 100000, 1000000
local TT_OFFSET = 200000
local SLICE_MS = 6
local MAXPLY = 56
local MAN, KING, GUARD = 100, 150, 7
local B = {}
local LISTS = {}
local PM1, PM2, PK
local sKey, sNodes, sCap, sAbort, sT0, sSliced, sDeadline = 0, 0, 0, false, 0, false, nil
local sTable, sPath, sHist
local killer1, killer2 = {}, {}
local gL, gFrom, gKind, gMan, gSide, gE1, gE2
local jCaps, jKinds = {}, {}

local function listAt(ply)
    local L = LISTS[ply]
    if not L then
        L = { n = 0, from = {}, to = {}, ncap = {}, crown = {}, caps = {}, kinds = {}, score = {}, ord = {} }
        LISTS[ply] = L
    end
    return L
end
local function prepareSearch()
    prepare()
    if PM1 then return end
    PM1, PM2, PK = {}, {}, {}
    local ADVANCE = { [0] = 0, 1, 3, 5, 8, 12, 17, 0 }
    for i = 1, 55 do PM1[i], PM2[i], PK[i] = 0, 0, 0 end
    for q = 1, 32 do
        local i = SQ[q]
        local r, c = ROW[i], COL[i]
        local mid = (c >= 2 and c <= 5) and 3 or 0
        PM1[i] = ADVANCE[r] + ((r >= 2 and r <= 5) and mid or 0)
        PM2[i] = ADVANCE[7 - r] + ((r >= 2 and r <= 5) and mid or 0)
        local edge = max(math.abs(r - 3.5), math.abs(c - 3.5))
        PK[i] = edge < 1 and 12 or edge < 2 and 8 or edge < 3 and 3 or 0
        if (r == 0 and c == 7) or (r == 7 and c == 0) then PK[i] = -8 end
    end
end

local function evaluate()
    local b = B
    local s, m1, k1, m2, k2 = 0, 0, 0, 0, 0
    for i = 11, 45 do
        local v = b[i]
        if v ~= 0 then
            if v == 1 then m1 = m1 + 1 s = s + PM1[i]
            elseif v == 3 then m2 = m2 + 1 s = s - PM2[i]
            elseif v == 2 then k1 = k1 + 1 s = s + PK[i]
            elseif v == 4 then k2 = k2 + 1 s = s - PK[i] end
        end
    end
    local a, z = m1 * MAN + k1 * KING, m2 * MAN + k2 * KING
    s = s + a - z
    if m2 > 0 then
        if b[11] == 1 then s = s + GUARD end
        if b[12] == 1 then s = s + GUARD end
        if b[13] == 1 then s = s + GUARD end
        if b[14] == 1 then s = s + GUARD end
    end
    if m1 > 0 then
        if b[42] == 3 then s = s - GUARD end
        if b[43] == 3 then s = s - GUARD end
        if b[44] == 3 then s = s - GUARD end
        if b[45] == 3 then s = s - GUARD end
    end
    if a ~= z then
        local total = m1 + k1 + m2 + k2
        s = s + floor((a - z) * (24 - total) / 40)
    end
    return s
end

local function jumps(i, depth)
    local found = false
    local b = B
    local dirs = DIRS[gKind]
    for d = 1, #dirs do
        local step = dirs[d]
        local mid = i + step
        local v = b[mid]
        if v == gE1 or v == gE2 then
            local to = mid + step
            if b[to] == 0 then
                found = true
                b[mid] = 8
                jCaps[depth], jKinds[depth] = mid, v
                local crown = gMan and CROWN[to] == gSide
                if crown or not jumps(to, depth + 1) then
                    local L = gL
                    local n = L.n + 1
                    L.n = n
                    L.from[n], L.to[n], L.ncap[n], L.crown[n] = gFrom, to, depth, crown
                    local base = (n - 1) * 12
                    local cs, ks = L.caps, L.kinds
                    for k = 1, depth do cs[base + k], ks[base + k] = jCaps[k], jKinds[k] end
                end
                b[mid] = v
            end
        end
    end
    return found
end
local function gen(L, side, capsOnly)
    L.n = 0
    local b = B
    local man, king, e1, e2, f1, f2 = 1, 2, 3, 4, 4, 5
    if side == 2 then man, king, e1, e2, f1, f2 = 3, 4, 1, 2, -4, -5 end
    gL, gSide, gE1, gE2 = L, side, e1, e2
    for i = 11, 45 do
        local v = b[i]
        if v == man or v == king then
            local m = b[i + f1]
            local go = (m == e1 or m == e2) and b[i + f1 + f1] == 0
            if not go then
                m = b[i + f2]
                go = (m == e1 or m == e2) and b[i + f2 + f2] == 0
                if not go and v == king then
                    m = b[i - f1]
                    go = (m == e1 or m == e2) and b[i - f1 - f1] == 0
                    if not go then
                        m = b[i - f2]
                        go = (m == e1 or m == e2) and b[i - f2 - f2] == 0
                    end
                end
            end
            if go then
                gFrom, gKind, gMan = i, v, v == man
                b[i] = 0
                jumps(i, 1)
                b[i] = v
            end
        end
    end
    if L.n > 0 then return L.n, true end
    if capsOnly then return 0, false end
    local n = 0
    local from, to, ncap, crown = L.from, L.to, L.ncap, L.crown
    for i = 11, 45 do
        local v = b[i]
        if v == man then
            local t = i + f1
            if b[t] == 0 then n = n + 1 from[n], to[n], ncap[n], crown[n] = i, t, 0, CROWN[t] == side end
            t = i + f2
            if b[t] == 0 then n = n + 1 from[n], to[n], ncap[n], crown[n] = i, t, 0, CROWN[t] == side end
        elseif v == king then
            local t = i + 4
            if b[t] == 0 then n = n + 1 from[n], to[n], ncap[n], crown[n] = i, t, 0, false end
            t = i + 5
            if b[t] == 0 then n = n + 1 from[n], to[n], ncap[n], crown[n] = i, t, 0, false end
            t = i - 4
            if b[t] == 0 then n = n + 1 from[n], to[n], ncap[n], crown[n] = i, t, 0, false end
            t = i - 5
            if b[t] == 0 then n = n + 1 from[n], to[n], ncap[n], crown[n] = i, t, 0, false end
        end
    end
    L.n = n
    return n, false
end

local function doMove(L, idx)
    local b = B
    local f, t = L.from[idx], L.to[idx]
    local kind = b[f]
    local nk = L.crown[idx] and kind + 1 or kind
    local before = sKey
    b[f] = 0
    b[t] = nk
    local key = before - Z[kind][f] + Z[nk][t]
    local nc = L.ncap[idx]
    if nc > 0 then
        local base = (idx - 1) * 12
        local cs, ks = L.caps, L.kinds
        for c = 1, nc do
            local s = cs[base + c]
            key = key - Z[ks[base + c]][s]
            b[s] = 0
        end
    end
    sKey = key
    return kind, before
end
local function undoMove(L, idx, kind, before)
    local b = B
    b[L.to[idx]] = 0
    b[L.from[idx]] = kind
    local nc = L.ncap[idx]
    if nc > 0 then
        local base = (idx - 1) * 12
        local cs, ks = L.caps, L.kinds
        for c = 1, nc do b[cs[base + c]] = ks[base + c] end
    end
    sKey = before
end

local function search(depth, alpha, beta, ply, side)
    local nodes = sNodes + 1
    sNodes = nodes
    if nodes % 128 == 0 then
        if nodes > sCap then sAbort = true end
        if sSliced and debugprofilestop() - sT0 > SLICE_MS then
            coroutine.yield()
            if sDeadline and GetTime() > sDeadline then sAbort = true end
        end
    end
    if sAbort then return 0 end
    local key = side == 1 and sKey or sKey + ZSIDE
    if sPath[key] then return 0 end
    local L = LISTS[ply] or listAt(ply)
    local n, caps = gen(L, side, depth <= 0)
    if n == 0 or ply >= MAXPLY then
        if depth > 0 and n == 0 then return ply - WIN end
        if side == 1 then return evaluate() end
        return -evaluate()
    end
    if depth < 0 then depth = 0 end
    if n == 1 then depth = depth + 1 end
    local first = 0
    local e = sTable[key]
    if e then
        first = e % 4096
        if floor(e / 16384) % 64 >= depth then
            local flag = floor(e / 4096) % 4
            local val = floor(e / 1048576) - TT_OFFSET
            if val > WIN - 200 then val = val - ply elseif val < 200 - WIN then val = val + ply end
            if flag == 0 then return val end
            if flag == 1 then
                if val >= beta then return val end
            elseif val <= alpha then
                return val
            end
        end
    end
    local from, to, ord, score = L.from, L.to, L.ord, L.score
    if n > 1 then
        if caps then
            local ncap, crown = L.ncap, L.crown
            for i = 1, n do
                ord[i] = i
                score[i] = (from[i] * 64 + to[i] == first) and 1e9 or (ncap[i] * 1000 + (crown[i] and 500 or 0))
            end
        else
            local k1, k2, hist = killer1[ply], killer2[ply], sHist
            for i = 1, n do
                local m = from[i] * 64 + to[i]
                ord[i] = i
                score[i] = m == first and 1e9 or m == k1 and 9e8 or m == k2 and 8e8 or (hist[m] or 0)
            end
        end
    else
        ord[1] = 1
    end
    sPath[key] = true
    local best, bestMove, a0 = -INF, 0, alpha
    for k = 1, n do
        local bi, bs = k, score[ord[k]]
        for j = k + 1, n do
            local s = score[ord[j]]
            if s > bs then bi, bs = j, s end
        end
        local idx = ord[bi]
        ord[bi] = ord[k]
        ord[k] = idx
        local kind, before = doMove(L, idx)
        local v
        if k == 1 then
            v = -search(depth - 1, -beta, -alpha, ply + 1, 3 - side)
        else
            local cut = (k > 3 and depth >= 3 and not caps) and 2 or 1
            v = -search(depth - cut, -alpha - 1, -alpha, ply + 1, 3 - side)
            if v > alpha and (cut > 1 or v < beta) and not sAbort then v = -search(depth - 1, -beta, -alpha, ply + 1, 3 - side) end
        end
        undoMove(L, idx, kind, before)
        if sAbort then
            sPath[key] = nil
            return 0
        end
        if v > best then
            best, bestMove = v, from[idx] * 64 + to[idx]
            if v > alpha then
                alpha = v
                if alpha >= beta then
                    if not caps then
                        if killer1[ply] ~= bestMove then killer2[ply] = killer1[ply] killer1[ply] = bestMove end
                        sHist[bestMove] = (sHist[bestMove] or 0) + depth * depth
                    end
                    break
                end
            end
        end
    end
    sPath[key] = nil
    local flag = best <= a0 and 2 or best >= beta and 1 or 0
    local val = best
    if val > WIN - 200 then val = val + ply elseif val < 200 - WIN then val = val - ply end
    sTable[key] = (val + TT_OFFSET) * 1048576 + (depth > 63 and 63 or depth) * 16384 + flag * 4096 + bestMove
    return best
end

local function loadSearch(pos)
    prepareSearch()
    for i = 1, 55 do B[i] = pos.cells[i] end
    sKey = keyOf(pos.cells, 1)
    sPath = {}
    for key in pairs(pos.seen) do sPath[key] = true end
end
W._eval = function(pos) loadSearch(pos) return evaluate() end

local function rootText(L, idx)
    local at = L.from[idx]
    local text = CH[at]
    local nc = L.ncap[idx]
    if nc == 0 then return text .. CH[L.to[idx]] end
    local base = (idx - 1) * 12
    for c = 1, nc do
        at = 2 * L.caps[base + c] - at
        text = text .. CH[at]
    end
    return text
end
W._gen = function(pos)
    loadSearch(pos)
    local L = listAt(0)
    local out = {}
    for k = 1, gen(L, pos.side) do out[k] = rootText(L, k) end
    return out
end

local rootScores, rootOrder = {}, {}
local function rootPass(L, n, side, depth, margin)
    local best = -INF
    for k = 1, n do
        local idx = rootOrder[k]
        local kind, before = doMove(L, idx)
        local floorScore = (not margin or best == -INF) and -INF or best - margin - 1
        local v = -search(depth - 1, -INF, -floorScore, 1, 3 - side)
        undoMove(L, idx, kind, before)
        if sAbort then
            for j = k, n do rootScores[rootOrder[j]] = -INF end
            if k > 1 then return best, true end
            return nil
        end
        rootScores[idx] = v
        if v > best then best = v end
    end
    return best
end

local LEVEL_PLAN = {
    { depth = 2, slip = 0.30, noise = 30, cap = 6000 },
    { depth = 4, slip = 0, noise = 8, cap = 40000 },
    { depth = 60, slip = 0, noise = 0, cap = 260000, soft = 130000, seconds = 2.4 },
}
local function think(pos, level, sliced, random)
    random = random or math.random
    local plan = LEVEL_PLAN[level] or LEVEL_PLAN[2]
    local moves = legal(pos)
    if #moves == 0 then return nil end
    W._lastThink = { nodes = 0, depth = 0, score = 0, level = level }
    if #moves == 1 then return moves[1] end
    if plan.slip > 0 and random() < plan.slip then return moves[random(1, #moves)] end
    loadSearch(pos)
    local side = pos.side
    sNodes, sCap, sAbort, sSliced = 0, plan.cap, false, sliced and true or false
    sTable, sHist = {}, {}
    for k = 0, MAXPLY do killer1[k], killer2[k] = nil, nil end
    sT0 = sliced and debugprofilestop() or 0
    local began = sliced and GetTime() or 0
    sDeadline = sliced and plan.seconds and (began + plan.seconds) or nil
    local L = listAt(0)
    local n = gen(L, side)
    for k = 1, n do rootOrder[k] = k end
    for k = #rootOrder, n + 1, -1 do rootOrder[k] = nil end
    local pick, depthDone, lastScore = 1, 0, 0
    local function choose(best, near)
        local count = 0
        for k = 1, n do
            local idx = rootOrder[k]
            if rootScores[idx] >= best - near then
                count = count + 1
                if random(1, count) == 1 then pick = idx end
            end
        end
    end
    if plan.depth < 10 then
        local best = rootPass(L, n, side, plan.depth, nil)
        if best then
            local near = plan.noise
            if best > WIN - 200 or best < 200 - WIN then near = 0 end
            choose(best, near)
            depthDone, lastScore = plan.depth, best
        end
    else
        local margin = pos.n < 6 and 4 or 0
        for depth = 1, plan.depth do
            local best, partial = rootPass(L, n, side, depth, margin)
            if not best then break end
            choose(best, partial and 0 or margin)
            if partial then break end
            depthDone, lastScore = depth, best
            for k = 1, n do
                if rootOrder[k] == pick then
                    for j = k, 2, -1 do rootOrder[j] = rootOrder[j - 1] end
                    rootOrder[1] = pick
                    break
                end
            end
            if best > WIN - 200 or best < 200 - WIN then break end
            if sNodes > (plan.soft or plan.cap) then break end
            if sliced and plan.seconds and GetTime() - began > plan.seconds * 0.55 then break end
        end
    end
    W._lastThink = { nodes = sNodes, depth = depthDone, score = lastScore, level = level }
    local text = rootText(L, pick)
    sTable, sHist, sPath = nil, nil, nil
    return findMove(pos, text) or moves[1]
end
W._think = think
W._plan = LEVEL_PLAN

local Tables = Games.Tables
W.key, W.kind, W.name, W.options = "draughts", "WT", NAME, "8x8"
W.order, W.first, W.ranks = 1, 1, RANKS[1]
W.rule = "Jump their pieces. Take them all to win."
W.help = {
    "Take all their pieces, or leave them no moves.",
    "Pieces move diagonally. If you can capture, you must.",
    "Reach the far row to crown a champion, which also moves backwards.",
}
W.Greet = "salute"
W.New, W.MovesText, W.FromText, W.Think, W.RankName = newPos, movesText, fromText, think, levelName
local FACES = { { 9738, 9668, 9778 }, { 6433, 10458, 2042 } }
function W.Face(level) return FACES[3 - myFaction()][level] end
function W.FoeTint() return FACTION_TINT[3 - myFaction()] end
function W.Emblem() return myFaction() * 2 - 1 end
function W.Side(pos) return pos.side end
function W.Slice() sT0 = debugprofilestop() end
function W.Forget() sTable, sHist, sPath = nil, nil, nil end
function W.Any(pos) return legal(pos)[1] end
function W.Read(pos, move)
    if type(move) == "string" then return findMove(pos, move) end
    if type(move) == "table" and findMove(pos, move.text) == move then return move end
end
function W.Write(move) return move.text end
function W.Apply(pos, move)
    local step = { side = pos.side, kind = pos.cells[move.path[1]], move = move }
    step.ended, step.winner, step.why = apply(pos, move)
    return step
end
function W.Info(g, mine)
    local a, b = countPieces(g.pos)
    local side = mine and g.me or 3 - g.me
    local left, theirs = side == 1 and a or b, side == 1 and b or a
    local faction = mine and myFaction() or 3 - myFaction()
    return { piece = faction * 2 - 1, count = left, loot = 12 - theirs, taken = (3 - faction) * 2 - 1 }
end
function W.Mood(_, step)
    if #step.move.caps > 1 or step.move.crown then return "big" end
    return #step.move.caps == 1 and "good" or nil
end
function W.Reason(g, foe)
    local won = g.result == "win"
    if g.why == "wiped" then return won and "You took every piece" or Tables.Say("%s took all your pieces", foe) end
    if g.why == "stuck" then return won and Tables.Say("%s has no moves left", foe) or "You have no moves left" end
    if g.why == "repeat" then return "The same position came up three times" end
    if g.why == "quiet" then return "Forty moves with no capture" end
    return "You both agreed"
end

local sel = {}
local nextMoves, nextSquares = {}, {}
local function drop() sel.from, sel.path = nil, nil end
local function sideOf(v) return v ~= 0 and (v <= 2 and 1 or 2) or 0 end
local function candidates()
    for k = #nextMoves, 1, -1 do nextMoves[k] = nil end
    for k = #nextSquares, 1, -1 do nextSquares[k] = nil end
    if not (sel.from and W.MyTurn()) then return 0 end
    local path = sel.path
    local done = path and #path or 1
    for _, m in ipairs(legal(W.game.pos)) do
        local fits = m.path[1] == sel.from
        for j = 2, fits and done or 1 do if m.path[j] ~= path[j] then fits = false break end end
        if fits then
            nextMoves[#nextMoves + 1] = m
            local to, seen = m.path[done + 1], false
            for _, i in ipairs(nextSquares) do if i == to then seen = true break end end
            if not seen then nextSquares[#nextSquares + 1] = to end
        end
    end
    return #nextMoves
end
local function canMoveFrom(i)
    for _, m in ipairs(legal(W.game.pos)) do if m.path[1] == i then return true end end
    return false
end
function W.Hint(g)
    if not W.MyTurn() then return end
    if sel.path then return "Keep jumping", Games.Gold end
    legal(g.pos)
    if g.pos.forced then return "You must capture", Games.Gold end
end

function W.CanOffer(g)
    if not g or g.over or g.offer or g.pos.n < 2 or g.mode == "bot" and not W.MyTurn() then return false end
    return not g.offerPly or g.pos.n >= g.offerPly + 6
end
function W.OfferDraw()
    local g = W.game
    if not W.CanOffer(g) then return false end
    g.offerPly = g.pos.n
    if g.mode == "duel" then
        if W.Duel:Session() ~= g.session then return false end
        g.offer = "mine"
        W.Send("O")
    else
        local score = W._eval(g.pos)
        if g.me == 1 then score = -score end
        if score <= 30 and g.pos.n >= 40 or score < -60 then W.End(0, "agreed") return true end
        g.note = Tables.Say("%s wants to play on", W.FoeName(g))
    end
    Tables.Changed(W)
    return true
end
function W.AnswerDraw(yes)
    local g = W.game
    if not g or g.over or g.offer ~= "theirs" or W.Duel:Session() ~= g.session then return false end
    g.offer = nil
    W.Send(yes and "K" or "N")
    if yes then W.End(0, "agreed") else Tables.Changed(W) end
    return true
end
function W.Resend(g) if g.why == "agreed" then W.Send("K") end end
function W.OnMessage(g, s, sub)
    if g.over then return end
    if sub == "O" then
        if g.offer == "mine" then W.End(0, "agreed") return end
        g.offer = "theirs"
        if not Tables.Seen(W) then Games.Base.Print(Tables.Say("%s: %s offers a draw.", NAME, Tables.Paint(s.foe))) end
    elseif sub == "K" and g.offer == "mine" then W.End(0, "agreed")
    elseif sub == "N" and g.offer == "mine" then
        g.offer = nil
        g.note = Tables.Say("%s wants to play on", Tables.Short(s.foe))
    end
end

local CELL, RIM, SIZE = 56, 14, 54
local SLIDE, HOP = .20, .27
local GILT = { 1, .80, .30 }
local view, hover

local function artOf(kind, me)
    local faction = (kind <= 2 and 1 or 2) == me and myFaction() or 3 - myFaction()
    return faction * 2 - kind % 2, faction
end
local function xy(i)
    local dx, dy = 7 - COL[i], ROW[i]
    if W.game.me == 2 then dx, dy = COL[i], 7 - ROW[i] end
    return RIM + (dx + .5) * CELL, RIM + (dy + .5) * CELL
end
local function squareAt(dx, dy)
    if W.game.me == 2 then return IDX[(7 - dy) * 8 + dx] end
    return IDX[dy * 8 + (7 - dx)]
end

function W.Click(i, right)
    local g = W.game
    if not W.MyTurn() or not NUM[i] then return false end
    if right then
        if sel.from and not sel.path then drop() Tables.Changed(W) end
        return false
    end
    if sel.from then
        candidates()
        local done, only, count = sel.path and #sel.path or 1, nil, 0
        for _, m in ipairs(nextMoves) do if m.path[done + 1] == i then only, count = m, count + 1 end end
        if count == 1 then return W.Play(only, done - 1) end
        if count > 1 then
            local path = sel.path or { sel.from }
            if view then view:Hop(path[#path], i, only.caps[done], g.pos.cells[sel.from]) end
            path[#path + 1] = i
            sel.path = path
            Tables.Changed(W)
            return true
        end
        if sel.path then return false end
    end
    if sideOf(g.pos.cells[i]) == g.me and sel.from ~= i and canMoveFrom(i) then
        sel.from = i
        Tables.snd.Play("arc-click")
    else sel.from = nil end
    Tables.Changed(W)
    return sel.from ~= nil
end

function W.Build(host)
    local f = CreateFrame("Frame", nil, host)
    view = { frame = f }
    local function layer(up)
        local l = CreateFrame("Frame", nil, f)
        l:SetAllPoints()
        l:SetFrameLevel(f:GetFrameLevel() + up)
        return l
    end
    local art = f:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture(MEDIA .. "tt-war", nil, nil, "TRILINEAR")
    local under, body, over = layer(1), layer(2), layer(4)
    local function square(r, g, b, a)
        local t = under:CreateTexture(nil, "ARTWORK")
        t:SetSize(CELL, CELL)
        t:SetColorTexture(r, g, b, a)
        t:SetBlendMode("ADD")
        t:Hide()
        return t
    end
    local last, light = { square(1, .78, .30, .34), square(1, .78, .30, .44) }, square(1, 1, 1, .16)
    local free, at = {}, {}
    for k = 1, 24 do
        free[k] = Tables.NewPiece(body, SIZE)
        free[k]:Hide()
    end
    local mustHost, pickHost = CreateFrame("Frame", nil, over), CreateFrame("Frame", nil, over)
    mustHost:SetAllPoints()
    pickHost:SetAllPoints()
    local must, goals, routes = {}, {}, {}
    view.steps = {}
    for k = 1, 12 do
        must[k] = Tables.NewMark(mustHost, "ring", SIZE + 14, true)
        must[k]:SetVertexColor(GILT[1], GILT[2], GILT[3])
    end
    for k = 1, 4 do
        goals[k] = { piece = Tables.NewPiece(pickHost, SIZE, 1, 1), ring = Tables.NewMark(pickHost, "ring", SIZE + 6, true, "ARTWORK", 2) }
        goals[k].piece:SetAlpha(.50)
        goals[k].ring:SetVertexColor(GILT[1], GILT[2], GILT[3])
        routes[k] = Tables.NewMark(over, "frame", CELL - 8)
    end
    local ring = Tables.NewMark(pickHost, "ring", SIZE + 16, true, "ARTWORK", 2)
    ring:SetVertexColor(1, .95, .70)
    view.guides = Tables.Guides(over, SIZE)
    view.promotion = Tables.NewMark(view.guides, "crown", 34, false, "OVERLAY", 3)
    local halo, crown = Tables.NewMark(over, "ring", SIZE, true, "OVERLAY"), Tables.NewMark(over, "crown", 34, false, "OVERLAY", 2)
    halo:SetVertexColor(1, .85, .35)
    local mustBeat, pickBeat = Tables.Pulse(mustHost, .35, .6), Tables.Pulse(pickHost, .6, .5)
    local sparks = Tables.Sparks(over, 24)
    local queue, head, waiting, fx = {}, 1, 0, nil
    local function clearSteps()
        view.promotion:Hide()
        for _, step in ipairs(view.steps) do step:Hide() end
    end

    local function put(t, x, y)
        t:SetPoint("CENTER", f, "BOTTOMLEFT", x, y)
        t:Show()
    end
    local function release(t)
        if not t then return end
        t:Hide()
        free[#free + 1] = t
    end
    local function lay(i, kind)
        local t = table.remove(free)
        if not t then return end
        t:SetSize(SIZE, SIZE)
        t:SetDrawLayer("ARTWORK", 2)
        t:SetVertexColor(1, 1, 1)
        t:SetDesaturated(false)
        Tables.Piece(t, (artOf(kind, W.game.me)))
        t:ClearAllPoints()
        put(t, xy(i))
        at[i] = t
    end
    local function push(from, to, cap, crowned)
        local s = queue[head + waiting] or {}
        queue[head + waiting] = s
        waiting = waiting + 1
        s.t, s.go, s.age = at[from], nil, 0
        s.x0, s.y0 = xy(from)
        s.x1, s.y1 = xy(to)
        s.secs = Games.Motion() and (cap and HOP or SLIDE) or .001
        s.prey, s.crown, s.hop = cap and at[cap] or nil, crowned, cap ~= nil
        if s.prey then
            at[cap] = nil
            s.px, s.py = xy(cap)
            s.tint = FACTION_TINT[s.prey.piece > 2 and 2 or 1]
        end
        at[from], at[to] = nil, s.t
    end
    local function take(s, quiet)
        if not s.prey then return end
        local piece = s.prey.piece
        release(s.prey)
        s.prey = nil
        if quiet then return end
        Tables.Fly(piece, s.px, s.py, (piece > 2 and 2 or 1) ~= myFaction())
        sparks:Burst(s.px, s.py, s.tint, 7)
        Tables.snd.Play("chess-capture")
    end
    local function arrive(s, quiet)
        s.t:SetSize(SIZE, SIZE)
        s.t:SetDrawLayer("ARTWORK", 2)
        put(s.t, s.x1, s.y1)
        take(s, quiet)
        if not s.crown then return end
        Tables.Piece(s.t, s.crown)
        if quiet then return end
        fx = Games.Motion() and { age = 0, x = s.x1, y = s.y1 } or nil
        sparks:Burst(s.x1, s.y1, GILT, 8)
        Games.Glint(s.t, "gold", SIZE + 12, true, true)
        Tables.snd.Play("arc-resolve")
    end
    local function stepCrown(dt)
        if not fx then return false end
        fx.age = fx.age + dt
        local u = fx.age / .7
        if u >= 1 then
            fx = nil
            halo:Hide()
            crown:Hide()
            return false
        end
        halo:SetSize(SIZE * (.9 + 1.3 * u), SIZE * (.9 + 1.3 * u))
        halo:SetAlpha(1 - u)
        put(halo, fx.x, fx.y)
        crown:SetAlpha(u < .6 and 1 or (1 - u) / .4)
        put(crown, fx.x, fx.y + 14 + 26 * u)
        return true
    end

    function view:Step(dt)
        if waiting > 0 then
            local s = queue[head]
            if not s.go then
                s.go = true
                s.t:SetDrawLayer("ARTWORK", 6)
                if not s.prey then Tables.snd.Play("chess-move") end
            end
            s.age = s.age + dt
            local u = s.age / s.secs
            if u >= 1 then
                arrive(s)
                head, waiting = head + 1, waiting - 1
                if waiting == 0 then
                    head = 1
                    self:Marks(W.game)
                end
            else
                local e = u * u * (3 - 2 * u)
                local x, y = s.x0 + (s.x1 - s.x0) * e, s.y0 + (s.y1 - s.y0) * e
                if s.hop then
                    local lift = math.sin(u * math.pi)
                    s.t:SetSize(SIZE * (1 + .24 * lift), SIZE * (1 + .24 * lift))
                    y = y + lift * 9
                    if u >= .5 then take(s) end
                end
                put(s.t, x, y)
            end
        end
        local busy = stepCrown(dt)
        busy = sparks:Step(dt) or busy
        return busy or waiting > 0, waiting > 0
    end
    function view:Settle(away)
        clearSteps()
        self.guides:Clear()
        for k = head, head + waiting - 1 do arrive(queue[k], true) end
        head, waiting, fx = 1, 0, nil
        halo:Hide()
        crown:Hide()
        sparks:Clear()
        if sel.path then self:Paint(W.game) end
        if away then hover = nil end
    end
    function view:Paint(g)
        for k = head, head + waiting - 1 do take(queue[k], true) end
        head, waiting, fx = 1, 0, nil
        halo:Hide()
        crown:Hide()
        sparks:Clear()
        drop()
        for i, t in pairs(at) do release(t) at[i] = nil end
        if not g then return end
        for q = 1, 32 do
            local i = SQ[q]
            if g.pos.cells[i] ~= 0 then lay(i, g.pos.cells[i]) end
        end
    end
    function view:Hop(from, to, cap) push(from, to, cap) Tables.Wake(W) end
    function view:Move(g, step, shown)
        local m, path = step.move, step.move.path
        if shown == 0 then self:Settle() end
        drop()
        if not at[path[shown + 1]] then self:Paint(g) return end
        for h = shown + 1, #path - 1 do
            push(path[h], path[h + 1], m.caps[h], h == #path - 1 and m.crown and (artOf(step.kind + 1, g.me)) or nil)
        end
    end
    function view:End(g)
        if g.why ~= "wiped" and g.why ~= "stuck" then return end
        for i, t in pairs(at) do
            if sideOf(g.pos.cells[i]) == 3 - g.winner then
                t:SetVertexColor(.45, .45, .47)
                t:SetDesaturated(true)
            end
        end
    end
    function view:Marks(g)
        g = g and (g.review or g)
        local m = g and g.pos.last
        for k = 1, 2 do
            if m then put(last[k], xy(k == 1 and m.path[1] or m.path[#m.path])) else last[k]:Hide() end
        end
        local mine, still = W.MyTurn(), waiting == 0
        local n = 0
        if mine and not sel.from and still then
            local list, seen = legal(g.pos), {}
            for _, move in ipairs(g.pos.forced and list or {}) do
                local from = move.path[1]
                if not seen[from] and n < #must then
                    n, seen[from] = n + 1, true
                    put(must[n], xy(from))
                end
            end
        end
        for k = n + 1, #must do must[k]:Hide() end
        mustBeat:Set(n > 0)
        local count = 0
        local picked = mine and sel.from and candidates() > 0
        if picked then
            put(ring, xy(sel.path and sel.path[#sel.path] or sel.from))
            local face = artOf(g.pos.cells[sel.from], g.me)
            for _, to in ipairs(nextSquares) do
                if count < #goals then
                    count = count + 1
                    Tables.Piece(goals[count].piece, face)
                    put(goals[count].piece, xy(to))
                    put(goals[count].ring, xy(to))
                end
            end
        else ring:Hide() end
        for k = count + 1, #goals do
            goals[k].piece:Hide()
            goals[k].ring:Hide()
        end
        pickBeat:Set(picked)
        local lit = false
        if mine and hover then
            for k = 1, count do if nextSquares[k] == hover then lit = true break end end
            if not lit and not sel.path then lit = sideOf(g.pos.cells[hover]) == g.me and canMoveFrom(hover) end
        end
        if lit then put(light, xy(hover)) else light:Hide() end
        n = 0
        clearSteps()
        self.guides:Clear()
        if lit and still and not sel.from then
            local seen = {}
            for _, move in ipairs(legal(g.pos)) do
                local to = move.path[2]
                if move.path[1] == hover and not seen[to] and n < #routes then
                    n, seen[to] = n + 1, true
                    if move.crown and #move.path == 2 then routes[n]:SetVertexColor(1, .81, .31) else routes[n]:SetVertexColor(1, .95, .82, .8) end
                    put(routes[n], xy(to))
                end
            end
        elseif lit and still then
            local k = sel.path and #sel.path or 1
            local route, common
            for _, move in ipairs(nextMoves) do
                if move.path[k + 1] == hover then
                    if not route then route, common = move, #move.caps
                    else
                        for j = k + 1, common do
                            if route.caps[j] ~= move.caps[j] then common = j - 1 break end
                        end
                    end
                end
            end
            if route then
                for j = k, common do
                    local cap = route.caps[j]
                    self.guides:Add(cap, true, xy(cap))
                    if j > k then
                        local landing = route.path[j + 1]
                        self.guides:Add(landing, false, xy(landing))
                    end
                end
                if common > k then
                    for j = k, common do
                        local index = j - k + 1
                        local step = self.steps[index]
                        if not step then
                            step = Tables.Badge(over, 29, 17)
                            self.steps[index] = step
                            step.value:SetText(tostring(index))
                        end
                        put(step, xy(route.path[j + 1]))
                    end
                end
                if route.crown and #route.caps == common then
                    if common <= k then self.guides:Add(hover, false, xy(hover)) end
                    local x, y = xy(route.path[#route.path])
                    put(self.promotion, x, y + 21)
                end
            end
        end
        for k = n + 1, #routes do routes[k]:Hide() end
    end

    for dy = 0, 7 do
        for dx = dy % 2, 7, 2 do
            local b = CreateFrame("Button", nil, over)
            b:SetSize(CELL, CELL)
            b:SetPoint("BOTTOMLEFT", RIM + dx * CELL, RIM + dy * CELL)
            b:SetFrameLevel(f:GetFrameLevel() + 6)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnEnter", function() if W.game then hover = squareAt(dx, dy) view:Marks(W.game) end end)
            b:SetScript("OnLeave", function() if W.game then hover = nil view:Marks(W.game) end end)
            b:SetScript("OnClick", function(_, button) if W.game then W.Click(squareAt(dx, dy), button == "RightButton") end end)
        end
    end
    return view
end

Tables.Add(W)
