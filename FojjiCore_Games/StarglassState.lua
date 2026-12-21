local Games = FojjiCoreNS and FojjiCoreNS.Games
local S = Games and Games.Starglass
if not (S and S.Board) then return end

local LIMIT, UNDO = 1000000, 32
local db, current, selected
local transient = {}

local function valid(n, lo, hi)
    return type(n) == "number" and n >= lo and n <= hi and n == math.floor(n)
end

local function count(n)
    return valid(n, 0, LIMIT) and n or 0
end

local function streak(data, day)
    if data.last == day or data.last == day - 1 then return count(data.streak) end
    return 0
end

-- The hub can ask about this game without opening it or building a puzzle.
function S.Status()
    local data = FojjiCoreDB and FojjiCoreDB.starglass
    if type(data) ~= "table" then return { badge = "new" } end
    local day = Games.Today()
    local n = streak(data, day)
    local run = data.daily
    if type(run) == "table" and run.day == day and type(run.scores) == "table" then
        local i = #run.scores
        local t = run.scores[i]
        if valid(i, 1, 3) and type(t) == "table" and (i > 1 or count(t.moves) > 0 or count(t.hints) > 0) then
            if data.last == day and i == 3 and t.solved then
                return { badge = "done", stat = "Streak " .. n }
            end
            return { badge = "live", stat = t.solved and i .. "/3 solved" or "Stage " .. i .. " of 3" }
        end
    end
    return { badge = "new", stat = n > 0 and ("Streak " .. n) or nil }
end

local function tally(s)
    local t = s.totals
    t.moves, t.par, t.hints, s.perfect = 0, 0, 0, 0
    for i, score in ipairs(s.scores) do
        t.moves = t.moves + score.moves
        t.par = t.par + score.par
        t.hints = t.hints + score.hints
        if score.solved and score.moves == score.par and score.hints == 0 then
            s.perfect = s.perfect + 1
        end
    end
    s.completed = s.stage - (s.trace.solved and 0 or 1)
    if not s.practice and s.completed == 3 and db.last ~= s.day then
        db.streak = streak(db, s.day) + 1
        db.best = math.max(count(db.best), db.streak)
        db.last = s.day
    end
    s.streak = streak(db, s.day)
    s.best = math.max(s.streak, count(db.best))
end

local function fresh(board)
    return { mask = board.initial, moves = 0, hints = 0, par = board.par, history = {}, solved = false }
end

local function distance(a, b)
    local changes = 0
    while a ~= b do
        if a % 2 ~= b % 2 then changes = changes + 1 end
        a, b = math.floor(a / 2), math.floor(b / 2)
    end
    return changes
end

local function validHistory(t, maxMask)
    if type(t.history) ~= "table" or #t.history > math.min(UNDO, t.moves) then return false end
    local nextMask = t.mask
    for i = #t.history, 1, -1 do
        local prior = t.history[i]
        if not valid(prior, 0, maxMask) or distance(prior, nextMask) ~= 1 then return false end
        nextMask = prior
    end
    return true
end

local function restorable(t, board)
    local maxMask = 2 ^ board.nMirrors - 1
    if type(t) ~= "table" or t.par ~= board.par or not valid(t.moves, 0, LIMIT)
        or not valid(t.hints, 0, t.moves + 1) or not valid(t.mask, 0, maxMask) then return false end
    if t.moves < distance(t.mask, board.initial) then return false end
    if t.hint and (t.hints == 0 or t.hint ~= S.Hint(board, t.mask)) then t.hint = nil end
    if not validHistory(t, maxMask) then t.history = {} end
    return true
end

