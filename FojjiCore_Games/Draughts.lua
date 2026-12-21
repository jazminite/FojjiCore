local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not (FDJ and Games.Register and Games.Duel) then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media
local floor, min, max = math.floor, math.min, math.max

-- War Table: draughts on a war table, Horde against Alliance. Side 1 always moves first and starts
-- on rows 0 to 2; side 2 starts on rows 5 to 7. Which faction's tokens you see as your own follows
-- your character, so two Horde players each see themselves as the Horde.
-- Play a friend over whispers (Games.Duel, kind "WT") or the computer at three strengths.
-- Nothing here runs until the window is opened or a friend's message arrives.
local W = {}
Games.Draughts = W

local NAME = "War Table"
local HORDE, ALLIANCE = 1, 2
local FACTION_NAME = { "Horde", "Alliance" }
local FACTION_TINT = { { 1.00, 0.36, 0.26 }, { 0.42, 0.68, 1.00 } }
-- the computer plays the other faction, so its ranks are that faction's
local RANKS = { { "Scout", "Legionnaire", "High Warlord" }, { "Private", "Knight", "Grand Marshal" } }
local BLURBS = { "Easygoing. Makes mistakes.", "A fair fight.", "Thinks far ahead. Tough." }
local SUBTLE = { 0.68, 0.70, 0.74 } -- #AEB3BC, the darkest we go for secondary text
local GOLD, SOFT_RED = Games.Gold or { 1, 0.82, 0.2 }, Games.SoftRed or { 1, 0.48, 0.42 }
local QUIET_PLIES = 80 -- forty moves each with no capture and no man moving: a draw

Games.Themes = Games.Themes or {}
Games.Themes.draughts = Games.Themes.draughts or { accent = { 0.90, 0.70, 0.38 }, head = { 0.09, 0.06, 0.04 } }

local function myFaction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Horde" and HORDE or ALLIANCE
end
local function levelName(level) return RANKS[3 - myFaction()][level] or RANKS[1][2] end

-- ---------------------------------------------------------------- the board (rules)
-- Only the 32 dark squares exist. They sit in one array with a spare cell after every second row,
-- so a step forward is always +4 or +5 (-4 or -5 for side 2) and a jump is twice that. Cells that
-- are not squares hold 9, so no move ever needs a bounds test.
--   row 7:  42 43 44 45        side 2's home row (side 1 crowns here)
--   row 6:    38 39 40 41
--   ...
--   row 1:    15 16 17 18
--   row 0:  11 12 13 14        side 1's home row (side 2 crowns here)
-- A cell holds 0 (empty), 1 / 2 (side 1 man / champion), 3 / 4 (side 2 man / champion).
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

-- big fixed numbers, one per piece kind and square, added up into a number that names a position
-- (fixed rather than math.random so both players and every reload agree)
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
-- a made-up position for the tests: list = { { row, col, kind }, ... }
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
-- every way the piece lifted from the board can keep jumping from cell i. A jumped piece stays in
-- the way (as 8) until the move is over, so it can't be jumped twice. A man that reaches the far
-- row is crowned there and the move ends.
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
-- the moves the side to move may make: if any capture exists, only captures (each one a whole chain)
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
-- plays a legal move. Returns "win" or "draw" if that ended the game, then the winner (0 for a draw)
-- and why: "wiped" (no pieces left), "stuck" (no moves left), "repeat" or "quiet".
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
-- rebuilds a position from a move list like "jn,wr,nw"; stops at the first move that makes no sense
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

-- ---------------------------------------------------------------- the computer player
-- Negamax with alpha-beta, a position table, killer and history ordering. A position where a capture
-- is waiting is never judged as it stands: the search keeps going until the jumping stops. A forced
-- reply costs no depth. The search runs inside a coroutine and hands control back every few
-- milliseconds, so the game never stutters.
local WIN, INF = 100000, 1000000
local TT_OFFSET = 200000
local SLICE_MS = 6
local MAXPLY = 56
local MAN, KING, GUARD = 100, 150, 7
local B = {}                        -- the board the search plays on
local LISTS = {}                    -- one move list per depth of the search, reused for ever
local PM1, PM2, PK                  -- what each square is worth to a man of side 1 / side 2 / a champion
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
        -- a champion in the single corner is easily boxed in
        if (r == 0 and c == 7) or (r == 7 and c == 0) then PK[i] = -8 end
    end
end

-- how good the board looks for side 1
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
    -- men kept at home stop the other side crowning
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
    -- whoever is ahead is happier with fewer pieces on the board
    if a ~= z then
        local total = m1 + k1 + m2 + k2
        s = s + floor((a - z) * (24 - total) / 40)
    end
    return s
end

-- captures: the piece lifted from gFrom keeps jumping from cell i; depth counts the pieces taken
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
-- fills L with the moves for this side; returns how many, and whether they are captures.
-- With capsOnly the quiet moves are skipped (the search only wants to know if the jumping is over).
local function gen(L, side, capsOnly)
    L.n = 0
    local b = B
    local man, king, e1, e2, f1, f2 = 1, 2, 3, 4, 4, 5
    if side == 2 then man, king, e1, e2, f1, f2 = 3, 4, 1, 2, -4, -5 end
    gL, gSide, gE1, gE2 = L, side, e1, e2
    for i = 11, 45 do
        local v = b[i]
        if v == man or v == king then
            -- only lift the piece and follow its jumps if there is something next to it to take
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

-- plays move idx of L on the search board; returns what is needed to take it back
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
    -- a position already seen in this game or on the way here: call it a draw
    if sPath[key] then return 0 end
    local L = LISTS[ply] or listAt(ply)
    local n, caps = gen(L, side, depth <= 0)
    if n == 0 or ply >= MAXPLY then
        -- out of depth and the jumping is over: judge the board as it stands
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
        -- the most promising move not yet tried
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
            -- later moves only have to show they are no better; quiet ones far down the list get
            -- a shallower look first, and a proper one if that surprises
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

-- the move list text of a search move: its landing squares follow from the pieces it takes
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
-- the search's own move list for a position, as text (the tests compare it with the rules)
W._gen = function(pos)
    loadSearch(pos)
    local L = listAt(0)
    local out = {}
    for k = 1, gen(L, pos.side) do out[k] = rootText(L, k) end
    return out
end

-- One pass over the root moves at a fixed depth. Fills rootScores; returns the best score. Moves
-- within `margin` of the best get their true score, the rest only "worse than that".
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
            -- out of time part way through: what was finished still counts, because the move that
            -- looked best last time round is always searched first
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
-- Picks a move for the side to move. Runs to the end when called directly, or in slices when it is
-- the body of a coroutine started by the game loop (sliced = true).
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
            -- choose among the moves that are nearly as good as the best one
            local near = plan.noise
            if best > WIN - 200 or best < 200 - WIN then near = 0 end
            choose(best, near)
            depthDone, lastScore = plan.depth, best
        end
    else
        -- a little variety in the opening, none once the game is under way
        local margin = pos.n < 6 and 4 or 0
        for depth = 1, plan.depth do
            local best, partial = rootPass(L, n, side, depth, margin)
            if not best then break end
            choose(best, partial and 0 or margin)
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

