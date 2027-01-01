local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
local SKT = Games.Sketch
local SK = Games.SkillCheck
if not (FDJ and SKT and SKT.NewCanvas and SKT.WordList and SK and SK.FX and Games.Register and Games.Loop and Games.Party) then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local FX = SK.FX

-- Draw Aggro, part three: the game and its window.
--
-- One player draws a word, the others guess it. With no game on, the canvas is yours to doodle on.
--
-- WHO DECIDES WHAT. The host keeps the order of play; the artist keeps the word.
--   host    "T~n~rounds~secs~set~artist~version~scores"   turn n begins, this seat draws, here are the totals
--           "X~n~why~points"                              the turn is called off (the artist left or went quiet)
--           "F~why~scores"                                the game is over
--           "Y~n~rounds~secs~set~artist~stage~names~scores"   for someone who came back after a reload
--                                                         (stage 1: a turn is being drawn, 2: a word is being chosen)
--   artist  "W~n~shelf~salt~shape~elapsed~hints~prints"   a word is chosen: the clock starts
--           "D~n~at~text"                                 the piece of the drawing that follows its first `at`
--                                                         characters (see SketchCanvas.lua)
--           "H~n~place~letter"                            a letter is given away
--           "E~n~length~points~word"                      the turn is over: how long the drawing is, the word,
--                                                         and what everyone earned
--   anyone  "G~n~text"                                    a wrong guess, for everyone's log
--           "C~n~tenths~proof"                            "I have it", with how long it took
--           "Q~n~have"                                    "send me the drawing again from character have + 1" (n 0: "where are we?")
-- Opening, joining and leaving the lobby is Games.Party's own O / J / P / L / S / Z.
--
-- THE WORD NEVER TRAVELS until the turn is over. W carries fingerprints only: one of the word, and one
-- of each near miss (a letter missing, two swapped). A guess is checked on the guesser's own screen: a
-- match sends C with a proof only someone holding the word could make, a near miss shows "so close"
-- and is sent nowhere, and anything else goes out as G. The artist checks each proof and does the sums.
--
-- THE THROTTLE. The game client allows a burst of about ten addon messages and then one a second.
-- Everything but the drawing goes through one small allowance (six, refilled every 1.15 seconds): a
-- guess is refused without it, and only the few messages that run the game may borrow.
-- The drawing goes out on the bulk lane (see Base/Comm.lua), which has several times that to spend. A
-- piece is sent every FLUSH seconds while the lane has room, and as soon as it has room when it has
-- not, so what waits is always in the encoder (where the pen can see it and draw more coarsely) and
-- never in a queue. A player outside the group costs a whisper for every piece, so pieces are fewer
-- and fuller the more of those there are.

local floor, min, max, sin = math.floor, math.min, math.max, math.sin
local MEDIA = Games.Media
local GLOW = "Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft"
local CW, CH = SKT.CW, SKT.CH
-- three columns under a strip for the clock and the word: the players, the page in its frame with the
-- paint box under it, and the guesses
local W, H = 994, 598
local SIDE_W, RIGHT_W, EDGE = 184, 226, 6
local COL_Y, DOCK_H = -112, 60
local CX, CY = 16 + SIDE_W + 10 + EDGE, COL_Y - EDGE
local COL_H = CH + 2 * EDGE + 10 + DOCK_H
local ROW_W = SIDE_W - 12
local V = 2
local PICK_T, REVEAL_T, SKIP_T, LEAD, GRACE = 15, 8, 5, 1.2, 8
local FLUSH, ROOM, STALE, GAP_WAIT, PLAY_T = 0.25, 210, 6, 1.5, 0.18
local MIN_ROUNDS, MAX_ROUNDS, MAX_PLAYERS = 1, 10, 10
local TIMES = { 40, 60, 80, 100, 120 }
local ACCENT = { 1.00, 0.60, 0.42 }
local GOOD = { 0.42, 0.88, 0.50 }
local HOT = { 1.00, 0.48, 0.42 }
local INK = { 0.90, 0.92, 0.96 }
local SOFT = { 0.72, 0.67, 0.62 }
local GOLD = Games.Gold
local CREAM = { 0.96, 0.91, 0.79 }
local DARK = { 0.20, 0.15, 0.11 }
local TIER_TONE = { { 0.20, 0.52, 0.26 }, { 0.72, 0.48, 0.06 }, { 0.74, 0.22, 0.16 } }
local MEDAL = { GOLD, { 0.80, 0.83, 0.88 }, { 0.86, 0.60, 0.38 } }
local PLACE = { "1st", "2nd", "3rd" }
local CONFETTI = { GOLD, ACCENT, GOOD, { 0.45, 0.75, 1.00 }, { 1, 1, 1 } }
local SECS = {}
for i = 0, 200 do SECS[i] = tostring(i) end
local DOTS = { "", ".", "..", "..." }

Games.Themes.sketch = Games.Themes.sketch or { path = MEDIA .. "da-desk", accent = ACCENT, head = { 0.11, 0.06, 0.05 } }

local SND = { pop = "arc-ink", got = "da-got", yes = "da-yes", close = "da-close", turn = "da-turn", pick = "arc-chalk",
    tick = "sk-count", whoosh = "sk-whoosh", done = "sk-done" }
for k, v in pairs(SND) do SND[k] = MEDIA .. v .. ".ogg" end

local win, ui, loop, snd, plobby
local game
local canvas, pen, enc, reader
local outbox, inbox = SKT.Outbox(), SKT.Inbox()
local paintAll, paintSide, paintWord, paintStage, paintRight, paintLobby, paintDock, countScores, splash, toIdle, endParty -- set below
local tool = { colour = 1, size = 1, eraser = false }

local function me() return Games.Wire(FDJ.PlayerName()) end
local function play(what) if snd then snd.Play(SND[what]) end end
local function store()
    FojjiCoreDB.sketch = FojjiCoreDB.sketch or {}
    return FojjiCoreDB.sketch
end
local function roundsSet() return max(MIN_ROUNDS, min(MAX_ROUNDS, floor(tonumber(store().rounds) or 3))) end
local function timeSet()
    local t = tonumber(store().time) or 40
    for _, v in ipairs(TIMES) do if v == t then return t end end
    return 40
end
local function setOf(key)
    for _, s in ipairs(SKT.Sets) do if s.key == key then return s end end
    return nil
end
local function setSet() return setOf(store().set) and store().set or "both" end
local function nameOf(n)
    local short = Games.Name(n) or "?"
    return "|cff" .. Games.ClassHex(short, true) .. short .. "|r"
end
local function rgbOf(name)
    local hex = Games.ClassHex(Games.Name(name) or "?", true)
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255, (tonumber(hex:sub(3, 4), 16) or 255) / 255, (tonumber(hex:sub(5, 6), 16) or 255) / 255
end
local function hexOf(c) return ("%02x%02x%02x"):format(floor(c[1] * 255 + 0.5), floor(c[2] * 255 + 0.5), floor(c[3] * 255 + 0.5)) end
local function paint(c, text) return "|cff" .. hexOf(c) .. text .. "|r" end

-- ---------------------------------------------------------------- the allowance
local bucket = { n = 6, cap = 6, every = 1.15, at = 0 }
local function tokens()
    local now, b = GetTime(), bucket
    if now > b.at then b.n = min(b.cap, b.n + (now - b.at) / b.every) end
    b.at = now
    return b.n
end
local function spend() bucket.n = max(-3, tokens() - 1) end
local function send(sub, ...)
    spend()
    plobby:Send(sub, ...)
end

-- ---------------------------------------------------------------- the guess log
-- The last LOG_MAX lines are kept; the panel shows the newest LOG_ROWS of them, or older ones after a
-- turn of the mouse wheel. Each row sits on top of the one below it, so a line that wraps takes its room.
-- A line that matters (someone has it, a near miss, the word) gets a band of its colour behind it.
local LOG_MAX, LOG_ROWS = 80, 24
local log = { n = 0, tone = {}, band = {}, back = 0 }
local function paintLog()
    if not (ui and ui.logMore) then return end
    local held = min(log.n, LOG_MAX)
    local room = ui.logRoom
    for i = 1, LOG_ROWS do
        local row = ui.logRows[i]
        local at = log.n - (i - 1) - log.back
        local slot = (at - 1) % LOG_MAX + 1
        if room > 0 and at >= 1 and at > log.n - held then
            row:SetText(log[slot])
            -- a line is shown whole or not at all: the first that would run off the top ends the list
            room = room - (row:GetStringHeight() or 14) - 7
        end
        if room > 0 and at >= 1 and at > log.n - held then
            local tone = log.tone[slot]
            local band = log.band[slot]
            row:SetTextColor(tone[1], tone[2], tone[3])
            row.band:SetShown(band ~= false)
            row.edge:SetShown(band ~= false)
            if band then
                row.band:SetColorTexture(band[1], band[2], band[3], 0.13)
                row.edge:SetColorTexture(band[1], band[2], band[3], 0.9)
            end
        else
            row:SetText("")
            row.band:Hide()
            row.edge:Hide()
        end
    end
    ui.logMore:SetShown(log.back > 0)
end
local function say(text, tone, band)
    log.n = log.n + 1
    local slot = (log.n - 1) % LOG_MAX + 1
    log[slot], log.tone[slot], log.band[slot] = text, tone or INK, band or false
    -- reading back through older lines: stay where you are
    if log.back > 0 then log.back = min(log.back + 1, LOG_MAX - 1) end
    paintLog()
    if ui and ui.logMore and log.back == 0 then FX.Fade(ui.logRows[1], 0.18) end
end
local function scrollLog(by)
    local held = min(log.n, LOG_MAX)
    log.back = max(0, min(max(0, held - 1), log.back + by))
    paintLog()
end
local function clearLog()
    log.n, log.back = 0, 0
    paintLog()
end

-- ---------------------------------------------------------------- the game
local function seatOf(g, name)
    local k = Games.Key(name)
    if not k then return nil end
    local hit = g.byKey[k]
    if hit then return hit end
    for i, p in ipairs(g.players) do
        if Games.Same(p, name) then
            g.byKey[k] = i
            return i
        end
    end
    return nil
end
local function newGame(players, host)
    if ui then ui.drill = nil end
    local g = { mode = "party", host = host and true or false, players = {}, scores = {}, gone = {}, byKey = {}, used = {},
        n = 0, phase = "sync", t0 = GetTime(), heard = GetTime(), got = {}, proof = {}, order = {}, gotN = 0, mask = {}, maskN = 0,
        hinted = {}, asks = 0, gains = {}, spam = {} }
    for i, n in ipairs(players) do
        if i <= MAX_PLAYERS then g.players[i], g.scores[i] = n, 0 end
    end
    g.seat = seatOf(g, me())
    game = g
    return g
end
local function active(g)
    local n = 0
    for i = 1, #g.players do if not g.gone[i] then n = n + 1 end end
    return n
end
local function guessers(g)
    local n = 0
    for i = 1, #g.players do if not g.gone[i] and i ~= g.artist then n = n + 1 end end
    return n
end
local function drawing(g) return g and not g.over and g.phase == "draw" and g.seat == g.artist end
local function canDraw()
    local g = game
    if not g then return not ui.drill or ui.drill.phase == "draw" end
    return drawing(g)