-- Only the masks, short undo stacks and scores are saved. Reconstruct the light path on demand.
local function load(day, practice, advance)
    local key = practice and "practice" or "daily"
    local run = db[key]
    if type(run) ~= "table" or type(run.scores) ~= "table" or #run.scores > 3
        or (practice and not valid(run.number, 1, LIMIT)) or (not practice and run.day ~= day) then
        run = { day = day, scores = {}, number = practice and 1 or nil }
        db[key] = run
    end
    local scores = run.scores
    local stage = math.max(1, #scores + (advance and 1 or 0))
    local board, score, trace
    for i = 1, stage do
        board = S.Board(day, i, practice and run.number or nil)
        score = scores[i]
        if restorable(score, board) then trace = S.Trace(board, score.mask) else trace = nil end
        if not trace or (i < stage and not trace.solved) or (trace.solved and score.moves < board.par) then
            for j = #scores, i, -1 do scores[j] = nil end
            stage = i
            score = fresh(board)
            scores[i] = score
            trace = S.Trace(board, score.mask)
            break
        end
        score.solved = trace.solved
    end
    selected = score
    db.practising = practice or nil
    current = {
        day = day, stage = stage, number = practice and run.number or Games.Number(day),
        practice = practice, board = board, mask = score.mask, trace = trace, history = score.history,
        moves = score.moves, hints = score.hints, hint = score.hint, scores = scores, totals = {},
    }
    tally(current)
    return current
end

function S.Current()
    local root = FojjiCoreDB or transient
    local day = Games.Today()
    if db ~= root.starglass or not db then
        if type(root.starglass) ~= "table" then root.starglass = {} end
        db = root.starglass
        return load(day, db.practising == true)
    end
    if current.day ~= day then
        load(day, current.practice)
        Games.Notify("starglass")
    end
    return current
end

local function active()
    local was = current
    local s = S.Current()
    if (not was or was == s) and not s.trace.solved then return s end
end

local function apply(s, mask, cost)
    local started = s.moves == 0 and s.hints == 0
    s.mask, s.hint = mask, nil
    s.moves = math.min(LIMIT, s.moves + cost)
    s.trace = S.Trace(s.board, mask)
    selected.mask, selected.moves = mask, s.moves
    selected.solved, selected.hint = s.trace.solved, nil
    if selected.solved then
        s.history = {}
        selected.history = s.history
    end
    tally(s)
    if not s.practice and (started or s.trace.solved) then Games.Notify("starglass") end
    return true
end

function S.Turn(cell)
    local s = active()
    if not s or not s.board.mirrors[cell] then return false end
    local history = s.history
    if #history == UNDO then table.remove(history, 1) end
    history[#history + 1] = s.mask
    return apply(s, S.Flip(s.board, s.mask, cell), 1)
end

function S.Undo()
    local s = active()
    if not s or #s.history == 0 then return false end
    return apply(s, table.remove(s.history), 1)
end

function S.Reset()
    local s = active()
    if not s or s.mask == s.board.initial then return false end
    local changes = distance(s.mask, s.board.initial)
    s.history = {}
    selected.history = s.history
    return apply(s, s.board.initial, changes)
end

function S.GetHint()
    local s = active()
    if not s then return end
    if s.hint then return s.hint end
    local cell = S.Hint(s.board, s.mask)
    if not s.board.mirrors[cell] then return end
    s.hint, s.hints = cell, math.min(LIMIT, s.hints + 1)
    selected.hint, selected.hints = cell, s.hints
    tally(s)
    if not s.practice and s.hints == 1 and s.moves == 0 then Games.Notify("starglass") end
    return cell
end

function S.Practice()
    local s = S.Current()
    local p = db.practice
    if type(p) == "table" and type(p.scores) == "table" and type(p.scores[3]) == "table"
        and p.scores[3].solved then
        db.practice = { number = count(p.number) % LIMIT + 1, scores = {} }
    elseif s.practice then
        return false
    end
    load(s.day, true)
    return true
end

function S.Daily()
    local s = S.Current()
    if not s.practice then return false end
    load(s.day, false)
    return true
end

function S.Next()
    local s = S.Current()
    if not s.trace.solved then return false end
    if s.stage == 3 then return s.practice and S.Practice() or false end
    load(s.day, s.practice, true)
    return true
end

function S.Result()
    local s = S.Current()
    local t = s.totals
    local title = s.practice and "Starglass practice" or "Starglass"
    local hints = t.hints == 0 and "No hints" or t.hints == 1 and "1 hint" or t.hints .. " hints"
    return ("%s #%d  ·  %d/3  ·  %d moves (par %d)  ·  %s"):format(title, s.number, s.completed, t.moves, t.par, hints)
end
