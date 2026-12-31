local Addon = FojjiCoreNS
local _, private = ...
if not (Addon and Addon.Games) then return end
local FDJ = Addon.Games.Base
local Games = Addon.Games
local Kit, C = FDJ.Kit, FDJ.Colors

local Chess = {}
Games.Chess = Chess

local SOUNDS = "Interface\\AddOns\\FojjiCore_Games\\media\\chess-"
function Chess.SoundsOn() return not (FojjiCoreDB and FojjiCoreDB.chessSounds == false) end
function Chess.SetSounds(on) FojjiCoreDB.chessSounds = on and true or false end
local CUSTOM = "Interface\\AddOns\\FojjiCore_Games\\media\\custom\\"
local custom = {}
local function sound(name)
    if not (Chess.SoundsOn() and PlaySoundFile) then return end
    local board = _G.FojjiCoreChess
    if not (board and board:IsVisible()) then return end
    if custom[name] == nil then
        custom[name] = false
        for _, ext in ipairs({ ".ogg", ".mp3" }) do
            local ok, willPlay = pcall(PlaySoundFile, CUSTOM .. name .. ext, "Master")
            if ok and willPlay then custom[name] = CUSTOM .. name .. ext return end
        end
    elseif custom[name] then
        pcall(PlaySoundFile, custom[name], "Master")
        return
    end
    pcall(PlaySoundFile, SOUNDS .. name .. ".ogg", "Master")
end

local CHALLENGE_TIME = 60
local TIME = {
    { "Bullet", { 1, 0 }, { 1, 1 }, { 2, 1 } },
    { "Blitz", { 3, 0 }, { 3, 2 }, { 5, 0 }, { 5, 3 } },
    { "Rapid", { 10, 0 }, { 10, 5 }, { 15, 10 } },
    { "Classical", { 30, 0 }, { 30, 20 } },
}
local function timeKind(mins, inc)
    if not mins or mins <= 0 then return "Unlimited" end
    local est = mins * 60 + (inc or 0) * 40
    if est < 180 then return "Bullet" elseif est < 480 then return "Blitz" elseif est < 1500 then return "Rapid" end
    return "Classical"
end
local function timeText(mins, inc)
    if not mins or mins <= 0 then return "Unlimited" end
    return ("%d+%d %s"):format(mins, inc or 0, timeKind(mins, inc))
end
local SHEET = "Interface\\AddOns\\FojjiCore\\textures\\UI\\chess-pieces"
local COLS = { K = 0, Q = 1, R = 2, B = 3, N = 4, P = 5 }
local SQUARE = 52
local game, invite, setup, view
local fly

local function me() return FDJ.PlayerName() end
local function short(n) return n and Games.Name(n) or n end
local same = Games.Same
local bossNamed = {}
for _, b in ipairs(Games.ChessBosses or {}) do bossNamed[b.short or b.name] = true end
local function paint(name)
    if bossNamed[name] then return FDJ.Paint("quest", name) end
    return "|cff" .. Games.ClassHex(short(name), true) .. (short(name) or "?") .. "|r"
end

local function sq(f, r) return (r - 1) * 8 + f end
local function fileOf(s) return (s - 1) % 8 + 1 end
local function rankOf(s) return math.floor((s - 1) / 8) + 1 end
local FILES = "abcdefgh"
local function name(s) return FILES:sub(fileOf(s), fileOf(s)) .. rankOf(s) end
local function parse(t)
    local f, r = t:match("^([a-h])([1-8])$")
    if not f then return nil end
    return sq(FILES:find(f, 1, true), tonumber(r))
end

local function newBoard()
    local b = {}
    local back = { "R", "N", "B", "Q", "K", "B", "N", "R" }
    for f = 1, 8 do
        b[sq(f, 1)] = "w" .. back[f]
        b[sq(f, 2)] = "wP"
        b[sq(f, 7)] = "bP"
        b[sq(f, 8)] = "b" .. back[f]
    end
    return b
end

local function newState()
    return { b = newBoard(), turn = "w", cast = { K = true, Q = true, k = true, q = true }, ep = nil, half = 0, ply = 0, moves = {}, keys = {} }
end

local KNIGHT = { { 1, 2 }, { 2, 1 }, { 2, -1 }, { 1, -2 }, { -1, -2 }, { -2, -1 }, { -2, 1 }, { -1, 2 } }
local KING = { { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 }, { -1, -1 }, { 0, -1 }, { 1, -1 } }
local ROOK = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
local BISHOP = { { 1, 1 }, { -1, 1 }, { -1, -1 }, { 1, -1 } }

local function step(s, df, dr)
    local f, r = fileOf(s) + df, rankOf(s) + dr
    if f < 1 or f > 8 or r < 1 or r > 8 then return nil end
    return sq(f, r)
end

