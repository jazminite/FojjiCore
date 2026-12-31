local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local FDJ = Addon.Games.Base
local Games = Addon.Games
local Kit, C = FDJ.Kit, FDJ.Colors

local Word = {}
Games.DailyWord = Word

local TILE, GAP = 56, 6
local ROWS, LEN = 6, 5
local GREEN = { 0.13, 0.51, 0.34 }
local YELLOW = { 0.66, 0.43, 0.075 }
local GREY = { 0.23, 0.25, 0.34 }
local EMPTY = { 0.075, 0.078, 0.132 }
local KEY = { 0.24, 0.27, 0.39 }
local KEY_USED = { 0.13, 0.135, 0.155 }
local SOFT = { 0.72, 0.74, 0.78 }
local MEDIA = Games.Media
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local FLIP, STAGGER = 0.13, 0.12
local CHEERS = { "Incredible!", "Brilliant!", "Great!", "Nice one!", "Good!", "Phew!" }

local win

local function data() return Games.WordData end
local function realmNow()
    local now = (GetServerTime and GetServerTime()) or time()
    if GetGameTime then
        local h, m = GetGameTime()
        if type(h) == "number" and type(m) == "number" then
            local off = (h * 3600 + m * 60) - (now % 86400)
            off = math.floor(off / 900 + 0.5) * 900
            if off > 50400 then off = off - 86400 elseif off < -50400 then off = off + 86400 end
            return now + off
        end
    end
    return now
end
local function today()
    local d = data()
    return math.max(0, math.floor((realmNow() - d.EPOCH) / 86400))
end
local function answerFor(day)
    local d = data()
    local i = day % d.COUNT
    return d.ANSWERS:sub(i * LEN + 1, i * LEN + LEN)
end
local function valid(w)
    return data().VALID:find("|" .. w .. "|", 1, true) ~= nil
end

local function score(guess, answer)
    local res, left = {}, {}
    for i = 1, LEN do
        local a, g = answer:sub(i, i), guess:sub(i, i)
        if a == g then res[i] = "g" else left[a] = (left[a] or 0) + 1 end
    end
    for i = 1, LEN do
        if not res[i] then
            local g = guess:sub(i, i)
            if (left[g] or 0) > 0 then res[i] = "y" left[g] = left[g] - 1 else res[i] = "x" end
        end
    end
    return res
end
Word.Score = score

local function store()
    FojjiCoreDB.dailyWord = FojjiCoreDB.dailyWord or {}
    local s = FojjiCoreDB.dailyWord
    s.stats = s.stats or { played = 0, won = 0, streak = 0, best = 0, dist = { 0, 0, 0, 0, 0, 0 } }
    local day = today()
    if not s.day or day > s.day then s.day, s.guesses, s.over, s.won = day, {}, nil, nil end
    if s.stats.lastWin and s.stats.lastWin < day - 1 then s.stats.streak = 0 end
    s.guild = s.guild or {}
    s.guildPts = s.guildPts or {}
    s.hist = s.hist or {}
    return s
end

-- Points: 1 guess 10, 2 guesses 8, then 6, 4, 2 and 1 for six; a miss scores 0.
-- All-time points come from the guess spread you already have, so nothing
-- starts from zero; the weekly total counts from now on.
local POINTS = { 10, 8, 6, 4, 2, 1 }
local function week(day) return math.floor(day / 7) end
local function myPoints(s)
    local all = 0
    for i = 1, 6 do all = all + (s.stats.dist[i] or 0) * POINTS[i] end
    local wk, now = 0, week(s.day)
    for day, n in pairs(s.hist) do
        if week(day) == now and n > 0 then wk = wk + POINTS[n] end
        if day < s.day - 60 then s.hist[day] = nil end
    end
    return all, wk
end

