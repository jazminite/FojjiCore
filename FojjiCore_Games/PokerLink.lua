local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local P = Games and Games.Poker
if not (P and Games.Party) then return end
local FDJ = Games.Base
local Tr, key = Addon.Tr, Games.Key
local function me() return Games.Wire(FDJ.PlayerName()) end
local L, tick, sync
local R = { arena = 1, stake = 0, rev = 0, epoch = 0, agreed = {} }
P.Room = R
function P.Finished()
    local g = R.g
    return g and (g.champ or g.cancelled or R.bot and g.street == 4 and g.seats[1].chips == 0) and true or false
end

local function terms(mode)
    if type(mode) ~= "string" or #mode > 10 then return end
    local n, a = mode:match("^v1g(%d+)a([1234])$")
    if n and tonumber(n) <= 9999 then return tonumber(n), tonumber(a) end
end
function P.Price(n)
    return n == 0 and Tr("Free play") or Tr("%dg each"):format(n)
end
local function repaint()
    if P.Paint then P.Paint() end
end
local function clear(note)
    R.g, R.bot, R.sending, R.order, R.mine, R.approved, R.lobbyID, R.stamp = nil, nil, nil, nil, nil, nil, nil, nil
    R.queued, R.sent = nil, nil
    R.acks, R.lock, R.confirmed, R.ticket, R.seq, R.voted = nil, nil, nil, 0, 0, {}
    R.paused, R.closed = nil, nil
    R.note, R.rev, R.epoch, R.agreed, R.requests, R.stake = note, 0, 0, {}, {}, 0
    R.lastSync, R.version, R.awaiting = nil, 0, nil
    repaint()
end
local function send(to, op, data)
    if to and L.sid then return FDJ.Comm.Send("PKRG", op .. "~" .. L.sid .. "~" .. data, "WHISPER", to, true) end
end
local function seat(g, who)
    for i, p in ipairs(g.seats) do if key(p.name) == key(who) then return i end end
