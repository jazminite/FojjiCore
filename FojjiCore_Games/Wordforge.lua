local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local DATA = Games.WordforgeData
if not DATA then return end

-- Wordforge, part one: the rules. Words, the board and its bonus squares, the bag, scoring a
-- move, finding every move a rack can make, and the three opponents. No frames here: the window is
-- in WordforgeUI.lua. Nothing in this file runs unless a game asks it to.
local WF = {}
Games.Wordforge = WF

local byte, char, floor, min, max = string.byte, string.char, math.floor, math.min, math.max
local GRAPH = DATA.GRAPH
local SIZE, CELLS, CENTRE = 15, 225, 113
local RACK, ALL_TILES_BONUS = 7, 40
WF.SIZE, WF.RACK, WF.BONUS_ALL = SIZE, RACK, ALL_TILES_BONUS

-- letters are numbers 1 to 26 throughout; 0 on a rack is a blank tile
-- how many of each letter are in the bag, and what each is worth
local COUNTS = { 9, 2, 3, 4, 12, 2, 3, 3, 8, 1, 1, 4, 3, 6, 8, 2, 1, 6, 5, 6, 4, 2, 2, 1, 2, 1 }
local VAL = { 1, 3, 3, 2, 1, 4, 3, 3, 1, 8, 5, 1, 3, 1, 1, 3, 10, 1, 1, 1, 2, 5, 4, 8, 4, 10 }
local BLANKS = 2
WF.COUNTS, WF.VAL, WF.BLANKS = COUNTS, VAL, BLANKS

-- Bonus squares: 1 double letter, 2 triple letter, 3 double word, 4 triple word. The layout is our
-- own: each entry is one square given as steps right and down from the centre, and it is copied to
-- every square that matches it by turning or mirroring the board.
local BONUS = {}
do
    local seeds = {
        { 4, 7, 4 },
        { 3, 0, 0 }, { 3, 3, 0 }, { 3, 6, 1 }, { 3, 4, 3 },
        { 2, 2, 1 }, { 2, 5, 5 }, { 2, 7, 7 },
        { 1, 2, 2 }, { 1, 4, 4 }, { 1, 6, 4 }, { 1, 7, 0 }, { 1, 5, 2 },
    }
    for i = 1, CELLS do BONUS[i] = 0 end
    for _, s in ipairs(seeds) do
        local kind, a, b = s[1], s[2], s[3]
        for _, sx in ipairs({ 1, -1 }) do
            for _, sy in ipairs({ 1, -1 }) do
                BONUS[(8 + b * sy - 1) * SIZE + 8 + a * sx] = kind
                BONUS[(8 + a * sy - 1) * SIZE + 8 + b * sx] = kind
            end
        end
    end
end
WF.BONUS = BONUS
WF.BONUS_NAME = { "Double letter", "Triple letter", "Double word", "Triple word" }

-- ---------------------------------------------------------------- words
-- One step in the word graph: its letter, whether a word may end on it, whether it is the last
-- choice in its list, and where the list of next letters starts (0 for none).
local function edge(e)
    local a, b, c, d = byte(GRAPH, e * 4 - 3, e * 4)
    local v = (b < 92 and b - 40 or b - 41) * 7396 + (c < 92 and c - 40 or c - 41) * 86 + (d < 92 and d - 40 or d - 41)
    local last = v % 2
    if a < 97 then return a - 64, true, last == 1, (v - last) / 2 end
    return a - 96, false, last == 1, (v - last) / 2
end
-- the step for letter l in the list starting at node, or nil
local function step(node, l)
    if node == 0 then return nil end
    local e = node
    while true do
        local x, eow, last, child = edge(e)
        if x == l then return eow, child end
        if last or x > l then return nil end
        e = e + 1
    end
end
function WF.IsWord(word)
    if type(word) ~= "string" then return false end
    local n = #word
    if n < 2 or n > SIZE then return false end
    local node = 1
    for i = 1, n do
        local l = byte(word, i)
        if l >= 97 then l = l - 96 else l = l - 64 end
        if l < 1 or l > 26 then return false end
        local eow, child = step(node, l)
        if eow == nil then return false end
        if i == n then return eow end
        node = child
    end
    return false
