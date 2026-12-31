local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media

-- Runic Sudoku: the classic 9x9 number puzzle on a slab of slate.
--   * every puzzle has exactly one answer and is graded by the reasoning it takes, not just by how
--     many runes are given
--   * puzzles are carved a few milliseconds at a time, so the game never stutters
--   * one shared puzzle a day with a guild board for the fastest time
-- Nothing here runs until the window is opened: the tables below are filled on first use.
local SU = {}
Games.Sudoku = SU

local LEVELS = {
    { key = "apprentice", name = "Apprentice", lo = 40, hi = 45, blurb = "A gentle start." },
    { key = "journeyman", name = "Journeyman", lo = 33, hi = 37, blurb = "A bit more thinking." },
    { key = "expert", name = "Expert", lo = 28, hi = 32, blurb = "For seasoned solvers." },
    { key = "artisan", name = "Artisan", lo = 24, hi = 27, blurb = "Few clues. Good luck." },
}
local LEVEL_INDEX = { apprentice = 1, journeyman = 2, expert = 3, artisan = 4 }
local MAX_TRIES = 30
local SLICE_MS = 4
local HINTS = 3

-- ================================================================ the puzzle engine
local band, bor = bit.band, bit.bor
local floor = math.floor
local BIT = { 1, 2, 4, 8, 16, 32, 64, 128, 256 }
local ROW, COL, BOX, PEERS, UNITS, POP, LOW = {}, {}, {}, {}, {}, {}, {}
local ready = false
local function prepare()
    if ready then return end
    ready = true
    for u = 1, 27 do UNITS[u] = {} end
    for i = 1, 81 do
        local r, c = floor((i - 1) / 9) + 1, (i - 1) % 9 + 1
        local b = floor((r - 1) / 3) * 3 + floor((c - 1) / 3) + 1
        ROW[i], COL[i], BOX[i] = r, c, b
        local U = UNITS[r] U[#U + 1] = i
        U = UNITS[9 + c] U[#U + 1] = i
        U = UNITS[18 + b] U[#U + 1] = i
    end
    for i = 1, 81 do
        local P = {}
        for j = 1, 81 do
            if j ~= i and (ROW[j] == ROW[i] or COL[j] == COL[i] or BOX[j] == BOX[i]) then P[#P + 1] = j end
        end
        PEERS[i] = P
    end
    POP[0], LOW[0] = 0, 0
    for m = 1, 511 do
        local n, low = 0, 0
        for d = 9, 1, -1 do
            if m % (BIT[d] * 2) >= BIT[d] then n, low = n + 1, d end
        end
        POP[m], LOW[m] = n, low
    end
end

-- Long jobs call tick() now and then. While a puzzle is being carved inside a coroutine, tick hands
-- the frame back once the time slice is used up; everywhere else it does nothing.
local slicer
local function tick() if slicer then slicer() end end

-- ---------------------------------------------------------------- counting answers (bitmask search)
-- The masks say which runes a row, column or box already holds. The search always fills the cell
-- with the fewest choices next and stops as soon as it has found `limit` answers.
local sRow, sCol, sBox, sGrid, sEmpty = {}, {}, {}, {}, {}
local sCount, sLimit, sRng = 0, 2, nil
local function search(n)
    if n == 0 then sCount = sCount + 1 return end
    local bestK, bestM, bestP = 0, 0, 10
    for k = 1, n do
        local i = sEmpty[k]
        local m = 511 - bor(bor(sRow[ROW[i]], sCol[COL[i]]), sBox[BOX[i]])
        local p = POP[m]
        if p < bestP then
            bestK, bestM, bestP = k, m, p
            if p <= 1 then break end
        end
    end
    if bestP == 0 then return end
    tick()
    local i = sEmpty[bestK]
    sEmpty[bestK] = sEmpty[n]
    local r, c, b = ROW[i], COL[i], BOX[i]
    local m = bestM
    while m > 0 do
        local d
        if sRng then
            local k, mm = sRng(1, POP[m]), m
            repeat d = LOW[mm] mm = mm - BIT[d] k = k - 1 until k == 0
        else
            d = LOW[m]
        end
        local bt = BIT[d]
        m = m - bt
        sRow[r], sCol[c], sBox[b] = sRow[r] + bt, sCol[c] + bt, sBox[b] + bt
        sGrid[i] = d
        search(n - 1)
        sRow[r], sCol[c], sBox[b] = sRow[r] - bt, sCol[c] - bt, sBox[b] - bt
        if sCount >= sLimit then break end
    end
    sEmpty[bestK] = i
end
-- Loads a grid (81 numbers, 0 = empty) into the search. False if it already breaks the rules.
local function searchLoad(grid)
    for k = 1, 9 do sRow[k], sCol[k], sBox[k] = 0, 0, 0 end
    local n = 0
    for i = 1, 81 do
        local d = grid[i]
        sGrid[i] = d
        if d ~= 0 then
            local bt, r, c, b = BIT[d], ROW[i], COL[i], BOX[i]
            if band(bor(bor(sRow[r], sCol[c]), sBox[b]), bt) ~= 0 then return false end
            sRow[r], sCol[c], sBox[b] = sRow[r] + bt, sCol[c] + bt, sBox[b] + bt
        else
            n = n + 1
            sEmpty[n] = i
        end
    end
    return true, n
end
-- How many answers does this grid have: 0, 1, or 2 (meaning "more than one").
local function countSolutions(grid, limit)
    prepare()
    local ok, n = searchLoad(grid)
    if not ok then return 0 end
    sCount, sLimit, sRng = 0, limit or 2, nil
    search(n)
    return sCount
end
-- Solves a grid; returns the answer as a new array, or nil if there is none.
local function solve(grid)
    prepare()
    local ok, n = searchLoad(grid)
    if not ok then return nil end
    sCount, sLimit, sRng = 0, 1, nil
    search(n)
    if sCount == 0 then return nil end
    local out = {}
    for i = 1, 81 do out[i] = sGrid[i] end
    return out
end
-- A complete, valid grid chosen by the dice.
local function fullGrid(rng, out)
    for k = 1, 9 do sRow[k], sCol[k], sBox[k] = 0, 0, 0 end
    for i = 1, 81 do sGrid[i], sEmpty[i] = 0, i end
    sCount, sLimit, sRng = 0, 1, rng
    search(81)
    sRng = nil
    for i = 1, 81 do out[i] = sGrid[i] end
    return out
end

-- ---------------------------------------------------------------- solving by reasoning
-- gVal is the grid, gCand the runes still possible in each empty cell (a bitmask).
-- The steps, easiest first:
--   1  a cell with one rune left                          (Apprentice)
--   2  the only place for a rune in a row, column or box  (Journeyman)
--   3  locked lines and matched pairs                     (Expert)
--   4  hidden pairs, triples, wings                       (Artisan)
local gVal, gCand = {}, {}
local gTech -- name of the last narrowing step that helped, for hints
local function gLoad(grid)
    for k = 1, 9 do sRow[k], sCol[k], sBox[k] = 0, 0, 0 end
    local left = 0
    for i = 1, 81 do
        local d = grid[i]
        gVal[i] = d
        if d ~= 0 then
            local bt, r, c, b = BIT[d], ROW[i], COL[i], BOX[i]
            sRow[r], sCol[c], sBox[b] = bor(sRow[r], bt), bor(sCol[c], bt), bor(sBox[b], bt)
        else
            left = left + 1
        end
    end
    for i = 1, 81 do
        if gVal[i] == 0 then
            gCand[i] = 511 - bor(bor(sRow[ROW[i]], sCol[COL[i]]), sBox[BOX[i]])
        else
            gCand[i] = 0
        end
    end
    return left
end
local function gPlace(i, d)
    gVal[i], gCand[i] = d, 0
    local bt, P = BIT[d], PEERS[i]
    local bt2 = bt + bt
    for k = 1, 20 do
        local p = P[k]
        local m = gCand[p]
        if m % bt2 >= bt then gCand[p] = m - bt end
    end
end
-- step 1: returns cell, rune for the first cell with a single rune left; -1 if a cell has none left
local function nakedSingle()
    for i = 1, 81 do
        if gVal[i] == 0 then
            local m = gCand[i]
            if m == 0 then return -1 end
            if POP[m] == 1 then return i, LOW[m] end
        end
    end
end
-- step 2: returns cell, rune, unit for a rune with one home left in a unit (from, to pick the units)
local function hiddenSingle(from, to)
    for u = from, to do
        local U = UNITS[u]
        local once, twice = 0, 0
        for k = 1, 9 do
            local m = gCand[U[k]]
            if m ~= 0 then
                twice = bor(twice, band(once, m))
                once = bor(once, m)
            end
        end
        local h = once - twice
        if h ~= 0 then
            local d = LOW[h]
            local bt = BIT[d]
            for k = 1, 9 do
                local i = U[k]
                if gCand[i] % (bt + bt) >= bt then return i, d, u end
            end
        end
    end
end
-- step 3a: a rune that must sit in one line of a box (or one box of a line) leaves the rest of it
local function lockedLines()
    local hit = false
    for u = 1, 27 do
        local U = UNITS[u]
        for d = 1, 9 do
            local bt = BIT[d]
            local bt2 = bt + bt
            local n, a, b, sameA, sameB = 0, 0, 0, true, true
            for k = 1, 9 do
                local i = U[k]
                if gCand[i] % bt2 >= bt then
                    n = n + 1
                    if u > 18 then
                        -- inside a box: do they share a row or a column?
                        if n == 1 then a, b = ROW[i], COL[i] else
                            if ROW[i] ~= a then sameA = false end
                            if COL[i] ~= b then sameB = false end
                        end
                    else
                        -- inside a line: do they share a box?
                        if n == 1 then a = BOX[i] elseif BOX[i] ~= a then sameA = false end
                        sameB = false
                    end
                end
            end
            if n >= 2 and (sameA or sameB) then
                local other
                if u > 18 then other = sameA and UNITS[a] or UNITS[9 + b] else other = UNITS[18 + a] end
                for k = 1, 9 do
                    local i = other[k]
                    local inside
                    if u > 18 then inside = BOX[i] == u - 18 elseif u > 9 then inside = COL[i] == u - 9 else inside = ROW[i] == u end
                    if not inside and gCand[i] % bt2 >= bt then
                        gCand[i] = gCand[i] - bt
                        hit = true
                    end
                end
            end
        end
    end
    return hit
end
-- step 3b: two cells in a unit that share the same two runes keep them for themselves
local function nakedPairs()
    local hit = false
    for u = 1, 27 do
        local U = UNITS[u]
        for k1 = 1, 8 do
            local m = gCand[U[k1]]
            if POP[m] == 2 then
                for k2 = k1 + 1, 9 do
                    if gCand[U[k2]] == m then
                        for k = 1, 9 do
                            if k ~= k1 and k ~= k2 then
                                local i = U[k]
                                local c = gCand[i]
                                local rest = c - band(c, m)
                                if rest ~= c then gCand[i] = rest hit = true end
                            end
                        end
                    end
                end
            end
        end
    end
    return hit
end
-- step 4a: three cells in a unit that hold only three runes between them
local function nakedTriples()
    local hit = false
    for u = 1, 27 do
        local U = UNITS[u]
        for k1 = 1, 7 do
            local m1 = gCand[U[k1]]
            if m1 ~= 0 and POP[m1] <= 3 then
                for k2 = k1 + 1, 8 do
                    local m2 = gCand[U[k2]]
                    if m2 ~= 0 and POP[bor(m1, m2)] <= 3 then
                        for k3 = k2 + 1, 9 do
                            local m3 = gCand[U[k3]]
                            if m3 ~= 0 then
                                local all = bor(bor(m1, m2), m3)
                                if POP[all] == 3 then
                                    for k = 1, 9 do
                                        if k ~= k1 and k ~= k2 and k ~= k3 then
                                            local i = U[k]
                                            local c = gCand[i]
                                            local rest = c - band(c, all)
                                            if rest ~= c then gCand[i] = rest hit = true end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return hit
end
-- step 4b: two runes that can only go in the same two cells of a unit push everything else out
local hpPos = {}
local function hiddenPairs()
    local hit = false
    for u = 1, 27 do
        local U = UNITS[u]
        for d = 1, 9 do
            local bt, pos = BIT[d], 0
            for k = 1, 9 do
                if gCand[U[k]] % (bt + bt) >= bt then pos = pos + BIT[k] end
            end
            hpPos[d] = pos
        end
        for d1 = 1, 8 do
            local pos = hpPos[d1]
            if POP[pos] == 2 then
                for d2 = d1 + 1, 9 do
                    if hpPos[d2] == pos then
                        local keep = BIT[d1] + BIT[d2]
                        for k = 1, 9 do
                            if pos % (BIT[k] * 2) >= BIT[k] then
                                local i = U[k]
                                if gCand[i] ~= keep then gCand[i] = keep hit = true end
                            end
                        end
                    end
                end
            end
        end
    end
    return hit
end
-- step 4c: a rune held to the same two columns in two rows (or the other way round) clears those lines
local function xWing()
    local hit = false
    for d = 1, 9 do
        local bt = BIT[d]
        local bt2 = bt + bt
        for base = 0, 9, 9 do -- 0: rows as the base, 9: columns
            for u = 1, 9 do
                local U, pos = UNITS[base + u], 0
                for k = 1, 9 do
                    if gCand[U[k]] % bt2 >= bt then pos = pos + BIT[k] end
                end
                hpPos[u] = pos
            end
            for u1 = 1, 8 do
                local pos = hpPos[u1]
                if POP[pos] == 2 then
                    for u2 = u1 + 1, 9 do
                        if hpPos[u2] == pos then
                            for k = 1, 9 do
                                if pos % (BIT[k] * 2) >= BIT[k] then
                                    local cross = UNITS[(9 - base) + k]
                                    for j = 1, 9 do
                                        if j ~= u1 and j ~= u2 then
                                            local i = cross[j]
                                            if gCand[i] % bt2 >= bt then gCand[i] = gCand[i] - bt hit = true end
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return hit
end
-- step 4d: a cell with two runes and two partners that each share one of them: whatever happens,
-- one partner takes their common third rune, so any cell that sees both partners can't have it
local function sees(a, b)
    return a ~= b and (ROW[a] == ROW[b] or COL[a] == COL[b] or BOX[a] == BOX[b])
end
local function wings()
    local hit = false
    for pv = 1, 81 do
        local m = gCand[pv]
        if POP[m] == 2 then
            local P = PEERS[pv]
            for k1 = 1, 19 do
                local a = P[k1]
                local ma = gCand[a]
                if POP[ma] == 2 and ma ~= m and band(ma, m) ~= 0 then
                    for k2 = k1 + 1, 20 do
                        local b = P[k2]
                        local mb = gCand[b]
                        -- the partners share exactly one rune (z), and it is not one of the middle cell's
                        if POP[mb] == 2 and mb ~= m and mb ~= ma and band(mb, m) ~= 0 then
                            local z = band(ma, mb)
                            if z ~= 0 and band(z, m) == 0 then
                                local Pa = PEERS[a]
                                for k = 1, 20 do
                                    local i = Pa[k]
                                    if i ~= b and i ~= pv and gCand[i] % (z + z) >= z and sees(i, b) then
                                        gCand[i] = gCand[i] - z
                                        hit = true
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return hit
end
-- one round of narrowing at the given step; true if any rune was ruled out
local function narrow(tier)
    if tier == 3 then
        if lockedLines() then gTech = "line" return true end
        if nakedPairs() then gTech = "pair" return true end
    else
        if hiddenPairs() then gTech = "hidden" return true end
        if nakedTriples() then gTech = "triple" return true end
        if xWing() then gTech = "wing" return true end
        if wings() then gTech = "wing" return true end
    end
    return false
end

-- Grades a grid: the hardest step needed to finish it (1 to 4), using steps up to maxTier only.
-- 5 means those steps are not enough (or the grid has more than one answer), 9 that it is broken.
-- With gate, a grid the simple steps can't finish is first checked for a second answer.
local function grade(grid, maxTier, gate)
    prepare()
    maxTier = maxTier or 4
    local left = gLoad(grid)
    local tier = 1
    while left > 0 do
        tick()
        -- every cell with one rune left
        local moved = false
        for i = 1, 81 do
            if gVal[i] == 0 then
                local m = gCand[i]
                if m == 0 then return 9 end
                if POP[m] == 1 then
                    gPlace(i, LOW[m])
                    left, moved = left - 1, true
                end
            end
        end
        if not moved and maxTier >= 2 then
            -- every rune with one home left in a row, column or box
            for u = 1, 27 do
                local U = UNITS[u]
                local once, twice = 0, 0
                for k = 1, 9 do
                    local m = gCand[U[k]]
                    if m ~= 0 then
                        twice = bor(twice, band(once, m))
                        once = bor(once, m)
                    end
                end
                local h = once - twice
                while h ~= 0 do
                    local d = LOW[h]
                    local bt = BIT[d]
                    h = h - bt
                    for k = 1, 9 do
                        local i = U[k]
                        if gCand[i] % (bt + bt) >= bt then
                            gPlace(i, d)
                            left, moved = left - 1, true
                            break
                        end
                    end
                end
            end
            if moved and tier < 2 then tier = 2 end
        end
        if not moved then
            if maxTier < 3 then return 5 end
            if gate then
                -- Before the slower steps, make sure what is left has one answer. The bitmask search
                -- spots a second answer far faster than the reasoning runs out of ideas.
                gate = false
                if countSolutions(gVal, 2) ~= 1 then return 5 end
            end
            if narrow(3) then
                if tier < 3 then tier = 3 end
            elseif maxTier >= 4 and narrow(4) then
                tier = 4
            else
                return 5
            end
        end
    end
    return tier
end

-- ---------------------------------------------------------------- carving a puzzle
local function shuffle(list, n, rng)
    for i = n, 2, -1 do
        local j = rng(1, i)
        list[i], list[j] = list[j], list[i]
    end
end
local cOrder, cSingle = {}, {}
-- Takes runes away from a full grid, two at a time (each with its mirror across the centre), as long
-- as the puzzle keeps one answer that can be reached with the level's reasoning.
local function carve(sol, level, rng, puz)
    local L = LEVELS[level]
    for i = 1, 81 do puz[i] = sol[i] end
    for i = 1, 41 do cOrder[i] = i end
    shuffle(cOrder, 41, rng)
    local target = rng(L.lo, L.hi)
    local clues, got = 81, 0
    -- a puzzle that the level's reasoning can finish has exactly one answer, so this one test
    -- covers both "is it fair" and "is it unique"
    local function fine()
        got = grade(puz, level, true)
        return got <= level
    end
    local have = 1 -- the reasoning the puzzle needs so far
    -- mirrored pairs, down to the rune count we are aiming for; while the puzzle is still too easy
    -- for its level, stop at the top of the range and keep the spare runes for the search below
    local function pairsDown()
        for k = 1, 41 do
            if clues <= (have >= level and target or L.hi) then break end
            local a = cOrder[k]
            local b = 82 - a
            local n = (puz[a] ~= 0 and 1 or 0) + ((b ~= a and puz[b] ~= 0) and 1 or 0)
            if n > 0 and clues - n >= L.lo then
                local da, db = puz[a], puz[b]
                puz[a], puz[b] = 0, 0
                if fine() then
                    clues, have = clues - n, got
                else
                    puz[a], puz[b] = da, db
                end
            end
        end
    end
    pairsDown()
    -- Too easy for its level (or too many runes left): look for the removal that brings out the
    -- level's reasoning. Mirrored pairs first; a single rune only when no pair will do, which
    -- costs a little of the mirror pattern. Failing both, take any removal and look again.
    while clues > L.lo and (clues > L.hi or have < level) do
        local found, spare, n = false, nil, 0
        shuffle(cOrder, 41, rng)
        for k = 1, 41 do
            local a = cOrder[k]
            local b = 82 - a
            n = (puz[a] ~= 0 and 1 or 0) + ((b ~= a and puz[b] ~= 0) and 1 or 0)
            if n > 0 and clues - n >= L.lo then
                local da, db = puz[a], puz[b]
                puz[a], puz[b] = 0, 0
                if fine() then
                    if got >= level or have >= level then found = true break end
                    spare = spare or a
                end
                puz[a], puz[b] = da, db
            end
        end
        if not found and not spare then
            for i = 1, 81 do cSingle[i] = i end
            shuffle(cSingle, 81, rng)
            for k = 1, 81 do
                local a = cSingle[k]
                if puz[a] ~= 0 then
                    local da = puz[a]
                    puz[a] = 0
                    n = 1
                    if fine() then
                        if got >= level or have >= level then found = true break end
                        spare = spare or -a
                    end
                    puz[a] = da
                end
            end
        end
        if found then
            clues, have = clues - n, got
        elseif spare and spare > 0 then
            n = (puz[spare] ~= 0 and 1 or 0) + ((82 - spare ~= spare and puz[82 - spare] ~= 0) and 1 or 0)
            puz[spare], puz[82 - spare] = 0, 0
            clues = clues - n
        elseif spare then
            puz[-spare] = 0
            clues = clues - 1
        else
            break
        end
    end
    if have >= level and clues > target then
        shuffle(cOrder, 41, rng)
        pairsDown()
    end
    return clues
end

-- Makes a puzzle of the given level (1 to 4) from a seed. The same seed always gives the same
-- puzzle. Returns { puzzle = "81 digits", sol = "81 digits", level, seed, clues, grade, tries }.
local gSol, gPuz = {}, {}
local function generate(level, seed)
    prepare()
    local L = LEVELS[level]
    local rng = Games.Rng(seed)
    local best, bestScore
    for try = 1, MAX_TRIES do
        fullGrid(rng, gSol)
        local clues = carve(gSol, level, rng, gPuz)
        local g = grade(gPuz, 4)
        -- how far from what was asked for: the right reasoning matters most, then the rune count
        local score = 0
        if g ~= level then score = score + (g == 5 and (level == 4 and 4 or 30) or math.abs(g - level) * 10) end
        if clues > L.hi then score = score + (clues - L.hi) end
        if not bestScore or score < bestScore then
            bestScore = score
            best = { puzzle = table.concat(gPuz), sol = table.concat(gSol), level = level, seed = seed, clues = clues, grade = g, tries = try }
            if score == 0 then break end
        end
    end
    best.tries = best.tries or MAX_TRIES
    return best
end

local function toGrid(str, out)
    out = out or {}
    for i = 1, 81 do out[i] = (str:byte(i) or 48) - 48 end
    return out
end


-- ---------------------------------------------------------------- hints
-- Looks at the grid as it stands and finds the next step a person would take.
-- Returns { cell, digit, kind, unit, tech }:
--   kind  "wrong" (a number that doesn't belong), "last" / "box" / "row" / "col" (the only place
--         for the number in that unit), "only" (nothing else fits the cell), "deep" (no simple reason)
--   tech  the narrowing step that had to come first, if any: "line" "pair" "hidden" "triple" "wing"
local hintOut = {}
local function unitKind(u) return u > 18 and "box" or u > 9 and "col" or "row" end
local function emptiesIn(u)
    local n, U = 0, UNITS[u]
    for k = 1, 9 do if gVal[U[k]] == 0 then n = n + 1 end end
    return n
end
local function findHint(grid, sol)
    prepare()
    local h = hintOut
    h.cell, h.digit, h.kind, h.unit, h.tech = nil, nil, nil, nil, nil
    for i = 1, 81 do
        if grid[i] ~= 0 and grid[i] ~= sol[i] then
            h.cell, h.digit, h.kind = i, sol[i], "wrong"
            return h
        end
    end
    if gLoad(grid) == 0 then return nil end
    gTech = nil
    for _ = 1, 200 do
        -- boxes first: they are the easiest to take in at a glance
        local i, d, u = hiddenSingle(19, 27)
        if not i then i, d, u = hiddenSingle(1, 18) end
        if i then
            h.cell, h.digit, h.unit, h.tech = i, d, u, gTech
            h.kind = emptiesIn(u) == 1 and "last" or unitKind(u)
            return h
        end
        i, d = nakedSingle()
        if i and i > 0 then
            h.cell, h.digit, h.kind, h.tech = i, d, "only", gTech
            return h
        end
        if i == -1 or not (narrow(3) or narrow(4)) then break end
    end
    -- nothing simple: point at the cell with the fewest choices left
    local best, bestP = nil, 10
    for i = 1, 81 do
        if grid[i] == 0 then
            local p = POP[gCand[i]]
            if p < bestP then best, bestP = i, p end
        end
    end
    if not best then return nil end
    h.cell, h.digit, h.kind = best, sol[best], "deep"
    return h
end
local UNIT_WORD = { row = "row", col = "column", box = "box" }
local TECH_LEAD = "Nearby numbers rule out the rest. "
local function hintText(h)
    if h.kind == "wrong" then return "This number is wrong. Take it out and try again." end
    if h.kind == "deep" then return Addon.Tr("Tricky one. A %d goes here."):format(h.digit) end
    local lead = h.tech and Addon.Tr(TECH_LEAD) or ""
    if h.kind == "last" then
        return lead .. Addon.Tr("Last gap in this %s. It must be %d."):format(Addon.Tr(UNIT_WORD[unitKind(h.unit)]), h.digit)
    elseif h.kind == "only" then
        return lead .. Addon.Tr("Only a %d fits here."):format(h.digit)
    end
    return lead .. Addon.Tr("The only spot for a %d in this %s."):format(h.digit, Addon.Tr(UNIT_WORD[h.kind]))
end

SU._core = { prepare = prepare, count = countSolutions, solve = solve, grade = grade, generate = generate, toGrid = toGrid,
    hint = findHint, hintText = hintText, LEVELS = LEVELS }

-- ================================================================ saved games
-- FojjiCoreDB.sudoku = { live = record, best = { [level key] = seconds }, solved = { [level key] = n },
--     daily = { day, t, done, mistakes, hints, stars, live = record }, streak, streakDay, level,
--     showMistakes, autoNotes, boards = (guild board, kept by Games.Scores) }
-- A record is one puzzle on the table:
--     { level, seed, day, puzzle = "81 digits", sol = "81 digits", grid = { 81 numbers }, notes = { 81 masks },
--       t = seconds played, mistakes, hints, state = "play" | "won" }
local win, cells
local games = {}      -- the puzzles on the table: games.play and games.daily
local job             -- the puzzle being carved: { mode, level, seed, day, co }
local mode = "play"   -- which of the two is showing
local tab = "play"    -- the tab: "play", "daily" or "board"
local notesMode = false
local ended = false   -- free play was ended by hand: the table stays empty until a new puzzle is asked for
local lastTick
local DIG = { "1", "2", "3", "4", "5", "6", "7", "8", "9" }

local function store()
    FojjiCoreDB.sudoku = FojjiCoreDB.sudoku or {}
    local st = FojjiCoreDB.sudoku
    st.best = st.best or {}
    st.solved = st.solved or {}
    return st
end
local function showMistakes() return store().showMistakes ~= false end
local function autoNotes() return store().autoNotes == true end
local function clock(sec)
    sec = floor(tonumber(sec) or 0)
    if sec >= 3600 then return ("%d:%02d:%02d"):format(floor(sec / 3600), floor(sec / 60) % 60, sec % 60) end
    return ("%d:%02d"):format(floor(sec / 60), sec % 60)
end
SU.Clock = clock
local function puzzleSeconds(rec)
    return rec.state == "won" and math.max(1, floor(rec.t + .5)) or rec.t
end
-- Day 0 of the games calendar was a Monday: Journeyman on weekdays, Expert at the weekend.
local function dailyLevel(day) return (day % 7) >= 5 and 3 or 2 end
local function dailySeed(day) return day * 7919 end

local board = Games.Scores.Make("SU", "sudoku", {
    sub = "daily", daily = true, max = 86400,
    better = function(a, b) return a < b end,
    format = function(v) return clock(v) end,
    title = "YOUR TIME TODAY",
    note = "Same puzzle for everyone. Fastest time wins.",
})

local function recount(g)
    local counts, left, wrong = g.counts, 0, 0
    for d = 1, 9 do counts[d] = 0 end
    local grid, sol = g.grid, g.sol
    for i = 1, 81 do
        local v = grid[i]
        if v == 0 then
            left = left + 1
        else
            counts[v] = counts[v] + 1
            if v ~= sol[i] then wrong = wrong + 1 end
        end
    end
    g.left, g.wrong = left, wrong
end
-- Turns a saved record into a puzzle on the table. Nil if the record can't be trusted.
local function wake(rec)
    if type(rec) ~= "table" or type(rec.puzzle) ~= "string" or type(rec.sol) ~= "string" then return nil end
    if #rec.puzzle ~= 81 or #rec.sol ~= 81 or rec.puzzle:find("%D") or rec.sol:find("[^1-9]") then return nil end
    rec.level = tonumber(rec.level)
    if not LEVELS[rec.level or 0] then return nil end
    if type(rec.grid) ~= "table" then rec.grid = {} end
    if type(rec.notes) ~= "table" then rec.notes = {} end
    local g = { rec = rec, given = toGrid(rec.puzzle), sol = toGrid(rec.sol), grid = rec.grid, notes = rec.notes, undo = {}, counts = {} }
    for i = 1, 81 do
        local given = g.given[i]
        if given ~= 0 and given ~= g.sol[i] then return nil end
        local v = tonumber(rec.grid[i]) or 0
        if given ~= 0 then v = given elseif v < 0 or v > 9 or v ~= floor(v) then v = 0 end
        local n = tonumber(rec.notes[i]) or 0
        if v ~= 0 or n < 0 or n > 511 or n ~= floor(n) then n = 0 end
        rec.grid[i], rec.notes[i] = v, n
    end
    rec.t = math.max(0, tonumber(rec.t) or 0)
    rec.mistakes = math.max(0, floor(tonumber(rec.mistakes) or 0))
    rec.hints = math.max(0, floor(tonumber(rec.hints) or 0))
    rec.state = rec.state == "won" and "won" or "play"
    recount(g)
    if rec.state == "play" and g.left == 0 and g.wrong == 0 then rec.state = "won" end
    return g
end
local function newRecord(p, day)
    local rec = { level = p.level, seed = p.seed, day = day, puzzle = p.puzzle, sol = p.sol, clues = p.clues,
        grid = toGrid(p.puzzle), notes = {}, t = 0, mistakes = 0, hints = 0, state = "play" }
    for i = 1, 81 do rec.notes[i] = 0 end
    return rec
end

-- ================================================================ the window
local CELL, BOARD = 48, 432
local SIDE, PADKEY, PADGAP = 184, 52, 6
local W, H = 14 + BOARD + 12 + SIDE + 14, 604
local TOP = 124 -- where the board starts, below the header, the tabs and the counters
local GIVEN = { 0.91, 0.85, 0.69 }   -- warm parchment: numbers the puzzle gave you
local MINE = { 0.49, 0.77, 1.00 }    -- arcane blue: numbers you placed
local BAD = { 1.00, 0.48, 0.42 }
local NOTE = { 0.72, 0.75, 0.80 }
local LIT = { 1.00, 0.93, 0.62 }
local SOFT = { 0.80, 0.82, 0.86 }
local GOLD = { 1.00, 0.82, 0.20 }
local FILLS = {
    [6] = { 0.14, 0.85, 0.69, 0.26 },
    [0] = { 0, 0, 0, 0 },
    { 0.48, 0.68, 1.00, 0.13 },  -- 1: shares a row, column or box with the picked cell
    { 0.38, 0.67, 1.00, 0.32 },   -- 2: holds the same number
    { 1.00, 0.30, 0.25, 0.26 },   -- 3: a mistake
    { 0.19, 0.51, 0.87, 0.46 },   -- 4: the picked cell
    { 1.00, 0.30, 0.25, 0.14 },   -- 5: the number a mistake clashes with
}
local NOTE_X = { -15, 0, 15, -15, 0, 15, -15, 0, 15 }
local NOTE_Y = { 15, 15, 15, 0, 0, 0, -15, -15, -15 }
local snd
local paintAll, say, loadMode, finish

local function playing(g)
    g = g or games[mode]
    return g ~= nil and g.rec.state == "play" and not (job and job.mode == mode)
end
local function busy() return win == nil or win.paused or tab == "board" or not playing() end

-- ---------------------------------------------------------------- the clock
-- Time is added up from the seconds actually spent looking at the puzzle: nothing is counted while
-- the window is closed, paused, or showing the leaderboard.
local function flushClock(pausing)
    local now = GetTime()
    if lastTick and win and (pausing or not win.paused) and tab ~= "board" and playing() then
        local dt = now - lastTick
        if dt > 0 then
            local rec = games[mode].rec
            rec.t = rec.t + (dt > 2 and 2 or dt)
        end
    end
    lastTick = now
end
local function paintClock()
    if not win then return end
    local g = games[mode]
    win.hud:Set("time", g and clock(puzzleSeconds(g.rec)) or "0:00")
    if win.nextLine and win.nextLine:IsShown() then
        local text = "Next puzzle in " .. Games.NextIn()
        if win.nextShown ~= text then
            win.nextShown = text
            win.nextLine:SetText(text)
        end
    end
end
local function onTick()
    flushClock()
    paintClock()
    -- a new day began while the finished daily was on screen: bring in the new puzzle
    local g = games.daily
    if tab == "daily" and g and g.rec.state == "won" and g.rec.day ~= Games.Today() and not job then loadMode("daily") end
end

-- ---------------------------------------------------------------- little effects (all AnimationGroups: no frame-by-frame code)
local function flash(cell, delay, color, peak, hold)
    if not Games.Motion() then return end
    local fl = cell.flash
    if not fl then
        fl = cell:CreateTexture(nil, "OVERLAY")
        fl:SetTexture(MEDIA .. "su-flash")
        fl:SetBlendMode("ADD")
        fl:SetPoint("TOPLEFT", -3, 3)
        fl:SetPoint("BOTTOMRIGHT", 3, -3)
        fl:SetAlpha(0)
        local ag = fl:CreateAnimationGroup()
        fl.up = ag:CreateAnimation("Alpha")
        fl.up:SetOrder(1)
        fl.up:SetFromAlpha(0)
        fl.up:SetDuration(0.10)
        fl.down = ag:CreateAnimation("Alpha")
        fl.down:SetOrder(2)
        fl.down:SetToAlpha(0)
        if fl.down.SetSmoothing then fl.down:SetSmoothing("OUT") end
        fl.ag = ag
        cell.flash = fl
    end
    fl:SetVertexColor(color[1], color[2], color[3])
    fl.up:SetToAlpha(peak or 0.7)
    fl.up:SetStartDelay(delay or 0)
    fl.down:SetFromAlpha(peak or 0.7)
    fl.down:SetDuration(hold or 0.42)
    if fl.ag:IsPlaying() then fl.ag:Stop() end
    fl.ag:Play()
end
local function sweep(u)
    local U = UNITS[u]
    for k = 1, 9 do flash(cells[U[k]], (k - 1) * 0.035, MINE, 0.55) end
end
local function wave(from)
    local r0, c0 = ROW[from], COL[from]
    for i = 1, 81 do
        local dr, dc = ROW[i] - r0, COL[i] - c0
        flash(cells[i], math.sqrt(dr * dr + dc * dc) * 0.055, GOLD, 0.75, 0.6)
    end
end

-- ---------------------------------------------------------------- painting
local clash = {}

local function openFor(g, i, d)
    if g.grid[i] ~= 0 then return false end
    local peers = PEERS[i]
    for k = 1, 20 do
        if g.grid[peers[k]] == d then return false end
    end
    return true
end
local function paintCell(g, i, focus, sr, sc, sb, marks)
    local cell = cells[i]
    local v = g.grid[i]
    local given = g.given[i] ~= 0
    local wrong = marks and v ~= 0 and not given and v ~= g.sol[i]
    local text = v ~= 0 and DIG[v] or ""
    if cell.shown ~= text then
        cell.shown = text
        cell.num:SetText(text)
    end
    local tone = wrong and BAD or (given and GIVEN or MINE)
    if cell.tone ~= tone then
        cell.tone = tone
        cell.num:SetTone(tone)
    end
    if cell.wrong ~= wrong then
        cell.wrong = wrong
        cell.mark:SetShown(wrong)
    end
    local n = v == 0 and g.notes[i] or 0
    local lit = (n ~= 0 and focus) or 0
    if cell.noteMask ~= n or cell.noteLit ~= lit then
        cell.noteMask, cell.noteLit = n, lit
        for d = 1, 9 do
            local fs = cell.notes[d]
            if n % (BIT[d] * 2) >= BIT[d] then
                if not fs then
                    fs = Kit.Text(cell, 11, NOTE, "CENTER")
                    fs:SetPoint("CENTER", NOTE_X[d], NOTE_Y[d])
                    fs:SetText(DIG[d])
                    cell.notes[d] = fs
                end
                fs:SetTone(d == lit and LIT or NOTE)
                fs:Show()
            elseif fs then
                fs:Hide()
            end
        end
    end
    local h = 0
    if i == g.sel then h = 4
    elseif wrong then h = 3
    elseif clash[i] then h = 5
    elseif focus and v == focus then h = 2
    elseif g.pinned and openFor(g, i, g.pinned) then h = 6
    elseif sr and (ROW[i] == sr or COL[i] == sc or BOX[i] == sb) then h = 1 end
    if cell.h ~= h then
        cell.h = h
        local c = FILLS[h]
        cell.fill:SetColorTexture(c[1], c[2], c[3], c[4])
    end
end

local IDLE_HELP = "Click a cell, then a number."
local function defaultLine(g)
    if job and job.mode == mode then return Addon.Tr(LEVELS[job.level].name) .. ". " .. Addon.Tr(LEVELS[job.level].blurb) end
    if not g then return (mode == "play" and ended) and "Puzzle ended. Press New puzzle for another." or "" end
    if g.rec.state == "won" then
        return mode == "daily" and "Solved! Come back tomorrow for a new one." or "Solved! Press New puzzle for another."
    end
    if g.left == 0 and g.wrong > 0 then return "All filled in, but something's not right." end
    if notesMode then return "Notes are on. Press N to switch back." end
    if g.sel then return "Type or click a number. Hold Shift to pencil it in." end
    return IDLE_HELP
end
function say(text, tone)
    if not win then return end
    win.said = text
    text = text or defaultLine(games[mode])
    if win.lineText ~= text then
        win.lineText = text
        win.line:SetText(text)
    end
    tone = text ~= win.said and SOFT or tone or SOFT
    if win.lineTone ~= tone then
        win.lineTone = tone
        win.line:SetTone(tone)
    end
end

local function paintSide(g)
    local f = win
    local live = g ~= nil and g.rec.state == "play" and not (job and job.mode == mode)
    local notes = live and g.sel and g.grid[g.sel] == 0 and g.notes[g.sel] or 0
    for d = 1, 9 do
        local key = f.pad[d]
        local pinned = live and g.pinned == d or false
        if key.pinned ~= pinned then
            key.pinned = pinned
            key.pin:SetShown(pinned)
            key.remaining:SetColorTexture(pinned and .42 or .55, pinned and 1 or .8, pinned and .77 or 1, .95)
            if pinned then Games.Pop(key.num, 1.15, .16) end
        end
        local pencilled = notes % (2 * BIT[d]) >= BIT[d]
        if key.pencilled ~= pencilled then
            key.pencilled = pencilled
            key.underline:SetShown(pencilled)
        end
        local left = g and (9 - g.counts[d]) or 9
        if left < 0 then left = 0 end
        local text = (g and left > 0) and DIG[left] or ""
        if key.shown ~= text then
            key.shown = text
            key.count:SetText(text)
            key.remaining:SetShown(g ~= nil and left > 0)
            key.remaining:SetWidth(math.max(1, 3 * left))
        end
        -- 0: nothing to do here, 1: ready, 2: the lit number, 3: all nine are on the board
        local state = (not live and 0) or (g.digit == d and 2) or (left == 0 and 3) or 1
        if key.state ~= state then
            key.state = state
            local faded = state == 0 or state == 3
            key.face:SetVertexColor(state == 2 and .47 or .69, state == 2 and .84 or .79, 1, faded and .4 or 1)
            key.num:SetAlpha(faded and 0.45 or 1)
            key.edge:SetShown(state == 2)
        end
        local ticked = live and left == 0
        if key.ticked ~= ticked then
            key.ticked = ticked
            key.tick:SetShown(ticked)
        end
    end
    local hintsLeft = g and math.max(0, HINTS - g.rec.hints) or HINTS
    local label = hintsLeft == 1 and "Hint (1 left)" or Addon.Tr("Hint (%d left)"):format(hintsLeft)
    if f.hintLabel ~= label then
        f.hintLabel = label
        f.hintBtn:SetLabel(label)
    end
    f.hintBtn:SetEnabled(live and hintsLeft > 0)
    f.undoBtn:SetEnabled(live and #g.undo > 0)
    f.eraseBtn:SetEnabled(live)
    f.notesBtn:SetEnabled(live)
    if f.notesOn ~= notesMode then
        f.notesOn = notesMode
        f.notesBtn:SetLabel(notesMode and "Notes: on" or "Notes: off")
        f.notesBtn:SetActive(notesMode)
    end
end
local function paintHud(g)
    local f = win
    f.hud:Set("time", g and clock(puzzleSeconds(g.rec)) or "0:00")
    local lv = g and g.rec.level or (job and job.level) or (mode == "daily" and dailyLevel(Games.Today())) or store().level or 1
    f.hud:Set("level", LEVELS[lv] and LEVELS[lv].name or "")
    -- level names differ in width: keep the chevron just right of the name
    local shown = f.hud.blocks.level.shown
    if f.levelChev and f.levelChevFor ~= shown then
        f.levelChevFor = shown
        f.levelChev:ClearAllPoints()
        f.levelChev:SetPoint("LEFT", f.hud.blocks.level.value, "RIGHT", 5, -1)
    end
    if g and not showMistakes() and g.rec.state == "play" then
        f.hud:Set("mistakes", "hidden", NOTE)
    else
        local n = g and g.rec.mistakes or 0
        f.hud:Set("mistakes", n, n > 0 and BAD or C.white)
    end
end
local function paintMode()
    local f = win
    local st = store()
    local daily = mode == "daily"
    f.newBtn:SetShown(not daily)
    f.levelBtn:SetShown(not daily)
    f.bestLine:SetShown(not daily)
    -- the daily level is fixed, so the level in the counters is only a button in free play
    f.levelChev:SetShown(not daily)
    f.levelHit:EnableMouse(not daily)
    if daily and f.levelHot then f.levelHit:GetScript("OnLeave")(f.levelHit) end
    f.dailyNote:SetShown(daily)
    f.nextLine:SetShown(daily)
    if daily then
        local g = games.daily
        local streak = (st.streakDay and st.streakDay >= Games.Today() - 1) and st.streak or 0
        local text = "One puzzle a day, the same for everyone."
        if g and g.rec.day ~= Games.Today() then text = "This is an older puzzle. Today's is ready."
        elseif streak and streak > 1 then text = Addon.Tr(text) .. "\n" .. Addon.Tr("You've solved %d days in a row."):format(streak) end
        f.dailyNote:SetText(text)
        f.nextShown = nil
    else
        local g = games.play
        local lv = g and g.rec.level or st.level or 1
        local key = LEVELS[lv].key
        local best, n = st.best[key], st.solved[key] or 0
        f.bestLine:SetText(Addon.Tr("Best %s  ·  Solved %d"):format(best and clock(best) or "–", n))
        local label = Addon.Tr("Level: %s"):format(Addon.Tr(LEVELS[lv].name))
        if f.levelLabel ~= label then
            f.levelLabel = label
            f.levelBtn:SetLabel(label)
        end
    end
end
function paintAll()
    if not (win and cells) then return end
    local g = games[mode]
    local carving = job ~= nil and job.mode == mode
    win.carve:SetShown(carving)
    if g and not carving then
        local focus = g.pinned or g.sel and g.grid[g.sel] ~= 0 and g.grid[g.sel] or g.digit
        local sr, sc, sb
        if g.sel then sr, sc, sb = ROW[g.sel], COL[g.sel], BOX[g.sel] end
        local marks = showMistakes() and g.rec.state == "play"
        for i = 1, 81 do clash[i] = nil end
        if marks and g.wrong > 0 then
            for i = 1, 81 do
                local v = g.grid[i]
                if v ~= 0 and g.given[i] == 0 and v ~= g.sol[i] then
                    local P = PEERS[i]
                    for k = 1, 20 do if g.grid[P[k]] == v then clash[P[k]] = true end end
                end
            end
        end
        for i = 1, 81 do paintCell(g, i, focus, sr, sc, sb, marks) end
        win.cellHost:Show()
        if g.sel and g.rec.state == "play" then
            win.ring:ClearAllPoints()
            win.ring:SetPoint("TOPLEFT", cells[g.sel], "TOPLEFT", -1, 1)
            win.ring:SetPoint("BOTTOMRIGHT", cells[g.sel], "BOTTOMRIGHT", 1, -1)
            win.ring.row:SetPoint("RIGHT", win.slab, "TOPLEFT", -4, -CELL * (sr - .5))
            win.ring.col:SetPoint("TOP", win.slab, "BOTTOMLEFT", CELL * (sc - .5), -3)
            win.ring:Show()
        else
            win.ring:Hide()
        end
    else
        win.cellHost:Hide()
        win.ring:Hide()
    end
    paintSide(g)
    paintHud(g)
    paintMode()
    say(win.said, win.lineTone)
    if win.tools then win.tools:Sync() end
end

-- ---------------------------------------------------------------- playing
local function fillNotes(g)
    prepare()
    gLoad(g.grid)
    for i = 1, 81 do g.notes[i] = g.grid[i] == 0 and gCand[i] or 0 end
end
local function pushUndo(g, i)
    local u = g.undo
    if #u >= 300 then table.remove(u, 1) end
    local e = { i = i, v = g.grid[i], n = g.notes[i] }
    u[#u + 1] = e
    return e
end
local function unitDone(g, u)
    local U = UNITS[u]
    for k = 1, 9 do
        local i = U[k]
        if g.grid[i] ~= g.sol[i] then return false end
    end
    return true
end
local function pick(i)
    local g = games[mode]
    if not g or busy() then return end
    if i and (i < 1 or i > 81) then i = nil end
    g.sel = i
    if not i or (g.grid[i] ~= 0 and g.grid[i] ~= g.pinned) then g.pinned = nil end
    if i and g.grid[i] ~= 0 then g.digit = g.grid[i] end
    win.said = nil
    paintAll()
end
local function place(i, d)
    local g = games[mode]
    if not g or busy() or not i or g.given[i] ~= 0 or not DIG[d] then return false end
    if g.grid[i] == d then return false end
    local e = pushUndo(g, i)
    g.grid[i], g.notes[i] = d, 0
    if g.pinned ~= d then g.pinned = nil end
    g.digit = d
    -- pencil marks of this number in the same row, column and box have had their answer
    local bt, P = BIT[d], PEERS[i]
    for k = 1, 20 do
        local p = P[k]
        local n = g.notes[p]
        if n % (bt + bt) >= bt then
            g.notes[p] = n - bt
            e.peers = e.peers or {}
            e.peers[#e.peers + 1] = p
            local distance = math.abs(ROW[p]-ROW[i]) + math.abs(COL[p]-COL[i])
            flash(cells[p], distance*.022, MINE, .23, .21)
        end
    end
    if e.v ~= 0 and autoNotes() then fillNotes(g) end
    recount(g)
    win.said = nil
    if g.counts[d] >= 9 then g.pinned = nil end
    local right = d == g.sol[i]
    if not right then
        g.rec.mistakes = g.rec.mistakes + 1
        if showMistakes() then
            snd.Play("jewel-bad")
            win.hud:Pop("mistakes")
            flash(cells[i], 0, BAD, 0.6)
        else
            snd.Play("arc-chalk")
        end
    else
        local done = 0
        if unitDone(g, ROW[i]) then sweep(ROW[i]) done = done + 1 end
        if unitDone(g, 9 + COL[i]) then sweep(9 + COL[i]) done = done + 1 end
        if unitDone(g, 18 + BOX[i]) then sweep(18 + BOX[i]) done = done + 1 end
        if g.left == 0 and g.wrong == 0 then
            paintAll()
            finish(g, i)
            return true
        end
        snd.Play(done > 0 and ("sf-note" .. (4 + done * 3)) or "arc-click")
        if g.counts[d] == 9 then
                Games.Pop(win.pad[d].num, 1.16, 0.2)
                Games.Glint(win.pad[d].num, "sky", 43, true)
            elseif done > 0 then Games.Glint(cells[i].num, "mint", 34) end
    end
    paintAll()
    Games.Pop(cells[i].num, 1.28, 0.16)
    return true
end
local function toggleNote(i, d)
    local g = games[mode]
    if not g or busy() or not i or g.given[i] ~= 0 or g.grid[i] ~= 0 or not DIG[d] then return false end
    pushUndo(g, i)
    local n, bt = g.notes[i], BIT[d]
    g.notes[i] = (n % (bt + bt) >= bt) and n - bt or n + bt
    g.digit = d
    if g.pinned ~= d then g.pinned = nil end
    win.said = nil
    snd.Play(856)
    paintAll()
    return true
end
local function erase(i)
    local g = games[mode]
    if not g or busy() or not i or g.given[i] ~= 0 then return false end
    if g.grid[i] == 0 and g.notes[i] == 0 then return false end
    pushUndo(g, i)
    if g.grid[i] ~= 0 then g.grid[i] = 0 else g.notes[i] = 0 end
    recount(g)
    if autoNotes() then fillNotes(g) end
    win.said = nil
    snd.Play(857)
    paintAll()
    return true
end
local function undo()
    local g = games[mode]
    if not g or busy() then return false end
    local e = table.remove(g.undo)
    if not e then return false end
    local was = g.grid[e.i]
    g.grid[e.i], g.notes[e.i] = e.v, e.n
    if e.peers and was ~= 0 then
        local bt = BIT[was]
        for _, p in ipairs(e.peers) do
            local n = g.notes[p]
            if g.grid[p] == 0 and n % (bt + bt) < bt then g.notes[p] = n + bt end
        end
    end
    recount(g)
    if autoNotes() then fillNotes(g) end
    g.sel = e.i
    if g.pinned and e.v ~= 0 and e.v ~= g.pinned then g.pinned = nil end
    win.said = nil
    snd.Play(857)
    paintAll()
    return true
end
local function hint()
    local g = games[mode]
    if not g or busy() or g.rec.hints >= HINTS then return false end
    local h = findHint(g.grid, g.sol)
    if not h then return false end
    g.sel = h.cell
    snd.Play(836)
    if h.kind == "wrong" then
        -- with mistakes showing, the number is already marked: pointing at it costs nothing
        if not showMistakes() then g.rec.hints = g.rec.hints + 1 end
        paintAll()
        flash(cells[h.cell], 0, BAD, 0.7, 0.8)
        say(hintText(h), LIT)
        return true
    end
    g.rec.hints = g.rec.hints + 1
    local text = hintText(h)
    local u = h.unit
    place(h.cell, h.digit)
    if playing(g) then
        if u and not unitDone(g, u) then
            local U = UNITS[u]
            for k = 1, 9 do flash(cells[U[k]], 0, LIT, U[k] == h.cell and 0.7 or 0.28, 0.9) end
        else
            flash(cells[h.cell], 0, LIT, 0.7, 0.9)
        end
        say(text, LIT)
    end
    return true
end
local function setNotesMode(on)
    notesMode = on and true or false
    if win then
        win.said = nil
        snd.Play(notesMode and 856 or 857)
        paintAll()
    end
end
-- a number from the pad or the keyboard; asNote is Shift or a right-click
local function digit(d, asNote)
    local g = games[mode]
    if not g or busy() then return end
    local i = g.sel
    if i and g.given[i] == 0 then
        if notesMode or asNote then
            if g.grid[i] == 0 then toggleNote(i, d) return end
        elseif g.grid[i] == d then
            erase(i)
            return
        else
            place(i, d)
            return
        end
    end
    -- nothing to write on: just light that number up across the board (again to switch it off)
    g.pinned = nil
    if g.digit == d and not (i and g.grid[i] == d) then g.digit = nil else g.digit = d end
    if i and g.grid[i] ~= 0 and g.grid[i] ~= g.digit then g.sel = nil end
    win.said = nil
    paintAll()
end
local function move(dr, dc)
    local g = games[mode]
    if not g or busy() then return end
    local i = g.sel or 41
    local r, c = ROW[i] + dr, COL[i] + dc
    if r < 1 then r = 9 elseif r > 9 then r = 1 end
    if c < 1 then c = 9 elseif c > 9 then c = 1 end
    pick((r - 1) * 9 + c)
end

-- ---------------------------------------------------------------- finishing
local function starsFor(rec)
    local slips = rec.mistakes + rec.hints
    return slips == 0 and 3 or slips <= 3 and 2 or 1
end
local function showCard(g)
    if not (win and win:IsShown() and games[mode] == g and tab ~= "board") then return end
    local rec, st = g.rec, store()
    local L = LEVELS[rec.level]
    local lines = { ("%s  ·  %s  ·  %s"):format(L.name, rec.mistakes == 1 and "1 mistake" or (rec.mistakes .. " mistakes"), rec.hints == 1 and "1 hint" or (rec.hints .. " hints")) }
    local buttons
    if mode == "daily" then
        local streak = st.streak or 0
        if rec.day == Games.Today() then
            lines[2] = streak > 1 and Addon.Tr("%d days in a row. Come back tomorrow!"):format(streak) or "Come back tomorrow for the next one."
            buttons = { { "Free play", function() win.tabs:Select("play") end }, { "Leaderboard", function() win.tabs:Select("board") end } }
        else
            lines[2] = "An older puzzle. It's not on today's board."
            buttons = { { "Today's puzzle", function() loadMode("daily") end } }
        end
    else
        local best = st.best[L.key]
        lines[2] = best and ("Your best: " .. clock(best)) or nil
        buttons = { { Addon.TrAs("Look", "board") } }
        if rec.level < 4 and starsFor(rec) == 3 then
            local up = rec.level + 1
            buttons[2] = { Addon.Tr("Try %s"):format(Addon.Tr(LEVELS[up].name)), function() SU.New(up) end }
        end
        buttons[#buttons + 1] = { "New puzzle", function() SU.New(rec.level) end }
    end
    win.card:Open({ title = mode == "daily" and "Daily puzzle solved!" or "Puzzle solved!", tone = "win", big = clock(puzzleSeconds(rec)),
        lines = lines, stars = starsFor(rec), best = g.newBest, buttons = buttons })
    local box = win.card.box
    local width = (#buttons - 1) * 8
    for i = 1, #buttons do
        local b = box.buttons[i]
        b:SetWidth(math.max(b:GetWidth(), math.ceil(b.label:GetStringWidth() + 16)))
        width = width + b:GetWidth()
    end
    box:SetWidth(math.max(300, width + 24))
    local x = width / 2
    for i = 1, #buttons do
        local b = box.buttons[i]
        b:ClearAllPoints()
        b:SetPoint("BOTTOMRIGHT", box, "BOTTOM", x, 14)
        x = x - b:GetWidth() - 8
    end
end
function finish(g, last)
    g.pinned = nil
    local rec, st = g.rec, store()
    flushClock()
    rec.state = "won"
    g.sel, g.digit = nil, nil
    notesMode = false
    local secs = puzzleSeconds(rec)
    local L = LEVELS[rec.level]
    g.newBest = false
    if g == games.daily then
        local d = st.daily
        if type(d) ~= "table" or d.day ~= rec.day then d = { day = rec.day } st.daily = d end
        d.done, d.t, d.mistakes, d.hints, d.stars, d.live = true, secs, rec.mistakes, rec.hints, starsFor(rec), rec
        if st.streakDay ~= rec.day then
            st.streak = (st.streakDay == rec.day - 1) and (st.streak or 0) + 1 or 1
            st.streakDay = rec.day
        end
        if rec.day == Games.Today() then g.newBest = board:Submit(secs) and true or false end
    else
        st.solved[L.key] = (st.solved[L.key] or 0) + 1
        if not st.best[L.key] or secs < st.best[L.key] then
            g.newBest = st.best[L.key] ~= nil
            st.best[L.key] = secs
        end
        if st.live == rec then st.live = nil end
    end
    Games.Notify("sudoku")
    Games.Notify("sudoku-daily")
    if win then
        snd.Play("arc-victory")
        wave(last or 41)
        win.said = nil
        paintAll()
        C_Timer.After(1.15, function() showCard(g) end)
    end
end

-- ---------------------------------------------------------------- carving in the background
local sliceStart, sliceN = 0, 0
local function sliceCheck()
    sliceN = sliceN + 1
    if sliceN >= 6 then
        sliceN = 0
        if debugprofilestop() - sliceStart >= SLICE_MS then coroutine.yield() end
    end
end
local function adopt(j, p)
    local st = store()
    local rec = newRecord(p, j.day)
    if j.mode == "daily" then
        local d = st.daily
        if type(d) ~= "table" or d.day ~= j.day then d = { day = j.day, t = 0 } st.daily = d end
        if d.done then
            -- already solved today (the saved board was lost): show it finished
            rec.grid, rec.state, rec.t = toGrid(p.sol), "won", d.t or 0
            rec.mistakes, rec.hints = d.mistakes or 0, d.hints or 0
        end
        d.live = rec
    else
        st.live = rec
        st.level = j.level
    end
    local g = wake(rec)
    games[j.mode] = g
    if autoNotes() and g.rec.state == "play" then fillNotes(g) end
    return g
end
local function carveStep()
    local j = job
    if not j then
        win.loop:Stop()
        return
    end
    slicer, sliceStart, sliceN = sliceCheck, debugprofilestop(), 0
    local ok, p = coroutine.resume(j.co)
    slicer = nil
    if ok and coroutine.status(j.co) ~= "dead" then return end
    job = nil
    win.loop:Stop()
    if not ok or type(p) ~= "table" then
        -- should never happen; fall back to carving in one go so the player still gets a puzzle
        p = generate(j.level, j.seed)
    end
    adopt(j, p)
    lastTick = GetTime()
    if win:IsShown() then snd.Play("chess-start") end
    win.said = nil
    paintAll()
    Games.Notify(j.mode == "daily" and "sudoku-daily" or "sudoku")
end
local function startJob(m, level, seed, day)
    if m == "play" then ended = false end
    job = { mode = m, level = level, seed = seed, day = day }
    job.co = coroutine.create(function() return generate(level, seed) end)
    games[m] = nil
    if win then
        win.card:Close()
        win.said = nil
        paintAll()
        if win:IsShown() then win.loop:Start() end
    end
end

-- Brings the free-play or the daily puzzle onto the table, from memory, from the saved game, or
-- by carving a new one.
function loadMode(m)
    local st = store()
    mode = m
    if job and job.mode ~= m then job = nil end -- one puzzle at a time: the other is carved again when it is next wanted
    if m == "daily" then
        local day = Games.Today()
        local g = games.daily
        if g and g.rec.day ~= day then g, games.daily = nil, nil end
        if not g and not job then
            local d = st.daily
            if type(d) == "table" and d.day == day and d.live then
                g = wake(d.live)
                if g and (g.rec.day ~= day or (d.done and g.rec.state ~= "won")) then g = nil end
                games.daily = g
            end
            if not g then startJob("daily", dailyLevel(day), dailySeed(day), day) end
        end
    else
        if not games.play and not job and not ended then
            local g = st.live and wake(st.live)
            if g and g.rec.state == "play" then
                games.play = g
            else
                st.live = nil
                startJob("play", LEVELS[st.level or 0] and st.level or 1, math.random(1, 2000000000))
            end
        end
    end
    if win then
        win.card:Close()
        win.said = nil
        lastTick = GetTime()
        paintAll()
        local g = games[m]
        if g and g.rec.state == "won" and win:IsShown() and tab ~= "board" then showCard(g) end
        if job and win:IsShown() then win.loop:Start() end
    end
end

-- A new free-play puzzle at a level (1 to 4). seed is for tests.
function SU.New(level, seed)
    level = LEVELS[level] and level or LEVEL_INDEX[tostring(level):lower()] or store().level or 1
    store().level = level
    if win and win.paused then win:Resume(true) end
    notesMode = false
    mode = "play"
    startJob("play", level, seed or math.random(1, 2000000000))
    if win and tab ~= "play" then win.tabs:Select("play") end
end

-- ---------------------------------------------------------------- building the window
local HELP = {
    "Fill every row, column and box with 1 to 9.",
    "Click a cell, then click or type a number.",
    "Right-click a cell to pencil in a note.",
    "Tab and Shift-Tab move between empty cells.",
    "Right-click a filled cell to limit Tab to places where that digit fits.",
    "Stuck? Press H for a hint.",
}
local KEYS = {
    ["1"] = 1, ["2"] = 2, ["3"] = 3, ["4"] = 4, ["5"] = 5, ["6"] = 6, ["7"] = 7, ["8"] = 8, ["9"] = 9,
    NUMPAD1 = 1, NUMPAD2 = 2, NUMPAD3 = 3, NUMPAD4 = 4, NUMPAD5 = 5, NUMPAD6 = 6, NUMPAD7 = 7, NUMPAD8 = 8, NUMPAD9 = 9,
    UP = "up", DOWN = "down", LEFT = "left", RIGHT = "right",
    TAB = "gap", N = "notes", BACKSPACE = "erase", DELETE = "erase", H = "hint", Z = "undo", P = "pause",
}
-- Number keys belong to the action bars, so they are only borrowed while a cell is picked and the
-- cursor is over the window (P, to pause, needs only the cursor). Move the cursor away (or close the window) and they are the bars' again.
local function wantsKey(key)
    if not KEYS[key] or busy() or not win:IsMouseOver() then return false end
    if key == "TAB" and ((IsAltKeyDown and IsAltKeyDown()) or (IsControlKeyDown and IsControlKeyDown())) then return false end
    return key == "P" or games[mode].sel ~= nil
end
local function onKey(key)
    local k = KEYS[key]
    local g = games[mode]
    if not (k and g) then return end
    if type(k) == "number" then digit(k, IsShiftKeyDown and IsShiftKeyDown() or false)
    elseif k == "up" then move(-1, 0)
    elseif k == "down" then move(1, 0)
    elseif k == "left" then move(0, -1)
    elseif k == "right" then move(0, 1)
    elseif k == "gap" and g.sel then
        local step = IsShiftKeyDown and IsShiftKeyDown() and -1 or 1
        local gap
        for n = 1, 80 do
            local i = (g.sel - 1 + n * step) % 81 + 1
            if g.grid[i] == 0 then
                gap = gap or i
                if not g.pinned or openFor(g, i, g.pinned) then pick(i) return end
            end
        end
        if gap and g.pinned and not openFor(g, g.sel, g.pinned) then
            g.pinned = nil
            pick(gap)
        end
    elseif k == "notes" then setNotesMode(not notesMode)
    elseif k == "erase" then erase(g.sel)
    elseif k == "hint" then hint()
    elseif k == "undo" then undo()
    elseif k == "pause" then win:Pause("manual") end
end

local function cellClick(self, button)
    local g = games[mode]
    if not g or busy() then return end
    if button == "RightButton" then
        local v = g.grid[self.i]
        if v ~= 0 then
            if g.pinned == v or g.counts[v] >= 9 then
                g.pinned = nil
            else
                g.pinned = v
                flash(self, 0, MINE, .47, .28)
            end
            pick(self.i)
            return
        end
        local d = g.digit
        if d and g.grid[self.i] == 0 and g.given[self.i] == 0 then
            toggleNote(self.i, d)
        elseif not d then
            say("Pick a number first, then right-click to pencil it in.", LIT)
        end
        return
    end
    pick(self.i)
end
local function cellEnter(self)
    if busy() then return end
    win.hover:ClearAllPoints()
    win.hover:SetAllPoints(self)
    win.hover:Show()
end
local function cellLeave() win.hover:Hide() end
local function padClick(self, button)
    digit(self.d, button == "RightButton" or (IsShiftKeyDown and IsShiftKeyDown()) or false)
end
local function padEnter(self)
    self.hl:Show()
    local g = games[mode]
    local left = g and math.max(0, 9 - g.counts[self.d]) or 9
    local tip = left == 0 and "All nine are on the board." or (left == 1 and "1 left to place." or left .. " left to place.")
    Kit.Tip(self, DIG[self.d], tip)
end
local function padLeave(self)
    self.hl:Hide()
    if GameTooltip then GameTooltip:Hide() end
end

local function line(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a)
    return t
end
local function hasProgress(g)
    if not (g and g.rec.state == "play") then return false end
    for i = 1, 81 do if g.given[i] == 0 and g.grid[i] ~= 0 then return true end end
    return false
end
local function askNew(level)
    if hasProgress(games.play) then
        Kit.Confirm("Leave this puzzle and start a new one?", function() SU.New(level) end)
    else
        SU.New(level)
    end
end
-- Ends the free-play puzzle on the table: it is thrown away unsolved and nothing is counted.
-- The daily puzzle can't be ended: it is the same puzzle all day and its clock is the score.
local function canEnd() return mode == "play" and tab == "play" and playing() end
local function endPuzzle()
    if not canEnd() then return end
    if win and win.paused then win:Resume(true) end
    if Kit.CloseMenu then Kit.CloseMenu() end
    games.play, notesMode, ended = nil, false, true
    store().live = nil
    if win then
        win.card:Close()
        win.hover:Hide()
        win.said = nil
        paintAll()
    end
    Games.Notify("sudoku")
end
local function currentLevel()
    local g = games.play
    local lv = (g and g.rec.level) or (job and job.mode == "play" and job.level) or store().level
    return LEVELS[lv or 0] and lv or 1
end
local function levelMenu(anchor)
    local st = store()
    local now = currentLevel()
    local items = { { text = "Pick a level", title = true } }
    for lv, L in ipairs(LEVELS) do
        local best = st.best[L.key]
        items[#items + 1] = { text = Addon.Tr(L.name) .. (best and ("   " .. Addon.Tr("best %s"):format(clock(best))) or ""), tip = L.blurb,
            checked = lv == now, onClick = function() askNew(lv) end }
    end
    Kit.Menu(anchor, items, SIDE - 16)
end

-- the slate: 81 cells, the grid lines, the ring round the picked cell and the carving overlay
local function buildSlab(f, play, accent)
    local slab = CreateFrame("Frame", nil, play)
    slab:SetSize(BOARD, BOARD)
    slab:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -TOP)
    f.slab = slab
    local art = slab:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture(MEDIA .. "su-board")
    local shade = slab:CreateTexture(nil, "BACKGROUND", nil, 1)
    shade:SetAllPoints()
    shade:SetColorTexture(.015, .035, .095, .46)
    for i = 0, 8, 2 do
        local band = line(slab, "BORDER", .3, .5, .86, .125)
        band:SetPoint("TOPLEFT", (i % 3) * CELL * 3, -floor(i / 3) * CELL * 3)
        band:SetSize(CELL * 3, CELL * 3)
    end
    local host = CreateFrame("Frame", nil, slab)
    host:SetAllPoints()
    host:SetFrameLevel(slab:GetFrameLevel() + 1)
    f.cellHost = host
    cells = {}
    for i = 1, 81 do
        local cell = CreateFrame("Button", nil, host)
        cell:SetSize(CELL, CELL)
        cell:SetPoint("TOPLEFT", (COL[i] - 1) * CELL, -(ROW[i] - 1) * CELL)
        cell.i = i
        cell.fill = cell:CreateTexture(nil, "BACKGROUND")
        cell.fill:SetAllPoints()
        cell.fill:SetColorTexture(0, 0, 0, 0)
        cell.num = Kit.Text(cell, 26, GIVEN, "CENTER")
        cell.num:SetPoint("CENTER", 0, 0)
        cell.tone, cell.shown, cell.h, cell.wrong, cell.noteMask, cell.noteLit = GIVEN, "", 0, false, 0, 0
        -- a mistake is marked by a bar under the number as well as by its colour
        cell.mark = line(cell, "ARTWORK", BAD[1], BAD[2], BAD[3], 0.95)
        cell.mark:SetSize(18, 2)
        cell.mark:SetPoint("BOTTOM", 0, 6)
        cell.mark:Hide()
        cell.notes = {}
        cell:RegisterForClicks("LeftButtonDown", "RightButtonDown")
        cell:SetScript("OnClick", cellClick)
        cell:SetScript("OnEnter", cellEnter)
        cell:SetScript("OnLeave", cellLeave)
        cells[i] = cell
    end
    -- grid lines, the hover tint and the ring round the picked cell sit above the cells
    local over = CreateFrame("Frame", nil, slab)
    over:SetAllPoints()
    over:SetFrameLevel(slab:GetFrameLevel() + 4)
    for k = 1, 8 do
        local thick = k % 3 == 0
        local v = line(over, "ARTWORK", .69, .83, 1, thick and .68 or .22)
        v:SetWidth(thick and 2 or 1)
        v:SetPoint("TOP", over, "TOPLEFT", k * CELL, 0)
        v:SetPoint("BOTTOM", over, "BOTTOMLEFT", k * CELL, 0)
        local h = line(over, "ARTWORK", .69, .83, 1, thick and .68 or .22)
        h:SetHeight(thick and 2 or 1)
        h:SetPoint("LEFT", over, "TOPLEFT", 0, -k * CELL)
        h:SetPoint("RIGHT", over, "TOPRIGHT", 0, -k * CELL)
    end
    for k = 1, 4 do
        local e = line(over, "OVERLAY", accent[1], accent[2], accent[3], 0.8)
        if k == 1 then e:SetPoint("TOPLEFT", -1, 1) e:SetPoint("TOPRIGHT", 1, 1) e:SetHeight(2)
        elseif k == 2 then e:SetPoint("BOTTOMLEFT", -1, -1) e:SetPoint("BOTTOMRIGHT", 1, -1) e:SetHeight(2)
        elseif k == 3 then e:SetPoint("TOPLEFT", -1, 1) e:SetPoint("BOTTOMLEFT", -1, -1) e:SetWidth(2)
        else e:SetPoint("TOPRIGHT", 1, 1) e:SetPoint("BOTTOMRIGHT", 1, -1) e:SetWidth(2) end
    end
    f.hover = line(over, "BACKGROUND", 1, 1, 1, 0.06)
    f.hover:Hide()
    local ring = CreateFrame("Frame", nil, over)
    ring:Hide()
    for k = 1, 4 do
        local e = line(ring, "OVERLAY", 0.72, 0.90, 1.00, 1)
        if k == 1 then e:SetPoint("TOPLEFT") e:SetPoint("TOPRIGHT") e:SetHeight(2)
        elseif k == 2 then e:SetPoint("BOTTOMLEFT") e:SetPoint("BOTTOMRIGHT") e:SetHeight(2)
        elseif k == 3 then e:SetPoint("TOPLEFT") e:SetPoint("BOTTOMLEFT") e:SetWidth(2)
        else e:SetPoint("TOPRIGHT") e:SetPoint("BOTTOMRIGHT") e:SetWidth(2) end
    end
    local row = line(ring, "OVERLAY", .69, .9, 1, 1)
    row:SetSize(4, 24)
    local col = line(ring, "OVERLAY", .69, .9, 1, 1)
    col:SetSize(24, 4)
    ring.row, ring.col = row, col
    local halo = ring:CreateTexture(nil, "ARTWORK")
    halo:SetTexture(MEDIA .. "su-flash")
    halo:SetBlendMode("ADD")
    halo:SetVertexColor(accent[1], accent[2], accent[3], .29)
    halo:SetPoint("TOPLEFT", -6, 6)
    halo:SetPoint("BOTTOMRIGHT", 6, -6)
    local breathe = halo:CreateAnimationGroup()
    breathe:SetLooping("BOUNCE")
    local fade = breathe:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.55)
    fade:SetToAlpha(0.15)
    fade:SetDuration(0.9)
    if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
    ring:SetScript("OnShow", function() if Games.Motion() then breathe:Play() end end)
    ring:SetScript("OnHide", function() breathe:Stop() end)
    f.ring = ring

    -- "Carving the runes…" while a puzzle is being made
    local carving = CreateFrame("Frame", nil, slab)
    carving:SetAllPoints()
    carving:SetFrameLevel(slab:GetFrameLevel() + 50)
    carving:EnableMouse(true)
    carving:Hide()
    local dim = carving:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints()
    dim:SetColorTexture(0.03, 0.04, 0.06, 0.82)
    local wheel = carving:CreateTexture(nil, "ARTWORK")
    wheel:SetTexture(MEDIA .. "su-rune", nil, nil, "TRILINEAR")
    wheel:SetSize(150, 150)
    wheel:SetPoint("CENTER", 0, 26)
    wheel:SetVertexColor(accent[1], accent[2], accent[3], 0.9)
    local spin = wheel:CreateAnimationGroup()
    spin:SetLooping("REPEAT")
    local turn = spin:CreateAnimation("Rotation")
    turn:SetDegrees(-360)
    turn:SetDuration(9)
    local plate = carving:CreateTexture(nil, "BORDER")
    plate:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.88)
    plate:SetSize(280, 56)
    plate:SetPoint("CENTER", 0, -84)
    local t1 = Kit.Text(carving, "large", C.white, "CENTER")
    t1:SetPoint("CENTER", plate, "CENTER", 0, 9)
    t1:SetText("Carving the runes…")
    local t2 = Kit.Text(carving, "small", SOFT, "CENTER")
    t2:SetPoint("CENTER", plate, "CENTER", 0, -11)
    t2:SetText("Every puzzle has exactly one answer.")
    carving:SetScript("OnShow", function() if Games.Motion() then spin:Play() end end)
    carving:SetScript("OnHide", function() spin:Stop() end)
    f.carve = carving
    return slab
end

-- the side panel: number pad, tools, helpers
local function buildSide(f, play, slab, accent)
    local side = CreateFrame("Frame", nil, play)
    side:SetSize(SIDE, BOARD)
    side:SetPoint("TOPLEFT", slab, "TOPRIGHT", 12, 0)
    Games.Panel(side, "dark")
    f.side = side
    f.pad = {}
    for d = 1, 9 do
        local key = CreateFrame("Button", nil, side)
        key:SetSize(PADKEY, PADKEY)
        key:SetPoint("TOPLEFT", 8 + ((d - 1) % 3) * (PADKEY + PADGAP), -8 - floor((d - 1) / 3) * (PADKEY + PADGAP))
        key.d = d
        key.face = key:CreateTexture(nil, "BACKGROUND")
        key.face:SetAllPoints()
        key.face:SetTexture(MEDIA .. "su-key")
        key.edge = key:CreateTexture(nil, "BORDER")
        key.edge:SetTexture(MEDIA .. "su-flash")
        key.edge:SetBlendMode("ADD")
        key.edge:SetVertexColor(accent[1], accent[2], accent[3], 0.55)
        key.edge:SetPoint("TOPLEFT", -4, 4)
        key.edge:SetPoint("BOTTOMRIGHT", 4, -4)
        key.edge:Hide()
        key.hl = key:CreateTexture(nil, "ARTWORK")
        key.hl:SetAllPoints()
        key.hl:SetColorTexture(1, 1, 1, 0.08)
        key.hl:Hide()
        key.num = Kit.Text(key, 22, C.white, "CENTER")
        key.num:SetPoint("CENTER", 0, 1)
        key.num:SetText(DIG[d])
        key.pin = line(key, "ARTWORK", .42, 1, .77, 1)
        key.pin:SetSize(22, 3)
        key.pin:SetPoint("TOP", 0, -4)
        key.pin:Hide()
        key.underline = line(key, "ARTWORK", LIT[1], LIT[2], LIT[3], 1)
        key.underline:SetSize(17, 3)
        key.underline:SetPoint("BOTTOM", 0, 10)
        key.underline:Hide()
        key.remaining = line(key, "ARTWORK", .55, .8, 1, .95)
        key.remaining:SetPoint("BOTTOMLEFT", 6, 5)
        key.remaining:SetHeight(2)
        key.remaining:Hide()
        key.count = Kit.Text(key, 12, SOFT, "RIGHT")
        key.count:SetPoint("BOTTOMRIGHT", -5, 4)
        key.tick = key:CreateTexture(nil, "OVERLAY")
        key.tick:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\icon-check")
        key.tick:SetSize(12, 12)
        key.tick:SetPoint("BOTTOMRIGHT", -4, 4)
        key.tick:SetVertexColor(0.45, 0.90, 0.55)
        key.tick:Hide()
        key:RegisterForClicks("LeftButtonDown", "RightButtonDown")
        key:SetScript("OnClick", padClick)
        key:SetScript("OnEnter", padEnter)
        key:SetScript("OnLeave", padLeave)
        f.pad[d] = key
    end
    local y = -8 - 3 * PADKEY - 2 * PADGAP - 10
    local wide, half = SIDE - 16, (SIDE - 16 - 6) / 2
    f.notesBtn = Kit.Button(side, "Notes: off", wide, 28, function() if not busy() then setNotesMode(not notesMode) end end)
    f.notesBtn:SetPoint("TOPLEFT", 8, y)
    f.notesBtn.tip, f.notesBtn.tipBody = "Notes", "Pencil in small numbers while you think. Press N."
    y = y - 34
    f.eraseBtn = Kit.Button(side, "Erase", half, 26, function() local g = games[mode] if g then erase(g.sel) end end)
    f.eraseBtn:SetPoint("TOPLEFT", 8, y)
    f.eraseBtn.tip, f.eraseBtn.tipBody = "Erase", "Clear this cell. Press Backspace."
    f.undoBtn = Kit.Button(side, "Undo", half, 26, function() undo() end)
    f.undoBtn:SetPoint("TOPLEFT", 8 + half + 6, y)
    f.undoBtn.tip, f.undoBtn.tipBody = "Undo", "Take back your last move. Press Z."
    y = y - 32
    f.hintBtn = Kit.Button(side, "Hint (3 left)", wide, 26, function() hint() end)
    f.hintBtn:SetPoint("TOPLEFT", 8, y)
    f.hintBtn.tip, f.hintBtn.tipBody = "Hint", "Fills in one cell and tells you why. Press H."
    y = y - 38
    local rule = line(side, "ARTWORK", 1, 1, 1, 0.08)
    Addon.UIKit.PixelLine(rule)
    rule:SetPoint("TOPLEFT", 8, y + 6)
    rule:SetPoint("TOPRIGHT", -8, y + 6)
    f.markCheck = Kit.Check(side, "Show mistakes", showMistakes, function(on)
        store().showMistakes = on and true or false
        paintAll()
    end, "Wrong numbers turn red straight away.")
    f.markCheck:SetPoint("TOPLEFT", 8, y)
    y = y - 24
    f.autoCheck = Kit.Check(side, "Fill in notes for me", autoNotes, function(on)
        store().autoNotes = on and true or false
        local g = games[mode]
        if on and g and g.rec.state == "play" then fillNotes(g) end
        paintAll()
    end, "Pencils in every number that could still fit.")
    f.autoCheck:SetPoint("TOPLEFT", 8, y)

    -- the level is a list button of its own; "New puzzle" deals another at that level straight away
    f.newBtn = Kit.Button(side, "New puzzle", wide, 28, function() askNew(currentLevel()) end, "primary")
    f.newBtn:SetPoint("BOTTOMLEFT", 8, 8)
    f.levelBtn = Kit.Button(side, Addon.Tr("Level: %s"):format(Addon.Tr(LEVELS[1].name)), wide, 26, function(self) levelMenu(self) end, "dropdown")
    f.levelBtn:SetPoint("BOTTOMLEFT", 8, 42)
    f.levelBtn.tip, f.levelBtn.tipBody = "Level", "Click to pick a level."
    f.bestLine = Kit.Text(side, 11, SOFT, "LEFT")
    f.bestLine:SetPoint("BOTTOMLEFT", 10, 75)
    f.bestLine:SetPoint("RIGHT", -8, 0)
    f.nextLine = Kit.Text(side, "small", C.white, "LEFT")
    f.nextLine:SetPoint("BOTTOMLEFT", 10, 10)
    f.dailyNote = Kit.Text(side, 11, SOFT, "LEFT")
    f.dailyNote:SetPoint("BOTTOMLEFT", 10, 32)
    f.dailyNote:SetPoint("RIGHT", -8, 0)
    f.dailyNote:SetWordWrap(true)
    f.dailyNote:SetSpacing(2)
end

local function build()
    prepare()
    snd = Games.Sound("sudoku")
    Games.Themes.sudoku.path = MEDIA .. "su-bg"
    local f = Kit.Window("FojjiCoreSudoku", "Runic Sudoku", W, H)
    f:SetFrameStrata("DIALOG")
    win = f
    snd.frame = f
    local th = Games.Dress(f, "sudoku") or Games.Themes.sudoku
    local accent = th.accent

    local play = CreateFrame("Frame", nil, f)
    play:SetPoint("TOPLEFT", 0, -72)
    play:SetPoint("BOTTOMRIGHT")
    f.play = play
    local boardTab = CreateFrame("Frame", nil, f)
    boardTab:SetPoint("TOPLEFT", 0, -72)
    boardTab:SetPoint("BOTTOMRIGHT")
    boardTab:Hide()
    f.boardTab = boardTab

    f.hud = Games.Hud(play, { { "TIME", "time", "LEFT" }, { "LEVEL", "level", "CENTER" }, { "MISTAKES", "mistakes", "RIGHT" } })
    f.hud:SetPoint("TOPLEFT", f, "TOPLEFT", 14, -75)
    f.hud:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -75)

    -- the level in the counters is a button: click it for the level menu
    local lb = f.hud.blocks.level
    local hit = CreateFrame("Button", nil, f.hud)
    hit:SetSize(170, 44)
    hit:SetPoint("CENTER", f.hud, "CENTER", 0, 0)
    f.levelHit = hit
    f.levelChev = Kit.Glyph(hit, "fc:icon-chevron-down", 12, C.muted)
    f.levelChev:SetPoint("LEFT", lb.value, "RIGHT", 5, -1)
    hit:SetScript("OnEnter", function(self)
        f.levelHot = true
        lb.value:SetTextColor(accent[1], accent[2], accent[3])
        f.levelChev:SetVertexColor(accent[1], accent[2], accent[3])
        Kit.Tip(self, "Level", "Click to pick a level.")
    end)
    hit:SetScript("OnLeave", function()
        f.levelHot = false
        lb.value:SetTextColor(C.white[1], C.white[2], C.white[3])
        f.levelChev:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
        if GameTooltip then GameTooltip:Hide() end
    end)
    hit:SetScript("OnClick", function(self) if not f.paused then levelMenu(self) end end)

    local slab = buildSlab(f, play, accent)
    buildSide(f, play, slab, accent)

    -- one line of help under the board; hints are spelled out here too
    local foot = CreateFrame("Frame", nil, play)
    foot:SetPoint("TOPLEFT", slab, "BOTTOMLEFT", 0, -8)
    foot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 8)
    Games.Panel(foot, "dark")
    f.line = Kit.Text(foot, "small", SOFT, "LEFT")
    f.line:SetPoint("LEFT", 10, 0)
    f.line:SetPoint("RIGHT", -10, 0)
    f.line:SetWordWrap(true)
    if f.line.SetMaxLines then f.line:SetMaxLines(2) end
    f.line:SetSpacing(2)

    f.card = Games.ResultCard(slab)
    Games.Loop(f, carveStep)
    Games.Keys(f, onKey, nil, wantsKey)
    Games.Pausable(f, {
        running = function() return tab ~= "board" and playing() end,
        onPause = function()
            flushClock(true)
            local g = games[mode]
            if g then g.sel, g.pinned = nil, nil end
            win.hover:Hide()
        end,
        onResume = function()
            lastTick = GetTime()
            paintAll()
        end,
        cover = slab, hideBoard = true, theme = "sudoku",
        -- P is the spellbook for most people and this window often sits open while they do other
        -- things, so it is only borrowed (like the number keys) while the cursor is over the window
        key = false,
    })
    Games.HeaderTools(f, { help = HELP, sound = "sudoku", pause = true, endGame = {
        active = canEnd, finish = endPuzzle,
        ask = function() return hasProgress(games.play) and "End this puzzle? It won't be saved." or nil end,
        tip = "Leave this puzzle unsolved.",
    } })

    f.tabs = Kit.Tabs(f, { { "play", "Free play" }, { "daily", "Daily puzzle" }, { "board", "Guild leaderboard" } }, function(k)
        if f.paused and k ~= tab then f:Resume(true) end
        flushClock()
        if Kit.CloseMenu then Kit.CloseMenu() end
        if games[mode] and tab ~= k then games[mode].pinned = nil end
        tab = k
        play:SetShown(k ~= "board")
        boardTab:SetShown(k == "board")
        if k == "board" then
            if not f.boardPanel then
                f.boardPanel = board:Panel(boardTab)
                f.boardPanel:SetAllPoints()
            end
            board:Refresh()
        else
            loadMode(k)
        end
        lastTick = GetTime()
    end)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
    local tabRule = f:CreateTexture(nil, "ARTWORK")
    tabRule:SetPoint("TOPLEFT", 12, -70)
    tabRule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(tabRule)
    Kit.Paint(tabRule, C.borderDim)

    -- a click on the window itself (not on a cell or a button) lets go of the picked cell
    f:HookScript("OnMouseUp", function()
        local g = games[mode]
        if g and g.sel and not busy() then pick(nil) end
    end)
    f:HookScript("OnShow", function()
        lastTick = GetTime()
        if f.ticker then f.ticker:Cancel() end
        f.ticker = C_Timer.NewTicker(1, onTick)
        if tab ~= "board" then loadMode(tab) end -- a new day may have begun while the window was closed
        if job then f.loop:Start() end
        paintAll()
    end)
    f:HookScript("OnHide", function()
        for _, cell in ipairs(cells) do
            if cell.flash then cell.flash.ag:Stop() end
        end
        flushClock()
        lastTick = nil
        if f.ticker then f.ticker:Cancel() f.ticker = nil end
        for _, g in pairs(games) do g.sel, g.pinned = nil, nil end
        f.hover:Hide()
    end)
    Games.Window(f, "sudoku")
    return f
end

-- ================================================================ opening, the games menu, test hooks
-- SU.Open() shows free play, SU.Open("daily") today's puzzle. Asking for the page that is already
-- on screen closes the window instead, so the slash command and the games menu work as a toggle.
function SU.Open(arg)
    local want = type(arg) == "string" and arg:lower():match("^%s*daily") and "daily" or "play"
    if win and win:IsShown() and tab == want then
        win:Hide()
        return
    end
    if not win then build() end
    -- coming back to the page that was showing leaves everything as it was (a paused puzzle stays paused)
    if not win.opened or want ~= tab then win.tabs:Select(want) end
    win.opened = true
    win:Show()
    if want == "daily" then Games.Played("sudoku-daily") end
end
function SU.IsOpen() return win ~= nil and win:IsShown() end

local function drawTile(tile, size)
    if tile.sudokuArt then return end
    tile.sudokuArt = true
    local icon = tile:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(MEDIA .. "su-icon", nil, nil, "TRILINEAR")
    icon:SetSize(34, 34)
    icon:SetPoint("CENTER")
end

Games.Register({
    key = "sudoku", name = "Runic Sudoku", category = "classic", order = 40, players = "1",
    desc = "The classic number puzzle, carved in stone.",
    draw = drawTile, cover = "cover-sudoku", theme = "sudoku", slash = { "sudoku" },
    open = function(arg) SU.Open(arg) end,
    isOpen = function() return SU.IsOpen() and tab ~= "daily" end,
    status = function()
        local st = FojjiCoreDB and FojjiCoreDB.sudoku
        if not st then return nil end
        local live = st.live
        if type(live) == "table" and live.state == "play" and LEVELS[live.level or 0] then
            return { stat = Addon.Tr(LEVELS[live.level].name) .. "  " .. clock(live.t), badge = "live", badgeText = "In progress" }
        end
        local n = 0
        if st.solved then for _, v in pairs(st.solved) do n = n + (tonumber(v) or 0) end end
        if n > 0 then return { stat = "Solved " .. n } end
        return nil
    end,
})
Games.Register({
    key = "sudoku-daily", name = "Daily Sudoku", category = "daily", order = 30, players = "1",
    desc = "One shared puzzle a day. Race your guild's best time.",
    draw = drawTile, cover = "cover-sudoku", theme = "sudoku",
    open = function() SU.Open("daily") end,
    isOpen = function() return SU.IsOpen() and tab == "daily" end,
    status = function()
        local day = Games.Today()
        local d = FojjiCoreDB and FojjiCoreDB.sudoku and FojjiCoreDB.sudoku.daily
        if type(d) == "table" and d.day == day then
            if d.done then return { stat = "Solved in " .. clock(d.t), badge = "done" } end
            if type(d.live) == "table" and (tonumber(d.live.t) or 0) > 0 then return { stat = "In progress  " .. clock(d.live.t), badge = "new" } end
        end
        return { stat = Addon.Tr("%s today"):format(Addon.Tr(LEVELS[dailyLevel(day)].name)), badge = "new" }
    end,
})

-- test hooks
function SU._state() return games[mode], { mode = mode, tab = tab, job = job, notes = notesMode, win = win, games = games } end
function SU._step(dt)
    -- one frame of carving, or the whole job with dt == true
    if not (win and job) then return false end
    repeat win.loop:Tick(dt == true and 0.016 or dt or 0.016) until not job or dt ~= true
    return job == nil
end
function SU._tick() onTick() end
function SU._select(i) pick(i) end
function SU._digit(d, asNote) digit(d, asNote) end
function SU._place(i, d) return place(i, d) end
function SU._note(i, d) return toggleNote(i, d) end
function SU._erase(i) return erase(i) end
function SU._undo() return undo() end
function SU._hint() return hint() end
function SU._notes(on) setNotesMode(on) end
function SU._daily(day) return dailyLevel(day), dailySeed(day) end
function SU._forget() games.play, games.daily, job, notesMode, ended = nil, nil, nil, false, false end