local function attacked(b, s, by, seen)
    local foe = by
    for _, d in ipairs(KNIGHT) do
        local t = step(s, d[1], d[2])
        if t and b[t] == foe .. "N" then
            if not seen then return true end
            seen[#seen + 1] = { to = t, side = foe }
        end
    end
    for _, d in ipairs(KING) do
        local t = step(s, d[1], d[2])
        if t and b[t] == foe .. "K" then
            if not seen then return true end
            seen[#seen + 1] = { to = t, side = foe }
        end
    end
    local pr = foe == "w" and -1 or 1
    for _, df in ipairs({ -1, 1 }) do
        local t = step(s, df, pr)
        if t and b[t] == foe .. "P" then
            if not seen then return true end
            seen[#seen + 1] = { to = t, side = foe }
        end
    end
    for _, set in ipairs({ { ROOK, "R" }, { BISHOP, "B" } }) do
        for _, d in ipairs(set[1]) do
            local t = step(s, d[1], d[2])
            while t do
                local p = b[t]
                if p then
                    if p == foe .. set[2] or p == foe .. "Q" then
                        if not seen then return true end
                        seen[#seen + 1] = { to = t, side = foe }
                    end
                    break
                end
                t = step(t, d[1], d[2])
            end
        end
    end
    return false
end

local function kingSquare(b, c)
    for s = 1, 64 do if b[s] == c .. "K" then return s end end
end

local function inCheck(st, c)
    local k = kingSquare(st.b, c or st.turn)
    return k and attacked(st.b, k, (c or st.turn) == "w" and "b" or "w") or false
end

local function pseudo(st, s)
    local b, p = st.b, st.b[s]
    if not p or p:sub(1, 1) ~= st.turn then return {} end
    local c, t = p:sub(1, 1), p:sub(2, 2)
    local foe = c == "w" and "b" or "w"
    local out = {}
    local function add(to, extra)
        local m = { from = s, to = to }
        if extra then for k, v in pairs(extra) do m[k] = v end end
        out[#out + 1] = m
    end
    if t == "P" then
        local dir = c == "w" and 1 or -1
        local home, last = c == "w" and 2 or 7, c == "w" and 8 or 1
        local one = step(s, 0, dir)
        local function pawnTo(to, extra)
            if rankOf(to) == last then
                for _, pr in ipairs({ "Q", "R", "B", "N" }) do
                    local e = { promo = pr }
                    if extra then for k, v in pairs(extra) do e[k] = v end end
                    add(to, e)
                end
            else
                add(to, extra)
            end
        end
        if one and not b[one] then
            pawnTo(one)
            local two = step(s, 0, dir * 2)
            if rankOf(s) == home and two and not b[two] then add(two, { double = true }) end
        end
        for _, df in ipairs({ -1, 1 }) do
            local to = step(s, df, dir)
            if to then
                if b[to] and b[to]:sub(1, 1) == foe then pawnTo(to)
                elseif to == st.ep then add(to, { ep = true }) end
            end
        end
    elseif t == "N" or t == "K" then
        for _, d in ipairs(t == "N" and KNIGHT or KING) do
            local to = step(s, d[1], d[2])
            if to and (not b[to] or b[to]:sub(1, 1) == foe) then add(to) end
        end
        if t == "K" then
            local r = c == "w" and 1 or 8
            local kside, qside = c == "w" and "K" or "k", c == "w" and "Q" or "q"
            if s == sq(5, r) and not attacked(b, s, foe) then
                if st.cast[kside] and b[sq(8, r)] == c .. "R" and not b[sq(6, r)] and not b[sq(7, r)]
                    and not attacked(b, sq(6, r), foe) and not attacked(b, sq(7, r), foe) then
                    add(sq(7, r), { castle = "K" })
                end
                if st.cast[qside] and b[sq(1, r)] == c .. "R" and not b[sq(2, r)] and not b[sq(3, r)] and not b[sq(4, r)]
                    and not attacked(b, sq(4, r), foe) and not attacked(b, sq(3, r), foe) then
                    add(sq(3, r), { castle = "Q" })
                end
            end
        end
    else
        local dirs = t == "R" and ROOK or t == "B" and BISHOP or KING
        for _, d in ipairs(dirs) do
            local to = step(s, d[1], d[2])
            while to do
                if b[to] then
                    if b[to]:sub(1, 1) == foe then add(to) end
                    break
                end
                add(to)
                to = step(to, d[1], d[2])
            end
        end
    end
    return out
end

local function posKey(st)
    local parts = {}
    for s = 1, 64 do parts[s] = st.b[s] or "-" end
    return table.concat(parts) .. st.turn .. (st.cast.K and "K" or "") .. (st.cast.Q and "Q" or "")
        .. (st.cast.k and "k" or "") .. (st.cast.q and "q" or "") .. (st.ep or "")
end

local function make(st, m)
    local b = {}
    for s = 1, 64 do b[s] = st.b[s] end
    local p = b[m.from]
    local c = p:sub(1, 1)
    local capture = b[m.to] ~= nil or m.ep
    b[m.to], b[m.from] = p, nil
    if m.ep then b[sq(fileOf(m.to), rankOf(m.from))] = nil end
    if m.promo then b[m.to] = c .. m.promo end
    if m.castle then
        local r = rankOf(m.from)
        if m.castle == "K" then b[sq(6, r)], b[sq(8, r)] = c .. "R", nil
        else b[sq(4, r)], b[sq(1, r)] = c .. "R", nil end
    end
    local cast = { K = st.cast.K, Q = st.cast.Q, k = st.cast.k, q = st.cast.q }
    if p == "wK" then cast.K, cast.Q = false, false end
    if p == "bK" then cast.k, cast.q = false, false end
    for _, x in ipairs({ m.from, m.to }) do
        if x == sq(1, 1) then cast.Q = false elseif x == sq(8, 1) then cast.K = false
        elseif x == sq(1, 8) then cast.q = false elseif x == sq(8, 8) then cast.k = false end
    end
    local n = {
        b = b, turn = c == "w" and "b" or "w", cast = cast,
        ep = m.double and step(m.from, 0, c == "w" and 1 or -1) or nil,
        half = (p:sub(2, 2) == "P" or capture) and 0 or st.half + 1,
        ply = st.ply + 1, moves = st.moves, keys = st.keys,
    }
    n.capture = capture
    return n
end

local function legal(st, s)
    local out = {}
    for _, m in ipairs(pseudo(st, s)) do
        local n = make(st, m)
        if not inCheck(n, st.turn) then out[#out + 1] = m end
    end
    return out
end

local function anyLegal(st)
    for s = 1, 64 do
        local p = st.b[s]
        if p and p:sub(1, 1) == st.turn and #legal(st, s) > 0 then return true end
    end
    return false
end

local function bareMaterial(b)
    local minor, other = 0, 0
    for s = 1, 64 do
        local p = b[s]
        if p and p:sub(2, 2) ~= "K" then
            if p:sub(2, 2) == "N" or p:sub(2, 2) == "B" then minor = minor + 1 else other = other + 1 end
        end
    end
    return other == 0 and minor <= 1
end

local function notate(st, m, after)
    local p = st.b[m.from]
    local t = p:sub(2, 2)
    local text
    if m.castle then
        text = m.castle == "K" and "O-O" or "O-O-O"
    else
        local cap = (st.b[m.to] or m.ep) and "x" or ""
        if t == "P" then
            text = (cap ~= "" and FILES:sub(fileOf(m.from), fileOf(m.from)) or "") .. cap .. name(m.to)
            if m.promo then text = text .. "=" .. m.promo end
        else
            local amb = ""
            for s = 1, 64 do
                if s ~= m.from and st.b[s] == p then
                    for _, o in ipairs(legal(st, s)) do
                        if o.to == m.to then
                            amb = fileOf(s) ~= fileOf(m.from) and FILES:sub(fileOf(m.from), fileOf(m.from)) or tostring(rankOf(m.from))
                            break
                        end
                    end
                    if amb ~= "" then break end
                end
            end
            text = t .. amb .. cap .. name(m.to)
        end
    end
    if inCheck(after) then text = text .. (anyLegal(after) and "+" or "#") end
    return text
end

local function encode(m) return name(m.from) .. name(m.to) .. (m.promo and m.promo:lower() or "") end
local function findMove(st, text)
    local a, b2, pr = text:match("^([a-h][1-8])([a-h][1-8])([qrbn]?)$")
    if not a then return nil end
    local from, to = parse(a), parse(b2)
    for _, m in ipairs(legal(st, from)) do
        if m.to == to and ((pr == "" and not m.promo) or (m.promo and m.promo:lower() == pr)) then return m end
    end
    return nil
end

Chess.Rules = { newState = newState, legal = legal, make = make, inCheck = inCheck, anyLegal = anyLegal, findMove = findMove, notate = notate, encode = encode, parse = parse, name = name }

local function myColour(s)
    if same(s.w, me()) then return "w" elseif same(s.b, me()) then return "b" end
end
local function foeOf(s) return s.foe or (same(s.w, me()) and s.b or s.w) end
local function nameOf(s, c) return c == "w" and s.w or s.b end
local function myTurn(s) return not s.over and myColour(s) == s.st.turn end

local function send(kind, payload, channel, target)
    FDJ.Comm.Send("CH", kind .. "~" .. payload, channel, target)
end
local function tell(s, kind, payload)
    if s.bot then return end
    send(kind, payload, "WHISPER", foeOf(s))
end

local paintView, open
local pov, lookAt
local ticker

local START_ELO = 1000
local refreshBoard
local plain = Games.Key
local function ratingStore()
    FojjiCoreDB.chessRatings = FojjiCoreDB.chessRatings or {}
    local t = FojjiCoreDB.chessRatings
    t.mine = t.mine or {}
    t.board = t.board or {}
    t.guild = t.guild or {}
    if not t.names3 then
        t.names3 = true
        for _, list in ipairs({ t.mine, t.board, t.guild }) do
            local fold = {}
            for k, e in pairs(list) do
                local p = plain(k)
                if type(e) == "table" and type(k) == "string" and k:find(" ") then e.full = Games.Fuller(e.full, k) end
                local was = fold[p]
                if not was or (e.seen or e.t or 0) > (was.seen or was.t or 0) or (e.g or 0) > (was.g or 0) then fold[p] = e end
            end
            for k in pairs(list) do list[k] = nil end
            for k, e in pairs(fold) do list[k] = e end
        end
    end
    if not t.names4 then
        t.names4 = true
        local function newer(e, was) return (e.seen or e.t or 0) > (was.seen or was.t or 0) end
        Games.Rekey(t.mine, newer) Games.Rekey(t.board, newer) Games.Rekey(t.guild, newer)
    end
    return t
end
local function myRating()
    local t = ratingStore()
    local key = Games.Slot(t.mine, me()) or "?"
    t.mine[key] = t.mine[key] or { r = START_ELO, g = 0, w = 0, d = 0, l = 0 }
    return t.mine[key]
end
local SHARE_EVERY = 3600
local function shareRating(force)
    if not Addon.Games.CanShare() then return end
    if not (IsInGuild and IsInGuild()) then return end
    local m = myRating()
    if m.g == 0 then return end
    if not force and time() - (m.sent or 0) < SHARE_EVERY then return end
    m.sent = time()
    send("L", ("%d~%d~%d~%d~%d"):format(m.r, m.g, m.w, m.d, m.l), "GUILD")
end
C_Timer.After(45, function() if FojjiCoreDB then shareRating() end end)
table.insert(Games.onOpen, function() shareRating() end)

local function guildHas(name)
    if not (IsInGuild and IsInGuild()) then return false end
    return Games.InRoster(Games.Roster(), name)
end
local function inCircle(name)
    if not name or name == "" then return false end
    if UnitInParty and UnitInParty(name) then return true end
    if UnitInRaid and UnitInRaid(name) then return true end
    return guildHas(name)
end
local function rate(s)
    if s.bot or s.rated or not myColour(s) or (s.st and s.st.ply or 0) < 2 then return end
    s.rated = true
    local m = myRating()
    local mine = myColour(s)
    local score = s.result == mine and 1 or s.result == "d" and 0.5 or 0
    local foe = tonumber(s.foeRating) or START_ELO
    local expect = 1 / (1 + 10 ^ ((foe - m.r) / 400))
    local k = m.g < 20 and 40 or 20
    local new = math.floor(m.r + k * (score - expect) + 0.5)
    s.delta, s.newRating = new - m.r, new
    m.r, m.g = new, m.g + 1
    if score == 1 then m.w = m.w + 1 elseif score == 0 then m.l = m.l + 1 else m.d = m.d + 1 end
    m.peak = math.max(m.peak or START_ELO, new)
    local key = Games.Slot(ratingStore().board, foeOf(s))
    if not key then return end
    local e = ratingStore().board[key] or { w = 0, d = 0, l = 0 }
    e.r, e.g, e.seen = foe, (tonumber(s.foeGames) or 0) + 1, time()
    e.full = Games.Fuller(e.full, foeOf(s))
    if score == 1 then e.w = (e.w or 0) + 1 elseif score == 0 then e.l = (e.l or 0) + 1 else e.d = (e.d or 0) + 1 end
    ratingStore().board[key] = e
    shareRating(true)
    if refreshBoard then refreshBoard() end
end

local function stopClock()
    if ticker then ticker:Cancel() end
    ticker = nil
end

local function escapable(on)
    local list = UISpecialFrames
    if type(list) ~= "table" or (FDJ.GamepadUI and FDJ.GamepadUI()) then return end
    for i = #list, 1, -1 do if list[i] == "FojjiCoreChess" then table.remove(list, i) end end
    if on then list[#list + 1] = "FojjiCoreChess" end
end

local function finish(s, result, why)
    s.over, s.result, s.why = true, result, why
    stopClock()
    escapable(true)
    rate(s)
    if s.bot and Chess.BotDone then Chess.BotDone(s) end
    if myColour(s) then C_Timer.After(0.25, function() if game == s then sound("end") end end) end
    if s.view then
        s.view.premoves, s.view.sel, s.view.moves, s.view.promo = nil, nil, nil, nil
        paintView()
    end
end

function Chess.Rules.Outcome(st)
    if not anyLegal(st) then
        if inCheck(st) then return st.turn == "w" and "b" or "w", "checkmate" end
        return "d", "stalemate"
    end
    if bareMaterial(st.b) then return "d", "insufficient material" end
    if st.half >= 100 then return "d", "50-move rule" end
    local k = posKey(st)
    st.keys[k] = (st.keys[k] or 0) + 1
    if st.keys[k] >= 3 then return "d", "threefold repetition" end
end
local function judge(s)
    local result, why = Chess.Rules.Outcome(s.st)
    if not result then return false end
    finish(s, result, why)
    return true
end
function Chess.Rules.Motion(st, m, kind)
    local gone = m.ep and sq(fileOf(m.to), rankOf(m.from)) or m.to
    local a = { from = m.from, to = m.to, p = st.b[m.from], kind = kind, taken = st.b[gone], gone = gone }
    if m.castle then
        local rank = rankOf(m.from)
        a.rook = sq(m.castle == "K" and 8 or 1, rank)
        a.land = sq(m.castle == "K" and 6 or 4, rank)
    end
    return a
end

local function play(s, m)
    local st = s.st
    local text = notate(st, m, make(st, m))
    local after = make(st, m)
    local moved = st.b[m.from]
    local kind = (inCheck(after) and "check") or (m.promo and "promote")
        or (moved and moved:sub(2, 2) == "K" and math.abs(fileOf(m.to) - fileOf(m.from)) == 2 and "castle")
        or ((st.b[m.to] or m.ep) and "capture") or "move"
    sound(kind)
    if s.bot and Chess.BotSays then
        local bots = myColour(s) == "w" and "b" or "w"
        if st.turn == bots then
            if kind == "check" then Chess.BotSays(s, "check", 0.6)
            elseif st.b[m.to] or m.ep then Chess.BotSays(s, "capture", 0.35) end
        elseif st.b[m.to] or m.ep then
            Chess.BotSays(s, "lostPiece", 0.35)
        end
    end
    s.uci[#s.uci + 1] = encode(m)
    s.states[#s.uci] = after
    s.marks = s.marks or {}
    s.marks[#s.uci] = { m.from, m.to }
    if s.view then
        s.view.look, s.view.anim = nil, nil
        if s.view:IsVisible() and Games.Motion() and (st.turn ~= myColour(s) or not s.view.dropping) then
            s.view.anim = Chess.Rules.Motion(st, m, kind)
        end
    end
    after.moves = st.moves
    after.keys = st.keys
    st.moves[#st.moves + 1] = text
    s.st, s.last = after, m
    s.drawOffer, s.declined = nil, nil
    if s.mins > 0 then
        local now = GetTime()
        if s.clockAt then s.clock[st.turn] = math.max(0, s.clock[st.turn] - (now - s.clockAt)) + (s.inc or 0) end
        s.clockAt = now
    end
    if judge(s) then return end
    if s.view then paintView() end
    if myColour(s) and s.st.turn == myColour(s) and Chess.TryPremove then Chess.TryPremove(s) end
    if s.bot and s.st.turn ~= myColour(s) then Chess.BotTurn(s) end
end

local function flag(s, c)
    local b = s.st.b
    local other = c == "w" and "b" or "w"
    local has = false
    for i = 1, 64 do if b[i] and b[i]:sub(1, 1) == other and b[i]:sub(2, 2) ~= "K" then has = true break end end
    if has then finish(s, other, "out of time") else finish(s, "d", "out of time, no mating material") end
end

local function clockLeft(s, c)
    local left = s.clock[c]
    if s.clockAt and s.st.turn == c and not s.over then left = left - (GetTime() - s.clockAt) end
    return math.max(0, left)
end

local function startClock(s)
    stopClock()
    if s.mins <= 0 then return end
    ticker = C_Timer.NewTicker(0.25, function()
        if game ~= s or s.over then stopClock() return end
        if s.paused or s.autoFrozen or not s.clockAt then return end
        local c = s.st.turn
        if c == myColour(s) and not s.lowTick and clockLeft(s, c) < 10 then s.lowTick = true sound("lowtime") end
        if clockLeft(s, c) <= 0 then
            if myColour(s) == c then
                tell(s, "F", s.id)
                flag(s, c)
            elseif GetTime() - s.clockAt > (s.clock[c] + 20) then
                flag(s, c)
            end
        end
        local low = clockLeft(s, c) < 20
        if low ~= s.lowShown and s.view and s.view:IsShown() then s.lowShown = low paintView(true) end
    end)
end

local accepted = {}
local function begin(s)
    for id in pairs(accepted) do accepted[id] = nil end
    game = s
    s.st = newState()
    s.st.keys[posKey(s.st)] = 1
    s.uci, s.states = {}, { [0] = s.st }
    s.clock = { w = s.mins * 60, b = s.mins * 60 }
    s.clockAt = s.mins > 0 and GetTime() or nil
    open(s)
    escapable(false)
    startClock(s)
    sound("start")
    if not s.bot then
        local m = myRating()
        tell(s, "I", ("%s~%d~%d"):format(s.id, m.r, m.g))
    end
end

local function stop()
    stopClock()
    if Chess.BotCancel then Chess.BotCancel() end
    game = nil
    escapable(true)
    Games.Notify("chess")
end

-- Credit: the chess pieces are the "cburnett" set by Colin M.L. Burnett (BSD licence), as used by lichess and Wikipedia.
local LIGHT = { 0.933, 0.933, 0.824 }
local DARK = { 0.463, 0.588, 0.337 }
local SELECT = { 1.0, 1.0, 0.20, 0.45 }
local function mix(a, b, t) return a + (b - a) * t end
Chess.Boards = {
    { "green", "Green", { 0.933, 0.933, 0.824 }, { 0.463, 0.588, 0.337 } },
    { "brown", "Wood", { 0.941, 0.851, 0.710 }, { 0.710, 0.533, 0.388 } },
    { "blue", "Ice", { 0.871, 0.890, 0.902 }, { 0.549, 0.635, 0.678 } },
    { "theme", "Theme" },
}
function Chess.BoardStyle()
    local k = FojjiCoreDB and FojjiCoreDB.chessBoard or "brown"
    for i, b in ipairs(Chess.Boards) do if b[1] == k then return b, i end end
    return Chess.Boards[1], 1
end
local function themeBoard()
    if FDJ.SyncTheme and FDJ.SyncTheme() and Kit.Repaint then Kit.Repaint() end
    local b = Chess.BoardStyle()
    if b[3] then
        LIGHT[1], LIGHT[2], LIGHT[3] = b[3][1], b[3][2], b[3][3]
        DARK[1], DARK[2], DARK[3] = b[4][1], b[4][2], b[4][3]
    else
        local a = C.accent
        LIGHT[1], LIGHT[2], LIGHT[3] = mix(0.93, a[1], 0.16), mix(0.93, a[2], 0.16), mix(0.94, a[3], 0.16)
        DARK[1], DARK[2], DARK[3] = mix(0.42, a[1], 0.38), mix(0.44, a[2], 0.38), mix(0.48, a[3], 0.38)
    end
end
local PREMOVE = { 0.90, 0.30, 0.34, 0.50 }
local LAST_ALPHA = 0.42
-- colours, textures and small builders for the board dressing, kept in one table (this file is
-- close to the limit on how many separate locals one file may have)
local UI = {
    gold = Games.Gold or { 1.00, 0.82, 0.20 },
    plate = Games.Plate or { 0.04, 0.04, 0.05 },
    second = { 0.72, 0.74, 0.78 },
    checkTint = { 0.85, 0.15, 0.12, 0.34 },
    ring = "Interface\\AddOns\\FojjiCore_Games\\media\\chess-ring",
    disc = "Interface\\AddOns\\FojjiCore\\textures\\UI\\ui-disc",
    glow = "Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft",
    difficulty = Games.ChessDifficulty or { "Very easy", "Easy", "Medium", "Hard", "Very hard" },
}

local function pieceCoords(p)
    local col = COLS[p:sub(2, 2)]
    local row = p:sub(1, 1) == "w" and 0 or 1
    return col / 8, (col + 1) / 8, row / 4, (row + 1) / 4
end
local function uiCoords(p)
    local col = COLS[p:sub(2, 2)]
    local row = p:sub(1, 1) == "w" and 2 or 3
    return col / 8, (col + 1) / 8, row / 4, (row + 1) / 4
end

local SIZES = {}
for n = 16, 64, 2 do SIZES[#SIZES + 1] = n end
for n = 68, 128, 4 do SIZES[#SIZES + 1] = n end
local function pixelsPerUnit(frame)
    local _, h
    if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
    h = tonumber(h) or 1080
    local scale = frame and frame.GetEffectiveScale and tonumber(frame:GetEffectiveScale()) or 1
    return scale * h / 768
end
local function sheetOf(base, units, frame)
    local ppu = pixelsPerUnit(frame)
    local px = units * ppu
    local best = SIZES[#SIZES]
    for _, n in ipairs(SIZES) do
        if n >= px - 1 then best = n break end
    end
    return base .. "-" .. best, best / ppu
end
local function sheetFor(units, frame) return sheetOf(SHEET, units, frame) end
local function crisp(tex)
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(true) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end
local function useSheet(tex, path)
    if tex.sheet ~= path then
        tex.sheet = path
        tex:SetTexture(path)
        crisp(tex)
    end
end
local ICONS = "Interface\\AddOns\\FojjiCore\\textures\\UI\\chess-icons"
local function fitIcon(tex, idx, units, frame)
    local path, size = sheetOf(ICONS, units, frame)
    useSheet(tex, path)
    tex:SetSize(size, size)
    local col, row = idx % 4, math.floor(idx / 4)
    tex:SetTexCoord(col / 4, (col + 1) / 4, row / 2, (row + 1) / 2)
end
local function fitPiece(tex, units, frame)
    local path, size = sheetFor(units, frame)
    useSheet(tex, path)
    tex:SetSize(size, size)
    return size
end

local function cellAt(c, s)
    local f, r = fileOf(s), rankOf(s)
    if c == "b" then f, r = 9 - f, 9 - r end
    return f, r
end

local function squareUnderCursor(v, mine)
    local scale = v.board:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local left, bottom = v.board:GetLeft(), v.board:GetBottom()
    if not (left and bottom) then return nil end
    local x, y = cx / scale - left, cy / scale - bottom
    local f, r = math.floor(x / SQUARE) + 1, math.floor(y / SQUARE) + 1
    if f < 1 or f > 8 or r < 1 or r > 8 then return nil end
    if mine == "b" then f, r = 9 - f, 9 - r end
    return sq(f, r)
end

local function sendMove(g, m)
    local tail = ""
    if g.mins and g.mins > 0 and g.clock and not g.bot then
        local c = g.st.turn
        local left = clockLeft(g, c) + (g.inc or 0)
        tail = "~" .. math.max(0, math.floor(left * 10 + 0.5))
    end
    local text = ("%s~%d~%s%s"):format(g.id, g.st.ply, encode(m), tail)
    if g.startedAt and g.st.ply == 0 then g.opening = text end
    tell(g, "M", text)
    play(g, m)
end

local function premovesOn() return FojjiCoreDB and FojjiCoreDB.chessPremove == true end

local function castleTarget(st, from, to)
    local p, t = st.b[from], st.b[to]
    if p and t and p:sub(2, 2) == "K" and t == p:sub(1, 1) .. "R" and rankOf(from) == rankOf(to) then
        return sq(fileOf(to) > fileOf(from) and 7 or 3, rankOf(from))
    end
    return to
end

local function queue(v)
    v.premoves = v.premoves or {}
    return v.premoves
end

local function planned(g)
    local v = g.view
    local list = v and v.premoves
    if g.over or not list or #list == 0 then return g.st.b end
    local b = {}
    for i = 1, 64 do b[i] = g.st.b[i] end
    for _, pm in ipairs(list) do
        local p = b[pm.from]
        if p then
            b[pm.to], b[pm.from] = p, nil
            if pm.promo then b[pm.to] = p:sub(1, 1) .. pm.promo end
            if p:sub(2, 2) == "K" and math.abs(fileOf(pm.to) - fileOf(pm.from)) == 2 then
                local r = rankOf(pm.from)
                if fileOf(pm.to) == 7 then b[sq(6, r)], b[sq(8, r)] = b[sq(8, r)], nil
                else b[sq(4, r)], b[sq(1, r)] = b[sq(1, r)], nil end
            end
        end
    end
    return b
end

local function premoveOk(b, from, to)
    local p = b[from]
    if not p or from == to then return false end
    local c, t = p:sub(1, 1), p:sub(2, 2)
    local there = b[to]
    if there and there:sub(2, 2) == "K" then return false end
    local f1, r1, f2, r2 = fileOf(from), rankOf(from), fileOf(to), rankOf(to)
    local df, dr = f2 - f1, r2 - r1
    local adf, adr = math.abs(df), math.abs(dr)
    local function clear()
        local sf = df == 0 and 0 or (df > 0 and 1 or -1)
        local sr = dr == 0 and 0 or (dr > 0 and 1 or -1)
        local f, r = f1 + sf, r1 + sr
        while f ~= f2 or r ~= r2 do
            local q = b[sq(f, r)]
            if q and q:sub(1, 1) == c then return false end
            f, r = f + sf, r + sr
        end
        return true
    end
    local line = (df == 0) ~= (dr == 0)
    local diag = adf == adr and adf > 0
    if t == "P" then
        local fwd = c == "w" and 1 or -1
        if df == 0 and dr == fwd then return not (there and there:sub(1, 1) == c) end
        if df == 0 and dr == 2 * fwd and r1 == (c == "w" and 2 or 7) then return not (there and there:sub(1, 1) == c) and clear() end
        return adf == 1 and dr == fwd
    elseif t == "N" then
        return (adf == 1 and adr == 2) or (adf == 2 and adr == 1)
    elseif t == "B" then
        return diag and clear()
    elseif t == "R" then
        return line and clear()
    elseif t == "Q" then
        return (diag or line) and clear()
    elseif t == "K" then
        if adf <= 1 and adr <= 1 then return true end
        local home = c == "w" and 1 or 8
        if dr == 0 and r1 == home and f1 == 5 and adf == 2 then
            local rf = df > 0 and 8 or 1
            if b[sq(rf, home)] ~= c .. "R" then return false end
            for f = math.min(5, rf) + 1, math.max(5, rf) - 1 do
                local q = b[sq(f, home)]
                if q and q:sub(1, 1) == c then return false end
            end
            return true
        end
    end
    return false
end

local function premoveTargets(b, from)
    local list = {}
    for s = 1, 64 do
        if premoveOk(b, from, s) then list[#list + 1] = { to = s } end
    end
    return list
end

local function lastRank(p, to)
    return p and p:sub(2, 2) == "P" and rankOf(to) == (p:sub(1, 1) == "w" and 8 or 1)
end

local function tryMove(g, from, to)
    local v = g.view
    local st = g.st
    if myTurn(g) and #queue(v) == 0 and not (v.premoving and GetTime() - v.premoving < 0.5) then
        to = castleTarget(st, from, to)
        for _, m in ipairs(legal(st, from)) do
            if m.to == to then
                v.sel, v.moves = nil, nil
                if m.promo then
                    v.promo = { from = from, to = to }
                    paintView()
                else
                    sendMove(g, m)
                end
                return true
            end
        end
        return false
    end
    if premovesOn() and from ~= to then
        local b = planned(g)
        to = castleTarget({ b = b }, from, to)
        if not premoveOk(b, from, to) then return false end
        v.sel, v.moves = nil, nil
        local takes = b[to] ~= nil
        if lastRank(b[from], to) then
            v.promo = { from = from, to = to, pre = true, takes = takes }
        else
            table.insert(queue(v), { from = from, to = to, takes = takes })
        end
        paintView()
        if myTurn(g) and not v.promo then Chess.TryPremove(g) end
        return true
    end
    return false
end

function Chess.TryPremove(g)
    local v = g.view
    local list = v and v.premoves
    if not list or #list == 0 then return end
    local pm = table.remove(list, 1)
    local there = g.st.b[pm.to]
    local stillThere = there and there:sub(1, 1) ~= myColour(g)
    if pm.takes and not stillThere then
        v.premoves = nil
        paintView()
        return
    end
    for _, m in ipairs(legal(g.st, pm.from)) do
        if m.to == pm.to and (not m.promo or m.promo == (pm.promo or "Q")) then
            local ply = g.st.ply
            v.premoving = GetTime()
            C_Timer.After(0.05, function()
                v.premoving = nil
                if game == g and not g.over and myTurn(g) and g.st.ply == ply then sendMove(g, m) end
            end)
            return
        end
    end
    v.premoves = nil
    paintView()
end

local function mineAt(g, s)
    local p = planned(g)[s]
    return p and p:sub(1, 1) == myColour(g)
end

function UI.practice(v, retry)
    local g = v.session
    if not (g and g.over and g.states) or v.drag then return end
    if v.practice and not retry then
        v.look, v.practice = v.practice.origin, nil
    else
        if retry then v.look = v.practice.origin end
        local n = v.look or math.max(0, #g.uci - 1)
        if not v.look and n > 0 and g.states[n].turn ~= myColour(g) then n = n - 1 end
        local p = { origin = v.look, over = true, mins = 0, w = g.w, b = g.b, states = {}, marks = {}, uci = {} }
        local st = {}
        for k, value in pairs(g.states[n]) do st[k] = value end
        st.moves, st.keys = {}, {}
        p.states[0] = g.states[0]
        for i = 1, n do
            p.uci[i], p.marks[i], p.states[i], st.moves[i] = g.uci[i], g.marks[i], g.states[i], g.st.moves[i]
        end
        p.st, v.practice, v.look = st, p, nil
        v.result:Close()
        v.bubble:Hide()
    end
    v.sel, v.moves, v.promo, v.anim, v.pressed = nil, nil, nil, nil, nil
    paintView()
end
function UI.study(v, to, right, promotion)
    local p = v.practice
    local n = v.look or #p.uci
    local st = p.states[n]
    if right then
        v.sel, v.moves, v.promo = nil, nil, nil
    elseif not v.look and p.result or v.promo and not promotion then return
    else
        if v.sel then
            to = castleTarget(st, v.sel, to)
            for _, m in ipairs(v.moves) do
                if m.to == to and (not promotion or m.promo == promotion) then
                    if m.promo and not promotion then v.promo = { from = v.sel, to = to } paintView() return end
                    local after = make(st, m)
                    after.keys, after.moves = {}, p.st.moves
                    for i = math.max(0, n - after.half), n do
                        local k = posKey(p.states[i])
                        after.keys[k] = (after.keys[k] or 0) + 1
                    end
                    for i = #p.uci, n + 1, -1 do
                        after.moves[i], p.marks[i], p.states[i], p.uci[i] = nil, nil, nil, nil
                    end
                    after.moves[n + 1], p.uci[n + 1] = notate(st, m, after), encode(m)
                    p.marks[n + 1], p.states[n + 1], p.st = { m.from, m.to }, after, after
                    p.result, p.why = Chess.Rules.Outcome(after)
                    local kind = inCheck(after) and "check" or m.promo and "promote" or after.capture and "capture" or "move"
                    v.look, v.sel, v.moves, v.promo = nil, nil, nil, nil
                    v.anim = not v.dropping and Games.Motion() and Chess.Rules.Motion(st, m, kind) or nil
                    sound(kind)
                    paintView()
                    return
                end
            end
        end
        local moves = legal(st, to)
        if #moves > 0 and to ~= v.sel then v.sel, v.moves = to, moves
        else v.sel, v.moves = nil, nil end
    end
    paintView()
end

local function onSquare(s, right)
    if view and view.practice then UI.study(view, s, right) return end
    local g = game
    if not g or g.over or g.paused or not g.view or not myColour(g) then return end
    local v = g.view
    if v.look then lookAt(math.huge) return end
    if right then
        v.sel, v.moves, v.premoves, v.promo = nil, nil, nil, nil
        paintView()
        return
    end
    if not myTurn(g) and not premovesOn() then return end
    local b = planned(g)
    local listed = false
    for _, m in ipairs(v.moves or {}) do if m.to == s then listed = true break end end
    if v.sel and v.sel ~= s and (listed or not mineAt(g, s) or castleTarget({ b = b }, v.sel, s) ~= s) then
        if tryMove(g, v.sel, s) then return end
    end
    if mineAt(g, s) and v.sel ~= s then
        v.sel = s
        v.moves = (myTurn(g) and #queue(v) == 0) and legal(g.st, s) or premoveTargets(b, s)
    else
        v.sel, v.moves = nil, nil
    end
    paintView()
end

local function startDrag(cell)
    local g, v = game, view
    if not (v and g) or v.drag then return end
    local board
    if v.practice then
        if v.promo or not v.look and v.practice.result then return end
        local st = v.practice.states[v.look or #v.practice.uci]
        local moves = legal(st, cell.sq)
        if #moves == 0 then return end
        v.moves, board, v.anim = moves, st.b, nil
    else
        if g.over or g.paused or g.view ~= v or v.look or not mineAt(g, cell.sq) then return end
        if not myTurn(g) and not premovesOn() then return end
        board = planned(g)
        v.moves = (myTurn(g) and #queue(v) == 0) and legal(g.st, cell.sq) or premoveTargets(board, cell.sq)
    end
    v.drag, v.sel = cell.sq, cell.sq
    local base = fitPiece(v.ghost, SQUARE + 4, v.ghostFrame)
    v.ghost:SetTexCoord(pieceCoords(board[cell.sq]))
    v.ghost:Show()
    v.ghostShadow:Show()
    local lift = 0
    paintView()
    v.ghostFrame:SetScale(v:GetEffectiveScale() / UIParent:GetEffectiveScale())
    v.ghostFrame:SetScript("OnUpdate", function(_, elapsed)
        local scale = v.ghostFrame:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        lift = math.min(1, lift + (elapsed or 0) / 0.09)
        local size = base * (1 + 0.16 * lift)
        v.ghost:SetSize(size, size)
        v.ghost:ClearAllPoints()
        v.ghost:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx / scale, cy / scale + 4 * lift)
        v.ghostShadow:SetSize(size * 0.72, size * 0.30)
        v.ghostShadow:SetAlpha(0.35 * lift)
        v.ghostShadow:ClearAllPoints()
        v.ghostShadow:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx / scale + 3, cy / scale - size * 0.36)
        local over = squareUnderCursor(v, pov(v, g))
        if over ~= v.hoverSq then
            v.hoverSq = over
            if over and over ~= cell.sq then
                v.hoverBox:ClearAllPoints()
                v.hoverBox:SetAllPoints(v.cells[over])
                v.hoverBox:Show()
            else
                v.hoverBox:Hide()
            end
        end
    end)
end

local function stopDrag()
    local g = game
    local v = view
    if not (v and v.drag) then return end
    local from = v.drag
    v.drag = nil
    v.ghost:Hide()
    v.ghostShadow:Hide()
    v.ghostFrame:SetScript("OnUpdate", nil)
    v.hoverBox:Hide()
    v.hoverSq = nil
    if not g or g.over and not v.practice or not v:IsVisible() then v.pressed = nil paintView() return end
    local to = squareUnderCursor(v, pov(v, g))
    if to ~= from then v.pressed = nil end
    if to and to ~= from then
        v.dropping = true
        local moved
        if v.practice then UI.study(v, to) moved = true else moved = tryMove(g, from, to) end
        v.dropping = nil
        if moved then return end
    end
    paintView()
end

local function clockText(secs)
    secs = math.max(0, secs)
    if secs < 20 then return ("%d:%04.1f"):format(math.floor(secs / 60), secs % 60) end
    secs = math.floor(secs + 0.999)
    return ("%d:%02d"):format(math.floor(secs / 60), secs % 60)
end

local START = { P = 8, N = 2, B = 2, R = 2, Q = 1 }
local WORTH = { P = 1, N = 3, B = 3, R = 5, Q = 9 }
local function captured(b)
    local have = { w = {}, b = {} }
    for i = 1, 64 do
        local p = b[i]
        if p then
            local c, t = p:sub(1, 1), p:sub(2, 2)
            have[c][t] = (have[c][t] or 0) + 1
        end
    end
    local took, score = { w = {}, b = {} }, { w = 0, b = 0 }
    for _, c in ipairs({ "w", "b" }) do
        local foe = c == "w" and "b" or "w"
        for _, t in ipairs({ "Q", "R", "B", "N", "P" }) do
            local gone = START[t] - (have[foe][t] or 0)
            for _ = 1, math.max(0, gone) do took[c][#took[c] + 1] = foe .. t end
            score[c] = score[c] + WORTH[t] * (have[c][t] or 0)
        end
    end
    return took, score
end

local CARD_H = 46
local CARD_W = SQUARE * 8 + 28
local CLOCK_W = 100
local PORTRAIT = 40
-- a looping fade on one texture: played while something needs attention, stopped (and hidden) otherwise
function UI.pulse(tex, low, high, secs)
    local g = tex:CreateAnimationGroup()
    g:SetLooping("BOUNCE")
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(low)
    a:SetToAlpha(high)
    a:SetDuration(secs)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    tex.pulse = g
    function tex:Pulse(on)
        if on then
            self:Show()
            if not Games.Motion() then
                if self.pulsing then self.pulsing = nil g:Stop() end
                self:SetAlpha(high)
            elseif not self.pulsing then self:SetAlpha(1) self.pulsing = true g:Play() end
        else
            if self.pulsing then self.pulsing = nil g:Stop() end
            self:Hide()
        end
    end
    tex:Hide()
    return tex
end

local function card(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(CARD_W, CARD_H)
    -- the name plate: a dark plate whose edge turns gold (with a gold bar and a "to move" tag) for the side to move
    f.plate = f:CreateTexture(nil, "BACKGROUND")
    f.plate:SetAllPoints()
    f.plate:SetColorTexture(UI.plate[1], UI.plate[2], UI.plate[3], 0.55)
    f.edges = Kit.Edge(f, C.borderDim)
    f.bar = f:CreateTexture(nil, "BORDER")
    f.bar:SetPoint("TOPLEFT", 1, -1)
    f.bar:SetPoint("BOTTOMLEFT", 1, 1)
    f.bar:SetWidth(3)
    f.bar:SetColorTexture(UI.gold[1], UI.gold[2], UI.gold[3], 1)
    f.bar:Hide()
    f.port = CreateFrame("Frame", nil, f)
    f.port:SetSize(PORTRAIT - 2, PORTRAIT - 2)
    f.port:SetPoint("LEFT", 8, 0)
    Kit.Fill(f.port, C.shadow, 0.45)
    f.port.edges = Kit.Edge(f.port, C.borderDim)
    f.face = f.port:CreateTexture(nil, "ARTWORK")
    f.face:SetPoint("TOPLEFT", 1, -1)
    f.face:SetPoint("BOTTOMRIGHT", -1, 1)
    f.face:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    f.king = f.port:CreateTexture(nil, "ARTWORK")
    f.king:SetPoint("CENTER")
    f.king:SetTexture(SHEET)
    f.name = Kit.Text(f, "normal", C.white, "LEFT")
    f.name:SetPoint("TOPLEFT", f.port, "TOPRIGHT", 10, -1)
    f.name:SetWordWrap(false)
    f.sub = Kit.Text(f, "small", UI.second, "LEFT")
    f.sub:SetPoint("LEFT", f.name, "RIGHT", 8, 0)
    f.sub:SetWordWrap(false)
    f.took = {}
    for i = 1, 15 do
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetSize(18, 18)
        t:Hide()
        f.took[i] = t
    end
    f.plus = Kit.Text(f, "small", C.white, "LEFT")
    f.pill = CreateFrame("Frame", nil, f)
    f.pill:SetSize(CLOCK_W, 36)
    f.pill:SetPoint("RIGHT", -5, 0)
    f.pill.fill = f.pill:CreateTexture(nil, "BACKGROUND")
    f.pill.fill:SetAllPoints()
    f.pill.edges = Kit.Edge(f.pill, C.borderDim)
    -- under 20 seconds the running clock throbs red
    f.pill.hot = UI.pulse(f.pill:CreateTexture(nil, "BORDER"), 0.05, 0.55, 0.45)
    f.pill.hot:SetPoint("TOPLEFT", 1, -1)
    f.pill.hot:SetPoint("BOTTOMRIGHT", -1, 1)
    f.pill.hot:SetColorTexture(1, 0.30, 0.24, 1)
    f.clock = f.pill:CreateFontString(nil, "OVERLAY")
    Kit.SetFont(f.clock, 24)
    f.clock:SetPoint("RIGHT", -12, 0)
    return f
end

function pov(v, s)
    local c = myColour(s) or "w"
    if v and v.flip then c = c == "w" and "b" or "w" end
    return c
end

local function enable(b, on)
    b:SetEnabled(on and true or false)
    b:SetAlpha(on and 1 or 0.4)
end

function lookAt(n)
    local v = view
    local s = v and (v.practice or v.session)
    if not (s and s.uci) or v.drag then return end
    local total = #s.uci
    n = math.max(0, math.min(total, n))
    v.look = n < total and n or nil
    if v.practice then v.anim, v.promo = nil, nil end
    v.sel, v.moves = nil, nil
    paintView()
end
Chess.LookAt = lookAt

-- Only show legal destinations on our turn, never during a replay, drag or premove.
function UI.peek(cell)
    local v, g = view, game
    if not v then return end
    if v.peek then
        for _, m in ipairs(v.peek) do v.cells[m.to].dot:Hide() end
        v.peek = nil
    end
    local s = v.practice or v.session
    if v.practice and (v.sel or v.promo) then return end
    if cell and s and s.over and not v.anim and not v.result:IsOpen() then
        local pos = v.look and s.states[v.look] or s.st
        local own = pos.b[cell.sq] and pos.b[cell.sq]:sub(1, 1) or pos.turn
        v.peek = {}
        attacked(pos.b, cell.sq, "w", v.peek)
        attacked(pos.b, cell.sq, "b", v.peek)
        for _, m in ipairs(v.peek) do
            local dot = v.cells[m.to].dot
            dot:SetSize(SQUARE - 3, SQUARE - 3)
            if m.side == own then
                dot:SetTexture(UI.ring, nil, nil, "TRILINEAR")
                dot:SetVertexColor(.12, .91, 1, .95)
            else
                dot:SetTexture(Games.Media .. "board-reticle", nil, nil, "TRILINEAR")
                dot:SetVertexColor(1, .18, .07, .98)
            end
            dot:Show()
        end
        return
    end
    if not cell or not g or v.session ~= g or g.over or g.paused or v.look or v.anim or v.drag
        or v.sel or v.promo or #queue(v) > 0 or not myTurn(g) or not mineAt(g, cell.sq) then return end
    v.peek = legal(g.st, cell.sq)
    for _, m in ipairs(v.peek) do
        local dot = v.cells[m.to].dot
        if g.st.b[m.to] or m.ep then
            dot:SetSize(SQUARE - 4, SQUARE - 4)
            dot:SetTexture(Games.Media .. "board-reticle", nil, nil, "TRILINEAR")
            dot:SetVertexColor(.77, .15, .06, .96)
        else
            dot:SetSize(SQUARE * .21, SQUARE * .21)
            dot:SetTexture(UI.disc)
            dot:SetVertexColor(.04, .11, .17, .47)
        end
        dot:Show()
    end
end

local function build()
    local boardSize = SQUARE * 8
    local PANEL = 252
    local B = 14
    local W = 18 + boardSize + 2 * B + 18 + PANEL + 18
    local v = Kit.Window("FojjiCoreChess", "Chess", W, 48 + CARD_H + 6 + boardSize + 2 * B + 6 + CARD_H + 14)
    v.menuBtn = Kit.Button(v.head, "Menu", 64, 22, function()
        v:Hide()
        Chess.Setup(true)
    end)
    v:SetFrameStrata("DIALOG")
    local board = CreateFrame("Frame", nil, v)
    board:SetSize(boardSize, boardSize)
    board:SetPoint("TOPLEFT", 18 + B, -(48 + CARD_H + 6 + B))
    v.board = board
    local fr = CreateFrame("Frame", nil, board)
    fr:SetPoint("TOPLEFT", -B, B)
    fr:SetPoint("BOTTOMRIGHT", B, -B)
    fr:SetFrameLevel(board:GetFrameLevel())
    local shade = fr:CreateTexture(nil, "BACKGROUND", nil, -8)
    shade:SetPoint("TOPLEFT", -4, 4)
    shade:SetPoint("BOTTOMRIGHT", 4, -4)
    shade:SetColorTexture(0, 0, 0, 0.45)
    local wood = fr:CreateTexture(nil, "BACKGROUND", nil, -4)
    wood:SetAllPoints(fr)
    wood:SetColorTexture(1, 1, 1, 1)
    if wood.SetGradient and CreateColor then
        wood:SetGradient("VERTICAL", CreateColor(0.17, 0.105, 0.065, 1), CreateColor(0.29, 0.185, 0.115, 1))
    else
        wood:SetColorTexture(0.23, 0.145, 0.09, 1)
    end
    local function line(a1, a2, w, h, r, g, b, a)
        local t = fr:CreateTexture(nil, "BORDER")
        t:SetPoint(a1[1], a1[2], a1[3], a1[4], a1[5])
        t:SetPoint(a2[1], a2[2], a2[3], a2[4], a2[5])
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        t:SetColorTexture(r, g, b, a)
    end
    line({ "TOPLEFT", fr, "TOPLEFT", 0, 0 }, { "TOPRIGHT", fr, "TOPRIGHT", 0, 0 }, nil, 1, 1, 0.9, 0.75, 0.22)
    line({ "TOPLEFT", fr, "TOPLEFT", 0, 0 }, { "BOTTOMLEFT", fr, "BOTTOMLEFT", 0, 0 }, 1, nil, 1, 0.9, 0.75, 0.14)
    line({ "BOTTOMLEFT", fr, "BOTTOMLEFT", 0, 0 }, { "BOTTOMRIGHT", fr, "BOTTOMRIGHT", 0, 0 }, nil, 1, 0, 0, 0, 0.6)
    line({ "TOPRIGHT", fr, "TOPRIGHT", 0, 0 }, { "BOTTOMRIGHT", fr, "BOTTOMRIGHT", 0, 0 }, 1, nil, 0, 0, 0, 0.6)
    for _, d in ipairs({ { 2, 0.86, 0.68, 0.32, 0.9 }, { 1, 0.05, 0.03, 0.02, 0.9 } }) do
        local o = d[1]
        line({ "TOPLEFT", board, "TOPLEFT", -o, o }, { "TOPRIGHT", board, "TOPRIGHT", o, o }, nil, 1, d[2], d[3], d[4], d[5])
        line({ "BOTTOMLEFT", board, "BOTTOMLEFT", -o, -o }, { "BOTTOMRIGHT", board, "BOTTOMRIGHT", o, -o }, nil, 1, d[2], d[3], d[4], d[5])
        line({ "TOPLEFT", board, "TOPLEFT", -o, o }, { "BOTTOMLEFT", board, "BOTTOMLEFT", -o, -o }, 1, nil, d[2], d[3], d[4], d[5])
        line({ "TOPRIGHT", board, "TOPRIGHT", o, o }, { "BOTTOMRIGHT", board, "BOTTOMRIGHT", o, -o }, 1, nil, d[2], d[3], d[4], d[5])
    end
    v.cells = {}
    for s = 1, 64 do
        local cell = CreateFrame("Button", nil, board)
        cell:SetSize(SQUARE, SQUARE)
        cell:SetFrameLevel(board:GetFrameLevel() + 2)
        cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        cell:RegisterForDrag("LeftButton")
        cell.bg = cell:CreateTexture(nil, "BACKGROUND")
        cell.bg:SetAllPoints()
        cell.bg:SetTexture(Games.Media .. "board-walnut", nil, nil, "TRILINEAR")
        cell.last = cell:CreateTexture(nil, "BACKGROUND", nil, 2)
        cell.last:SetAllPoints()
        cell.last:SetColorTexture(1, 1, 0.2, 1)
        cell.last:Hide()
        cell.mark = cell:CreateTexture(nil, "BORDER")
        cell.mark:SetAllPoints()
        cell.mark:SetColorTexture(1, 1, 1, 1)
        cell.mark:Hide()
        cell.dot = cell:CreateTexture(nil, "ARTWORK", nil, 2)
        cell.dot:SetPoint("CENTER")
        cell.dot:Hide()
        cell.piece = cell:CreateTexture(nil, "OVERLAY")
        cell.piece:SetSize(SQUARE, SQUARE)
        cell.piece:SetPoint("CENTER", 0, 0)
        cell.piece:Hide()
        cell.file = cell:CreateFontString(nil, "ARTWORK")
        Kit.SetFont(cell.file, 11)
        cell.file:SetPoint("CENTER", cell, "BOTTOM", 0, -8)
        cell.file:SetTextColor(1, .88, .69)
        cell.rank = cell:CreateFontString(nil, "ARTWORK")
        Kit.SetFont(cell.rank, 11)
        cell.rank:SetPoint("CENTER", cell, "LEFT", -8, 0)
        cell.rank:SetTextColor(1, .88, .69)
        cell.sq = s
        cell:SetScript("OnEnter", UI.peek)
        cell:SetScript("OnLeave", function() UI.peek() end)
        cell:SetScript("OnMouseDown", function(self, mouse)
            local g = game
            if v.practice or mouse ~= "LeftButton" or not (g and g.view) or g.view.sel == self.sq or not mineAt(g, self.sq) then return end
            local v = g.view
            if v.sel and castleTarget({ b = planned(g) }, v.sel, self.sq) ~= self.sq then return end
            onSquare(self.sq)
            v.pressed = self.sq
            startDrag(self)
        end)
        cell:SetScript("OnClick", function(self, mouse)
            if view and view.pressed == self.sq and mouse ~= "RightButton" then view.pressed = nil return end
            if view then view.pressed = nil end
            onSquare(self.sq, mouse == "RightButton")
        end)
        cell:SetScript("OnDragStart", startDrag)
        cell:SetScript("OnDragStop", stopDrag)
        cell:SetScript("OnMouseUp", function(_, mouse) if mouse == "LeftButton" and view and view.drag then stopDrag() end end)
        v.cells[s] = cell
    end
    -- one soft red glow, moved under whichever king is in check
    v.checkGlow = UI.pulse(board:CreateTexture(nil, "ARTWORK", nil, 1), 0.55, 1, 0.6)
    v.checkGlow:SetTexture(UI.glow)
    v.checkGlow:SetVertexColor(1, 0.10, 0.06, 1)
    v.checkGlow:SetSize(SQUARE, SQUARE)
    v.animFrame = CreateFrame("Frame", nil, board)
    v.animFrame:SetAllPoints(board)
    v.animFrame:SetFrameLevel(board:GetFrameLevel() + 12)
    v.second = v.animFrame:CreateTexture(nil, "OVERLAY", nil, 6)
    v.second:Hide()
    v.mover = v.animFrame:CreateTexture(nil, "OVERLAY", nil, 7)
    v.mover:Hide()
    v.hoverBox = CreateFrame("Frame", nil, board)
    v.hoverBox:SetSize(SQUARE, SQUARE)
    v.hoverBox:SetFrameLevel(board:GetFrameLevel() + 6)
    v.hoverBox.edges = Kit.Edge(v.hoverBox, C.white, 0.85)
    v.hoverBox:Hide()
    v.ghostFrame = CreateFrame("Frame", nil, UIParent)
    v.ghostFrame:SetFrameStrata("TOOLTIP")
    v.ghostFrame:SetAllPoints(UIParent)
    v.ghost = v.ghostFrame:CreateTexture(nil, "OVERLAY")
    v.ghost:SetSize(SQUARE + 4, SQUARE + 4)
    v.ghost:Hide()
    v.ghostShadow = v.ghostFrame:CreateTexture(nil, "ARTWORK")
    v.ghostShadow:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\ui-disc")
    v.ghostShadow:SetVertexColor(0, 0, 0, 1)
    v.ghostShadow:Hide()

    local px = 18 + boardSize + 2 * B + 18
    v.px = px
    v.status = Kit.Text(v, "normal", C.text, "LEFT")
    v.status:SetPoint("BOTTOMLEFT", px, 44)
    v.status:SetWidth(PANEL)
    v.status:SetWordWrap(true)
    v.pauseBtn = Kit.Button(v, "Carry on", 80, 28, function() Chess.Pause() end)
    v.pauseBtn.reserve = v.pauseBtn.label:GetStringWidth()
    v.pauseBtn:SetLabel("Pause")
    v.pauseBtn.reserve = math.max(v.pauseBtn.reserve, v.pauseBtn.label:GetStringWidth())
    -- Games against the computer can be paused: the shared "Paused" veil covers the board, and P,
    -- the header button, the Pause button or a click on the veil all do the same thing. Closing the
    -- window or starting a fight pauses too, and nothing carries on by itself.
    Games.Pausable(v, {
        running = function()
            local s = v.session
            return s ~= nil and s == game and s.bot == true and not s.over
        end,
        onPause = function() Chess.Freeze(v.session) end,
        onResume = function() Chess.Thaw(v.session) end,
        cover = board,
    })
    local tools = Games.HeaderTools(v, {
        help = {
            "Checkmate the other king.",
            "Click a piece, then a marked square. Or drag it.",
            "Click a move in the list to look back.",
            "Press P to pause against the computer.",
        },
        sound = { On = Chess.SoundsOn, Set = Chess.SetSounds },
        pause = true,
        -- ending a game of chess is resigning it: the same question and the same path as the Resign button
        endGame = {
            active = function()
                local s = v.session
                return s ~= nil and s == game and not s.over and myColour(s) ~= nil
            end,
            finish = function()
                if v.paused then v:Resume(true) end
                Chess.Resign()
            end,
            ask = "Resign this game?",
            tip = "Resign this game.",
        },
    })
    v.tools = tools
    if tools.pause then
        tools.pause.tip = function()
            local s = v.session
            if not (s and s.bot) then return "Pause", "Only games against the computer can pause." end
            if s.over then return "Pause", "This game is over." end
            if v.paused then return "Carry on", "Or press P." end
            return "Pause", "Or press P."
        end
    end
    v.menuBtn:SetPoint("RIGHT", tools.list[#tools.list] or v.close, "LEFT", -8, 0)
    v.premoveBox = Kit.Check(v, "Premoves", function() return premovesOn() end, function(on)
        FojjiCoreDB.chessPremove = on and true or nil
        if not on and view then view.premoves = nil; paintView() end
    end, "Line up your next move on their turn. Right-click to cancel.")

    v.top = card(v)
    v.top:SetPoint("BOTTOMLEFT", board, "TOPLEFT", -B, 6 + B)
    v.bottom = card(v)
    v.bottom:SetPoint("TOPLEFT", board, "BOTTOMLEFT", -B, -6 - B)
    v.boardBtn = Kit.Button(v.head, "", 96, 22, function()
        local _, i = Chess.BoardStyle()
        FojjiCoreDB.chessBoard = Chess.Boards[i % #Chess.Boards + 1][1]
        themeBoard()
        paintView()
    end)
    v.boardBtn:SetPoint("RIGHT", v.menuBtn, "LEFT", -6, 0)
    v.premoveBox:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", px, 14)
    v.drawBtn = Kit.Button(v, "Offer draw", 120, 28, function() Chess.OfferDraw() end)
    v.resignBtn = Kit.Button(v, "Resign", 120, 28, function()
        Kit.Confirm("Resign this game?", function() Chess.Resign() end)
    end)
    v.rematchBtn = Kit.Button(v, "Rematch", 120, 28, function()
        if v.practice then UI.practice(v, true) else Chess.Rematch() end
    end, "primary")
    v.newBtn = Kit.Button(v, "New game", 120, 28, function()
        if v.practice then lookAt((v.look or #v.practice.uci) - 1) return end
        v:Hide()
        Chess.Setup(true)
    end)
    v.practiceBtn = Kit.Button(v, "Practice", PANEL, 26, function() UI.practice(v) end)
    v.practiceBtn:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", px, 10)
    v.actionY = 88
    local mv = CreateFrame("Frame", nil, v)
    mv:SetPoint("TOPLEFT", v, "TOPLEFT", px, -48)
    mv:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", -18, 160)
    Kit.Fill(mv, C.field, 0.6)
    Kit.Edge(mv, C.borderDim)
    local head = CreateFrame("Frame", nil, mv)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(28)
    Kit.Fill(head, C.field, .9)
    Kit.Line(head, "BOTTOM", C.border, .65)
    for i, c in ipairs({ "w", "b" }) do
        local king = head:CreateTexture(nil, "ARTWORK")
        king:SetPoint("LEFT", 38 + (i - 1) * 88, 0)
        fitPiece(king, 20, head)
        king:SetTexCoord(uiCoords(c .. "K"))
        local label = Kit.Text(head, "small", UI.second, "LEFT")
        label:SetPoint("LEFT", king, "RIGHT", 4, 0)
        label:SetText(Addon.TrAs(c == "w" and "White" or "Black", "side"))
    end
    v.list = Kit.Scroller(mv)
    v.list:SetPoint("TOPLEFT", 1, -29)
    v.list:SetPoint("BOTTOMRIGHT", -1, 1)
    v.rows = {}
    v.current = v.list.content:CreateTexture(nil, "ARTWORK")
    v.current:SetSize(2, 20)
    Kit.Paint(v.current, C.accent)
    v.current:Hide()
    v.empty = Kit.Text(mv, "small", UI.second, "CENTER")
    v.empty:SetPoint("CENTER", v.list)
    v.empty:SetText("No moves yet")
    local nav = {}
    for i, def in ipairs({ { "«", function() lookAt(0) end }, { "<", function() local s = v.practice or v.session lookAt((v.look or #s.uci) - 1) end },
        { ">", function() local s = v.practice or v.session lookAt((v.look or #s.uci) + 1) end }, { "»", function() lookAt(math.huge) end } }) do
        local b = Kit.Button(v, def[1], 44, 26, def[2])
        b:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", px + (i - 1) * 48, 124)
        nav[i] = b
    end
    v.nav = nav
    v.flipBtn = Kit.Button(v, "Flip", 64, 24, function()
        v.flip = not v.flip
        v.anim = nil
        if v.practice then v.promo = nil end
        v.sel, v.moves = nil, nil
        paintView()
        if not v.practice and Chess.ShowQuip and v.session then Chess.ShowQuip(v, v.session, true) end
    end)
    v.flipBtn:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", -18, 124)
    local flipWidth = math.max(64, math.ceil(v.flipBtn.label:GetStringWidth()) + 22)
    v.flipBtn:SetWidth(flipWidth)
    local step = math.floor((PANEL - flipWidth - 2) / 4)
    for i, b in ipairs(nav) do
        b:SetWidth(step - 4)
        b:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", px + (i - 1) * step, 124)
    end
    local bub = CreateFrame("Frame", nil, v)
    bub:SetFrameLevel(board:GetFrameLevel() + 14)
    -- Keep banter in the review column so the clocks and player strips remain legible.
    bub:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", px, 160)
    bub:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", -18, 160)
    bub:SetHeight(56)
    Kit.Fill(bub, C.field, .84)
    Kit.Edge(bub, C.borderDim)
    bub.text = Kit.Text(bub, "small", C.quest or C.text, "CENTER")
    bub.text:SetPoint("CENTER")
    bub.text:SetWidth(232)
    bub:SetScript("OnShow", function() mv:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", -18, 222) end)
    bub:SetScript("OnHide", function() mv:SetPoint("BOTTOMRIGHT", v, "BOTTOMRIGHT", -18, 160) end)
    bub.text:SetWordWrap(true)
    bub:Hide()
    v.bubble = bub

    local pk = CreateFrame("Frame", nil, board)
    pk:SetSize(4 * (SQUARE + 4) + 12, SQUARE + 32)
    pk:SetPoint("CENTER")
    pk:SetFrameLevel(board:GetFrameLevel() + 20)
    Kit.Fill(pk, C.frame, 0.97)
    Kit.Edge(pk, C.accent)
    pk.label = Kit.Text(pk, "small", C.muted, "CENTER")
    pk.label:SetPoint("TOP", 0, -6)
    pk.label:SetText("Promote to")
    pk.buttons = {}
    for i, t in ipairs({ "Q", "R", "B", "N" }) do
        local b = CreateFrame("Button", nil, pk)
        b:SetSize(SQUARE, SQUARE)
        b:SetPoint("BOTTOMLEFT", 6 + (i - 1) * (SQUARE + 4), 6)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.bg:SetColorTexture(LIGHT[1], LIGHT[2], LIGHT[3], 1)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("CENTER")
        b:SetScript("OnEnter", function(self) self.bg:SetColorTexture(DARK[1], DARK[2], DARK[3], 1) end)
        b:SetScript("OnLeave", function(self) self.bg:SetColorTexture(LIGHT[1], LIGHT[2], LIGHT[3], 1) end)
        b.t = t
        b:SetScript("OnClick", function(self)
            local g = game
            local pr = v.promo
            if v.practice and pr then UI.study(v, pr.to, false, self.t) return end
            if not (g and pr) then return end
            v.promo = nil
            if pr.pre then
                table.insert(queue(v), { from = pr.from, to = pr.to, promo = self.t, takes = pr.takes })
                paintView()
                if myTurn(g) then Chess.TryPremove(g) end
                return
            end
            for _, m in ipairs(legal(g.st, pr.from)) do
                if m.to == pr.to and m.promo == self.t then sendMove(g, m) return end
            end
            paintView()
        end)
        pk.buttons[i] = b
    end
    pk:Hide()
    v.picker = pk

    v.result = Games.ResultCard(board)
    -- The running clock is the only thing that moves by itself, so its loop runs only while a timed
    -- game is live and on screen. It hangs off the board (not the window) so a slow frame never
    -- counts as "the player went away" and pauses the game.
    v.clockLoop = Games.Loop(board, function()
        local s = v.session
        if not s or s.over or s.paused or s.mins <= 0 or not s.clock then v.clockLoop:Stop() return end
        local c = s.st.turn
        local plate = (c == pov(v, s)) and v.bottom or v.top
        local left = clockLeft(s, c)
        local q = left < 20 and math.floor(left * 10) or -math.floor(left + 0.999)
        if plate.clockQ ~= q then
            plate.clockQ = q
            plate.clock:SetText(clockText(left))
        end
    end)
    v:HookScript("OnShow", function() paintView() end)
    v:HookScript("OnHide", function()
        v.sel, v.moves, v.anim = nil, nil, nil
        if v.practice then v.promo = nil end
        v.animFrame:SetScript("OnUpdate", nil)
        if v.drag then stopDrag() end
        v.clockLoop:Stop()
        v.top.pill.hot:Pulse(false)
        v.bottom.pill.hot:Pulse(false)
        v.checkGlow:Pulse(false)
    end)
    return v
end

-- starts or stops the clock loop to match what is on screen
function Chess.SyncClock()
    local v = view
    if not (v and v.clockLoop) then return end
    local s = v.session
    if s and v:IsVisible() and not s.over and not s.paused and s.mins > 0 and s.clock and s.clockAt then
        v.clockLoop:Start()
    else
        v.clockLoop:Stop()
    end
end

function Chess.ShowQuip(v, s, again)
    local b = v.bubble
    if not (b and v.session == s and s.quip) then return end
    local left = 7 - (GetTime() - (s.quipAt or 0))
    if left <= 0 then b:Hide() return end
    b.text:SetText("\"" .. s.quip .. "\"")
    b:Show()
    if again then return end
    local token = {}
    b.token = token
    C_Timer.After(left, function() if b.token == token then b:Hide() end end)
end

local WHY = {
    checkmate = "by checkmate", ["out of time"] = "on time", stalemate = "Stalemate",
    ["insufficient material"] = "Insufficient material", ["50-move rule"] = "50-move rule",
    ["threefold repetition"] = "Threefold repetition", agreed = "Draw agreed",
    ["out of time, no mating material"] = "Out of time, but no mating material left",
}
local function showResult(v, s)
    local mine = myColour(s)
    local title, tone
    if s.result == "d" then
        title = "Draw"
    elseif mine then
        local won = s.result == mine
        title, tone = won and "You won" or "You lost", won and "win" or "lose"
    else
        title = s.result == "w" and "White wins" or "Black wins"
    end
    local lines = { s.why == "checkmate" and Addon.Translated and s.st.moves[#s.st.moves] or WHY[s.why] or s.why or "" }
    local best
    if s.bot and mine and s.result == mine then
        local boss = Chess.Boss(s.boss)
        local n = Chess.Beaten(boss.id)
        if s.firstWin then
            lines[2] = FDJ.Paint("quest", Addon.Tr("%s defeated!"):format(Chess.BossName(boss)))
            best = "First win!"
        else
            lines[2] = Addon.Tr("%s defeated %d times"):format(Chess.BossName(boss), n)
        end
    elseif s.delta then
        local d = s.delta
        local sign = d > 0 and FDJ.Paint("good", "+" .. d) or d < 0 and FDJ.Paint("bad", tostring(d)) or FDJ.Paint("dim", "±0")
        lines[2] = Addon.Tr("Rating %d  %s"):format(s.newRating, sign)
    end
    local buttons = { { "See the board" } }
    if mine then buttons[2] = { "Rematch", function() Chess.Rematch() end } end
    v.result:Open({ title = title, tone = tone, lines = lines, best = best, buttons = buttons })
end

local function moveRow(v, i)
    local r = v.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, v.list.content)
    r:SetHeight(22)
    r:SetPoint("LEFT")
    r:SetPoint("RIGHT")
    r.stripe = r:CreateTexture(nil, "BACKGROUND")
    r.stripe:SetAllPoints()
    r.stripe:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.035 or 0)
    r.num = Kit.Text(r, "small", UI.second, "RIGHT")
    r.num:SetPoint("LEFT", 0, 0)
    r.num:SetWidth(30)
    r.w = Kit.Text(r, "small", C.text, "LEFT")
    r.w:SetPoint("LEFT", 44, 0)
    r.w:SetWidth(80)
    r.b = Kit.Text(r, "small", C.text, "LEFT")
    r.b:SetPoint("LEFT", 132, 0)
    r.b:SetWidth(80)
    for k, x in pairs({ wb = 38, bb = 126 }) do
        local b = CreateFrame("Button", nil, r)
        b:SetPoint("TOPLEFT", x, -1)
        b:SetSize(84, 20)
        b:SetFrameLevel(r:GetFrameLevel())
        b.hl = b:CreateTexture(nil, "BACKGROUND")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.18)
        b.hl:Hide()
        local hot = b:CreateTexture(nil, "HIGHLIGHT")
        hot:SetAllPoints()
        hot:SetColorTexture(1, 1, 1, 0.06)
        local ply = (i - 1) * 2 + (k == "wb" and 1 or 2)
        b:SetScript("OnClick", function() lookAt(ply) end)
        r[k] = b
    end
    r:SetPoint("TOP", 0, -(i - 1) * 22)
    v.rows[i] = r
    return r
end

local function paintCard(f, s, c)
    f.name:SetText(paint(nameOf(s, c)))
    local boss = s.bot and c ~= myColour(s) and Chess.Boss(s.boss)
    if boss then
        f.face:SetTexture(boss.icon)
        f.face:Show()
        f.king:Hide()
    else
        f.face:Hide()
        fitPiece(f.king, PORTRAIT - 6, f)
        f.king:SetTexCoord(uiCoords(c .. "K"))
        f.king:Show()
    end
    local running = not s.over and s.st.turn == c
    local side = Addon.TrAs(c == "w" and "White" or "Black", "side")
    local mine = c == myColour(s)
    local sub = mine and not running and (Addon.Tr("You") .. "  ·  " .. side) or side
    if boss then sub = sub .. "  ·  " .. Addon.Tr("Level %d"):format(boss.level)
    elseif c ~= myColour(s) and s.foeRating then sub = sub .. "  ·  " .. s.foeRating end
    -- the side to move is never shown by colour alone: it gets the words as well as the gold edge
    if running then sub = sub .. "  ·  |cffffd133" .. Addon.Tr(s.paused and "Paused" or mine and "Your turn" or "Their turn") .. "|r" end
    f.sub:SetText(sub)
    local clock = s.mins > 0 and CLOCK_W or 0
    local subWidth = f.sub:GetStringWidth()
    local below = PORTRAIT + 16 + f.name:GetStringWidth() + 8 + subWidth > CARD_W - clock - 12
    if f.below ~= below then
        f.below = below
        f.sub:ClearAllPoints()
        if below then f.sub:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", PORTRAIT + 16, 7)
        else f.sub:SetPoint("LEFT", f.name, "RIGHT", 8, 0) end
    end
    Kit.EdgeColor(f, running and UI.gold or C.borderDim, 1)
    f.bar:SetShown(running)
    f.plate:SetColorTexture(UI.plate[1], UI.plate[2], UI.plate[3], running and 0.82 or 0.55)
    local shown = view.look and s.states and s.states[view.look] or s.st
    local took, score = captured(shown.b)
    local list = took[c]
    local foe = c == "w" and "b" or "w"
    local lead = score[c] - score[foe]
    local same, step = 8, 15
    local x0 = PORTRAIT + 16 + (below and subWidth + 8 or 0)
    local room = CARD_W - clock - x0 - 21 - 18 - (lead > 0 and 26 or 0)
    local need = 0
    for i = 2, #list do need = need + (list[i - 1]:sub(2, 2) == list[i]:sub(2, 2) and same or step) end
    if need > room and need > 0 then
        local k = room / need
        same, step = same * k, step * k
    end
    local x = x0
    for i, t in ipairs(f.took) do
        local p = list[i]
        if p then
            if i > 1 then x = x + (list[i - 1]:sub(2, 2) == p:sub(2, 2) and same or step) end
            fitPiece(t, 18, f)
            t:SetTexCoord(uiCoords(p))
            t:ClearAllPoints()
            t:SetPoint("BOTTOMLEFT", math.floor(x + 0.5), 4)
            t:Show()
        else
            t:Hide()
        end
    end
    f.plus:ClearAllPoints()
    f.plus:SetPoint("BOTTOMLEFT", (#list > 0 and math.floor(x + 0.5) + 22 or x0), 7)
    f.plus:SetText(lead > 0 and ("+" .. lead) or "")
    f.name:SetTextColor(running and 1 or 0.85, running and 1 or 0.86, running and 1 or 0.88)
    local low = false
    if s.mins > 0 then
        local left = clockLeft(s, c)
        f.clockQ = nil
        f.clock:SetText(clockText(left))
        f.pill:Show()
        low = running and left < 20 and not s.paused and f:IsVisible() and true or false
        if running and left < 20 then
            f.pill.fill:SetColorTexture(0.62, 0.12, 0.11, 1)
            Kit.EdgeColor(f.pill, C.bad, 1)
            f.clock:SetTextColor(1, 1, 1)
        elseif running then
            f.pill.fill:SetColorTexture(0.93, 0.93, 0.92, 1)
            Kit.EdgeColor(f.pill, C.white, 1)
            f.clock:SetTextColor(0.08, 0.08, 0.09)
        else
            f.pill.fill:SetColorTexture(0.15, 0.15, 0.17, 1)
            Kit.EdgeColor(f.pill, C.borderDim, 1)
            f.clock:SetTextColor(0.62, 0.63, 0.66)
        end
    else
        f.pill:Hide()
    end
    f.pill.hot:Pulse(low)
end

function paintView(clocksOnly)
    local v = view
    local s = v and (v.practice or v.session)
    if not s then return end
    if not clocksOnly then themeBoard() end
    -- the veil belongs to a paused game against the computer and to nothing else
    if v.paused and not (s == game and s.bot and s.paused and not s.over) then v:Resume(true) end
    local mine = pov(v, s)
    paintCard(v.top, s, mine == "w" and "b" or "w")
    paintCard(v.bottom, s, mine)
    Chess.SyncClock()
    if clocksOnly then return end
    local st = s.st
    local looked = v.look and s.states and s.states[v.look]
    if not looked then v.look = nil end
    local seen = looked or st
    local kingHot = inCheck(seen) and kingSquare(seen.b, seen.turn)
    local pre = {}
    if not looked then for _, q in ipairs(v.premoves or {}) do pre[q.from], pre[q.to] = true, true end end
    local pm = v.premoves and #v.premoves > 0
    local board = looked and looked.b or planned(s)
    local pieceSheet, pieceSize = sheetFor(SQUARE - 2, v.board)
    local lm = s.marks and s.marks[v.look or #(s.uci or {})]
    v.peek = nil
    if looked or not Games.Motion() then v.anim = nil end
    for sqi = 1, 64 do
        local cell = v.cells[sqi]
        local f, r = cellAt(mine, sqi)
        cell:ClearAllPoints()
        cell:SetPoint("BOTTOMLEFT", (f - 1) * SQUARE, (r - 1) * SQUARE)
        local light = (fileOf(sqi) + rankOf(sqi)) % 2 == 1
        local col = light and LIGHT or DARK
        cell.bg:SetVertexColor(col[1], col[2], col[3], 1)
        local fileCh = r == 1 and FILES:sub(fileOf(sqi), fileOf(sqi)) or ""
        local rankCh = f == 1 and tostring(rankOf(sqi)) or ""
        if cell.fileCh ~= fileCh then cell.fileCh = fileCh cell.file:SetText(fileCh) end
        if cell.rankCh ~= rankCh then cell.rankCh = rankCh cell.rank:SetText(rankCh) end
        local p = board[sqi]
        useSheet(cell.piece, pieceSheet)
        cell.piece:SetSize(pieceSize, pieceSize)
        if p and v.drag ~= sqi then
            cell.piece:SetTexCoord(pieceCoords(p))
            cell.piece:Show()
        else
            cell.piece:Hide()
        end
        local mark
        if pre[sqi] then mark = PREMOVE
        elseif v.sel == sqi and (not looked or v.practice) then mark = SELECT
        elseif kingHot == sqi then mark = UI.checkTint end
        if mark then cell.mark:SetVertexColor(mark[1], mark[2], mark[3], mark[4]); cell.mark:Show() else cell.mark:Hide() end
        cell.dot:Hide()
        local isLast = lm and (lm[1] == sqi or lm[2] == sqi)
        cell.last:SetShown(isLast and true or false)
        if isLast then cell.last:SetAlpha(lm[2] == sqi and LAST_ALPHA or LAST_ALPHA * .58) end
    end
    if kingHot then
        local g = v.checkGlow
        if g.at ~= kingHot then
            g.at = kingHot
            if g.SetParent then g:SetParent(v.cells[kingHot]) end
            g:SetDrawLayer("ARTWORK", 1)
            g:ClearAllPoints()
            g:SetPoint("CENTER", v.cells[kingHot], "CENTER", 0, 0)
        end
        g:Pulse(v:IsVisible() and true or false)
    else
        v.checkGlow:Pulse(false)
    end
    local a = v.anim
    if a then
        if not a.started then
            a.started, a.t = true, 0
            local f1, r1 = cellAt(mine, a.from)
            local f2, r2 = cellAt(mine, a.to)
            a.x1, a.y1, a.x2, a.y2 = (f1 - 0.5) * SQUARE, (r1 - 0.5) * SQUARE, (f2 - 0.5) * SQUARE, (r2 - 0.5) * SQUARE
            useSheet(v.mover, pieceSheet)
            v.mover:SetSize(pieceSize, pieceSize)
            v.mover:SetTexCoord(pieceCoords(a.p or "wP"))
            v.mover:ClearAllPoints()
            v.mover:SetPoint("CENTER", v.board, "BOTTOMLEFT", a.x1, a.y1)
            v.second:Hide()
            if a.rook or a.taken then
                local cf, cr = cellAt(mine, a.rook or a.gone)
                local dest = cellAt(mine, a.land or a.gone)
                a.slide, a.y, a.span = (cf - .5) * SQUARE, (cr - .5) * SQUARE, (dest - cf) * SQUARE
                useSheet(v.second, pieceSheet)
                v.second:SetSize(pieceSize, pieceSize)
                v.second:SetTexCoord(pieceCoords(a.taken or a.p:sub(1, 1) .. "R"))
                v.second:ClearAllPoints()
                v.second:SetPoint("CENTER", v.board, "BOTTOMLEFT", a.slide, a.y)
                v.second:SetAlpha(1)
                v.second:Show()
            end
            v.animFrame:SetScript("OnUpdate", function(_, el)
                if v.anim ~= a then v.animFrame:SetScript("OnUpdate", nil) return end
                a.t = a.t + el
                local u = Games.Motion() and math.min(1, a.t / (a.rook and .22 or .14)) or 1
                local k = u * u * (3 - 2 * u)
                local lift = a.p:sub(2) == "N" and math.sin(u * math.pi) * SQUARE * .24 or 0
                v.mover:ClearAllPoints()
                v.mover:SetPoint("CENTER", v.board, "BOTTOMLEFT", a.x1 + (a.x2 - a.x1) * k, a.y1 + (a.y2 - a.y1) * k + lift)
                if a.rook then
                    v.second:SetPoint("CENTER", v.board, "BOTTOMLEFT", a.slide + a.span * k, a.y)
                elseif a.taken then
                    local fade = math.max(0, 2 * u - 1)
                    v.second:SetAlpha(1 - fade)
                    v.second:SetSize(pieceSize * (1 - fade * .4), pieceSize * (1 - fade * .4))
                end
                if k >= 1 then
                    v.anim = nil
                    v.mover:Hide()
                    v.animFrame:SetScript("OnUpdate", nil)
                    paintView()
                    if a.kind and a.kind ~= "move" then
                        Games.Glint(v.cells[a.to].piece, a.kind == "check" and "fire" or "gold", SQUARE, a.kind == "promote", true)
                    end
                end
            end)
        end
        v.cells[a.to].piece:Hide()
        if a.land then v.cells[a.land].piece:Hide() end
        v.mover:Show()
    else
        v.mover:Hide()
        v.second:Hide()
        v.animFrame:SetScript("OnUpdate", nil)
    end
    for _, m in ipairs((not looked or v.practice) and v.moves or {}) do
        local cell = v.cells[m.to]
        local take = board[m.to] ~= nil or m.ep
        if take then
            cell.dot:SetSize(SQUARE - 2, SQUARE - 2)
            cell.dot:SetTexture(Games.Media .. "board-reticle", nil, nil, "TRILINEAR")
            cell.dot:SetVertexColor(.85, .18, .07, .98)
        else
            cell.dot:SetSize(SQUARE * 0.30, SQUARE * 0.30)
            cell.dot:SetTexture(UI.disc)
            cell.dot:SetVertexColor(.04, .09, .12, .55)
        end
        cell.dot.take = take and true or false
        cell.dot:Show()
    end
    local n = math.ceil(#st.moves / 2)
    local at = v.look or #st.moves
    for i = 1, n do
        local r = moveRow(v, i)
        r.num:SetText(i .. ".")
        r.w:SetText(st.moves[i * 2 - 1] or "")
        r.b:SetText(st.moves[i * 2] or "")
        r.wb:SetShown(st.moves[i * 2 - 1] ~= nil)
        r.bb:SetShown(st.moves[i * 2] ~= nil)
        r.wb.hl:SetShown(at == i * 2 - 1)
        r.bb.hl:SetShown(at == i * 2)
        r:Show()
    end
    for i = n + 1, #v.rows do v.rows[i]:Hide() end
    local row = v.rows[math.ceil(at / 2)]
    v.current:SetShown(row ~= nil and at > 0)
    if row and at > 0 then
        v.current:ClearAllPoints()
        v.current:SetPoint("LEFT", at % 2 == 1 and row.wb or row.bb, "LEFT")
    end
    v.empty:SetShown(n == 0)
    v.list:SetContentHeight(n * 22 + 4)
    if v.look then
        local row = math.ceil(math.max(1, v.look) / 2)
        local top, h = v.list:GetVerticalScroll(), v.list:GetHeight() or 0
        if (row - 1) * 22 < top or row * 22 > top + h then v.list:To((row - 1) * 22 - h / 2) end
    else
        v.list:To(math.max(0, n * 22 + 4 - (v.list:GetHeight() or 0)))
    end
    local total = #st.moves
    enable(v.nav[1], total > 0 and (v.look or total) > 0)
    enable(v.nav[2], total > 0 and (v.look or total) > 0)
    enable(v.nav[3], v.look ~= nil)
    enable(v.nav[4], v.look ~= nil)
    if v.promo then
        for _, b in ipairs(v.picker.buttons) do
            fitPiece(b.icon, SQUARE - 2, b)
            b.icon:SetTexCoord(pieceCoords((v.practice and seen.turn or myColour(s) or "w") .. b.t))
        end
        v.picker:Show()
    else
        v.picker:Hide()
    end
    local text
    if v.practice then
        local side = Addon.TrAs(seen.turn == "w" and "White" or "Black", "side")
        local note = side .. (kingHot and "  ·  " .. Addon.Tr("Check!") or "")
        if not looked and s.why then
            if s.why == "checkmate" then note = Addon.Tr(s.result == "w" and "White wins" or "Black wins") .. "  #"
            else note = Addon.Tr(WHY[s.why] or s.why) end
        end
        text = FDJ.Paint("quest", Addon.Tr("Practice")) .. "  ·  " .. note
    elseif s.over then
        if s.result == "d" then text = FDJ.Paint("quest", Addon.Tr("Draw")) .. "  ·  " .. Addon.Tr(WHY[s.why] or s.why)
        elseif s.why == "checkmate" then text = Addon.Tr("%s wins"):format(paint(nameOf(s, s.result))) .. "  #"
        else text = (Addon.Translated and Addon.Tr("%s wins"):format(paint(nameOf(s, s.result))) or paint(nameOf(s, s.result)) .. FDJ.Paint("quest", " wins")) .. "  ·  " .. Addon.Tr(s.why) end
    elseif s.paused then
        text = FDJ.Paint("quest", "Paused.") .. "  Press P or click the board to carry on."
    elseif s.drawOffer and not same(s.drawOffer, me()) then
        text = Addon.Tr("%s offers a draw."):format(paint(s.drawOffer))
    elseif s.drawOffer then
        text = "Draw offered."
    elseif s.declined and myTurn(s) then
        text = Addon.Tr("%s declines the draw."):format(paint(foeOf(s))) .. "  " .. FDJ.Paint("accent", Addon.Tr("Your move"))
    elseif myTurn(s) then
        text = inCheck(st) and FDJ.Paint("bad", "Check!") .. "  " .. FDJ.Paint("accent", "Your move") or FDJ.Paint("accent", "Your move")
    else
        text = (inCheck(st) and FDJ.Paint("bad", Addon.Tr("Check.")) .. "  " or "") .. Addon.Tr("%s is thinking…"):format(paint(nameOf(s, st.turn)))
            .. (pm and ("  " .. FDJ.Paint("dim", Addon.Tr(#v.premoves == 1 and "(1 premove)" or "(%d premoves)"):format(#v.premoves))) or "")
    end
    if looked and not s.over then
        text = FDJ.Paint("dim", Addon.Tr("Looking back at move %d.  "):format(math.ceil(math.max(1, v.look) / 2))) .. FDJ.Paint("accent", "Click the board to return")
    end
    v.status:SetText(text)
    v.practiceBtn:SetShown(s.over and true or false)
    v.practiceBtn:SetLabel(v.practice and "Back" or "Practice")
    if s.over then
        if not v.practice and v.resultFor ~= s then v.resultFor = s; showResult(v, s) end
    else
        v.resultFor = nil
        v.result:Close()
    end
    local playing = not s.over and myColour(s) ~= nil
    v.drawBtn:SetShown(playing)
    v.resignBtn:SetShown(playing)
    v.premoveBox:SetShown(playing)
    if v.premoveBox.Sync then v.premoveBox:Sync() end
    if playing then
        local offered = s.drawOffer and not same(s.drawOffer, me())
        v.drawBtn:SetLabel(offered and "Accept draw" or "Offer draw")
    end
    v.rematchBtn:SetShown(s.over and myColour(s) ~= nil)
    v.pauseBtn:SetShown(s.bot and not s.over and true or false)
    v.newBtn:SetShown(s.over)
    if s.over then
        v.rematchBtn:SetLabel(v.practice and "Retry" or "Rematch")
        v.newBtn:SetLabel(v.practice and "Undo" or "New game")
        enable(v.newBtn, not v.practice or (v.look or #v.practice.uci) > 0)
    end
    v.pauseBtn:SetLabel(s.paused and "Carry on" or "Pause")
    local row, need, widest = {}, 0, 0
    for _, b in ipairs({ v.drawBtn, v.resignBtn, v.pauseBtn, v.rematchBtn, v.newBtn }) do
        if b:IsShown() then
            b.want = math.ceil(math.max(b.reserve or 0, b.label:GetStringWidth())) + 16
            need, widest = need + b.want, math.max(widest, b.want)
            row[#row + 1] = b
        end
    end
    if #row == 3 and need > 240 then
        row[3] = nil
        need = need - v.pauseBtn.want
        v.pauseBtn:ClearAllPoints()
        v.pauseBtn:SetSize(math.max(96, v.pauseBtn.want), 26)
        v.pauseBtn:SetPoint("BOTTOMRIGHT", -18, 10)
    end
    local room, x = 252 - (#row - 1) * 6, v.px
    local equal = widest * #row <= room
    for i, b in ipairs(row) do
        local n = #row - i + 1
        local width = math.floor(equal and room / n or b.want + (room - need) / n)
        b:ClearAllPoints()
        b:SetSize(width, 28)
        b:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", x, v.actionY)
        room, need, x = room - width, need - b.want, x + width + 6
    end
    v.boardBtn:SetLabel(Addon.Tr("Board: %s"):format(Addon.Tr(Chess.BoardStyle()[2])))
    v.boardBtn:SetWidth(math.max(96, math.ceil(v.boardBtn.label:GetStringWidth()) + 20))
    local tools = v.tools
    if tools then
        if tools.pause then tools.pause:SetAlpha(s.bot and not s.over and 1 or 0.35) end
        tools:Sync()
    end
    if v.lastTurn ~= (s.over and "over" or st.turn) then
        v.lastTurn = s.over and "over" or st.turn
        Games.Notify("chess")
    end
end

function open(s)
    if not view then view = build() Games.Window(view, "chess") end
    view.session, view.practice, view.anim, view.pressed = s, nil, nil, nil
    s.view = view
    view.sel, view.moves, view.promo, view.premoves = nil, nil, nil, nil
    view.look, view.flip, view.bubble.token = nil, nil, nil
    view.bubble:Hide()
    paintView()
    view:Show()
end

local BOSSES = Games.ChessBosses or {}
local bossById = {}
for i, b in ipairs(BOSSES) do b.level = i bossById[b.id] = b end
Chess.Bosses = BOSSES
function Chess.Boss(id) return bossById[id] or BOSSES[1] end
local function bossName(b) return b.short or b.name end
Chess.BossName = bossName

local VALUE = { P = 1, N = 3, B = 3, R = 5, Q = 9, K = 0 }
local function material(b, c)
    local n = 0
    for i = 1, 64 do
        local p = b[i]
        if p and p:sub(1, 1) == c then n = n + VALUE[p:sub(2, 2)] end
    end
    return n
end

local function beaten()
    FojjiCoreDB.chessBeaten = FojjiCoreDB.chessBeaten or {}
    return FojjiCoreDB.chessBeaten
end
function Chess.Beaten(id) local e = beaten()[id] return e and e.w or 0 end
function Chess.Unlocked(i) return i <= 1 or (BOSSES[i - 1] and Chess.Beaten(BOSSES[i - 1].id) > 0) end
local function openBoss(id)
    local b = bossById[id]
    if b and Chess.Unlocked(b.level) then return b end
    local best = BOSSES[1]
    for i, x in ipairs(BOSSES) do if Chess.Unlocked(i) then best = x end end
    return best
end

local E
local function engine()
    if E then return E end
    E = { Clock = { ms = debugprofilestop, now = GetTime } }
    for _, load in ipairs(private.ChessEngine or {}) do load(E) end
    private.ChessEngine = nil
    return E
end

-- the frame the computer thinks on is made the first time it has a move to find, and is hidden
-- (so it costs nothing) whenever it isn't thinking
local brain
local think
local SLICE = 6
local function release()
    think = nil
    if brain then brain:Hide() end
end
function Chess.BotCancel()
    if think and think.search then think.search:abort() end
    release()
    if E and E.search then E.search:freeMemory() end
end
local MAX_SLICE = 3
local function paused(t)
    if InCombatLockdown and InCombatLockdown() then return true end
    if IsEncounterInProgress and IsEncounterInProgress() then return true end
    return not (t.s.view and t.s.view:IsVisible())
end
local function slice(t)
    local fps = GetFramerate and GetFramerate() or 60
    if not fps or fps < 1 then fps = 60 end
    return math.max(0.5, math.min(t.slice or SLICE, MAX_SLICE, 250 / fps))
end
local function holdTurn(t)
    local s = t.s
    t.at = math.max(t.at, GetTime() + 0.3)
    if s.bot and s.clockAt and s.clock and not s.autoFrozen then
        s.clock[s.st.turn] = clockLeft(s, s.st.turn)
        s.clockAt, s.autoFrozen = nil, true
        Chess.SyncClock()
    end
end
local function ponder()
    local t = think
    if not t or game ~= t.s or t.s.over then release() return end
    local s = t.s
    if paused(t) then
        holdTurn(t)
        return
    end
    if s.autoFrozen then
        s.autoFrozen = nil
        if s.mins > 0 and not s.paused then s.clockAt = GetTime() Chess.SyncClock() end
    end
    if t.search then
        local done, move, err = t.search:step(slice(t))
        if not done then return end
        if err and Addon.Report then Addon.Report(err) end
        if not move then
            local list = t.board:legalMoves()
            move = #list > 0 and list[math.random(#list)] or nil
        end
        t.uci = move and E.Board.MoveToUCI(move)
        t.search = nil
    end
    if GetTime() < t.at then return end
    release()
    local m = t.uci and findMove(t.s.st, t.uci)
    if not m then
        for i = 1, 64 do
            local p = t.s.st.b[i]
            if p and p:sub(1, 1) == t.s.st.turn then m = legal(t.s.st, i)[1] if m then break end end
        end
    end
    if m then play(t.s, m) end
end

function Chess.BotTurn(s)
    local boss = Chess.Boss(s.boss)
    local p = boss.params
    local e = engine()
    local board = e.Board.new()
    for _, u in ipairs(s.uci) do
        local m = board:uciToMove(u)
        if not m then break end
        board:makeMove(m)
    end
    local d = p.delay or { 0.6, 1.2 }
    local t = { s = s, board = board, slice = p.slice, at = GetTime() + d[1] + (d[2] - d[1]) * math.random() }
    local fromBook = (p.book or 0) > 0 and e.Book.Next(s.uci, p.book)
    if fromBook and board:uciToMove(fromBook) then
        t.uci = fromBook
    else
        local params = {}
        for k, v in pairs(p) do params[k] = v end
        params.rng = math.random
        e.search = e.search or e.Search.new()
        e.search:begin(board, params)
        t.search = e.search
    end
    think = t
    if not brain then
        brain = CreateFrame("Frame")
        brain:SetScript("OnUpdate", ponder)
        view:HookScript("OnHide", function()
            if think then holdTurn(think) brain:Hide() end
        end)
        view:HookScript("OnShow", function()
            if think then
                think.at = math.max(think.at, GetTime() + 0.3)
                brain:Show()
            end
        end)
    end
    if view:IsVisible() then brain:Show() else holdTurn(t) brain:Hide() end
end

local said = 0
function Chess.BotSays(s, what, chance)
    local boss = Chess.Boss(s.boss)
    local text
    if what == "intro" then text = boss.intro
    else
        local list = boss.quips and boss.quips[what]
        if not list or #list == 0 then return end
        local final = what == "win" or what == "lose" or what == "draw"
        if not final and (math.random() > (chance or 1) or GetTime() - said < 8) then return end
        text = list[math.random(#list)]
    end
    said = GetTime()
    s.quip, s.quipAt = text, GetTime()
    if s.view and Chess.ShowQuip then Chess.ShowQuip(s.view, s) end
end

function Chess.BotDone(s)
    Chess.BotCancel()
    local mine = myColour(s)
    if not mine then return end
    if s.result == mine then
        local e = beaten()[s.boss] or { w = 0 }
        e.w = e.w + 1
        e.t = e.t or time()
        beaten()[s.boss] = e
        s.firstWin = e.w == 1
        Chess.BotSays(s, "lose")
    elseif s.result == "d" then
        Chess.BotSays(s, "draw")
    else
        Chess.BotSays(s, "win")
    end
end

-- Freeze and Thaw do the real work of a pause: the clock stops, the computer stops thinking.
function Chess.Freeze(s)
    if not (s and s == game and s.bot and not s.over) or s.paused then return end
    if s.clockAt and s.clock then s.clock[s.st.turn] = clockLeft(s, s.st.turn) s.clockAt = nil end
    Chess.BotCancel()
    s.paused = true
    paintView()
end
function Chess.Thaw(s)
    if not (s and s.paused) then return end
    s.paused = nil
    if s ~= game or s.over then return end
    -- still waiting on combat, an encounter or a hidden board: the clock stays frozen until that ends
    if s.mins > 0 and not s.autoFrozen then s.clockAt = GetTime() end
    if s.st.turn ~= myColour(s) then Chess.BotTurn(s) end
    paintView()
end
-- Pause or carry on a game against the computer. With the board built this goes through the shared
-- pause veil, so the button, the P key, the header button and a click on the veil all agree.
function Chess.Pause()
    local s = game
    if not (s and s.bot and not s.over) then return end
    local v = s.view
    if v and v.TogglePause and v.session == s then
        if v.paused ~= (s.paused and true or false) then
            -- out of step (should not happen): put the game right, then let the veil follow
            if s.paused then Chess.Thaw(s) else Chess.Freeze(s) end
            paintView()
            return
        end
        v:TogglePause()
    elseif s.paused then
        Chess.Thaw(s)
    else
        Chess.Freeze(s)
    end
end

function Chess.PlayComputer(mins, colour, inc, bossId)
    if game and not game.over and not game.bot then FDJ.Print("Chess: finish the game you're in first.") return end
    if game then stop() end
    local boss = openBoss(bossId or (FojjiCoreDB.chess and FojjiCoreDB.chess.boss))
    local mine = colour == "r" and (math.random(2) == 1 and "w" or "b") or colour or "w"
    local foe = bossName(boss)
    local s = { id = "bot", mins = mins or 0, inc = inc or 0, bot = true, boss = boss.id, foe = foe,
        w = mine == "w" and me() or foe, b = mine == "w" and foe or me() }
    begin(s)
    Chess.BotSays(s, "intro")
    if mine == "b" then Chess.BotTurn(s) end
end

function Chess.Rematch()
    local s = game or (view and view.session)
    if not s or not s.over or not myColour(s) then return end
    local swap = myColour(s) == "w" and "b" or "w"
    if s.bot then
        Chess.PlayComputer(s.mins, swap, s.inc, s.boss)
    else
        Chess.Challenge(foeOf(s), s.mins, swap, s.inc)
    end
end

function Chess.Resign()
    local s = game
    if not s or s.over or not myColour(s) then return end
    tell(s, "R", s.id)
    finish(s, myColour(s) == "w" and "b" or "w", Addon.Tr("%s resigned"):format(short(me())))
end

function Chess.OfferDraw()
    local s = game
    if not s or s.over or not myColour(s) then return end
    if s.bot then
        if material(s.st.b, myColour(s) == "w" and "b" or "w") < material(s.st.b, myColour(s)) then
            finish(s, "d", "agreed")
        else
            s.declined = true
            paintView()
        end
        return
    end
    if s.drawOffer and not same(s.drawOffer, me()) then
        tell(s, "Y", s.id)
        finish(s, "d", "agreed")
        return
    end
    if s.drawOffer then return end
    s.drawOffer = me()
    tell(s, "O", s.id)
    paintView()
end

function Chess.PopupsOn() return not (FojjiCoreDB and FojjiCoreDB.chessPopups == false) end
function Chess.CombatHideOn() return not (FojjiCoreDB and FojjiCoreDB.chessCombatHide == false) end
function Chess.FlightButtonOn() return not (FojjiCoreDB and FojjiCoreDB.chessFlight == false) end

local AGAIN = 45
local lastAsked = {}

function Chess.Challenge(target, mins, colour, inc)
    target = target and target:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if target == "" or same(target, me()) then FDJ.Print("Chess: pick someone to challenge.") return end
    if game and not game.over and not game.bot then FDJ.Print(("Chess: finish your game with %s first."):format(short(game.foe or "?"))) return end
    if not inCircle(target) then FDJ.Print("Chess: you can only challenge guild or group members.") return end
    local wait = AGAIN - (GetTime() - (lastAsked[plain(target)] or -AGAIN))
    if wait > 0 then FDJ.Print(("Chess: %s said no. Try again in %d seconds."):format(short(target), math.ceil(wait))) return end
    for id in pairs(accepted) do accepted[id] = nil end
    if invite then send("X", invite.id, "WHISPER", invite.b) invite = nil end
    if game and not game.over and game.bot then Chess.End() end
    invite = { id = tostring(math.random(100000, 999999)), a = me(), b = target, mins = mins or 0, inc = inc or 0, colour = colour or "r", t = GetTime() }
    send("C", ("%s~%d~%s~%d"):format(invite.id, invite.mins, invite.colour, invite.inc), "WHISPER", target)
    local mine = invite
    C_Timer.After(CHALLENGE_TIME, function()
        if invite == mine then
            invite = nil
            FDJ.Print(Addon.Tr("Chess: %s didn't answer."):format(short(target)))
        end
    end)
end

local function clockName(mins, inc) return timeText(mins, inc) end

local incoming = {}
function Chess.Fighting() return Games.Fighting() end
local refreshIncoming
function Chess.Incoming() return incoming end

local function answer(key, yes)
    local c = incoming[key]
    if not c then return end
    incoming[key] = nil
    if yes and game and not game.over then
        FDJ.Print(Addon.Tr("Chess: you left your game with %s to play %s."):format(short(game.foe or "the computer"), short(c.from)))
        Chess.End()
    end
    send(yes and "A" or "D", c.id, "WHISPER", c.from)
    if yes then
        c.t = GetTime()
        Games.Duel.AwaitStart(accepted, c.id, c, function() send("A", c.id, "WHISPER", c.from) end)
    end
    if refreshIncoming then refreshIncoming() end
end
Chess.Answer = answer

local function askAccept(from, id, mins, colour, inc, received)
    if not (FDJ.Comm.GuildMember(from) or FDJ.Comm.InGroup(from)) then return end
    if not (mins and mins >= 0 and mins <= 180 and (inc or 0) >= 0 and (inc or 0) <= 60) then return end
    local key = plain(from)
    if incoming[key] and incoming[key].id == id then return end
    local c = { from = from, id = id, mins = mins, colour = colour, inc = inc, t = received or GetTime() }
    incoming[key] = c
    C_Timer.After(CHALLENGE_TIME - (GetTime() - c.t), function()
        if incoming[key] == c then incoming[key] = nil if refreshIncoming then refreshIncoming() end end
    end)
    local yours = colour == "w" and "black" or colour == "b" and "white" or "a random colour"
    Games.PrintChallenge(Addon.Tr("%s challenges you to chess (%s, you play %s)."):format(paint(from), Addon.Tr(clockName(mins, inc)), Addon.Tr(yours)))
    if refreshIncoming then refreshIncoming() end
    Chess.AutoPop()
end

function Chess.AutoPop()
    if FDJ.Quiet() then return end
    local open = (setup and setup:IsShown()) or (view and view:IsShown()) or (fly and fly:IsShown())
    if not (Chess.PopupsOn() or open) or not Chess.ShowChallenge then return end
    if Games.Fighting() then Games.AfterCombat(Chess.AutoPop) return end
    Chess.ShowChallenge()
end

FDJ:On("FDJ_COMM", function(kind, payload, who, channel, bulk, received)
    if kind ~= "CH" or type(payload) ~= "string" then return end
    local op, rest = payload:match("^(%a)~(.*)$")
    if not op then return end
    if op == "L" then
        if channel ~= "GUILD" or same(who, me()) then return end
        local r, g, w, d, l = rest:match("^(%d+)~(%d+)~(%d+)~(%d+)~(%d+)$")
        r, g = tonumber(r), tonumber(g)
        if not (r and g) or r < 100 or r > 4000 or g < 1 or g > 100000 then return end
        local k = Games.Slot(ratingStore().guild, who)
        if not k then return end
        local was = ratingStore().guild[k]
        local played = Games.Find(ratingStore().board, who)
        ratingStore().guild[k] = { r = r, g = g, w = tonumber(w), d = tonumber(d), l = tonumber(l), t = time(),
            full = Games.Fuller(was and was.full or (played and played.full), who) }
        if refreshBoard then refreshBoard() end
        return
    end
    if channel ~= "WHISPER" then return end
    if op == "C" then
        local id, mins, colour, inc = rest:match("^(%d+)~(%d+)~([wbr])~?(%d*)$")
        if id then askAccept(who, id, tonumber(mins), colour, tonumber(inc) or 0, received) end
        return
    elseif op == "X" then
        if accepted[rest] and same(who, accepted[rest].from) then accepted[rest] = nil end
        local key = plain(who)
        if incoming[key] and incoming[key].id == rest then
            incoming[key] = nil
            if refreshIncoming then refreshIncoming() end
        end
        return
    elseif (op == "A" or op == "D") and invite and rest == invite.id and same(who, invite.b) then
        local s = invite
        invite = nil
        if op == "D" then lastAsked[plain(who)] = GetTime() end
        if op == "A" and game and not game.over then
            send("E", s.id, "WHISPER", who)
            return
        end
        if op == "D" then
            FDJ.Print(Addon.Tr("Chess: %s declined."):format(short(who)))
            return
        end
        local mine = s.colour == "r" and (math.random(2) == 1 and "w" or "b") or s.colour
        local g = { id = s.id, mins = s.mins, inc = s.inc, w = mine == "w" and s.a or who, b = mine == "w" and who or s.a, foe = who }
        g.startedAt = GetTime()
        g.startText = ("%s~%s~%s~%d~%d"):format(g.id, Games.Wire(g.w), Games.Wire(g.b), g.mins, g.inc or 0)
        send("S", g.startText, "WHISPER", who)
        begin(g)
        return
    elseif op == "A" and Games.Duel.RepeatStart(game, rest, who) then
        send("S", game.startText, "WHISPER", who)
        if game.st.ply == 1 and game.opening then tell(game, "M", game.opening) end
        return
    elseif op == "S" then
        local id, w, b, mins, inc = rest:match("^(%d+)~([^~]+)~([^~]+)~(%d+)~?(%d*)$")
        if not id or (game and game.id == id) then return end
        if not (same(w, me()) or same(b, me())) then return end
        local offer = accepted[id]
        if not (offer and same(who, offer.from)) then return end
        if GetTime() - offer.t > 120 then accepted[id] = nil return end
        mins, inc = tonumber(mins), tonumber(inc) or 0
        if not (mins and mins == tonumber(offer.mins) and inc == (tonumber(offer.inc) or 0) and mins >= 0 and mins <= 180 and inc >= 0 and inc <= 60) then return end
        if not ((same(w, me()) and same(b, who)) or (same(b, me()) and same(w, who))) then return end
        if offer.colour == "w" and not same(w, who) then return end
        if offer.colour == "b" and not same(b, who) then return end
        accepted[id] = nil
        if game and not game.over then Chess.End() end
        begin({ id = id, w = w, b = b, mins = tonumber(mins), inc = tonumber(inc) or 0, foe = who })
        return
    end
    local s = game
    if not s or s.over then return end
    local id = rest:match("^(%d+)")
    if id ~= s.id or not same(who, foeOf(s)) then return end
    if op == "I" then
        local r, g = rest:match("^%d+~(%d+)~(%d+)$")
        s.foeRating, s.foeGames = tonumber(r), tonumber(g)
    elseif op == "M" then
        local ply, text, left = rest:match("^%d+~(%d+)~(%w+)~?(%d*)$")
        if tonumber(ply) ~= s.st.ply or s.st.turn == myColour(s) then return end
        local m = findMove(s.st, text)
        if m then
            local mover = s.st.turn
            play(s, m)
            if left ~= "" and s.clock and not s.over then
                local theirs, ours = tonumber(left) / 10, tonumber(s.clock[mover]) or 0
                s.clock[mover] = math.max(0, math.min(theirs, ours + 2))
                if s.view then paintView(true) end
            end
        end
    elseif op == "R" then
        finish(s, myColour(s), Addon.Tr("%s resigned"):format(short(who)))
    elseif op == "O" then
        if s.drawOffer and same(s.drawOffer, who) then return end
        s.drawOffer = who
        paintView()
        if Chess.SoundsOn() and PlaySound and view and view:IsVisible() then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081, "Master") end
    elseif op == "Y" then
        if s.drawOffer and same(s.drawOffer, me()) then finish(s, "d", "agreed") end
    elseif op == "F" then
        if s.mins > 0 then flag(s, myColour(s) == "w" and "b" or "w") end
    elseif op == "E" then
        if s.st.ply >= 2 then finish(s, myColour(s), Addon.TrAs("%s left", "gone"):format(short(who))) stop() return end
        stop()
        s.over, s.result, s.why = true, "d", Addon.TrAs("%s left", "gone"):format(short(who))
        FDJ.Print(Addon.Tr("Chess: %s ended the game."):format(short(who)))
        if s.view then paintView() end
    end
end)

function Chess.End()
    local s = game
    if not s then return end
    if not s.over and myColour(s) then
        tell(s, "E", s.id)
        if s.st and s.st.ply >= 2 and not s.bot then
            finish(s, myColour(s) == "w" and "b" or "w", "left")
            stop()
            return
        end
    end
    stop()
    s.over, s.result, s.why = true, "d", "called off"
    if s.view then paintView() end
end

FDJ:On("PLAYER_LOGOUT", function() if game and not game.over then Chess.End() end end)

local refreshSetup

local BOARD_ROW = 26
local board
local COLS = { { 6, 24, "RIGHT", "#" }, { 40, 150, "LEFT", "Player" }, { 192, 60, "RIGHT", "Rating" }, { 258, 46, "RIGHT", Addon.TrAs("Games", "played") }, { 310, 66, "RIGHT", "Vs you" } }

local function boardCol(parent, x, w, justify, size, color)
    local t = Kit.Text(parent, size or "small", color or C.text, justify)
    t:SetPoint("LEFT", x, 0)
    t:SetWidth(w)
    return t
end

local function boardRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(BOARD_ROW)
    r.stripe = r:CreateTexture(nil, "BACKGROUND")
    r.stripe:SetAllPoints()
    r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.hl:SetAllPoints()
    r.cells = {}
    for k, c in ipairs(COLS) do r.cells[k] = boardCol(r, c[1] - 1, c[2], c[3], k == 3 and "normal" or "small", k == 1 and UI.second or C.text) end
    return r
end

local function fillRow(r, i, e)
    r.stripe:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.035 or 0)
    r.hl:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], e.me and 0.16 or 0)
    local unrated = e.g == 0
    r.cells[1]:SetText(unrated and "–" or tostring(i))
    r.cells[2]:SetText(paint(e.name))
    r.cells[3]:SetText(unrated and FDJ.Paint("dim", tostring(e.r)) or tostring(e.r))
    r.cells[4]:SetText(tostring(e.g))
    r.cells[5]:SetText(e.me and "" or e.vs and ("%d / %d / %d"):format(e.vs.w or 0, e.vs.d or 0, e.vs.l or 0) or FDJ.Paint("dim", "–"))
end

local function pinMe()
    local p = board
    if not (p and p.myIndex) then if p then p.pin:Hide() end return end
    local top, h = p.list:GetVerticalScroll() or 0, p.list:GetHeight() or 0
    local y = (p.myIndex - 1) * BOARD_ROW
    p.pin:SetShown(y < top - 1 or y + BOARD_ROW > top + h + 1)
end

local function buildBoard(p)
    board = p
    local me_ = CreateFrame("Frame", nil, p)
    me_:SetPoint("TOPLEFT", 18, -14)
    me_:SetPoint("TOPRIGHT", -18, -14)
    me_:SetHeight(64)
    Kit.Fill(me_, C.field, 0.95)
    Kit.Edge(me_, C.borderDim)
    local bar = me_:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMLEFT", 1, 1)
    bar:SetWidth(3)
    Kit.Paint(bar, C.accent)
    p.icon = me_:CreateTexture(nil, "ARTWORK")
    p.icon:SetPoint("LEFT", 14, 0)
    p.label = Kit.Text(me_, "small", C.muted, "LEFT")
    p.label:SetPoint("TOPLEFT", 66, -14)
    p.label:SetText("YOUR RATING")
    p.record = Kit.Text(me_, "small", C.text, "LEFT")
    p.record:SetPoint("TOPLEFT", p.label, "BOTTOMLEFT", 0, -6)
    p.big = Kit.Text(me_, 30, C.white, "RIGHT")
    p.big:SetPoint("RIGHT", -16, 0)
    p.rank = Kit.Text(me_, "small", C.muted, "RIGHT")
    p.rank:SetPoint("RIGHT", p.big, "LEFT", -12, -2)

    p.guild = Kit.Text(p, "small", C.muted, "LEFT")
    p.guild:SetPoint("TOPLEFT", me_, "BOTTOMLEFT", 0, -16)
    p.guild:SetWidth(384)
    p.guild:SetWordWrap(false)
    local head = CreateFrame("Frame", nil, p)
    head:SetPoint("TOPLEFT", me_, "BOTTOMLEFT", 0, -34)
    head:SetPoint("TOPRIGHT", me_, "BOTTOMRIGHT", 0, -34)
    head:SetHeight(20)
    for _, c in ipairs(COLS) do boardCol(head, c[1], c[2], c[3], 11, UI.second):SetText(c[4]:upper()) end
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    box:SetPoint("BOTTOMRIGHT", -18, 46)
    Kit.Fill(box, C.field, 0.6)
    Kit.Edge(box, C.borderDim)
    p.list = Kit.Scroller(box)
    p.list:SetPoint("TOPLEFT", 1, -1)
    p.list:SetPoint("BOTTOMRIGHT", -1, 1)
    p.list:HookScript("OnVerticalScroll", pinMe)
    p.list:HookScript("OnSizeChanged", pinMe)
    p.rows = {}
    p.make = function(i)
        local r = boardRow(p.list.content)
        r:SetPoint("LEFT")
        r:SetPoint("RIGHT", p.list, "RIGHT")
        r:SetPoint("TOP", 0, -(i - 1) * BOARD_ROW)
        return r
    end
    local pin = boardRow(box)
    pin:SetPoint("BOTTOMLEFT", 1, 1)
    pin:SetPoint("BOTTOMRIGHT", -1, 1)
    pin:SetFrameLevel(p.list:GetFrameLevel() + 5)
    local under = pin:CreateTexture(nil, "BACKGROUND", nil, -1)
    under:SetAllPoints()
    Kit.Paint(under, C.frame, 0.98)
    local line = pin:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    Addon.UIKit.PixelLine(line)
    Kit.Paint(line, C.accent, 0.6)
    pin:Hide()
    p.pin = pin
    p.empty = Kit.Text(box, "small", UI.second, "CENTER")
    p.empty:SetPoint("CENTER")
    p.empty:SetWidth(320)
    p.empty:SetWordWrap(true)
    p.note = Kit.Text(p, 11, UI.second, "LEFT")
    p.note:SetPoint("BOTTOMLEFT", 18, 20)
    p.note:SetWidth(384)
    p.note:SetWordWrap(true)
    p.note:SetText("Everyone starts at 1000. Only games against other players count.")
    p:SetScript("OnShow", function() refreshBoard() end)
end

function refreshBoard()
    local p = board
    if not (p and p:IsVisible()) then return end
    local mine = myRating()
    local myName = plain(me()) or "?"
    fitIcon(p.icon, 2, 40, p)
    p.big:SetText(tostring(mine.r))
    p.record:SetText(mine.g > 0 and Addon.Tr("%d games  ·  %s %d  %s %d  %s %d"):format(mine.g, FDJ.Paint("good", "W"), mine.w, FDJ.Paint("dim", "D"), mine.d, FDJ.Paint("bad", "L"), mine.l) or FDJ.Paint("dim", "No rated games yet"))
    local guildName = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    local roster = guildName and Games.Roster() or { full = {}, firsts = {} }
    local store = ratingStore()
    local list = { { name = Games.Name(me()) or "?", r = mine.r, g = mine.g, me = true } }
    local seen = { [myName] = true }
    for name, e in pairs(store.guild) do
        if Games.InRoster(roster, name) and not seen[name] then
            seen[name] = true
            list[#list + 1] = { name = e.full or name, r = e.r, g = e.g, vs = store.board[name] }
        end
    end
    for name, e in pairs(store.board) do
        if Games.InRoster(roster, name) and not seen[name] then
            seen[name] = true
            list[#list + 1] = { name = e.full or name, r = e.r or START_ELO, g = e.g or 0, vs = e }
        end
    end
    table.sort(list, function(a, b)
        if (a.g > 0) ~= (b.g > 0) then return a.g > 0 end
        if a.r ~= b.r then return a.r > b.r end
        return a.name < b.name
    end)
    p.myIndex = nil
    for i, e in ipairs(list) do
        local r = p.rows[i] or p.make(i)
        p.rows[i] = r
        fillRow(r, i, e)
        r:Show()
        if e.me then p.myIndex = i fillRow(p.pin, i, e) end
    end
    for i = #list + 1, #p.rows do p.rows[i]:Hide() end
    p.list:SetContentHeight(#list * BOARD_ROW + 2)
    local ranked = mine.g > 0 and p.myIndex
    p.rank:SetText(ranked and guildName and Addon.Tr("#%d in the guild"):format(p.myIndex) or "")
    p.guild:SetText(guildName and ("GUILD LEADERBOARD  ·  " .. guildName:upper()) or "GUILD LEADERBOARD")
    if not guildName then
        p.empty:SetText("Join a guild to see its leaderboard.")
    else
        p.empty:SetText(#list <= 1 and "No one else in your guild has a rating yet." or "")
    end
    pinMe()
end

local function prefs()
    FojjiCoreDB.chess = FojjiCoreDB.chess or { mode = "player", mins = 5, inc = 0, colour = "r" }
    local P = FojjiCoreDB.chess
    P.boss = bossById[P.boss] and P.boss or BOSSES[1] and BOSSES[1].id
    P.botMins, P.botInc = P.botMins or 0, P.botInc or 0
    return P
end

local function tile(parent, w, h, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.fill = b:CreateTexture(nil, "BACKGROUND")
    b.fill:SetAllPoints()
    b.edges = Kit.Edge(b, C.borderDim)
    b.label = Kit.Text(b, "large", C.text, "CENTER")
    b.label:SetPoint("CENTER")
    function b:Paint()
        local on, hot = self.on, self.hot
        if on then
            self.fill:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], hot and 0.36 or 0.26)
            Kit.EdgeColor(self, C.accent, 1)
            self.label:SetTextColor(1, 1, 1)
        else
            local c = hot and C.fieldHover or C.field
            self.fill:SetColorTexture(c[1], c[2], c[3], 0.95)
            Kit.EdgeColor(self, hot and C.border or C.borderDim, 1)
            self.label:SetTextColor(C.text[1], C.text[2], C.text[3])
        end
        if self.sub then self.sub:SetTextColor(on and 1 or C.muted[1], on and 1 or C.muted[2], on and 1 or C.muted[3]) end
    end
    function b:Select(on) self.on = on and true or nil self:Paint() end
    b:SetScript("OnEnter", function(self) self.hot = true self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hot = nil self:Paint() end)
    b:SetScript("OnClick", function(self) if onClick then onClick(self) end end)
    b:Paint()
    return b
end

local function heading(parent, text, y)
    local t = Kit.Text(parent, "small", C.accent, "LEFT")
    t:SetPoint("TOPLEFT", 18, y)
    t:SetText(Addon.Tr(text):upper())
    return t
end

local function colourTiles(win, page, y, h)
    local P = prefs()
    local list = {}
    h = h or 62
    local size = h >= 80 and 46 or 36
    for i, def in ipairs({ { "w", Addon.TrAs("White", "side") }, { "r", "Random" }, { "b", Addon.TrAs("Black", "side") } }) do
        local b = tile(page, 124, h, function() P.colour = def[1] refreshSetup() end)
        b:SetPoint("TOPLEFT", 18 + (i - 1) * 130, y)
        b.label:ClearAllPoints()
        b.label:SetPoint("BOTTOM", 0, 8)
        Kit.SetFont(b.label, "small")
        b.label:SetText(def[2])
        local t = b:CreateTexture(nil, "ARTWORK")
        t:SetSize(size + 4, size + 4)
        t:SetPoint("CENTER", b, "TOP", 0, -(h - 22) / 2)
        t:SetTexCoord((i - 1) / 4, i / 4, 0, 1)
        win.fits[#win.fits + 1] = function()
            local big = pixelsPerUnit(page) * (size + 4) > 64
            t:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\chess-sides-" .. (big and 128 or 64))
        end
        b.key = def[1]
        list[i] = b
        win.colours[#win.colours + 1] = b
    end
    return list
end

function UI.bossPips(boss) return math.max(1, math.min(5, boss.pips or math.ceil((boss.level or 1) * 5 / math.max(1, #BOSSES)))) end
Chess.BossPips = UI.bossPips
-- five small squares, the first n filled gold: how hard an opponent is, readable at a glance
function UI.pipRow(parent, size, gap)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(5 * size + 4 * gap, size)
    row.pips = {}
    for i = 1, 5 do
        local t = row:CreateTexture(nil, "ARTWORK")
        t:SetSize(size, size)
        t:SetPoint("LEFT", (i - 1) * (size + gap), 0)
        row.pips[i] = t
    end
    function row:Set(n)
        if self.n == n then return end
        self.n = n
        for i, t in ipairs(self.pips) do
            if i <= n then t:SetColorTexture(UI.gold[1], UI.gold[2], UI.gold[3], 1) else t:SetColorTexture(1, 1, 1, 0.16) end
        end
    end
    return row
end
local BOT_TIMES = { { 0, 0, "No clock" }, { 5, 0 }, { 10, 5 }, { 15, 10 } }

local function buildSingle(win, f)
    local P = prefs()
    heading(f, "Choose your opponent", -14)
    f.count = Kit.Text(f, "small", C.muted, "RIGHT")
    f.count:SetPoint("TOPRIGHT", -18, -14)
    f.bosses = {}
    for i, boss in ipairs(BOSSES) do
        local b = tile(f, 90, 76, function() if Chess.Unlocked(i) then P.boss = boss.id refreshSetup() end end)
        b:SetPoint("TOPLEFT", 18 + (i - 1) % 4 * 98, -32 - math.floor((i - 1) / 4) * 82)
        b.label:ClearAllPoints()
        b.label:SetPoint("BOTTOM", 0, 7)
        Kit.SetFont(b.label, "small")
        b.label:SetText(bossName(boss))
        b.label:SetPoint("BOTTOM", 0, 5)
        b.face = b:CreateTexture(nil, "ARTWORK")
        b.face:SetSize(38, 38)
        b.face:SetPoint("TOP", 0, -6)
        b.face:SetTexture(boss.icon)
        b.face:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        b.pips = UI.pipRow(b, 6, 3)
        b.pips:SetPoint("TOP", 0, -48)
        b.pips:Set(UI.bossPips(boss))
        b.level = Kit.Text(b, 11, UI.second, "LEFT")
        b.level:SetPoint("TOPLEFT", 6, -5)
        b.level:SetText(tostring(i))
        b.check = Kit.Glyph(b, "fc:icon-check", 14, C.good, "OVERLAY")
        b.check:SetPoint("TOPRIGHT", -4, -4)
        b:HookScript("OnEnter", function(self)
            if not self.locked then return end
            self.hot = nil
            self:Paint()
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(Addon.Tr("Beat %s to unlock"):format(bossName(BOSSES[i - 1])), 1, 1, 1)
            GameTooltip:AddLine(Addon.TrText("Est. " .. boss.target .. "  ·  " .. UI.difficulty[UI.bossPips(boss)] .. ". " .. (boss.flavour or "")), 0.78, 0.80, 0.84, true)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", function() GameTooltip:Hide() end)
        b.boss = boss
        f.bosses[i] = b
    end
    f.name = Kit.Text(f, "large", C.white, "LEFT")
    f.name:SetPoint("TOPLEFT", 18, -290)
    f.where = Kit.Text(f, "small", UI.second, "RIGHT")
    f.where:SetPoint("TOPRIGHT", -18, -292)
    -- how hard, in pips and a word; then one plain line about how this opponent plays; then its greeting
    f.pips = UI.pipRow(f, 9, 4)
    f.pips:SetPoint("TOPLEFT", 18, -315)
    f.hard = Kit.Text(f, "small", C.white, "LEFT")
    f.hard:SetPoint("LEFT", f.pips, "RIGHT", 8, 0)
    f.record = Kit.Text(f, "small", UI.second, "RIGHT")
    f.record:SetPoint("TOPRIGHT", -18, -313)
    f.flavour = Kit.Text(f, "small", C.text, "LEFT")
    f.flavour:SetPoint("TOPLEFT", 18, -333)
    f.flavour:SetWidth(384)
    f.quote = Kit.Text(f, "small", C.quest, "LEFT")
    f.quote:SetPoint("TOPLEFT", 18, -353)
    f.quote:SetWidth(384)
    f.quote:SetWordWrap(true)

    heading(f, "Clock", -396)
    f.times = {}
    for i, t in ipairs(BOT_TIMES) do
        local b = tile(f, 90, 34, function() P.botMins, P.botInc = t[1], t[2] refreshSetup() end)
        b:SetPoint("TOPLEFT", 18 + (i - 1) * 98, -414)
        Kit.SetFont(b.label, "normal")
        b.label:SetText(t[3] or (t[1] .. " + " .. t[2]))
        b.mins, b.inc = t[1], t[2]
        f.times[i] = b
    end
    heading(f, "Your colour", -466)
    colourTiles(win, f, -484, 80)
    f.go = Kit.Button(f, "", 384, 36, function()
        Chess.PlayComputer(P.botMins, P.colour, P.botInc, P.boss)
        win:Hide()
    end, "primary")
    f.go:SetPoint("BOTTOM", 0, 16)
end

local function quickPicks()
    local list, seen = {}, { [plain(me()) or ""] = true }
    local function add(n, full)
        local k = n and plain(n)
        if k and k ~= "" and not seen[k] then seen[k] = true list[#list + 1] = full or short(n) end
    end
    local recent = {}
    for n, e in pairs(ratingStore().board) do recent[#recent + 1] = { n = n, full = e.full, t = e.seen or 0 } end
    table.sort(recent, function(a, b) return a.t > b.t end)
    for _, r in ipairs(recent) do add(r.n, r.full) end
    return list
end

local function buildMulti(win, f)
    local P = prefs()
    heading(f, "Opponent", -14)
    f.target = Games.NameBox(f, 384, 34, "Player name", nil, nil, quickPicks)
    f.target:SetPoint("TOPLEFT", 18, -32)
    f.target:HookScript("OnTextChanged", function() refreshSetup() end)

    heading(f, "Time control", -88)
    local speeds = {}
    for _, group in ipairs(TIME) do speeds[#speeds + 1] = { group[1], group[1] } end
    speeds[#speeds + 1] = { "Casual", "Casual" }
    f.speed = Kit.Segmented(f, speeds, function(k)
        f.speedKey = k
        local cur = timeKind(P.mins, P.inc)
        if (k == "Casual") ~= (P.mins == 0) or (k ~= "Casual" and cur ~= k) then
            if k == "Casual" then P.mins, P.inc = 0, 0
            else
                for _, group in ipairs(TIME) do if group[1] == k then P.mins, P.inc = group[2][1], group[2][2] end end
            end
        end
        refreshSetup()
    end)
    f.speed:SetSize(384, 30)
    f.speed:SetPoint("TOPLEFT", 18, -106)
    if f.speed.Layout then f.speed:Layout() end
    f.times = {}
    for i = 1, 4 do
        local b = tile(f, 90, 44, function(self) P.mins, P.inc = self.mins, self.inc refreshSetup() end)
        b:SetPoint("TOPLEFT", 18 + (i - 1) * 98, -144)
        Kit.SetFont(b.label, "large")
        f.times[i] = b
    end

    heading(f, "Your colour", -212)
    colourTiles(win, f, -230, 80)

    local card = CreateFrame("Frame", nil, f)
    card:SetPoint("TOPLEFT", 18, -334)
    card:SetPoint("BOTTOMRIGHT", -18, 70)
    Kit.Fill(card, C.field, 0.95)
    Kit.Edge(card, C.borderDim)
    local art = card:CreateTexture(nil, "BACKGROUND", nil, 2)
    art:SetPoint("TOPLEFT", 1, -1)
    art:SetPoint("TOPRIGHT", -1, -1)
    art:SetHeight(135)
    art:SetTexture(Games.Media .. "cover-chess", nil, nil, "TRILINEAR")
    art:SetTexCoord(0, 1, .12, .82)
    art:SetAlpha(.60)
    local fade = Kit.Gradient(card, "VERTICAL", C.field, 1, 0, "BACKGROUND", 3)
    fade:SetPoint("BOTTOMLEFT", art)
    fade:SetPoint("BOTTOMRIGHT", art)
    fade:SetHeight(94)
    local function seat(x)
        local s = { face = Games.Stage.Tiles(card, 1, 1, 78, 0) }
        s.face:SetPoint("TOP", card, "TOP", x, -20)
        s.name = Kit.Text(card, 14, C.white, "CENTER")
        s.name:SetPoint("TOP", s.face, "BOTTOM", 0, -9)
        s.rating = Kit.Text(card, 24, C.white, "CENTER")
        s.rating:SetPoint("TOP", s.face, "BOTTOM", 0, -30)
        return s
    end
    f.me, f.them = seat(-104), seat(104)
    f.rival = f.them.face.tiles[1]:CreateTexture(nil, "ARTWORK")
    f.rival:SetPoint("CENTER")
    f.rival:SetAlpha(.66)
    f.versus = Kit.Text(card, 22, UI.gold, "CENTER")
    f.versus:SetPoint("TOP", 0, -46)
    f.versus:SetShadowColor(0, 0, 0, .95)
    f.versus:SetShadowOffset(1, -2)
    f.versus:SetText("vs")
    f.record = Kit.Text(card, 12, C.text, "CENTER")
    f.record:SetPoint("BOTTOM", 0, 36)
    f.terms = Kit.Text(card, 12, C.muted, "CENTER")
    f.terms:SetPoint("BOTTOM", 0, 16)

    f.go = Kit.Button(f, "", 384, 38, function()
        local name = f.target:GetText()
        if (name or ""):gsub("%s", "") == "" then f.target:SetFocus() return end
        Chess.Challenge(name, P.mins, P.colour, P.inc)
        win:Hide()
    end, "primary")
    f.go:SetPoint("BOTTOM", 0, 16)
end

local function buildSetup()
    local win = Kit.Window("FojjiCoreChessStart", "Chess", 420, 700)
    win:SetFrameStrata("DIALOG")
    win.backBtn = Kit.Button(win.head, "Back to game", 104, 22, function()
        if game and view then
            win:Hide()
            view.session = game
            paintView()
            view:Show()
        end
    end, "primary")
    local tools = Games.HeaderTools(win, {
        help = {
            "Beat each boss to unlock the next.",
            "Or challenge a friend and play for rating.",
        },
        sound = { On = Chess.SoundsOn, Set = Chess.SetSounds },
    })
    win.backBtn:SetPoint("RIGHT", tools.list[#tools.list] or win.close, "LEFT", -8, 0)
    win.backBtn:Hide()
    win.fits, win.colours = {}, {}
    local pages = {}
    for _, k in ipairs({ "single", "multi", "board" }) do
        local f = CreateFrame("Frame", nil, win)
        f:SetPoint("TOPLEFT", 0, -74)
        f:SetPoint("BOTTOMRIGHT")
        f:Hide()
        pages[k] = f
    end
    win.single, win.multi = pages.single, pages.multi
    buildSingle(win, pages.single)
    buildMulti(win, pages.multi)
    buildBoard(pages.board)
    win.target = pages.multi.target
    win.tabs = Kit.Tabs(win, { { "single", "Single player" }, { "multi", "Multiplayer" }, { "board", "Guild leaderboard" } }, function(key)
        for k, f in pairs(pages) do f:SetShown(k == key) end
        prefs().tab = key
        if key == "board" then refreshBoard() end
    end)
    win.tabs.first:SetPoint("TOPLEFT", win, "TOPLEFT", Kit.TabX(), -38)
    local rule = win:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -70)
    rule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)
    win.rule = rule
    local P = prefs()
    win.tabs:Select(pages[P.tab] and P.tab or (P.mode == "bot" and "single" or "multi"))
    return win
end

function refreshSetup()
    local f = setup
    if not f then return end
    local P = prefs()
    f.backBtn:SetShown(game ~= nil and not game.over and view ~= nil)
    for _, fit in ipairs(f.fits) do fit() end
    for _, b in ipairs(f.colours) do b:Select(b.key == P.colour) end
    local sp = f.single
    local wins = 0
    P.boss = openBoss(P.boss).id
    for i, b in ipairs(sp.bosses) do
        local n = Chess.Beaten(b.boss.id)
        if n > 0 then wins = wins + 1 end
        local locked = not Chess.Unlocked(i)
        b.locked = locked
        b.check:SetShown(n > 0)
        b.face:SetDesaturated(locked)
        b.face:SetAlpha(locked and .48 or 1)
        b.label:SetAlpha(locked and .68 or 1)
        b.level:SetAlpha(locked and .70 or 1)
        b.pips:SetAlpha(locked and .70 or 1)
        b:Select(b.boss.id == P.boss)
    end
    sp.count:SetText(Addon.Tr("%d / %d defeated"):format(wins, #BOSSES))
    local boss = Chess.Boss(P.boss)
    sp.name:SetText(boss.name)
    sp.where:SetText(("Level %d  ·  Est. %d  ·  %s"):format(boss.level, boss.target, boss.where))
    sp.quote:SetText("\"" .. boss.intro .. "\"")
    sp.pips:Set(UI.bossPips(boss))
    sp.hard:SetText(UI.difficulty[UI.bossPips(boss)] or "")
    sp.flavour:SetText(boss.flavour or "")
    local n = Chess.Beaten(boss.id)
    sp.record:SetText(n > 0 and FDJ.Paint("good", n == 1 and "Defeated once" or Addon.Tr("Defeated %d times"):format(n)) or "Not defeated yet")
    for _, b in ipairs(sp.times) do b:Select(b.mins == P.botMins and b.inc == P.botInc) end
    sp.go:SetLabel(Addon.Tr("Fight %s"):format(bossName(boss)))
    local mp = f.multi
    local kind = P.mins > 0 and timeKind(P.mins, P.inc) or "Casual"
    if mp.speed.value ~= kind then mp.speed.value = kind if mp.speed.Paint then mp.speed:Paint() end end
    local options = {}
    if kind == "Casual" then options = { { 0, 0 } }
    else for _, group in ipairs(TIME) do if group[1] == kind then for i = 2, #group do options[#options + 1] = group[i] end end end end
    for i, b in ipairs(mp.times) do
        local o = options[i]
        if o then
            b.mins, b.inc = o[1], o[2]
            b.label:SetText(o[1] > 0 and (o[1] .. " + " .. o[2]) or "No clock")
            b:Select(o[1] == P.mins and o[2] == (P.inc or 0))
            b:Show()
        else
            b:Hide()
        end
    end
    local name = Games.Name((mp.target:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")) or ""
    mp.go:SetLabel(name ~= "" and Addon.Tr("Challenge %s"):format(name) or "Challenge")
    local colour = P.colour == "w" and "you play White" or P.colour == "b" and "you play Black" or "random colours"
    mp.terms:SetText(timeText(P.mins, P.inc) .. "  ·  " .. colour .. "  ·  rated")
    local store = ratingStore()
    local k = name ~= "" and plain(name)
    local vs = k and Games.Find(store.board, name)
    local seen = k and (Games.Find(store.guild, name) or vs)
    local Stage = Games.Stage
    mp.me.face:Fill({ { name = me() } })
    Stage.Fit(mp.me.name, paint(me()), 14, 166, 9)
    mp.me.rating:SetText(tostring(myRating().r))
    mp.them.face:Fill(k and { { name = name } } or {})
    if not k then
        fitPiece(mp.rival, 54, mp.them.face)
        mp.rival:SetTexCoord(uiCoords(P.colour == "w" and "bK" or P.colour == "b" and "wK" or "wN"))
    end
    mp.rival:SetShown(not k)
    Stage.Fit(mp.them.name, k and paint(name) or "", 14, 166, 9)
    mp.them.rating:SetText(seen and seen.r and tostring(seen.r) or FDJ.Paint("dim", "?"))
    mp.record:SetText(vs and Addon.Tr("%d won  ·  %d drawn  ·  %d lost"):format(vs.w or 0, vs.d or 0, vs.l or 0) or "")
end

local function fillFromTarget()
    if not (setup and setup:IsShown()) or setup.target:HasFocus() then return end
    if UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
        setup.target:SetText(Games.UnitFullName("target") or "")
        refreshSetup()
    end
end

-- the combat watcher lives in Games.lua now; Chess only listens for a new target while its setup is open
local targetWatch
table.insert(Games.onRewatch, function()
    if setup and setup:IsShown() then
        if not targetWatch then
            targetWatch = CreateFrame("Frame")
            targetWatch:SetScript("OnEvent", function() fillFromTarget() end)
        end
        targetWatch:RegisterEvent("PLAYER_TARGET_CHANGED")
    elseif targetWatch then
        targetWatch:UnregisterEvent("PLAYER_TARGET_CHANGED")
    end
end)
function Chess.Watch(frame) Games.Watch(frame) end
function Chess.Rewatch() Games.Rewatch() end
-- the games menu tells Chess about its flight card, so challenge popups know a games window is open
function Chess._card(b) fly = b end

local pop
local function buildPop()
    local f = CreateFrame("Frame", "FojjiCoreChessChallenge", UIParent)
    f:SetSize(360, 86)
    f:SetPoint("TOP", UIParent, "TOP", 0, -150)
    f:SetFrameStrata("DIALOG")
    Addon.FreeWindow(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local a, _, b, x, y = self:GetPoint(1)
        FojjiCoreDB.chessPopPos = { a, b, x, y }
    end)
    local p = FojjiCoreDB.chessPopPos
    if p and p[1] then f:ClearAllPoints() f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
    Kit.Fill(f, C.frame, 0.97)
    f.edges = Kit.Edge(f, C.accent, 0.8)
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 1, -1)
    line:SetPoint("TOPRIGHT", -1, -1)
    line:SetHeight(2)
    Kit.Paint(line, C.accent)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("LEFT", 14, 2)
    f.who = Kit.Text(f, "normal", C.white, "LEFT")
    f.who:SetPoint("TOPLEFT", 64, -16)
    f.who:SetPoint("RIGHT", f, "RIGHT", -32, 0)
    f.what = Kit.Text(f, "small", C.muted, "LEFT")
    f.what:SetPoint("TOPLEFT", f.who, "BOTTOMLEFT", 0, -5)
    f.what:SetPoint("RIGHT", f, "RIGHT", -32, 0)
    f.yes = Kit.Button(f, "Accept", 90, 24, function() local k = f.key f:Hide() answer(k, true) end, "primary")
    f.yes:SetPoint("BOTTOMRIGHT", -12, 10)
    f.no = Kit.Button(f, "Decline", 90, 24, function() answer(f.key, false) end)
    f.no:SetPoint("RIGHT", f.yes, "LEFT", -6, 0)
    f.timer = f:CreateTexture(nil, "ARTWORK")
    f.timer:SetPoint("BOTTOMLEFT", 1, 1)
    f.timer:SetHeight(2)
    Kit.Paint(f.timer, C.accent)
    local x = CreateFrame("Button", nil, f)
    x:SetSize(20, 20)
    x:SetPoint("TOPRIGHT", -4, -6)
    x.icon = x:CreateTexture(nil, "ARTWORK")
    x.icon:SetSize(12, 12)
    x.icon:SetPoint("CENTER")
    x.icon:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\close-cross")
    x.icon:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
    x:SetScript("OnEnter", function(self) self.icon:SetVertexColor(1, 1, 1) end)
    x:SetScript("OnLeave", function(self) self.icon:SetVertexColor(C.muted[1], C.muted[2], C.muted[3]) end)
    x:SetScript("OnClick", function() f:Hide() end)
    f:SetScript("OnUpdate", function(self)
        local c = self.key and incoming[self.key]
        if not c then return end
        local left = math.max(0, 1 - (GetTime() - c.t) / CHALLENGE_TIME)
        self.timer:SetWidth(math.max(1, (self:GetWidth() - 2) * left))
    end)
    f:Hide()
    if Games.Window then Games.Window(f) end
    return f
end

local function waiting()
    local key, c
    for k, v in pairs(incoming) do if not c or v.t < c.t then key, c = k, v end end
    return key, c
end

local function showPop(force)
    if not force and Chess.Fighting() then return end
    local key, c = waiting()
    if not c or GetTime() - c.t >= CHALLENGE_TIME then return end
    pop = pop or buildPop()
    themeBoard()
    pop.key = key
    fitIcon(pop.icon, 0, 40, pop)
    pop.who:SetText(Addon.Tr("%s challenges you to chess"):format(paint(c.from)))
    local yours = c.colour == "w" and "you're Black" or c.colour == "b" and "you're White" or "random colours"
    pop.what:SetText(("%s  ·  %s"):format(clockName(c.mins, c.inc), yours))
    pop:Show()
    return true
end
Chess.ShowChallenge = showPop

function refreshIncoming()
    if not pop then return end
    local key = waiting()
    if not key then pop:Hide() elseif pop:IsShown() and pop.key ~= key then showPop(true) end
end

function Chess.Setup(fresh)
    if not fresh and game and not game.over and view then view.session = game; paintView(); view:Show() return end
    themeBoard()
    if not setup then setup = buildSetup() Games.Window(setup, "chess") end
    setup:Show()
    fillFromTarget()
    refreshSetup()
    showPop(true)
end

function Chess.Toggle()
    if view and view:IsShown() then view:Hide() return end
    if setup and setup:IsShown() then setup:Hide() return end
    Chess.Setup()
end

-- The games menu and the flight card live in Hub.lua now; these stay so older callers keep working.
Games.Register({
    key = "chess", name = "Chess", category = "classic", order = 10, players = "1-2",
    desc = "Play a friend, your guild, or the computer.",
    slash = { "chess" },
    cover = "cover-chess",
    draw = function(tile)
        if not tile.chessArt then
            tile.chessArt = tile:CreateTexture(nil, "ARTWORK")
            tile.chessArt:SetPoint("CENTER")
        end
        themeBoard()
        fitPiece(tile.chessArt, 30, tile)
        tile.chessArt:SetTexCoord(uiCoords("wN"))
    end,
    open = function() themeBoard() Chess.Toggle() end,
    isOpen = function() return (view and view:IsShown()) or (setup and setup:IsShown()) or false end,
    -- the hub card: a live game says whose move it is, otherwise your rating (or how far up the ladder you are)
    status = function()
        local s = game
        if s and not s.over and myColour(s) then
            local foe = short(foeOf(s)) or "?"
            if s.paused then return { stat = Addon.Tr("Paused vs %s"):format(foe), badge = "live", badgeText = "Paused" } end
            if myTurn(s) then return { stat = Addon.Tr("Your move vs %s"):format(foe), badge = "turn" } end
            return { stat = Addon.Tr("Playing %s"):format(foe), badge = "live" }
        end
        if not FojjiCoreDB then return nil end
        local mine = Games.Find(ratingStore().mine, me())
        if mine and (mine.g or 0) > 0 then return { stat = "Rating " .. (mine.r or START_ELO) } end
        local wins = 0
        for _, b in ipairs(BOSSES) do if Chess.Beaten(b.id) > 0 then wins = wins + 1 end end
        if wins > 0 then return { stat = Addon.Tr("%d of %d beaten"):format(wins, #BOSSES) } end
        return { stat = "Rating " .. START_ELO }
    end,
})
-- Test hooks. _state() is a plain snapshot of the live game and what the board is showing;
-- _step(dt) runs one turn of whatever would be moving: the running clock and the computer's thinking.
function Chess._state()
    local s, v = game, view
    local out = { open = v ~= nil and v:IsShown() or false, setup = setup ~= nil and setup:IsShown() or false }
    if v then
        out.veil = v.paused and true or false
        out.clockRunning = v.clockLoop and v.clockLoop:On() or false
        out.result = v.result and v.result:IsOpen() or false
        out.look, out.flip, out.sel = v.look, v.flip and true or false, v.sel
    end
    out.thinking = think ~= nil
    if not s then return out end
    out.live, out.over, out.result_, out.why = not s.over, s.over and true or false, s.result, s.why
    out.bot, out.boss, out.paused = s.bot and true or false, s.boss, s.paused and true or false
    out.turn, out.mine, out.myTurn = s.st.turn, myColour(s), myTurn(s) and true or false
    out.ply, out.check = s.st.ply, inCheck(s.st) and true or false
    out.last = s.marks and s.marks[#s.uci]
    out.uci = s.uci
    out.board = s.st.b
    if s.mins > 0 then out.clock = { w = clockLeft(s, "w"), b = clockLeft(s, "b") } end
    local took, score = captured(s.st.b)
    out.took, out.lead = took, score.w - score.b
    return out
end
function Chess._step(dt)
    local v = view
    if v and v.clockLoop and v.clockLoop:On() then v.clockLoop:Tick(dt or 0.016) end
    if think and brain and brain:IsShown() then ponder() end
end
function Chess._view() return view end
function Chess._setup() return setup end
function Chess._move(text)
    local s = game
    if not (s and not s.over and myTurn(s) and not s.paused) then return false end
    local m = findMove(s.st, text)
    if not m then return false end
    sendMove(s, m)
    return true
end
if Games.Deathroll and not Games.registry.deathroll then
    Games.Register({
        key = "deathroll", name = "Deathroll", category = "party", order = 10, players = "2",
        desc = "Take turns rolling lower. Whoever rolls a 1 loses.",
        slash = { "deathroll", "dr" },
        icon = "Interface\\Icons\\INV_Misc_Dice_02",
        open = function() Games.Deathroll.Setup() end,
    })
end
function Chess.ShowGames() if Games.Hub then Games.Hub.ShowCard() end end
function Chess.ApplyFlight() if Games.Hub then Games.Hub.ApplyFlight() end end
