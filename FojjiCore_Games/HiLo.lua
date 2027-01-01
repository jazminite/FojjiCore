local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local DR = Games and Games.Deathroll
if not (DR and DR.Parts and Games.Party) then return end
local FDJ = Games.Base
local Kit, C = FDJ.Kit, FDJ.Colors
local P = DR.Parts
local short, me, commas, paint = P.short, P.me, P.commas, P.paint
local Stage = Games.Stage
local GOLD, LOSS, PALE, SOFT = P.GOLD, P.LOSS, P.PALE, P.SOFT
local MAX_PLAYERS = 40
local identity = Games.Key

local lobby, current, panel
local redraw, present, leave, act
local rolls, chat = CreateFrame("Frame"), CreateFrame("Frame")

local function flat(name)
    local k = identity(name)
    return k and (k:gsub("%s", ""))
end
local function seat(s, name)
    local k = flat(name)
    if k then
        for i, n in ipairs(s.players) do if flat(n) == k then return i end end
    end
end
local function groupMember(name, guid)
    local raid = IsInRaid()
    local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
    local known = type(guid) == "string" and guid ~= "" and not FDJ.Secret(guid)
    local k, squashed = identity(name), flat(name)
    local only, several
    for i = 0, count do
        local unit = i == 0 and "player" or (raid and "raid" or "party") .. i
        if UnitExists(unit) then
            local full = P.nameOf(unit)
            if full then
                local id = known and UnitGUID(unit)
                if id and not FDJ.Secret(id) and id == guid then return unit, full end
                if squashed and flat(full) == squashed then return unit, full end
                if k and not k:find(" ", 1, true) and Games.First(identity(full)) == k then
                    if only and flat(only[2]) ~= flat(full) then several = true end
                    only = { unit, full }
                end
            end
        end
    end
    if only and not several then return only[1], only[2] end
end

local function valid(players)
    if type(players) ~= "table" or #players < 2 or #players > MAX_PLAYERS then return false end
    local seen = {}
    for _, name in ipairs(players) do
        local k = identity(name)
        if not k or #name > 64 or name:find("[~|!,%c]") or seen[flat(name)] then return false end
        seen[flat(name)] = true
    end
    return true
end

local function validLimit(limit) return type(limit) == "number" and limit >= 2 and limit <= 1000000 and limit % 1 == 0 end
local function commasGold(n) return commas(n) .. "g" end
local NAMES = { hilo = "High Low", group = "Group Deathroll" }
local function nameOf(s) return NAMES[s and s.mode or "hilo"] end
local function series(s) return s.rounds ~= nil and s.rounds ~= 1 end
local function roundLabel(s)
    if not s.round then
        return s.rounds == 0 and Addon.Tr("Unlimited rounds") or Addon.Tr("Rounds") .. "   " .. s.rounds
    end
    return Addon.Tr("Round %d"):format(s.round) .. (s.rounds > 0 and " / " .. s.rounds or "")
end
local function validTerms(t)
    local n = t and t.rounds
    if n ~= nil and (type(n) ~= "number" or n < 0 or n > 999 or n % 1 ~= 0) then return false end
    if not t or not validLimit(t.limit) or type(t.stake) ~= "number" or t.stake % 1 ~= 0 or t.stake < 0 then return false end
    if t.mode == "hilo" then return t.stake == 0 or t.stake == t.limit end
    return t.mode == "group" and t.stake <= 999999
end
local function termsOf(t)
    local terms = t.mode == "group" and (t.limit .. "r" .. t.stake) or t.limit .. (t.stake > 0 and "g" or "")
    return series(t) and terms .. "q" .. t.rounds or terms
end
local function readTerms(text)
    text = tostring(text or "")
    local terms, rounds = text:match("^(.+)q(%d%d?%d?)$")
    if terms then text = terms end
    local n, stake = text:match("^(%d+)r(%d+)$")
    local t
    if n then t = { mode = "group", limit = tonumber(n), stake = tonumber(stake) }
    else
        local g
        n, g = text:match("^(%d+)(g?)$")
        n = tonumber(n)
        t = n and { mode = "hilo", limit = n, stake = g == "g" and n or 0 }
    end
    if t then t.rounds = tonumber(rounds) or 1 end
    if validTerms(t) then return t end
end

local lastBooks = {}
local function newBook(players, t)
    local b = { mode = t.mode, stake = t.stake, completed = 0, players = {}, index = {},
        wins = {}, losses = {}, net = {}, debts = {} }
    for i, name in ipairs(players) do
        b.players[i], b.index[flat(name)] = name, i
        b.wins[i], b.losses[i], b.net[i], b.debts[i] = 0, 0, 0, {}
    end
    return b
end

local function newRound(players, t)
    if not validTerms(t) or not valid(players) then return end
    local s = {
        round = (t.round or 0) + 1, rounds = t.rounds or 1, book = t.book or newBook(players, t),
        mode = t.mode, players = {}, limit = t.limit, max = t.limit, stake = t.stake, gold = t.stake > 0, phase = "all",
        count = 0, batch = 1, rolls = {}, scores = {}, from = {}, pool = {}, waiting = {}, out = {}, again = {},
    }
    for i, n in ipairs(players) do s.players[i], s.pool[i] = n, i end
    if s.mode == "group" then s.turn = 1 s.waiting[1] = true
    else for i in ipairs(s.players) do s.waiting[i] = true end end
    return s
end

local function live(s) return s and not (s.lobby or s.done or s.cancelled) end
local function eligible(s, i) return i ~= nil and live(s) and s.waiting[i] == true end