end
local function pack(g, viewer)
    local t = { R.rev, g.hand, g.street, g.dealer, g.pot, g.turn, g.price, g.step, g.bb, g.champ or 0, g.pots, g.cancelled and 1 or 0 }
    local bytes = {}
    for _, c in ipairs(g.board) do bytes[#bytes + 1] = ("%02x"):format(c) end
    for i, p in ipairs(g.seats) do
        local show = i == viewer or p.rank
        bytes[#bytes + 1] = ("%04x%04x%04x%04x%x%x%x%02x%02x"):format(p.chips, p.bet, p.won or 0, p.acted or 65535,
            p.action or 0, p.rank or 0, p.left and 2 or p.fold and 1 or 0, show and p.cards[1] or 0, show and p.cards[2] or 0)
    end
    for i = 1, #t do t[i] = ("%d"):format(t[i]) end
    return table.concat(t, ",") .. ":" .. table.concat(bytes)
end
local function read(data)
    if #data > 220 then return end
    local head, body = data:match("^([%d,]+):(%x+)$")
    if not head then return end
    local t = {}
    for n in head:gmatch("%d+") do t[#t + 1] = tonumber(n) end
    local m = #R.order
    if #t ~= 12 or t[1] <= R.rev or t[1] > 9999999 or t[2] < 1 or t[2] > 999999 or t[3] > 4 or t[4] < 1
        or t[4] > m or t[5] > 6000 or t[6] > m or t[7] > 6000 or t[8] > 6000 or t[9] > 1280 or t[10] > m
        or t[11] > m or t[12] > 1 or t[3] == 4 and t[6] > 0 then return end
    local n = (#body - 23 * m) / 2
    if n ~= 0 and n ~= 3 and n ~= 4 and n ~= 5 then return end
    if t[3] < 4 and n ~= (t[3] == 0 and 0 or t[3] + 2) then return end
    local g = P.New(R.order, R.stake, R.arena)
    g.hand, g.street, g.dealer, g.pot, g.turn, g.price, g.step, g.bb, g.pots = t[2], t[3], t[4], t[5], t[6], t[7], t[8], t[9], t[11]
    g.champ, g.cancelled, g.board = t[10] > 0 and t[10] or nil, t[12] == 1, {}
    local pos = 0
    local function take(length)
        pos = pos + length
        return tonumber(body:sub(pos - length + 1, pos), 16)
    end
    local used = {}
    local function card(c)
        if c < 1 or c > 52 or used[c] then return false end
        used[c] = true
        return true
    end
    for i = 1, n do g.board[i] = take(2) if not card(g.board[i]) then return end end
    for i, p in ipairs(g.seats) do
        p.chips, p.bet, p.won, p.acted = take(4), take(4), take(4), take(4)
        local a, b, status, x, y = take(1), take(1), take(1), take(2), take(2)
        if a > 6 or b > 9 or status > 2 or p.chips > 6000 or p.bet > 6000 or p.won > 6000 then return end
        if p.won == 0 then p.won = nil end
        if p.acted == 65535 then p.acted = nil end
        p.action, p.rank, p.left, p.fold = a > 0 and a or nil, b > 0 and b or nil, status == 2, status > 0
        if b > 0 and (g.street ~= 4 or n ~= 5 or status == 1 or x == 0 or y == 0) then return end
        if i == R.mine and status == 0 and (x == 0 or y == 0) then return end
        if x > 0 or y > 0 then
            if not card(x) or not card(y) or i ~= R.mine and (g.street ~= 4 or not p.rank) then return end
            p.cards = { x, y }
        end
    end
    return g, t[1]
end

local function broadcast()
    local g = R.g
    R.rev, R.stamp = R.rev + 1, GetTime()
    if not R.bot then
        for i = 2, #g.seats do
            local p = g.seats[i]
            if not p.left then send(p.name, "U", pack(g, i)) end
        end
    end
    tick()
    repaint()
end
tick = function()
    local g, rev = R.g, R.rev
    if g.champ or g.cancelled then return end
    local seconds
    if g.street == 4 then seconds = R.bot and 4.8 or 6
    elseif g.turn == 0 then seconds = 1.15
    elseif R.bot then
        if g.turn == R.mine then return end
        seconds = .65 + .6 * math.random()
    else seconds = 60 end
    if R.bot and g.seats[1].fold then seconds = g.street == 4 and 1.5 or g.turn == 0 and .42 or .23 end
    local function expire()
        if R.g ~= g or R.rev ~= rev then return end
        if R.bot and g.street == 4 and g.seats[1].chips == 0 then return end
        if R.bot and P.Visible and not P.Visible() then R.paused = true return end
        if not R.bot and (FDJ.ChatLocked() or FDJ.Comm.Busy() > 0) then C_Timer.After(.5, expire) return end
        if g.street == 4 then P.Deal(g)
        elseif g.turn == 0 then P.Advance(g)
        elseif R.bot then P.Act(g, g.turn, P.Bot(g))
        else P.Act(g, g.turn, g.seats[g.turn].bet < g.price and "F" or "C") end
        broadcast()
    end
    C_Timer.After(seconds, expire)
end
function P.Resume()
    if R.bot and R.paused then R.paused = nil tick() end
end
local function roll()
    return table.concat(L:Players(), ",")
end
local function roster(lobby, sub, rest, who)
    if not Games.Same(who, lobby.host) or #rest > 395 or lobby:IsHost() then return false end
    local names, seen = {}, {}
    for n in rest:gmatch("[^,]+") do
        local name = n:gsub("^!", "")
        local id = key(name)
        if not id or #name > 64 or name:find("[~!|%c]") or seen[id] then return false end
        names[#names + 1], seen[id] = name, true
    end
    if #names < 2 or #names > P.MAX or not Games.Same(names[1], lobby.host) or not seen[key(me())] then return false end
    if sub == "S" and (not R.approved or R.approved ~= table.concat(names, ",")) then return false end
    return true
end
local function ready()
    if not L.sid or L.started or #L.players < 2 or R.lobbyID ~= roll() then return false end
    for _, name in ipairs(L.players) do if not R.agreed[key(name)] then return false end end
    return true
end
P.Ready = ready
local function emit(to, full)
    local bits = {}
    for i, name in ipairs(L.players) do bits[i] = R.agreed[key(name)] and "1" or "0" end
    R.version = (R.version or 0) + 1
    local data = table.concat({ L.terms, R.epoch, R.version, table.concat(bits), (full or to) and R.lobbyID or "-" }, "~")
    if to then send(to, "T", data) else L:SendBulk("T", data) end
end
local function votes(to)
    if to then emit(to, true) return end
    local sid = L.sid
    if R.queued == sid then return end
    R.queued = sid
    C_Timer.After(.28, function()
        if R.queued ~= sid or L.sid ~= sid then return end
        R.queued = nil
        if L.started or #L.players < 2 then return end
        emit(nil, R.sent ~= R.epoch)
        R.sent = R.epoch
    end)
end
local function lobby()
    if not L.sid or L.started or not L.terms then return end
    if L:IsHost() and roll() ~= R.lobbyID then
        R.acks, R.confirmed = nil, nil
        R.voted = {}
        R.agreed, R.lobbyID, R.epoch, R.approved = {}, roll(), R.epoch + 1, nil
        if #L.players > 1 then votes() end
    end
    repaint()
end
local function approve(name, yes)
    R.agreed[key(name)] = yes or nil
    votes()
    repaint()
end
function P.Agree()
    if not L.sid or L.started or #L.players < 2 or R.lobbyID ~= roll() or R.awaiting or R.lock or R.acks then return false end
    local yes = not R.agreed[key(me())]
    R.approved = yes and roll() or nil
    if L:IsHost() then approve(me(), yes)
    else
        R.seq, R.awaiting = R.seq + 1, true
        send(L.host, "V", table.concat({ L.terms, R.epoch, R.seq, yes and 1 or 0 }, "~"))
        local sid, seq = L.sid, R.seq
        C_Timer.After(3.5, function() if L.sid == sid and seq == R.seq and R.awaiting then sync() end end)
        repaint()
    end
    return true
end
local function canStart()
    if not ready() then return false end
    if R.confirmed then return true end
    if R.acks then return false end
    R.ticket = R.ticket + 1
    local token = R.epoch .. ":" .. R.ticket
    local acks = { [key(me())] = true }
    R.acks = acks
    L:SendBulk("B", token)
    C_Timer.After(4, function()
        if R.acks ~= acks or L.started then return end
        for _, name in ipairs(L.players) do if not acks[key(name)] then send(name, "B", token) end end
    end)
    C_Timer.After(10, function()
        if R.acks ~= acks or L.started then return end
        R.acks, R.agreed, R.approved = nil, {}, nil
        R.epoch = R.epoch + 1
        votes()
        repaint()
    end)
    repaint()
    return false
end
local function start()
    R.acks, R.lock = nil, nil
    R.order = {}
    for i, name in ipairs(L.players) do R.order[i] = name end
    R.mine, R.rev, R.note = seat(P.New(R.order, R.stake, R.arena), me()), 0, nil
    if L:IsHost() then
        R.g = P.New(R.order, R.stake, R.arena)
        P.Deal(R.g)
        broadcast()
    else
        repaint()
        local sid = L.sid
        C_Timer.After(4, function() if L.sid == sid and L.started and not R.g then sync() end end)
    end
end
sync = function()
    if R.bot or not L.sid or L:IsHost() or R.lastSync and GetTime() - R.lastSync < 3 then return false end
    R.lastSync = GetTime()
    if not L.started and not R.lobbyID then send(L.host, "J", "1") end
    send(L.host, "Q", L.started and "1" or "0")
    return true
end
P.Sync = sync
local function onMessage(_, op, data, who)
    if not L.sid then return end
    if L:IsHost() then
        if not L:Has(who) or Games.Same(who, me()) then return end
        if op == "V" and not L.started then
            local mode, epoch, seq, yes = data:match("^(%w+)~(%d+)~(%d+)~([01])$")
            local id = key(who)
            if mode == L.terms and tonumber(epoch) == R.epoch and #seq < 8 and tonumber(seq) > (R.voted[id] or 0) then
                R.voted[id] = tonumber(seq)
                if yes == "0" then R.acks = nil end
                if (yes == "1") ~= (R.agreed[id] or false) then approve(who, yes == "1") end
            end
        elseif op == "D" and R.acks and data == R.epoch .. ":" .. R.ticket then
            R.acks[key(who)] = true
            for _, name in ipairs(L.players) do if not R.acks[key(name)] then return end end
            R.confirmed = true
            L:Start()
        elseif op == "A" and R.g then
            local rev, action, target = data:match("^(%d+)([CFR])(%d+)$")
            local i = seat(R.g, who)
            if tonumber(rev) == R.rev and i == R.g.turn and P.Act(R.g, i, action, tonumber(target)) then broadcast() end
        elseif op == "Q" and (data == "1" or data == "0") then
            local k = key(who)
            if R.requests[k] and GetTime() - R.requests[k] < 2.8 then return end
            R.requests[k] = GetTime()
            if R.g then
                local i = seat(R.g, who)
                if not i or R.g.seats[i].left then return end
                if data == "0" then send(who, "S", table.concat(R.order, ",")) end
                send(who, "U", pack(R.g, i))
            else send(who, "P", L:Roll()) votes(who) end
        end
        return
    end
    if key(who) ~= key(L.host) then return end
    if op == "B" and not L.started then
        if R.approved and R.approved == roll() and data:match("^(%d+):%d+$") == tostring(R.epoch) then
            R.lock = data
            send(L.host, "D", data)
            repaint()
            C_Timer.After(12, function()
                if R.lock == data and not L.started then R.lock = nil sync() repaint() end
            end)
        end
    elseif op == "T" and not L.started then
        local mode, ep, ver, bits, names = data:match("^(%w+)~(%d+)~(%d+)~([01]+)~(.+)$")
        if names == "-" and tonumber(ep) == R.epoch then names = R.lobbyID end
        if not names or mode ~= L.terms or not roster(L, "P", names, who) or tonumber(ver) <= (R.version or 0) then return end
        if tonumber(ep) ~= R.epoch then R.approved, R.lock = nil, nil end
        R.epoch, R.version, R.lobbyID, R.awaiting = tonumber(ep), tonumber(ver), names, nil
        R.agreed = {}
        local i = 0
        for n in names:gmatch("[^,]+") do i = i + 1 R.agreed[key(n)] = bits:sub(i, i) == "1" end
        repaint()
    elseif op == "U" then
        if not L.started then
            local sid = L.sid
            C_Timer.After(.35, function() if sid == L.sid and (not L.started or not R.g) then sync() end end)
            return
        end
        local g, rev = read(data)
        if g then
            R.g, R.rev, R.stamp, R.sending, R.decision = g, rev, GetTime(), nil, nil
            repaint()
        elseif tonumber(data:match("^(%d+),")) == R.rev and R.sending then
            R.sending = nil
            repaint()
        end
    end
end

L = Games.Party.Make("PKR", "Texas Hold'em", {
    private = true, hello = 1, fastRelay = true, max = P.MAX, rosterOK = roster,
    finished = P.Finished,
    occupied = function() return R.bot and not P.Finished() end,
    offerLabel = function(mode)
        local n = terms(mode)
        if n then return table.concat({ "Texas Hold'em", P.Price(n) }, "  ·  ") end
    end,
    onJoined = function()
        clear()
        R.stake, R.arena = terms(L.terms)
        if not R.stake then L:Leave() return end
        local sid = L.sid
        C_Timer.After(3.5, function() if L.sid == sid and not L.started and not R.lobbyID then sync() end end)
        P.Open()
    end,
    canStart = canStart, onStart = start, onMessage = onMessage, onLobby = lobby,
    onLeft = function(_, who)
        if L:IsHost() and R.g and not (R.g.champ or R.g.cancelled) then
            P.Forfeit(R.g, seat(R.g, who))
            broadcast()
        end
    end,
    onClosed = function(_, note)
        if R.g and R.g.champ then R.closed = true repaint() elseif R.g then clear("The host closed the table. No winner was declared.") else clear(note) end
    end,
})
P.Lobby = L
function P.Host(n, arena)
    if L.sid or R.bot or FDJ.ChatLocked() or type(n) ~= "number" or n < 0 or n > 9999 or n ~= math.floor(n)
        or type(arena) ~= "number" or arena < 1 or arena > 4 or arena ~= math.floor(arena) then return false end
    clear()
    R.stake, R.arena, R.closed = n, arena, nil
    return L:Host(true, ("v1g%da%d"):format(n, arena), true)
end
function P.Practice(arena)
    if L.sid or R.bot or not arena or type(arena) ~= "number" or arena < 1 or arena > 4 or arena ~= math.floor(arena) then return false end
    clear()
    R.bot, R.mine, R.arena, R.paused = true, 1, arena, nil
    R.g = P.New({ me(), "Brann", "Valeera", "Moira", "Rexxar", "Gazlowe" }, 0, arena)
    P.Deal(R.g)
    broadcast()
    return true
end
function P.Leave()
    L:Leave()
    clear()
end
function P.Move(op, target)
    local g = R.g
    if not g or g.turn ~= R.mine or R.sending then return false end
    if op ~= "R" and op ~= "C" and op ~= "F" then return false end
    if op == "R" then
        local _, low, high = P.Limits(g)
        if not low or type(target) ~= "number" or target ~= math.floor(target) or target < low or target > high then return false end
    else target = 0 end
    if R.bot or L:IsHost() then
        if not P.Act(g, R.mine, op, target) then return false end
        broadcast()
    else
        if FDJ.ChatLocked() then FDJ.Print("Chat is busy. Try again in a moment.") return false end
        R.sending = R.rev
        send(L.host, "A", ("%d%s%d"):format(R.rev, op, target or 0))
        repaint()
        local rev = R.rev
        C_Timer.After(3.5, function() if R.g == g and R.sending == rev then sync() end end)
    end
    return true
end