end
local isWord = WF.IsWord
WF._edge = edge

-- ---------------------------------------------------------------- a game
-- g = { level = 1 | 2 | 3, daily = day or nil, seed,
--       l = { [1..225] = letter or 0 }, bl = { [cell] = true for a blank tile },
--       bag = { letters, drawn from the end }, rack = { me = {...}, foe = {...} },
--       score = { me, foe }, turn = "me" | "foe", idle = turns in a row without a word,
--       n = turns taken, over = nil | "me" | "foe" | "draw" | "done", last = { cells of the last word },
--       log = { lines, newest last }, hints, best = { word, score } }
local DAILY_TURNS = 8
WF.DAILY_TURNS = DAILY_TURNS
local function newBag(seed)
    local bag = {}
    for l = 1, 26 do for _ = 1, COUNTS[l] do bag[#bag + 1] = l end end
    for _ = 1, BLANKS do bag[#bag + 1] = 0 end
    local r = Games.Rng(seed)
    for _ = 1, 3 do r() end
    for i = #bag, 2, -1 do
        local j = r(1, i)
        bag[i], bag[j] = bag[j], bag[i]
    end
    return bag
end
local function draw(g, who)
    local rack = g.rack[who]
    while #rack < RACK and #g.bag > 0 do
        rack[#rack + 1] = g.bag[#g.bag]
        g.bag[#g.bag] = nil
    end
end
local function hasOpening(rack)
    local counts = {}
    for _, tile in ipairs(rack) do counts[tile] = (counts[tile] or 0) + 1 end
    local function search(e)
        if e == 0 then return false end
        while true do
            local letter, ends, last, child = edge(e)
            local tile = (counts[letter] or 0) > 0 and letter or 0
            if (counts[tile] or 0) > 0 then
                if ends then return true end
                counts[tile] = counts[tile] - 1
                if search(child) then return true end
                counts[tile] = counts[tile] + 1
            end
            if last then return false end
            e = e + 1
        end
    end
    return search(1)
end
local function dailyOpening(rack, bag)
    if hasOpening(rack) then return end
    for i = #bag, 1, -1 do
        rack[RACK], bag[i] = bag[i], rack[RACK]
        if hasOpening(rack) then return end
        rack[RACK], bag[i] = bag[i], rack[RACK]
    end
end

function WF.DailySeed(day) return day * 8191 + 977 end
function WF.New(level, seed, day)
    local g = { level = level, daily = day, seed = seed, l = {}, bl = {}, rack = { me = {}, foe = {} },
        score = { me = 0, foe = 0 }, turn = "me", idle = 0, n = 0, log = {}, hints = 3, last = {} }
    for i = 1, CELLS do g.l[i] = 0 end
    g.bag = newBag(seed)
    draw(g, "me")
    if day then
        dailyOpening(g.rack.me, g.bag)
    else
        draw(g, "foe")
        -- who starts is part of the deal
        g.turn = Games.Rng(seed + 7)(1, 2) == 1 and "me" or "foe"
    end
    return g
end
local function rackValue(rack)
    local v = 0
    for _, l in ipairs(rack) do if l > 0 then v = v + VAL[l] end end
    return v
end
WF.RackValue = rackValue
local function note(g, text)
    g.log[#g.log + 1] = text
    if #g.log > 8 then table.remove(g.log, 1) end
end
local function finish(g, out)
    local me, foe = g.rack.me, g.rack.foe
    if g.daily then
        g.over = "done"
        return
    end
    if out then
        -- the one who went out takes the value of what the other still holds
        local other = out == "me" and "foe" or "me"
        local v = rackValue(g.rack[other])
        g.score[out] = g.score[out] + v
        g.score[other] = g.score[other] - v
        g.endNote = { who = out, value = v }
    else
        g.score.me = g.score.me - rackValue(me)
        g.score.foe = g.score.foe - rackValue(foe)
        g.endNote = { value = 0 }
    end
    g.over = g.score.me > g.score.foe and "me" or g.score.foe > g.score.me and "foe" or "draw"
end
local function nextTurn(g, who, scored)
    g.n = g.n + 1
    if scored then g.idle = 0 else g.idle = g.idle + 1 end
    if g.daily then
        if g.n >= DAILY_TURNS or (#g.rack.me == 0 and #g.bag == 0) then finish(g) end
        return
    end
    if scored and #g.rack[who] == 0 and #g.bag == 0 then
        finish(g, who)
    elseif g.idle >= 6 then
        finish(g)
    else
        g.turn = who == "me" and "foe" or "me"
    end
end

-- ---------------------------------------------------------------- scoring a move laid by hand
-- tiles = { { idx = cell, l = letter, b = true for a blank }, ... }, none of them on the board yet.
-- Returns { ok, score, words = { { text, score }, ... }, bad = "WORD" (the first that isn't one),
--           err = "line" | "gap" | "star" | "touch" | "short" | "word", bonus = { [kind] = true }, cells = { main word's cells } }
local over = {}
function WF.Evaluate(g, tiles)
    local res = { ok = false, score = 0, words = {}, bonus = {} }
    local n = #tiles
    if n == 0 then res.err = "none" return res end
    for k in pairs(over) do over[k] = nil end
    local row0, col0 = floor((tiles[1].idx - 1) / SIZE), (tiles[1].idx - 1) % SIZE
    local sameRow, sameCol = true, true
    for _, t in ipairs(tiles) do
        if g.l[t.idx] ~= 0 or over[t.idx] then res.err = "line" return res end
        over[t.idx] = t
        if floor((t.idx - 1) / SIZE) ~= row0 then sameRow = false end
        if (t.idx - 1) % SIZE ~= col0 then sameCol = false end
    end
    if not (sameRow or sameCol) then res.err = "line" return res end
    local function at(i) local t = over[i] if t then return t.l, t end return g.l[i], nil end
    -- the run of letters through cell i in direction d (1 across, 15 down): first and last cell
    local function run(i, d)
        local a, b = i, i
        if d == 1 then
            while (a - 1) % SIZE > 0 and at(a - 1) ~= 0 do a = a - 1 end
            while (b - 1) % SIZE < SIZE - 1 and at(b + 1) ~= 0 do b = b + 1 end
        else
            while a - SIZE >= 1 and at(a - SIZE) ~= 0 do a = a - SIZE end
            while b + SIZE <= CELLS and at(b + SIZE) ~= 0 do b = b + SIZE end
        end
        return a, b
    end
    local d
    if n > 1 then d = sameRow and 1 or SIZE
    else
        local a, b = run(tiles[1].idx, 1)
        d = a ~= b and 1 or SIZE
    end
    local first, lastCell = run(tiles[1].idx, d)
    local inRun = 0
    for i = first, lastCell, d do if over[i] then inRun = inRun + 1 end end
    if inRun ~= n then
        local low, high = first, lastCell
        for _, t in ipairs(tiles) do low, high = min(low, t.idx), max(high, t.idx) end
        res.err, res.gaps = "gap", {}
        for i = low, high, d do
            if at(i) == 0 then res.gaps[#res.gaps + 1] = i end
        end
        return res
    end
    -- one word: its text, score, and whether it used a tile already on the board
    local function word(a, b, dd)
        local text, sum, mult, old = {}, 0, 1, false
        for i = a, b, dd do
            local l, t = at(i)
            text[#text + 1] = char(64 + l)
            if t then
                local bn = BONUS[i]
                local v = t.b and 0 or VAL[l]
                sum = sum + v * (bn == 1 and 2 or bn == 2 and 3 or 1)
                mult = mult * (bn == 3 and 2 or bn == 4 and 3 or 1)
                if bn > 0 then res.bonus[bn] = true end
            else
                old = true
                if not g.bl[i] then sum = sum + VAL[l] end
            end
        end
        return table.concat(text), sum * mult, old
    end
    local empty = true
    for i = 1, CELLS do if g.l[i] ~= 0 then empty = false break end end
    local touches = false
    local text, sc, old = word(first, lastCell, d)
    res.cells = {}
    for i = first, lastCell, d do res.cells[#res.cells + 1] = i end
    if #text < 2 then res.err = empty and "short" or "touch" return res end
    if old then touches = true end
    res.words[1] = { text, sc, start = first, step = d }
    res.score = sc
    local pd = d == 1 and SIZE or 1
    for _, t in ipairs(tiles) do
        local a, b = run(t.idx, pd)
        if a ~= b then
            local w, s = word(a, b, pd)
            res.words[#res.words + 1] = { w, s, start = a, step = pd }
            res.score = res.score + s
            touches = true
        end
    end
    if empty then
        if not over[CENTRE] then res.err = "star" return res end
    elseif not touches then
        res.err = "touch"
        return res
    end
    for _, w in ipairs(res.words) do
        if not isWord(w[1]) then
            res.err, res.bad, res.fault = "word", w[1], {}
            for i = 0, #w[1] - 1 do res.fault[w.start + i * w.step] = true end
            return res
        end
    end
    if n == RACK then res.score = res.score + ALL_TILES_BONUS res.all = true end
    res.ok = true
    return res
end

-- ---------------------------------------------------------------- taking a turn
-- Lays tiles for `who`: tiles as for Evaluate, each with slot = its place on the rack. Returns the
-- evaluation; nothing changes unless it is ok.
function WF.Play(g, who, tiles)
    if g.over or g.turn ~= who then return { ok = false, err = "turn" } end
    local res = WF.Evaluate(g, tiles)
    if not res.ok then return res end
    local rack = g.rack[who]
    local used = {}
    for _, t in ipairs(tiles) do
        local want = t.b and 0 or t.l
        local slot = t.slot
        if not (slot and rack[slot] == want and not used[slot]) then
            slot = nil
            for i = 1, #rack do if rack[i] == want and not used[i] then slot = i break end end
        end
        if not slot then return { ok = false, err = "rack" } end
        used[slot] = true
    end
    for i = #rack, 1, -1 do if used[i] then table.remove(rack, i) end end
    g.last = {}
    for _, t in ipairs(tiles) do
        g.l[t.idx] = t.l
        if t.b then g.bl[t.idx] = true end
        g.last[#g.last + 1] = t.idx
    end
    g.score[who] = g.score[who] + res.score
    if who == "me" and (not g.best or res.score > g.best[2]) then g.best = { res.words[1][1], res.score } end
    note(g, (who == "me" and "You" or "They") .. "|" .. res.words[1][1] .. "|" .. res.score)
    draw(g, who)
    nextTurn(g, who, true)
    return res
end
-- Puts the tiles at these rack places back in the bag and draws as many new ones.
function WF.Swap(g, who, slots)
    if g.over or g.turn ~= who or g.daily or #slots == 0 or #g.bag < RACK then return false end
    local rack = g.rack[who]
    local back, seen = {}, {}
    for _, s in ipairs(slots) do
        if not rack[s] or seen[s] then return false end
        seen[s] = true
    end
    for i = #rack, 1, -1 do if seen[i] then back[#back + 1] = table.remove(rack, i) end end
    draw(g, who)
    -- the old tiles go back in at places of their own
    local r = Games.Rng(g.seed + g.n * 31 + 5)
    for _, l in ipairs(back) do table.insert(g.bag, r(1, #g.bag + 1), l) end
    note(g, (who == "me" and "You" or "They") .. "|swap|" .. #back)
    g.last = {}
    nextTurn(g, who, false)
    return true
end
function WF.Pass(g, who)
    if g.over or g.turn ~= who then return false end
    note(g, (who == "me" and "You" or "They") .. "|pass|0")
    g.last = {}
    nextTurn(g, who, false)
    return true
end

-- ---------------------------------------------------------------- finding moves
-- The classic way: work along each row and column; a move must use an "anchor" (an empty square
-- next to a tile); each empty square knows which letters would also make a word the other way.
-- All working tables live here and are reused, so a search builds nothing until it keeps a move.
local Lrow, LV, crossAny, crossSum, crossOK, anchor = {}, {}, {}, {}, {}, {}
local wl, wb, pre, preB, cnt = {}, {}, {}, {}, {}
local ctx -- the search under way: { g, consider, yield, ops }
local curDir, curLine

local function cellOf(pos) if curDir == 1 then return (curLine - 1) * SIZE + pos end return (pos - 1) * SIZE + curLine end

local function record(start, stop, placed)
    local main, mult, cross = 0, 1, 0
    for p = start, stop do
        if Lrow[p] ~= 0 then
            main = main + LV[p]
        else
            local l = wl[p]
            local bn = BONUS[cellOf(p)]
            local v = (wb[p] and 0 or VAL[l]) * (bn == 1 and 2 or bn == 2 and 3 or 1)
            local wm = bn == 3 and 2 or bn == 4 and 3 or 1
            main = main + v
            mult = mult * wm
            if crossAny[p] then cross = cross + (crossSum[p] + v) * wm end
        end
    end
    ctx.consider(main * mult + cross + (placed == RACK and ALL_TILES_BONUS or 0), start, stop, placed)
end

local extendRight
function extendRight(node, pos, start, placed)
    if pos > SIZE then return end
    ctx.ops = ctx.ops + 1
    if ctx.yield and ctx.ops >= ctx.yield then
        ctx.ops = 0
        coroutine.yield()
    end
    local c = Lrow[pos]
    if c == 0 then
        if node == 0 then return end
        local e = node
        local free = pos == SIZE or Lrow[pos + 1] == 0
        while true do
            local l, eow, last, child = edge(e)
            if not crossAny[pos] or crossOK[(pos - 1) * 26 + l] then
                if cnt[l] > 0 then
                    cnt[l] = cnt[l] - 1
                    wl[pos], wb[pos] = l, false
                    if eow and free then record(start, pos, placed + 1) end
                    if child ~= 0 and pos < SIZE then extendRight(child, pos + 1, start, placed + 1) end
                    cnt[l] = cnt[l] + 1
                end
                if cnt[27] > 0 then
                    cnt[27] = cnt[27] - 1
                    wl[pos], wb[pos] = l, true
                    if eow and free then record(start, pos, placed + 1) end
                    if child ~= 0 and pos < SIZE then extendRight(child, pos + 1, start, placed + 1) end
                    cnt[27] = cnt[27] + 1
                end
            end
            if last then break end
            e = e + 1
        end
    else
        local eow, child = step(node, c)
        if eow == nil then return end
        wl[pos], wb[pos] = c, false
        if eow and placed > 0 and (pos == SIZE or Lrow[pos + 1] == 0) then record(start, pos, placed) end
        if child ~= 0 and pos < SIZE then extendRight(child, pos + 1, start, placed) end
    end
end
local leftPart
function leftPart(node, m, limit, a)
    for i = 1, m do wl[a - m + i - 1], wb[a - m + i - 1] = pre[i], preB[i] end
    extendRight(node, a, a - m, m)
    if limit <= 0 or node == 0 then return end
    local e = node
    while true do
        local l, _, last, child = edge(e)
        if child ~= 0 then
            if cnt[l] > 0 then
                cnt[l] = cnt[l] - 1
                pre[m + 1], preB[m + 1] = l, false
                leftPart(child, m + 1, limit - 1, a)
                cnt[l] = cnt[l] + 1
            end
            if cnt[27] > 0 then
                cnt[27] = cnt[27] - 1
                pre[m + 1], preB[m + 1] = l, true
                leftPart(child, m + 1, limit - 1, a)
                cnt[27] = cnt[27] + 1
            end
        end
        if last then break end
        e = e + 1
    end
end

-- sets up one row (dir 1) or column (dir 2); returns false when no move can touch it
local function prepare(g, dir, line, empty)
    curDir, curLine = dir, line
    local pstep = dir == 1 and SIZE or 1 -- one step the other way
    local any = false
    for pos = 1, SIZE do
        local idx = cellOf(pos)
        local l = g.l[idx]
        Lrow[pos] = l
        LV[pos] = (l ~= 0 and not g.bl[idx]) and VAL[l] or 0
        crossAny[pos], crossSum[pos], anchor[pos] = false, 0, false
    end
    for pos = 1, SIZE do
        if Lrow[pos] == 0 then
            local idx = cellOf(pos)
            -- letters straight before and after this square, the other way
            local a, b = idx, idx
            for _ = 1, line - 1 do if g.l[a - pstep] ~= 0 then a = a - pstep else break end end
            for _ = 1, SIZE - line do if g.l[b + pstep] ~= 0 then b = b + pstep else break end end
            if a ~= b then
                crossAny[pos] = true
                local sum, node, okSoFar = 0, 1, true
                for i = a, idx - pstep, pstep do
                    if not g.bl[i] then sum = sum + VAL[g.l[i]] end
                    if okSoFar then
                        local _, child = step(node, g.l[i])
                        if child == nil then okSoFar = false else node = child end
                    end
                end
                for i = idx + pstep, b, pstep do if not g.bl[i] then sum = sum + VAL[g.l[i]] end end
                crossSum[pos] = sum
                local base = (pos - 1) * 26
                for l = 1, 26 do crossOK[base + l] = false end
                if okSoFar and node ~= 0 then
                    local e = node
                    while true do
                        local l, eow, last, child = edge(e)
                        local good = eow
                        if b ~= idx then
                            good = false
                            local nd = child
                            for i = idx + pstep, b, pstep do
                                local ew, ch = step(nd, g.l[i])
                                if ew == nil then break end
                                if i == b then good = ew end
                                nd = ch
                            end
                        end
                        crossOK[base + l] = good
                        if last then break end
                        e = e + 1
                    end
                end
            end
            if empty then
                anchor[pos] = dir == 1 and idx == CENTRE
            else
                anchor[pos] = crossAny[pos] or (pos > 1 and Lrow[pos - 1] ~= 0) or (pos < SIZE and Lrow[pos + 1] ~= 0)
            end
            if anchor[pos] then any = true end
        end
    end
    return any
end

-- Every move `rack` can make on g's board. consider(score, start, stop, placed) is called for each,
-- with WF._cur() describing it. yield = steps between coroutine.yield() calls, or nil to run straight through.
function WF.Generate(g, rack, consider, yield)
    ctx = { g = g, consider = consider, yield = yield, ops = 0 }
    for l = 1, 27 do cnt[l] = 0 end
    for _, l in ipairs(rack) do if l == 0 then cnt[27] = cnt[27] + 1 else cnt[l] = cnt[l] + 1 end end
    local size = #rack
    local empty = true
    for i = 1, CELLS do if g.l[i] ~= 0 then empty = false break end end
    for dir = 1, 2 do
        for line = 1, SIZE do
            if prepare(g, dir, line, empty) then
                for a = 1, SIZE do
                    if anchor[a] then
                        if a > 1 and Lrow[a - 1] ~= 0 then
                            local s = a - 1
                            while s > 1 and Lrow[s - 1] ~= 0 do s = s - 1 end
                            local node, good = 1, true
                            for p = s, a - 1 do
                                local _, child = step(node, Lrow[p])
                                if child == nil then good = false break end
                                node = child
                                wl[p], wb[p] = Lrow[p], false
                            end
                            if good then extendRight(node, a, s, 0) end
                        else
                            local k, p = 0, a - 1
                            while p >= 1 and Lrow[p] == 0 and not anchor[p] and k < size - 1 do k, p = k + 1, p - 1 end
                            leftPart(1, 0, k, a)
                        end
                    end
                end
            end
        end
    end
end
-- the move being offered to consider(): direction, line, and the letter and blank flag at a position
function WF._cur() return curDir, curLine, wl, wb, Lrow, cnt end
-- The move as tiles for Play / Evaluate, plus its word.
local function tilesOf(dir, line, start, stop, L, B, onBoard)
    local tiles, text = {}, {}
    for p = start, stop do
        local idx = dir == 1 and (line - 1) * SIZE + p or (p - 1) * SIZE + line
        text[#text + 1] = char(64 + L[p])
        if onBoard[idx] == 0 then tiles[#tiles + 1] = { idx = idx, l = L[p], b = B[p] and true or nil } end
    end
    return tiles, table.concat(text)
end
WF._tilesOf = tilesOf

-- ---------------------------------------------------------------- the opponents
WF.FOES = {
    { name = "Apprentice Fizzlequill", short = "Fizzlequill", blurb = "Short, everyday words." },
    { name = "Loremaster Brannoc", short = "Brannoc", blurb = "A solid vocabulary. Takes a good score when he sees one." },
    { name = "Archmage Velistra", short = "Velistra", blurb = "Knows every word and guards her best tiles." },
}
local KEEP = 16
-- what the tiles left on the rack are worth to a careful player (cnt is what would be left)
local function leave(bagLeft)
    if bagLeft == 0 then return 0 end
    local v, vowels, cons = 0, 0, 0
    v = v + cnt[27] * 14 + min(cnt[19], 2) * 5
    for l = 1, 26 do
        local c = cnt[l]
        if c > 0 then
            if l == 1 or l == 5 or l == 9 or l == 15 or l == 21 then vowels = vowels + c else cons = cons + c end
            if c > 1 then v = v - (c - 1) * 3 end
        end
    end
    v = v - cnt[17] * 7 - cnt[22] * 2 - cnt[10] * 2
    if vowels + cons >= 3 then v = v - math.abs(vowels * 1.4 - cons) * 1.5 end
    return v
end
-- A thinker works out what `who` should do, a little at a time: call it until it returns a
-- decision { kind = "play", tiles, word, score } | { kind = "swap", slots } | { kind = "pass" }.
-- level 1 to 3 are the opponents; "best" is the highest score there is (the hint, and the tests).
function WF.Thinker(g, who, level, yield)
    local rack = g.rack[who]
    local kept, nKept, worst, worstAt = {}, 0, nil, nil
    local easyKnown = {}
    local bagLeft = #g.bag
    local function consider(score, start, stop, placed)
        local dir, line, L, B = WF._cur()
        local len = stop - start + 1
        local eq
        if level == 1 then
            if len > 5 or placed > 4 then return end
            eq = math.random() * 5 - math.abs(score - 9) -- happy with about nine points
        elseif level == 2 then
            if len > 7 or placed > 5 then return end
            eq = math.random() * 9 - math.abs(score - 21) -- looks for twenty or so
        elseif level == 3 then
            eq = score + leave(bagLeft)
            if bagLeft == 0 then eq = score + placed * 2 end
        else
            eq = score
        end
        if nKept == KEEP and eq <= worst then return end
        if level == 1 then
            local t = {}
            for p = start, stop do t[#t + 1] = char(96 + L[p]) end
            local w = table.concat(t)
            local known = easyKnown[w]
            if known == nil then
                known = DATA.EASY:find(" " .. w .. " ", 1, true) ~= nil
                easyKnown[w] = known
            end
            if not known then return end
        end
        local m
        if nKept < KEEP then
            nKept = nKept + 1
            m = { L = {}, B = {} }
            kept[nKept] = m
        else
            m = kept[worstAt]
        end
        m.eq, m.score, m.dir, m.line, m.start, m.stop, m.placed = eq, score, dir, line, start, stop, placed
        for p = start, stop do m.L[p], m.B[p] = L[p], B[p] end
        if nKept == KEEP then
            worst, worstAt = kept[1].eq, 1
            for i = 2, KEEP do if kept[i].eq < worst then worst, worstAt = kept[i].eq, i end end
        end
    end
    local co = coroutine.create(function() WF.Generate(g, rack, consider, yield) end)
    return function()
        if coroutine.status(co) ~= "dead" then
            local good, err = coroutine.resume(co)
            if not good then error(err, 0) end
            if coroutine.status(co) ~= "dead" then return nil end
        end
        if nKept == 0 then
            if not g.daily and #g.bag >= RACK and who ~= "me" then
                local slots = {}
                for i, l in ipairs(rack) do
                    local keepIt = level == 3 and (l == 0 or l == 19 or l == 5 or l == 1 or l == 18 or l == 20)
                    if not keepIt and (level == 3 or math.random() < 0.6) then slots[#slots + 1] = i end
                end
                if #slots == 0 then slots[1] = math.random(#rack) end
                return { kind = "swap", slots = slots }
            end
            return { kind = "pass" }
        end
        table.sort(kept, function(a, b) return a.eq > b.eq end)
        local pick = kept[1]
        -- even the best player doesn't always see the best move
        if level == 3 and nKept > 4 and math.random() < 0.35 then pick = kept[math.random(2, 5)] end
        local tiles, word = tilesOf(pick.dir, pick.line, pick.start, pick.stop, pick.L, pick.B, g.l)
        return { kind = "play", tiles = tiles, word = word, score = pick.score, count = nKept }
    end
end

-- ---------------------------------------------------------------- saving
-- A game as a few strings: the board row by row ("." empty, a letter, a capital for a blank tile),
-- the racks and the bag ("?" for a blank tile).
local function packRack(rack)
    local t = {}
    for i, l in ipairs(rack) do t[i] = l == 0 and "?" or char(96 + l) end
    return table.concat(t)
end
local function unpackRack(text, limit)
    if type(text) ~= "string" or #text > limit or text:find("[^a-z?]") then return nil end
    local rack = {}
    for i = 1, #text do
        local b = byte(text, i)
        rack[i] = b == 63 and 0 or b - 96
    end
    return rack
end
function WF.Encode(g)
    local b = {}
    for i = 1, CELLS do
        local l = g.l[i]
        b[i] = l == 0 and "." or char((g.bl[i] and 64 or 96) + l)
    end
    local log = {}
    for i, line in ipairs(g.log) do log[i] = line end
    return { v = 1, level = g.level, day = g.daily, seed = g.seed, b = table.concat(b), me = packRack(g.rack.me), foe = packRack(g.rack.foe),
        bag = packRack(g.bag), s1 = g.score.me, s2 = g.score.foe, turn = g.turn, idle = g.idle, n = g.n, hints = g.hints,
        last = table.concat(g.last, ","), log = log, bw = g.best and g.best[1] or nil, bs = g.best and g.best[2] or nil }
end
function WF.Decode(rec)
    if type(rec) ~= "table" or rec.v ~= 1 or type(rec.b) ~= "string" or #rec.b ~= CELLS or rec.b:find("[^%.%a]") then return nil end
    local level = tonumber(rec.level)
    if not (level and WF.FOES[level]) then return nil end
    local me, foe, bag = unpackRack(rec.me, RACK), unpackRack(rec.foe, RACK), unpackRack(rec.bag, 200)
    if not (me and foe and bag) then return nil end
    local g = { level = level, daily = tonumber(rec.day), seed = tonumber(rec.seed) or 1, l = {}, bl = {}, bag = bag, rack = { me = me, foe = foe },
        score = { me = floor(tonumber(rec.s1) or 0), foe = floor(tonumber(rec.s2) or 0) }, turn = rec.turn == "foe" and "foe" or "me",
        idle = floor(tonumber(rec.idle) or 0), n = floor(tonumber(rec.n) or 0), hints = floor(tonumber(rec.hints) or 0), log = {}, last = {} }
    local total = #me + #foe + #bag
    local seen = {}
    for l = 0, 26 do seen[l] = 0 end
    for i = 1, CELLS do
        local c = byte(rec.b, i)
        if c == 46 then g.l[i] = 0
        elseif c >= 97 then g.l[i] = c - 96 seen[c - 96] = seen[c - 96] + 1 total = total + 1
        else g.l[i] = c - 64 g.bl[i] = true seen[0] = seen[0] + 1 total = total + 1 end
    end
    for _, r in ipairs({ me, foe, bag }) do for _, l in ipairs(r) do seen[l] = seen[l] + 1 end end
    -- every tile accounted for, no more and no fewer
    if seen[0] ~= BLANKS then return nil end
    for l = 1, 26 do if seen[l] ~= COUNTS[l] then return nil end end
    if g.daily and (#foe > 0 or g.turn ~= "me") then return nil end
    if type(rec.log) == "table" then for i = 1, min(#rec.log, 8) do if type(rec.log[i]) == "string" then g.log[#g.log + 1] = rec.log[i] end end end
    if type(rec.last) == "string" then
        for n in rec.last:gmatch("%d+") do
            local i = tonumber(n)
            if i >= 1 and i <= CELLS and g.l[i] ~= 0 then g.last[#g.last + 1] = i end
        end
    end
    if type(rec.bw) == "string" and tonumber(rec.bs) then g.best = { rec.bw, tonumber(rec.bs) } end
    return g
end
