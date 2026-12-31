local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
if not (Games and Games.Base) then return end

local P = { STACK = 1000, MAX = 6 }
Games.Poker = P
local min, max, floor = math.min, math.max, math.floor
local function rank(id) return (id - 1) % 13 == 0 and 14 or (id - 1) % 13 + 1 end
local function suit(id) return floor((id - 1) / 13) + 1 end
local function straight(count)
    local run = 0
    for r = 14, 1, -1 do
        run = count[r == 1 and 14 or r] and run + 1 or 0
        if run == 5 then return r + 4 end
    end
end
local function score(cat, a, b, c, d, e)
    return ((((cat * 15 + a) * 15 + (b or 0)) * 15 + (c or 0)) * 15 + (d or 0)) * 15 + (e or 0), cat
end
local function kickers(count, x, y)
    local a, b, c, d
    for r = 14, 2, -1 do
        if count[r] and r ~= x and r ~= y then
            if not a then a = r elseif not b then b = r elseif not c then c = r elseif not d then d = r else return a, b, c, d, r end
        end
    end
    return a, b, c, d
end

function P.Eval(board, cards)
    local counts, suits, flush = {}, {}, nil
    for i = 1, #board + (cards and #cards or 0) do
        local id = board[i] or cards[i - #board]
        local r, s = rank(id), suit(id)
        counts[r] = (counts[r] or 0) + 1
        local f = suits[s]
        if not f then f = { n = 0 } suits[s] = f end
        f[r], f.n = 1, f.n + 1
        if f.n >= 5 then flush = f end
    end
    if flush then
        local top = straight(flush)
        if top then return score(9, top) end
    end
    local trip, pair, two
    for r = 14, 2, -1 do
        local n = counts[r] or 0
        if n == 4 then return score(8, r, (kickers(counts, r))) end
        if n == 3 and not trip then trip = r
        elseif n >= 2 then
            if not pair then pair = r elseif not two then two = r end
        end
    end
    if trip and pair then return score(7, trip, pair) end
    if flush then return score(6, kickers(flush)) end
    local top = straight(counts)
    if top then return score(5, top) end
    if trip then local a, b = kickers(counts, trip) return score(4, trip, a, b) end
    if two then return score(3, pair, two, (kickers(counts, pair, two))) end
    if pair then local a, b, c = kickers(counts, pair) return score(2, pair, a, b, c) end
    return score(1, kickers(counts))
end

local function around(g, after, test)
    for j = 1, #g.seats do
        local i = (after + j - 1) % #g.seats + 1
        if test(g.seats[i]) then return i end
    end
end
local function funded(p) return p.chips > 0 and not p.left end
local function live(p) return not p.fold and not p.left end
local function active(p) return live(p) and p.chips > 0 end
local function put(g, p, amount)
    local n = min(p.chips, amount)
    p.chips, p.bet, p.total = p.chips - n, p.bet + n, p.total + n
    g.pot = g.pot + n
end

function P.New(names, stake, arena)
    assert(#names >= 2 and #names <= P.MAX)
    local g = { seats = {}, hand = 0, dealer = 0, turn = 0, stake = stake, arena = arena, pot = 0 }
    for i, name in ipairs(names) do g.seats[i] = { name = name, chips = P.STACK, total = 0, bet = 0 } end
    return g
end

local function champion(g)
    local alive, last = 0
    for i, p in ipairs(g.seats) do
        if funded(p) then alive, last = alive + 1, i end
    end
    g.champ = alive == 1 and last or nil
    if alive == 0 then g.cancelled = true end
end

local function award(g, winners, amount)
    local n = #winners
    local share = floor(amount / n)
    for i, p in ipairs(winners) do
        local won = share + (i <= amount % n and 1 or 0)
        p.chips, p.won = p.chips + won, (p.won or 0) + won
    end
end

function P.Settle(g)
    if not g.street or g.street == 4 then return end
    local seats = g.seats
    local survivors = {}
    for step = 1, #seats do
        local p = seats[(g.dealer + step - 1) % #seats + 1]
        if live(p) then survivors[#survivors + 1] = p end
    end
    if #survivors > 1 and #g.board ~= 5 then return end
    g.turn, g.street, g.pots = 0, 4, 0
    if #survivors == 0 then g.cancelled = true return end
    local ceiling, runnerUp = 0, 0
    for _, p in ipairs(seats) do
        if p.total >= ceiling then runnerUp, ceiling = ceiling, p.total
        elseif p.total > runnerUp then runnerUp = p.total end
    end
    for _, p in ipairs(survivors) do
        if p.total > runnerUp then
            p.chips = p.chips + p.total - runnerUp
            g.pot, p.total = g.pot - (p.total - runnerUp), runnerUp
        end
    end
    if #survivors == 1 then
        award(g, survivors, g.pot)
        g.pots = 1
    else
        for _, p in ipairs(survivors) do p.value, p.rank = P.Eval(g.board, p.cards) end
        local floorBet = 0
        while true do
            local level, highest
            for _, p in ipairs(survivors) do
                if p.total > floorBet then
                    level = min(level or p.total, p.total)
                    highest = max(highest or p.total, p.total)
                end
            end
            if not level then break end
            local high, winners, amount = -1, {}, 0
            for _, p in ipairs(survivors) do
                if p.total >= level then
                    if p.value > high then high, winners = p.value, {} end
                    if p.value == high then winners[#winners + 1] = p end
                end
            end
            for _, p in ipairs(seats) do
                amount = amount + max(0, min(p.total, level == highest and ceiling or level) - floorBet)
            end
            g.pots = g.pots + 1
            award(g, winners, amount)
            floorBet = level
        end
    end
    champion(g)
end

local function nextAction(g, after)
    local remaining, playing, high = 0, 0, 0
    for _, p in ipairs(g.seats) do
        if live(p) then
            remaining = remaining + 1
            high = max(high, p.bet)
            if active(p) then playing = playing + 1 end
        end
    end
    if remaining < 2 then P.Settle(g) return end
    if playing < 2 then g.price = high end
    g.turn = around(g, after, function(p)
        return active(p) and (p.bet < g.price or not p.acted and playing > 1)
    end) or 0
    if g.turn == 0 and g.street == 3 then P.Settle(g) end
end

function P.Advance(g)
    if not g.street or g.street == 4 or g.turn ~= 0 then return false end
    g.street = g.street + 1
    g.price, g.step = 0, g.bb
    for _, p in ipairs(g.seats) do p.bet, p.acted, p.action = 0, nil, nil end
    table.remove(g.deck)
    for i = 1, g.street == 1 and 3 or 1 do g.board[#g.board + 1] = table.remove(g.deck) end
    nextAction(g, g.dealer)
    return true
end

function P.Deal(g)
    if g.hand > 0 and g.street ~= 4 or g.champ or g.cancelled then return false end
    champion(g)
    if g.champ or g.cancelled then return false end
    g.hand = g.hand + 1
    g.street, g.pot, g.pots, g.board, g.deck = 0, 0, 0, {}, {}
    g.bb = min(1280, 20 * 2 ^ floor((min(g.hand, 31) - 1) / 5))
    g.price, g.step = g.bb, g.bb
    for i = 1, 52 do
        local j = math.random(i)
        if i ~= j then g.deck[i] = g.deck[j] end
        g.deck[j] = i
    end
    local oldBB = g.big
    g.dealer = around(g, g.dealer, funded)
    local sb = around(g, g.dealer, funded)
    local bb = around(g, sb, funded)
    if bb == g.dealer then
        if oldBB and funded(g.seats[oldBB]) then g.dealer = oldBB end
        sb, bb = g.dealer, around(g, g.dealer, funded)
    end
    g.big = bb
    for _, p in ipairs(g.seats) do
        p.fold, p.total, p.bet, p.cards = not funded(p), 0, 0, {}
        p.won, p.value, p.rank, p.acted, p.action = nil, nil, nil, nil, nil
    end
    for pass = 1, 2 do
        for step = 1, #g.seats do
            local p = g.seats[(g.dealer + step - 1) % #g.seats + 1]
            if live(p) then p.cards[pass] = table.remove(g.deck) end
        end
    end
    put(g, g.seats[sb], g.bb / 2)
    put(g, g.seats[bb], g.bb)
    g.seats[sb].action, g.seats[bb].action = 1, 2
    nextAction(g, bb)
    return true
end

function P.Limits(g)
    local p = g.seats[g.turn]
    if not p then return 0 end
    local cap = p.bet + p.chips
    local call = min(p.chips, g.price - p.bet)
    if cap <= g.price or p.acted and g.price - p.acted < g.step then return call end
    for _, other in ipairs(g.seats) do
        if other ~= p and active(other) then return call, min(cap, g.price + g.step), cap end
    end
    return call
end

function P.Act(g, seat, op, target)
    if not seat or seat == 0 or seat ~= g.turn or g.street == 4 then return false end
    local p = g.seats[seat]
    local call, low, cap = P.Limits(g)
    if op == "F" then
        p.fold, p.action = true, 3
    elseif op == "C" then
        p.action = call == 0 and 4 or 5
        put(g, p, call)
    elseif op == "R" and low and type(target) == "number" and target >= low and target <= cap and target == floor(target) then
        local increase = target - g.price
        g.step, g.price = max(g.step, increase), target
        p.action = 6
        put(g, p, target - p.bet)
    else return false end
    p.acted = g.price
    nextAction(g, seat)
    return true
end

function P.Forfeit(g, i)
    local p = g.seats[i]
    if not g.street or not p or p.left or g.champ or g.cancelled then return end
    p.left, p.fold = true, true
    g.retired, p.chips = (g.retired or 0) + p.chips, 0
    if g.street == 4 then champion(g) return end

    nextAction(g, g.turn == 0 and g.dealer or g.turn - 1)
end

function P.Bot(g)
    local p = g.seats[g.turn]
    local call, low, cap = P.Limits(g)
    local a, b = rank(p.cards[1]), rank(p.cards[2])
    local strength = a == b and .86 or (a + b) / 38 + (suit(p.cards[1]) == suit(p.cards[2]) and .08 or 0)
    if g.street > 0 then
        local _, category = P.Eval(g.board, p.cards)
        strength = min(1, category * .19 + max(a, b) / 70)
    end
    local roll = math.random()
    if low and roll < strength * strength * .46 and g.price < g.bb * 8 then
        return "R", min(cap, max(low, g.price + floor(g.pot * .55)))
    end
    if call > 0 and strength + roll * .32 < call / (g.pot + call) + .24 then return "F" end
    return "C"
end
