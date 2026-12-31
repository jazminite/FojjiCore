local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
local Stage, DR = Games.Stage, Games.Deathroll
if not (FDJ and Games.Register and Games.Duel and Stage and DR and DR.Parts) then return end

local KEY, NAME = "tables", "Tavern Tables"
local Tables = { KEY = KEY, NAME = NAME, list = {}, by = {} }
Games.Tables = Tables
Tables.snd = Games.Sound(KEY)

local function idle() end
Tables.Changed, Tables.Moved, Tables.Started, Tables.Wake = idle, idle, idle, idle
Tables.Ticked, Tables.Open, Tables.Heard = idle, idle, idle
function Tables.Seen() return false end

local function short(n) return n and Games.Name(n) or "?" end
local function paint(n) return "|cff" .. Games.ClassHex(short(n), true) .. short(n) .. "|r" end
local function say(text, ...)
    text = Addon.Tr(text)
    return select("#", ...) > 0 and text:format(...) or text
end
Tables.Short, Tables.Paint, Tables.Say = short, paint, say

local function counts(t)
    t.w, t.l, t.d = t.w or 0, t.l or 0, t.d or 0
    return t
end

local function theirs(T, g, pos)
    for k = g.pos.n, pos.n - 1 do
        if T.Side((T.FromText(T.MovesText({ moves = pos.moves, n = k })))) == g.me then return false end
    end
    return true
end
function Tables.Mine()
    FojjiCoreDB.tables = FojjiCoreDB.tables or {}
    return FojjiCoreDB.tables
end