-- ---------------------------------------------------------------- saved numbers
local function store()
    FojjiCoreDB.draughts = FojjiCoreDB.draughts or {}
    local st = FojjiCoreDB.draughts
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
local ai = { active = false, co = nil, t = 0, min = 0.6, move = nil }
local anims, animHead, animN = {}, 1, 0
local sparks, sparkLive = {}, 0
local crownFx = { on = false, t = 0, x = 0, y = 0 }
local sel = { from = nil, path = nil }   -- the piece picked up, and how far it has hopped so far
local hoverSq
local snd = Games.Sound("draughts")
local paint, paintTurn, paintFooter, paintBoard, paintMarks, setStatus, startLoop, showLobby, paintLobby, settleAll, openCard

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
    if g.mode == "bot" then return levelName(g.level) end
    return shortName(g.foe)
end
local function myTurn()
    local g = game
    if not g or g.over then return false end
    if g.pos.side ~= g.me then return false end
    if g.mode == "duel" then return D:Session() == g.session and D:MyTurn() end
    return not ai.active
end
function W.MyTurn() return myTurn() end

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
    -- a search dropped half way must not keep its big tables around
    if ai.co then sTable, sHist, sPath = nil, nil, nil end
    ai.active, ai.co, ai.move, ai.t = false, nil, nil, 0
end
local function startThinking()
    local g = game
    if not g or g.over or g.mode ~= "bot" or g.pos.side == g.me then return end
    ai.active, ai.t, ai.move, ai.game = true, 0, nil, g
    ai.min = 0.6 + math.random() * 0.3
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
    Games.Notify("draughts")
end

-- ends the game: winner is 1, 2 or 0 for a draw; why is "wiped", "stuck", "repeat", "quiet",
-- "agreed", "resign" or "leave"
local function finish(winner, why)
    local g = game
    if not g or g.over then return end
    -- a chain the player was half way through never happened: put the pieces back first
    if sel.path and win and paintBoard then paintBoard() end
    g.over, g.winner, g.why = true, winner, why
    g.result = winner == 0 and "draw" or winner == g.me and "win" or "lose"
    g.offer, g.note = nil, nil
    sel.from, sel.path = nil, nil
    stopThinking()
    tally(g.result)
    saveSolo()
end

local function beginGame(mode, me)
    stopThinking()
    if settleAll then settleAll() end
    sel.from, sel.path = nil, nil
    game = { mode = mode, me = me, pos = newPos(), over = false }
    return game
end

-- plays a move for whoever is to move, and animates it if the window is open.
-- shown = how many of its hops the player has already watched (a chain picked one jump at a time)
local function place(m, shown)
    local g = game
    local kind = g.pos.cells[m.path[1]]
    local ended, winner, why = apply(g.pos, m)
    g.offer, g.note = nil, nil
    sel.from, sel.path = nil, nil
    if win then win.Animate(m, kind, shown or 0) end
    if ended == "win" then finish(winner, why) elseif ended == "draw" then finish(0, why) end
end

local function afterMove()
    saveSolo()
    if win then paint() end
    Games.Notify("draughts")
end

-- the player's own move: a move from the legal list, or its text
function W.Play(m, shown)
    local g = game
    if not g or not myTurn() then return false end
    if type(m) == "string" then m = findMove(g.pos, m) end
    if type(m) ~= "table" or findMove(g.pos, m.text) ~= m then return false end
    place(m, shown)
    if g.mode == "duel" then
        D:Move(m.text)
        if g.over then D:Finish(g.result) end
    elseif not g.over then
        startThinking()
    end
    afterMove()
    return true
end