end
local function elapsed(g) return GetTime() - g.t0 end
-- the list of numbers in "a,b,c", only if there is one for every seat and none is out of range
local function numbers(text, n, top)
    local out = {}
    for v in tostring(text):gmatch("[^,]+") do
        v = tonumber(v)
        if not v or v < 0 or v > top or v ~= floor(v) then return nil end
        out[#out + 1] = v
    end
    return #out == n and out or nil
end
-- only when the game client is sure: a group member it can see who is offline
local function away(name)
    if not (UnitExists and UnitIsConnected) then return false end
    local short = Games.Name(name)
    for i = 1, 2 do
        local unit = i == 1 and name or short
        if unit and UnitExists(unit) then return UnitIsConnected(unit) == false end
    end
    return false
end

local function resetTurn(g)
    for i = 1, MAX_PLAYERS do g.got[i], g.proof[i], g.gains[i] = nil, nil, nil end
    for i = #g.order, 1, -1 do g.order[i] = nil end
    for k in pairs(g.hinted) do g.hinted[k] = nil end
    outbox:Reset()
    inbox:Reset()
    for k in pairs(g.spam) do g.spam[k] = nil end
    g.gotN, g.maskN, g.asks = 0, 0, 0
    g.word, g.shown, g.mine, g.tier, g.salt, g.main, g.close, g.options = nil, nil, nil, nil, nil, nil, nil, nil
    g.hints, g.allAt, g.gapAt, g.askedAt, g.resend, g.length, g.void, g.why, g.lastFlush = 0, nil, nil, nil, nil, nil, nil, nil, 0
    g.checked = 0
end
local function wipeCanvas()
    outbox:Reset()
    inbox:Reset()
    if not canvas then return end
    if pen then
        pen.down, pen.full, pen.enc, pen.shape = false, false, nil, nil
    end
    canvas:Clear()
    if enc then enc:Reset() end
    if reader then reader:Reset() end
end

local function beginTurn(n, artist)
    local g = game
    resetTurn(g)
    g.n, g.artist, g.phase, g.t0 = n, artist, "pick", GetTime()
    wipeCanvas()
    if g.seat == artist then
        g.options = SKT.Offer(g.set, g.used, math.random)
        say("Your turn to draw.", SOFT)
        play("turn")
    else
        say(Addon.Tr("%s is up."):format(nameOf(g.players[artist])), SOFT)
        play("pick")
    end
    if ui then
        ui.input:ClearFocus()
        ui.sec = nil
        paintAll()
        if win:IsShown() then loop:Start() end
    end
end

local function startDraw(g, since)
    g.phase, g.t0 = "draw", GetTime() - (since or 0)
    if g.seat ~= g.artist then play("pop") end
    if ui then
        ui.sec = nil
        paintAll()
        FX.Fade(ui.slotsHost, 0.25)
        -- only at the start of a turn, not for someone who comes to it late
        if (since or 0) < 3 then splash(g) end
    end
end

-- the word laid out letter by letter; for the guessers every letter starts as a blank
local function layWord(g, word)
    local n = 0
    for ch in word:gmatch(".") do
        if n < 24 then
            n = n + 1
            g.mask[n] = ch
        end
    end
    g.maskN = n
end
local function hintText(g)
    local out = {}
    for i = 1, g.maskN do
        if g.hinted[i] then out[#out + 1] = i .. "." .. g.mask[i] end
    end
    return table.concat(out, ",")
end
local function sendWord(g)
    send("W", g.n, g.tier, g.salt, SKT.Shape(g.word), floor(max(0, elapsed(g)) * 10), hintText(g),
        g.main .. SKT.CloseList(g.word, g.salt))
end
-- the artist picks one of the three
local function pickPractice()
    if game or plobby:Active() then return end
    pen:Up()
    local used = ui.drill and ui.drill.used or {}
    local five = ui.drill and ui.drill.five
    ui.drill = { localOnly = true, phase = "pick", t0 = GetTime(), time = timeSet(), seat = 1, artist = 1,
        used = used, five = five, options = SKT.Offer(setSet(), used, math.random), hinted = {}, mask = {} }
    ui.sec = nil
    paintAll()
    play("turn")
end
local function finishPractice()
    local g = ui.drill
    if not g or g.phase ~= "draw" then return end
    pen:Up()
    g.phase, g.spent = "finished", min(g.time, math.ceil(elapsed(g)))
    g.expired = elapsed(g) >= g.time
    paintAll()
    play("done")
end
local function choose(i)
    local g = game
    if not g and ui.drill and not plobby:Active() then
        local d = ui.drill
        if d.phase ~= "pick" or not d.options[i] then return false end
        wipeCanvas()
        d.word, d.tier, d.phase, d.t0 = d.options[i], i, "draw", GetTime()
        d.hints, d.hinted, d.spent = 0, {}, nil
        d.used[SKT.Norm(d.word)] = true
        layWord(d, d.word)
        ui.sec = nil
        paintAll()
        play("pick")
        return true
    end
    if not (g and not g.over and g.phase == "pick" and g.seat == g.artist and g.options and g.options[i]) then return false end
    local salt = ""
    for _ = 1, 4 do salt = salt .. SKT.Enc[math.random(0, 63)] end
    g.word, g.tier, g.salt = g.options[i], i, salt
    g.main = SKT.Hash(SKT.Norm(g.word), salt, true)
    layWord(g, g.word)
    if pen then pen.enc = enc end
    startDraw(g)
    sendWord(g)
    play("pick")
    return true
end

local function award(g, gains)
    for i = 1, #g.players do
        local v = gains[i] or 0
        g.gains[i] = v
        g.scores[i] = (g.scores[i] or 0) + v
    end
end
-- the turn is over: show the word and who earned what
local function applyEnd(g, word, gains, void, why)
    if pen then
        pen:Up()
        pen.enc = nil
    end
    g.phase, g.t0, g.void, g.why = "reveal", GetTime(), void, why
    if word then
        g.word = word
        g.used[SKT.Norm(word)] = true
        layWord(g, word)
        for i = 1, g.maskN do g.hinted[i] = nil end
    end
    award(g, gains)
    if void then
        say(why == 1 and "The artist left. Turn skipped." or "No word in time. Turn skipped.", SOFT)
    elseif word then
        say(Addon.Tr("The word was %s."):format(paint(GOLD, word)), INK, ACCENT)
    end
    if ui then
        ui.input:ClearFocus()
        ui.sec = nil
        countScores(g)
        paintAll()
        play("whoosh")
        if win:IsShown() then loop:Start() end
    end
end

local hostNext
local function hostFinish(why)
    local g = game
    if not (g and g.host) or g.over then return end
    send("F", why and 1 or 0, table.concat(g.scores, ","))
    endParty(why and "Not enough players left." or nil)
end
function hostNext()
    local g = game
    if not (g and g.host) or g.over then return end
    if active(g) < 2 then return hostFinish(true) end
    local n, count = g.n, #g.players
    repeat n = n + 1 until n > g.turns or not g.gone[(n - 1) % count + 1]
    if n > g.turns then return hostFinish() end
    local artist = (n - 1) % count + 1
    send("T", n, g.rounds, g.time, g.set, artist, V, table.concat(g.scores, ","))
    beginTurn(n, artist)
end
-- the host calls a turn off; whoever had the word by then keeps their points
local function hostSkip(why)
    local g = game
    if not (g and g.host) or g.over or (g.phase ~= "pick" and g.phase ~= "draw") then return end
    local gains = {}
    for i = 1, #g.players do
        gains[i] = g.got[i] and i ~= g.artist and SKT.GuessPoints(g.got[i], g.time, g.tier or 1) or 0
    end
    send("X", g.n, why, table.concat(gains, ","))
    applyEnd(g, nil, gains, true, why)
end

-- the artist sends what is waiting of the drawing, as one piece, if there is room to send it now
local function flush(g, force)
    local waiting = enc:Pending()
    if waiting <= 0 then return false end
    -- (a piece that has waited this long goes anyway, and takes its place in the queue)
    if not force and plobby:Room(min(waiting, ROOM) + 12) < 1 and GetTime() - g.lastFlush < STALE then return false end
    local text = enc:Take(ROOM)
    if not text then return false end
    g.lastFlush = GetTime()
    plobby:SendBulk("D", g.n, outbox:Add(text), text)
    return true
end
-- someone missed some of it: send it again from there, in as few pieces as it will go
local function sendAgain(g)
    if not g.resend or plobby:Room(ROOM + 12) < 1 then return end
    local text, at = outbox:From(g.resend, ROOM)
    if not text then
        g.resend = nil
        return
    end
    plobby:SendBulk("D", g.n, at, text)
    g.resend = at + #text
    if g.resend >= outbox:Total() then g.resend = nil end
end
local function artistEnd()
    local g = game
    if not drawing(g) then return end
    pen:Up()
    while flush(g, true) do end
    local gains, first, best = {}, nil, nil
    for _, s in ipairs(g.order) do
        if not best or g.got[s] < best then first, best = s, g.got[s] end
    end
    for i = 1, #g.players do gains[i] = 0 end
    for _, s in ipairs(g.order) do gains[s] = SKT.GuessPoints(g.got[s], g.time, g.tier, s == first) end
    gains[g.seat] = SKT.ArtistPoints(g.gotN, max(guessers(g), g.gotN), g.tier)
    send("E", g.n, outbox:Total(), table.concat(gains, ","), g.word)
    applyEnd(g, g.word, gains)
end
-- has everyone still here got it? then there is nothing to wait for
local function checkAll(g)
    if not drawing(g) or g.allAt then return end
    local need = 0
    for i = 1, #g.players do
        if i ~= g.artist and not g.gone[i] and not g.got[i] then need = need + 1 end
    end
    if need == 0 and g.gotN > 0 then g.allAt = GetTime() end
end
local function giveHint(g)
    local open = 0
    for i = 1, g.maskN do
        if not g.hinted[i] and g.mask[i]:find("%a") then open = open + 1 end
    end
    g.hints = g.hints + 1
    if open < 2 then return end
    local pick = math.random(1, open)
    for i = 1, g.maskN do
        if not g.hinted[i] and g.mask[i]:find("%a") then
            pick = pick - 1
            if pick == 0 then
                g.hinted[i] = true
                if g.localOnly then paintRight() else send("H", g.n, i, g.mask[i]) end
                if ui then paintWord(i) end
                return
            end
        end
    end
end

local function markGot(g, seat, tenths)
    g.got[seat] = tenths
    g.gotN = g.gotN + 1
    g.order[#g.order + 1] = seat
    if seat ~= g.seat then
        say(Addon.Tr("%s got it!"):format(nameOf(g.players[seat])), GOOD, GOOD)
        play("got")
    end
    if ui then
        paintSide()
        paintRight()
        local row = ui.rows[seat]
        FX.Flash(row.glow, 0.7, 0.8)
        FX.PopIn(row.badge, 0, 1.6)
        Games.Pop(row.name, 1.12, 0.2)
    end
    checkAll(g)
end

-- What the box under the page does with a line of text. Returns "right", "close", "sent", "wait" or nil.
local function guess(text)
    local g = game
    if not (g and not g.over and g.phase == "draw" and g.seat and g.seat ~= g.artist and not g.got[g.seat] and g.main) then return nil end
    text = SKT.Clean(text, 32):gsub("~", "")
    local norm = SKT.Norm(text)
    if norm == "" then return nil end
    if SKT.Hash(norm, g.salt, true) == g.main then
        local tenths = floor(max(0, min(g.time, elapsed(g))) * 10)
        g.mine = norm
        send("C", g.n, tenths, SKT.Proof(norm, g.salt, g.seat))
        say("You got it!", GOOD, GOOD)
        play("yes")
        markGot(g, g.seat, tenths)
        if ui then
            paintWord()
            paintRight()
            FX.PopIn(ui.slotsHost, 0, 1.08)
        end
        return "right"
    end
    if SKT.IsClose(norm, g.salt, g.close) then
        say(Addon.Tr("%s is so close!"):format(paint(GOLD, text)), GOLD, GOLD)
        play("close")
        if ui then FX.Shake(ui.input) end
        return "close"
    end
    if tokens() < 1 then return "wait" end
    send("G", g.n, text)
    say(nameOf(me()) .. ": " .. text)
    return "sent"
end

function endParty(why)
    local g = game
    if not g or g.over then return end
    g.over, g.phase, g.endWhy = true, "final", why
    if pen then pen:Up() end
    if plobby:Active() then plobby:Leave(true) end
    local s = store()
    s.live = nil
    if not why and g.n > 0 then
        local top = 0
        for i = 1, #g.players do top = max(top, g.scores[i] or 0) end
        s.games = (s.games or 0) + 1
        if g.seat and top > 0 and g.scores[g.seat] == top then s.wins = (s.wins or 0) + 1 end
    end
    Games.Notify("sketch")
    if ui then
        ui.input:ClearFocus()
        ui.finalAt = nil
        paintAll()
        if win:IsShown() then loop:Start() end
    end
end

local function remember(L)
    store().live = { sid = L.sid, host = L.host, at = time() }
end
local function pStart(L)
    local g = newGame(L:Players(), L:IsHost())
    Games.Notify("sketch")
    remember(L)
    clearLog()
    wipeCanvas()
    if g.host then
        g.rounds, g.time, g.set = roundsSet(), timeSet(), setSet()
        g.turns = g.rounds * #g.players
        g.phase = "lead"
    end
    if ui then
        ui.practice = nil
        paintAll()
        loop:Start()
    end
end

function toIdle()
    if ui then ui.drill, ui.practice = nil, nil end
    game = nil
    wipeCanvas()
    clearLog()
    if ui then
        ui.input:ClearFocus()
        paintAll()
    end
end

-- Coming back after a reload: the lobby is put back as it was and the host is asked where things stand.
local function rejoin()
    local s = FojjiCoreDB and FojjiCoreDB.sketch
    local live = s and s.live
    if not live then return false end
    s.live = nil
    if game or plobby:Active() or type(live.sid) ~= "string" or not live.sid:find("^%x+$") or type(live.host) ~= "string" then return false end
    if time() - (tonumber(live.at) or 0) > 600 or not FDJ.GroupChannel() then return false end
    if Games.Same(live.host, me()) then
        -- the host's own game can't be picked up again: the others are told it is over
        FDJ.Comm.Send("SKT", "Z~" .. live.sid, FDJ.GroupChannel())
        return false
    end
    plobby.sid, plobby.host, plobby.players, plobby.started = live.sid, live.host, { live.host, me() }, true
    local g = newGame(plobby.players, false)
    g.back, g.hostSeat = GetTime(), 1
    remember(plobby)
    SKT.Show()
    send("Q", 0, 0)
    return true
end
SKT._rejoin = rejoin
FDJ:On("PLAYER_LOGIN", function()
    if FojjiCoreDB and FojjiCoreDB.sketch and FojjiCoreDB.sketch.live then C_Timer.After(3, rejoin) end
end)

-- ---------------------------------------------------------------- messages
-- Only the artist can replay a missing stroke. A group message already costs
-- one send, but in a whisper lobby asking everyone multiplies retries.
local function requestStroke(g, at)
    local artist = g.players[g.artist]
    if artist and plobby:Reach() > 1 then
        spend()
        plobby:Whisper(artist, "Q", g.n, at)
    else
        send("Q", g.n, at)
    end
end
local onMessage = {}
function onMessage.T(g, rest, seat)
    if not seat or seat ~= g.hostSeat or g.host then return end
    local n, rounds, secs, set, artist, ver, scores = rest:match("^(%d+)~(%d+)~(%d+)~(%a+)~(%d+)~(%d+)~([%d,]+)$")
    n, rounds, secs, artist, ver = tonumber(n), tonumber(rounds), tonumber(secs), tonumber(artist), tonumber(ver)
    if not n then return end
    if ver ~= V then return endParty("You and the host have different versions of the addon.") end
    local count = #g.players
    if rounds < MIN_ROUNDS or rounds > MAX_ROUNDS or secs < 30 or secs > 180 or not setOf(set) or artist < 1 or artist > count
        or n <= g.n or n > rounds * count then return end
    local list = numbers(scores, count, 99999)
    if list then g.scores = list end
    g.rounds, g.time, g.set, g.turns, g.back = rounds, secs, set, rounds * count, nil
    beginTurn(n, artist)
end
function onMessage.W(g, rest, seat)
    if seat ~= g.artist or seat == g.seat or g.phase ~= "pick" then return end
    local n, tier, salt, shape, since, hints, prints = rest:match("^(%d+)~([123])~([^~]+)~([%d %-']+)~(%d+)~([%w%.,]*)~([^~]+)$")
    if tonumber(n) ~= g.n or #salt > 8 or #shape > 24 or #prints < 8 or #prints > 160 then return end
    local _, count = SKT.Blanks(shape, g.mask)
    if count < 1 then return end
    g.maskN, g.tier, g.salt, g.main, g.close = count, tonumber(tier), salt, prints:sub(1, 8), SKT.CloseSet(prints:sub(9))
    for at, letter in hints:gmatch("(%d+)%.(%a)") do
        at = tonumber(at)
        if at <= count and g.mask[at] == "_" then g.mask[at], g.hinted[at] = letter, true end
    end
    startDraw(g, max(0, min(g.time, tonumber(since) / 10)))
end
function onMessage.H(g, rest, seat)
    if seat ~= g.artist or seat == g.seat or g.phase ~= "draw" then return end
    local n, at, letter = rest:match("^(%d+)~(%d+)~(%a)$")
    n, at = tonumber(n), tonumber(at)
    if n ~= g.n or not at or at < 1 or at > g.maskN or g.mask[at] ~= "_" then return end
    g.mask[at], g.hinted[at] = letter, true
    if not g.got[g.seat or 0] then play("pop") end
    if ui then paintWord(at) end
end
function onMessage.D(g, rest, seat)
    if not seat or seat ~= g.artist or seat == g.seat then return end
    if g.phase == "pick" and tonumber(rest:match("^(%d+)~%d+~")) == g.n then
        g.gapAt = g.gapAt or GetTime()
        return
    end
    if g.phase ~= "draw" and g.phase ~= "reveal" then return end
    local n, at, text = rest:match("^(%d+)~(%d+)~(.*)$")
    if not n or #at > 6 or #text > 220 then return end
    n, at = tonumber(n), tonumber(at)
    if n ~= g.n then return end
    -- out of order, or some went missing: it is kept, and a moment is given for what belongs before it
    local new = inbox:Take(at, text, reader)
    if inbox:Waiting() or (g.length and inbox.have < g.length) then
        g.gapAt = g.gapAt or GetTime()
    else
        g.gapAt = nil
    end
    if new and ui and win:IsShown() then loop:Start() end
end
function onMessage.G(g, rest, seat)
    if not seat or seat == g.artist or seat == g.seat or g.gone[seat] or g.got[seat] or g.phase ~= "draw" then return end
    local n, text = rest:match("^(%d+)~(.*)$")
    if tonumber(n) ~= g.n then return end
    -- nobody gets to fill the log: three lines every two seconds from one player
    local now, sp = GetTime(), g.spam
    if now - (sp[seat] or 0) > 2 then sp[seat], sp[-seat] = now, 0 end
    sp[-seat] = (sp[-seat] or 0) + 1
    if sp[-seat] > 3 then return end
    text = SKT.Clean(text, 32)
    local norm = SKT.Norm(text)
    if norm == "" then return end
    -- the word itself, or nearly: someone's game let it out, and it is not shown
    if g.seat == g.artist then
        local word = SKT.Norm(g.word)
        if norm:find(word, 1, true) then return end
    elseif g.main and (SKT.Hash(norm, g.salt, true) == g.main or SKT.IsClose(norm, g.salt, g.close)) then
        return
    end
    say(nameOf(g.players[seat]) .. ": " .. text)
end
function onMessage.C(g, rest, seat)
    if not seat or seat == g.artist or seat == g.seat or g.gone[seat] or g.got[seat] or g.phase ~= "draw" then return end
    local n, tenths, proof = rest:match("^(%d+)~(%d+)~(%S+)$")
    n, tenths = tonumber(n), tonumber(tenths)
    if n ~= g.n or not tenths or #proof > 8 then return end
    local now = elapsed(g) * 10
    if g.seat == g.artist then
        if proof ~= SKT.Proof(g.word, g.salt, seat) then return end
    end
    -- a claim can't be much earlier than when it arrived
    tenths = max(0, min(g.time * 10, max(tenths, floor(now) - 60)))
    g.proof[seat] = proof
    markGot(g, seat, tenths)
end
function onMessage.E(g, rest, seat)
    if seat ~= g.artist or seat == g.seat or g.phase ~= "draw" then return end
    local n, last, points, word = rest:match("^(%d+)~(%d+)~([%d,]+)~(.+)$")
    n, last = tonumber(n), tonumber(last)
    if n ~= g.n or not last then return end
    local gains = numbers(points, #g.players, 600)
    if not gains then return end
    word = SKT.Clean(word, 24)
    g.length = min(last, 400000)
    if inbox.have < g.length then g.gapAt = g.gapAt or GetTime() end
    applyEnd(g, word, gains)
end
function onMessage.X(g, rest, seat)
    if not seat or seat ~= g.hostSeat or g.host or (g.phase ~= "pick" and g.phase ~= "draw") then return end
    local n, why, points = rest:match("^(%d+)~(%d)~([%d,]+)$")
    if tonumber(n) ~= g.n then return end
    local gains = numbers(points, #g.players, 600)
    if not gains then return end
    applyEnd(g, nil, gains, true, tonumber(why))
end
function onMessage.F(g, rest, seat)
    if not seat or seat ~= g.hostSeat or g.host then return end
    local why, scores = rest:match("^(%d)~([%d,]+)$")
    if not why then return end
    local list = numbers(scores, #g.players, 99999)
    if list then g.scores = list end
    endParty(why == "1" and "Not enough players left." or nil)
end
function onMessage.Q(g, rest, seat)
    if not seat or seat == g.seat then return end
    local n, have = rest:match("^(%d+)~(%d+)$")
    n, have = tonumber(n), tonumber(have)
    if not n then return end
    if n == 0 then
        -- someone is back after a reload and has lost their place
        if not g.host then return end
        local now = GetTime()
        if now - (g.toldAt or -10) < 4 then return end
        g.toldAt = now
        if seat == g.artist and (g.phase == "pick" or g.phase == "draw") then hostSkip(2) end
        send("Y", g.n, g.rounds, g.time, g.set, g.artist or 0, g.phase == "draw" and 1 or g.phase == "pick" and 2 or 0,
            table.concat(g.players, ","), table.concat(g.scores, ","))
        return
    end
    if g.seat ~= g.artist or n ~= g.n or (g.phase ~= "draw" and g.phase ~= "reveal") then return end
    if have == 0 and g.phase == "draw" and GetTime() - (g.toldAt or -10) >= 4 then
        g.toldAt = GetTime()
        sendWord(g)
    end
    if have < outbox:Total() then g.resend = min(g.resend or have, have) end
end
function onMessage.Y(g, rest, seat)
    if not g.back or g.host or not seat or seat ~= g.hostSeat then return end
    local n, rounds, secs, set, artist, live, names, scores = rest:match("^(%d+)~(%d+)~(%d+)~(%a+)~(%d+)~([012])~([^~]+)~([%d,]+)$")
    n, rounds, secs, artist = tonumber(n), tonumber(rounds), tonumber(secs), tonumber(artist)
    if not n or rounds < MIN_ROUNDS or rounds > MAX_ROUNDS or secs < 30 or secs > 180 or not setOf(set) then return end
    local list = {}
    for name in names:gmatch("[^,]+") do
        if #list < MAX_PLAYERS then list[#list + 1] = SKT.Clean(name, 48) end
    end
    local totals = numbers(scores, #list, 99999)
    if not totals or artist > #list then return end
    local fresh = newGame(list, false)
    if not fresh.seat then
        -- the game went on without us
        game = nil
        plobby:Leave(true)
        store().live = nil
        if ui then paintAll() end
        return
    end
    plobby.players = list
    fresh.hostSeat = seatOf(fresh, plobby.host)
    fresh.scores, fresh.rounds, fresh.time, fresh.set, fresh.turns = totals, rounds, secs, set, rounds * #list
    fresh.n, fresh.artist, fresh.phase = n, artist > 0 and artist or nil, "wait"
    if live ~= "0" and artist > 0 and artist ~= fresh.seat then
        -- a turn is on. If it is being drawn, ask the artist for the word's shape and the drawing so far
        resetTurn(fresh)
        fresh.phase = "pick"
        if live == "1" then requestStroke(fresh, 0) end
    end
    say("You are back in the game.", SOFT)
    if ui then paintAll() end
end

plobby = Games.Party.Make("SKT", "Draw Aggro", {
    -- Send the word and first strokes in order for whisper groups.
    fastRelay = true,
    guildBusy = function() return game and not game.over or ui and ui.drill end,
    onLobby = function(L)
        if ui and not game then
            if L:Active() then ui.drill, ui.practice = nil, nil end
            paintAll()
        end
    end,
    onJoined = function()
        SKT.Show()
        toIdle()
    end,
    onStart = function(L)
        SKT.Show()
        pStart(L)
        if game then game.hostSeat = seatOf(game, L.host) end
    end,
    onLeft = function(_, who)
        local g = game
        if not g or g.over then return end
        local seat = seatOf(g, who)
        if not seat or g.gone[seat] then return end
        g.gone[seat] = true
        say(Addon.Tr("%s left."):format(nameOf(g.players[seat])), SOFT)
        if g.host then
            if seat == g.artist and (g.phase == "pick" or g.phase == "draw") then
                hostSkip(1)
            elseif active(g) < 2 then
                hostFinish(true)
            end
        end
        if game == g and not g.over then
            checkAll(g)
            if ui then paintSide() end
        end
    end,
    onClosed = function(_, why)
        if game and not game.over then endParty(why) end
        store().live = nil
        Games.Notify("sketch")
    end,
    onMessage = function(L, sub, rest, from)
        local g = game
        if not g or g.over then
            -- joined after the start: step back out and wait for the next game
            if sub == "T" and Games.Same(from, L.host) and L:Active() and not L.started and not L:IsHost() then
                L:Leave(true)
                if ui then
                    ui.msgText, ui.msgKeep = "That game has already started.", true
                    paintAll()
                end
            end
            return
        end
        local fn = onMessage[sub]
        if not fn or type(rest) ~= "string" or #rest > 240 then return end
        local seat = seatOf(g, from)
        if seat and seat == g.hostSeat then g.heard = GetTime() end
        fn(g, rest, seat)
    end,
})

-- ---------------------------------------------------------------- small parts
-- text that must never be cut short: it is set smaller until it fits its room
local function fit(fs, text, room, size, least)
    Kit.SetFont(fs, size)
    fs:SetText(text)
    local wide = fs.GetUnboundedStringWidth or fs.GetStringWidth
    while size > (least or 7) and (wide(fs) or 0) > room do
        size = size - 1
        Kit.SetFont(fs, size)
    end
end
local function classOf(name)
    local short = Games.Name(name)
    Games.ClassHex(short) -- looks the class up if we have not met this player yet
    local known = FojjiCoreDB and FojjiCoreDB.gameClasses
    return known and Games.Find(known, short) or nil
end
-- a player's face: their class in a ring of its colour, or the first letter of their name
local function newFace(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.rim = f:CreateTexture(nil, "BACKGROUND")
    f.rim:SetAllPoints()
    f.rim:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
    f.disc = f:CreateTexture(nil, "BORDER")
    f.disc:SetPoint("TOPLEFT", 2, -2)
    f.disc:SetPoint("BOTTOMRIGHT", -2, 2)
    f.disc:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetPoint("TOPLEFT", 1, -1)
    f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    f.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    f.letter = Kit.Text(f, floor(size * 0.52), C.white, "CENTER")
    f.letter:SetPoint("CENTER", 0, 0)
    return f
end
local function setFace(f, name)
    local r, g, b = rgbOf(name)
    f.rim:SetVertexColor(r, g, b)
    local class = classOf(name)
    local coords = class and type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[class]
    if type(coords) == "table" and coords[4] then
        f.icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        f.icon:Show()
        f.disc:Hide()
        f.letter:SetText("")
    else
        f.icon:Hide()
        f.disc:Show()
        f.disc:SetVertexColor(r * 0.30 + 0.05, g * 0.30 + 0.05, b * 0.30 + 0.06)
        f.letter:SetText(((Games.Name(name) or "?"):match("^[\1-\127\194-\244][\128-\191]*") or "?"):upper())
        f.letter:SetTextColor(r, g, b)
    end
end
-- one picture of the clock's ring (da-clock holds 64 of them, 8 to a row, from empty to whole)
local function ringFrame(tex, k)
    local u, v = (k % 8) / 8, floor(k / 8) / 8
    tex:SetTexCoord(u, u + 0.125, v, v + 0.125)
end
local function shadowUnder(frame, w, h)
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    t:SetTexture(MEDIA .. "da-shadow")
    t:SetPoint("TOPLEFT", -floor(w * 0.14), floor(h * 0.14) - 3)
    t:SetPoint("BOTTOMRIGHT", floor(w * 0.14), -floor(h * 0.14) - 3)
    return t
end

-- ---------------------------------------------------------------- building blocks
local make = {}
local EDGE_TONE = { 1, 0.88, 0.76 }
function make.slab(frame, inset, layer, sub)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    inset = inset or 0
    t:SetPoint("TOPLEFT", inset, -inset)
    t:SetPoint("BOTTOMRIGHT", -inset, inset)
    t:SetColorTexture(1, 1, 1, 1)
    t.Tint = t.SetVertexColor
    return t
end
function make.board(frame)
    make.slab(frame, 0, "BACKGROUND", -6):Tint(0.070, 0.050, 0.042, 0.94)
    Kit.Edge(frame, EDGE_TONE, 0.14)
end
function make.pill(parent, text, w, h, fn, main, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    local c = main and { 0.265, 0.177, 0.139 } or { 0.170, 0.132, 0.110 }
    b.fill = make.slab(b)
    Kit.Edge(b, EDGE_TONE, 0.22)
    b.size = size or 13
    b.label = Kit.Text(b, b.size, main and C.white or CREAM, "CENTER")
    b.label:SetPoint("CENTER", 0, 0)
    if main then b.label:SetShadowColor(0, 0, 0, 0) end
    local function look(k)
        b.fill:Tint(min(1, c[1] * k), min(1, c[2] * k), min(1, c[3] * k), 1)
        Kit.EdgeColor(b, main and ACCENT or EDGE_TONE, main and (k > 1 and 1 or 0.62) or k > 1 and 0.55 or 0.22)
    end
    local lift = 1.30
    b:SetScript("OnEnter", function(self)
        self.over = true
        look(lift)
    end)
    b:SetScript("OnLeave", function(self)
        self.over = false
        look(1)
    end)
    b:SetScript("OnMouseDown", function(self) if self:IsEnabled() then look(0.84) end end)
    b:SetScript("OnMouseUp", function(self) look(self.over and lift or 1) end)
    b:SetScript("OnClick", function(self) fn(self) end)
    function b:SetLabel(t) fit(self.label, t, self:GetWidth() - 14, self.size) end
    -- one that can't be pressed yet is dimmed
    function b:SetOn(on)
        self:SetEnabled(on and true or false)
        self:SetAlpha(on and 1 or 0.45)
    end
    look(1)
    b:SetLabel(text)
    return b
end
-- a row of choices in a groove, the one picked filled with the accent. Each is as wide as its word needs.
function make.chips(parent, defs, width, onSelect)
    local g = CreateFrame("Frame", nil, parent)
    g:SetSize(width, 30)
    make.slab(g):Tint(0, 0, 0, 0.38)
    Kit.Edge(g, EDGE_TONE, 0.16)
    g.buttons = {}
    local total = 0
    for i, def in ipairs(defs) do
        local b = CreateFrame("Button", nil, g)
        b.key = def[1]
        b.on = make.slab(b, 1)
        b.on:Tint(ACCENT[1], ACCENT[2], ACCENT[3], 0.34)
        b.t = Kit.Text(b, 12, SOFT, "CENTER")
        b.t:SetPoint("CENTER", 0, 0)
        b.t:SetText(def[2])
        b.want = (b.t:GetStringWidth() or 30) + 12
        total = total + b.want
        b:SetScript("OnClick", function() g:Select(def[1]) end)
        b:SetScript("OnEnter", function(self) if g.value ~= self.key then self.t:SetTextColor(1, 1, 1) end end)
        b:SetScript("OnLeave", function() g:Paint() end)
        g.buttons[i] = b
    end
    local x = 0
    for i, b in ipairs(g.buttons) do
        local w = b.want * width / total
        b:SetSize(w, 30)
        b:SetPoint("LEFT", x, 0)
        fit(b.t, defs[i][2], w - 8, 12)
        x = x + w
    end
    function g:Paint()
        for _, b in ipairs(self.buttons) do
            local on = b.key == self.value
            b.on:SetShown(on)
            local c = on and C.white or SOFT
            b.t:SetTextColor(c[1], c[2], c[3])
        end
    end
    function g:Select(key, quiet)
        local was = self.value
        self.value = key
        self:Paint()
        if not quiet and onSelect then
            onSelect(key)
            if was ~= key then play("pop") end
        end
    end
    g:Paint()
    return g
end

-- ---------------------------------------------------------------- painting: the word
-- The word as a row of tiles: paper for a letter you can see, gold for one given away, green once you
-- have it, and a dark gap for one still to find. One letter (at) pops in; with no argument the whole
-- row is laid out again.
local TILE = { gap = { 0, 0, 0, 0.42 }, paper = CREAM, gold = GOLD, good = GOOD, hot = ACCENT }
function paintWord(at)
    if not ui then return end
    local g = game or ui.drill
    local slots = ui.slots
    local n, caption = 0, ""
    local mode
    if not g then
        local word = ui.practice
        mode = word and "free" or "name"
        word = word or "Draw Aggro"
        for ch in word:gmatch(".") do
            if n < 24 then
                n = n + 1
                ui.free[n] = ch
            end
        end
        caption = ui.practice and "Try drawing this" or plobby:Active() and "Doodle while you wait" or ""
    elseif g.over then
        caption = ""
    elseif g.phase == "draw" or g.phase == "reveal" or g.phase == "finished" then
        n = g.maskN
        if g.phase == "finished" then
            mode, caption = "all", g.expired and "Time's up!" or "The word was"
        elseif g.phase == "reveal" then
            mode, caption = "all", g.void and "Turn skipped" or "The word was"
            if g.void then n = 0 end
        elseif g.seat == g.artist then
            mode, caption = "artist", "Draw this"
        elseif g.got[g.seat or 0] then
            mode, caption = "mine", "You got it!"
        else
            mode, caption = "blank", "Guess the word"
        end
    elseif g.phase == "pick" and g.artist then
        caption = g.seat == g.artist and "Your turn to draw" or "A new word is on its way"
    elseif g.phase == "wait" then
        caption = "Waiting for the next turn"
    else
        caption = "Starting..."
    end
    ui.caption:SetText(caption)
    -- how long each word is, for the guessers: "(4, 3)"
    local lens = ""
    if mode == "blank" then
        local run = 0
        for i = 1, n + 1 do
            if i <= n and (g.mask[i] == "_" or g.hinted[i]) then
                run = run + 1
            elseif run > 0 then
                lens = lens .. (lens == "" and "" or ", ") .. run
                run = 0
            end
        end
        lens = "(" .. lens .. ")"
    end
    ui.count:SetText(lens)
    local small = n > 18
    local step = small and 17 or 22
    local x0 = -(n * step) / 2 + step / 2
    local k, space = 0, 0
    for i = 1, 24 do
        local s = slots[i]
        if i <= n then
            local ch = (mode == "free" or mode == "name") and ui.free[i] or g.mask[i]
            local letter, tile = "", "gap"
            if mode == "free" or mode == "all" or mode == "artist" or mode == "name" then
                letter = ch
                tile = mode == "all" and "gold" or (mode == "artist" and g.hinted[i]) and "gold" or (mode == "name" and space > 0) and "hot" or "paper"
            elseif ch == "_" then
                if mode == "mine" then
                    k = k + 1
                    letter, tile = g.mine and g.mine:sub(k, k) or "", "good"
                end
            elseif g.hinted[i] then
                if mode == "mine" then k = k + 1 end
                letter, tile = ch, mode == "mine" and "good" or "gold"
            else
                letter, tile = ch, nil
            end
            if letter == " " then
                letter, tile, space = "", nil, space + 1
            elseif letter ~= "" and not letter:find("%a") then
                -- a hyphen or an apostrophe stands between the tiles
                tile = nil
            end
            if s.small ~= small then
                s.small = small
                s.frame:SetSize(small and 15 or 20, small and 24 or 28)
                Kit.SetFont(s.text, small and 14 or 18)
            end
            s.text:SetText(letter:upper())
            local c = tile and TILE[tile]
            s.tile:SetShown(c ~= nil)
            s.lip:SetShown(c ~= nil and tile ~= "gap")
            s.line:SetShown(tile == "gap")
            if c then
                s.tile:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
                s.lip:SetVertexColor(c[1] * 0.55, c[2] * 0.55, c[3] * 0.55, 1)
                s.text:SetTextColor(DARK[1], DARK[2], DARK[3])
            else
                s.text:SetTextColor(INK[1], INK[2], INK[3])
            end
            s.frame:ClearAllPoints()
            s.frame:SetPoint("CENTER", ui.slotsHost, "CENTER", x0 + (i - 1) * step, 0)
            s.frame:Show()
            if at == i then
                FX.PopIn(s.frame, 0, 1.5)
                FX.Flash(s.glow, 0.8, 0.6)
            end
        else
            s.frame:Hide()
        end
    end
    if n > 0 then
        ui.count:ClearAllPoints()
        ui.count:SetPoint("LEFT", slots[n].frame, "RIGHT", 7, 0)
    end
end

-- ---------------------------------------------------------------- painting: the players
local rankOf = {}
-- a row is a player's card, or an empty seat in the lobby
local function seat(row, taken)
    row.face:SetShown(taken)
    row.bar:SetShown(taken)
    row.empty:SetShown(not taken)
    if not taken then
        row.name:SetText("")
        row.state:SetText("")
        row.score:SetText("")
        row.rank:SetText("")
        row.badge:Hide()
        row.card:Tint(1, 0.93, 0.85, 0.03)
        row:SetAlpha(1)
    end
end
function paintSide()
    if not ui then return end
    local g = game
    local rows = ui.rows
    local chip = ui.artist
    if not g then
        local L = plobby
        local inLobby = L:Active() and not L.started
        local players = inLobby and L:Players() or {}
        ui.sideTitle:SetText(inLobby and "In the lobby" or ui.drill and "Practice" or "Free draw")
        ui.sideSub:SetText(inLobby and (#players .. " of " .. MAX_PLAYERS .. " seats taken") or "Shift-drag for a straight line")
        for i = 1, MAX_PLAYERS do
            local row = rows[i]
            local name = players[i]
            row:SetShown(inLobby)
            seat(row, name ~= nil)
            if name then
                local r, gr, b = rgbOf(name)
                row.bar:SetColorTexture(r, gr, b, 1)
                row.card:Tint(1, 0.93, 0.85, 0.08)
                setFace(row.face, name)
                fit(row.name, nameOf(name), ROW_W - 54, 13)
                row.state:SetText(Games.Same(name, L.host) and "host" or "ready")
                row.state:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
                row.score:SetText("")
                row.rank:SetText("")
                row.badge:Hide()
                row:SetAlpha(1)
                if i > (ui.seen or 0) then FX.PopIn(row, 0, 1.1) end
            end
        end
        ui.seen = #players
        ui.alone:SetShown(not inLobby)
        local st = store()
        ui.alone.games:SetText(Games.Commas(st.games or 0))
        ui.alone.wins:SetText(Games.Commas(st.wins or 0))
        local share = (st.games or 0) > 0 and min(1, (st.wins or 0) / st.games) or 0
        ui.alone.rate.value:SetText(floor(share * 100 + 0.5) .. "%")
        ui.alone.rate.bar:SetWidth(max(1, floor((ROW_W - 20) * share)))
        ui.alone.rate.bar:SetShown(share > 0)
        chip:Hide()
        return
    end
    ui.alone:Hide()
    ui.seen = 0
    local count = #g.players
    if g.over then
        ui.sideTitle:SetText("Game over")
        ui.sideSub:SetText("Final scores")
    elseif g.rounds and g.n > 0 then
        ui.sideTitle:SetText("Round " .. min(g.rounds, floor((g.n - 1) / count) + 1) .. " of " .. g.rounds)
        ui.sideSub:SetText("Turn " .. min(g.n, g.turns or g.n) .. " of " .. (g.turns or g.n))
    else
        ui.sideTitle:SetText("Get ready")
        ui.sideSub:SetText(count .. " players")
    end
    for i = 1, count do
        local better = 0
        for j = 1, count do if (g.scores[j] or 0) > (g.scores[i] or 0) then better = better + 1 end end
        rankOf[i] = better + 1
    end
    local turnOn = not g.over and (g.phase == "pick" or g.phase == "draw")
    chip:SetShown(turnOn and g.artist ~= nil)
    if turnOn and g.artist then
        local name = g.players[g.artist]
        setFace(chip.face, name)
        chip.label:SetText(g.phase == "pick" and "Choosing a word" or "Drawing")
        fit(chip.name, g.seat == g.artist and "You" or nameOf(name), RIGHT_W - 76, 16, 10)
    end
    for i = 1, MAX_PLAYERS do
        local row = rows[i]
        local name = g.players[i]
        row:SetShown(name ~= nil)
        if name then
            seat(row, true)
            local r, gr, b = rgbOf(name)
            row.bar:SetColorTexture(r, gr, b, 1)
            setFace(row.face, name)
            fit(row.name, nameOf(name), ROW_W - 86, 13)
            if not row.counting then row.score:SetText(Games.Commas(g.scores[i] or 0)) end
            local state, tone, mark, fill = "", SOFT, nil, nil
            if g.gone[i] then
                state = "left"
            elseif turnOn and i == g.artist then
                state, tone, mark, fill = g.phase == "pick" and "choosing" or "drawing", ACCENT, "da-i-pencil", ACCENT
            elseif turnOn and g.got[i] then
                state, tone, mark, fill = "got it", GOOD, "da-i-tick", GOOD
            elseif not g.over and g.phase == "draw" then
                state = "guessing"
            elseif g.phase == "reveal" and (g.gains[i] or 0) > 0 then
                state, tone = "+" .. g.gains[i], GOOD
            end
            row.state:SetText(state)
            row.state:SetTextColor(tone[1], tone[2], tone[3])
            if (g.scores[i] or 0) > 0 or g.over then
                local medal = MEDAL[rankOf[i]] or SOFT
                row.rank:SetText("#" .. rankOf[i])
                row.rank:SetTextColor(medal[1], medal[2], medal[3])
            else
                row.rank:SetText("")
            end
            row.badge:SetShown(mark ~= nil)
            if mark then
                if row.markTex ~= mark then
                    row.markTex = mark
                    row.badge.icon:SetTexture(MEDIA .. mark, nil, nil, "TRILINEAR")
                end
                row.badge.disc:SetVertexColor(tone[1], tone[2], tone[3])
            end
            if fill then
                row.card:Tint(fill[1], fill[2], fill[3], 0.20)
            else
                row.card:Tint(1, 0.93, 0.85, i == g.seat and 0.13 or 0.07)
            end
            row:SetAlpha(g.gone[i] and 0.45 or 1)
        end
    end
end
-- scores tick up to their new totals and the gain floats off the row
function countScores(g)
    for i = 1, #g.players do
        local row, gain = ui.rows[i], g.gains[i] or 0
        if gain > 0 then
            row.counting, row.from, row.to, row.t = true, (g.scores[i] or 0) - gain, g.scores[i] or 0, 0
            row.gain:SetText("+" .. gain)
            FX.Rise(row.gain, 16, 1.4)
            FX.Flash(row.glow, 0.45, 0.9)
        end
    end
end

-- ---------------------------------------------------------------- painting: under the page
-- the artist has the paint box there, a guesser has the box to type in, and at other times it is put away
function paintDock()
    local g = game
    local draw = canDraw()
    local guessing = g ~= nil and not g.over and g.phase == "draw" and g.seat ~= nil and g.seat ~= g.artist
    ui.dock:SetShown(draw or guessing)
    ui.tools:SetShown(draw)
    ui.guessBar:SetShown(guessing and not draw)
    if not draw then return end
    for i, b in ipairs(ui.swatches) do
        local on = not tool.eraser and i == tool.colour
        b.sel:SetShown(on)
        b:SetFrameLevel(ui.tools.level + (on and 3 or 1))
    end
    local p = SKT.Palette[tool.colour]
    local ink = tool.eraser and (SKT.Palette[canvas.bg] or SKT.Paper) or p
    for i, b in ipairs(ui.sizes) do
        b.sel:SetShown(i - 1 == tool.size)
        b.under:SetShown(i - 1 == tool.size)
        b.dot:SetVertexColor(ink[1], ink[2], ink[3])
    end
    for id, b in pairs(ui.brushes) do
        local active = not tool.eraser and id == (tool.shape or "pen")
        b.sel:SetShown(active)
        b.under:SetShown(active)
    end
    ui.eraser.sel:SetShown(tool.eraser)
    ui.eraser.under:SetShown(tool.eraser)
    ui.full:SetShown(pen.full)
end

-- ---------------------------------------------------------------- painting: the stage
-- a line across the top of the page as a turn starts, there for a moment
function splash(g)
    local s = ui.splash
    local name = g.players[g.artist]
    if not name then return end
    setFace(s.face, name)
    s.text:SetText(g.seat == g.artist and "You are drawing" or Addon.Tr("%s is drawing"):format(nameOf(name)))
    s:SetWidth((s.text:GetStringWidth() or 120) + 66)
    s:Show()
    if s.anim:IsPlaying() then s.anim:Stop() end
    s.drop:SetOffset(0, Games.Motion() and -8 or 0)
    s.anim:Play()
end
local function showPick(g)
    local p = ui.pick
    local mine = g.seat == g.artist
    local name = not mine and g.players[g.artist]
    p:Show()
    p.mine = mine
    p.title:ClearAllPoints()
    p.title:SetPoint("TOP", 0, mine and -34 or -150)
    fit(p.title, mine and "Choose a word" or Addon.Tr("%s is choosing a word"):format(nameOf(name)), CW - 28, 23, 10)
    p.face:SetShown(not mine)
    if not mine then
        setFace(p.face, name)
        FX.PopIn(p.face, 0, 1.2)
    end
    p.count:ClearAllPoints()
    p.count:SetPoint("TOP", 0, mine and -302 or -184)
    for i = 1, 3 do
        local c = p.cards[i]
        c:SetShown(mine)
        if mine then
            c.mult:SetShown(not g.localOnly)
            c.word:SetText(g.options and g.options[i] or "")
            FX.PopIn(c, 0.05 + (i - 1) * 0.09, 1.08)
        end
    end
    p.count:SetText("")
    ui.sec = nil
    FX.Fade(p.title, 0.25)
end
local function showReveal(g)
    local r = ui.reveal
    r:Show()
    FX.Fade(r, 0.25)
    if g.void then
        r.head:SetText("Turn skipped")
        fit(r.word, g.why == 1 and "The artist left" or "No word in time", 320, 22, 12)
        r.word:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    else
        r.head:SetText("The word was")
        fit(r.word, g.word or "", 320, 28, 14)
        r.word:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    end
    FX.PopIn(r.word, 0.1, 1.15)
    -- who earned what, most first; the artist is marked
    local list = r.order
    for i = #list, 1, -1 do list[i] = nil end
    for i = 1, #g.players do if not g.gone[i] or (g.gains[i] or 0) > 0 then list[#list + 1] = i end end
    table.sort(list, function(a, b)
        local ga, gb = g.gains[a] or 0, g.gains[b] or 0
        if ga ~= gb then return ga > gb end
        return a < b
    end)
    local n = #list
    local step = n > 7 and 22 or 26
    for i = 1, MAX_PLAYERS do
        local line = r.lines[i]
        local seat = list[i]
        line:SetShown(seat ~= nil)
        if seat then
            local gain = g.gains[seat] or 0
            line:ClearAllPoints()
            line:SetPoint("TOP", r.plate, "TOP", 0, -88 - (i - 1) * step)
            setFace(line.face, g.players[seat])
            fit(line.name, nameOf(g.players[seat]) .. (seat == g.artist and paint(SOFT, "  drew it") or ""), 210, 14)
            line.pts:SetText(gain > 0 and ("+" .. gain) or "-")
            local tone = gain > 0 and GOOD or SOFT
            line.pts:SetTextColor(tone[1], tone[2], tone[3])
            FX.Fade(line, 0.2, 0.25 + (i - 1) * 0.07)
        end
    end
    r.plate:SetHeight(88 + n * step + 46)
    r.next:SetShown(g.host)
    r.count:SetText("")
    ui.sec = nil
end

-- the last screen: the first three on the steps, the winner crowned, and everyone else listed beside them
local POD = { w = 92, gap = 6, base = 58, h = { 134, 100, 72 }, x = { 0, -1, 1 }, rise = 0.6 }
local function burst(col)
    local F = ui.final
    if not F.bits then
        F.bits = {}
        for i = 1, 16 do
            local t = F:CreateTexture(nil, "OVERLAY", nil, 2)
            local c = CONFETTI[(i - 1) % #CONFETTI + 1]
            t:SetColorTexture(c[1], c[2], c[3], 1)
            t:SetSize(7, 7)
            t:SetAlpha(0)
            local grp = t:CreateAnimationGroup()
            local mv = grp:CreateAnimation("Translation")
            mv:SetDuration(1.0)
            if mv.SetSmoothing then mv:SetSmoothing("OUT") end
            local fade = grp:CreateAnimation("Alpha")
            fade:SetFromAlpha(1)
            fade:SetToAlpha(0)
            fade:SetDuration(1.0)
            if fade.SetSmoothing then fade:SetSmoothing("IN") end
            F.bits[i] = { t = t, g = grp, mv = mv }
        end
    end
    for i, b in ipairs(F.bits) do
        local a = i / 16 * 2 * math.pi + math.random() * 0.4
        local d = 60 + math.random() * 70
        b.t:ClearAllPoints()
        b.t:SetPoint("CENTER", col.face, "CENTER", 0, 0)
        b.mv:SetOffset(math.cos(a) * d, math.sin(a) * d * 0.7 + 34)
        if b.g:IsPlaying() then b.g:Stop() end
        b.g:Play()
    end
end
-- paper streamers come down over the whole page, once
local function shower()
    local F = ui.final
    if not F.rain then
        F.rain = {}
        for i = 1, 26 do
            local t = F:CreateTexture(nil, "OVERLAY", nil, 1)
            local c = CONFETTI[(i - 1) % #CONFETTI + 1]
            if i % 3 == 0 then
                t:SetColorTexture(c[1], c[2], c[3], 1)
                t:SetSize(6, 9)
            else
                t:SetTexture(MEDIA .. "da-ribbon", nil, nil, "TRILINEAR")
                t:SetVertexColor(c[1], c[2], c[3])
                t:SetSize(18, 18)
            end
            t:SetAlpha(0)
            local grp = t:CreateAnimationGroup()
            local wait = grp:CreateAnimation("Alpha")
            wait:SetOrder(1)
            wait:SetFromAlpha(0)
            wait:SetToAlpha(0)
            local mv = grp:CreateAnimation("Translation")
            mv:SetOrder(2)
            local fade = grp:CreateAnimation("Alpha")
            fade:SetOrder(2)
            fade:SetFromAlpha(1)
            fade:SetToAlpha(0)
            if fade.SetSmoothing then fade:SetSmoothing("IN") end
            local turn = grp:CreateAnimation("Rotation")
            turn:SetOrder(2)
            F.rain[i] = { t = t, g = grp, wait = wait, mv = mv, fade = fade, turn = turn }
        end
    end
    for i, b in ipairs(F.rain) do
        local secs = 2.2 + math.random() * 1.6
        b.t:ClearAllPoints()
        b.t:SetPoint("CENTER", F, "TOPLEFT", (i - 0.5) / 26 * CW + (math.random() - 0.5) * 16, 12)
        b.wait:SetDuration(0.02 + math.random() * 1.2)
        b.mv:SetOffset((math.random() - 0.5) * 80, -(CH * (0.55 + math.random() * 0.45)))
        b.mv:SetDuration(secs)
        b.fade:SetDuration(secs)
        if b.turn.SetDegrees then b.turn:SetDegrees((math.random() < 0.5 and -1 or 1) * (120 + math.random() * 300)) end
        b.turn:SetDuration(secs)
        if b.g:IsPlaying() then b.g:Stop() end
        b.g:Play()
    end
end
local function showFinal(g)
    local F = ui.final
    F:Show()
    FX.Fade(F, 0.3)
    local order = F.order
    for i = #order, 1, -1 do order[i] = nil end
    for i = 1, #g.players do order[i] = i end
    table.sort(order, function(a, b)
        local sa, sb = g.scores[a] or 0, g.scores[b] or 0
        if sa ~= sb then return sa > sb end
        return a < b
    end)
    local n = #order
    local top = g.scores[order[1]] or 0
    local won = top > 0 and not g.endWhy
    local mid = n > 3 and 158 or CW / 2
    local steps = min(n, 3)
    for i = 1, MAX_PLAYERS do
        local seat = order[i]
        local name = seat and g.players[seat]
        -- players level on points share a place
        local place = i
        while seat and place > 1 and (g.scores[order[place - 1]] or 0) == (g.scores[seat] or 0) do place = place - 1 end
        if i <= 3 then
            local col = F.cols[i]
            col:SetShown(seat ~= nil)
            if seat then
                local r, gr, b = rgbOf(name)
                col:ClearAllPoints()
                col:SetPoint("BOTTOM", F, "BOTTOMLEFT", mid + POD.x[i] * (POD.w + POD.gap), POD.base)
                col.bar:SetHeight(1)
                col.bar:SetColorTexture(0.12 + r * 0.26, 0.12 + gr * 0.26, 0.15 + b * 0.26, 1)
                col.band:SetColorTexture(r, gr, b, 1)
                setFace(col.face, name)
                fit(col.name, nameOf(name), POD.w - 4, 14)
                local medal = MEDAL[place] or SOFT
                col.place:SetText(PLACE[place] or "")
                col.place:SetTextColor(medal[1], medal[2], medal[3])
                col.place:Hide()
                col.score:SetText("0")
                col.to, col.h = g.scores[seat] or 0, POD.h[place] or POD.h[3]
                col.delay, col.fin, col.win = (steps - i) * 0.45, false, won and place == 1
                col.crown:Hide()
            end
        else
            local row = F.rest[i - 3]
            row:SetShown(seat ~= nil)
            if seat then
                row.place:SetText(place <= 3 and PLACE[place] or (place .. "th"))
                setFace(row.face, name)
                fit(row.name, nameOf(name), 72, 13)
                row.score:SetText(Games.Commas(g.scores[seat] or 0))
                FX.Fade(row, 0.25, 0.4 + (i - 4) * 0.08)
            end
        end
    end
    F.n, F.t, F.on = steps, 0, true
    local first = order[1]
    local shared = won and n > 1 and (g.scores[order[2]] or 0) == top
    fit(F.title, g.endWhy and "Game over" or shared and "A draw!" or won and Addon.Tr("%s wins!"):format(nameOf(g.players[first])) or "Final scores", CW - 40, 26, 14)
    F.sub:SetText(g.endWhy or "")
    F.again:SetShown(g.host)
    FX.PopIn(F.title, 0.1, 1.12)
end
local function back(k)
    local t = k - 1
    return 1 + 2.4 * t * t * t + 1.4 * t * t
end
local function finalStep(dt)
    local F = ui.final
    if not F.on then return end
    F.t = F.t + dt
    local busy = false
    for i = 1, F.n do
        local col = F.cols[i]
        if not col.fin then
            local k = (F.t - 0.3 - col.delay) / POD.rise
            k = k < 0 and 0 or k > 1 and 1 or k
            col.bar:SetHeight(max(1, col.h * back(k)))
            col.score:SetText(Games.Commas(floor(col.to * SK.Ease(k) + 0.5)))
            if k >= 1 then
                col.fin = true
                col.place:Show()
                FX.PopIn(col.place, 0, 1.3)
                Games.Pop(col.score, col.win and 1.22 or 1.12, 0.25)
                if col.win then Games.Glint(col.score, "gold", 47, true) end
                if col.win then
                    col.crown:Show()
                    FX.PopIn(col.crown, 0, 1.5)
                    if Games.Motion() then
                        burst(col)
                        if i == 1 then shower() end
                    end
                end
            else
                busy = true
            end
        end
    end
    if not busy then
        F.on = false
        play("done")
    end
end

function paintStage()
    if not ui then return end
    local g = game or ui.drill
    ui.pick:Hide()
    ui.reveal:Hide()
    ui.final:Hide()
    ui.splash:Hide()
    ui.final.on = false
    ui.note:SetText("")
    if g then
        if g.over then
            showFinal(g)
        elseif g.phase == "pick" and g.artist then
            showPick(g)
        elseif g.phase == "reveal" then
            showReveal(g)
        elseif g.phase == "lead" or g.phase == "sync" then
            ui.note:SetText(g.back and "Looking for your game..." or "Starting...")
        elseif g.phase == "wait" then
            ui.note:SetText("You are back. The next turn will bring you in.")
        end
    end
    -- the clock runs while a word is chosen, while it is drawn and while it is shown
    local drawn = g ~= nil and not g.over and g.phase == "draw"
    local timed = drawn or (g ~= nil and not g.localOnly and not g.over and ((g.phase == "pick" and g.artist ~= nil) or g.phase == "reveal"))
    local b = ui.badge
    b.ring:SetShown(timed or g == nil)
    b.num:SetShown(timed)
    b.icon:SetShown(not timed)
    if not timed then
        b.k, b.hot = nil, false
        b.ring:SetVertexColor(CREAM[1], CREAM[2], CREAM[3], 1)
        b.num:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
    end
    ui.bar:SetShown(drawn)
    ui.track:SetShown(drawn)
    paintDock()
end

function paintRight()
    if not ui then return end
    local g = game
    local d, t = ui.drill, ui.trial
    ui.setup:SetShown(not g and not d)
    ui.chat:SetShown(g ~= nil)
    t:SetShown(d ~= nil)
    if d then
        local picked = d.word ~= nil
        t.level:SetText(picked and SKT.Tiers[d.tier] or "Choose a word")
        local tone = picked and TIER_TONE[d.tier] or INK
        t.level:SetTextColor(.4 + tone[1] * .6, .4 + tone[2] * .6, .4 + tone[3] * .6)
        t.duration:SetText(Addon.Tr("%d seconds"):format(d.spent or d.time))
        t.finish:SetShown(d.phase == "draw")
        t.retry:SetShown(d.phase == "finished")
        t.five:SetShown(not picked)
        t.five.label:SetText((d.five and "|cff88ffbc" or "") .. Addon.Tr("Five strokes") .. (d.five and "|r" or ""))
        t.check:SetShown(d.five or false)
        t.rule:SetShown(not picked)
        for i, pip in ipairs(t.ink) do
            pip:SetShown(picked and d.five or false)
            pip:SetAlpha(i <= canvas.ns and .2 or 1)
        end
        t.preview:SetShown(picked)
        t.blanks:SetShown(picked)
        if picked then
            local shown = {}
            for i = 1, d.maskN do
                local ch = d.mask[i]
                shown[i] = (d.hinted[i] or not ch:find("%a")) and ch or "_"
            end
            t.blanks:SetText((table.concat(shown, " "):upper():gsub("   ", "\n")))
        end
        return
    end
    if g then
        local can = not g.over and g.phase == "draw" and g.seat ~= nil and g.seat ~= g.artist
        local got = can and g.got[g.seat] ~= nil
        ui.input:SetShown(can and not got)
        ui.gotIcon:SetShown(got)
        ui.gotText:SetShown(got)
        if got and not ui.gotOn then
            FX.PopIn(ui.gotIcon, 0, 1.6)
            FX.Fade(ui.gotText, 0.3)
        end
        ui.gotOn = got
        if not (can and not got) then ui.input:ClearFocus() end
        -- how the others are doing
        local tally = ""
        if can and not ui.warnAt then
            local all = guessers(g)
            if g.gotN <= 0 then
                tally = "Nobody has got it yet"
            elseif g.gotN >= all then
                tally = "Everyone has got it"
            else
                tally = g.gotN .. " of " .. all .. (g.gotN == 1 and " has got it" or " have got it")
            end
        end
        if not ui.warnAt then
            ui.tally:SetText(tally)
            ui.tally:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
        end
        return
    end
    paintLobby()
end

function paintLobby()
    local s = ui.setup
    local L = plobby
    local inLobby = L:Active() and not L.started
    local host = inLobby and L:IsHost()
    local guest = inLobby and not host
    s.rounds:SetText(tostring(roundsSet()))
    s.timeSeg:Select(timeSet(), true)
    s.setSeg:Select(setSet(), true)
    for _, r in ipairs(s.own) do r:SetShown(not guest) end
    s.guest:SetShown(guest and true or false)
    s.guestCard:SetShown(guest and true or false)
    if guest then
        setFace(s.guestFace, L.host)
        fit(s.guestName, nameOf(L.host), RIGHT_W - 28 - 62, 15, 10)
        s.guest:SetText("picks the rounds, the time and the words.")
    end
    s.title:SetText(inLobby and "Your lobby" or "Play together")
    if guest then s.title:SetText("In the lobby") end
    s.hostBtn:SetShown(not inLobby)
    local guild = not inLobby and Games.Party.CanAskGuild(L.kind)
    s.ask:SetShown(guild)
    s.hostBtn:SetHeight(guild and 38 or 48)
    s.go:SetShown(host and true or false)
    -- the host: Start, then asking people by name, then closing the lobby beside asking the group again
    local grouped = FDJ.GroupChannel() ~= nil
    s.inviteRow:SetShown(host and true or false)
    s.invite:SetShown(host and grouped or false)
    s.invite:ClearAllPoints()
    s.leave:SetShown(inLobby and true or false)
    s.leave:ClearAllPoints()
    s.leave:SetPoint("TOPLEFT", 14, host and -402 or -188)
    s.leave:SetWidth((host and grouped) and floor((RIGHT_W - 34) / 2) or (RIGHT_W - 28))
    s.leave:SetLabel(host and "Close lobby" or "Leave")
    s.invite:SetPoint("LEFT", s.leave, "RIGHT", 6, 0)
    s.hostBtn:SetLabel(grouped and "Open a lobby" or "Invite players")
    local msg = ui.msgText
    if not ui.msgKeep then msg = nil end
    ui.msgKeep = nil
    if host then
        local n = #L:Players()
        s.go:SetOn(n >= 2)
        if n < 2 and not msg then msg = "Waiting for someone to join." end
    end
    ui.msgText = msg
    s.msg:SetText(msg or "")
    s.msg:ClearAllPoints()
    -- the host's panel is full: their note takes the place of the record line
    s.msg:SetPoint("TOPLEFT", 14, host and -39 or guest and -232 or guild and -362 or -338)
    s.word:SetShown(not inLobby)
    s.timed:SetShown(not inLobby)
    local st = store()
    s.record:SetText((not (host and msg)) and (st.games or 0) > 0 and ("Won " .. (st.wins or 0) .. " of " .. st.games) or "")
end

function paintAll()
    if not ui then return end
    paintSide()
    paintWord()
    paintStage()
    paintRight()
end

-- ---------------------------------------------------------------- the loop
local function setBar(frac, hot)
    local w = floor(max(0, min(1, frac)) * CW)
    if ui.barW ~= w then
        ui.barW = w
        ui.bar:SetWidth(max(1, w))
    end
    if ui.barHot ~= hot then
        ui.barHot = hot
        local c = hot and HOT or ACCENT
        ui.bar:SetColorTexture(c[1], c[2], c[3], 1)
    end
end
-- The clock at the top left: a ring that runs out with the seconds in the middle, red for the last ten
-- of a drawing. Returns the seconds left when that number has just changed.
local function setClock(left, total, hot)
    local b = ui.badge
    local k = floor(max(0, min(1, left / total)) * 63 + 0.5)
    if b.k ~= k then
        b.k = k
        ringFrame(b.ring, k)
    end
    if b.hot ~= hot then
        b.hot = hot
        local c = hot and HOT or CREAM
        b.ring:SetVertexColor(c[1], c[2], c[3], 1)
        b.num:SetTextColor(c[1], c[2], c[3])
    end
    local n = math.ceil(left)
    if ui.sec == n then return nil end
    ui.sec = n
    b.num:SetText(SECS[n] or "")
    return n
end
-- where the mouse is on the page, from its bottom left corner
local function cursor()
    local x, y = GetCursorPosition()
    if type(x) ~= "number" or type(y) ~= "number" or FDJ.Secret(x) or FDJ.Secret(y) then return ui.sx, ui.sy end
    local page = canvas.frame
    local s = page:GetEffectiveScale() or 1
    if s <= 0 then s = 1 end
    return x / s - (page:GetLeft() or 0), y / s - (page:GetBottom() or 0)
end
local function hasInk()
    local d = ui.drill
    if not d or not d.five or d.phase ~= "draw" or canvas.ns + (pen.shape and 1 or 0) < 5 then return true end
    Games.Pop(ui.undo, 1.18, .16)
    play("pop")
    return false
end
local function penDown(x, y, button)
    if pen.down or not canDraw() or not hasInk() then return false end
    local erase = button == "RightButton" or tool.eraser
    local straight = not erase and tool.shape == "line" or IsShiftKeyDown and IsShiftKeyDown()
    local shape = not erase and not straight and tool.shape
    if shape and pen.enc and pen.enc:Pending() >= SKT.Limits.hold then return false end
    local ok = pen:Down(x, y, erase and 0 or tool.colour, tool.size, shape)
    if ok then
        pen.button = button or "LeftButton"
        pen.straight = straight
    end
    ui.sx, ui.sy = x, y
    if ui.full:IsShown() ~= pen.full then ui.full:SetShown(pen.full) end
    return ok
end
-- the brush as it would land: a ring the size of the stroke, with a touch of the paint in it
local function brush()
    local over = not pen.down and canDraw() and canvas.frame:IsMouseOver()
    if over then
        local x, y = cursor()
        local px = SKT.Sizes[tool.size] * 32 / 28
        if ui.ringPx ~= px then
            ui.ringPx = px
            ui.ring:SetSize(px + 3, px + 3)
            ui.ringDot:SetSize(px, px)
        end
        if ui.ringX ~= x or ui.ringY ~= y then
            ui.ringX, ui.ringY = x, y
            ui.ring:SetPoint("CENTER", canvas.frame, "BOTTOMLEFT", x, y)
            ui.ringDot:SetPoint("CENTER", canvas.frame, "BOTTOMLEFT", x, y)
        end
        local key = tool.eraser and 0 or tool.colour
        if ui.ringKey ~= key then
            ui.ringKey = key
            local p = SKT.Palette[key] or CREAM
            ui.ringDot:SetVertexColor(p[1], p[2], p[3], key == 0 and 0 or 0.45)
        end
    end
    if ui.ringOn ~= over then
        ui.ringOn = over
        ui.ring:SetShown(over)
        ui.ringDot:SetShown(over)
    end
end
local function tick(dt)
    local now = GetTime()
    local g = game or ui.drill
    -- the pen
    if pen.down then
        if not canDraw() or (IsMouseButtonDown and not IsMouseButtonDown(pen.button or "LeftButton")) then
            pen:Up()
            ui.full:SetShown(pen.full)
        else
            local x, y = cursor()
            local k = (pen.straight or pen.shape) and 1 or 1 - math.exp(-dt * 45)
            ui.sx, ui.sy = ui.sx + (x - ui.sx) * k, ui.sy + (y - ui.sy) * k
            pen:Move(ui.sx, ui.sy)
            if pen.full then ui.full:Show() end
        end
    end
    brush()
    -- what the artist drew arrives in pieces and is drawn out a little at a time
    local waiting = reader:Backlog()
    if waiting > 0 then
        reader:Step(canvas, max(1, min(400, math.ceil(waiting * 0.5 * dt / PLAY_T))))
    end
    -- scores counting up
    for i = 1, MAX_PLAYERS do
        local row = ui.rows[i]
        if row.counting then
            row.t = row.t + dt
            local k = min(1, row.t / 0.9)
            row.score:SetText(Games.Commas(floor(row.from + (row.to - row.from) * SK.Ease(k) + 0.5)))
            if k >= 1 then
                row.counting = false
                Games.Pop(row.score, 1.16, 0.19)
                if row.to > row.from then Games.Glint(row.score, "mint", 34) end
            end
        end
    end
    if ui.warnAt and now - ui.warnAt > 1.8 then
        ui.warnAt = nil
        paintRight()
    end
    if not g then
        -- with no game on, the ring is the room left on the page
        local k = floor((1 - canvas:Room()) * 63 + 0.5)
        if ui.badge.k ~= k then
            ui.badge.k = k
            ringFrame(ui.badge.ring, k)
        end
        return
    end
    if g.localOnly and g.phase ~= "draw" then return end
    if g.localOnly and g.five and g.strokes ~= canvas.ns then
        g.strokes = canvas.ns
        for i, pip in ipairs(ui.trial.ink) do pip:SetAlpha(i <= canvas.ns and .2 or 1) end
        if g.strokes == 5 then Games.Pop(ui.trial.finish, 1.05, .25) end
    end
    if g.over then
        finalStep(dt)
        return
    end
    local t = now - g.t0
    if g.phase == "pick" and g.artist then
        local n = setClock(max(0, PICK_T - t), PICK_T, false)
        if n then
            local p = ui.pick
            p.count:SetText(p.mine and SECS[n] or DOTS[n % 4 + 1])
            if p.mine and n <= 5 and n > 0 then
                Games.Pop(p.count, 1.3, 0.2)
                play("tick")
            end
        end
        if g.seat == g.artist and t >= PICK_T then choose(math.random(1, 3))
        elseif g.seat ~= g.artist and t >= PICK_T and not g.gapAt then g.gapAt = now end
    elseif g.phase == "draw" then
        local left = max(0, g.time - t)
        setBar(left / g.time, left <= 10)
        local n = setClock(left, g.time, left <= 10)
        if n and n <= 10 and n > 0 then
            Games.Pop(ui.badge.num, n <= 5 and 1.4 or 1.2, 0.2)
            FX.Ripple(ui.badge.halo, 1.5, 0.5)
            if n <= 5 then play("tick") end
        end
        if g.seat == g.artist then
            if g.hints < SKT.HintCount(g.word) and t >= SKT.HintAt[g.hints + 1] * g.time then giveHint(g) end
            if g.localOnly then
                if t >= g.time then finishPractice() end
                return
            end
            if enc:Pending() > 0 and (now - g.lastFlush >= FLUSH or enc:Pending() >= ROOM) then
                flush(g)
            elseif g.resend then
                sendAgain(g)
            end
            if t >= g.time or (g.allAt and now - g.allAt >= 0.8) then artistEnd() end
        end
    elseif g.phase == "reveal" then
        local total = g.void and SKIP_T or REVEAL_T
        local n = setClock(max(0, total - t), total, false)
        if n then
            local last = g.rounds and g.n >= (g.turns or 0)
            ui.reveal.count:SetText((last and "Final scores in " or "Next turn in ") .. (SECS[n] or ""))
        end
        if g.seat == g.artist and g.resend then sendAgain(g) end
    end
    if game ~= g or g.over then return end
    -- a piece of the drawing is missing: ask for it, a few times at most
    if g.gapAt and g.seat ~= g.artist and now - g.gapAt > GAP_WAIT and now - (g.askedAt or -10) > 6 and g.asks < 6 then
        g.askedAt, g.asks = now, g.asks + 1
        requestStroke(g, inbox.have)
    end
    if g.host then
        t = now - g.t0
        if g.phase == "lead" then
            if t >= LEAD then hostNext() end
        elseif g.phase == "reveal" then
            if t >= (g.void and SKIP_T or REVEAL_T) then hostNext() end
        elseif g.phase == "pick" then
            if t >= PICK_T + GRACE then hostSkip(2) end
        elseif g.phase == "draw" then
            if t >= g.time + GRACE then hostSkip(2) end
        end
        if game == g and not g.over and (g.phase == "pick" or g.phase == "draw") and now - g.checked >= 2 then
            g.checked = now
            if g.artist ~= g.seat and away(g.players[g.artist]) then
                g.gone[g.artist] = true
                hostSkip(1)
            end
        end
    elseif g.back then
        -- back after a reload and nobody answered: the game is gone
        if now - g.back > 10 then
            game = nil
            plobby:Leave(true)
            store().live = nil
            paintAll()
        end
    elseif now - g.heard > (g.time or 120) + 60 then
        endParty("Lost contact with the host.")
    end
end

-- ---------------------------------------------------------------- the window
local function toolButton(parent, icon, tip, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(28, 28)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(1, 1, 1, 1)
    b.bg:SetVertexColor(1, 0.93, 0.85, 0.09)
    b.sel = b:CreateTexture(nil, "BORDER")
    b.sel:SetAllPoints()
    b.sel:SetColorTexture(1, 1, 1, 1)
    b.sel:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 0.38)
    b.sel:Hide()
    b.under = b:CreateTexture(nil, "ARTWORK", nil, 2)
    b.under:SetPoint("BOTTOMLEFT", 6, 2)
    b.under:SetPoint("BOTTOMRIGHT", -6, 2)
    b.under:SetHeight(2)
    b.under:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    b.under:Hide()
    if icon then
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("CENTER")
        b.icon:SetSize(18, 18)
        b.icon:SetTexture(MEDIA .. icon, nil, nil, "TRILINEAR")
        b.icon:SetVertexColor(CREAM[1], CREAM[2], CREAM[3])
    end
    b:SetScript("OnEnter", function(self)
        self.bg:SetVertexColor(1, 0.93, 0.85, 0.20)
        if tip then Kit.Tip(self, tip) end
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetVertexColor(1, 0.93, 0.85, 0.09)
        if Kit.HideTip then Kit.HideTip() end
    end)
    b:SetScript("OnClick", function(self)
        fn(self)
        play("pop")
        if icon then Games.Pop(self.icon, 1.25, 0.16) end
        paintDock()
    end)
    return b
end

function make.top(f)
    -- along the top: the clock and the round, the word, and who is drawing
    local badge = CreateFrame("Frame", nil, f)
    badge:SetSize(52, 52)
    badge:SetPoint("TOPLEFT", 20, -49)
    badge.back = badge:CreateTexture(nil, "BACKGROUND")
    badge.back:SetTexture(MEDIA .. "sk-disc-big", nil, nil, "TRILINEAR")
    badge.back:SetAllPoints()
    badge.back:SetVertexColor(0.085, 0.062, 0.052, 1)
    badge.track = badge:CreateTexture(nil, "BORDER")
    badge.track:SetTexture(MEDIA .. "da-hoop", nil, nil, "TRILINEAR")
    badge.track:SetAllPoints()
    badge.track:SetVertexColor(1, 0.93, 0.85, 0.13)
    badge.ring = badge:CreateTexture(nil, "ARTWORK")
    badge.ring:SetTexture(MEDIA .. "da-clock")
    badge.ring:SetAllPoints()
    badge.ring:SetVertexColor(CREAM[1], CREAM[2], CREAM[3], 1)
    ringFrame(badge.ring, 63)
    badge.halo = badge:CreateTexture(nil, "ARTWORK", nil, 1)
    badge.halo:SetTexture(MEDIA .. "da-hoop", nil, nil, "TRILINEAR")
    badge.halo:SetAllPoints()
    badge.halo:SetVertexColor(HOT[1], HOT[2], HOT[3], 1)
    badge.halo:SetAlpha(0)
    badge.icon = badge:CreateTexture(nil, "ARTWORK", nil, 2)
    badge.icon:SetTexture(MEDIA .. "da-i-pencil", nil, nil, "TRILINEAR")
    badge.icon:SetSize(22, 22)
    badge.icon:SetPoint("CENTER")
    badge.icon:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3])
    badge.num = Kit.Text(badge, 22, CREAM, "CENTER")
    badge.num:SetPoint("CENTER")
    ui.badge = badge
    ui.sideTitle = Kit.Text(f, 17, CREAM, "LEFT")
    ui.sideTitle:SetPoint("BOTTOMLEFT", badge, "RIGHT", 11, 1)
    ui.sideSub = Kit.Text(f, 12, SOFT, "LEFT")
    ui.sideSub:SetPoint("TOPLEFT", badge, "RIGHT", 11, -3)

    local chip = CreateFrame("Frame", nil, f)
    chip:SetSize(RIGHT_W, 46)
    chip:SetPoint("TOPLEFT", CX + CW + EDGE + 10, -52)
    chip.back = make.slab(chip)
    chip.back:Tint(0, 0, 0, 0.34)
    chip.face = newFace(chip, 36)
    chip.face:SetPoint("LEFT", 6, 0)
    chip.mark = chip.face:CreateTexture(nil, "OVERLAY")
    chip.mark:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
    chip.mark:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3])
    chip.mark:SetSize(18, 18)
    chip.mark:SetPoint("CENTER", chip.face, "BOTTOMRIGHT", -4, 5)
    chip.pencil = chip.face:CreateTexture(nil, "OVERLAY", nil, 1)
    chip.pencil:SetTexture(MEDIA .. "da-i-pencil", nil, nil, "TRILINEAR")
    chip.pencil:SetVertexColor(0.12, 0.07, 0.05)
    chip.pencil:SetSize(12, 12)
    chip.pencil:SetPoint("CENTER", chip.mark, "CENTER", 0, 0)
    chip.name = Kit.Text(chip, 16, C.white, "LEFT")
    chip.name:SetPoint("BOTTOMLEFT", chip.face, "RIGHT", 13, 0)
    chip.label = Kit.Text(chip, 12, SOFT, "LEFT")
    chip.label:SetPoint("TOPLEFT", chip.face, "RIGHT", 13, -3)
    chip:Hide()
    ui.artist = chip

    local host = CreateFrame("Frame", nil, f)
    host:SetSize(CW, 32)
    host:SetPoint("TOPLEFT", CX, -68)
    ui.slotsHost = host
    ui.caption = Kit.Text(f, 12, SOFT, "CENTER")
    ui.caption:SetPoint("BOTTOM", host, "TOP", 0, 2)
    ui.count = Kit.Text(host, 12, SOFT, "LEFT")
    for i = 1, 24 do
        local s = CreateFrame("Frame", nil, host)
        s:SetSize(20, 28)
        local slot = { frame = s, small = false }
        -- a tile with a darker edge under it, so it stands up from the desk
        slot.lip = s:CreateTexture(nil, "BACKGROUND")
        slot.lip:SetColorTexture(1, 1, 1, 1)
        slot.lip:SetPoint("TOPLEFT", 0, -3)
        slot.lip:SetPoint("BOTTOMRIGHT", 0, -2)
        slot.tile = s:CreateTexture(nil, "BORDER")
        slot.tile:SetColorTexture(1, 1, 1, 1)
        slot.tile:SetAllPoints()
        slot.line = s:CreateTexture(nil, "ARTWORK")
        slot.line:SetPoint("BOTTOMLEFT", 4, 4)
        slot.line:SetPoint("BOTTOMRIGHT", -4, 4)
        slot.line:SetHeight(2)
        slot.line:SetColorTexture(CREAM[1], CREAM[2], CREAM[3], 0.55)
        slot.text = Kit.Text(s, 18, DARK, "CENTER")
        slot.text:SetPoint("CENTER", 0, 0)
        slot.text:SetShadowColor(0, 0, 0, 0)
        slot.glow = s:CreateTexture(nil, "BACKGROUND", nil, -1)
        slot.glow:SetTexture(GLOW)
        slot.glow:SetBlendMode("ADD")
        slot.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
        slot.glow:SetSize(54, 54)
        slot.glow:SetPoint("CENTER", 0, 0)
        slot.glow:SetAlpha(0)
        s:Hide()
        ui.slots[i] = slot
    end
end

function make.side(f)
    -- left: everyone, and how they are doing
    local side = CreateFrame("Frame", nil, f)
    side:SetSize(SIDE_W, COL_H)
    side:SetPoint("TOPLEFT", 16, COL_Y)
    make.board(side)
    ui.side = side
    for i = 1, MAX_PLAYERS do
        local row = CreateFrame("Frame", nil, side)
        row:SetSize(ROW_W, 42)
        row:SetPoint("TOPLEFT", 6, -8 - (i - 1) * 46)
        row.card = make.slab(row)
        row.card:Tint(1, 0.93, 0.85, 0.07)
        row.glow = row:CreateTexture(nil, "BORDER")
        row.glow:SetPoint("TOPLEFT", 2, -2)
        row.glow:SetPoint("BOTTOMRIGHT", -2, 2)
        row.glow:SetColorTexture(GOOD[1], GOOD[2], GOOD[3], 1)
        row.glow:SetAlpha(0)
        row.bar = row:CreateTexture(nil, "ARTWORK")
        row.bar:SetPoint("TOPLEFT", 0, -6)
        row.bar:SetPoint("BOTTOMLEFT", 0, 6)
        row.bar:SetWidth(3)
        row.empty = Kit.Text(row, 12, { 0.50, 0.44, 0.40 }, "CENTER")
        row.empty:SetPoint("CENTER", 0, 0)
        row.empty:SetText("Empty seat")
        row.empty:Hide()
        row.face = newFace(row, 30)
        row.face:SetPoint("LEFT", 10, 0)
        -- what they are up to this turn: a pencil for the artist, a tick for a right guess
        local badge = CreateFrame("Frame", nil, row.face)
        badge:SetSize(16, 16)
        badge:SetPoint("CENTER", row.face, "BOTTOMRIGHT", -3, 4)
        badge.disc = badge:CreateTexture(nil, "ARTWORK")
        badge.disc:SetAllPoints()
        badge.disc:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
        badge.icon = badge:CreateTexture(nil, "OVERLAY")
        badge.icon:SetSize(10, 10)
        badge.icon:SetPoint("CENTER")
        badge.icon:SetVertexColor(0.10, 0.07, 0.05)
        badge:Hide()
        row.badge = badge
        row.name = Kit.Text(row, 13, C.white, "LEFT")
        row.name:SetPoint("TOPLEFT", 48, -6)
        row.rank = Kit.Text(row, 11, SOFT, "RIGHT")
        row.rank:SetPoint("TOPRIGHT", -7, -7)
        row.state = Kit.Text(row, 11, SOFT, "LEFT")
        row.state:SetPoint("BOTTOMLEFT", 48, 6)
        row.score = Kit.Text(row, 14, GOLD, "RIGHT")
        row.score:SetPoint("BOTTOMRIGHT", -7, 5)
        row.gain = Kit.Text(row, 13, GOOD, "RIGHT")
        row.gain:SetPoint("BOTTOMRIGHT", -7, 20)
        row.gain:SetAlpha(0)
        row:Hide()
        ui.rows[i] = row
    end
    -- with no lobby open: what the game is, in three steps, and how you have done at it
    local alone = CreateFrame("Frame", nil, side)
    alone:SetAllPoints()
    alone.art = alone:CreateTexture(nil, "ARTWORK")
    alone.art:SetTexture(MEDIA .. "cover-sketch", nil, nil, "TRILINEAR")
    alone.art:SetSize(ROW_W, ROW_W / 2)
    alone.art:SetPoint("TOP", 0, -8)
    alone.glow = alone:CreateTexture(nil, "BACKGROUND")
    alone.glow:SetTexture(GLOW)
    alone.glow:SetBlendMode("ADD")
    alone.glow:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3])
    alone.glow:SetSize(180, 112)
    alone.glow:SetPoint("CENTER", alone.art, "CENTER", 0, 0)
    alone.glow:SetAlpha(0.22)
    local steps = { { "da-i-pencil", "One draws", ACCENT }, { "da-i-chat", "The rest guess", { 0.52, 0.78, 1.00 } },
        { "da-i-crown", "Quick guesses win", GOLD } }
    for i, d in ipairs(steps) do
        local card = CreateFrame("Frame", nil, alone)
        card:SetSize(ROW_W, 52)
        card:SetPoint("TOPLEFT", 6, -104 - (i - 1) * 58)
        local wash = Kit.Gradient(card, "HORIZONTAL", d[3], .19, .045)
        wash:SetAllPoints()
        local disc = card:CreateTexture(nil, "BORDER")
        disc:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
        disc:SetSize(32, 32)
        disc:SetPoint("LEFT", 8, 0)
        disc:SetVertexColor(d[3][1], d[3][2], d[3][3])
        local icon = card:CreateTexture(nil, "ARTWORK")
        icon:SetTexture(MEDIA .. d[1], nil, nil, "TRILINEAR")
        icon:SetSize(18, 18)
        icon:SetPoint("CENTER", disc, "CENTER", 0, 0)
        icon:SetVertexColor(0.13, 0.08, 0.06)
        local num = Kit.Text(card, 12, d[3], "LEFT")
        num:SetPoint("TOPLEFT", 50, -9)
        num:SetText("Step " .. i)
        local text = Kit.Text(card, 13, CREAM, "LEFT")
        text:SetPoint("BOTTOMLEFT", 50, 10)
        fit(text, d[2], ROW_W - 58, 13)
    end
    local function stat(x, label, tone)
        local card = CreateFrame("Frame", nil, alone)
        card:SetSize((ROW_W - 6) / 2, 60)
        card:SetPoint("TOPLEFT", x, -288)
        make.slab(card):Tint(0, 0, 0, 0.36)
        local value = Kit.Text(card, 22, tone, "CENTER")
        value:SetPoint("TOP", 0, -9)
        local cap = Kit.Text(card, 11, SOFT, "CENTER")
        cap:SetPoint("BOTTOM", 0, 9)
        cap:SetText(label)
        return value
    end
    alone.games = stat(6, Addon.TrAs("Games", "played"), CREAM)
    alone.wins = stat(6 + (ROW_W - 6) / 2 + 6, "Wins", GOLD)
    -- how often you win, as a bar
    local rate = CreateFrame("Frame", nil, alone)
    rate:SetSize(ROW_W, 50)
    rate:SetPoint("TOPLEFT", 6, -354)
    make.slab(rate):Tint(0, 0, 0, 0.36)
    rate.cap = Kit.Text(rate, 11, SOFT, "LEFT")
    rate.cap:SetPoint("TOPLEFT", 10, -9)
    rate.cap:SetText("Win rate")
    rate.value = Kit.Text(rate, 12, GOLD, "RIGHT")
    rate.value:SetPoint("TOPRIGHT", -10, -8)
    rate.groove = rate:CreateTexture(nil, "BORDER")
    rate.groove:SetPoint("BOTTOMLEFT", 10, 11)
    rate.groove:SetSize(ROW_W - 20, 6)
    rate.groove:SetColorTexture(1, 0.93, 0.85, 0.12)
    rate.bar = rate:CreateTexture(nil, "ARTWORK")
    rate.bar:SetPoint("BOTTOMLEFT", 10, 11)
    rate.bar:SetSize(1, 6)
    rate.bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    alone.rate = rate
    alone.size = Kit.Text(alone, 13, SOFT, "CENTER")
    alone.size:SetPoint("BOTTOM", 0, 22)
    alone.size:SetText("Two to ten players")
    ui.alone = alone
end

-- the page in its frame; returns the frame level everything laid over it starts from
function make.page(f)
    local frame = CreateFrame("Frame", nil, f)
    frame:SetSize(CW + 2 * EDGE, CH + 2 * EDGE)
    frame:SetPoint("TOPLEFT", CX - EDGE, CY + EDGE)
    shadowUnder(frame, CW + 2 * EDGE, CH + 2 * EDGE)
    -- a wooden frame: a dark line, the wood with a lit top edge, and a dark line where the page drops in
    local function layer(sub, inset, r, g, b)
        local t = frame:CreateTexture(nil, "BACKGROUND", nil, sub)
        t:SetPoint("TOPLEFT", inset, -inset)
        t:SetPoint("BOTTOMRIGHT", -inset, inset)
        t:SetColorTexture(r, g, b, 1)
        return t
    end
    layer(1, 0, 0.07, 0.05, 0.04)
    layer(2, 1, 0.34, 0.23, 0.15)
    local lit = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    lit:SetPoint("TOPLEFT", 1, -1)
    lit:SetPoint("TOPRIGHT", -1, -1)
    Addon.UIKit.PixelLine(lit)
    lit:SetColorTexture(0.56, 0.40, 0.27, 1)
    local dim = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    dim:SetPoint("BOTTOMLEFT", 1, 1)
    dim:SetPoint("BOTTOMRIGHT", -1, 1)
    Addon.UIKit.PixelLine(dim)
    dim:SetColorTexture(0.22, 0.15, 0.10, 1)
    layer(4, EDGE - 1, 0.10, 0.07, 0.05)
    ui.pageFrame = frame
    -- the page is a child of its frame, so the frame can never be drawn over the paper
    canvas = SKT.NewCanvas(frame)
    canvas.frame:SetPoint("TOPLEFT", EDGE, -EDGE)
    enc, reader = SKT.Encoder(), SKT.Reader()
    pen = SKT.Pen(canvas, nil)
    canvas.frame:EnableMouse(true)
    canvas.frame:SetScript("OnMouseDown", function(_, button)
        ui.input:ClearFocus()
        if button ~= "LeftButton" and button ~= "RightButton" then return end
        local x, y = cursor()
        penDown(x, y, button)
    end)
    canvas.frame:SetScript("OnMouseUp", function(_, button)
        if pen.down and button == pen.button then
            local x, y = cursor()
            pen:Move(x, y)
            pen:Up()
            ui.full:SetShown(pen.full)
        end
    end)
    ui.ringDot = canvas.top:CreateTexture(nil, "OVERLAY")
    ui.ringDot:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
    ui.ringDot:Hide()
    ui.ring = canvas.top:CreateTexture(nil, "OVERLAY", nil, 1)
    ui.ring:SetTexture(MEDIA .. "da-ring", nil, nil, "TRILINEAR")
    ui.ring:SetVertexColor(0.10, 0.08, 0.06, 0.75)
    ui.ring:Hide()
    local top = (canvas.level or 1) + SKT.Limits.layers + 10
    -- over the paint: the shade where the page sits in its frame, and the time left as a line along the top
    local barHost = CreateFrame("Frame", nil, canvas.frame)
    barHost:SetAllPoints()
    barHost:SetFrameLevel(top)
    local dip = barHost:CreateTexture(nil, "BACKGROUND")
    dip:SetAllPoints()
    dip:SetTexture(MEDIA .. "da-inset")
    ui.track = barHost:CreateTexture(nil, "ARTWORK")
    ui.track:SetPoint("TOPLEFT")
    ui.track:SetSize(CW, 4)
    ui.track:SetColorTexture(0, 0, 0, 0.18)
    ui.bar = barHost:CreateTexture(nil, "ARTWORK", nil, 1)
    ui.bar:SetPoint("TOPLEFT")
    ui.bar:SetSize(CW, 4)
    ui.bar:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    ui.note = Kit.Text(barHost, 16, { 0.30, 0.22, 0.14 }, "CENTER")
    ui.note:SetPoint("CENTER")
    ui.note:SetShadowColor(0, 0, 0, 0)
    ui.full = Kit.Text(barHost, 12, { 0.62, 0.10, 0.12 }, "CENTER")
    ui.full:SetPoint("BOTTOM", 0, 8)
    ui.full:SetShadowColor(0, 0, 0, 0)
    ui.full:SetText("The page is full.")
    ui.full:Hide()
    -- who is drawing, across the top of the page for a moment as the turn starts
    local s = CreateFrame("Frame", nil, canvas.frame)
    s:SetFrameLevel(top + 1)
    s:SetSize(240, 40)
    s:SetPoint("TOP", 0, -22)
    make.board(s)
    s.band = s:CreateTexture(nil, "BORDER")
    s.band:SetPoint("BOTTOMLEFT", 10, 3)
    s.band:SetPoint("BOTTOMRIGHT", -10, 3)
    s.band:SetHeight(2)
    s.band:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    s.face = newFace(s, 28)
    s.face:SetPoint("LEFT", 10, 1)
    s.text = Kit.Text(s, 16, C.white, "LEFT")
    s.text:SetPoint("LEFT", 48, 1)
    s.anim = s:CreateAnimationGroup()
    local a = s.anim:CreateAnimation("Alpha")
    a:SetOrder(1)
    a:SetFromAlpha(0)
    a:SetToAlpha(1)
    a:SetDuration(0.18)
    local drop = s.anim:CreateAnimation("Translation")
    drop:SetOrder(1)
    s.drop = drop
    drop:SetDuration(0.18)
    if drop.SetSmoothing then drop:SetSmoothing("OUT") end
    local hold = s.anim:CreateAnimation("Alpha")
    hold:SetOrder(2)
    hold:SetFromAlpha(1)
    hold:SetToAlpha(1)
    hold:SetDuration(1.3)
    local out = s.anim:CreateAnimation("Alpha")
    out:SetOrder(3)
    out:SetFromAlpha(1)
    out:SetToAlpha(0)
    out:SetDuration(0.4)
    s.anim:SetScript("OnFinished", function() s:Hide() end)
    s:Hide()
    ui.splash = s
    return top
end

function make.pick(th, top)
    -- choosing a word: three cards for the artist, and for everyone else a note of who is choosing
    local pick = CreateFrame("Frame", nil, canvas.frame)
    pick:SetAllPoints()
    pick:SetFrameLevel(top + 2)
    pick:EnableMouse(true)
    local veil = pick:CreateTexture(nil, "BACKGROUND")
    veil:SetAllPoints()
    veil:SetColorTexture(.097, .055, .036, 1)
    pick.veil = veil
    local tableTop = pick:CreateTexture(nil, "BACKGROUND", nil, 1)
    tableTop:SetAllPoints()
    tableTop:SetTexture(MEDIA .. "da-desk")
    tableTop:SetTexCoord(0, 1, .125, .875)
    tableTop:SetAlpha(.64)
    local vignette = pick:CreateTexture(nil, "BACKGROUND", nil, 2)
    vignette:SetAllPoints()
    vignette:SetTexture(MEDIA .. "da-inset")
    pick.face = newFace(pick, 64)
    pick.face:SetPoint("TOP", 0, -74)
    pick.title = Kit.Text(pick, 23, CREAM, "CENTER")
    pick.title:SetShadowColor(0, 0, 0, .85)
    pick.title:SetShadowOffset(1, -1)
    pick.title:SetPoint("TOP", 0, -34)
    pick.count = Kit.Text(pick, 30, th.accent, "CENTER")
    pick.count:SetPoint("TOP", 0, -302)
    pick.cards = {}
    for i = 1, 3 do
        local tone = TIER_TONE[i]
        local c = CreateFrame("Button", nil, pick)
        c:SetSize(156, 164)
        c:SetPoint("TOP", (i - 2) * 168, -98)
        shadowUnder(c, 156, 164)
        -- a card in the colour of its shelf, with a sheet of paper set into it
        make.slab(c):Tint(tone[1], tone[2], tone[3], 1)
        local sheet = CreateFrame("Frame", nil, c)
        sheet:SetPoint("TOPLEFT", 4, -28)
        sheet:SetPoint("BOTTOMRIGHT", -4, 4)
        c.fill = make.slab(sheet)
        c.fill:Tint(SKT.Paper[1], SKT.Paper[2], SKT.Paper[3], 1)
        c.grain = sheet:CreateTexture(nil, "BORDER")
        c.grain:SetAllPoints()
        c.grain:SetTexture(MEDIA .. "da-paper")
        c.grain:SetTexCoord(0.1 + i * 0.2, 0.4 + i * 0.2, 0.2, 0.55)
        c.tier = Kit.Text(c, 14, C.white, "CENTER")
        for rank = 1, i do
            local dot = sheet:CreateTexture(nil, "ARTWORK")
            dot:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
            dot:SetVertexColor(tone[1], tone[2], tone[3])
            dot:SetSize(8, 8)
            dot:SetPoint("TOP", (rank - (i + 1) / 2) * 11, -11)
        end
        c.tier:SetPoint("CENTER", c, "TOP", 0, -15)
        c.tier:SetText(SKT.Tiers[i])
        c.word = Kit.Text(sheet, 19, DARK, "CENTER")
        c.word:SetPoint("CENTER", sheet, "CENTER", 0, 2)
        c.word:SetWidth(136)
        c.word:SetWordWrap(true)
        c.word:SetShadowColor(0, 0, 0, 0)
        c.mult = Kit.Text(sheet, 12, tone, "CENTER")
        c.mult:SetPoint("BOTTOM", 0, 12)
        c.mult:SetShadowColor(0, 0, 0, 0)
        c.mult:SetText(i > 1 and ("x" .. SKT.Mult[i] .. " points") or "")
        c:SetScript("OnEnter", function(self)
            self.fill:Tint(1, 0.985, 0.93, 1)
            Games.Pop(self, 1.05, 0.16)
        end)
        c:SetScript("OnLeave", function(self) self.fill:Tint(SKT.Paper[1], SKT.Paper[2], SKT.Paper[3], 1) end)
        c:SetScript("OnClick", function() choose(i) end)
        pick.cards[i] = c
    end
    pick:Hide()
    ui.pick = pick
end

function make.reveal(th, top)
    -- the word, and who earned what
    local reveal = CreateFrame("Frame", nil, canvas.frame)
    reveal:SetAllPoints()
    reveal:SetFrameLevel(top + 2)
    reveal:EnableMouse(true)
    local shade = reveal:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    shade:SetColorTexture(0.05, 0.04, 0.05, 0.50)
    local plate = CreateFrame("Frame", nil, reveal)
    plate:SetSize(340, 200)
    plate:SetPoint("CENTER")
    make.board(plate)
    plate.band = plate:CreateTexture(nil, "BORDER")
    plate.band:SetPoint("TOP", 0, -3)
    plate.band:SetSize(120, 2)
    plate.band:SetColorTexture(th.accent[1], th.accent[2], th.accent[3], 1)
    plate.rule = plate:CreateTexture(nil, "BORDER")
    plate.rule:SetPoint("TOPLEFT", 20, -76)
    plate.rule:SetPoint("TOPRIGHT", -20, -76)
    Addon.UIKit.PixelLine(plate.rule)
    plate.rule:SetColorTexture(1, 1, 1, 0.10)
    reveal.plate = plate
    reveal.head = Kit.Text(plate, 13, SOFT, "CENTER")
    reveal.head:SetPoint("TOP", 0, -14)
    reveal.word = Kit.Text(plate, 28, GOLD, "CENTER")
    reveal.word:SetPoint("CENTER", plate, "TOP", 0, -50)
    reveal.lines, reveal.order = {}, {}
    for i = 1, MAX_PLAYERS do
        local line = CreateFrame("Frame", nil, plate)
        line:SetSize(296, 22)
        line.face = newFace(line, 20)
        line.face:SetPoint("LEFT", 0, 0)
        line.name = Kit.Text(line, 14, C.white, "LEFT")
        line.name:SetPoint("LEFT", 28, 0)
        line.pts = Kit.Text(line, 15, GOOD, "RIGHT")
        line.pts:SetPoint("RIGHT")
        reveal.lines[i] = line
    end
    reveal.count = Kit.Text(plate, 12, SOFT, "LEFT")
    reveal.count:SetPoint("BOTTOMLEFT", 22, 16)
    reveal.next = make.pill(plate, "Next", 84, 30, function() hostNext() end, true, 14)
    reveal.next:SetPoint("BOTTOMRIGHT", -20, 10)
    reveal:Hide()
    ui.reveal = reveal
end

function make.final(th, top)
    -- the end: the steps, and the list beside them
    local final = CreateFrame("Frame", nil, canvas.frame)
    final:SetAllPoints()
    final:SetFrameLevel(top + 4)
    final:EnableMouse(true)
    local dark = final:CreateTexture(nil, "BACKGROUND")
    dark:SetAllPoints()
    dark:SetColorTexture(0.065, 0.05, 0.06, 1)
    final.glow = final:CreateTexture(nil, "BACKGROUND", nil, 1)
    final.glow:SetTexture(GLOW)
    final.glow:SetBlendMode("ADD")
    final.glow:SetVertexColor(th.accent[1], th.accent[2], th.accent[3])
    final.glow:SetSize(CW * 1.2, 340)
    final.glow:SetPoint("CENTER", final, "BOTTOM", 0, 20)
    final.glow:SetAlpha(0.16)
    final.floor = final:CreateTexture(nil, "BORDER")
    final.floor:SetPoint("BOTTOMLEFT", 0, 0)
    final.floor:SetPoint("BOTTOMRIGHT", 0, 0)
    final.floor:SetHeight(POD.base)
    final.floor:SetColorTexture(0, 0, 0, 0.35)
    final.title = Kit.Text(final, 26, C.white, "CENTER")
    final.title:SetPoint("TOP", 0, -16)
    final.sub = Kit.Text(final, 13, SOFT, "CENTER")
    final.sub:SetPoint("TOP", 0, -50)
    final.cols, final.rest, final.order = {}, {}, {}
    for i = 1, 3 do
        local col = CreateFrame("Frame", nil, final)
        col:SetSize(POD.w, 10)
        col.bar = col:CreateTexture(nil, "ARTWORK")
        col.bar:SetPoint("BOTTOM", 0, 0)
        col.bar:SetWidth(POD.w)
        col.band = col:CreateTexture(nil, "ARTWORK", nil, 1)
        col.band:SetPoint("TOPLEFT", col.bar, "TOPLEFT")
        col.band:SetPoint("TOPRIGHT", col.bar, "TOPRIGHT")
        col.band:SetHeight(4)
        col.place = Kit.Text(col, 20, GOLD, "CENTER")
        col.place:SetPoint("TOP", col.bar, "TOP", 0, -14)
        col.score = Kit.Text(col, 18, GOLD, "CENTER")
        col.score:SetPoint("BOTTOM", col.bar, "TOP", 0, 5)
        col.name = Kit.Text(col, 14, C.white, "CENTER")
        col.name:SetPoint("BOTTOM", col.score, "TOP", 0, 3)
        col.face = newFace(col, 44)
        col.face:SetPoint("BOTTOM", col.name, "TOP", 0, 6)
        col.crown = col.face:CreateTexture(nil, "OVERLAY")
        col.crown:SetTexture(MEDIA .. "sk-crown", nil, nil, "TRILINEAR")
        col.crown:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
        col.crown:SetSize(28, 28)
        col.crown:SetPoint("BOTTOM", col.face, "TOP", 0, -3)
        col.crown:Hide()
        col:Hide()
        final.cols[i] = col
    end
    for i = 1, MAX_PLAYERS - 3 do
        local row = CreateFrame("Frame", nil, final)
        row:SetSize(190, 26)
        row:SetPoint("TOPRIGHT", -10, -74 - (i - 1) * 30)
        make.slab(row):Tint(1, 0.93, 0.85, 0.08)
        row.place = Kit.Text(row, 11, SOFT, "LEFT")
        row.place:SetPoint("LEFT", 7, 0)
        row.face = newFace(row, 20)
        row.face:SetPoint("LEFT", 34, 0)
        row.name = Kit.Text(row, 13, C.white, "LEFT")
        row.name:SetPoint("LEFT", 60, 0)
        row.score = Kit.Text(row, 13, GOLD, "RIGHT")
        row.score:SetPoint("RIGHT", -7, 0)
        row:Hide()
        final.rest[i] = row
    end
    final.done = make.pill(final, "Menu", 92, 32, function() toIdle() end, false, 14)
    final.done:SetPoint("BOTTOMRIGHT", -12, 12)
    final.again = make.pill(final, "Play again", 124, 32, function()
        toIdle()
        if plobby:Host() then paintAll() end
    end, true, 14)
    final.again:SetPoint("RIGHT", final.done, "LEFT", -8, 0)
    final:Hide()
    ui.final = final
end

function make.dock(f)
    -- under the page: the paint box, or the box a guess is typed in
    local dock = CreateFrame("Frame", nil, f)
    dock:SetSize(CW + 2 * EDGE, DOCK_H)
    dock:SetPoint("TOPLEFT", CX - EDGE, COL_Y - (CH + 2 * EDGE) - 10)
    make.board(dock)
    ui.dock = dock
    local tools = CreateFrame("Frame", nil, dock)
    tools:SetAllPoints()
    tools.level = tools:GetFrameLevel() or 1
    ui.tools = tools
    -- the paints: two rows of pots, the one in use ringed
    for i = 1, #SKT.Palette do
        local p = SKT.Palette[i]
        local b = CreateFrame("Button", nil, tools)
        b:SetSize(22, 22)
        b:SetPoint("TOPLEFT", 10 + ((i - 1) % 10) * 22, -8 - floor((i - 1) / 10) * 22)
        b.rim = b:CreateTexture(nil, "BORDER")
        b.rim:SetPoint("CENTER")
        b.rim:SetSize(22, 22)
        b.rim:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
        b.rim:SetVertexColor(1, 0.93, 0.85, 0.22)
        b.paint = b:CreateTexture(nil, "ARTWORK")
        b.paint:SetPoint("CENTER")
        b.paint:SetSize(22, 22)
        b.paint:SetTexture(MEDIA .. "da-pot", nil, nil, "TRILINEAR")
        b.paint:SetVertexColor(p[1], p[2], p[3])
        b.sel = b:CreateTexture(nil, "OVERLAY")
        b.sel:SetPoint("CENTER")
        b.sel:SetSize(28, 28)
        b.sel:SetTexture(MEDIA .. "da-hoop", nil, nil, "TRILINEAR")
        b.sel:Hide()
        b:SetScript("OnEnter", function() Games.Pop(b.paint, 1.18, 0.14) end)
        b:SetScript("OnClick", function()
            tool.colour, tool.eraser = i, false
            Games.Pop(b.paint, 1.25, 0.15)
            play("pop")
            paintDock()
        end)
        ui.swatches[i] = b
    end
    local function rule(x)
        local t = tools:CreateTexture(nil, "ARTWORK")
        t:SetSize(1, 36)
        t:SetPoint("TOPLEFT", x, -12)
        t:SetColorTexture(1, 0.93, 0.85, 0.12)
    end
    rule(236)
    -- the brushes, each shown as the dot it leaves
    for i = 0, 3 do
        local b = toolButton(tools, nil, nil, function() tool.size = i end)
        b:SetPoint("TOPLEFT", 242 + i * 29, -8)
        b:SetHeight(44)
        local px = SKT.Sizes[i] * 32 / 28
        -- a pale rim, so a dark paint still shows on the dark button
        b.halo = b:CreateTexture(nil, "ARTWORK")
        b.halo:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
        b.halo:SetSize(px + 3, px + 3)
        b.halo:SetPoint("CENTER")
        b.halo:SetVertexColor(1, 0.93, 0.85, 0.53)
        b.dot = b:CreateTexture(nil, "ARTWORK", nil, 1)
        b.dot:SetTexture(MEDIA .. "da-dot", nil, nil, "TRILINEAR")
        b.dot:SetSize(px, px)
        b.dot:SetPoint("CENTER")
        ui.sizes[i + 1] = b
    end
    rule(362)
    -- Drawing tools above, corrections below. All send ordinary strokes.
    local function toolAt(col, row, icon, tip, fn)
        local b = toolButton(tools, icon, tip, fn)
        b:SetSize(36, 25)
        b:SetPoint("TOPLEFT", 370 + col * 38, -4 - row * 27)
        return b
    end
    local function selectBrush(shape)
        return function() tool.eraser, tool.shape = false, shape end
    end
    ui.penBtn = toolAt(0, 0, "da-i-pencil", "Pencil  ·  Shift-drag for a line", selectBrush())
    local line = toolAt(1, 0, nil, "Straight line", selectBrush("line"))
    local mark = line:CreateLine(nil, "ARTWORK")
    mark:SetThickness(2)
    mark:SetColorTexture(CREAM[1], CREAM[2], CREAM[3])
    mark:SetStartPoint("CENTER", line, -7, -6)
    mark:SetEndPoint("CENTER", line, 7, 6)
    local oval = toolAt(2, 0, "da-hoop", "Oval", selectBrush("oval"))
    oval.icon:SetSize(18, 15)
    local box = toolAt(3, 0, nil, "Rectangle", selectBrush("box"))
    for j = 1, 4 do
        local t = box:CreateTexture(nil, "ARTWORK")
        t:SetSize(j <= 2 and 15 or 2, j <= 2 and 2 or 11)
        t:SetPoint("CENTER", j == 3 and -7 or j == 4 and 7 or 0, j == 1 and -5 or j == 2 and 5 or 0)
        t:SetColorTexture(CREAM[1], CREAM[2], CREAM[3])
    end
    ui.brushes = { pen = ui.penBtn, line = line, oval = oval, box = box }
    ui.eraser = toolAt(0, 1, "da-i-eraser", "Eraser  ·  Right-drag", function() tool.eraser = true end)
    ui.fillBtn = toolAt(1, 1, "da-i-fill", "Fill", function()
        if canDraw() and hasInk() then pen:Fill(tool.colour) end
    end)
    ui.undo = toolAt(2, 1, "da-i-undo", "Undo", function()
        if canDraw() then pen:Undo() ui.full:Hide() end
    end)
    ui.clear = toolAt(3, 1, "da-i-clear", "Clear", function()
        if canDraw() then pen:Clear() ui.full:Hide() end
    end)

    local bar = CreateFrame("Frame", nil, dock)
    bar:SetAllPoints()
    ui.guessBar = bar
    -- the box never takes the keyboard by itself: only a click puts the cursor in it
    ui.input = Kit.Input(bar, 290, 36, "Type your guess", nil, function(self, text)
        local got = guess(text)
        if got == "wait" then
            ui.warnAt = GetTime()
            fit(ui.tally, "Steady on. Try again in a moment.", 204, 12)
            ui.tally:SetTextColor(Games.SoftRed[1], Games.SoftRed[2], Games.SoftRed[3])
            FX.Fade(ui.tally, 0.2)
        else
            self:SetText("")
        end
        if got ~= "right" and self:IsShown() then self:SetFocus() end
    end)
    ui.input:SetPoint("LEFT", 12, 0)
    ui.input:SetMaxLetters(32)
    Kit.SetFont(ui.input, 15)
    ui.gotIcon = bar:CreateTexture(nil, "ARTWORK")
    ui.gotIcon:SetTexture(MEDIA .. "da-i-tick", nil, nil, "TRILINEAR")
    ui.gotIcon:SetVertexColor(GOOD[1], GOOD[2], GOOD[3])
    ui.gotIcon:SetSize(22, 22)
    ui.gotIcon:SetPoint("LEFT", 16, 0)
    ui.gotText = Kit.Text(bar, 15, GOOD, "LEFT")
    ui.gotText:SetPoint("LEFT", 46, 0)
    fit(ui.gotText, "You got it! Watch the others squirm.", 290, 15, 11)
    ui.tally = Kit.Text(bar, 12, SOFT, "RIGHT")
    ui.tally:SetPoint("RIGHT", -14, 0)
    bar:Hide()
end

function make.setup(right)
    -- right, with no game on: setting one up
    local s = CreateFrame("Frame", nil, right)
    s:SetAllPoints()
    ui.setup = s
    local wide = RIGHT_W - 28
    local wash = Kit.Gradient(s, "VERTICAL", ACCENT, 0, .16)
    wash:SetPoint("TOPLEFT", 1, -1)
    wash:SetPoint("TOPRIGHT", -1, -1)
    wash:SetHeight(60)
    s.title = Kit.Text(s, 18, CREAM, "LEFT")
    s.title:SetPoint("TOPLEFT", 14, -15)
    s.title:SetText("Play together")
    s.record = Kit.Text(s, 12, GOLD, "LEFT")
    s.record:SetPoint("TOPLEFT", 14, -39)
    s.rule = s:CreateTexture(nil, "ARTWORK")
    s.rule:SetPoint("TOPLEFT", 14, -60)
    s.rule:SetSize(wide, 1)
    s.rule:SetColorTexture(1, 0.93, 0.85, 0.10)
    s.own = {}
    local function own(r)
        s.own[#s.own + 1] = r
        return r
    end
    local function label(text, y)
        local l = own(Kit.Text(s, 12, SOFT, "LEFT"))
        l:SetPoint("TOPLEFT", 14, y)
        fit(l, text, wide, 12)
        return l
    end
    label("Rounds, one drawing each", -72)
    local function bump(by)
        store().rounds = max(MIN_ROUNDS, min(MAX_ROUNDS, roundsSet() + by))
        s.rounds:SetText(tostring(roundsSet()))
        Games.Pop(s.rounds, 1.3, 0.18)
        play("pop")
    end
    s.less = own(make.pill(s, "", 44, 38, function() bump(-1) end))
    Kit.Glyph(s.less, "icon-minus", 16, CREAM):SetPoint("CENTER")
    s.less:SetPoint("TOPLEFT", 14, -92)
    local box = own(CreateFrame("Frame", nil, s))
    box:SetSize(wide - 100, 38)
    box:SetPoint("LEFT", s.less, "RIGHT", 6, 0)
    make.slab(box):Tint(0, 0, 0, 0.38)
    s.rounds = Kit.Text(box, 24, CREAM, "CENTER")
    s.rounds:SetPoint("CENTER", 0, 0)
    s.more = own(make.pill(s, "", 44, 38, function() bump(1) end))
    Kit.Glyph(s.more, "icon-plus", 16, CREAM):SetPoint("CENTER")
    s.more:SetPoint("LEFT", box, "RIGHT", 6, 0)
    label("Seconds to draw", -146)
    local times = {}
    for i, v in ipairs(TIMES) do times[i] = { v, tostring(v) } end
    s.timeSeg = own(make.chips(s, times, wide, function(v) store().time = v end))
    s.timeSeg:SetPoint("TOPLEFT", 14, -166)
    label("Words", -210)
    local sets = {}
    for i, d in ipairs(SKT.Sets) do sets[i] = { d.key, d.name } end
    s.setSeg = own(make.chips(s, sets, wide, function(v) store().set = v end))
    s.setSeg:SetPoint("TOPLEFT", 14, -230)
    -- for someone who joined: whose lobby it is
    local card = CreateFrame("Frame", nil, s)
    card:SetSize(wide, 100)
    card:SetPoint("TOPLEFT", 14, -74)
    make.slab(card):Tint(1, 0.93, 0.85, 0.07)
    s.guestCard = card
    s.guestFace = newFace(card, 40)
    s.guestFace:SetPoint("TOPLEFT", 10, -10)
    s.guestName = Kit.Text(card, 15, C.white, "LEFT")
    s.guestName:SetPoint("LEFT", s.guestFace, "RIGHT", 10, 0)
    s.guest = Kit.Text(card, 12, INK, "LEFT")
    s.guest:SetPoint("TOPLEFT", 10, -58)
    s.guest:SetWidth(wide - 20)
    s.guest:SetWordWrap(true)
    s.guest:SetSpacing(2)
    s.hostBtn = make.pill(s, "Open a lobby", wide, 48, function()
        if game then return end
        plobby:Host(true)
        play("turn")
        paintAll()
    end, true, 17)
    s.hostBtn:SetPoint("TOPLEFT", 14, -278)
    s.ask = make.pill(s, "Ask guild", wide, 34, function()
        if not game and plobby:AskGuild() then play("turn") end
    end, false, 15)
    s.ask:SetPoint("TOPLEFT", 14, -322)
    s.go = make.pill(s, "Start for everyone", wide, 48, function()
        if plobby:Active() and plobby:IsHost() and not plobby.started and #plobby:Players() >= 2 then plobby:Start() end
    end, true, 17)
    s.go:SetPoint("TOPLEFT", 14, -278)
    s.inviteRow = Games.InviteRow(s, plobby, wide)
    s.inviteRow:SetPoint("TOPLEFT", 14, -338)
    s.invite = make.pill(s, "Ask group", floor((RIGHT_W - 34) / 2), 32, function()
        -- for anyone who missed the first invitation; not more than once every ten seconds
        local L = plobby
        if not (L:Active() and L:IsHost() and not L.started) or GetTime() - (s.invitedAt or -20) < 10 then return end
        s.invitedAt = GetTime()
        L:Send("O")
        ui.msgText, ui.msgKeep = "Invitation sent.", true
        paintAll()
    end)
    s.leave = make.pill(s, "Leave", wide, 32, function()
        plobby:Leave()
        paintAll()
    end)
    s.msg = Kit.Text(s, 12, Games.SoftRed, "LEFT")
    s.msg:SetPoint("TOPLEFT", 14, -358)
    s.msg:SetWidth(wide)
    s.msg:SetWordWrap(true)
    s.word = make.pill(s, "Practice word", wide, 32, function()
        local tier = math.random(1, 3)
        local list = SKT.WordList(setSet(), tier)
        ui.practice = list[math.random(1, #list)]
        paintWord()
        FX.PopIn(ui.slotsHost, 0, 1.06)
        play("pick")
    end)
    s.word:SetPoint("BOTTOMLEFT", 14, 14)
    s.timed = make.pill(s, "Timed practice", wide, 32, pickPractice)
    s.timed:SetPoint("BOTTOMLEFT", 14, 54)

    local t = CreateFrame("Frame", nil, right)
    t:SetAllPoints()
    ui.trial = t
    local function line(y, size, colour, text)
        local l = Kit.Text(t, size, colour, "CENTER")
        l:SetPoint("TOP", 0, -y)
        l:SetWidth(wide)
        l:SetWordWrap(true)
        l:SetText(text or "")
        return l
    end
    local glow = Kit.Gradient(t, "VERTICAL", ACCENT, 0, .18)
    glow:SetPoint("TOPLEFT", 1, -1)
    glow:SetPoint("TOPRIGHT", -1, -1)
    glow:SetHeight(125)
    line(22, 17, CREAM, "Timed practice")
    t.duration = line(54, 16, SOFT)
    t.level = line(92, 18, INK)
    t.five = make.pill(t, "Five strokes", wide, 36, function()
        local d = ui.drill
        if d and d.phase == "pick" then d.five = not d.five paintRight() end
    end)
    t.five:SetPoint("TOP", 0, -157)
    t.check = t.five:CreateTexture(nil, "ARTWORK")
    t.check:SetPoint("RIGHT", -10, 0)
    t.check:SetTexture(MEDIA .. "sk-select")
    t.check:SetTexCoord(.5, 1, 0, 1)
    t.check:SetVertexColor(.49, 1, .71)
    t.check:SetSize(16, 16)
    t.rule = line(206, 13, SOFT, "Draw using five strokes or fewer. Undo gives one back.")
    t.ink = {}
    for i = 1, 5 do
        local pip = t:CreateTexture(nil, "ARTWORK")
        pip:SetTexture(MEDIA .. "da-pot")
        pip:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3])
        pip:SetSize(22, 22)
        pip:SetPoint("TOP", (i - 3) * 26, -126)
        t.ink[i] = pip
    end
    t.preview = line(166, 13, SOFT, "What guessers see")
    t.blanks = line(198, 16, GOLD)
    t.finish = make.pill(t, "Done", wide, 42, finishPractice, true, 16)
    t.finish:SetPoint("BOTTOM", 0, 115)
    t.retry = make.pill(t, "Try again", wide, 42, function()
        local d = ui.drill
        if d and d.phase == "finished" then d.phase = "pick" choose(d.tier) end
    end, true, 16)
    t.retry:SetPoint("BOTTOM", 0, 115)
    t.fresh = make.pill(t, "New round", wide, 36, pickPractice)
    t.fresh:SetPoint("BOTTOM", 0, 70)
    t.free = make.pill(t, "Free draw", wide, 36, function()
        if not ui.drill then return end
        pen:Up()
        ui.drill, ui.practice = nil, nil
        paintAll()
    end)
    t.free:SetPoint("BOTTOM", 0, 25)
    t:Hide()
end

function make.chat(right)
    -- right, in a game: what everyone has guessed
    local chat = CreateFrame("Frame", nil, right)
    chat:SetAllPoints()
    ui.chat = chat
    chat.title = Kit.Text(chat, 14, C.white, "LEFT")
    chat.title:SetPoint("TOPLEFT", 14, -11)
    chat.title:SetText("Guesses")
    chat.rule = chat:CreateTexture(nil, "ARTWORK")
    chat.rule:SetPoint("TOPLEFT", 12, -33)
    chat.rule:SetPoint("TOPRIGHT", -12, -33)
    Addon.UIKit.PixelLine(chat.rule)
    chat.rule:SetColorTexture(1, 1, 1, 0.10)
    local logf = CreateFrame("Frame", nil, chat)
    logf:SetPoint("TOPLEFT", 4, -36)
    logf:SetPoint("BOTTOMRIGHT", -4, 8)
    if logf.SetClipsChildren then logf:SetClipsChildren(true) end
    ui.logRows = {}
    for i = 1, LOG_ROWS do
        local row = Kit.Text(logf, 12, INK, "LEFT")
        row:SetWidth(RIGHT_W - 32)
        row:SetWordWrap(true)
        if row.SetMaxLines then row:SetMaxLines(4) end
        if row.SetJustifyV then row:SetJustifyV("BOTTOM") end
        if i == 1 then
            row:SetPoint("BOTTOMLEFT", 12, 5)
        else
            row:SetPoint("BOTTOMLEFT", ui.logRows[i - 1], "TOPLEFT", 0, 7)
        end
        row.band = logf:CreateTexture(nil, "BACKGROUND")
        row.band:SetPoint("TOPLEFT", row, "TOPLEFT", -6, 3)
        row.band:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 6, -3)
        row.band:Hide()
        row.edge = logf:CreateTexture(nil, "BORDER")
        row.edge:SetPoint("TOPLEFT", row.band, "TOPLEFT")
        row.edge:SetPoint("BOTTOMLEFT", row.band, "BOTTOMLEFT")
        row.edge:SetWidth(2)
        row.edge:Hide()
        ui.logRows[i] = row
    end
    logf:EnableMouseWheel(true)
    logf:SetScript("OnMouseWheel", function(_, delta) scrollLog(delta > 0 and 3 or -3) end)
    ui.log, ui.logRoom = logf, COL_H - 44 - 6
    ui.logMore = Kit.Text(chat, 11, SOFT, "RIGHT")
    ui.logMore:SetPoint("TOPRIGHT", -14, -13)
    ui.logMore:SetText("older lines")
    ui.logMore:Hide()
    paintLog()
    chat:Hide()
end

-- Leaving a group game: the others are told (and it ends for everyone if you are the host).
local function leaveParty()
    local g = game
    if not g and plobby:Active() then plobby:Leave() return end
    if not g then return end
    if not g.over and plobby:Active() then plobby:Leave() end
    g.over = true
    store().live = nil
    toIdle()
    Games.Notify("sketch")
end
SKT._leave = leaveParty

local function build()
    local f = Kit.Window("FojjiCoreSketch", "Draw Aggro", W, H)
    f:SetFrameStrata("DIALOG")
    win = f
    SKT.win = f
    ui = { slots = {}, rows = {}, swatches = {}, sizes = {}, free = {}, sx = 0, sy = 0 }
    local th = Games.Dress(f, "sketch") or Games.Themes.sketch
    snd = Games.Sound("sketch", f)
    -- the game's own mark in the title bar (the Classic look keeps the game client's title)
    if f.head and f.title and not f.nativeChrome then
        local mark = f.head:CreateTexture(nil, "ARTWORK", nil, 3)
        mark:SetTexture(MEDIA .. "icon-sketch", nil, nil, "TRILINEAR")
        mark:SetSize(26, 26)
        mark:SetPoint("LEFT", 10, 0)
        f.title:ClearAllPoints()
        f.title:SetPoint("LEFT", 44, 0)
        f.title:SetText("Draw " .. paint(ACCENT, "Aggro"))
    end
    make.top(f)
    make.side(f)
    local top = make.page(f)
    make.pick(th, top)
    make.reveal(th, top)
    make.final(th, top)
    make.dock(f)
    local right = CreateFrame("Frame", nil, f)
    right:SetSize(RIGHT_W, COL_H)
    right:SetPoint("TOPLEFT", CX + CW + EDGE + 10, COL_Y)
    make.board(right)
    make.setup(right)
    make.chat(right)
    loop = Games.Loop(f, tick)
    Games.HeaderTools(f, {
        help = { "One player draws a word. Everyone else guesses it.", "The quicker you guess, the more points.",
            "More correct guesses earn the artist more points.",
            "Shift-drag for a straight line. Right-drag to erase.", "Harder words are worth more." },
        sound = "sketch",
        endGame = {
            active = function() return game ~= nil and not game.over end,
            finish = leaveParty,
            ask = function() return game.host and "End this game for everyone?" or "Leave this game?" end,
            tip = function() return game and game.host and "End this game for everyone." or "Leave this game." end,
        },
    })
    -- a click anywhere else on the window gives the keyboard back to the game
    f:HookScript("OnMouseDown", function() ui.input:ClearFocus() end)
    f:HookScript("OnShow", function()
        local d = ui.drill
        if d and d.hidden then d.t0, d.hidden = d.t0 + (GetTime() - d.hidden), nil end
        paintAll()
        loop:Start()
    end)
    f:HookScript("OnHide", function()
        -- a group game can't wait for you: closing the window leaves it (and ends it, if you are the host)
        if ui.drill then ui.drill.hidden = GetTime() end
        pen:Up()
        ui.input:ClearFocus()
    end)
    Games.LeaveOnHide(f, leaveParty)
    Games.Window(f, "sketch")
    paintAll()
    return f
end

function SKT.Show()
    if not win then build() end
    win:Show()
end
function SKT.Toggle()
    if not win then
        build()
        win:Show()
        return
    end
    win:SetShown(not win:IsShown())
end

Games.Register({
    key = "sketch", name = "Draw Aggro", category = "party", order = 30, players = "2-10",
    desc = "One of you draws, the rest race to guess the word.",
    theme = "sketch",
    slash = { "draw", "sketch", "aggro", "doodle" },
    open = function() SKT.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        if not FojjiCoreDB then return nil end
        local s = store()
        local playing = game ~= nil and not game.over
        local live = playing or plobby:Active()
        return { stat = (s.games or 0) > 0 and ("Won " .. (s.wins or 0) .. " of " .. s.games) or nil, badge = live and "live" or nil,
            badgeText = live and (playing and "Playing" or "In a lobby") or nil }
    end,
})

-- test hooks
function SKT._state() return game end
function SKT._step(dt) if loop and loop:On() then loop:Tick(dt or 0.016) end end
function SKT._ui() return ui end
function SKT._loop() return loop end
function SKT._plobby() return plobby end
function SKT._store() return store() end
function SKT._parts() return canvas, pen, enc, reader, outbox, inbox end
function SKT._tool() return tool end
function SKT._log() return log end
function SKT._scroll(by) scrollLog(by) end
function SKT._bucket() return bucket end
function SKT._choose(i) return choose(i) end
function SKT._guess(text) return guess(text) end
function SKT._down(x, y) return penDown(x, y) end
function SKT._idle() toIdle() end
SKT._rules = { PICK_T = PICK_T, REVEAL_T = REVEAL_T, SKIP_T = SKIP_T, LEAD = LEAD, GRACE = GRACE, FLUSH = FLUSH, ROOM = ROOM, V = V,
    MAX_PLAYERS = MAX_PLAYERS }