function Tables.Add(T)
    local D
    local key = T.key
    local ai = { t = 0, min = .6 }
    Tables.list[#Tables.list + 1] = T
    Tables.by[key] = T

    local function store()
        FojjiCoreDB[key] = FojjiCoreDB[key] or {}
        local st = counts(FojjiCoreDB[key])
        st.vs, st.bot = st.vs or {}, st.bot or {}
        return st
    end
    T.Store = store
    function T.Level(level)
        level = tonumber(level or store().level)
        return T.ranks[level or 0] and level or 2
    end
    function T.BotRecord(level)
        local st = store()
        st.bot[level] = counts(st.bot[level] or {})
        return st.bot[level]
    end
    local function foeRecord(name)
        local st = store()
        local k = Games.Slot(st.vs, name)
        if not k then return counts({}) end
        local r = counts(st.vs[k] or {})
        st.vs[k] = r
        r.name = Games.Fuller(r.name, name)
        return r
    end
    function T.Against(name)
        local r = Games.Find(store().vs, name)
        return type(r) == "table" and counts(r) or nil
    end
    function T.Record(g) return g.mode == "bot" and T.BotRecord(g.level) or foeRecord(g.foe) end

    function T.Pending()
        local inv = D.invite
        return inv and inv.to or nil
    end
    function T.FoeName(g)
        g = g or T.game
        if not g then return "" end
        return g.mode == "bot" and say(T.RankName(g.level)) or short(g.foe)
    end
    function T.FoeText(g) return g.mode == "duel" and paint(g.foe) or T.FoeName(g) end
    function T.OwnTurn()
        local g = T.game
        return g ~= nil and not g.over and T.Side(g.pos) == g.me
    end
    function T.MyTurn()
        local g = T.game
        if not T.OwnTurn() then return false end
        if g.mode == "bot" then return not ai.on end
        return D:Session() == g.session and not g.session.over and (T.skips or D:MyTurn())
    end
    function T.Playing() return T.game ~= nil and T.game.mode == "duel" and not T.game.over end
    function T.Thinking() return ai.on == true end

    local function saveSolo()
        local g = T.game
        store().solo = g and not g.practice and g.mode == "bot" and not g.over and { level = g.level, me = g.me, moves = T.MovesText(g.pos) } or nil
    end
    local function stopThinking()
        if ai.co and T.Forget then T.Forget() end
        ai.on, ai.co, ai.move, ai.game, ai.t = false, nil, nil, nil, 0
    end
    local function startThinking()
        local g = T.game
        if not g or g.over or g.mode ~= "bot" or T.Side(g.pos) == g.me then return end
        ai.on, ai.t, ai.move, ai.game = true, 0, nil, g
        ai.min = .6 + math.random() * .3
        ai.co = coroutine.create(function() return T.Think(g.pos, g.level, true) end)
        Tables.Wake(T)
    end
    T.StartThinking = startThinking

    local function tally(g)
        if g.counted or g.practice then return end
        g.counted = true
        local field = g.result == "win" and "w" or g.result == "lose" and "l" or "d"
        local st, r = store(), T.Record(g)
        st[field], r[field] = st[field] + 1, r[field] + 1
    end
    local function finish(winner, why, line)
        local g = T.game
        if not g or g.over then return end
        g.over, g.winner, g.why, g.line = true, winner, why, line
        g.result = winner == 0 and "draw" or winner == g.me and "win" or "lose"
        g.offer, g.note = nil, nil
        stopThinking()
        tally(g)
        saveSolo()
        if T.OnFinish then T.OnFinish(g) end
    end
    function T.End(winner, why)
        finish(winner, why)
        if T.game.mode == "duel" then D:Finish(T.game.result) end
        Tables.Changed(T)
        Games.Notify(KEY)
    end

    local function begin(mode, me)
        stopThinking()
        T.game = { mode = mode, me = me, pos = T.New(), over = false }
        return T.game
    end
    local function place(move, shown)
        local g = T.game
        g.note, g.offer = nil, nil
        local step = T.Apply(g.pos, move)
        if T.Note then g.note = T.Note(g, step) end
        Tables.Moved(T, step, shown or 0)
        if step.ended then finish(step.winner, step.why, step.line) end
    end
    local function after()
        saveSolo()
        Tables.Changed(T)
        Games.Notify(KEY)
    end
    local function settled(g, theirs)
        if g.over then D:Finish(g.result) elseif T.OnTurn then T.OnTurn(g, theirs) end
    end

    function T.Play(move, shown)
        local g = T.game
        if not T.MyTurn() then return false end
        move = T.Read(g.pos, move)
        if move == nil then return false end
        place(move, shown)
        if g.mode == "duel" then
            D:Move(T.Write(move))
            settled(g)
        else startThinking() end
        after()
        return true
    end
    local function botPlays(move)
        local g = T.game
        stopThinking()
        if not g or g.over or g.mode ~= "bot" or T.Side(g.pos) == g.me then return end
        move = move and T.Read(g.pos, move) or T.Any(g.pos)
        if move == nil then return end
        place(move)
        startThinking()
        after()
    end
    function T.Ponder(dt, still)
        if not ai.on then return false end
        ai.t = ai.t + dt
        if ai.co then
            T.Slice()
            local ok, move = coroutine.resume(ai.co)
            if not ok then
                ai.co, ai.move = nil, nil
                if Addon.Report then Addon.Report(move) end
            elseif coroutine.status(ai.co) == "dead" then ai.co, ai.move = nil, move end
        end
        if not ai.co and ai.t >= ai.min and still then
            if ai.game == T.game then botPlays(ai.move) else stopThinking() end
        end
        return ai.on
    end

    function T.StartBot(level)
        if D:Active() then return false end
        if D:Session() then D:Leave() end
        local st = store()
        level = T.Level(level)
        st.level, st.botFirst = level, not st.botFirst
        local g = begin("bot", st.botFirst and T.first or 3 - T.first)
        g.level = level
        saveSolo()
        startThinking()
        Tables.Started(T)
        Games.Notify(KEY)
        return true
    end
    function T.Practice()
        local endgame = T.game
        if not (endgame and endgame.mode == "bot" and endgame.over) or D:Active() then return false end
        local original = endgame.practice or endgame
        local moves = endgame.startMoves or original.review and T.MovesText(original.review.pos)
        if not moves then
            for n = original.pos.n - 1, 0, -1 do
                local text = T.MovesText({ moves = original.pos.moves, n = n })
                if T.Side((T.FromText(text))) == original.me then moves = text break end
            end
        end
        if not moves then return false end
        local pos, ended = T.FromText(moves)
        if ended then return false end
        local g = begin("bot", T.Side(pos))
        g.practice, g.startMoves, g.level, g.pos = original, moves, original.level, pos
        Tables.Started(T)
        Games.Notify(KEY)
        return true
    end
    function T.Back()
        local g = T.game
        if not (g and g.practice) then return end
        stopThinking()
        T.game = g.practice
        Tables.Changed(T, true)
        Games.Notify(KEY)
    end
    function T.Resume()
        if T.game then return true end
        local st = store()
        local s = st.solo
        if type(s) ~= "table" or not T.ranks[tonumber(s.level) or 0] or D:Session() then st.solo = nil return false end
        local pos, ended = T.FromText(s.moves)
        if ended then st.solo = nil return false end
        local g = begin("bot", (s.me == 1 or s.me == 2) and s.me or T.first)
        g.level, g.pos = tonumber(s.level), pos
        return true
    end
    function T.Menu()
        local g = T.game
        if g and g.mode == "duel" and D:Session() == g.session then D:Leave() end
        stopThinking()
        T.game = nil
        saveSolo()
        Tables.Changed(T, true)
        Games.Notify(KEY)
    end
    function T.GiveUp()
        local g = T.game
        if not g or g.over then return end
        if g.mode == "duel" then
            if D:Session() == g.session then D:Resign() end
        else T.End(3 - g.me, "resign") end
    end
    function T.CanAgain()
        local g = T.game
        if not g or not g.over then return false end
        return g.mode == "bot" or D:Session() == g.session and not g.session.gone and not (g.asked and T.Pending())
    end
    function T.Again()
        local g = T.game
        if not T.CanAgain() then return end
        if g.mode == "bot" then
            if g.practice then T.Practice() else T.StartBot(g.level) end
            return
        end
        if D:Rematch() then
            g.asked = true
            Tables.Changed(T)
        end
    end

    local function duelGame(s)
        if T.game and T.game.session == s then return T.game end
        local g = begin("duel", s.first and T.first or 3 - T.first)
        g.session, g.foe = s, s.foe
        if T.OnBegin then T.OnBegin(g) end
        store().solo = nil
        return g
    end
    local function look(s, ask)
        local mine = Stage.MyLook()
        if not mine or D:Session() ~= s then return end
        s.data.looked = true
        D:Send("L", (ask and "a" or "b") .. mine)
    end
    local function greet(s)
        if s.resumed and not s.data.looked then look(s, true) end
    end
    local function openWhenCalm(which)
        if Games.Fighting() and Games.CombatHideOn() then
            Games.AfterCombat(function() if which.game and not Tables.Seen(which) then Tables.Open(which) end end)
            return
        end
        Tables.Open(which)
    end

    D = Games.Duel.Make(T.kind, T.name, {
        store = key,
        options = function() return T.options end,
        onStart = function(s, resumed)
            local g = duelGame(s)
            T.said = nil
            if not resumed then
                FDJ.Print(say(s.first and "%s with %s has begun. You move first." or "%s with %s has begun. They move first.", T.name, paint(s.foe)))
                look(s)
                if T.OnStart then T.OnStart(g) end
                Tables.Started(T)
            end
            openWhenCalm(resumed and Tables.Waiting() or T)
            Games.Notify(KEY)
            return g
        end,
        onMove = function(s, n, data)
            local g = duelGame(s)
            local move
            if not g.over and T.Side(g.pos) ~= g.me then move = T.Read(g.pos, tostring(data or "")) end
            if move == nil then
                if s.n == n then s.n = n - 1 end
                return
            end
            place(move)
            settled(g, true)
            after()
            greet(s)
            if T.MyTurn() and not Tables.Seen(T) then
                FDJ.Print(say("%s: %s moved. Your turn.", T.name, paint(s.foe)))
            end
        end,
        onEnd = function(s, why, mine)
            local g = T.game
            if not (g and g.session == s) or g.over then return end
            finish(mine and 3 - g.me or g.me, why)
            Tables.Changed(T)
            Games.Notify(KEY)
            if not mine and not Tables.Seen(T) then
                FDJ.Print(say(why == "resign" and "%s: %s gave up. You won!" or "%s: %s left the game. You won!", T.name, paint(s.foe)))
            end
        end,
        onMessage = function(s, sub, rest)
            local g = T.game
            if not (g and g.session == s) then return end
            if sub == "L" then
                local ask, theirs = rest:match("^([ab])(.+)$")
                if not ask then return end
                if Stage.Learn(s.foe, theirs) then Tables.Changed(T) end
                if ask == "a" then look(s) end
            elseif sub == "G" then Tables.Heard(T, rest)
            elseif T.OnMessage then
                T.OnMessage(g, s, sub, rest)
                Tables.Changed(T)
                Games.Notify(KEY)
            end
        end,
        onGone = function(s) if T.game and T.game.session == s then Tables.Changed(T) end end,
        onInvite = function(_, state, name)
            T.said = state == "declined" and say("%s said no this time", short(name)) or state == "expired" and say("%s didn't answer", short(name)) or nil
            if T.game and T.game.over and state ~= "sent" then T.game.asked = nil end
            Tables.Changed(T)
        end,
        final = true,
        onAsked = function(s)
            local g = T.game
            if g and g.session == s and g.over and T.Resend then T.Resend(g) end
        end,
        snapshot = function(s) return T.game and T.game.session == s and T.MovesText(T.game.pos) or "" end,
        restore = function(s, text)
            local had = T.game ~= nil and T.game.session == s
            local g = duelGame(s)
            local pos, ended, winner, why, line = T.FromText(text)
            local known, more = T.MovesText(g.pos), pos.n - g.pos.n
            if more < 0 or T.MovesText(pos):sub(1, #known) ~= known then return false end
            if had and not s.behind and not theirs(T, g, pos) then return false end
            stopThinking()
            local moved = pos.n ~= g.pos.n
            g.pos, g.offer, g.note = pos, nil, nil
            if T.OnRestore then T.OnRestore(g, s, had, moved, ended) end
            if ended then
                finish(winner, why, line)
                D:Finish(g.result)
            end
            if had then greet(s) end
            Tables.Changed(T, true)
            Games.Notify(KEY)
        end,
    })
    T.Duel = D
    function T.Send(...) return D:Send(...) end

    function T.Challenge(name)
        name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
        if name == "" or D:Active() then return false end
        T.said = nil
        return D:Challenge(name)
    end
    function T.Show(name) Tables.Open(T, name) end
    function T.IsOpen() return Tables.Seen(T) end
    function T._state() return { game = T.game, ai = ai, invite = T.Pending() } end
    return T
end

function Tables.Waiting(except)
    for _, T in ipairs(Tables.list) do if T ~= except and T.Playing() and T.MyTurn() then return T end end
end
function Tables.Live(except)
    for _, T in ipairs(Tables.list) do if T ~= except and T.Playing() then return T end end
end

local OLD = { draughts = "FojjiCoreDraughts", reversi = "FojjiCoreReversi", totems = "FojjiCoreTotems" }
function Tables.Adopt()
    local h, mine, db = Games.HubStore(), Tables.Mine(), FojjiCoreDB
    local sounds = type(db.gameSounds) == "table" and db.gameSounds or {}
    local default = db.gamesDefaultSound ~= false
    local last, fav, found, loud, quiet
    for i = #h.recent, 1, -1 do
        local k = h.recent[i]
        if OLD[k] then
            last = k
            if h.fav[k] then fav = k end
            table.remove(h.recent, i)
            found = i
        end
    end
    if found then table.insert(h.recent, found, KEY) end
    for k, window in pairs(OLD) do
        if h.fav[k] then fav, h.fav[k], h.fav[KEY] = fav or k, nil, true end
        if h.plays[k] then
            h.plays[KEY], h.plays[k] = (h.plays[KEY] or 0) + h.plays[k], nil
            local on = sounds[k]
            if on == nil then on = default end
            if on then loud = true else quiet = true end
        end
        sounds[k] = nil
        if type(db.gameWindows) == "table" then db.gameWindows[window] = nil end
    end
    if sounds[KEY] == nil and (loud or quiet) and (loud or false) ~= default then sounds[KEY] = loud or false end
    if not mine.at then mine.at = fav or last end
end
FDJ:On("PLAYER_LOGIN", function() if FojjiCoreDB then Tables.Adopt() end end)