-- Guild leaderboard: when you finish, your result (guesses, or X) and streak go to
-- the guild; nothing about the word itself is sent.
local function me() return FDJ.PlayerName() end
local plain = Games.Key
local refreshBoard
local function share(force)
    if not (Games.CanShare and Games.CanShare()) then return end
    if not (IsInGuild and IsInGuild()) or not FDJ.Comm then return end
    local s = store()
    if (s.stats.played or 0) == 0 then return end
    if not force and time() - (s.sent or 0) < 3600 then return end
    s.sent = time()
    if s.over then
        FDJ.Comm.Send("WD", ("B~%d~%d~%d"):format(s.day, s.won and #s.guesses or 0, s.stats.streak or 0), "GUILD")
    end
    local all, wk = myPoints(s)
    FDJ.Comm.Send("WD", ("P~%d~%d~%d~%d"):format(all, wk, week(s.day), s.stats.played or 0), "GUILD")
end
C_Timer.After(50, function() if FojjiCoreDB then share() end end)
FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if kind ~= "WD" or channel ~= "GUILD" or type(payload) ~= "string" then return end
    if plain(who) == plain(me()) then return end
    local all, wk, wkId, played = payload:match("^P~(%d+)~(%d+)~(%d+)~(%d+)$")
    if all then
        all, wk, wkId, played = tonumber(all), tonumber(wk), tonumber(wkId), tonumber(played)
        if all > 10 * 100000 or wk > 70 or played > 100000 then return end
        local pts = store().guildPts
        local k = Games.Slot(pts, who)
        if not k then return end
        local was = pts[k]
        pts[k] = { all = all, wk = wk, wkId = wkId, played = played, at = today(), full = Games.Fuller(was and was.full, who) }
        if refreshBoard then refreshBoard() end
        return
    end
    local day, n, streak = payload:match("^B~(%d+)~(%d)~(%d+)$")
    day, n, streak = tonumber(day), tonumber(n), tonumber(streak)
    if not day or day ~= today() or n > ROWS or streak > 100000 then return end
    local board = store().guild
    local k = Games.Slot(board, who)
    if not k then return end
    local was = board[k]
    board[k] = { day = day, n = n, st = streak, full = Games.Fuller(was and was.full, who) }
    if refreshBoard then refreshBoard() end
end)

local function finish(won)
    local s = store()
    s.over, s.won = true, won
    s.hist[s.day] = won and #s.guesses or 0
    local st = s.stats
    st.played = st.played + 1
    if won then
        st.won = st.won + 1
        st.streak = (st.lastWin == s.day - 1 and st.streak or 0) + 1
        st.best = math.max(st.best, st.streak)
        st.lastWin = s.day
        st.dist[#s.guesses] = (st.dist[#s.guesses] or 0) + 1
    else
        st.streak = 0
    end
    share(true)
    Games.Notify("word")
end

local sound = Games.Sound("word")

-- A tile is a soft-bevelled plate (tinted) with an outline while it is still empty.
local function paintTile(t, letter, state)
    letter = letter or ""
    if t.shownLetter ~= letter then
        t.shownLetter = letter
        t.letter:SetText(letter)
    end
    local look = state or (letter ~= "" and "typed" or "empty")
    if t.look == look then return end
    t.look, t.emphasis = look, 0
    -- Position, misplaced and absent also have distinct silhouettes.
    local c = state == "g" and GREEN or state == "y" and YELLOW or state == "x" and GREY
    t.mark:SetShown(state == "g" or state == "y")
    if state == "g" then
        t.mark:SetSize(15,3)
        t.mark:SetColorTexture(.86,1,.89,.92)
    elseif state == "y" then
        t.mark:SetSize(5,5)
        t.mark:SetColorTexture(1,.94,.68,.95)
    end
    if c then
        t.fill:SetVertexColor(c[1], c[2], c[3], 1)
        t.ring:Hide()
    else
        t.fill:SetVertexColor(EMPTY[1], EMPTY[2], EMPTY[3], 0.96)
        if look == "typed" then t.ring:SetVertexColor(.63, .69, .92, 1) else t.ring:SetVertexColor(.29, .32, .48, .77) end
        t.ring:Show()
    end
end

-- Reuse letters the player has already placed correctly. They are only
-- guides, never entered on the player's behalf or used to test a guess.
local function conflict(typed, i)
    local ch = typed:sub(i, i)
    if win.known[i] then return win.known[i] ~= ch end
    local k = win.keys[ch]
    if not k or not k.state then return false end
    if k.state == "x" then return true end
    local used = 1
    for j = 1, LEN do
        if win.known[j] == ch or (j < i and not win.known[j] and typed:sub(j, j) == ch) then used = used + 1 end
    end
    for _, past in ipairs(win.rows) do
        local count, limited = 0, false
        for j, t in ipairs(past.tiles) do
            if t.shownLetter == ch then
                if t.look == "g" or t.look == "y" then
                    if j == i and t.look == "y" then return true end
                    count = count + 1
                elseif t.look == "x" then
                    if j == i then return true end
                    limited = true
                end
            end
        end
        if limited and used > count then return true end
    end
    return false
end

local function guide(row, typed, active)
    if not row then return end
    row.active:SetShown(active)
    if active then win.enterKey.ready:SetShown(#typed == LEN) end
    for i,t in ipairs(row.tiles) do
        local letter = active and i > #typed and win.known[i]
        if letter then t.ghost:SetText(letter) end
        t.ghost:SetShown(not not letter)
        local current = active and i == (win.editing or #typed + 1)
        t.cursor:SetShown(current)
        if t.look == "typed" or t.look == "empty" then
            local emphasis = current and 3 or active and (i <= #typed and 2 or 1) or 0
            if t.emphasis ~= emphasis then
                t.emphasis = emphasis
                if current then
                    t.fill:SetVertexColor(.19, .29, .45, 1)
                    t.ring:SetVertexColor(.58, .87, 1, 1)
                elseif active then
                    t.fill:SetVertexColor(.14, .16, .28, 1)
                    t.ring:SetVertexColor(.57, .62, .88, emphasis == 2 and 1 or .68)
                elseif t.look == "empty" then
                    t.fill:SetVertexColor(EMPTY[1], EMPTY[2], EMPTY[3], .96)
                    t.ring:SetVertexColor(.29, .32, .48, .77)
                end
            end
        end
        local clash = active and i <= #typed and conflict(typed, i) or false
        if clash ~= t.clash then
            t.clash = clash
            t.caution:SetShown(clash)
            if clash then Games.Pop(t.caution, 1.28, .18) end
        end
        t:EnableMouse((active and (i <= #typed or (letter and i == #typed + 1))) or t.look == "g" or t.look == "y" or t.look == "x")
    end
end

local RANK = { x = 1, y = 2, g = 3 }
local function traceLetter(letter)
    if win.traced == letter then return end
    win.traced = letter
    for _, row in ipairs(win.rows) do
        for _, t in ipairs(row.tiles) do
            if RANK[t.look] then
                if letter and t.shownLetter == letter then
                    t.ring:SetVertexColor(1, 1, 1, 1)
                    t.ring:Show()
                else
                    t.ring:Hide()
                end
            end
        end
    end
end
local function paintKey(k)
    local c = k.state == "g" and GREEN or k.state == "y" and YELLOW or k.state == "x" and KEY_USED or KEY
    local m = k.down and 0.70 or (k.hot and 1.20 or 1)
    k.fill:SetVertexColor(math.min(1, c[1] * m), math.min(1, c[2] * m), math.min(1, c[3] * m), 1)
    if k.state == "x" then k.label:SetTextColor(SOFT[1], SOFT[2], SOFT[3]) else k.label:SetTextColor(1, 1, 1) end
    if k.icon then k.icon:SetVertexColor(1, 1, 1) end
    if k.mark then
        k.mark:SetShown(k.state == "g" or k.state == "y")
        if k.state == "g" then k.mark:SetSize(13, 3)
        elseif k.state == "y" then k.mark:SetSize(4, 4) end
    end
end
local function keyState(k, state)
    if not k then return end
    if state and k.state and RANK[k.state] >= RANK[state] then return end
    k.state = state
    paintKey(k)
end
-- a quick glint on the on-screen key when the same letter is typed on the real keyboard
local function glint(k)
    if not (k and k.glintFx and Games.Motion()) then return end
    if k.glintFx:IsPlaying() then k.glintFx:Stop() end
    k.glintFx:Play()
end

-- The plate under the grid: a hint while you play, short messages, and the result.
local TONES = { bad = Games.SoftRed, good = { 0.45, 0.85, 0.48 }, gold = Games.Gold }
local function idleText(s)
    if s.over then
        if s.won then return Addon.Tr(CHEERS[#s.guesses]) .. "  " .. Addon.Tr(#s.guesses == 1 and "Solved in %d guess." or "Solved in %d guesses."):format(#s.guesses), "good" end
        return Addon.Tr("The word was") .. " |cffffffff" .. answerFor(s.day) .. "|r", "bad"
    end
    if #s.guesses == 0 then return "Type a five-letter word, then press Enter" end
    return Addon.Tr("Guess %d of %d"):format(#s.guesses + 1, ROWS)
end
local function plateShow(text, tone)
    local p = win.plate
    if p.shown ~= text then
        p.shown = text
        p.text:SetText(text)
    end
    local c = TONES[tone or ""]
    if p.tone ~= (tone or "") then
        p.tone = tone or ""
        if c then
            p:SetFill(c[1] * .17, c[2] * .17, c[3] * .17, .97)
            p:SetEdge(c[1], c[2], c[3], 1)
            p.text:SetTextColor(c[1], c[2], c[3])
        else
            p:SetFill(Games.Plate[1], Games.Plate[2], Games.Plate[3], .92)
            p:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
            p.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
        end
    end
end
local msgStamp = 0
-- say("Not in the word list", "bad") shows for two seconds; say() goes back to the standing hint
local function say(text, tone)
    msgStamp = msgStamp + 1
    if not text then
        plateShow(idleText(store()))
        return
    end
    plateShow(text, tone)
    if tone == "bad" then win.enterKey.ready:Hide() end
    Games.Pop(win.plate, 1.05, 0.16)
    local at = msgStamp
    C_Timer.After(2, function()
        if win and msgStamp == at then plateShow(idleText(store())) end
    end)
end

local function shake(row)
    if Games.Motion() and row and row.shake then row.shake:Stop() row.shake:Play() end
    sound.Play("jewel-bad")
end

local refresh, showStats

-- Turning a row over: each tile squashes flat, takes its colour while it is edge-on, and opens
-- again, one after the other. The colours are also set when the whole row is done, so the board
-- is right even if the window was closed half way through.
local function settle(r, guess, res)
    local row = win.rows[r]
    for i = 1, LEN do
        local t = row.tiles[i]
        t.pending = nil
        paintTile(t, guess:sub(i, i), res[i])
        t:EnableMouse(true)
    end
end
local function reveal(r, guess, res, done)
    local row = win.rows[r]
    local visible = win:IsVisible() and not win.lb:IsShown() and Games.Motion()
    for i = 1, LEN do
        local t = row.tiles[i]
        t.pending = res[i]
        if visible and t.flip then
            if t.flip:IsPlaying() then t.flip:Stop() end
            t.flip:Play()
        end
    end
    local function finish()
        if win.pending ~= finish then return end
        win.pending = nil
        settle(r, guess, res)
        done()
    end
    win.pending = finish
    if visible then
        sound.Play("arc-deal")
        C_Timer.After((LEN - 1) * STAGGER + FLIP * 2 + 0.06, finish)
    else
        finish()
    end
end

-- a little wave along the winning row
local function wave(r)
    local row = win.rows[r]
    if not (row and win:IsVisible() and Games.Motion()) then return end
    Games.Glint(row.tiles[math.ceil(LEN / 2)], "mint", 55, true)
    for i = 1, LEN do
        local hop = row.tiles[i].hop
        if hop then
            if hop:IsPlaying() then hop:Stop() end
            hop:Play()
        end
    end
end

local function submit()
    local s = store()
    if s.over or win.busy or win.lb:IsShown() then return end
    local guess = win.typed
    local row = win.rows[#s.guesses + 1]
    if #guess < LEN then say("Not enough letters", "bad") shake(row) return end
    for _, prior in ipairs(s.guesses) do
        if prior == guess then say(Addon.Tr("Already tried %s"):format(guess), "bad") shake(row) return end
    end
    if not valid(guess) then say("Not in the word list", "bad") shake(row) return end
    local answer = answerFor(s.day)
    local res = score(guess, answer)
    s.guesses[#s.guesses + 1] = guess
    win.editing = nil
    win.enterKey.ready:Hide()
    traceLetter(nil)
    guide(row, "", false)
    win.typed = ""
    win.box:SetText("")
    win.busy = true
    local won = guess == answer
    local r = #s.guesses
    if won or r >= ROWS then finish(won) win.box:ClearFocus() end
    reveal(r, guess, res, function()
        win.busy = nil
        if s.day ~= win.day then return end
        for i = 1, LEN do
            local ch = guess:sub(i, i)
            keyState(win.keys[ch], res[i])
            if res[i] == "g" then win.known[i] = ch end
        end
        guide(win.rows[r + 1], "", not s.over)
        say()
        if s.over then
            if s.won then
                wave(r)
                sound.Play("arc-victory")
                Games.Pop(win.plate, 1.08, 0.22)
            else
                sound.Play("arc-rest")
            end
            C_Timer.After(1.2, function() if win and win:IsShown() and not win.lb:IsShown() and store().over and not win.swap:IsShown() then showStats() end end)
        end
    end)
end

local function typeLetter(ch)
    local s = store()
    if win.day ~= s.day then win.typed = "" win.box:SetText("") refresh() return end
    if s.over or win.busy or win.lb:IsShown() then return end
    if ch == "ENTER" then submit() return end
    local grew
    local i = win.editing
    if i then
        win.typed = win.typed:sub(1, i - 1) .. (ch == "BACK" and "" or ch) .. win.typed:sub(i + 1)
        win.editing = nil
    elseif ch == "BACK" then win.typed = win.typed:sub(1, -2)
    elseif #win.typed < LEN then win.typed = win.typed .. ch grew = true end
    win.box:SetText(win.typed)
    if i then win.box:SetCursorPosition(#win.typed) end
    refresh(true)
    if grew then
        local row = win.rows[#s.guesses + 1]
        if row then Games.Pop(row.tiles[#win.typed], 1.08, 0.12) end
    end
end

local function nextIn()
    local d = data()
    local left = math.max(0, d.EPOCH + (today() + 1) * 86400 - realmNow())
    return ("%d:%02d:%02d"):format(math.floor(left / 3600), math.floor(left / 60) % 60, left % 60)
end

local function shareText()
    local s = store()
    local st = s.stats
    return ("Daily Word #%d: %s/6  -  streak %d  -  %d played, %d solved"):format(Games.Number(s.day, data().EPOCH),
        s.won and tostring(#s.guesses) or "X", st.streak, st.played, st.won)
end

local function canPost()
    if not (win and win.stats and win.stats:IsVisible() and IsInGuild and IsInGuild()) then return false end
    local s = store()
    return s.over and s.day == win.day and s.day == today() and s.postedDay ~= s.day
end
local function post()
    if not canPost() then return end
    if not FDJ.Say(shareText(), "GUILD") then FDJ.Print("Guild chat unavailable.") return end
    store().postedDay = win.day
    win.stats.share:SetLabel("Shared")
    win.stats.share:SetEnabled(false)
    Games.RefreshHeader(win)
end

local function setNext(p)
    local text = nextIn()
    if p.nextShown ~= text then
        p.nextShown = text
        p.next:SetText(text)
    end
end

-- The finished panel: the wait for the next word and your streak up top, your record underneath.
function showStats()
    local s = store()
    local p = win.stats
    local st = s.stats
    p.vals[1]:SetText(tostring(st.played))
    p.vals[2]:SetText((st.played > 0 and tostring(math.floor(st.won / st.played * 100 + 0.5)) or "0") .. "%")
    p.vals[3]:SetText(tostring(st.best))
    local lit = (st.streak or 0) > 0
    p.streak:SetText(tostring(st.streak or 0))
    p.streak:SetTextColor(lit and Games.Gold[1] or SOFT[1], lit and Games.Gold[2] or SOFT[2], lit and Games.Gold[3] or SOFT[3])
    p.streakSub:SetShown((st.streak or 0) < 100)
    p.streakSub:SetText(lit and (st.streak == 1 and "day in a row" or "days in a row") or "no streak yet")
    if lit then
        p.streakPlate:SetEdge(Games.Gold[1], Games.Gold[2], Games.Gold[3], 0.9)
        p.flame:SetVertexColor(1, 0.55, 0.15, 1)
        p.flameCore:SetVertexColor(1, 0.90, 0.45, 1)
        if Games.Motion() and not p.flicker:IsPlaying() then p.flicker:Play() end
    else
        p.streakPlate:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
        p.flame:SetVertexColor(0.36, 0.37, 0.42, 1)
        p.flameCore:SetVertexColor(0.50, 0.51, 0.56, 1)
        if p.flicker:IsPlaying() then p.flicker:Stop() end
    end
    local most = 1
    for i = 1, ROWS do most = math.max(most, st.dist[i] or 0) end
    for i = 1, ROWS do
        local b = p.bars[i]
        local n = st.dist[i] or 0
        b.fill:SetWidth(math.max(20, 170 * n / most))
        b.count:SetText(tostring(n))
        local mine = s.won and #s.guesses == i
        local c = mine and GREEN or GREY
        b.fill:SetColorTexture(c[1], c[2], c[3], 1)
    end
    win.swap:Hide()
    p.swap:SetShown(s.day>=12)
    p.share:SetShown((s.over and IsInGuild and IsInGuild()) and true or false)
    p.share:SetLabel(s.postedDay == s.day and "Shared" or "Share to guild")
    p.share:SetEnabled(s.postedDay ~= s.day)
    p:Show()
    Games.RefreshHeader(win)
    win.keyboard:Hide()
    setNext(p)
end

function refresh(typingOnly)
    local s = store()
    local r = #s.guesses + 1
    if not typingOnly then win.swap:Hide() end
    if typingOnly then
        if win.plate.tone == "bad" then say() end
        local row = win.rows[r]
        if row then
            for i = 1, LEN do paintTile(row.tiles[i], win.typed:sub(i, i)) end
            guide(row, win.typed, not s.over)
        end
        return
    end
    if win.day ~= s.day then win.typed = "" win.box:SetText("") end
    if win.editing then
        win.editing = nil
        win.box:HighlightText(0, 0)
        win.box:SetCursorPosition(#win.typed)
    end
    win.day = s.day
    win.enterKey.ready:Hide()
    traceLetter(nil)
    wipe(win.known)
    win.pending, win.busy = nil, nil
    win.sub:SetText(("#%d"):format(Games.Number(s.day, data().EPOCH)))
    for _, k in pairs(win.keys) do
        k.state = nil
        paintKey(k)
    end
    local answer = answerFor(s.day)
    for i = 1, ROWS do
        local g = s.guesses[i]
        local res = g and score(g, answer)
        for j = 1, LEN do
            local t = win.rows[i].tiles[j]
            t.pending = nil
            if t.flip and t.flip:IsPlaying() then t.flip:Stop() end
            if g then
                if res[j] == "g" then win.known[j] = g:sub(j,j) end
                paintTile(t, g:sub(j, j), res[j])
                keyState(win.keys[g:sub(j, j)], res[j])
            else
                paintTile(t, i == r and win.typed:sub(j, j) or "")
            end
        end
        guide(win.rows[i], win.typed, i == r and not s.over)
    end
    say()
    if s.over then
        showStats()
    else
        win.stats:Hide()
        win.keyboard:Show()
    end
    if win.lb:IsShown() then
        win.stats:Hide()
        win.keyboard:Hide()
        refreshBoard()
    end
end

local LB_ROW = 20
local function boardRow(lb, i)
    local r = lb.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, lb.list.content)
    r:SetHeight(LB_ROW)
    r:SetPoint("LEFT")
    r:SetPoint("RIGHT", lb.list, "RIGHT", -6, 0)
    r:SetPoint("TOP", 0, -(i - 1) * LB_ROW)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.rank = Kit.Text(r, "small", SOFT, "RIGHT")
    r.rank:SetPoint("LEFT", 4, 0)
    r.rank:SetWidth(22)
    r.name = Kit.Text(r, "small", C.white, "LEFT")
    r.name:SetPoint("LEFT", 34, 0)
    r.name:SetWidth(170)
    r.name:SetWordWrap(false)
    r.result = Kit.Text(r, "small", C.white, "CENTER")
    r.result:SetPoint("LEFT", 208, 0)
    r.result:SetWidth(40)
    r.streak = Kit.Text(r, 11, SOFT, "RIGHT")
    r.streak:SetPoint("RIGHT", -6, 0)
    lb.rows[i] = r
    return r
end

local function pointsBoard(lb, s, guildName, roster, myKey)
    local weekly = lb.mode == "week"
    local all, wk = myPoints(s)
    local list = {}
    if (s.stats.played or 0) > 0 then list[1] = { name = Games.Name(me()) or "?", pts = weekly and wk or all, played = s.stats.played, me = true } end
    local nowWeek = week(s.day)
    for k, e in pairs(s.guildPts) do
        if k ~= myKey and Games.InRoster(roster, k) then
            local pts = weekly and (e.wkId == nowWeek and e.wk or 0) or e.all
            if not weekly or pts > 0 then list[#list + 1] = { name = e.full or k, pts = pts, played = e.played or 0 } end
        end
    end
    table.sort(list, function(a, b)
        if a.pts ~= b.pts then return a.pts > b.pts end
        return a.name < b.name
    end)
    for i, e in ipairs(list) do
        local r = boardRow(lb, i)
        r.bg:SetColorTexture(1, 1, 1, e.me and 0.07 or (i % 2 == 0 and 0.025 or 0))
        r.rank:SetText(tostring(i))
        r.name:SetText("|cff" .. Games.ClassHex(e.name, true) .. Games.Name(e.name) .. "|r")
        r.result:SetText(e.pts .. " pts")
        r.result:SetTextColor(C.warn[1], C.warn[2], C.warn[3])
        r.streak:SetText(weekly and "" or (e.played .. " played"))
        r:Show()
    end
    for i = #list + 1, #lb.rows do lb.rows[i]:Hide() end
    lb.list:SetContentHeight(#list * LB_ROW + 2)
    lb.head:SetText(weekly and "GUILD  ·  POINTS THIS WEEK" or "GUILD  ·  ALL-TIME POINTS")
    lb.empty:SetText(not guildName and "Join a guild to see its leaderboard."
        or (#list == 0 and "No points yet. Fewer guesses score more.")
        or (#list == 1 and list[1].me and "No one else in your guild has points yet.") or "")
end

function refreshBoard()
    local lb = win and win.lb
    if not (lb and lb:IsVisible()) then return end
    local s = store()
    local guildName = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    local roster = guildName and Games.Roster() or { full = {}, firsts = {} }
    local myKey = plain(me()) or "?"
    if lb.mode and lb.mode ~= "today" then pointsBoard(lb, s, guildName, roster, myKey) return end
    local list = {}
    if s.over then list[1] = { name = Games.Name(me()) or "?", n = s.won and #s.guesses or 0, st = s.stats.streak or 0, me = true } end
    for k, e in pairs(s.guild) do
        if e.day == s.day and k ~= myKey and Games.InRoster(roster, k) then list[#list + 1] = { name = e.full or k, n = e.n, st = e.st or 0 } end
    end
    table.sort(list, function(a, b)
        local na, nb = a.n == 0 and 99 or a.n, b.n == 0 and 99 or b.n
        if na ~= nb then return na < nb end
        if a.st ~= b.st then return a.st > b.st end
        return a.name < b.name
    end)
    for i, e in ipairs(list) do
        local r = boardRow(lb, i)
        r.bg:SetColorTexture(1, 1, 1, e.me and 0.07 or (i % 2 == 0 and 0.025 or 0))
        r.rank:SetText(tostring(i))
        r.name:SetText("|cff" .. Games.ClassHex(e.name, true) .. Games.Name(e.name) .. "|r")
        if e.n > 0 then
            r.result:SetText(e.n .. "/6")
            r.result:SetTextColor(GREEN[1] + 0.2, GREEN[2] + 0.2, GREEN[3] + 0.2)
        else
            r.result:SetText("X")
            r.result:SetTextColor(C.bad[1], C.bad[2], C.bad[3])
        end
        r.streak:SetText(e.st > 0 and ("streak " .. e.st) or "")
        r:Show()
    end
    for i = #list + 1, #lb.rows do lb.rows[i]:Hide() end
    lb.list:SetContentHeight(#list * LB_ROW + 2)
    lb.head:SetText(("GUILD  ·  DAILY WORD #%d"):format(Games.Number(s.day, data().EPOCH)))
    lb.empty:SetText(not guildName and "Join a guild to see its leaderboard."
        or (#list == 0 and "No one in your guild has finished today's word yet.")
        or (#list == 1 and list[1].me and "No one else in your guild has finished today's word yet.") or "")
end

function Word.ShowBoard(on)
    if not win then return end
    if win.pending then win.pending() end
    win.lb:SetShown(on and true or false)
    if on or store().over then win.box:ClearFocus() else win.box:SetFocus() end
    win.lbBtn:SetKind(on and "primary" or nil)
    refresh()
    if on then share() refreshBoard() end
end


local function frameOf(t)
    local o, sides = {}, Kit.Edge(t, C.white, 1)
    function o:SetVertexColor(...) for i = 1, 4 do sides[i]:SetVertexColor(...) end end
    function o:SetShown(on) for i = 1, 4 do sides[i]:SetShown(on) end end
    function o:Show() self:SetShown(true) end
    function o:Hide() self:SetShown(false) end
    return o
end

local function makeKey(parent, label, w, value)
    local k = CreateFrame("Button", nil, parent)
    k:SetSize(w, 42)
    k.fill = k:CreateTexture(nil, "BACKGROUND")
    k.fill:SetAllPoints()
    k.fill:SetColorTexture(1, 1, 1, 1)
    local lip = k:CreateTexture(nil, "BORDER")
    lip:SetPoint("TOPLEFT")
    lip:SetPoint("TOPRIGHT")
    lip:SetHeight(1)
    lip:SetColorTexture(.8, .87, 1, .29)
    if value == "ENTER" then
        k.ready = frameOf(k)
        k.ready:SetVertexColor(.58, .87, 1, 1)
        k.ready:Hide()
    end
    if #value == 1 then
        k.mark = k:CreateTexture(nil, "ARTWORK")
        k.mark:SetPoint("BOTTOM", 0, 5)
        k.mark:SetColorTexture(1, 1, 1, .95)
        k.mark:Hide()
    end
    k.glint = k:CreateTexture(nil, "ARTWORK")
    k.glint:SetAllPoints()
    k.glint:SetColorTexture(1, 1, 1, 1)
    k.glint:SetBlendMode("ADD")
    k.glint:SetAlpha(0)
    k.glintFx = k.glint:CreateAnimationGroup()
    local a = k.glintFx:CreateAnimation("Alpha")
    a:SetFromAlpha(0.45)
    a:SetToAlpha(0)
    a:SetDuration(0.2)
    k.label = Kit.Text(k, #label > 1 and "small" or "large", C.white, "CENTER")
    k.label:SetPoint("CENTER", 0, 1)
    k.label:SetText(label)
    local function seat() k.label:SetPoint("CENTER", k.labelX or 0, k.down and -1 or 1) end
    k:SetScript("OnEnter", function(self)
        self.hot = true
        paintKey(self)
        if self.state and not win.busy then traceLetter(value) end
    end)
    k:SetScript("OnLeave", function(self)
        self.hot = false
        paintKey(self)
        if win.traced == value then traceLetter(nil) end
    end)
    k:SetScript("OnMouseDown", function(self) self.down = true paintKey(self) seat() end)
    k:SetScript("OnMouseUp", function(self) self.down = false paintKey(self) seat() end)
    k:SetScript("OnHide", function(self) self.down, self.hot = false, false seat() end)
    k:SetScript("OnClick", function()
        typeLetter(value)
        if not store().over then win.box:SetFocus() end
    end)
    return k
end

-- Optional local round after the daily. Only use past answers. A cycle of
-- three, four or five distinct letters can be undone in two, three or four swaps.
local function wordSwap(f, stats)
    local p=CreateFrame("Frame",nil,f)
    p:SetAllPoints(stats)
    Games.Panel(p)
    p:Hide()
    f.swap=p
    local tiles, bag, letters, used, previous = {}, {}, {}, {}, {}
    p.tiles=tiles
    local function mix(a)
        for i=#a,2,-1 do
            local j=math.random(i)
            a[i],a[j]=a[j],a[i]
        end
    end
    local function deal()
        local limit=math.min(f.day,data().COUNT-1)
        for tries=1,limit*2 do
            if #bag==0 then
                for i=1,limit do bag[i]=answerFor(f.day-i) end
                mix(bag)
            end
            local word=table.remove(bag)
            if not used[word] and (not previous[word] or tries>limit) and word~=answerFor(f.day) and valid(word) then
                local order,seen={},{}
                for i=1,LEN do
                    local ch=word:sub(i,i)
                    if not seen[ch] then order[#order+1]=i seen[ch]=true end
                    letters[i]=ch
                end
                local count=p.level+2
                if #order>=count then
                    mix(order)
                    local last=letters[order[count]]
                    for i=count,2,-1 do letters[order[i]]=letters[order[i-1]] end
                    letters[order[1]]=last
                    if not valid(table.concat(letters)) then
                        used[word],p.target=true,word
                        return true
                    end
                end
            end
        end
    end
    local function back()
        p:Hide()
        if f:IsShown() then refresh() end
    end
    local title=Kit.Text(p,"normal",C.white,"CENTER")
    p.title=title
    title:SetPoint("TOP",0,-9)
    title:SetWidth(352)
    local info=Kit.Text(p,"small",SOFT,"CENTER")
    info:SetPoint("TOP",0,-98)
    info:SetWidth(354)
    local function paint()
        if p.done then
            plateShow(Addon.Tr(p.level==3 and "Brilliant!" or "Nice one!"),"good")
            -- Puzzle words like POWER are letter sequences, even in translated clients.
            local set=title.trSetText or title.SetText
            set(title,table.concat(p.words,"    "))
        else
            if p.to then plateShow(Addon.Tr("Hint"))
            elseif p.swaps-p.startSwaps>=p.level+1 then plateShow(Addon.Tr("Word swap"))
            else plateShow(Addon.Tr("Try to solve it in %d swaps."):format(p.level+1)) end
            title:SetText("Swap two letters to make a word.")
        end
        if p.done and p.level==3 then
            info:SetText(Addon.Tr("Total swaps %d    Hints %d"):format(p.swaps,p.hints))
        else
            info:SetText(Addon.Tr("Word %d/3    Swaps %d    Hints %d"):format(p.level,p.swaps-p.startSwaps,p.hints-p.startHints))
        end
        for i,b in ipairs(tiles) do
            b.letter:SetText(letters[i])
            local c=p.done and GREEN or (p.from==i or p.to==i) and YELLOW or KEY
            b.fill:SetColorTexture(c[1],c[2],c[3],1)
            b.ring:SetShown(i==p.from or i==p.to)
        end
        p.hint:SetEnabled(not p.done and not p.to)
        p.next:SetEnabled(p.done)
        p.next:SetLabel(p.level==3 and "Play again" or "Next")
    end
    local function advance()
        if f.day~=today() then back() return end
        if not p.level or p.level==3 then
            previous,used=used,previous
            wipe(used)
            p.level,p.hints,p.swaps,p.words=0,0,0,{}
        end
        p.level=p.level+1
        p.startSwaps,p.startHints=p.swaps,p.hints
        p.done,p.from,p.to=false,nil,nil
        if not deal() then p.level=nil back() return end
        paint()
        Games.Pop(tiles[3],1.08,.16)
    end
    local function choose(i)
        if p.done then return end
        local j=p.from
        if p.to and i~=j and i~=p.to then j=nil end
        if p.to and i==j then i=p.to end
        p.to=nil
        if j==i then p.from=nil
        elseif not j then p.from=i
        else
            p.from=nil
            if letters[i]~=letters[j] then
                letters[i],letters[j]=letters[j],letters[i]
                p.swaps=p.swaps+1
                Games.Pop(tiles[i],1.12,.17)
                Games.Pop(tiles[j],1.12,.17)
                local word=table.concat(letters)
                if valid(word) then
                    p.done,p.words[p.level]=true,word
                    sound.Play(p.level==3 and "arc-victory" or "sf-note9")
                    Games.Glint(tiles[i],"mint",48,true)
                else sound.Play("sf-note4") end
            end
        end
        paint()
    end
    for i=1,LEN do
        local b=CreateFrame("Button",nil,p)
        b:SetSize(TILE,TILE)
        b:SetPoint("TOP",(i-3)*(TILE+GAP),-34)
        b.fill=b:CreateTexture(nil,"BACKGROUND")
        b.fill:SetAllPoints()
        b.ring=frameOf(b)
        b.ring:SetVertexColor(1,.9,.45,1)
        b.letter=Kit.Text(b,28,C.white,"CENTER")
        b.letter:SetPoint("CENTER")
        b:SetScript("OnClick",function() choose(i) end)
        b:SetScript("OnEnter",function() if not p.done then b.ring:Show() end end)
        b:SetScript("OnLeave",function() b.ring:SetShown(p.from==i or p.to==i) end)
        tiles[i]=b
    end
    local function hint()
        if p.done or p.to then return end
        for i=1,LEN do
            local want=p.target:sub(i,i)
            if letters[i]~=want then
                for j=i+1,LEN do
                    if letters[j]==want and p.target:sub(j,j)~=want then
                        p.from,p.to,p.hints=i,j,p.hints+1
                        paint()
                        Games.Pop(tiles[j],1.12,.2)
                        return
                    end
                end
            end
        end
    end
    p.back=Kit.Button(p,"Results",112,26,back)
    p.hint=Kit.Button(p,"Hint",112,26,hint)
    p.next=Kit.Button(p,"Next",112,26,advance,"primary")
    p.back:SetPoint("BOTTOM",-120,10)
    p.hint:SetPoint("BOTTOM",0,10)
    p.next:SetPoint("BOTTOM",120,10)
    stats.swap=Kit.Button(stats,"Word swap",190,24,function()
        if not stats:IsVisible() or f.day~=today() then return end
        msgStamp=msgStamp+1
        if p.day~=f.day then p.day=f.day p.level=nil wipe(bag) wipe(used) end
        stats:Hide()
        p:Show()
        if not p.level then advance() else paint() end
    end)
    stats.swap:SetPoint("BOTTOMLEFT",8,8)
    stats.swap.tip="Word swap"
    stats.swap.tipBody="Solve three past words in as few swaps as you can. Your daily score stays the same."
end

local function build()
    local W, H = 400, 648
    local f = Kit.Window("FojjiCoreDailyWord", "Daily Word", W, H)
    Games.Dress(f, "word")
    f:SetFrameStrata("DIALOG")
    win = f
    f.typed = ""
    sound.frame = f
    local tools = Games.HeaderTools(f, { sound = "word", share = { can = canPost, run = post }, help = {
        "Guess the five-letter word in six tries.",
        "Green is the right spot. Gold is the wrong spot.",
        "A bar marks a correct spot. A dot means move the letter.",
        "Faint letters show the spots you've solved.",
        "An orange line above a letter marks a conflict with an earlier clue.",
        "Click a letter in your guess to replace it.",
        "Click an earlier letter to reuse it or right-click to copy its word to an empty row.",
        "Same word for everyone, new every day.",
    } })
    f.lbBtn = Kit.Button(f.head, "Guild", 56, 22, function() Word.ShowBoard(not (f.lb and f.lb:IsShown())) end)
    f.lbBtn:SetPoint("RIGHT", tools.list[#tools.list], "LEFT", -6, 0)
    f.lbBtn.tip = "Guild leaderboard"
    f.lbBtn.tipBody = "See how your guild did today."
    f.sub = Kit.Text(f.head, "small", SOFT, "RIGHT")
    f.sub:SetPoint("RIGHT", f.lbBtn, "LEFT", -8, 0)

    local gridW = LEN * TILE + (LEN - 1) * GAP
    local x0 = (W - gridW) / 2
    local TOP = 52
    -- a dark bed under the grid, so the tiles never sit straight on the painting
    local bed = f:CreateTexture(nil, "BACKGROUND", nil, 4)
    bed:SetPoint("TOPLEFT", x0 - 10, -TOP + 10)
    bed:SetSize(gridW + 20, ROWS * (TILE + GAP) - GAP + 20)
    bed:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.62)
    f.rows, f.known = {}, {}
    for r = 1, ROWS do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(gridW, TILE)
        row:SetPoint("TOPLEFT", x0, -TOP - (r - 1) * (TILE + GAP))
        row.active = row:CreateTexture(nil, "BACKGROUND")
        row.active:SetPoint("TOPLEFT", -9, 0)
        row.active:SetPoint("BOTTOMLEFT", -9, 0)
        row.active:SetWidth(3)
        row.active:SetColorTexture(.58, .87, 1, 1)
        row.active:Hide()
        row.tiles = {}
        for i = 1, LEN do
            local t = CreateFrame("Button", nil, row)
            t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            t:SetScript("OnEnter", function()
                if not f.busy and not f.lb:IsShown() and RANK[t.look] then traceLetter(t.shownLetter) end
            end)
            t:SetScript("OnLeave", function()
                if f.traced == t.shownLetter then traceLetter(nil) end
            end)
            t:SetScript("OnClick", function(_, button)
                local s = store()
                if f.busy or s.over or f.lb:IsShown() or f.day ~= s.day then return end
                local n = #s.guesses + 1
                if r > n then return end
                f.box:SetFocus()
                if r < n then
                    if button == "RightButton" and f.typed == "" then
                        f.typed = s.guesses[r]
                        f.box:SetText(f.typed)
                        refresh(true)
                        Games.Pop(f.rows[n].tiles[i], 1.12, .17)
                    else
                        if button ~= "RightButton" then typeLetter(s.guesses[r]:sub(i, i)) end
                        return
                    end
                elseif i > #f.typed then
                    if i == #f.typed + 1 and f.known[i] then typeLetter(f.known[i]) end
                    return
                end
                f.editing = i
                f.box:HighlightText(i - 1, i)
                guide(f.rows[n], f.typed, true)
            end)
            t:SetSize(TILE, TILE)
            t:SetPoint("LEFT", (i - 1) * (TILE + GAP), 0)
            t.fill = t:CreateTexture(nil, "BACKGROUND")
            t.fill:SetAllPoints()
            t.fill:SetColorTexture(1, 1, 1, 1)
            t.ring = frameOf(t)
            t.letter = t:CreateFontString(nil, "OVERLAY")
            Kit.SetFont(t.letter, 28)
            t.letter:SetPoint("CENTER", 0, 1)
            t.letter:SetTextColor(1, 1, 1)
            t.letter:SetShadowColor(0, 0, 0, 0.8)
            t.letter:SetShadowOffset(1, -1)
            t.mark = t:CreateTexture(nil,"ARTWORK")
            t.mark:SetPoint("BOTTOM",0,6)
            t.mark:Hide()
            t.caution = t:CreateTexture(nil,"ARTWORK")
            t.caution:SetPoint("TOP",0,-5)
            t.caution:SetSize(22,3)
            t.caution:SetColorTexture(1,.53,.27,1)
            t.caution:Hide()
            t.clash = false
            t.cursor = t:CreateTexture(nil,"ARTWORK")
            t.cursor:SetSize(29,2)
            t.cursor:SetPoint("BOTTOM",0,7)
            t.cursor:SetColorTexture(.55,.86,1,1)
            t.cursor:Hide()
            t.ghost = Kit.Text(t,24,{.59,.97,.74},"CENTER")
            t.ghost:SetPoint("CENTER",0,1)
            t.ghost:SetAlpha(.63)
            t.ghost:Hide()
            -- the flip: squash flat, swap colour edge-on, open again; each tile waits its turn
            local ag = t:CreateAnimationGroup()
            local a1 = ag:CreateAnimation("Scale")
            local a2 = ag:CreateAnimation("Scale")
            if a1.SetScaleFrom then
                a1:SetScaleFrom(1, 1) a1:SetScaleTo(1, 0.03)
                a2:SetScaleFrom(1, 0.03) a2:SetScaleTo(1, 1)
            else
                a1:SetScale(1, 0.03) a2:SetScale(1, 33.3)
            end
            a1:SetDuration(FLIP) a1:SetOrder(1)
            a2:SetDuration(FLIP) a2:SetOrder(2)
            if a1.SetStartDelay then a1:SetStartDelay((i - 1) * STAGGER) end
            if a1.SetSmoothing then a1:SetSmoothing("IN") a2:SetSmoothing("OUT") end
            a1:SetScript("OnFinished", function()
                if t.pending then
                    paintTile(t, t.shownLetter, t.pending)
                    if f:IsVisible() and not f.lb:IsShown() and t.pending ~= "x" then
                        sound.Play("sf-note" .. (i + (t.pending == "g" and 7 or 2)))
                    end
                end
            end)
            t.flip = ag
            -- the hop of a winning row
            local hop = t:CreateAnimationGroup()
            local h1 = hop:CreateAnimation("Translation")
            h1:SetOffset(0, 12) h1:SetDuration(0.11) h1:SetOrder(1)
            local h2 = hop:CreateAnimation("Translation")
            h2:SetOffset(0, -12) h2:SetDuration(0.15) h2:SetOrder(2)
            if h1.SetStartDelay then h1:SetStartDelay((i - 1) * 0.07) end
            if h1.SetSmoothing then h1:SetSmoothing("OUT") h2:SetSmoothing("IN") end
            t.hop = hop
            row.tiles[i] = t
        end
        local sh = row:CreateAnimationGroup()
        for n, dx in ipairs({ 8, -16, 16, -16, 8 }) do
            local m = sh:CreateAnimation("Translation")
            m:SetOffset(dx, 0)
            m:SetDuration(0.045)
            m:SetOrder(n)
        end
        row.shake = sh
        f.rows[r] = row
    end

    local below = TOP + ROWS * (TILE + GAP) + 2
    f.plate = Games.Chip(f, gridW + 20, 30)
    f.plate:SetPoint("TOP", 0, -below)
    f.plate:SetFill(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.92)
    Kit.SetFont(f.plate.text, "normal")
    f.plate.text:SetWidth(gridW + 8)
    f.msg = f.plate.text

    local kb = CreateFrame("Frame", nil, f)
    kb:SetPoint("BOTTOMLEFT", 12, 14)
    kb:SetPoint("BOTTOMRIGHT", -12, 14)
    kb:SetHeight(3 * 42 + 2 * 6)
    f.keyboard = kb
    f.keys = {}
    local rowsK = { "QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM" }
    local kw, wide = 32, 60
    for r, letters in ipairs(rowsK) do
        local n = #letters
        local width = n * kw + (n - 1) * 4 + (r == 3 and 2 * (wide + 4) or 0)
        local x = (W - 24 - width) / 2
        local y = -(r - 1) * 48
        if r == 3 then
            local e = makeKey(kb, "Enter", wide, "ENTER")
            e:SetPoint("TOPLEFT", x, y)
            f.enterKey = e
            x = x + wide + 4
        end
        for i = 1, n do
            local ch = letters:sub(i, i)
            local k = makeKey(kb, ch, kw, ch)
            k:SetPoint("TOPLEFT", x, y)
            f.keys[ch] = k
            x = x + kw + 4
        end
        if r == 3 then
            local b = makeKey(kb, "Back", wide, "BACK")
            b:SetPoint("TOPLEFT", x, y)
            b.labelX = 7
            b.label:SetPoint("CENTER", 7, 1)
            b.icon = b:CreateTexture(nil, "OVERLAY")
            b.icon:SetSize(12, 12)
            b.icon:SetPoint("RIGHT", b.label, "LEFT", -2, 0)
            b.icon:SetTexture(UI .. "icon-chevron-left")
            f.backKey = b
        end
    end
    paintKey(f.enterKey)
    paintKey(f.backKey)

    -- finished: the wait for the next word and the streak, then the record
    local PW = W - 24
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", 12, -below - 38)
    p:SetPoint("BOTTOMRIGHT", -12, 12)
    Games.Panel(p)
    local np = Games.Chip(p, PW - 16 - 8 - 138, 50)
    np:SetPoint("TOPLEFT", 8, -8)
    local cap = Kit.Text(np, 11, SOFT, "LEFT")
    cap:SetPoint("TOPLEFT", 12, -7)
    cap:SetText("NEXT WORD IN")
    p.next = Kit.Text(np, "huge", C.white, "LEFT")
    p.next:SetPoint("BOTTOMLEFT", 12, 6)
    p.nextPlate = np
    local sp = Games.Chip(p, 138, 50)
    sp:SetPoint("TOPRIGHT", -8, -8)
    p.streakPlate = sp
    p.flame = sp:CreateTexture(nil, "ARTWORK")
    p.flame:SetTexture(MEDIA .. "dw-flame")
    p.flame:SetSize(34, 34)
    p.flame:SetPoint("LEFT", 6, 0)
    p.flameCore = sp:CreateTexture(nil, "ARTWORK", nil, 1)
    p.flameCore:SetTexture(MEDIA .. "dw-flame")
    p.flameCore:SetSize(18, 18)
    p.flameCore:SetPoint("BOTTOM", p.flame, "BOTTOM", 0, 3)
    p.flicker = p.flameCore:CreateAnimationGroup()
    p.flicker:SetLooping("BOUNCE")
    local fl = p.flicker:CreateAnimation("Alpha")
    fl:SetFromAlpha(1)
    fl:SetToAlpha(0.55)
    fl:SetDuration(0.45)
    if fl.SetSmoothing then fl:SetSmoothing("IN_OUT") end
    local scap = Kit.Text(sp, 11, SOFT, "LEFT")
    scap:SetPoint("TOPLEFT", 46, -5)
    scap:SetText("STREAK")
    p.streak = Kit.Text(sp, "huge", Games.Gold, "LEFT")
    p.streak:SetPoint("BOTTOMLEFT", 46, 4)
    p.streakSub = Kit.Text(sp, 11, SOFT, "RIGHT")
    p.streakSub:SetPoint("BOTTOMRIGHT", -8, 8)
    p.streakSub:SetWidth(62)
    p.streakSub:SetWordWrap(true)
    p.bars = {}
    for i = 1, ROWS do
        local b = CreateFrame("Frame", nil, p)
        b:SetSize(170, 10)
        b:SetPoint("TOPLEFT", 28, -63 - (i - 1) * 12)
        local lab = Kit.Text(b, 11, SOFT, "RIGHT")
        lab:SetPoint("RIGHT", b, "LEFT", -6, 0)
        lab:SetText(tostring(i))
        b.fill = b:CreateTexture(nil, "ARTWORK")
        b.fill:SetPoint("LEFT")
        b.fill:SetHeight(10)
        b.count = Kit.Text(b, 11, C.white, "RIGHT")
        b.count:SetPoint("RIGHT", b.fill, "RIGHT", -4, 0)
        p.bars[i] = b
    end
    p.vals = {}
    for i, l in ipairs({ "Played", "Solved", "Best streak" }) do
        local t = Kit.Text(p, "small", SOFT, "LEFT")
        t:SetPoint("TOPLEFT", p, "TOPRIGHT", -146, -68 - (i - 1) * 18)
        t:SetText(l)
        local v = Kit.Text(p, "small", C.white, "RIGHT")
        v:SetPoint("TOPRIGHT", -12, -68 - (i - 1) * 18)
        p.vals[i] = v
    end
    p.share = Kit.Button(p, "Share to guild", 138, 24, post, "primary")
    p.share:RegisterForClicks("LeftButtonUp")
    p.share:SetPoint("BOTTOMRIGHT", -8, 8)
    p:SetScript("OnHide", function()
        if p.flicker:IsPlaying() then p.flicker:Stop() end
        Games.RefreshHeader(f)
    end)
    p:Hide()
    f.stats = p
    wordSwap(f,p)

    local lb = CreateFrame("Frame", nil, f)
    lb:SetPoint("TOPLEFT", 12, -below - 38)
    lb:SetPoint("BOTTOMRIGHT", -12, 12)
    lb:SetFrameLevel(p:GetFrameLevel() + 5)
    Games.Panel(lb)
    lb.mode = "today"
    lb.modes = Kit.Segmented(lb, { { "today", "Today" }, { "week", "Week" }, { "all", "All time" } }, function(k)
        lb.mode = k
        refreshBoard()
    end)
    lb.modes:SetSize(186, 20)
    lb.modes:SetPoint("TOPRIGHT", -6, -5)
    lb.modes:Select("today", true)
    lb.head = Kit.Text(lb, 11, SOFT, "LEFT")
    lb.head:SetPoint("TOPLEFT", 10, -10)
    lb.head:SetPoint("RIGHT", lb.modes, "LEFT", -8, 0)
    lb.head:SetWordWrap(false)
    lb.list = Kit.Scroller(lb)
    lb.list:SetPoint("TOPLEFT", 1, -30)
    lb.list:SetPoint("BOTTOMRIGHT", -1, 1)
    lb.rows = {}
    lb.empty = Kit.Text(lb, "small", SOFT, "CENTER")
    lb.empty:SetPoint("CENTER", 0, -8)
    lb.empty:SetWidth(300)
    lb.empty:SetWordWrap(true)
    lb:Hide()
    f.lb = lb

    local box = CreateFrame("EditBox", nil, f)
    box:SetSize(1, 1)
    box:SetPoint("TOPLEFT")
    box:SetAlpha(0)
    box:SetAutoFocus(false)
    box:SetMaxLetters(LEN)
    box:SetScript("OnTextChanged", function(self, user)
        if not user then return end
        local t = (self:GetText() or ""):upper():gsub("[^A-Z]", ""):sub(1, LEN)
        local s = store()
        if f.day ~= s.day then self:SetText("") f.typed = "" refresh() return end
        if s.over or f.busy or f.lb:IsShown() then self:SetText(f.typed) return end
        local was, i = f.typed, f.editing
        f.typed, f.editing = t, nil
        if self:GetText() ~= t then self:SetText(t) end
        if i then self:SetCursorPosition(#t) end
        refresh(true)
        if #t > #was then
            glint(f.keys[t:sub(-1)])
            local row = f.rows[#s.guesses + 1]
            if row then Games.Pop(row.tiles[#t], 1.08, 0.12) end
        elseif #t < #was then
            glint(f.backKey)
        end
    end)
    box:SetScript("OnEnterPressed", function()
        glint(f.enterKey)
        typeLetter("ENTER")
    end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() f:Hide() end)
    f.box = box
    f:EnableMouse(true)
    f:HookScript("OnMouseDown", function() if not lb:IsShown() and not store().over then box:SetFocus() end end)
    -- one clock for the whole window, alive only while it is open
    local function tick()
        local d = store().day
        if f.day ~= d then refresh() return end
        if p:IsShown() then setNext(p) end
    end
    f:HookScript("OnShow", function()
        if not lb:IsShown() and not store().over then box:SetFocus() end
        share()
        refresh()
        if not f.clock then f.clock = C_Timer.NewTicker(1, tick) end
    end)
    f:HookScript("OnHide", function()
        if f.clock then f.clock:Cancel() f.clock = nil end
        traceLetter(nil)
        box:ClearFocus()
        -- a row caught mid-turn is finished off straight away
        if f.pending then f.pending() end
        if p.flicker:IsPlaying() then p.flicker:Stop() end
    end)
    f._tick = tick
    Games.Window(f, "word")
    return f
end

function Word.Toggle()
    if not win then build() end
    if win:IsShown() then win:Hide() else win:Show() end
end
function Word.Show()
    if not win then build() end
    win:Show()
end

-- the login reminder is the shared one in Games.lua (Games.Remind); the setting is still wordRemind
function Word.RemindOn() return FojjiCoreDB and FojjiCoreDB.wordRemind == true end

local function drawTile(t)
    if t.wordArt then return end
    t.wordArt = true
    local sq = t:CreateTexture(nil, "ARTWORK")
    sq:SetSize(30, 30)
    sq:SetPoint("CENTER")
    sq:SetColorTexture(1, 1, 1, 1)
    sq:SetVertexColor(GREEN[1], GREEN[2], GREEN[3], 1)
    local w = t:CreateFontString(nil, "OVERLAY")
    Kit.SetFont(w, 17)
    w:SetPoint("CENTER", sq, "CENTER", 0, 1)
    w:SetTextColor(1, 1, 1)
    w:SetShadowColor(0, 0, 0, 0.8)
    w:SetShadowOffset(1, -1)
    w:SetText("W")
end

Games.Register({
    key = "word", name = "Daily Word", category = "daily", order = 10, players = "1",
    desc = "A new five-letter word every day.",
    slash = { "word", "wordle", "daily" },
    draw = drawTile, cover = "cover-word", theme = "word",
    open = function() Word.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        if not (FojjiCoreDB and data()) then return nil end
        local s = store()
        local streak = s.stats.streak or 0
        return { stat = streak > 0 and ("Streak " .. streak) or nil, badge = s.over and "done" or "new" }
    end,
})

-- test hooks
function Word._state()
    local s = store()
    return { day = s.day, guesses = s.guesses, over = s.over, won = s.won, stats = s.stats,
        typed = win and win.typed, busy = win and win.busy or false, clock = win and win.clock ~= nil or false,
        plate = win and win.plate.shown, win = win }
end
-- there is no running loop to step: this finishes a row that is still turning over
function Word._step()
    if win and win.pending then win.pending() return true end
    return false
end
function Word._type(ch) if win then typeLetter(ch) end end
function Word._answer(day) return answerFor(day or today()) end
