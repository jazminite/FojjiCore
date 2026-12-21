local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Higher or Lower: guess whether the next Darkmoon card is higher or lower.
-- Solo you chase a streak; in a party everyone guesses at once, a wrong guess
-- knocks you out, and the last one standing wins. Aces are high.
local HL = {}
Games.HiLo = HL

local W, H = 440, 560
local CW, CH = 112, 156
local VOTE_SECS, REVEAL_PAUSE, MAX_ROUNDS = 10, 3.2, 15
local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local MEDIA = Games.Media
local BACK = 53
local GOLD = { 1.00, 0.78, 0.36 }
local GOOD, BAD = { 0.40, 0.90, 0.48 }, { 0.98, 0.45, 0.42 }
local SOFT = { 0.74, 0.76, 0.80 }
local COOL = { 0.56, 0.80, 1.00 }
local RANKS = { "Ace", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Jack", "Queen", "King" }
local SUITS = { "Hearts", "Diamonds", "Spades", "Clubs" }
local TRAIL, PILLS = 9, 10
local floor, max, min = math.floor, math.max, math.min

local win, lobby
local solo, game -- solo run, party game state
local sound = Games.Sound("hilo")
local timerLoop, sparkLoop, card

local function me() return FDJ.PlayerName() end
local function rankOf(i) return (i - 1) % 13 + 1 end
local function valueOf(i) local r = rankOf(i) return r == 1 and 14 or r end
local function cardName(i) return RANKS[rankOf(i)] .. " of " .. SUITS[floor((i - 1) / 13) + 1] end
local function hexOf(c) return ("%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end
local function paint(c, text) return "|cff" .. hexOf(c) .. text .. "|r" end
local function soft(text) return paint(SOFT, text) end
-- names are always shown in a class colour that reads on a dark plate
local function who(n) return "|cff" .. Games.ClassHex(Games.Name(n), true) .. (Games.Name(n) or "?") .. "|r" end
local function classRGB(n)
    local hex = Games.ClassHex(Games.Name(n), true)
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255, (tonumber(hex:sub(3, 4), 16) or 255) / 255, (tonumber(hex:sub(5, 6), 16) or 255) / 255
end

local function store()
    FojjiCoreDB.hilo = FojjiCoreDB.hilo or {}
    local s = FojjiCoreDB.hilo
    s.best, s.wins, s.games = s.best or 0, s.wins or 0, s.games or 0
    return s
end

local function snd(name) sound.Play(name) end

local function shuffled()
    local d = {}
    for i = 1, 52 do d[i] = i end
    for i = 52, 2, -1 do
        local j = math.random(1, i)
        d[i], d[j] = d[j], d[i]
    end
    return d
end
local function draw(st)
    if not st.deck or #st.deck == 0 then st.deck = shuffled() end
    return table.remove(st.deck)
end

---------------------------------------------------------------- cards

local function art(t, i)
    local a = i <= 35 and 1 or 2
    local k = (i - 1) % 35
    local col, row = k % 7, floor(k / 7)
    t:SetTexture(TEX .. "cards-" .. a)
    t:SetTexCoord(col * 144 / 1024, (col + 1) * 144 / 1024, row * 200 / 1024, (row + 1) * 200 / 1024)
end

local function makeCard(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(CW, CH)
    f.shadow = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    f.shadow:SetTexture(TEX .. "card-shadow")
    f.shadow:SetPoint("TOPLEFT", -26, 16)
    f.shadow:SetPoint("BOTTOMRIGHT", 30, -26)
    f.shadow:SetAlpha(0.7)
    f.halo = f:CreateTexture(nil, "BACKGROUND", nil, -7)
    f.halo:SetTexture(TEX .. "glow-blob")
    f.halo:SetBlendMode("ADD")
    f.halo:SetPoint("TOPLEFT", -40, 40)
    f.halo:SetPoint("BOTTOMRIGHT", 40, -40)
    f.halo:SetAlpha(0)
    f.art = f:CreateTexture(nil, "ARTWORK")
    f.art:SetAllPoints()
    -- flip: squash to a sliver, swap the face, open back up
    local ag = f:CreateAnimationGroup()
    local a1, a2 = ag:CreateAnimation("Scale"), ag:CreateAnimation("Scale")
    if a1.SetScaleFrom then
        a1:SetScaleFrom(1, 1) a1:SetScaleTo(0.04, 1)
        a2:SetScaleFrom(0.04, 1) a2:SetScaleTo(1, 1)
    else
        a1:SetScale(0.04, 1) a2:SetScale(25, 1)
    end
    a1:SetDuration(0.12) a1:SetOrder(1)
    a2:SetDuration(0.14) a2:SetOrder(2)
    if a1.SetSmoothing then a1:SetSmoothing("IN") a2:SetSmoothing("OUT") end
    a1:SetScript("OnFinished", function() art(f.art, f.face or BACK) end)
    ag:SetScript("OnFinished", function() art(f.art, f.face or BACK) end)
    f.flip = ag
    -- a short shake for a wrong guess
    local sh = f:CreateAnimationGroup()
    for i, dx in ipairs({ -7, 12, -10, 7, -2 }) do
        local m = sh:CreateAnimation("Translation")
        m:SetOffset(dx, 0) m:SetDuration(0.05) m:SetOrder(i)
    end
    f.shake = sh
    -- a new card slides in from a little above
    local pop = f:CreateAnimationGroup()
    local p1 = pop:CreateAnimation("Alpha") p1:SetFromAlpha(0) p1:SetToAlpha(1) p1:SetDuration(0.18)
    local p2 = pop:CreateAnimation("Translation") p2:SetOffset(0, -10) p2:SetDuration(0.18)
    if p2.SetSmoothing then p2:SetSmoothing("OUT") end
    f.pop = pop
    function f:SetCard(i, animate)
        self.face = i
        self.flip:Stop()
        if animate and Games.Motion() and self:IsVisible() then
            self.flip:Play()
        else
            art(self.art, i or BACK)
        end
    end
    function f:Glow(c, strength)
        self.halo:SetVertexColor(c[1], c[2], c[3])
        self.halo:SetAlpha(strength or 0)
    end
    art(f.art, BACK)
    return f
end

---------------------------------------------------------------- sparkle

local sparks, sparkLayer = {}, nil
local function burst(x, y, c, n)
    if not (sparkLayer and win and win:IsVisible()) then return end
    for _ = 1, n or 14 do
        local p
        for i = 1, #sparks do if not sparks[i].on then p = sparks[i] break end end
        if not p then
            if #sparks >= 40 then break end
            p = { t = sparkLayer:CreateTexture(nil, "OVERLAY") }
            p.t:SetTexture(TEX .. "ui-star-32")
            p.t:SetBlendMode("ADD")
            sparks[#sparks + 1] = p
        end
        local a, s = math.random() * 6.28, 60 + math.random() * 120
        p.on, p.x, p.y, p.vx, p.vy, p.life, p.age = true, x, y, math.cos(a) * s, math.sin(a) * s + 40, 0.7 + math.random() * 0.4, 0
        p.size = 6 + math.random() * 10
        p.t:SetVertexColor(c[1], c[2], c[3])
        p.t:Show()
    end
    sparkLoop:Start()
end
local function sparkStep(dt, loop)
    local any = false
    for i = 1, #sparks do
        local p = sparks[i]
        if p.on then
            p.age = p.age + dt
            if p.age >= p.life then
                p.on = false
                p.t:Hide()
            else
                any = true
                p.vy = p.vy - 220 * dt
                p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                local k = 1 - p.age / p.life
                p.t:SetSize(p.size * (0.4 + k), p.size * (0.4 + k))
                p.t:SetAlpha(k)
                p.t:ClearAllPoints()
                p.t:SetPoint("CENTER", sparkLayer, "BOTTOMLEFT", p.x, p.y)
            end
        end
    end
    if not any then loop:Stop() end -- asleep until the next burst
end
local function clearSparks()
    for i = 1, #sparks do
        local p = sparks[i]
        if p.on then p.on = false p.t:Hide() end
    end
end

---------------------------------------------------------------- screens

local function setPanel(name)
    for _, k in ipairs({ "home", "lobby", "play" }) do win[k]:SetShown(k == name) end
    if card and card:IsOpen() then card:Close() end
end

local function statsLine()
    local s = store()
    return soft("Best streak ") .. s.best .. soft("    ·    Group wins ") .. s.wins .. soft((" of %d"):format(s.games))
end

local function paintHome()
    setPanel("home")
    local f = win.home
    f.stats.text:SetText(statsLine())
    local grouped = FDJ.GroupChannel() ~= nil
    f.party:SetLabel(grouped and "Group game" or "Invite players")
    f.party.tipBody = grouped and "Invites everyone in your group who has FojjiCore." or "Opens a lobby you can invite your guild to."
end

local function paintLobby()
    if not lobby:Active() then paintHome() return end
    setPanel("lobby")
    local f = win.lobby
    local players = lobby:Players()
    for i = 1, 10 do
        local r = f.rows[i]
        local n = players[i]
        if n then
            r.name:SetText(who(n))
            r.tag:SetText(Games.Same(n, lobby.host) and "host" or (Games.Same(n, me()) and "you" or ""))
            r:Show()
        else
            r:Hide()
        end
    end
    f.inviteRow:SetShown(lobby:IsHost() and #players < 10 or false)
    if lobby:IsHost() then
        f.status:SetText(#players < 2 and "Waiting for someone to join..." or (#players .. " players ready"))
        f.go:Show()
        f.go:SetEnabled(#players >= 2)
        f.go:SetAlpha(#players >= 2 and 1 or 0.5)
        f.cancel:SetLabel("Cancel")
    else
        f.status:SetText("Waiting for " .. who(lobby.host) .. " to deal...")
        f.go:Hide()
        f.cancel:SetLabel("Leave")
    end
end

-- play screen
local function setChoice(choice)
    local p = win.play
    p.choice = choice
    p.hi:SetActive(choice == "h")
    p.lo:SetActive(choice == "l")
    -- your pick shows between the cards as an arrow
    if choice then
        local c = choice == "h" and GOLD or COOL
        p.pick:SetTexCoord(0, 1, choice == "h" and 0 or 1, choice == "h" and 1 or 0)
        p.pick:SetVertexColor(c[1], c[2], c[3], 1)
        p.pick:Show()
        p.q:Hide()
        Games.Pop(p.pick, 1.3, 0.2)
    else
        p.pick:Hide()
        p.q:Show()
    end
end
local function lockButtons(on)
    local p = win.play
    p.hi:SetEnabled(not on)
    p.lo:SetEnabled(not on)
    p.hi:SetAlpha(on and 0.55 or 1)
    p.lo:SetAlpha(on and 0.55 or 1)
end

-- the two chips above the cards: streak (with its flame) and best when alone, round and who's left in a party
local function heat(p, streak)
    local lvl = streak >= 6 and 3 or streak >= 3 and 2 or streak >= 1 and 1 or 0
    if p.heat == lvl then return end
    p.heat = lvl
    local chip = p.streakChip
    if lvl == 0 then
        chip.flame:SetVertexColor(0.38, 0.39, 0.44, 1)
        chip.core:SetVertexColor(0.52, 0.53, 0.58, 1)
        chip:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
    elseif lvl == 1 then
        chip.flame:SetVertexColor(1.00, 0.60, 0.18, 1)
        chip.core:SetVertexColor(1.00, 0.88, 0.45, 1)
        chip:SetEdge(GOLD[1], GOLD[2], GOLD[3], 0.6)
    elseif lvl == 2 then
        chip.flame:SetVertexColor(1.00, 0.46, 0.12, 1)
        chip.core:SetVertexColor(1.00, 0.92, 0.55, 1)
        chip:SetEdge(GOLD[1], GOLD[2], GOLD[3], 1)
    else
        chip.flame:SetVertexColor(1.00, 0.30, 0.16, 1)
        chip.core:SetVertexColor(1.00, 0.97, 0.80, 1)
        chip:SetEdge(1, 0.55, 0.25, 1)
    end
    chip.value:SetTextColor(lvl == 0 and 1 or GOLD[1], lvl == 0 and 1 or GOLD[2], lvl == 0 and 1 or GOLD[3])
    if lvl >= 2 and Games.Motion() then
        if not chip.flicker:IsPlaying() then chip.flicker:Play() end
    elseif chip.flicker:IsPlaying() then
        chip.flicker:Stop()
    end
end
local function setChips(mode)
    local p = win.play
    local a, b = p.streakChip, p.sideChip
    if mode == "solo" then
        a.flame:Show() a.core:Show()
        a.cap:SetPoint("TOPLEFT", 40, -5)
        a.value:SetPoint("BOTTOMLEFT", 40, 4)
        a.cap:SetText("STREAK")
        a.value:SetText(tostring(solo and solo.streak or 0))
        p.heat = nil
        heat(p, solo and solo.streak or 0)
        b.cap:SetText("BEST")
        b.value:SetText(tostring(store().best))
    else
        a.flame:Hide() a.core:Hide()
        if a.flicker:IsPlaying() then a.flicker:Stop() end
        a.cap:SetPoint("TOPLEFT", 12, -5)
        a.value:SetPoint("BOTTOMLEFT", 12, 4)
        a.cap:SetText("ROUND")
        a.value:SetText(game and game.round > 0 and (game.round .. " / " .. MAX_ROUNDS) or "-")
        a.value:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        a:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
        p.heat = nil
        local left = 0
        if game then for _, n in ipairs(game.players) do if game.alive[Games.Key(n)] then left = left + 1 end end end
        b.cap:SetText("STILL IN")
        b.value:SetText(left .. " of " .. (game and #game.players or 0))
    end
end

-- the vote pills under the cards: a name in its class colour, and a mark for what that player did
local function paintPeople()
    local p = win.play
    p.trail:SetShown(game == nil and solo ~= nil)
    if not game then for i = 1, PILLS do p.pills[i]:Hide() end return end
    local v = game.revealed and game.verdict
    for i = 1, PILLS do
        local c = p.pills[i]
        local n = game.players[i]
        if n then
            local k = Games.Key(n)
            local out = not game.alive[k] and not (game.revealed and game.lost and game.lost[k])
            local vote = game.votes[k]
            local r, g, b = classRGB(n)
            c.name:SetText(who(n))
            c.icon:Hide()
            c.state:SetText("")
            if out then
                c.state:SetText("out")
                c.state:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
            elseif game.revealed and vote then
                local right = v == "same" or vote == v
                local tint = v == "same" and GOLD or (right and GOOD or BAD)
                c.icon:SetTexture(MEDIA .. "hl-arrow")
                c.icon:SetTexCoord(0, 1, vote == "h" and 0 or 1, vote == "h" and 1 or 0)
                c.icon:SetVertexColor(tint[1], tint[2], tint[3], 1)
                c.icon:Show()
                c.tipText = (vote == "h" and "Guessed higher" or "Guessed lower") .. (v == "same" and "" or (right and ": right" or ": wrong"))
            elseif game.revealed then
                c.state:SetText("no guess")
                c.state:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
            elseif vote then
                c.icon:SetTexture(TEX .. "icon-check")
                c.icon:SetTexCoord(0, 1, 0, 1)
                c.icon:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
                c.icon:Show()
                c.tipText = "Locked in"
            else
                c.state:SetText("...")
                c.state:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
                c.tipText = "Still thinking"
            end
            if out then c.tipText = "Out of the game" elseif game.revealed and not vote then c.tipText = "Didn't guess in time" end
            c:SetEdge(r, g, b, out and 0.35 or 0.9)
            c:SetAlpha(out and 0.5 or 1)
            c:Show()
        else
            c:Hide()
        end
    end
end

-- alone, the same space shows the cards this run has turned over, newest on the right
local function paintTrail()
    local p = win.play
    local list = solo and solo.trail or nil
    local n = list and #list or 0
    local first = max(1, n - TRAIL + 1)
    for i = 1, TRAIL do
        local t = p.trail.cards[i]
        local idx = first + i - 1
        if list and idx <= n then
            art(t, list[idx])
            t:SetAlpha(0.45 + 0.55 * (i / max(1, min(n, TRAIL))))
            t:Show()
        else
            t:Hide()
        end
    end
    p.trail.cap:SetText(n > 0 and "THIS RUN" or "")
end

local function cardsCentre()
    local p = win.play
    local x, y = p.cur:GetCenter()
    local x0, y0 = sparkLayer:GetLeft(), sparkLayer:GetBottom()
    if not (x and x0) then return 0, 0 end
    local s = p.cur:GetEffectiveScale() / sparkLayer:GetEffectiveScale()
    return x * s - x0, y * s - y0
end

local function result(text, c)
    local p = win.play
    c = c or C.text
    p.result.text:SetText(text)
    p.result.text:SetTextColor(c[1], c[2], c[3])
    if c == GOOD or c == BAD or c == GOLD then
        p.result:SetEdge(c[1], c[2], c[3], 0.9)
    else
        p.result:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
    end
end

-- `nxt` against `cur`: "h", "l" or "same"
local function verdict(cur, nxt)
    local a, b = valueOf(cur), valueOf(nxt)
    if b > a then return "h" elseif b < a then return "l" end
    return "same"
end
HL.Verdict = verdict

local function reveal(nxt, good)
    local p = win.play
    local deal = p.deal
    p.next:SetCard(nxt, true)
    if good == true then
        p.next:Glow(GOOD, 0.8)
        C_Timer.After(0.28, function()
            if p.deal ~= deal or not Games.Motion() or not p.next:IsVisible() then return end
            local x, y = cardsCentre()
            burst(x + CW + 28, y, GOOD, 16)
        end)
    elseif good == false then
        p.next:Glow(BAD, 0.8)
        C_Timer.After(0.28, function() if p.deal == deal and Games.Motion() and p.next:IsVisible() then p.next.shake:Play() end end)
    else
        p.next:Glow(GOLD, 0.6)
    end
end

-- A public-information count of unseen cards. Never reveal the order or the host's deck.
local function deckStrip(p, cur)
    if game or not solo then return end
    local t, deck = p.trail, solo.deck
    local total = #deck
    for v = 2, 14 do t.ranks[v].left = total == 0 and 4 or 0 end
    for _, id in ipairs(deck) do
        local b = t.ranks[valueOf(id)]
        b.left = b.left + 1
    end
    for v = 2, 14 do
        local b = t.ranks[v]
        local active = v == valueOf(cur)
        local c = active and GOLD or SOFT
        b.name:SetTextColor(c[1], c[2], c[3], b.left == 0 and .4 or 1)
        for j = 1, 4 do b[j]:SetColorTexture(c[1], c[2], c[3], j <= b.left and 1 or .13) end
    end
    t.remaining:SetText(total > 0 and (total .. " left") or "Fresh deck")
end
local function dealRound(cur)
    local p = win.play
    p.deal = (p.deal or 0) + 1
    deckStrip(p, cur)
    p.cur:SetCard(cur, true)
    p.cur:Glow(GOLD, 0.25)
    p.next:SetCard(nil)
    p.next:Glow(GOLD, 0)
    if Games.Motion() and p.next:IsVisible() then p.next.pop:Play() end
    setChoice(nil)
    lockButtons(false)
    snd("arc-paper")
end

local function goHome()
    if game and not game.over then lobby:Leave() end
    game, solo = nil, nil
    if timerLoop then timerLoop:Stop() end
    paintHome()
end

---------------------------------------------------------------- solo

local function soloStart()
    solo = { deck = shuffled(), streak = 0, trail = {} }
    game = nil
    solo.cur = draw(solo)
    solo.trail[1] = solo.cur
    setPanel("play")
    local p = win.play
    p.timer:Hide()
    setChips("solo")
    result("Higher or lower than the " .. cardName(solo.cur) .. "?", C.text)
    paintPeople()
    paintTrail()
    dealRound(solo.cur)
end

local function soloOver(run, nxt, best)
    if solo ~= run or not (win and win:IsShown()) then return end
    local s = store()
    card:Open({
        title = best and "A new best streak!" or "Streak over",
        tone = best and "win" or "lose",
        big = tostring(run.streak),
        lines = { "It was the " .. cardName(nxt) .. ".", (not best) and ("Your best streak is " .. s.best .. ".") or nil },
        best = best and "New best!" or nil,
        buttons = { { "Home", goHome }, { "Play again", soloStart } },
    })
end

local function soloGuess(choice)
    if not solo or solo.busy or solo.over then return end
    local run = solo
    run.busy = true
    setChoice(choice)
    lockButtons(true)
    local nxt = draw(run)
    local v = verdict(run.cur, nxt)
    local p = win.play
    local best = false
    run.trail[#run.trail + 1] = nxt
    if #run.trail > 40 then table.remove(run.trail, 1) end
    if v == "same" then
        reveal(nxt, nil)
        result("Same rank - a free pass!", GOLD)
        snd("jewel-swap")
    elseif v == choice then
        run.streak = run.streak + 1
        reveal(nxt, true)
        result(("Correct!  Streak %d"):format(run.streak), GOOD)
        snd("jewel-match" .. min(6, 1 + floor(run.streak / 2)))
        p.streakChip.value:SetText(tostring(run.streak))
        heat(p, run.streak)
        Games.Pop(p.streakChip.value, 1.2, 0.2)
        if run.streak % 3 == 0 then Games.Glint(p.streakChip.value, "gold", 36, true) end
        local s = store()
        if run.streak > s.best then
            s.best = run.streak
            p.sideChip.value:SetText(tostring(run.streak))
            if not run.record then Games.Glint(p.sideChip.value, "gold", 28, false) end
            run.record = true
            Games.Notify("hilo")
        end
    else
        run.over = true
        reveal(nxt, false)
        best = run.record
        result(("It was the %s."):format(cardName(nxt)), BAD)
        snd("jewel-bad")
        Games.Notify("hilo")
    end
    C_Timer.After(run.over and 1.1 or .8, function()
        -- a run that was left (or replaced by a new one) in the meantime is not touched
        if solo ~= run or not (win and win:IsShown()) then return end
        run.busy = nil
        if run.over then
            lockButtons(true)
            soloOver(run, nxt, best)
            return
        end
        run.cur = nxt
        result("Higher or lower than the " .. cardName(nxt) .. "?", C.text)
        dealRound(nxt)
        paintTrail()
    end)
end

---------------------------------------------------------------- party

local function aliveList()
    local out = {}
    for _, n in ipairs(game.players) do if game.alive[Games.Key(n)] then out[#out + 1] = n end end
    return out
end
local function csv(list) return table.concat(list, ",") end
local function setAlive(text)
    game.alive = {}
    for n in (text or ""):gmatch("[^,]+") do game.alive[Games.Key(n)] = true end
end

-- someone who isn't the host hears nothing for half a minute: the host is gone
local function watch(g)
    g.heard = GetTime()
    C_Timer.After(31, function()
        if game ~= g or g.over or lobby:IsHost() then return end
        if GetTime() - (g.heard or 0) < 30 then return end
        g.over = true
        lobby:Leave(true)
        if timerLoop then timerLoop:Stop() end
        if win then
            result("Lost contact with the host.", SOFT)
            lockButtons(true)
        end
        Games.Notify("hilo")
    end)
end

local function finish(winners)
    if not game or game.over then return end
    game.over = true
    if timerLoop then timerLoop:Stop() end
    local s = store()
    s.games = s.games + 1
    local mine = false
    local names, plain = {}, {}
    for n in (winners or ""):gmatch("[^,]+") do
        if Games.Same(n, me()) then mine = true end
        names[#names + 1] = who(n)
        plain[#plain + 1] = n
    end
    if mine then s.wins = s.wins + 1 end
    lockButtons(true)
    local title
    if mine then
        title = #names > 1 and "A shared win!" or "You win!"
        result(#names > 1 and ("You made it! Shared win with " .. #names - 1 .. " other" .. (#names > 2 and "s" or "")) or "You win!", GOLD)
        snd("arc-victory")
        if win:IsVisible() then
            local x, y = cardsCentre()
            burst(x + CW / 2 + 14, y, GOLD, 30)
        end
    else
        title = (#names > 0 and table.concat(names, ", ") or "Nobody") .. (#names == 1 and " wins!" or " win!")
        result(title, C.text)
    end
    local wasHost = lobby:IsHost()
    local rounds = game.round
    lobby:Leave(true) -- the game is over: free the lobby so new invites come through
    local buttons = { { "Home", goHome } }
    if wasHost then
        buttons[2] = { "New game", function()
            game = nil
            if lobby:Host(true) then paintLobby() else paintHome() end
        end }
    end
    card:Open({
        title = title, tone = mine and "win" or "lose",
        lines = {
            ("%d round%s played."):format(rounds, rounds == 1 and "" or "s"),
            mine and #names > 1 and ("Shared with " .. (#names - 1) .. " other" .. (#names > 2 and "s." or ".")) or nil,
            ("You've won %d of %d group games."):format(s.wins, s.games),
        },
        buttons = buttons,
    })
    Games.Notify("hilo")
end

local function hostNextRound()
    if not (game and lobby:IsHost()) or game.over then return end
    local alive = aliveList()
    if #alive <= 1 or game.round >= MAX_ROUNDS then
        lobby:Send("E", csv(alive))
        finish(csv(alive))
        return
    end
    game.round = game.round + 1
    lobby:Send("R", game.round, game.cur, csv(alive))
    HL._round(game.round, game.cur, csv(alive))
end

local function hostResolve()
    if not (game and lobby:IsHost()) or game.revealed or game.over then return end
    local g = game
    local nxt = draw(g)
    local v = verdict(g.cur, nxt)
    local alive = aliveList()
    local right = 0
    for _, n in ipairs(alive) do if g.votes[Games.Key(n)] == v then right = right + 1 end end
    local keep = {}
    for _, n in ipairs(alive) do
        -- same rank, or everybody wrong: nobody goes out this round
        if v == "same" or right == 0 or g.votes[Games.Key(n)] == v then keep[#keep + 1] = n end
    end
    local votes = {}
    for _, n in ipairs(alive) do votes[#votes + 1] = n .. ":" .. (g.votes[Games.Key(n)] or "-") end
    lobby:Send("X", g.round, nxt, csv(votes), csv(keep))
    HL._reveal(g.round, nxt, csv(votes), csv(keep))
    C_Timer.After(REVEAL_PAUSE, function() if game == g then hostNextRound() end end)
end

local function allVoted()
    for _, n in ipairs(aliveList()) do if not game.votes[Games.Key(n)] then return false end end
    return true
end

function HL._round(round, cur, alive)
    if not game or game.over then return end
    round, cur = tonumber(round), tonumber(cur)
    if not round or not cur or cur < 1 or cur > 52 or round < 1 or round > MAX_ROUNDS then return end
    local g = game
    g.round, g.cur, g.revealed, g.votes, g.verdict, g.lost = round, cur, false, {}, nil, nil
    setAlive(alive)
    g.deadline = GetTime() + VOTE_SECS
    if lobby:IsHost() then
        -- the host waits a little past the clock for late votes, whether or not its window is open
        C_Timer.After(VOTE_SECS + 1.2, function()
            if game == g and g.round == round and not g.revealed then hostResolve() end
        end)
    else
        watch(g)
    end
    setPanel("play")
    local p = win.play
    p.timer:Show()
    p.barState = nil
    setChips("party")
    dealRound(cur)
    if g.alive[Games.Key(me())] then
        result("Higher or lower than the " .. cardName(cur) .. "?", C.text)
    else
        lockButtons(true)
        result("You're out. Watch how it ends.", SOFT)
    end
    paintPeople()
    if win:IsVisible() then timerLoop:Start() end
end

function HL._reveal(round, nxt, votes, keep)
    if not game or game.over or tonumber(round) ~= game.round or game.revealed then return end
    nxt = tonumber(nxt)
    if not nxt or nxt < 1 or nxt > 52 then return end
    local g = game
    g.revealed = true
    if not lobby:IsHost() then watch(g) end
    timerLoop:Stop()
    for part in (votes or ""):gmatch("[^,]+") do
        local n, v = part:match("^(.-):([hl%-])$")
        if n and v ~= "-" then g.votes[Games.Key(n)] = v end
    end
    local before = g.alive
    local wasIn = before[Games.Key(me())]
    setAlive(keep)
    -- who went out on this card (they keep their pill lit until the next round)
    g.lost = {}
    for k in pairs(before) do if not g.alive[k] then g.lost[k] = true end end
    local stillIn = g.alive[Games.Key(me())]
    local v = verdict(g.cur, nxt)
    g.verdict = v
    lockButtons(true)
    if v == "same" then
        reveal(nxt, nil)
        result(cardName(nxt) .. " - same rank, everyone stays in!", GOLD)
    elseif wasIn and stillIn and g.votes[Games.Key(me())] ~= v then
        -- wrong, but so was everyone else, so nobody goes out
        reveal(nxt, false)
        result(cardName(nxt) .. " - everyone missed. Nobody's out", GOLD)
    elseif wasIn and stillIn then
        reveal(nxt, true)
        result(cardName(nxt) .. " - correct, you're still in!", GOOD)
        snd("jewel-match" .. min(6, 1 + floor(g.round / 2)))
    elseif wasIn then
        reveal(nxt, false)
        result(cardName(nxt) .. " - you're out!", BAD)
        snd("jewel-bad")
    else
        reveal(nxt, nil)
        result(cardName(nxt), C.text)
    end
    g.cur = nxt
    setChips("party")
    paintPeople()
end

local function partyGuess(choice)
    if not game or game.revealed or game.over or not game.alive[Games.Key(me())] then return end
    local k = Games.Key(me())
    if game.votes[k] then return end
    game.votes[k] = choice
    setChoice(choice)
    lockButtons(true)
    result("Locked in: " .. (choice == "h" and "Higher" or "Lower"), GOLD)
    lobby:Send("V", game.round, choice)
    if lobby:IsHost() and allVoted() then
        local g, r = game, game.round
        C_Timer.After(0.6, function() if game == g and g.round == r then hostResolve() end end)
    end
    paintPeople()
end

local function startParty(L)
    solo = nil
    game = { players = {}, alive = {}, votes = {}, round = 0 }
    local g = game
    for _, n in ipairs(L:Players()) do
        g.players[#g.players + 1] = n
        g.alive[Games.Key(n)] = true
    end
    if not win then return end
    win:Show()
    setPanel("play")
    win.play.timer:Hide()
    setChips("party")
    setChoice(nil)
    lockButtons(true)
    win.play.cur:SetCard(nil)
    win.play.next:SetCard(nil)
    paintPeople()
    result("Shuffling the deck...", SOFT)
    if L:IsHost() then
        g.deck = shuffled()
        g.cur = draw(g)
        C_Timer.After(0.8, function() if game == g then hostNextRound() end end)
    else
        watch(g)
    end
    Games.Notify("hilo")
end

lobby = Games.Party.Make("HL", "Higher or Lower", {
    onLobby = function() if win and win:IsShown() and not game then paintLobby() end end,
    onJoined = function() HL.Show() paintLobby() end,
    onStart = function(L) if not win then HL.Show() end startParty(L) end,
    onLeft = function(L, from)
        -- someone left mid-game: they are out, and the round doesn't wait for them
        if not game or game.over then return end
        local k = Games.Key(from)
        if not (k and game.alive[k]) then return end
        game.alive[k] = nil
        if win then setChips("party") paintPeople() end
        if L:IsHost() and not game.revealed and game.round > 0 and allVoted() then
            local g, r = game, game.round
            C_Timer.After(0.6, function() if game == g and g.round == r then hostResolve() end end)
        end
    end,
    onClosed = function(_, why)
        if game and not game.over then
            game.over = true
            if timerLoop then timerLoop:Stop() end
            if win and win:IsShown() then result(why, SOFT) lockButtons(true) end
        end
        game = nil
        if win and win:IsShown() and win.lobby:IsShown() then paintHome() end
        Games.Notify("hilo")
    end,
    onMessage = function(L, sub, rest, from)
        if not game then return end
        if sub == "R" and Games.Same(from, L.host) then
            local round, cur, alive = rest:match("^(%d+)~(%d+)~(.*)$")
            HL._round(round, cur, alive)
        elseif sub == "X" and Games.Same(from, L.host) then
            local round, nxt, votes, keep = rest:match("^(%d+)~(%d+)~(.-)~(.*)$")
            HL._reveal(round, nxt, votes, keep)
        elseif sub == "E" and Games.Same(from, L.host) then
            finish(rest)
        elseif sub == "V" then
            local round, choice = rest:match("^(%d+)~([hl])$")
            if tonumber(round) ~= game.round or game.revealed or game.over then return end
            local k = Games.Key(from)
            if not k or not game.alive[k] or game.votes[k] then return end
            game.votes[k] = choice
            paintPeople()
            if L:IsHost() and allVoted() then
                local g, r = game, game.round
                C_Timer.After(0.6, function() if game == g and g.round == r then hostResolve() end end)
            end
        end
    end,
})

---------------------------------------------------------------- window

-- the vote clock: only runs while a party round is open for guesses
local function timerStep(_, loop)
    local g = game
    if not g or g.over or g.revealed or not g.deadline then loop:Stop() return end
    local p = win.play
    local left = g.deadline - GetTime()
    local frac = max(0, min(1, left / VOTE_SECS))
    p.bar:SetWidth(max(1, p.barW * frac))
    local state = left <= 3 and 2 or 1
    if p.barState ~= state then
        p.barState = state
        local c = state == 2 and BAD or GOLD
        p.bar:SetColorTexture(c[1], c[2], c[3], 1)
    end
    if left <= 0 then loop:Stop() end
end

local function bigButton(parent, text, up, onClick)
    local b = Kit.Button(parent, text, 150, 40, onClick, "primary")
    Kit.SetFont(b.label, "large")
    b.label:ClearAllPoints()
    b.label:SetPoint("CENTER", 12, 0)
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetTexture(MEDIA .. "hl-arrow")
    b.arrow:SetSize(20, 20)
    b.arrow:SetPoint("RIGHT", b.label, "LEFT", -7, 0)
    b.arrow:SetTexCoord(0, 1, up and 0 or 1, up and 1 or 0)
    local c = up and GOLD or COOL
    b.arrow:SetVertexColor(c[1], c[2], c[3], 1)
    Kit.Showy(b)
    return b
end

local function capChip(parent, w)
    local chip = Games.Chip(parent, w, 36)
    chip.cap = Kit.Text(chip, 11, SOFT, "LEFT")
    chip.cap:SetPoint("TOPLEFT", 12, -5)
    chip.value = Kit.Text(chip, "large", C.white, "LEFT")
    chip.value:SetPoint("BOTTOMLEFT", 12, 4)
    return chip
end

local function build()
    local f = Kit.Window("FojjiCoreHiLo", "Higher or Lower", W, H)
    f:SetFrameStrata("DIALOG")
    win = f
    Games.Dress(f, "hilo")
    sound.frame = f
    -- Ending goes home, the same as the Home button: a solo best is already banked,
    -- and a group game is left the usual way (the others are told; the host leaving ends it for all).
    local tools = Games.HeaderTools(f, { sound = "hilo", endGame = {
        active = function() return (game ~= nil and not game.over) or (solo ~= nil and not solo.over) end,
        finish = goHome,
        ask = function()
            if game then return lobby:IsHost() and "End this game for everyone?" or "Leave this game?" end
            return solo and solo.streak > 0 and "End this run?" or nil
        end,
        tip = function() return game and "Leave this game." or "Stop this run." end,
    }, help = {
        "Guess if the next card is higher or lower.",
        "Solo: use Up or Down. Each mark below a rank is one card left.",
        "Aces are high. A matching card is a free pass.",
        "In a group, a wrong guess knocks you out.",
    } })
    f.sub = Kit.Text(f.head, "small", SOFT, "RIGHT")
    f.sub:SetPoint("RIGHT", tools.list[#tools.list], "LEFT", -8, 0)
    f.sub:SetText("A Darkmoon card game")

    local function panel()
        local p = CreateFrame("Frame", nil, f)
        p:SetPoint("TOPLEFT", 0, -40)
        p:SetPoint("BOTTOMRIGHT")
        p:SetFrameLevel(f:GetFrameLevel() + 3)
        p:Hide()
        return p
    end

    -- home: two fanned cards, the rules, and the two ways to play
    local home = panel()
    f.home = home
    local fan = CreateFrame("Frame", nil, home)
    fan:SetSize(CW * 2, CH)
    fan:SetPoint("TOP", 0, -24)
    local c1, c2 = makeCard(fan), makeCard(fan)
    c1:SetPoint("CENTER", -34, 0)
    c2:SetPoint("CENTER", 34, -6)
    c1:SetCard(1) c2:SetCard(52)
    if c1.art.SetRotation then c1.art:SetRotation(0.16) c2.art:SetRotation(-0.12) end
    c1:Glow(GOLD, 0.35) c2:Glow(GOLD, 0.2)
    local info = CreateFrame("Frame", nil, home)
    info:SetPoint("TOP", fan, "BOTTOM", 0, -18)
    info:SetSize(W - 48, 128)
    Games.Panel(info, "dark")
    local t = Kit.Text(info, 22, GOLD, "CENTER")
    t:SetPoint("TOP", 0, -12)
    t:SetText("Higher or Lower?")
    local rules = Kit.Text(info, "normal", C.text, "CENTER")
    rules:SetPoint("TOP", t, "BOTTOM", 0, -8)
    rules:SetWidth(W - 80)
    rules:SetWordWrap(true)
    rules:SetText("Will the next card be higher or lower? Build a streak on your own, or see who lasts longest in your group.")
    home.soloBtn = Kit.Button(home, "Play solo", 170, 34, function() soloStart() end, "primary")
    home.soloBtn:SetPoint("TOP", info, "BOTTOM", 0, -14)
    Kit.Showy(home.soloBtn)
    home.party = Kit.Button(home, "Group game", 170, 30, function()
        if lobby:Host(true) then
            Games.Notify("hilo")
            paintLobby()
        end
    end)
    home.party:SetPoint("TOP", home.soloBtn, "BOTTOM", 0, -10)
    home.party.tip = "Group game"
    Kit.Showy(home.party)
    home.stats = Games.Chip(home, W - 48, 26)
    home.stats:SetPoint("BOTTOM", 0, 16)
    home.stats.text:SetTextColor(1, 1, 1)
    Kit.SetFont(home.stats.text, "small")

    -- lobby
    local lob = panel()
    f.lobby = lob
    local box = CreateFrame("Frame", nil, lob)
    box:SetPoint("TOPLEFT", 50, -22)
    box:SetPoint("TOPRIGHT", -50, -22)
    box:SetHeight(72 + 10 * 26 + 8)
    Games.Panel(box, "dark")
    local lt = Kit.Text(box, 20, GOLD, "CENTER")
    lt:SetPoint("TOP", 0, -14)
    lt:SetText("Group lobby")
    lob.status = Kit.Text(box, "small", SOFT, "CENTER")
    lob.status:SetPoint("TOP", lt, "BOTTOM", 0, -8)
    lob.rows = {}
    for i = 1, 10 do
        local r = CreateFrame("Frame", nil, box)
        r:SetHeight(26)
        r:SetPoint("TOPLEFT", 4, -72 - (i - 1) * 26)
        r:SetPoint("TOPRIGHT", -4, -72 - (i - 1) * 26)
        local bg = r:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0)
        r.name = Kit.Text(r, "normal", C.white, "LEFT")
        r.name:SetPoint("LEFT", 12, 0)
        r.tag = Kit.Text(r, 11, SOFT, "RIGHT")
        r.tag:SetPoint("RIGHT", -12, 0)
        lob.rows[i] = r
    end
    lob.inviteRow = Games.InviteRow(lob, lobby, W - 100)
    lob.inviteRow:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -10)
    lob.go = Kit.Button(lob, "Deal the cards", 160, 32, function() lobby:Start() end, "primary")
    lob.go:SetPoint("BOTTOM", 50, 24)
    Kit.Showy(lob.go)
    lob.cancel = Kit.Button(lob, "Cancel", 90, 32, function()
        lobby:Leave()
        game = nil
        Games.Notify("hilo")
        paintHome()
    end)
    lob.cancel:SetPoint("RIGHT", lob.go, "LEFT", -8, 0)

    -- play
    local play = panel()
    f.play = play
    local sc = capChip(play, 124)
    sc:SetPoint("TOPLEFT", 22, -10)
    sc.flame = sc:CreateTexture(nil, "ARTWORK")
    sc.flame:SetTexture(MEDIA .. "hl-flame")
    sc.flame:SetSize(30, 30)
    sc.flame:SetPoint("LEFT", 6, 0)
    sc.core = sc:CreateTexture(nil, "ARTWORK", nil, 1)
    sc.core:SetTexture(MEDIA .. "hl-flame")
    sc.core:SetSize(16, 16)
    sc.core:SetPoint("BOTTOM", sc.flame, "BOTTOM", 0, 3)
    sc.flicker = sc.core:CreateAnimationGroup()
    sc.flicker:SetLooping("BOUNCE")
    local fl = sc.flicker:CreateAnimation("Alpha")
    fl:SetFromAlpha(1)
    fl:SetToAlpha(0.5)
    fl:SetDuration(0.4)
    if fl.SetSmoothing then fl:SetSmoothing("IN_OUT") end
    play.streakChip = sc
    local side = capChip(play, 104)
    side:SetPoint("LEFT", sc, "RIGHT", 8, 0)
    play.sideChip = side
    play.back = Kit.Button(play, "Back", 64, 24, goHome)
    play.back:SetPoint("TOPRIGHT", -22, -16)
    play.back.tip = "Back"
    play.back.tipBody = "Back to the start."

    local table_ = CreateFrame("Frame", nil, play)
    table_:SetSize(CW * 2 + 56, CH)
    table_:SetPoint("TOP", 0, -62)
    play.cur = makeCard(table_)
    play.cur:SetPoint("LEFT", 0, 0)
    play.next = makeCard(table_)
    play.next:SetPoint("RIGHT", 0, 0)
    local disc = table_:CreateTexture(nil, "BACKGROUND")
    disc:SetTexture(TEX .. "ui-disc")
    disc:SetVertexColor(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.85)
    disc:SetSize(40, 40)
    disc:SetPoint("CENTER")
    play.q = Kit.Text(table_, 18, GOLD, "CENTER")
    play.q:SetPoint("CENTER", 0, 0)
    play.q:SetText("?")
    play.pick = table_:CreateTexture(nil, "ARTWORK")
    play.pick:SetTexture(MEDIA .. "hl-arrow")
    play.pick:SetSize(24, 24)
    play.pick:SetPoint("CENTER")
    play.pick:Hide()

    play.barW = CW * 2 + 56
    play.timer = CreateFrame("Frame", nil, play)
    play.timer:SetPoint("TOPLEFT", table_, "BOTTOMLEFT", 0, -12)
    play.timer:SetPoint("TOPRIGHT", table_, "BOTTOMRIGHT", 0, -12)
    play.timer:SetHeight(6)
    local track = play.timer:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.85)
    play.bar = play.timer:CreateTexture(nil, "ARTWORK")
    play.bar:SetPoint("TOPLEFT")
    play.bar:SetPoint("BOTTOMLEFT")
    play.bar:SetWidth(play.barW)
    play.result = Games.Chip(play, W - 44, 32)
    play.result:SetPoint("TOP", table_, "BOTTOM", 0, -26)
    Kit.SetFont(play.result.text, "normal")
    play.result.text:SetWidth(W - 60)

    -- party: one pill per player, three to a row
    play.pills = {}
    local pw = (W - 44 - 12) / 3
    for i = 1, PILLS do
        local c = Games.Chip(play, pw, 24)
        local col, row = (i - 1) % 3, floor((i - 1) / 3)
        c:SetPoint("TOPLEFT", play.result, "BOTTOMLEFT", col * (pw + 6), -10 - row * 28)
        c.text:Hide()
        c.name = Kit.Text(c, 11, C.white, "LEFT")
        c.name:SetPoint("LEFT", 8, 0)
        c.name:SetPoint("RIGHT", -30, 0)
        c.name:SetWordWrap(false)
        c.state = Kit.Text(c, 11, SOFT, "RIGHT")
        c.state:SetPoint("RIGHT", -7, 0)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetSize(13, 13)
        c.icon:SetPoint("RIGHT", -8, 0)
        c:EnableMouse(true)
        c:SetScript("OnEnter", function(self) if self.tipText then Kit.Tip(self, self.tipText) end end)
        c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        c:Hide()
        play.pills[i] = c
    end
    -- solo: the cards turned over so far
    local trail = CreateFrame("Frame", nil, play)
    trail:SetPoint("TOP", play.result, "BOTTOM", 0, -12)
    trail:SetSize(W - 44, 86)
    Games.Panel(trail, "dark")
    trail.cap = Kit.Text(trail, 11, SOFT, "LEFT")
    trail.cap:SetPoint("TOPLEFT", 10, -7)
    trail.cards = {}
    for i = 1, TRAIL do
        local tx = trail:CreateTexture(nil, "ARTWORK")
        tx:SetSize(36, 50)
        tx:SetPoint("BOTTOMLEFT", 10 + (i - 1) * 42, 8)
        tx:Hide()
        trail.cards[i] = tx
    end
    trail:Hide()
    play.trail = trail
    trail.ranks = {}
    trail.remaining = Kit.Text(trail, 11, SOFT, "RIGHT")
    trail.remaining:SetPoint("TOPRIGHT", -10, -8)
    for v = 2, 14 do
        local col = {}
        trail.ranks[v] = col
        local x = (v - 8) * 29
        col.name = Kit.Text(trail, 13, SOFT, "CENTER")
        col.name:SetPoint("TOP", trail, "BOTTOM", x, -16)
        col.name:SetText(v == 14 and "A" or v == 13 and "K" or v == 12 and "Q" or v == 11 and "J" or tostring(v))
        for j = 1, 4 do
            local dash = trail:CreateTexture(nil, "ARTWORK")
            dash:SetSize(4, 6)
            dash:SetPoint("TOP", trail, "BOTTOM", x + (j - 2.5) * 6, -36)
            col[j] = dash
        end
    end
    Games.Keys(f, function(key) soloGuess(key == "UP" and "h" or "l") end, nil, function(key)
        return (key == "UP" or key == "DOWN") and solo and not game and play:IsVisible() and not solo.over and not solo.busy
    end)

    play.hi = bigButton(play, "Higher", true, function() if game then partyGuess("h") else soloGuess("h") end end)
    play.hi:SetPoint("BOTTOM", -80, 26)
    play.lo = bigButton(play, "Lower", false, function() if game then partyGuess("l") else soloGuess("l") end end)
    play.lo:SetPoint("BOTTOM", 80, 26)

    card = Games.ResultCard(play)
    timerLoop = Games.Loop(f, timerStep)

    sparkLayer = CreateFrame("Frame", nil, f)
    sparkLayer:SetPoint("TOPLEFT", 0, -40)
    sparkLayer:SetPoint("BOTTOMRIGHT")
    sparkLayer:SetFrameLevel(f:GetFrameLevel() + 20)
    sparkLoop = Games.Loop(f, sparkStep)

    f:HookScript("OnShow", function()
        if game and not game.over then
            -- a party game carried on while the window was shut: pick the clock back up
            setPanel("play")
            if not game.revealed and game.deadline then timerLoop:Start() end
            return
        end
        -- a party game that ended while the window was shut still shows how it went
        if game and card:IsOpen() then return end
        if lobby:Active() and not lobby.started then paintLobby() else paintHome() end
    end)
    f:HookScript("OnHide", function()
        solo = nil
        timerLoop:Stop()
        sparkLoop:Stop()
        clearSparks()
        if sc.flicker:IsPlaying() then sc.flicker:Stop() end
        if card:IsOpen() and not game then card:Close() end
    end)
    Games.Window(f, "hilo")
    return f
end

function HL.Show()
    if not win then build() end
    win:Show()
end
function HL.Toggle()
    if not win then build() win:Show() return end
    win:SetShown(not win:IsShown())
end

local function drawTile(t)
    if t.hiloArt then return end
    local a = t:CreateTexture(nil, "ARTWORK")
    a:SetSize(18, 26)
    a:SetPoint("CENTER", -5, 1)
    art(a, 1)
    local b = t:CreateTexture(nil, "ARTWORK", nil, 1)
    b:SetSize(18, 26)
    b:SetPoint("CENTER", 6, -2)
    art(b, 52)
    t.hiloArt = true
end

Games.Register({
    key = "hilo", name = "Higher or Lower", category = "party", order = 20, players = "1-6",
    desc = "Is the next card higher or lower?",
    slash = { "hilo", "higher", "hl" },
    draw = drawTile, cover = "cover-hilo", theme = "hilo",
    open = function() HL.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        if not FojjiCoreDB then return nil end
        local best = FojjiCoreDB.hilo and FojjiCoreDB.hilo.best or 0
        local live = (game and not game.over) or lobby:Active()
        return { stat = best > 0 and ("Best streak " .. best) or nil, badge = live and "live" or nil,
            badgeText = live and (game and "Playing" or "In a lobby") or nil }
    end,
})

-- test hooks
function HL._solo() return solo end
function HL._game() return game end
function HL._guess(c) if game then partyGuess(c) else soloGuess(c) end end
function HL._start() soloStart() end
function HL._lobby() return lobby end
function HL._state()
    return { solo = solo, game = game, win = win, card = card,
        timer = timerLoop and timerLoop:On() or false, sparks = sparkLoop and sparkLoop:On() or false }
end
function HL._step(dt)
    if timerLoop and timerLoop:On() then timerLoop:Tick(dt or 0.016) end
    if sparkLoop and sparkLoop:On() then sparkLoop:Tick(dt or 0.016) end
end