-- the moves that start with the hops made so far, and the squares the piece could land on next
local nextMoves, nextSquares = {}, {}
local function candidates()
    for k = #nextMoves, 1, -1 do nextMoves[k] = nil end
    for k = #nextSquares, 1, -1 do nextSquares[k] = nil end
    local g = game
    if not (g and sel.from and myTurn()) then return 0 end
    local list = legal(g.pos)
    local path = sel.path
    local done = path and #path or 1
    for k = 1, #list do
        local m = list[k]
        local fits = m.path[1] == sel.from
        if fits and path then
            for j = 2, done do if m.path[j] ~= path[j] then fits = false break end end
        end
        if fits then
            nextMoves[#nextMoves + 1] = m
            local to, seen = m.path[done + 1], false
            for j = 1, #nextSquares do if nextSquares[j] == to then seen = true break end end
            if not seen then nextSquares[#nextSquares + 1] = to end
        end
    end
    return #nextMoves
end
local function canMoveFrom(i)
    local g = game
    if not g then return false end
    local list = legal(g.pos)
    for k = 1, #list do if list[k].path[1] == i then return true end end
    return false
end

-- a click on square i: pick a piece up, put it down again, or send it to a marked square
function W.Click(i, right)
    local g = game
    if not g or not myTurn() or not NUM[i] then return false end
    if right then
        if sel.from and not sel.path then sel.from = nil paintMarks() end
        return false
    end
    if sel.from then
        candidates()
        local target = false
        for k = 1, #nextSquares do if nextSquares[k] == i then target = true break end end
        if target then
            local done = sel.path and #sel.path or 1
            local only, count
            count = 0
            for k = 1, #nextMoves do
                if nextMoves[k].path[done + 1] == i then count = count + 1 only = nextMoves[k] end
            end
            if count == 1 then
                -- nothing left to choose: the piece plays out the rest of its move
                return W.Play(only, done - 1)
            end
            -- the chain forks further on: hop this far and wait for the next pick
            local path = sel.path or { sel.from }
            local at = path[#path]
            path[#path + 1] = i
            sel.path = path
            if win then
                win.Hop(at, i, only.caps[done])
                paintMarks()
                paintTurn()
            end
            return true
        end
        if sel.path then return false end -- part way through a chain: it has to be finished
    end
    local v = g.pos.cells[i]
    if v ~= 0 and (v <= 2 and 1 or 2) == g.me and canMoveFrom(i) and sel.from ~= i then
        sel.from = i
        snd.Play("arc-click")
    else
        sel.from = nil
    end
    if win then paintMarks() end
    return sel.from ~= nil
end

local function botPlays(m)
    local g = game
    stopThinking()
    if not g or g.over or g.mode ~= "bot" or g.pos.side == g.me then return end
    if type(m) ~= "table" or findMove(g.pos, m.text) ~= m then m = legal(g.pos)[1] end
    if not m then return end
    place(m)
    afterMove()
end

function W.StartBot(level)
    level = BLURBS[tonumber(level) or 0] and tonumber(level) or 2
    if D:Active() then return false end
    if D:Session() then D:Leave() end
    local st = store()
    st.level = level
    -- take turns going first: you start the very first game
    st.botFirst = not st.botFirst
    local g = beginGame("bot", st.botFirst and 1 or 2)
    g.level = level
    saveSolo()
    if win then
        win.ShowGame()
        snd.Play("chess-start")
    end
    startThinking()
    Games.Notify("draughts")
    return true
end

local function resumeSolo()
    local st = store()
    local s = st.solo
    if type(s) ~= "table" or not BLURBS[tonumber(s.level) or 0] or D:Session() then st.solo = nil return false end
    local pos, ended = fromText(s.moves)
    if ended then st.solo = nil return false end
    local g = beginGame("bot", s.me == 2 and 2 or 1)
    g.level, g.pos = tonumber(s.level), pos
    return true
end

-- back to the menu, dropping whatever was on the board
function W.Menu()
    local g = game
    if g and g.mode == "duel" and D:Session() == g.session then D:Leave() end
    stopThinking()
    if settleAll then settleAll() end
    game = nil
    sel.from, sel.path = nil, nil
    saveSolo()
    if win then showLobby() end
    Games.Notify("draughts")
end

function W.GiveUp()
    local g = game
    if not g or g.over then return end
    if g.mode == "duel" then
        if D:Session() == g.session then D:Resign() end
    else
        finish(3 - g.me, "resign")
        if win then paint() end
    end
end

function W.Again()
    local g = game
    if not g or not g.over then return end
    if g.mode == "bot" then
        W.StartBot(g.level)
    elseif D:Session() == g.session and not g.session.gone then
        if D:Rematch() then
            g.asked = true
            if win then paint() end
        end
    end
end

-- draws by agreement. offer is nil, "mine" or "theirs"
local function canOffer(g)
    g = g or game
    if not g or g.over or g.offer or g.pos.n < 2 then return false end
    if g.mode == "bot" and not myTurn() then return false end
    return not g.offerPly or g.pos.n >= g.offerPly + 6
end
function W.OfferDraw()
    local g = game
    if not canOffer(g) then return false end
    g.offerPly = g.pos.n
    if g.mode == "duel" then
        if D:Session() ~= g.session then return false end
        g.offer = "mine"
        D:Send("O")
    else
        -- the computer says yes when it isn't getting anywhere
        local score = W._eval(g.pos)
        if g.me == 1 then score = -score end
        if score <= 30 and g.pos.n >= 40 or score < -60 then
            finish(0, "agreed")
        else
            g.note = levelName(g.level) .. " wants to play on."
        end
    end
    if win then paint() end
    return true
end
function W.AnswerDraw(yes)
    local g = game
    if not g or g.over or g.offer ~= "theirs" or g.mode ~= "duel" or D:Session() ~= g.session then return false end
    g.offer = nil
    if yes then
        D:Send("K")
        finish(0, "agreed")
        D:Finish("draw")
    else
        D:Send("N")
    end
    if win then paint() end
    Games.Notify("draughts")
    return true
end

-- ---------------------------------------------------------------- playing a friend
local function duelGame(s)
    -- the board that belongs to this session (made the first time we hear about it)
    if game and game.session == s then return game end
    local g = beginGame("duel", s.first and 1 or 2)
    g.session, g.foe = s, s.foe
    store().solo = nil
    return g
end
local function openWhenCalm()
    if Games.Fighting() and Games.CombatHideOn() then
        Games.AfterCombat(function() if game and not (win and win:IsShown()) then W.Show() end end)
        return
    end
    W.Show()
end
local function shown() return win ~= nil and win:IsShown() end

D = Games.Duel.Make("WT", NAME, {
    store = "draughts",
    options = function() return "8x8" end,
    onStart = function(s, resumed)
        local g = duelGame(s)
        W.inviteNote = nil
        if not resumed then
            FDJ.Print(("%s with %s has begun. %s"):format(NAME, paintName(s.foe), s.first and "You move first." or "They move first."))
        end
        if win then
            win.ShowGame()
            if not resumed then snd.Play("chess-start") end
        end
        openWhenCalm()
        Games.Notify("draughts")
        return g
    end,
    onMove = function(s, n, data)
        local g = duelGame(s)
        local m = not g.over and g.pos.side ~= g.me and findMove(g.pos, data) or nil
        if not m then
            -- not a move we can make: don't count it, so a fresh copy of the position can still put things right
            if s.n == n then s.n = n - 1 end
            return
        end
        place(m)
        if g.over then D:Finish(g.result) end
        afterMove()
        if not g.over and not shown() then
            FDJ.Print(("%s: %s moved. Your turn."):format(NAME, paintName(s.foe)))
        end
    end,
    onEnd = function(s, why, mine)
        if not (game and game.session == s) or game.over then return end
        finish(mine and (3 - game.me) or game.me, why)
        if win then paint() end
        if not mine and not shown() then
            FDJ.Print(("%s: %s %s. You win!"):format(NAME, paintName(s.foe), why == "resign" and "gave up" or "left the game"))
        end
    end,
    onMessage = function(s, sub)
        local g = game
        if not (g and g.session == s) or g.over then return end
        if sub == "O" then
            if g.offer == "mine" then
                -- both asked at once: that's a yes from each
                finish(0, "agreed")
                D:Finish("draw")
            else
                g.offer = "theirs"
                if not shown() then FDJ.Print(("%s: %s offers a draw."):format(NAME, paintName(s.foe))) end
            end
        elseif sub == "K" then
            if g.offer ~= "mine" then return end
            finish(0, "agreed")
            D:Finish("draw")
        elseif sub == "N" then
            if g.offer ~= "mine" then return end
            g.offer = nil
            g.note = shortName(s.foe) .. " wants to play on."
        else
            return
        end
        if win then paint() end
        Games.Notify("draughts")
    end,
    onGone = function(s)
        if game and game.session == s and win then paint() end
    end,
    onInvite = function(_, state, name)
        W.inviteNote = state == "declined" and (shortName(name) .. " said no this time.")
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
        local pos, ended, winner, why = fromText(text)
        if pos.n < g.pos.n then return end -- never go backwards
        stopThinking()
        if settleAll then settleAll() end
        sel.from, sel.path = nil, nil
        g.pos, g.offer, g.note = pos, nil, nil
        if ended == "win" then finish(winner, why) elseif ended == "draw" then finish(0, why) end
        if g.over then D:Finish(g.result) end
        if win then paint(true) end
        Games.Notify("draughts")
    end,
})
W.Duel = D

function W.Challenge(name)
    name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if name == "" then
        W.inviteNote = "Type a name, or pick one below."
        if win and not game then paintLobby() end
        return false
    end
    if D:Active() then return false end
    W.inviteNote = nil
    return D:Challenge(name)
end

-- ---------------------------------------------------------------- the window
local CELL, RIM, PIECE = 54, 12, 50
local BOARD = CELL * 8 + RIM * 2
local WIN_W, WIN_H = 520, 652
local BX, BY = 32, -122
local SLIDE, HOP = 0.20, 0.26
local TOKENS = MEDIA .. "wt-tokens"   -- Horde man, Horde champion, Alliance man, Alliance champion
local FX = MEDIA .. "wt-fx"           -- ring, dot, spark, crown

local function fxCoords(tex, k) tex:SetTexCoord((k - 1) * 0.25, k * 0.25, 0, 1) end
-- which picture a piece gets: your own side always wears your faction
local function artOf(kind, me)
    local side = kind <= 2 and 1 or 2
    local faction = side == (me or 1) and myFaction() or 3 - myFaction()
    return (faction - 1) * 2 + (kind % 2 == 0 and 2 or 1), faction
end
local function setArt(tex, art)
    if tex.art ~= art then
        tex.art = art
        tex:SetTexCoord((art - 1) * 0.25, art * 0.25, 0, 1)
    end
end
-- where square i is drawn: your own side is always at the bottom
local function sqXY(i)
    local dx, dy = 7 - COL[i], ROW[i]
    if game and game.me == 2 then dx, dy = COL[i], 7 - ROW[i] end
    return RIM + (dx + 0.5) * CELL, RIM + (dy + 0.5) * CELL
end
local function sqAt(dx, dy)
    if game and game.me == 2 then return IDX[(7 - dy) * 8 + dx] end
    return IDX[dy * 8 + (7 - dx)]
end

local function loopNeeded()
    return animN > 0 or sparkLive > 0 or crownFx.on or ai.active
end

local function burst(x, y, tint, count)
    if not Games.Motion() then return end
    for _ = 1, count or 6 do
        local s
        for k = 1, #sparks do if sparks[k].life <= 0 then s = sparks[k] break end end
        if not s then return end
        local a, v = math.random() * 6.283, 70 + math.random() * 130
        s.x, s.y, s.vx, s.vy, s.life = x, y, math.cos(a) * v, math.sin(a) * v + 40, 0.45 + math.random() * 0.35
        s.tex:SetVertexColor(tint[1], tint[2], tint[3])
        s.tex:Show()
        sparkLive = sparkLive + 1
    end
end

-- shows the finished game: the beaten side dimmed, then the result card
local function showEnding(now)
    local g = game
    if not (win and g and g.over) or g.shown then return end
    g.shown = true
    local b = win.board
    if g.winner ~= 0 and (g.why == "wiped" or g.why == "stuck") then
        for i, tex in pairs(b.at) do
            local v = g.pos.cells[i]
            if v ~= 0 and v ~= 9 and (v <= 2 and 1 or 2) ~= g.winner then
                tex:SetVertexColor(0.45, 0.45, 0.47)
                if tex.SetDesaturated then tex:SetDesaturated(true) end
            end
        end
    end
    if not now then
        if g.result == "win" then snd.Play("sf-win") elseif g.result == "lose" then snd.Play("sf-lose") else snd.Play("arc-draw") end
        if not g.carded and win:IsVisible() then openCard(g) end
    end
end

local function endStep(s, quiet)
    local b = win.board
    s.tex:SetSize(PIECE, PIECE)
    s.tex:SetDrawLayer("ARTWORK", 2)
    s.tex:ClearAllPoints()
    s.tex:SetPoint("CENTER", b.layer, "BOTTOMLEFT", s.x1, s.y1)
    if s.cap and not s.capDone then
        s.capDone = true
        b.Release(s.cap)
        if not quiet then
            burst(s.capX, s.capY, s.capTint, 7)
            snd.Play("chess-capture")
        end
    end
    if s.crown then
        setArt(s.tex, s.crown)
        if not quiet then
            crownFx.on, crownFx.t, crownFx.x, crownFx.y = Games.Motion(), 0, s.x1, s.y1
            burst(s.x1, s.y1, GOLD, 8)
            Games.Glint(s.tex, "gold", PIECE + 12, true, true)
            snd.Play("arc-resolve")
        end
    end
    s.tex, s.cap = nil, nil
end

local function step(dt)
    local b = win.board
    -- one hop or slide at a time, in the order they were made
    if animN > 0 then
        local s = anims[animHead]
        if not s.started then
            s.started = true
            s.tex:SetDrawLayer("ARTWORK", 6)
            if not s.cap then snd.Play("chess-move") end
        end
        s.t = s.t + dt
        local u = s.t / s.dur
        if u >= 1 then
            endStep(s)
            animHead, animN = animHead + 1, animN - 1
            if animN == 0 then
                animHead = 1
                if game and game.over then showEnding() end
                if paintMarks then paintMarks() end
            end
        else
            local e = u * u * (3 - 2 * u)
            local x, y = s.x0 + (s.x1 - s.x0) * e, s.y0 + (s.y1 - s.y0) * e
            if s.cap then
                -- a hop: the piece rises towards you and comes down on the far side
                local lift = math.sin(u * 3.1416)
                local size = PIECE * (1 + 0.22 * lift)
                s.tex:SetSize(size, size)
                y = y + lift * 8
                if not s.capDone and u >= 0.5 then
                    s.capDone = true
                    b.Release(s.cap)
                    burst(s.capX, s.capY, s.capTint, 7)
                    snd.Play("chess-capture")
                end
            end
            s.tex:SetPoint("CENTER", b.layer, "BOTTOMLEFT", x, y)
        end
    end
    -- the crowning: a gold ring opens out and a little crown floats up
    if crownFx.on then
        crownFx.t = crownFx.t + dt
        local u = crownFx.t / 0.7
        if u >= 1 then
            crownFx.on = false
            b.crownRing:Hide()
            b.crownIcon:Hide()
        else
            local size = PIECE * (0.9 + 1.3 * u)
            b.crownRing:SetSize(size, size)
            b.crownRing:SetPoint("CENTER", b.fx, "BOTTOMLEFT", crownFx.x, crownFx.y)
            b.crownRing:SetAlpha(1 - u)
            b.crownRing:Show()
            b.crownIcon:SetPoint("CENTER", b.fx, "BOTTOMLEFT", crownFx.x, crownFx.y + 14 + 26 * u)
            b.crownIcon:SetAlpha(u < 0.6 and 1 or (1 - u) / 0.4)
            b.crownIcon:Show()
        end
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
                    s.tex:SetPoint("CENTER", b.fx, "BOTTOMLEFT", s.x, s.y)
                    s.tex:SetAlpha(min(1, s.life * 2.5))
                end
            end
        end
    end
    -- the computer thinks a few milliseconds at a time, and never answers instantly
    if ai.active then
        ai.t = ai.t + dt
        if ai.co then
            sT0 = debugprofilestop()
            local ok, m = coroutine.resume(ai.co)
            if not ok then
                ai.co, ai.move = nil, false
                if Addon.Report then Addon.Report(m) end
            elseif coroutine.status(ai.co) == "dead" then
                ai.co, ai.move = nil, m or false
            end
        end
        if not ai.co and ai.t >= ai.min and animN == 0 then
            if ai.game == game then botPlays(ai.move) else stopThinking() end
        end
    end
    if not loopNeeded() and win.loop then win.loop:Stop() end
end
function W._step(dt)
    if not win then return end
    step(dt or 0.016)
end

local function makePlate(parent, isMine)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(222, 60)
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
    p.icon:SetSize(46, 46)
    p.icon:SetPoint("LEFT", 7, -1)
    p.icon:SetTexture(TOKENS, nil, nil, "TRILINEAR")
    p.name = Kit.Text(p.body, 14, C.white)
    p.name:SetPoint("TOPLEFT", 60, -11)
    p.name:SetWidth(isMine and 82 or 112)
    p.sub = Kit.Text(p.body, 11, SUBTLE)
    p.sub:SetPoint("TOPLEFT", 60, -33)
    p.sub:SetWidth(116)
    p.count = Kit.Text(p.body, 20, C.white, "RIGHT")
    p.count:SetPoint("TOPRIGHT", -10, -9)
    p.countLabel = Kit.Text(p.body, 11, SUBTLE, "RIGHT")
    p.countLabel:SetPoint("TOPRIGHT", -10, -34)
    p.countLabel:SetText("LEFT")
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
    p.glow = p.chip:CreateAnimationGroup()
    local fade = p.glow:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.55)
    fade:SetDuration(0.7)
    if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
    p.glow:SetLooping("BOUNCE")
    function p:Set(label, faction, first, count, tint)
        if self.label ~= label then self.label = label self.name:SetText(label) end
        local sub = FACTION_NAME[faction] .. (first and ", moves first" or ", moves second")
        if self.subText ~= sub then
            self.subText = sub
            self.sub:SetText(sub)
            setArt(self.icon, (faction - 1) * 2 + 1)
        end
        if self.pieces ~= count then
            local had = self.pieces
            self.pieces = count
            self.count:SetText(tostring(count))
            if had and count < had then Games.Pop(self.count, 1.3, 0.2) end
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

local function pulseGroup(region, low, secs)
    local g = region:CreateAnimationGroup()
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(low)
    a:SetDuration(secs)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    g:SetLooping("BOUNCE")
    return g
end

-- the board: the painted table, marks on the squares, the pieces, then effects and the click squares
local function buildBoard(f)
    local b = CreateFrame("Frame", nil, f)
    b:SetSize(BOARD, BOARD)
    b:SetPoint("TOPLEFT", BX, BY)
    f.board = b
    local art = b:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture(MEDIA .. "wt-inlay", nil, nil, "TRILINEAR")
    b.marks = CreateFrame("Frame", nil, b)
    b.marks:SetAllPoints()
    b.marks:SetFrameLevel(b:GetFrameLevel() + 1)
    b.last = {}
    for k = 1, 2 do
        local t = b.marks:CreateTexture(nil, "ARTWORK", nil, 1)
        t:SetSize(CELL, CELL)
        t:SetColorTexture(1, 0.82, 0.35, 0.16)
        t:SetBlendMode("ADD")
        t:Hide()
        b.last[k] = t
    end
    b.hover = b.marks:CreateTexture(nil, "ARTWORK", nil, 2)
    b.hover:SetSize(CELL, CELL)
    b.hover:SetColorTexture(1, 1, 1, 0.10)
    b.hover:SetBlendMode("ADD")
    b.hover:Hide()
    b.layer = CreateFrame("Frame", nil, b)
    b.layer:SetAllPoints()
    b.layer:SetFrameLevel(b:GetFrameLevel() + 2)
    b.pool, b.at, b.free = {}, {}, {}
    for k = 1, 24 do
        local t = b.layer:CreateTexture(nil, "ARTWORK", nil, 2)
        t:SetSize(PIECE, PIECE)
        t:SetTexture(TOKENS, nil, nil, "TRILINEAR")
        t:Hide()
        b.pool[k] = t
    end
    -- above the pieces: rings on what can move, dots on where it can go, sparks, the crowning
    b.fx = CreateFrame("Frame", nil, b)
    b.fx:SetAllPoints()
    b.fx:SetFrameLevel(b:GetFrameLevel() + 4)
    b.mustHost = CreateFrame("Frame", nil, b.fx)
    b.mustHost:SetAllPoints()
    b.must = {}
    for k = 1, 12 do
        local t = b.mustHost:CreateTexture(nil, "ARTWORK", nil, 1)
        t:SetSize(PIECE + 12, PIECE + 12)
        t:SetTexture(FX, nil, nil, "TRILINEAR")
        fxCoords(t, 1)
        t:SetBlendMode("ADD")
        t:SetVertexColor(1, 0.80, 0.30)
        t:Hide()
        b.must[k] = t
    end
    b.mustPulse = pulseGroup(b.mustHost, 0.35, 0.6)
    b.selHost = CreateFrame("Frame", nil, b.fx)
    b.selHost:SetAllPoints()
    b.selRing = b.selHost:CreateTexture(nil, "ARTWORK", nil, 2)
    b.selRing:SetSize(PIECE + 14, PIECE + 14)
    b.selRing:SetTexture(FX, nil, nil, "TRILINEAR")
    fxCoords(b.selRing, 1)
    b.selRing:SetBlendMode("ADD")
    b.selRing:SetVertexColor(1, 0.95, 0.70)
    b.selRing:Hide()
    b.dots = {}
    for k = 1, 4 do
        local t = b.selHost:CreateTexture(nil, "ARTWORK", nil, 3)
        t:SetSize(26, 26)
        t:SetTexture(FX, nil, nil, "TRILINEAR")
        fxCoords(t, 2)
        t:SetVertexColor(1, 0.86, 0.40)
        t:Hide()
        b.dots[k] = t
    end
    b.selPulse = pulseGroup(b.selHost, 0.6, 0.5)
    b.crownRing = b.fx:CreateTexture(nil, "OVERLAY", nil, 1)
    b.crownRing:SetTexture(FX, nil, nil, "TRILINEAR")
    fxCoords(b.crownRing, 1)
    b.crownRing:SetBlendMode("ADD")
    b.crownRing:SetVertexColor(1, 0.85, 0.35)
    b.crownRing:Hide()
    b.crownIcon = b.fx:CreateTexture(nil, "OVERLAY", nil, 2)
    b.crownIcon:SetSize(30, 30)
    b.crownIcon:SetTexture(FX, nil, nil, "TRILINEAR")
    fxCoords(b.crownIcon, 4)
    b.crownIcon:Hide()
    for k = 1, 24 do
        local t = b.fx:CreateTexture(nil, "OVERLAY", nil, 3)
        t:SetSize(20, 20)
        t:SetTexture(FX, nil, nil, "TRILINEAR")
        fxCoords(t, 3)
        t:SetBlendMode("ADD")
        t:Hide()
        sparks[k] = { tex = t, life = 0, x = 0, y = 0, vx = 0, vy = 0 }
    end
    -- Direction markers are separate from selected destinations and never touch the move path.
    b.routes = {}
    for i = 1, 4 do
        local t = b.fx:CreateTexture(nil, "ARTWORK", nil, 3)
        t:SetTexture(MEDIA .. "board-reticle", nil, nil, "TRILINEAR")
        t:SetSize(CELL - 10, CELL - 10)
        t:Hide()
        b.routes[i] = t
    end
    b.jumped = b.fx:CreateTexture(nil, "OVERLAY")
    b.jumped:SetTexture(MEDIA .. "board-reticle", nil, nil, "TRILINEAR")
    b.jumped:SetSize(PIECE, PIECE)
    b.jumped:SetVertexColor(1, .36, .2)
    b.jumped:Hide()
    -- one button per dark square
    b.squares = {}
    for dy = 0, 7 do
        for dx = 0, 7 do
            if (dx + dy) % 2 == 0 then
                local s = CreateFrame("Button", nil, b.fx)
                s:SetSize(CELL, CELL)
                s:SetPoint("BOTTOMLEFT", RIM + dx * CELL, RIM + dy * CELL)
                s:SetFrameLevel(b:GetFrameLevel() + 6)
                s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                s:SetScript("OnEnter", function() hoverSq = sqAt(dx, dy) paintMarks() end)
                s:SetScript("OnLeave", function() if hoverSq == sqAt(dx, dy) then hoverSq = nil paintMarks() end end)
                s:SetScript("OnClick", function(_, button) W.Click(sqAt(dx, dy), button == "RightButton") end)
                b.squares[dy * 8 + dx] = s
            end
        end
    end

    local function grab()
        local n = #b.free
        local tex
        if n > 0 then
            tex = b.free[n]
            b.free[n] = nil
        else
            for k = 1, #b.pool do
                if not b.pool[k].used then tex = b.pool[k] break end
            end
        end
        if not tex then return nil end
        tex.used = true
        tex:SetSize(PIECE, PIECE)
        tex:SetDrawLayer("ARTWORK", 2)
        tex:SetVertexColor(1, 1, 1)
        if tex.SetDesaturated then tex:SetDesaturated(false) end
        return tex
    end
    function b.Release(tex)
        if not tex.used then return end
        tex.used = false
        tex:Hide()
        b.free[#b.free + 1] = tex
    end
    local function setPiece(i, kind)
        local tex = grab()
        if not tex then return end
        setArt(tex, (artOf(kind, game and game.me)))
        local x, y = sqXY(i)
        tex:ClearAllPoints()
        tex:SetPoint("CENTER", b.layer, "BOTTOMLEFT", x, y)
        tex:Show()
        b.at[i] = tex
    end
    local function push(tex, from, to, cap, capKind, crownArt)
        local idx = animHead + animN
        local s = anims[idx]
        if not s then s = {} anims[idx] = s end
        animN = animN + 1
        s.tex, s.t, s.started, s.capDone = tex, 0, false, false
        s.x0, s.y0 = sqXY(from)
        s.x1, s.y1 = sqXY(to)
        s.dur = Games.Motion() and (cap and HOP or SLIDE) or .001
        s.cap, s.crown = nil, crownArt
        if cap then
            s.cap = b.at[cap]
            b.at[cap] = nil
            s.capX, s.capY = sqXY(cap)
            local _, faction = artOf(capKind, game and game.me)
            s.capTint = FACTION_TINT[faction]
            if not s.cap then s.capDone = true end
        end
        b.at[from] = nil
        b.at[to] = tex
    end
    -- everything still moving arrives at once, without the fireworks
    settleAll = function()
        for k = animHead, animHead + animN - 1 do endStep(anims[k], true) end
        animHead, animN = 1, 0
        for k = 1, #sparks do sparks[k].life = 0 sparks[k].tex:Hide() end
        sparkLive = 0
        crownFx.on = false
        b.crownRing:Hide()
        b.crownIcon:Hide()
    end
    paintBoard = function()
        settleAll()
        sel.from, sel.path = nil, nil
        for i, tex in pairs(b.at) do
            b.Release(tex)
            b.at[i] = nil
        end
        local g = game
        local cells = g and g.pos.cells or nil
        for q = 1, 32 do
            local i = SQ[q]
            local v
            if cells then v = cells[i] else v = ROW[i] <= 2 and 1 or ROW[i] >= 5 and 3 or 0 end
            if v ~= 0 then setPiece(i, v) end
        end
        if g then
            g.shown = nil
            if g.over then showEnding(true) end
        end
    end
    -- a move just made on the board in memory: slide or hop its piece there. `kind` is what the
    -- piece was before it moved, `seen` how many hops the player has watched already.
    function f.Animate(m, kind, seen)
        if not f:IsShown() then return end
        if seen == 0 and animN > 0 then settleAll() end
        local path = m.path
        local tex = b.at[path[seen + 1]]
        if not tex then paintBoard() return end
        local g = game
        local enemyMan = kind <= 2 and 3 or 1
        for h = seen + 1, #path - 1 do
            local cap = m.caps[h]
            local capKind = enemyMan
            if cap then
                local t = b.at[cap]
                capKind = t and t.art and t.art % 2 == 0 and enemyMan + 1 or enemyMan
            end
            local crown = (h == #path - 1 and m.crown) and (artOf(kind + 1, g and g.me)) or nil
            push(tex, path[h], path[h + 1], cap, capKind, crown)
        end
        startLoop()
    end
    -- one jump of a chain the player is still choosing
    function f.Hop(from, to, cap)
        local tex = b.at[from]
        if not (tex and f:IsShown()) then return end
        local g = game
        local kind = g.pos.cells[sel.from]
        local t = cap and b.at[cap]
        local enemyMan = kind <= 2 and 3 or 1
        push(tex, from, to, cap, t and t.art and t.art % 2 == 0 and enemyMan + 1 or enemyMan, nil)
        startLoop()
    end
    return b
end

paintMarks = function()
    local f, g = win, game
    if not f then return end
    local b = f.board
    local live = g and not g.over and not f.lobby:IsShown()
    -- the squares the last move went from and to
    local m = live and g.pos.last or (g and g.over and g.pos.last) or nil
    if m and not f.lobby:IsShown() then
        local x, y = sqXY(m.path[1])
        b.last[1]:SetPoint("CENTER", b.marks, "BOTTOMLEFT", x, y)
        b.last[1]:Show()
        x, y = sqXY(m.path[#m.path])
        b.last[2]:SetPoint("CENTER", b.marks, "BOTTOMLEFT", x, y)
        b.last[2]:Show()
    else
        b.last[1]:Hide()
        b.last[2]:Hide()
    end
    local mine = live and myTurn()
    -- when a capture is forced, the pieces that can make one glow
    local n = 0
    if mine and not sel.from and animN == 0 then
        local list = legal(g.pos)
        if g.pos.forced then
            for k = 1, #list do
                local from = list[k].path[1]
                local fresh = true
                for j = 1, k - 1 do if list[j].path[1] == from then fresh = false break end end
                if fresh and n < #b.must then
                    n = n + 1
                    local x, y = sqXY(from)
                    b.must[n]:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
                    b.must[n]:Show()
                end
            end
        end
    end
    for k = n + 1, #b.must do b.must[k]:Hide() end
    if n > 0 then
        if Games.Motion() and not b.mustPulse:IsPlaying() then b.mustPulse:Play() end
    elseif b.mustPulse:IsPlaying() then
        b.mustPulse:Stop()
    end
    -- the piece picked up and where it may go
    local dots = 0
    if mine and sel.from and candidates() > 0 then
        local at = sel.path and sel.path[#sel.path] or sel.from
        local x, y = sqXY(at)
        b.selRing:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
        b.selRing:Show()
        for k = 1, min(#nextSquares, #b.dots) do
            dots = k
            x, y = sqXY(nextSquares[k])
            b.dots[k]:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
            b.dots[k]:Show()
        end
        if Games.Motion() and not b.selPulse:IsPlaying() then b.selPulse:Play() end
    else
        b.selRing:Hide()
        if b.selPulse:IsPlaying() then b.selPulse:Stop() end
    end
    for k = dots + 1, #b.dots do b.dots[k]:Hide() end
    -- a light on the square under the pointer when clicking it would do something
    local lit = false
    if mine and hoverSq then
        for k = 1, dots do if nextSquares[k] == hoverSq then lit = true break end end
        if not lit and not sel.path then
            local v = g.pos.cells[hoverSq]
            lit = v ~= 0 and (v <= 2 and 1 or 2) == g.me and canMoveFrom(hoverSq)
        end
    end
    local count = 0
    b.jumped:Hide()
    if lit and animN == 0 then
        if not sel.from then
            for _, move in ipairs(legal(g.pos)) do
                if move.path[1] == hoverSq then
                    local to, used = move.path[2], false
                    for j = 1, count do if b.routes[j].to == to then used = true break end end
                    if not used and count < #b.routes then
                        local x, y = sqXY(to)
                        count = count + 1
                        local marker = b.routes[count]
                        marker.to = to
                        marker:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
                        if move.crown and #move.path == 2 then marker:SetVertexColor(1, .81, .31)
                        else marker:SetVertexColor(.43, .91, 1, .86) end
                        marker:Show()
                    end
                end
            end
        else
            local step = sel.path and #sel.path or 1
            for _, move in ipairs(nextMoves) do
                if move.path[step + 1] == hoverSq and move.caps[step] then
                    local x, y = sqXY(move.caps[step])
                    b.jumped:SetPoint("CENTER", b.fx, "BOTTOMLEFT", x, y)
                    b.jumped:Show()
                    break
                end
            end
        end
    end
    for i = count + 1, #b.routes do b.routes[i]:Hide() end
    if lit then
        local x, y = sqXY(hoverSq)
        b.hover:SetPoint("CENTER", b.marks, "BOTTOMLEFT", x, y)
        b.hover:Show()
    else
        b.hover:Hide()
    end
end

local function buildLobby(f)
    local b = f.board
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
    lobby.level = Kit.Segmented(card, { { 1, levelName(1) }, { 2, levelName(2) }, { 3, levelName(3) } }, function(k)
        store().level = k
        paintLobby()
    end)
    lobby.level:SetSize(252, 26)
    lobby.level:SetPoint("TOPLEFT", 16, -32)
    lobby.level:Layout()
    lobby.play = Kit.Button(card, "Play", 112, 26, function() W.StartBot(lobby.level.value) end, "primary")
    lobby.play:SetPoint("TOPRIGHT", -16, -32)
    lobby.levelNote = Kit.Text(card, 12, C.text)
    lobby.levelNote:SetPoint("TOPLEFT", 16, -66)
    lobby.levelNote:SetWidth(372)
    lobby.levelRecord = Kit.Text(card, 11, SUBTLE)
    lobby.levelRecord:SetPoint("TOPLEFT", 16, -84)
    lobby.levelRecord:SetWidth(372)
    rule(-106)
    caption("PLAY A FRIEND", -118)
    lobby.name = Kit.Input(card, 252, 26, "Their name", nil, function() W.Challenge(lobby.name:GetText()) end)
    lobby.name:SetPoint("TOPLEFT", 16, -136)
    lobby.challenge = Kit.Button(card, "Challenge", 112, 26, function()
        if waitingOn() then D:Cancel() else W.Challenge(lobby.name:GetText()) end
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
end

local function buildFooter(f)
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
            Kit.Confirm(("Leave your game with %s? You'll forfeit."):format(shortName(g.foe)), W.Menu)
        else
            W.Menu()
        end
    end)
    f.menuButton:SetPoint("BOTTOMLEFT", BX, 10)
    f.mainButton = Kit.Button(f, "Play again", 124, 24, function() W.Again() end, "primary")
    f.mainButton:SetPoint("BOTTOMRIGHT", -BX, 10)
    f.giveUp = Kit.Button(f, "Give up", 96, 24, function()
        local g = game
        if not g or g.over then return end
        if g.pos.n < 2 and g.mode == "bot" then W.GiveUp() return end
        Kit.Confirm(("Give up this game against %s?"):format(foeLabel(g)), W.GiveUp)
    end)
    f.giveUp:SetPoint("BOTTOMRIGHT", -BX, 10)
    f.drawButton = Kit.Button(f, "Offer draw", 104, 24, function() W.OfferDraw() end)
    f.drawButton:SetPoint("RIGHT", f.giveUp, "LEFT", -8, 0)
    f.acceptDraw = Kit.Button(f, "Accept draw", 116, 24, function() W.AnswerDraw(true) end, "primary")
    f.acceptDraw:SetPoint("BOTTOMRIGHT", -BX, 10)
    f.declineDraw = Kit.Button(f, "Decline", 96, 24, function() W.AnswerDraw(false) end)
    f.declineDraw:SetPoint("RIGHT", f.acceptDraw, "LEFT", -8, 0)
end

local function build()
    local f = Kit.Window("FojjiCoreDraughts", NAME, WIN_W, WIN_H)
    win = f
    Games.Dress(f, "draughts")
    snd.frame = f
    -- Ending goes back to the menu, the same as the Menu button. Against the computer the game is
    -- simply dropped; against a friend it is a forfeit and they are told, as when you leave.
    Games.HeaderTools(f, { sound = "draughts", endGame = {
        active = function() return game ~= nil and not game.over end,
        finish = function() W.Menu() end,
        ask = function()
            local g = game
            if g.mode == "duel" then return ("Leave your game with %s? You'll forfeit."):format(shortName(g.foe)) end
            return g.pos.n >= 2 and ("End this game against %s?"):format(foeLabel(g)) or nil
        end,
        tip = function()
            return game and game.mode == "duel" and "Leave this game. You'll forfeit." or "Stop this game and go back to the menu."
        end,
    }, help = {
        "Take all their pieces, or leave them no moves.",
        "Click a piece, then a marked square.",
        "If you can capture, you must.",
        "Reach the far row to crown a champion.",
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
    bi:SetSize(42, 42)
    bi:SetPoint("LEFT", 12, 0)
    bi:SetTexture(TOKENS, nil, nil, "TRILINEAR")
    setArt(bi, 1)
    local bi2 = f.banner:CreateTexture(nil, "ARTWORK", nil, 1)
    bi2:SetSize(42, 42)
    bi2:SetPoint("LEFT", 38, 0)
    bi2:SetTexture(TOKENS, nil, nil, "TRILINEAR")
    setArt(bi2, 3)
    local bt = Kit.Text(f.banner, 16, C.white)
    bt:SetPoint("TOPLEFT", 94, -12)
    bt:SetText("Horde against Alliance")
    local bs = Kit.Text(f.banner, 12, SUBTLE)
    bs:SetPoint("TOPLEFT", 94, -34)
    bs:SetText("Jump their pieces. Take them all to win.")

    local b = buildBoard(f)
    buildFooter(f)
    buildLobby(f)
    f.card = Games.ResultCard(b)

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
        -- nothing keeps moving behind a closed window: pieces arrive, a half-made chain is put
        -- back, and a game the computer was thinking about carries on the next time it opens
        if sel.path then paintBoard() else settleAll() end
        sel.from, sel.path = nil, nil
        hoverSq = nil
        if game and game.over then showEnding(true) end
        loop:Stop()
    end)
    Games.Window(f, "draughts")
    return f
end

paintLobby = function()
    local f = win
    if not f then return end
    local lobby = f.lobby
    local st = store()
    local level = BLURBS[tonumber(st.level) or 0] and st.level or 2
    if lobby.level.value ~= level then lobby.level:Select(level, true) end
    local r = botRecord(level)
    lobby.levelNote:SetText(BLURBS[level])
    if r.w + r.l + r.d == 0 then
        lobby.levelRecord:SetText("You haven't played " .. levelName(level) .. " yet.")
    else
        lobby.levelRecord:SetText(("Against %s: won %d, lost %d, drawn %d."):format(levelName(level), r.w, r.l, r.d))
    end
    local waiting = waitingOn()
    if waiting then
        lobby.note:SetText("Waiting for " .. paintName(waiting) .. " to answer...")
        lobby.challenge:SetLabel("Cancel")
    else
        lobby.note:SetText(W.inviteNote or "")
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
        if game.pos.side ~= game.me then startThinking() end
        return
    end
    f.lobby:Show()
    f.banner:Show()
    f.mine:Hide()
    f.theirs:Hide()
    f.menuButton:Hide()
    f.mainButton:Hide()
    f.giveUp:Hide()
    f.drawButton:Hide()
    f.acceptDraw:Hide()
    f.declineDraw:Hide()
    if f.card:IsOpen() then f.card:Close() end
    paintBoard()
    paintMarks()
    setStatus("Pick an opponent to begin.", SUBTLE)
    paintLobby()
end

-- one plain line on how the game ended, from the player's side
local function endLine(g, foeText)
    local iWon = g.result == "win"
    if g.why == "wiped" then return iWon and "You took every piece." or (foeText .. " took all your pieces.") end
    if g.why == "stuck" then return iWon and (foeText .. " has no moves left.") or "You have no moves left." end
    if g.why == "resign" then return iWon and (foeText .. " gave up.") or "You gave up." end
    if g.why == "leave" then return iWon and (foeText .. " left the game.") or "You left the game." end
    if g.why == "repeat" then return "The same position came up three times." end
    if g.why == "quiet" then return "Forty moves with no capture." end
    return "You both agreed."
end

openCard = function(g)
    local f = win
    if not (f and f.card) or g ~= game then return end
    g.carded = true
    local foe = foeLabel(g)
    local rec = g.mode == "bot" and botRecord(g.level) or foeRecord(g.foe)
    local spec = { buttons = { { "Close" } } }
    if g.result == "win" then
        spec.title, spec.tone = "Victory!", "win"
    elseif g.result == "lose" then
        spec.title, spec.tone = "Defeat", "lose"
    else
        spec.title = "A draw"
    end
    spec.lines = { endLine(g, foe), ("Against %s: won %d, lost %d"):format(foe, rec.w, rec.l) }
    if g.mode == "bot" then
        spec.buttons[2] = { "Play again", W.Again }
    elseif g.session == D:Session() and not g.session.gone then
        spec.buttons[2] = { "Rematch", W.Again }
    end
    f.card:Open(spec)
end

paintTurn = function()
    local f, g = win, game
    if not (f and g) then return end
    local foe = foeLabel(g)
    local foeText = g.mode == "duel" and paintName(g.foe) or foe
    if g.over then
        local iWon, draw = g.result == "win", g.result == "draw"
        f.mine:Cue(iWon and "WINNER" or nil, iWon, not iWon and not draw, false)
        f.theirs:Cue(not iWon and not draw and "WINNER" or nil, not iWon and not draw, iWon, false)
        if draw then
            setStatus("A draw. " .. endLine(g, foeText), C.white, true)
        elseif iWon then
            setStatus(endLine(g, foeText) .. " You win!", GOLD, true)
        else
            setStatus(endLine(g, foeText), SOFT_RED, true)
        end
        if g.mode == "duel" then
            if g.session.gone then
                setStatus((f.status.shown or "") .. "  They've gone.", f.status.tone)
            elseif g.asked and waitingOn() then
                setStatus("Asked " .. paintName(g.foe) .. " for a rematch...", C.white)
            elseif W.inviteNote and g.session == D:Session() then
                setStatus(W.inviteNote, SUBTLE)
            end
        end
        return
    end
    if g.pos.side == g.me then
        f.mine:Cue("YOUR TURN", true, false, true)
        f.theirs:Cue(nil, false, true, false)
        legal(g.pos)
        if g.offer == "theirs" then
            setStatus(foeText .. " offers a draw.", GOLD, true)
        elseif sel.path then
            setStatus("Keep jumping!", GOLD)
        elseif g.note then
            setStatus(g.note, C.white)
        elseif g.pos.forced then
            setStatus("Your turn. You must capture.", GOLD)
        else
            setStatus("Your turn.", GOLD)
        end
    else
        f.mine:Cue(nil, false, true, false)
        if g.mode == "bot" then
            f.theirs:Cue("THINKING", true, false, true)
            setStatus(foe .. " is thinking...", C.white)
        else
            f.theirs:Cue("THEIR TURN", true, false, true)
            if g.offer == "theirs" then
                setStatus(foeText .. " offers a draw.", GOLD, true)
            elseif g.offer == "mine" then
                setStatus("Draw offered. Waiting for " .. foeText .. ".", C.white)
            else
                setStatus(g.note or ("Waiting for " .. foeText .. "."), C.white)
            end
        end
    end
end

paintFooter = function()
    local f, g = win, game
    if not (f and g) then return end
    f.menuButton:Show()
    local asked = not g.over and g.offer == "theirs"
    f.acceptDraw:SetShown(asked)
    f.declineDraw:SetShown(asked)
    f.giveUp:SetShown(not g.over and not asked)
    f.drawButton:SetShown(not asked and canOffer(g))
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
    if r then return { r / 255, g / 255, b / 255 }, hex end
    return { 1, 1, 1 }, hex
end

-- repaints everything for the game in progress; full = lay the board out afresh (nothing moving)
paint = function(full)
    local f, g = win, game
    if not (f and g) then return end
    f.lobby:Hide()
    f.banner:Hide()
    f.mine:Show()
    f.theirs:Show()
    local me = UnitName("player") or "You"
    local myTint, myHex = tintOf(me)
    local mine, theirs = countPieces(g.pos)
    if g.me == 2 then mine, theirs = theirs, mine end
    local faction = myFaction()
    if g.mode == "bot" then
        f.theirs:Set(levelName(g.level), 3 - faction, g.me == 2, theirs, FACTION_TINT[3 - faction])
    else
        f.theirs:Set(paintName(g.foe), 3 - faction, g.me == 2, theirs, (tintOf(shortName(g.foe))))
    end
    f.mine:Set("|cff" .. myHex .. me .. "|r", faction, g.me == 1, mine, myTint)
    if full then paintBoard() end
    if not g.over and f.card:IsOpen() then f.card:Close() end
    if g.over and animN == 0 then showEnding() end
    paintTurn()
    paintFooter()
    paintMarks()
end

function W.Show(name)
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
        if not waitingOn() then W.Challenge(name) end
    end
    if f.Raise then f:Raise() end
end
function W.Toggle(name)
    if win and win:IsShown() and not name then win:Hide() else W.Show(name) end
end
function W.IsOpen() return win ~= nil and win:IsShown() end

-- test hooks
function W._state()
    return { game = game, ai = ai, anims = animN, sparks = sparkLive, crown = crownFx, sel = sel, win = win,
        loop = win and win.loop and win.loop:On() or false, invite = waitingOn() }
end

-- ---------------------------------------------------------------- the games menu
Games.Register({
    key = "draughts", name = NAME, category = "party", order = 32, players = "1-2",
    desc = "Jump their pieces. Crown your champions.",
    cover = "cover-draughts", theme = "draughts",
    slash = { "draughts", "checkers", "wartable" },
    draw = function(tile)
        if tile.wtDone then return end
        tile.wtDone = true
        local a = tile:CreateTexture(nil, "ARTWORK", nil, 1)
        a:SetSize(27, 27)
        a:SetPoint("CENTER", -6, 5)
        a:SetTexture(TOKENS, nil, nil, "TRILINEAR")
        a:SetTexCoord(0, 0.25, 0, 1)
        local b = tile:CreateTexture(nil, "ARTWORK", nil, 2)
        b:SetSize(27, 27)
        b:SetPoint("CENTER", 6, -5)
        b:SetTexture(TOKENS, nil, nil, "TRILINEAR")
        b:SetTexCoord(0.5, 0.75, 0, 1)
    end,
    open = function(arg) W.Toggle(arg) end,
    isOpen = function() return W.IsOpen() end,
    status = function()
        local out = {}
        local st = FojjiCoreDB and FojjiCoreDB.draughts
        if st and (st.w or 0) + (st.l or 0) + (st.d or 0) > 0 then
            out.stat = ("Won %d, lost %d"):format(st.w or 0, st.l or 0)
        end
        if game and game.mode == "duel" and not game.over then
            if myTurn() then out.badge, out.badgeText = "turn", "Your turn" else out.badge, out.badgeText = "live", "Their turn" end
        end
        return out
    end,
})