local function resolve(s)
    local hi, lo, highs, lows = 0, s.limit + 1, {}, {}
    for _, i in ipairs(s.pool) do
        local v = s.rolls[i]
        if v > hi then hi, highs = v, {} end
        if v < lo then lo, lows = v, {} end
        if v == hi then highs[#highs + 1] = i end
        if v == lo then lows[#lows + 1] = i end
    end
    s.tied = nil
    if s.phase == "all" then
        if #s.pool < 2 then s.cancelled = "Not enough players left." return end
        if hi > lo then s.high, s.low, s.highs, s.lows = hi, lo, highs, lows else s.tied = hi end
    elseif #s.pool == 0 then
        s.cancelled = "Nobody left to roll."
        return
    elseif s.phase == "high" then s.highs = highs
    else s.lows = lows end
    if not s.highs then
        s.scores = {}
    elseif #s.highs > 1 then
        s.pool, s.phase = s.highs, "high"
    elseif #s.lows > 1 then
        s.pool, s.phase = s.lows, "low"
    else
        s.winner, s.loser, s.done = s.highs[1], s.lows[1], true
        return
    end
    s.batch = s.batch + 1
    for _, i in ipairs(s.pool) do s.waiting[i], s.rolls[i] = true, nil end
end

local function beside(s, i, step)
    local n, k = #s.players, i
    for _ = 1, n do
        k = (k - 1 + step) % n + 1
        if not s.out[k] then return k end
    end
end

local function applyTurn(s, i, value)
    s.count, s.waiting[i] = s.count + 1, nil
    if value == 0 then
        s.out[i], s.last = true, nil
        if beside(s, i, 1) == beside(s, i, -1) then s.cancelled = "Not enough players left." return true end
    else
        s.scores[i], s.from[i], s.last = value, s.max, i
        s.log = s.log or {}
        if #s.log == 6 then table.remove(s.log, 1) end
        s.log[#s.log + 1] = { i, value, s.max }
        if value == 1 then
            s.loser, s.winner, s.done = i, beside(s, i, -1), true
            return true
        end
        s.max = value
    end
    s.turn, s.batch = beside(s, i, 1), s.batch + 1
    s.waiting[s.turn] = true
    return true
end

local function apply(s, i, value)
    if not s or not eligible(s, i) or type(value) ~= "number" or value % 1 ~= 0 or value < 0 or value > s.max then return false end
    if s.mode == "group" then return applyTurn(s, i, value) end
    s.count = s.count + 1
    s.waiting[i] = nil
    if value == 0 then
        s.out[i] = true
        for k = #s.pool, 1, -1 do if s.pool[k] == i then table.remove(s.pool, k) end end
        s.scores[i], s.rolls[i], s.last = nil, nil, nil
    else
        s.rolls[i], s.last = value, i
        if s.phase == "all" then s.scores[i] = value else s.again[i] = value end
    end
    if not next(s.waiting) then resolve(s) end
    return true
end

local function amount(s)
    if s.mode == "group" then return s.stake end
    return s.gold and s.high and s.high - s.low or 0
end
local money = commasGold

local function record(s)
    local b = s.book
    if not s.done or not b or b.completed ~= s.round - 1 then return end
    local winner, loser = s.players[s.winner], s.players[s.loser]
    local w, l, g = b.index[flat(winner)], b.index[flat(loser)], amount(s)
    b.completed = s.round
    b.wins[w], b.losses[l] = b.wins[w] + 1, b.losses[l] + 1
    b.net[w], b.net[l] = b.net[w] + g, b.net[l] - g
    if g > 0 then
        local due = (b.debts[l][w] or 0) + g
        b.debts[l][w], b.debts[w][l] = due, -due
    end
    if not s.audience then
        lastBooks[s.mode] = b
        if g > 0 then DR.RecordGold(winner, loser, g) end
    end
end

local function moreRounds(s)
    return s.rounds == 0 or s.round < s.rounds
end
local function nextPlayers(s, mask)
    local b, players = s.book, {}
    if not moreRounds(s) or not mask or #mask ~= #b.players or not mask:match("^1[01]+$") then return end
    for i, name in ipairs(b.players) do
        if mask:sub(i, i) == "1" then
            if s.mask and s.mask:sub(i, i) ~= "1" then return end
            players[#players + 1] = name
        end
    end
    if #players < 2 then return end
    if s.mode == "group" then
        local first = b.index[flat(s.players[1])]
        local offset = 0
        for i, name in ipairs(players) do
            if b.index[flat(name)] > first then offset = i - 1 break end
        end
        for i = 1, offset do table.insert(players, table.remove(players, 1)) end
    end
    return players
end

function DR.NewAudience(players, mode, limit, stake, rounds)
    local s = newRound(players, { mode = mode, limit = limit, stake = stake, rounds = rounds })
    if s then s.audience = true end
    return s
end
function DR.NextAudience(prev, mask)
    if not prev or not prev.audience or not prev.done then return end
    local players = nextPlayers(prev, mask)
    local s = players and newRound(players, prev)
    if s then s.audience, s.mask = true, mask end
    return s
end
function DR.AudienceRoll(s, i, value)
    if not (s and s.audience and apply(s, i, value)) then return false end
    if s.done then record(s) end
    return true
end
function DR.ShowAudience(s) if s and s.audience and not current and not Games.Fighting() then present(s) end end
function DR.CloseAudience(s, reason)
    if not s or not s.audience then return end
    if not s.done then s.cancelled = reason or "The table closed." end
    if panel and panel.session == s then redraw(s) end
end

local JOIN_EVENTS = {
    PARTY = { "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER" },
    RAID = { "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER" },
    INSTANCE_CHAT = { "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" },
}
local function post(s, text)
    if not (s and s.channel and lobby:IsHost() and FDJ.GroupChannel() == s.channel) then return end
    local label = nameOf(s)
    if series(s) then
        label = label .. (s.round and (" R" .. s.round .. (s.rounds > 0 and "/" .. s.rounds or "")) or
            (s.rounds == 0 and " (unlimited rounds)" or " (" .. s.rounds .. " rounds)"))
    end
    local line = label .. ": " .. text
    if #line <= 255 then FDJ.Say(line, s.channel) end
end
local function listen(channel)
    chat:UnregisterAllEvents()
    for _, e in ipairs(channel and JOIN_EVENTS[channel] or {}) do chat:RegisterEvent(e) end
end
local function names(s, list, plain)
    local out = {}
    for _, i in ipairs(list) do out[#out + 1] = short(s.players[i]) end
    if #out > 6 then
        local more = #out - 5
        for k = #out, 6, -1 do out[k] = nil end
        return (plain and "%s and %d more" or Addon.Tr("%s and %d more")):format(table.concat(out, ", "), more)
    end
    if #out < 2 then return out[1] or "" end
    return (plain and "%s and %s" or Addon.Tr("%s and %s")):format(table.concat(out, ", ", 1, #out - 1), out[#out])
end
local function waitingList(s)
    local out = {}
    for _, i in ipairs(s.pool) do if s.waiting[i] then out[#out + 1] = i end end
    return out
end

local function notify(s)
    if panel and panel.session == s and panel:IsShown() then redraw(s) end
    Games.Notify("hilo")
    Games.Notify("deathroll")
end
local function silence()
    rolls:UnregisterAllEvents()
    listen(nil)
end
local function stopTimers(s)
    if s.expiry then s.expiry:Cancel() s.expiry = nil end
    if s.nextTick then s.nextTick:Cancel() s.nextTick = nil end
end
local function endBroadcast(s)
    if s.broadcast then
        s.broadcast = nil
        DR.TableEnd()
    end
end
function leave(reason, hide)
    local s = current
    if not s then return end
    current = nil
    stopTimers(s)
    silence()
    endBroadcast(s)
    if lobby:IsHost() and s.lobby and s.posted then post(s, "called off.") end
    lobby:Leave()
    if not s.done then s.cancelled = reason or "Table closed." end
    if reason and not s.done then FDJ.Print(nameOf(s) .. ": " .. reason) end
    if panel and panel.session == s and hide then panel:Hide() end
    notify(s)
end
local function touch(s)
    s.active = GetTime()
    if s.expiry then return end
    local function check()
        if current ~= s then return end
        local left = s.active + (s.lobby and 600 or 300) - GetTime()
        if left > 0 then s.expiry = C_Timer.NewTimer(left, check) else leave("Table closed, nobody was playing.") end
    end
    s.expiry = C_Timer.NewTimer(300, check)
end

function DR.GroupBusy() return current ~= nil end
function DR.GroupShown() return panel and panel:IsShown() or false end
function DR.LeaveGroup() if current then leave(nil, true) end end
function DR.ResumeGroup()
    if not current then return false end
    if Games.Fighting() then Games.AfterCombat(DR.ResumeGroup) else present(current) end
    return true
end

local function openTable(t)
    if DR.DismissOffers then DR.DismissOffers() end
    current = { sid = lobby.sid, lobby = true, rounds = t.rounds or 1, players = lobby.players, mode = t.mode, limit = t.limit, max = t.limit, stake = t.stake, gold = t.stake > 0, host = lobby.host }
    touch(current)
    DR.ResumeGroup()
    notify(current)
end

local settle, advance, closeSeries, renderScores, updateBreak, incoming, checkRoster
local function dropGone(s)
    if not lobby:IsHost() then return end
    for i in pairs(s.gone or {}) do
        if live(s) and s.waiting[i] then settle(s, i, 0) return end
    end
end
local function callNext(s)
    if s.mode ~= "group" or not lobby:IsHost() or not live(s) then return end
    local name = s.players[s.turn]
    if s.guests[identity(name)] then post(s, ("%s, /roll %d"):format(short(name), s.max)) end
end
local function beginRound(s, mask, players)
    local r = newRound(players or lobby.players, s)
    if not r or not seat(r, me()) then return leave("The table changed.") end
    stopTimers(s)
    r.mask, r.broadcast, r.lines = mask, s.broadcast, s.lines
    r.sid, r.host, r.channel, r.gone = lobby.sid, lobby.host, s.channel, {}
    r.guests, r.remote = lobby.guest or {}, lobby.remote or {}
    current = r
    touch(r)
    listen(nil)
    rolls:RegisterEvent("CHAT_MSG_SYSTEM")
    rolls:RegisterEvent("GROUP_ROSTER_UPDATE")
    if lobby:IsHost() then
        if r.mode == "group" then
            local order = names(r, r.pool, true)
            local lead = #order <= 110 and ("order is " .. order .. ". ") or ""
            post(r, lead .. ("%s starts, /roll %d"):format(short(r.players[1]), r.limit))
        else post(r, ("%d players in. Everyone /roll %d now."):format(#r.players, r.limit)) end
        if mask then
            if r.broadcast then DR.TableNext(mask) end
        elseif #r.players <= 10 then
            r.broadcast = true
            DR.TableStart(r.players, r.mode, r.limit, r.stake, r.rounds)
        end
    end
    if not mask or (panel and panel:IsShown() and not Games.Fighting()) then
        DR.ResumeGroup()
    elseif panel and panel.session == s then
        panel.session, panel.painted, panel.throw = r, nil, nil
    end
    notify(r)
    return r
end

local function outcome(s)
    return table.concat({s.winner, s.loser, s.high or 0, s.low or 0}, "~")
end

local function remaining(s)
    local list, count = {}, 0
    for k, name in ipairs(s.book.players) do
        local i = seat(s, name)
        if i and not s.gone[i] and not s.out[i] and lobby:Has(name) then
            list[k], count = "1", count + 1
        else list[k] = "0" end
    end
    if count >= 2 then return table.concat(list) end
end

local function repeatStart(s)
    if s.startPacket and current == s and lobby:IsHost() then
        lobby:Send("N", s.round, s.mask, s.startPacket)
        s.startPacket = nil
    end
end

function closeSeries(s)
    if current ~= s then return end
    if s.done and series(s) and lobby:IsHost() then
        lobby:Send("E", s.round, outcome(s))
        if moreRounds(s) then post(s, "session ended.") end
    end
    stopTimers(s)
    silence()
    endBroadcast(s)
    current = nil
    local early = s.done and moreRounds(s) and lobby:IsHost()
    lobby:Leave(not early)
    notify(s)
end

function advance(s)
    if current ~= s or not s.done or not lobby:IsHost() or not moreRounds(s) or Games.Fighting() then return end
    local mask = remaining(s)
    local players = nextPlayers(s, mask)
    if not players then return closeSeries(s) end
    local result = outcome(s)
    lobby:Send("N", s.round + 1, mask, result)
    local r = beginRound(s, mask, players)
    if r then
        r.startPacket = result
        C_Timer.After(3, function() repeatStart(r) end)
    end
end

local function countdown(s)
    if current ~= s or not s.done or not lobby:IsHost() then return end
    s.nextTick = nil
    if Games.Fighting() or not panel or not panel:IsVisible() or panel.session ~= s then
        s.paused = true
    end
    if s.paused then return end
    s.seconds = math.ceil(s.deadline - GetTime())
    if s.seconds <= 0 then return advance(s) end
    if not panel.throw then updateBreak(panel, s) end
    s.nextTick = C_Timer.NewTimer(1, function() countdown(s) end)
end
local function pause(s, paused)
    if not s or s ~= current or not s.done or not lobby:IsHost() then return end
    if s.nextTick then s.nextTick:Cancel() s.nextTick = nil end
    s.paused = paused
    if not paused then
        s.deadline = GetTime() + 12
        countdown(s)
    end
    touch(s)
    notify(s)
end

local function finish(s)
    silence()
    if s.done then
        record(s)
        local winner, loser = s.players[s.winner], s.players[s.loser]
        local detail = s.mode == "group" and short(loser) .. " rolled a 1. "
            or ("%s %s, %s %s. "):format(short(winner), commas(s.high), short(loser), commas(s.low))
        local result = short(winner) .. " wins."
        if s.gold then
            result = series(s) and ("%s won %s from %s."):format(short(winner), money(amount(s)), short(loser))
                or ("%s owes %s %s."):format(short(loser), short(winner), money(amount(s)))
        end
        post(s, #detail + #result < 204 and detail .. result or result)
    else
        post(s, s.cancelled)
    end
    if current ~= s then return end
    if not s.done or not moreRounds(s) then return closeSeries(s) end
    touch(s)
    if lobby:IsHost() then
        if not remaining(s) then return closeSeries(s) end
        listen(s.channel)
        rolls:RegisterEvent("GROUP_ROSTER_UPDATE")
        s.deadline = GetTime() + 12
        countdown(s)
    end
end

local function publish(s, i, value)
    local count = s.count
    if s.done or s.cancelled then repeatStart(s) end
    if series(s) then lobby:Send("D", s.round, count, i, value)
    else lobby:Send("D", count, i, value) end
    local batch = s.recent or {}
    s.recent = batch
    batch[#batch + 1] = ("%02d%d"):format(i, value)
    if s.done or s.cancelled or #batch == (series(s) and 18 or 20) then
        if series(s) then lobby:Send("Y", s.round, count - #batch + 1, table.concat(batch, "."))
        else lobby:Send("Y", count - #batch + 1, table.concat(batch, ".")) end
        s.recent = nil
    elseif s.mode == "group" and s.turn ~= seat(s, me()) and not s.guests[identity(s.players[s.turn])] then
        C_Timer.After(4, function()
            if current == s and live(s) and s.count == count then
                if series(s) then lobby:Whisper(s.players[s.turn], "Y", s.round, count - #batch + 1, table.concat(batch, "."))
                else lobby:Whisper(s.players[s.turn], "Y", count - #batch + 1, table.concat(batch, ".")) end
            end
        end)
    end
end

function settle(s, i, value)
    local batch = s.batch
    if not apply(s, i, value) then return false end
    if seat(s, me()) == i then s.rolling = nil end
    if lobby:IsHost() then
        publish(s, i, value)
        if s.broadcast then DR.TableRoll(i, value, s.done) end
    end
    if s.done or s.cancelled then finish(s)
    else
        if s.mode == "group" then callNext(s)
        elseif s.batch ~= batch then
            if s.tied then post(s, ("everyone rolled %s. /roll %d again."):format(commas(s.tied), s.limit))
            else
                post(s, ("%s tied for %s. /roll %d again."):format(names(s, s.pool, true), s.phase == "high" and "highest" or "lowest", s.limit))
            end
        end
        touch(s)
        dropGone(s)
    end
    notify(s)
    return true
end

local function remove(i)
    local s = current
    if not s or not lobby:IsHost() or i == seat(s, me()) then return end
    if live(s) then
        settle(s, i, 0)
        return
    end
    local name = s.players[i]
    if not name or not s.lobby then return end
    local k = identity(name)
    if not (lobby.guest and lobby.guest[k]) then FDJ.Comm.Send("DRPG", "X~" .. s.sid, "WHISPER", name) end
    for j, member in ipairs(lobby.players) do
        if identity(member) == k then table.remove(lobby.players, j) break end
    end
    lobby.remote[k], lobby.hello[k], lobby.guest[k] = nil, nil, nil
    lobby:RefreshRoster()
    notify(s)
end

local function boundary(s, op, n, data)
    local mask
    if op == "N" then
        if n ~= s.round + 1 then return end
        mask, data = data:match("^([01]+)~(.+)$")
        if not mask then return end
    elseif n ~= s.round then return end
    local players = mask and nextPlayers(s, mask)
    if mask and not players then return end
    local w, l, hi, lo = data:match("^(%d+)~(%d+)~(%d+)~(%d+)$")
    w, l, hi, lo = tonumber(w), tonumber(l), tonumber(hi), tonumber(lo)
    if not s.players[w] or not s.players[l] or w == l or s.cancelled then return end
    if s.mode == "hilo" then
        if hi > s.limit or lo < 1 or hi <= lo then return end
    elseif hi ~= 0 or lo ~= 0 then return end
    if s.done then
        if data ~= outcome(s) then return end
    else
        s.done, s.winner, s.loser, s.waiting = true, w, l, {}
        if s.mode == "hilo" then s.high, s.low = hi, lo end
        s.last = nil
        record(s)
    end
    local mine = s.book.index[flat(me())]
    if not mask or not mine or mask:sub(mine, mine) ~= "1" then
        return closeSeries(s)
    end
    local r = beginRound(s, mask, players)
    if r and s.early then
        for _, msg in ipairs(s.early) do
            if current ~= r then break end
            incoming(lobby, msg[1], msg[2], r.host)
        end
    end
end

function incoming(L, op, text, from, private)
    local s = current
    if not s or s.sid ~= L.sid or #text > (op == "Y" and 236 or op == "N" and 92 or 60) then return end
    if series(s) and (op == "D" or op == "Y" or op == "W" or op == "N" or op == "E") then
        if s.lobby then return end
        local n, data = text:match("^(%d+)~(.+)$")
        n = tonumber(n)
        if not n then return end
        if op == "N" or op == "E" then
            if not L:IsHost() and identity(from) == identity(L.host) then boundary(s, op, n, data) end
            return
        end
        if n ~= s.round then
            if n == s.round + 1 and not L:IsHost() and identity(from) == identity(L.host)
                and moreRounds(s) and (op == "D" or op == "Y") then
                s.early = s.early or {}
                if #s.early < 48 then s.early[#s.early + 1] = { op, text } end
            end
            return
        end
        text = data
    end
    if L:IsHost() then
        local i = seat(s, from)
        if op == "W" and private and eligible(s, i) and L.remote[identity(s.players[i])] and not groupMember(from) then
            local batch, v = text:match("^(%d+)~(%d+)$")
            v = tonumber(v)
            if tonumber(batch) == s.batch and v and v >= 1 then settle(s, i, v) end
        end
        return
    end
    if identity(from) ~= identity(L.host) then return end
    if op == "X" and s.lobby then
        leave("the host took you off the table.")
    elseif (op == "D" or op == "Y") and live(s) then
        local count, data = text:match("^(%d+)~(.+)$")
        count = tonumber(count)
        if not count or count < 1 or count > s.count + 40 then return end
        s.pending = s.pending or {}
        if op == "D" then
            local index, value = data:match("^(%d+)~(%d+)$")
            index, value = tonumber(index), tonumber(value)
            if count <= s.count or not s.players[index] or value > s.limit then return end
            s.pending[count] = { index, value }
        else
            local batch = {}
            for part in (data .. "."):gmatch("([^.]*)%.") do
                local index, value = part:match("^(%d%d)(%d+)$")
                index, value = tonumber(index), tonumber(value)
                if #batch >= 20 or not s.players[index] or value > s.limit then return end
                batch[#batch + 1] = { index, value }
            end
            for k, item in ipairs(batch) do
                local n = count + k - 1
                if n > s.count and n <= s.count + 40 then s.pending[n] = s.pending[n] or item end
            end
        end
        while live(s) and s.pending[s.count + 1] do
            local p = s.pending[s.count + 1]
            s.pending[s.count + 1] = nil
            if not settle(s, p[1], p[2]) then break end
        end
    end
end

local function offerFrom(o)
    return o and not o.asked and FDJ.GroupChannel() or nil
end
lobby = Games.Party.Make("DRP", "High Low", {
    hello = 1, fastRelay = true, bulkStart = true, max = MAX_PLAYERS,
    offerLabel = function(terms)
        local t = readTerms(terms)
        if not t then return end
        local label = t.stake == 0 and Addon.Tr("%s, for fun"):format(Addon.Tr(NAMES[t.mode]))
            or t.mode == "group" and Addon.Tr("Group Deathroll for %s"):format(money(t.stake))
            or Addon.Tr("High Low, up to %s"):format(money(t.limit - 1))
        if not series(t) then return label end
        if t.stake > 0 then label = Addon.Tr("%s per round"):format(label) end
        return label .. "  ·  " .. roundLabel(t)
    end,
    hush = function(o)
        if panel and panel:IsShown() and panel.session and not current and identity(panel.session.host) == identity(o.host) then return true end
        return not DR.PopupsOn() or Games.Fighting() or IsInRaid() or (Games.OtherGameBusy("hilo") and Games.OtherGameBusy("deathroll")) or false
    end,
    onOffer = function(_, o)
        if not current then listen(offerFrom(o)) end
        if o then C_Timer.After(120, function() if not current and not Games.Party.Offer("DRP") then listen(nil) end end) end
        if panel and panel:IsShown() and panel.session then redraw(panel.session) end
    end,
    onJoined = function(L)
        local t = readTerms(L.terms)
        if P.Busy() or Games.Fighting() or not t then
            L:Leave()
            FDJ.Print(t and NAMES[t.mode] .. ": " .. Addon.Tr("finish your duel or fight first.") or "That table can't be joined.")
            return
        end
        L.label = NAMES[t.mode]
        listen(nil)
        openTable(t)
    end,
    canStart = function(L) return current ~= nil and current.lobby and valid(L.players) end,
    onStart = function(L) if current and current.sid == L.sid and current.lobby then beginRound(current) end end,
    onLobby = function(L)
        local s = current
        if not s or s.sid ~= L.sid or not s.lobby then return end
        if #L.players > MAX_PLAYERS or (#L.players >= 2 and not valid(L.players)) then return leave("The player list didn't come through.") end
        s.players = L.players
        touch(s)
        notify(s)
    end,
    onClosed = function(_, why) leave(why) end,
    onLeft = function(L, who)
        local s = current
        if not s or s.lobby or not L:IsHost() then return end
        local i = seat(s, who)
        if not i then return end
        s.gone[i] = true
        if s.done and not remaining(s) then closeSeries(s) else dropGone(s) end
    end,
    onMessage = incoming,
})

function DR.OpenTable(t, invited)
    if current then return DR.ResumeGroup() end
    if not validTerms(t) then return false end
    if P.Busy() or Games.Fighting() then
        FDJ.Print(NAMES[t.mode] .. ": " .. Addon.Tr("finish your duel or fight first."))
        return false
    end
    lobby.label = NAMES[t.mode]
    if not lobby:Host(true, termsOf(t)) then return false end
    openTable(t)
    local s = current
    s.channel = FDJ.GroupChannel()
    if s.channel then
        listen(s.channel)
        s.posted = true
        local join = series(s) and " Type 1 to join or -1 between rounds to leave." or " Type 1 to join."
        if t.mode == "group" then
            local stakes = s.gold and "for " .. money(t.stake) .. (series(s) and " per round" or "") or "for fun"
            post(s, stakes .. (". Take turns rolling lower from %d. Roll a 1 and %s."):format(t.limit,
                s.gold and "you pay the player before you" or "you lose") .. join)
        else
            local rules = s.gold and "everyone rolls 1-%d, the lowest pays the highest the difference."
                or "for fun. Everyone rolls 1-%d, highest wins."
            post(s, rules:format(t.limit) .. join)
        end
    end
    for _, n in ipairs(invited or {}) do lobby:Invite(n) end
    return true
end

chat:SetScript("OnEvent", function(_, _, text, sender, ...)
    if FDJ.Secret(text) or FDJ.Secret(sender) or type(text) ~= "string" or type(sender) ~= "string" then return end
    text = text:match("^%s*(%-?1)%s*$")
    if not text then return end
    local unit, who = groupMember(FDJ.Short(sender), (select(10, ...)))
    if not unit then return end
    local mine = flat(who) == flat(me())
    local s = current
    if not s then
        if text == "1" and mine and Games.Party.Offer("DRP") then Games.Party.JoinLatest() end
        return
    end
    if not lobby:IsHost() or mine then return end
    local i = seat(s, who)
    if s.done then
        if i and text == "-1" and s.guests[identity(s.players[i])] then
            s.gone[i] = true
            if not remaining(s) then closeSeries(s) end
        end
        return
    end
    if not s.lobby then return end
    if text == "1" and not i and #lobby.players < MAX_PLAYERS then
        local name = Games.Wire(who)
        local k = identity(name)
        if not k or #name > 64 or name:find("[~|!,%c]") then return end
        lobby.players[#lobby.players + 1] = name
        lobby.guest[k] = true
        lobby:RefreshRoster()
        touch(s)
        notify(s)
    elseif text == "-1" and i and lobby.guest[identity(s.players[i])] then
        remove(i)
    end
end)

function checkRoster(s)
    if current ~= s or s.lobby then return end
    if Games.InTransit and Games.InTransit() then
        C_Timer.After(3, function() checkRoster(s) end)
        return
    end
    s.checking = nil
    for i, name in ipairs(s.players) do
        local k = identity(name)
        if k ~= identity(me()) and not s.remote[k] and not s.out[i] then
            local unit = groupMember(name)
            local online = unit and (not UnitIsConnected or UnitIsConnected(unit))
            if not FDJ.Secret(online) and not online then s.gone[i] = true end
        end
    end
    if s.done and not remaining(s) then closeSeries(s) else dropGone(s) end
end
rolls:SetScript("OnEvent", function(_, event, text, ...)
    local s = current
    if not s or s.lobby then return end
    if event == "GROUP_ROSTER_UPDATE" then
        if lobby:IsHost() and not s.checking then
            s.checking = true
            C_Timer.After(4, function() checkRoster(s) end)
        end
        return
    end
    if not live(s) or FDJ.Secret(text) or type(text) ~= "string" then return end
    local who, value, lo, hi = P.parseRoll(text)
    if not who or lo ~= 1 or hi ~= s.max or not value or value < 1 or value > hi then return end
    local unit, full = groupMember(who)
    if unit then who = full end
    local i = seat(s, who)
    if not eligible(s, i) then return end
    local id = select(10, ...)
    if not FDJ.Secret(id) and type(id) == "number" and id > 0 then
        s.lines = s.lines or {}
        local slot = s.book.index[flat(who)]
        if s.lines[slot] == id then return end
        s.lines[slot] = id
    elseif s.lastText == text and GetTime() - s.lastAt < .25 then
        return
    end
    s.lastText, s.lastAt = text, GetTime()
    if lobby:IsHost() then
        if unit or not lobby.remote[identity(s.players[i])] then settle(s, i, value) end
    elseif lobby.viaRelay and flat(who) == flat(me()) and s.sent ~= s.batch then
        s.sent = s.batch
        if series(s) then lobby:Whisper(lobby.host, "W", s.round, s.batch, value)
        else lobby:Whisper(lobby.host, "W", s.batch, value) end
    end
end)

function act()
    local s = panel.session
    if not s or Games.Fighting() then return end
    if s ~= current then
        if s.audience or current then return end
        if identity(s.host) == identity(me()) then
            if series(s) then panel:Hide() DR.Menu(s.mode) return end
            local far = {}
            for i, n in ipairs(s.players) do
                if not s.out[i] and s.remote and s.remote[identity(n)] then far[#far + 1] = n end
            end
            DR.OpenTable(s, far)
        elseif Games.Party.Offer("DRP") then
            Games.Party.JoinLatest()
        end
        return
    end
    if s.done then return advance(s) end
    if s.lobby then
        if lobby:IsHost() then lobby:Start() end
        return
    end
    if not eligible(s, seat(s, me())) or not RandomRoll or s.rolling then return end
    local token = {}
    s.rolling = token
    notify(s)
    RandomRoll(1, s.max)
    C_Timer.After(4, function()
        if current == s and token == s.rolling then
            s.rolling, s.sent = nil, nil
            notify(s)
        end
    end)
end

local COL_W, ROW_H, SHOWN = 212, 22, 5
local WHITE = { 1, 1, 1 }

local function shareable(s)
    return s and s.done and not s.audience and not s.shared and seat(s, me()) and IsInGuild and IsInGuild() or false
end
local function shareTable()
    local s = panel.session
    if not (panel:IsShown() and shareable(s)) then return end
    local line = ("%s: %s beat %s%s, %s with %d players."):format(nameOf(s), short(s.players[s.winner]), short(s.players[s.loser]),
        s.gold and " for " .. money(amount(s)) or "", s.mode == "group" and s.count .. (s.count == 1 and " roll" or " rolls") or commas(s.high) .. " to " .. commas(s.low), #s.players)
    if #line > 255 or line:find("[|%c]") or not FDJ.Say(line, "GUILD") then
        FDJ.Print(Addon.Tr("%s: couldn't post to guild chat."):format(nameOf(s)))
        return
    end
    s.shared = true
    redraw(s)
end

local function buildRow(f)
    local row = CreateFrame("Frame", nil, f.list.content)
    row:SetHeight(ROW_H - 2)
    row.base = row:CreateTexture(nil, "BACKGROUND")
    row.base:SetAllPoints()
    row.base:SetColorTexture(1, 1, 1, .045)
    row.lit = Kit.Gradient(row, "HORIZONTAL", GOLD, .42, .04)
    row.lit:SetAllPoints()
    row.medal = row:CreateTexture(nil, "ARTWORK")
    row.medal:SetSize(15, 15)
    row.medal:SetPoint("LEFT", 6, 0)
    row.name = Kit.Text(row, 14, WHITE, "LEFT")
    row.value = Kit.Text(row, 16, WHITE, "RIGHT")
    row.drop = Kit.IconButton(row, "fc:x", 18, "Remove", function() if row.seat then remove(row.seat) end end)
    row.drop:SetPoint("RIGHT", -2, 0)
    return row
end

local GAIN = { .49, .94, .63 }
local function scoreText(parent, x, y, size, tone, align)
    local text = Kit.Text(parent, size, tone or WHITE, align)
    text:SetPoint(align or "LEFT", parent, "TOPLEFT", x, -y)
    return text
end

local function scoreList(parent, x, w, captions)
    local list = Kit.Scroller(parent)
    list:SetPoint("TOPLEFT", x, -104)
    list:SetWidth(w)
    list:SetPoint("BOTTOMLEFT", x, 48)
    list.rows = {}
    local rule = Kit.Gradient(parent, "HORIZONTAL", GOLD, .38, .08, "BORDER")
    rule:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 0, 1)
    rule:SetPoint("BOTTOMRIGHT", list, "TOPRIGHT", -10, 1)
    Addon.UIKit.PixelLine(rule)
    for _, col in ipairs(captions) do
        local h = scoreText(parent, x + col[2], 88, 13, PALE, col[3])
        Stage.Fit(h, Addon.Tr(col[1]), 13, col[4], 9)
    end
    return list
end

local function scoreRow(list, i, mark)
    local r = list.rows[i]
    if not r then
        r = CreateFrame("Frame", nil, list.content)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * 34)
        r:SetPoint("TOPRIGHT", 0, -(i - 1) * 34)
        r:SetHeight(33)
        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints()
        list.rows[i] = r
    end
    if mark then
        if not r.lit then
            r.lit = Kit.Gradient(r, "HORIZONTAL", GOLD, .17, .025, "BACKGROUND", 1)
            r.lit:SetAllPoints()
            r.mark = Kit.Line(r, "LEFT", mark, .92, 2, 2)
        end
        Kit.Paint(r.mark, mark, .92)
        r.lit:Show()
        r.mark:Show()
    elseif r.lit then
        r.lit:Hide()
        r.mark:Hide()
    end
    r:Show()
    r.bg:SetColorTexture(1, 1, 1, i % 2 == 1 and .045 or .017)
    return r
end

local function scoreHeight(list, n, reset)
    for i = n + 1, #list.rows do list.rows[i]:Hide() end
    list:SetContentHeight(n * 34)
    if reset then list:To(0) end
end

local function buildScores(f)
    local box = CreateFrame("Frame", nil, f.ui)
    box:SetSize(858, 424)
    box:SetPoint("CENTER", f.ui, "TOP", 0, -250)
    box:SetFrameLevel(f.ui:GetFrameLevel() + 38)
    box:EnableMouse(true)
    local shade = box:CreateTexture(nil, "BACKGROUND", nil, -5)
    shade:SetPoint("TOPLEFT", f.ui, "TOPLEFT", 0, f.tabs and -38 or 0)
    shade:SetPoint("BOTTOMRIGHT", f.ui, "TOPRIGHT", 0, -470)
    shade:SetColorTexture(.025, .022, .031, .82)
    Kit.Fill(box, { .052, .045, .066 }, 1)
    Kit.Edge(box, GOLD, .48)
    local head = Kit.Gradient(box, "HORIZONTAL", GOLD, .17, .01, "BACKGROUND", 2)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(56)
    local crown = box:CreateTexture(nil, "ARTWORK")
    crown:SetTexture(Games.Media .. "sk-crown")
    crown:SetSize(26, 26)
    crown:SetVertexColor(unpack(GOLD))
    crown:SetPoint("TOPLEFT", 18, -15)
    box.title = scoreText(box, 56, 28, 20, WHITE)
    box.count = scoreText(box, 794, 28, 15, PALE, "RIGHT")
    box.close = Kit.IconButton(box, "fc:x", 28, "Close", function() box:Hide() end)
    box.close:SetPoint("TOPRIGHT", -13, -14)
    box.ranks = scoreList(box, 18, 386, {
        { "Player", 36, "LEFT", 139 }, { "Wins", 202, "CENTER", 48 },
        { "Losses", 257, "CENTER", 55 }, { "Net gold", 366, "RIGHT", 76 },
    })
    box.payments = scoreList(box, 424, 422, {
        { "Who owes whom", 9, "LEFT", 280 }, { "Gold", 401, "RIGHT", 96 },
    })
    box.empty = Kit.Text(box, 16, PALE, "CENTER")
    box.empty:SetPoint("CENTER", box.payments, "CENTER", -5, 0)
    box.hint = Kit.Text(box, 13, SOFT, "CENTER")
    box.hint:SetPoint("CENTER", box, "BOTTOM", 0, 22)
    local rule = box:CreateTexture(nil, "BORDER")
    rule:SetPoint("BOTTOMLEFT", 18, 41)
    rule:SetPoint("BOTTOMRIGHT", -22, 41)
    Addon.UIKit.PixelLine(rule)
    rule:SetColorTexture(1, 1, 1, .1)
    f:HookScript("OnHide", function() box:Hide() end)
    box:Hide()
    return box
end

function renderScores(f, b)
    if not b or b.completed < 1 then return end
    if not f.ledger then f.ledger = buildScores(f) end
    local box = f.ledger
    local reset = box.book ~= b or not box:IsShown()
    if not reset and box.round == b.completed then return end
    box.book, box.round = b, b.completed
    box:Show()
    local title = "|cffffcf64" .. Addon.Tr(nameOf(b)) .. "|r  ·  " .. Addon.Tr("Leaderboard")
    Stage.Fit(box.title, title, 20, 525)
    Stage.Fit(box.count, Addon.Tr("Rounds") .. "   |cffffffff" .. commas(b.completed) .. "|r", 15, 191)
    local order, due, mine = {}, {}, b.index[flat(me())]
    for i in ipairs(b.players) do
        order[i] = i
        for j, g in pairs(b.debts[i]) do
            if g > 0 then due[#due + 1] = { from = i, to = j, gold = g, mine = i == mine or j == mine } end
        end
    end
    table.sort(order, function(i, j)
        if b.net[i] ~= b.net[j] then return b.net[i] > b.net[j] end
        if b.wins[i] ~= b.wins[j] then return b.wins[i] > b.wins[j] end
        if b.losses[i] ~= b.losses[j] then return b.losses[i] < b.losses[j] end
        return i < j
    end)
    table.sort(due, function(a, c)
        if a.mine ~= c.mine then return a.mine end
        if a.gold ~= c.gold then return a.gold > c.gold end
        if a.from ~= c.from then return a.from < c.from end
        return a.to < c.to
    end)
    local rows = math.min(8, math.max(3, #order, #due))
    local inset = (8 - rows) * 17
    box:SetHeight(152 + rows * 34)
    box:SetHitRectInsets(0, 0, -inset, -inset)
    local rank
    for i, k in ipairs(order) do
        local r, net, prev = scoreRow(box.ranks, i, k == mine and GOLD), b.net[k], order[i - 1]
        if not r.place then
            r.place = scoreText(r, 16, 16, 13, PALE, "CENTER")
            r.name = scoreText(r, 36, 16, 15)
            r.wins = scoreText(r, 202, 16, 15, WHITE, "CENTER")
            r.losses = scoreText(r, 257, 16, 15, PALE, "CENTER")
            r.net = scoreText(r, 366, 16, 15, WHITE, "RIGHT")
        end
        if not prev or b.net[prev] ~= net or b.wins[prev] ~= b.wins[k] or b.losses[prev] ~= b.losses[k] then rank = i end
        r.place:SetText(rank)
        r.place:SetTone(rank == 1 and GOLD or SOFT)
        Stage.Fit(r.name, paint(b.players[k]), 15, 137, 9)
        r.name:SetWidth(137)
        Stage.Fit(r.wins, commas(b.wins[k]), 15, 47, 9)
        Stage.Fit(r.losses, commas(b.losses[k]), 15, 49, 9)
        local text = net == 0 and "–" or (net > 0 and "+" or "-") .. money(math.abs(net))
        Stage.Fit(r.net, text, 15, 92, 9)
        r.net:SetTone(net == 0 and SOFT or net > 0 and GAIN or LOSS)
    end
    scoreHeight(box.ranks, #order, reset)
    for i, d in ipairs(due) do
        local tone = d.from == mine and LOSS or d.to == mine and GAIN or GOLD
        local r = scoreRow(box.payments, i, d.mine and tone)
        if not r.debtor then
            r.debtor = scoreText(r, 9, 16, 15)
            r.arrow = r:CreateTexture(nil, "ARTWORK")
            r.arrow:SetTexture(Games.Media .. "hl-arrow")
            r.arrow:SetSize(18, 18)
            r.arrow:SetRotation(-math.pi / 2)
            r.arrow:SetVertexColor(unpack(GOLD))
            r.arrow:SetPoint("LEFT", 143, 0)
            r.creditor = scoreText(r, 166, 16, 15)
            r.gold = scoreText(r, 401, 16, 15, GOLD, "RIGHT")
            r.debtor:SetWidth(131)
            r.creditor:SetWidth(131)
        end
        Stage.Fit(r.debtor, paint(b.players[d.from]), 15, 131, 9)
        Stage.Fit(r.creditor, paint(b.players[d.to]), 15, 131, 9)
        Stage.Fit(r.gold, money(d.gold), 15, 97, 9)
        r.gold:SetTone(tone)
    end
    scoreHeight(box.payments, #due, reset)
    box.empty:SetShown(#due == 0)
    Stage.Fit(box.empty, Addon.Tr(b.stake == 0 and "For fun" or "Nobody owes gold"), 16, 383)
    Stage.Fit(box.hint, Addon.Tr(b.stake == 0 and "Most wins first. Fewer losses break a tie."
        or "Each pair trades the difference at the end. Payments aren’t tracked."), 13, 814)
end

function DR.HasScores(mode) return lastBooks[mode] ~= nil end
function DR.ShowScores(mode)
    local f = DR._setup()
    if f and f:IsVisible() and lastBooks[mode] then renderScores(f, lastBooks[mode]) end
end


function updateBreak(f, s)
    if not s or current ~= s or not s.done or not lobby:IsHost() then return end
    local label = Addon.Tr("Next round")
    if not s.paused then label = label .. "   |cffffcf64" .. (s.seconds or 12) .. "s|r" end
    f.action:SetLabel(label)
    f.action:SetWidth(270)
    f.pause:SetLabel(s.paused and "Resume" or "Pause")
    f.pause:SetWidth(112)
end

local function buildTable()
    local f = Kit.Window("FojjiCoreDeathrollTable", "High Low", Stage.W, Stage.H)
    f:SetFrameStrata("DIALOG")
    f:HookScript("OnShow", function(self) Stage.Mount(self, self.spread) Stage.Cast(true) end)
    Games.Window(f, "hilo")
    P.shell(f)
    P.dress(f)
    Games.HeaderTools(f, {
        help = {
            "High Low: everyone rolls once. The lowest roll pays the highest roll the difference. Ties for first or last roll again, and the amount stays the same.",
            "Group Deathroll: take turns. If someone rolls 54, the next player rolls 1–54. Roll a 1 and you pay the player before you.",
            "Players without FojjiCore type 1 in chat to join, then /roll.",
            "Leave Rounds blank to keep playing. The host can pause or end the session between rounds.",
            "Check the leaderboard before trading. Wins between the same two players cancel out.",
        },
        closeTip = function()
            if f.session and f.session.audience then return "Stop watching." end
            if f.session and current == f.session then return "Your game continues. Type /fc gamble to return." end
        end,
        sound = P.SOUND,
    })
    local ui = Stage.Surface(f)
    f.hud = Stage.Hud(ui)
    local hud = f.hud
    local vs = CreateFrame("Frame", nil, hud.frame)
    vs:SetAllPoints()
    f.vs = vs
    vs.art = vs:CreateTexture(nil, "ARTWORK")
    vs.art:SetTexture(Games.Media .. "st-vs", nil, nil, "TRILINEAR")
    vs.art:SetSize(290, 145)
    vs.art:SetPoint("CENTER", vs, "TOPLEFT", 449, -96)
    vs.stake = Stage.Text(vs, 449, 198, 38, GOLD, "CENTER", 3)
    vs.terms = Stage.Text(vs, 449, 234, 16, WHITE)
    vs.names = { Stage.Text(vs, 129, 516, 24, WHITE, "CENTER", 3), Stage.Text(vs, 769, 516, 24, WHITE, "CENTER", 3) }
    f.trail = Stage.Text(hud.frame, 449, 102, 17, WHITE)
    f.top = Stage.Text(hud.frame, 449, 134, 18, WHITE)
    f.box = CreateFrame("Frame", nil, hud.frame)
    f.box:SetSize(420, 80)
    f.box:SetPoint("CENTER", hud.frame, "TOPLEFT", 449, -190)
    f.big = Kit.Text(f.box, 62, GOLD, "CENTER")
    f.big:SetPoint("CENTER")
    f.big:SetShadowColor(0, 0, 0, .9)
    f.big:SetShadowOffset(3, -3)
    f.low = Stage.Text(hud.frame, 449, 240, 16, WHITE)
    f.arrows = {}
    for i = 1, 3 do
        local t = hud.frame:CreateTexture(nil, "ARTWORK")
        t:SetSize(26, 26)
        f.arrows[i] = t
    end
    local box = CreateFrame("Frame", nil, hud.frame)
    f.card = box
    local back = box:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(.030, .025, .036, .90)
    Kit.Edge(box, GOLD, .34)
    f.list = Kit.Scroller(box)
    f.list:SetPoint("TOPLEFT", 4, -4)
    f.list:SetPoint("BOTTOMRIGHT", -4, 4)
    f.rows = {}
    f.wait = Stage.Text(hud.frame, 449, 507, 18, WHITE)
    f.action = Kit.Button(ui, "Start", 270, 48, act, "primary")
    Stage.Solid(f.action)
    Kit.SetFont(f.action.label, 21)
    f.action:SetPoint("CENTER", ui, "TOPLEFT", 449, -509)
    f.leave = Kit.Button(ui, "Leave", 140, 34, function()
        local s = panel.session
        if s == current then
            if live(s) then
                Kit.Confirm(lobby:IsHost() and "Close the table? Nobody wins." or "Leave the table?", function() if current == s then leave(nil, true) DR.Setup(true) end end)
                return
            end
            leave(nil, true)
        end
        if s and s.audience then panel:Hide() return end
        DR.Menu(s and s.mode or "hilo")
    end)
    f.leave:SetPoint("BOTTOMLEFT", 22, 11)
    f.endSession = Kit.Button(ui, "End session", 140, 34, function()
        local s = f.session
        if s and s == current and s.done and lobby:IsHost() then closeSeries(s) end
    end)
    f.endSession:SetPoint("BOTTOMLEFT", 22, 11)
    f.pause = Kit.Button(ui, "Pause", 112, 34, function()
        local s = f.session
        if s then pause(s, not s.paused) end
    end)
    f.pause:SetPoint("LEFT", f.action, "RIGHT", 10, 0)
    f.scores = Kit.Button(ui, "Leaderboard", 138, 34, function()
        local s = f.session
        if f.ledger and f.ledger:IsShown() then f.ledger:Hide() return end
        if not s or not s.book then return end
        if s.done and current == s and lobby:IsHost() then pause(s, true) end
        renderScores(f, s.book)
    end)
    f.scores:SetPoint("BOTTOMLEFT", 170, 11)
    for _, b in ipairs({ f.endSession, f.pause, f.scores }) do Kit.SetFont(b.label, 14) end
    f.more = Kit.Button(ui, "Add players", 130, 34, function(self)
        local s = current
        if not s or not s.lobby or not lobby:IsHost() then return end
        Games.PeopleMenu(self, function(n)
            if current ~= s or not s.lobby then return end
            lobby:Invite(n)
        end, function(n) return seat(s, n) ~= nil or (lobby.invited and lobby.invited[identity(n)] ~= nil) end)
    end)
    f.more:SetPoint("BOTTOMRIGHT", -22, 11)
    f.share = Kit.Button(ui, "Share to guild", 150, 34, shareTable, nil, "fc:icon-export")
    f.share:SetPoint("BOTTOMRIGHT", -22, 11)
    f.trade = Kit.Button(ui, "Trade", 80, 34, function()
        local s = panel.session
        if s and s.done then DR.Trade(s.players[s.winner]) end
    end)
    for _, b in ipairs({ f.leave, f.more, f.share, f.trade }) do Kit.SetFont(b.label, 14) end
    f.crowd = Stage.Tiles(ui, 8, 8, 30, 4)
    f.crowd:SetPoint("CENTER", ui, "BOTTOMLEFT", 484, 28)
    f.eye = Kit.Glyph(f.crowd, "fc:icon-eye", 18, SOFT)
    f.eye:SetPoint("RIGHT", f.crowd, "LEFT", -12, 0)
    f:HookScript("OnShow", function() if f.session then redraw(f.session) end end)
    f:HookScript("OnHide", function()
        if f.ledger then f.ledger:Hide() end
        if current and current == f.session and current.done and lobby:IsHost() then pause(current, true) end
        f.throw, f.held = nil, nil
        f.hud.fall = nil
        DR.Hush()
        if f.session and f.session.audience and DR.LeaveWatch then DR.LeaveWatch() end
    end)
    return f
end

local function order(s, cols)
    local list = {}
    for i in ipairs(s.players) do list[i] = i end
    if s.lobby or s.mode == "group" then return list end
    local long = #list > cols * SHOWN
    local chase = long and s == current and lobby:IsHost()
    local function rank(i)
        if s.winner == i then return 3e9 end
        if s.loser == i then return long and 2e9 or -1 end
        if s.out[i] then return -2 end
        if chase and s.waiting[i] then return 2e9 end
        local v = s.scores[i]
        if not v then return 0 end
        return v * 1000 + (s.high and s.again[i] and math.min(999, math.floor(s.again[i] / s.limit * 999)) or 0)
    end
    table.sort(list, function(a, b)
        local x, y = rank(a), rank(b)
        if x ~= y then return x > y end
        return a < b
    end)
    return list
end

local function has(list, i)
    for _, k in ipairs(list or {}) do if k == i then return true end end
    return false
end
local function standings(s)
    if s.mode == "group" or s.lobby or s.cancelled or s.high then return end
    local low, high
    for i, v in pairs(s.scores) do
        if not s.out[i] then
            if not low or v < low then low = v end
            if not high or v > high then high = v end
        end
    end
    if low ~= high then return high, low end
end

local function paintRows(s, mine, high, low)
    local f = panel
    local n = #s.players
    local on = n >= 3 or s.lobby and n >= 2
    f.card:SetShown(on)
    if not on then return end
    local wide = f.wide == s
    local cols = not wide and n > SHOWN and 2 or 1
    local list = order(s, cols)
    local host = s == current and lobby:IsHost()
    local lines = math.ceil(n / cols)
    local w = wide and COL_W * 2 + 6 or cols == 2 and COL_W or 270
    local shown = math.min(lines, SHOWN)
    f.card:ClearAllPoints()
    f.card:SetPoint("TOP", f.hud.frame, "TOPLEFT", 449, -(358 + math.floor((SHOWN - shown) * ROW_H / 2)))
    f.card:SetSize(cols * w + (cols - 1) * 6 + 8 + (lines > SHOWN and 10 or 0), shown * ROW_H + 8)
    local target
    for k, i in ipairs(list) do
        local row = f.rows[k]
        if not row then
            row = buildRow(f)
            f.rows[k] = row
        end
        local col, line = (k - 1) % cols, math.floor((k - 1) / cols)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", col * (w + 6), -line * ROW_H)
        row:SetWidth(w)
        row:Show()
        row.seat = i
        local name = s.players[i]
        local out = s.out and s.out[i]
        local top = s.winner == i or not s.done and (has(s.highs, i) or high and s.scores[i] == high)
        local bottom = s.loser == i or not s.done and (has(s.lows, i) or low and s.scores[i] == low)
        row.medal:SetShown(not out and (top or bottom) and s.mode ~= "group" or s.done and (top or bottom) or false)
        row.medal:SetTexture(top and Games.Media .. "sk-crown" or P.SKULL)
        local x = row.medal:IsShown() and 26 or 8
        local can = host and i ~= mine and (s.lobby or live(s) and s.waiting[i])
        row.drop:SetShown(can and true or false)
        local score = s.scores and s.scores[i]
        local again = score and s.mode ~= "group" and s.again and s.again[i]
        local value, tone = "", WHITE
        if s.lobby then value, tone = i == 1 and "Host" or "", GOLD
        elseif out then value, tone = "Out", SOFT
        elseif s.mode == "group" and live(s) and s.turn == i then value, tone = "Rolling", GOLD
        elseif live(s) and s.waiting[i] then value, tone = score and commas(score) .. "  again" or "To roll", PALE
        elseif score then
            value = commas(score) .. (again and "  then " .. commas(again) or "")
            tone = top and GOLD or bottom and LOSS or WHITE
        end
        row.value:ClearAllPoints()
        row.value:SetPoint("RIGHT", can and -22 or -8, 0)
        local size = s.lobby and 13 or (score and not again and not s.waiting[i]) and 16 or 13
        Stage.Fit(row.value, value, size, 110)
        row.value:SetTone(tone)
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", x, 0)
        local room = w - x - (can and 26 or 14) - (value == "" and 0 or math.ceil(row.value:GetUnboundedStringWidth()) + 6)
        Stage.Fit(row.name, paint(name) .. (i == mine and "  |cffb8b2acyou|r" or ""), 14, room, 9)
        if not wide and row.name:GetUnboundedStringWidth() > room then
            f.wide = s
            return paintRows(s, mine, high, low)
        end
        local lit = live(s) and (s.mode == "group" and s.turn == i or s.mode ~= "group" and s.last == i) or false
        row.lit:SetShown(lit)
        if lit or s.done and s.loser == i then target = line end
        row:SetAlpha(out and .5 or 1)
    end
    for k = n + 1, #f.rows do f.rows[k]:Hide() f.rows[k].seat = nil end
    f.list:SetContentHeight(lines * ROW_H)
    if target and s.mode == "group" and lines > SHOWN then
        f.list:To((target - 2) * ROW_H)
    elseif f.ranked ~= s or f.rankedBatch ~= s.batch or f.rankedDone ~= s.done then
        f.ranked, f.rankedBatch, f.rankedDone = s, s.batch, s.done
        f.list:To(0)
    end
end

local function seats(s, mine)
    local f, n = panel, #s.players
    if f.cast ~= s then f.cast, f.L, f.R = s, nil, nil end
    local function other(i)
        if mine and mine ~= i and not (s.out and s.out[mine]) then return mine end
        for k = 1, n do if k ~= i and not (s.out and s.out[k]) then return k end end
    end
    if s.lobby then return mine or 1, n > 1 and (n ~= (mine or 1) and n or n - 1) or nil end
    if s.mode == "group" then
        local t, p = s.done and s.loser or s.turn, s.done and s.winner or beside(s, s.turn or 1, -1)
        if not f.L then
            if t == mine then f.L, f.R = t, p else f.L, f.R = p, t end
        elseif f.L == p then f.R = t
        elseif f.R == p then f.L = t
        elseif f.L == t then f.R = p
        elseif f.R == t then f.L = p
        else f.L, f.R = p, t end
        return f.L, f.R
    end
    if n == 2 then
        local a = mine or 1
        return a, 3 - a
    end
    local hi, lo
    for i = 1, n do
        local v = s.scores[i]
        if v and not s.out[i] then
            if not hi or v > s.scores[hi] then hi = i end
            if not lo or v < s.scores[lo] then lo = i end
        end
    end
    hi, lo = s.winner or s.highs and s.highs[1] or hi, s.loser or s.lows and s.lows[1] or lo
    if not hi then hi = mine or 1 end
    if not lo or lo == hi then lo = s.lows and s.lows[2] or other(hi) end
    return hi, lo
end

local function headline(s, mine)
    if s.cancelled then return "", "Game over", s.cancelled, SOFT end
    if s.done then
        local winner, loser = s.players[s.winner], s.players[s.loser]
        local won, lost = mine == s.winner, mine == s.loser
        local tone = won and GOLD or lost and LOSS or GOLD
        local one = s.mode == "group" and (lost and Addon.Tr("You rolled a 1") or Addon.Tr("%s rolled a 1"):format(paint(loser))) or ""
        local result = won and "You win" or lost and "You lost" or Addon.Tr("%s wins"):format(short(winner))
        if s.gold then
            if s.mode ~= "group" then one = "|cffffcf64" .. commas(s.high) .. "|r  -  |cffff7761" .. commas(s.low) .. "|r" end
            if series(s) then return result, money(amount(s)), one, tone end
            local who = lost and Addon.Tr("You pay %s"):format(paint(winner)) or won and Addon.Tr("%s pays you"):format(paint(loser)) or Addon.Tr("%s pays %s"):format(paint(loser), paint(winner))
            return who, money(amount(s)), one, tone
        end
        return one, result, "", tone
    end
    local left = waitingList(s)
    local open = #left
    for k = #left, 1, -1 do if left[k] == mine then table.remove(left, k) end end
    local mineToRoll = eligible(s, mine)
    local who = #left == 0 and "" or #left <= 2 and Addon.Tr("Waiting for %s"):format(names(s, left)) or Addon.Tr("%d of %d rolled"):format(#s.pool - open, #s.pool)
    if s.phase ~= "all" then
        return s.phase == "high" and "Tied for highest" or "Tied for lowest", mineToRoll and "Roll again" or "Rolling again", mineToRoll and "" or who, mineToRoll and GOLD or WHITE
    end
    if s.batch > 1 and open == #s.pool then return "Everyone tied", "Roll again", "", GOLD end
    if mineToRoll then return "", "Your roll", "", GOLD end
    return "", #left == 1 and Addon.Tr("%s's roll"):format(short(s.players[left[1]])) or "Rolling", #left == 1 and "" or who, WHITE
end

local function paint_(s)
    local f = panel
    local hud = f.hud
    local host = s == current and lobby:IsHost()
    local mine = not s.audience and seat(s, me()) or nil
    local over = s.done or s.cancelled
    local open = s.lobby and not s.cancelled
    local group = s.mode == "group"
    local title = nameOf(s) .. (s.audience and "  ·  " .. Addon.Tr("Spectating") or "")
    if series(s) then
        title = title .. "    |cffffcf64" .. roundLabel(s) .. "|r"
    end
    if f.title:GetText() ~= title then f.title:SetText(title) end
    f.spread = (#s.players >= 3 or s.lobby) and 320 or 260
    Stage.Mount(f, f.spread)
    local L, R = seats(s, mine)
    local high, low = standings(s)
    local pair = { L, R }
    local hexes = {}
    for i = 1, 2 do hexes[i] = pair[i] and P.hexOf(s.players[pair[i]]) or "bfa58a" end
    if P.apart(hexes[1], hexes[2]) < .45 then
        local best, most = hexes[2], -1
        for _, c in ipairs(P.SPARE) do
            local d = P.apart(c, hexes[1])
            if d > most then best, most = c, d end
        end
        hexes[2] = best
    end
    f.vs:SetShown(open and true or false)
    hud:Bars(not open)
    for i, fighter in ipairs({ Stage.left, Stage.right }) do
        local k = pair[i]
        local r, g, b = P.rgbOf(hexes[i])
        fighter:Set(k and s.players[k], r, g, b)
        local lit = k ~= nil and (open or live(s) and s.waiting[k] or s.done and s.winner == k)
        fighter:Light(lit and true or false)
        fighter.idle = open and P.MOODS.ready or live(s) and (group and s.max <= 20 and (s.turn == k and P.MOODS.scared or P.MOODS.smug) or P.MOODS.wait) or nil
        if open then Stage.Fit(f.vs.names[i], k and "|cff" .. hexes[i] .. short(s.players[k]) .. "|r" or "", 24, 244)
        elseif k then
            local v = s.scores and s.scores[k]
            local again = v and not group and s.again and s.again[k]
            local share = v and (group and math.log(v) / math.log(math.max(2, s.limit)) or v / s.limit) or group and 1 or 0
            local top = has(s.highs, k) or high and v == high
            local bottom = has(s.lows, k) or low and v == low
            local note = not group and (again and "Then rolled " .. commas(again) or top and Addon.Tr("Highest") or bottom and Addon.Tr("Lowest")) or ""
            hud:Side(i, short(s.players[k]), hexes[i], v and commas(v) or "", share, note)
            hud.bars[i].note:SetTone(bottom and LOSS or GOLD)
            hud.bars[i].value:SetTone(s.done and (s.loser == k and LOSS or s.winner == k and GOLD) or group and v and P.heat(v) or WHITE)
        else hud:Side(i, "", hexes[i], "", 0) end
    end
    if open then
        hud:Stake(nil)
        Stage.Fit(f.vs.stake, s.gold and money(group and s.stake or s.limit) or "For fun", 38, 330)
        f.vs.stake:SetTone(s.gold and GOLD or PALE)
        f.vs.terms:SetText(group and "Starts at " .. commas(s.limit) or "Everyone rolls 1–" .. commas(s.limit))
    else
        local text = not s.gold and "For fun" or (group or s.high) and money(amount(s)) or money(s.limit - 1)
        hud:Stake(text, s.gold and not group and not s.high and not s.cancelled and "at most" or nil)
        hud.stake:SetTone(s.gold and GOLD or PALE)
    end
    local playing = group and live(s)
    hud:Odds(playing and s.max)
    if group then
        P.trail(s, f.trail)
    elseif s.last and not over then
        local v = s.again[s.last] or s.scores[s.last] or s.tied
        local colour = v == high and "ffcf64" or v == low and "ff7761" or "fff2dc"
        local line = v and paint(s.players[s.last]) .. "  ·  |cff" .. colour .. commas(v) .. "|r" or ""
        Stage.Fit(f.trail, line, 19, 360)
    else Stage.Fit(f.trail, "", 19, 360) end
    hud.halo:SetShown(not open)
    if playing then
        local yours = eligible(s, mine)
        hud:Line(yours and "Your turn" or Addon.Tr("%s's turn"):format(short(s.players[s.turn])), yours and GOLD or WHITE)
        hud:Number(commas(s.max), P.heat(s.max))
        hud:Note("Chance of a 1   |cff" .. (s.max <= 5 and "ff6a50" or s.max <= 20 and "ffa040" or "ffcf64") .. DR.RiskText(s.max) .. "|r")
    else
        hud:Line("")
        hud:Number(nil)
        hud:Note("")
    end
    local a, b, c, tone = "", "", "", WHITE
    if not open and not playing then a, b, c, tone = headline(s, mine) end
    Stage.Fit(f.top, a, 18, 430)
    Stage.Fit(f.big, b, s.done and 62 or 44, 330, 20)
    f.big:SetTone(tone)
    Stage.Fit(f.low, c, 16, 430)
    local flow = s.done and s.gold and (s.winner == L and -1 or s.winner == R and 1)
    for i, t in ipairs(f.arrows) do
        t:SetShown(flow and true or false)
        if flow then
            t:SetTexture(P.UI .. (flow == 1 and "icon-chevron-right" or "icon-chevron-left"))
            t:SetVertexColor(tone[1], tone[2], tone[3], 1.15 - i * .28)
            t:ClearAllPoints()
            t:SetPoint("CENTER", f.hud.frame, "TOPLEFT", 449 + flow * (math.ceil(f.big:GetUnboundedStringWidth()) / 2 + 10 + (4 - i) * 17), -190)
        end
    end
    paintRows(s, mine, high, low)
    Stage.Danger(playing and (s.max <= 5 and .62 or s.max <= 20 and .40 or s.max <= 50 and .18 or 0) or 0)
    if not s.paid then Stage.Pot(s.gold and (group and s.stake or s.limit) or nil) end
    local label, enabled, wait
    local intermission = s == current and s.done
    if intermission then
        if host then label, enabled = "Next round", true
        else wait = Addon.Tr("Waiting for %s to start"):format(short(s.host)) end
    elseif s == current and s.lobby then
        if host then label, enabled = "Start rolling", #s.players >= 2
        else wait = Addon.Tr("Waiting for %s to start"):format(short(s.host)) end
    elseif live(s) then
        if eligible(s, mine) then label, enabled = s.rolling and "Rolling..." or "Roll 1–" .. commas(s.max), not s.rolling end
    elseif over and not s.audience and not current then
        local o = Games.Party.Offer("DRP")
        if identity(s.host) == identity(me()) then label, enabled = series(s) and "New session" or "New round", true
        elseif o and identity(o.host) == identity(s.host) then label, enabled = "Join next round", true end
    end
    f.action:SetShown(label ~= nil)
    if label then
        f.action:SetLabel(label)
        f.action:SetWidth(270)
        f.action:SetEnabled(enabled and true or false)
    end
    Stage.Fit(f.wait, wait or "", 18, 380)
    f.leave:SetLabel(s.audience and "Stop watching" or intermission and "Leave table" or over and "Back to menu" or host and "Close table" or "Leave table")
    f.leave:SetWidth(140)
    f.leave:SetShown(not (host and intermission))
    f.endSession:SetShown(host and intermission and true or false)
    f.pause:SetShown(host and intermission and true or false)
    f.scores:SetShown(s.book and s.book.completed > 0 or false)
    if host and intermission then updateBreak(f, s) end
    if f.ledger and f.ledger:IsShown() then
        if live(s) and eligible(s, mine) then f.ledger:Hide()
        else renderScores(f, s.book) end
    end
    f.more:SetShown(host and s.lobby and true or false)
    f.share:SetShown(s.done and not s.audience and mine and IsInGuild and IsInGuild() and true or false)
    f.share:SetEnabled(not s.shared)
    f.share:SetLabel(s.shared and "Shared" or "Share to guild")
    f.trade:SetShown(not series(s) and s.done and s.gold and mine == s.loser and DR.UnitOf(s.players[s.winner]) and true or false)
    f.trade:ClearAllPoints()
    if f.share:IsShown() then f.trade:SetPoint("RIGHT", f.share, "LEFT", -8, 0) else f.trade:SetPoint("BOTTOMRIGHT", -22, 11) end
    local list = P.crowdOf({ id = s.id or DR.FeedOf(s.host) })
    f.crowd:Fill(list, nil, true)
    f.crowd:SetShown(#list > 0)
    f.eye:SetShown(#list > 0)
end

local function seatOf(s, i)
    local name = i and s.players[i]
    if not name then return end
    if P.same(Stage.left.who, name) then return Stage.left end
    if P.same(Stage.right.who, name) then return Stage.right end
end
local function visible(s) return panel and panel.session == s and panel:IsVisible() and Stage.Mounted(panel) end

local function celebrate(s)
    local f = panel
    local win, lose = seatOf(s, s.winner), seatOf(s, s.loser)
    Games.Pop(f.box, 1.3, .3)
    if s.mode ~= "group" then
        DR.Verdict(f, s.players[s.winner], s.players[s.loser], s.gold)
        if lose then lose:Act("cry") end
        if win then win:Celebrate() end
    end
    if win then
        if s.gold and not s.paid then
            s.paid = true
            Stage.Coins(win.dir, s.mode ~= "group" and lose and lose.dir or nil)
        end
        for i = 0, 2 do C_Timer.After(i * .28, function() if visible(s) then Stage.Burst(450 - win.dir * f.spread + math.random(-60, 60), 190 + math.random(-30, 40), 12, 1, .82, .25, 170) end end) end
        C_Timer.After(2.4, function() if visible(s) and s.done then win:Act("dance") end end)
    end
    if lose and s.mode ~= "group" then C_Timer.After(2.8, function() if visible(s) and s.done then lose:Act("beg") end end) end
end

local function landed(s, i, value)
    local f = panel
    f.throw, f.held = nil, nil
    if not visible(s) then return end
    local group = s.mode == "group"
    if group and s.done then
        f.throw = true
        local hud = f.hud
        P.trail(s, f.trail)
        hud:Line("")
        hud:Note("")
        hud:Number("1", P.RED, 96)
        Games.Pop(hud.box, 1.7, .32)
        Stage.Flash(1, .12, .05)
        Stage.Shake()
        Stage.Danger(.62)
        Stage.Burst(449, 196, 34, 1, .28, .10, 260)
        local win, lose = seatOf(s, s.winner), seatOf(s, s.loser)
        if lose then lose:Act("die") end
        if win then win:Celebrate() end
        DR.Verdict(f, s.players[s.winner], s.players[s.loser], s.gold)
        C_Timer.After(1.25, function()
            if not visible(s) or not f.throw then return end
            f.throw, f.held = nil, nil
            paint_(s)
            celebrate(s)
        end)
        return
    end
    paint_(s)
    if s.done then celebrate(s) return end
    local who = seatOf(s, i)
    if group then
        Games.Pop(f.hud.box, value <= 20 and 1.42 or 1.24, .24)
        Games.Glint(f.hud.number, value <= 5 and "fire" or "ivory", 92)
        if value <= 5 then
            if s.from[i] > 5 then Stage.Flash(1, .22, .06) Stage.Shake() end
            Stage.Burst(449, 196, s.from[i] > 5 and 16 or 7, 1, .4, .1, 170)
        elseif value <= 20 then Stage.Burst(449, 196, 9, 1, .62, .2, 120) end
        local foe = seatOf(s, s.turn)
        if value <= 20 and foe then foe:Act("beg") end
        if value <= 20 and who then who:Act("laugh") end
    else
        Games.Glint(f.trail, "gold", 84)
        if who then
            local bar = f.hud.bars[who == Stage.left and 1 or 2]
            Games.Pop(bar.value, 1.24, .24)
            local share = value / s.limit
            who:Act(share > .7 and "cheer" or share < .3 and "cry" or "talk")
        end
    end
end

function redraw(s)
    local f = panel
    if f.throw and f.session == s and not s.cancelled and s.count == f.painted then f.held = true return end
    if not visible(s) then return end
    if s.cancelled and f.throw then f.throw, f.hud.fall = nil, nil Stage.Clear() end
    if not s.lobby and f.painted ~= s.count then
        local first = f.painted == nil
        f.painted = s.count
        local i = s.last
        local value = i and (s.mode ~= "group" and s.again and s.again[i] or s.scores[i] or s.tied)
        if i and value and not first then
            local group = s.mode == "group"
            local who = seatOf(s, i)
            local one = group and value == 1
            if f.throw then f.throw, f.hud.fall = nil, nil Stage.Clear() end
            DR.Dice("roll", f)
            if who and (group or #s.players == 2) then who:Roll() end
            if Games.Motion() and (group or #s.players == 2) then
                f.throw = true
                f.action:Hide()
                f.hud:Line(group and Addon.Tr("%s rolls"):format(paint(s.players[i])) or "")
                f.hud:Note("")
                if group then
                    f.hud:Tone(WHITE)
                    f.hud:Fall(s.from[i], value)
                end
                Stage.Throw(who and who.dir or 1, one, function() landed(s, i, value) end)
                return
            end
            Stage.Throw(who and who.dir or (i % 2 == 0 and 1 or -1), one)
            if s.done then
                paint_(s)
                if group then DR.Verdict(f, s.players[s.winner], s.players[s.loser], s.gold) end
                local lose = group and seatOf(s, s.loser)
                if lose then lose:Act("die") end
                celebrate(s)
            else landed(s, i, value) end
            return
        end
    end
    paint_(s)
end

function DR.CrowdChanged(id)
    local s = panel and panel.session
    if s and visible(s) and not panel.throw and (s.id or DR.FeedOf(s.host)) == id then paint_(s) end
end

function present(s)
    if not panel then panel = buildTable() end
    if panel.session ~= s then
        if panel.ledger then panel.ledger:Hide() end
        if panel.session and panel:IsVisible() then DR.Hush() end
        panel.wide = nil
        panel.painted = not s.lobby and s.count == 0 and 0 or nil
        panel.throw, panel.held = nil, nil
        panel.hud:Fresh()
        if Stage.root then Stage.Clear() end
    end
    local new = panel.session ~= s
    panel.session = s
    panel.gameKey = not s.audience and (s.mode == "group" and "deathroll" or "hilo") or nil
    if panel:IsShown() then
        if new then Stage.left:Stand() Stage.right:Stand() end
        redraw(s)
    else
        panel:Show()
        if new then Stage.left:Stand() Stage.right:Stand() end
    end
    if new and not s.lobby and live(s) and s.count == 0 then DR.Fight(panel) end
end
function DR._group() return current, panel, lobby end
function DR._present(s) present(s) end

function DR.TableOpen(mode)
    local s = current or (DR.GroupShown() and panel.session)
    return s and s.mode == mode or false
end
function DR.TableStatus(mode, st)
    local s = current
    if s and s.mode == mode then
        local mine = eligible(s, seat(s, me()))
        st.badge = mine and "turn" or "live"
        st.badgeText = mine and "Your roll" or s.lobby and "Open table" or "Game on"
    elseif not s and DR.TableOpen(mode) and panel.session.audience then
        st.badge, st.badgeText = "live", "Spectating"
    end
    return st
end

Games.Register({
    key = "hilo", name = "High Low", category = "party", order = 11, players = "2-40",
    desc = "Everyone rolls. Lowest pays highest the difference.",
    slash = { "highlow", "hilo", "higher", "hl" },
    theme = "hilo", cover = "cover-deathroll",
    icon = "Interface\\Icons\\INV_Misc_Dice_01",
    open = function() DR.Menu("hilo") end,
    isOpen = function() return (DR.GroupShown() and DR.TableOpen("hilo")) or DR.MenuShown() == "hilo" end,
    status = function() return DR.TableStatus("hilo", {}) end,
})
