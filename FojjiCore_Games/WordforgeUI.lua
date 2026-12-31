local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
local WF = Games.Wordforge
if not (FDJ and WF) then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Wordforge, part two: the window. A crossword board, your rack, and an opponent who thinks a
-- little each frame so nothing ever stalls. Nothing runs while the window is closed; while it is
-- open the loop only runs when a tile is held, the opponent is thinking or tiles are being laid.
local floor, max, min, abs = math.floor, math.max, math.min, math.abs
local char = string.char
local MEDIA = Games.Media or "Interface\\AddOns\\FojjiCore_Games\\media\\"
local SIZE, CELLS, CENTRE, RACK = 15, 225, 113, WF.RACK
local VAL, BONUS = WF.VAL, WF.BONUS
local CELL, TILE = 30, 40          -- a board square and a rack tile, in units
local BOARD = SIZE * CELL + 2
local SIDE = 190
local HEAD, TABS = 38, 32
local TOP = HEAD + TABS + 8
local W, H = 12 + BOARD + 10 + SIDE + 12, TOP + BOARD + 8 + TILE + 8 + 12
local SOFT = { 0.74, 0.76, 0.80 }
local GOLD, RED, GREEN = { 1.00, 0.82, 0.36 }, { 1.00, 0.48, 0.42 }, { 0.50, 0.88, 0.58 }
local EMBER = { 1.00, 0.62, 0.30 }
-- squares: plain, double letter, triple letter, double word, triple word
local SQUARE = { [0] = { .123, .124, .158 }, { .16, .39, .48 }, { .26, .3, .63 }, { .55, .25, .4 }, { .68, .28, .1 } }
local STONE = { .154, .157, .195 }
local SQUARE_TEXT = { "2L", "3L", "2W", "3W" }
local FACE, FACE_NEW, LIGHT, DARK, INK, INK_BLANK = { 0.90, 0.84, 0.68 }, { 1.00, 0.95, 0.78 }, { 1.00, 0.98, 0.88 }, { 0.50, 0.42, 0.26 }, { 0.15, 0.11, 0.07 }, { 0.62, 0.16, 0.20 }
-- a tile's face by what is going on: just laid, a good word so far, a bad one, picked up, the last move
local TONE_FACE = { new = FACE_NEW, good = { 0.86, 0.96, 0.78 }, bad = { 1.00, 0.84, 0.78 }, pick = FACE_NEW, last = { 1.00, 0.91, 0.62 } }
local HELP = {
    "Take turns making words on the board with your tiles, like a crossword.",
    "Every new word must join one already there. The first word crosses the star.",
    "Drag a tile to a square, or click a tile and then a square. Click a tile you've laid to take it back.",
    "Drag a tile onto one you just laid to swap them.",
    "Coloured squares double or triple a letter (2L, 3L) or the whole word (2W, 3W).",
    "Use all seven tiles in one go for 40 extra.",
    "It ends when the bag is empty and someone has no tiles left. Most points wins.",
}
local ERRORS = {
    line = "Tiles must be in one straight line.",
    gap = "No gaps: the tiles must join up.",
    star = "The first word must cross the star.",
    touch = "Your word must join one on the board.",
    short = "A word needs two letters or more.",
}

Games.Themes = Games.Themes or {}
Games.Themes.wordforge = Games.Themes.wordforge or { accent = { 1.00, 0.62, 0.30 }, head = { 0.10, 0.05, 0.03 } }

local win
local sound = Games.Sound("wordforge")
local function snd(name) sound.Play(name) end

-- FojjiCoreDB.wordforge = { tab = "play" | "daily", game = a saved game (see WF.Encode),
--     stats = { [level] = { played, won, best } },
--     daily = { day, game = saved game, done = final score }, dBest, streak, streakDay }
local function store()
    local s = FojjiCoreDB.wordforge
    if type(s) ~= "table" then s = {} FojjiCoreDB.wordforge = s end
    if type(s.stats) ~= "table" then s.stats = {} end
    for i = 1, #WF.FOES do
        if type(s.stats[i]) ~= "table" then s.stats[i] = { played = 0, won = 0 } end
    end
    return s
end

-- ---------------------------------------------------------------- the game on the table
local games = {}       -- games.play, games.daily
local tab = "play"
local game             -- the one on show (nil while picking an opponent)
local pend = {}        -- tiles laid but not played: { slot = rack place, idx = square, l = letter, b = blank }
local slots = {}       -- the rack as shown: slots[1..7] = a place on game.rack.me, or false for a gap
local sel              -- the rack slot picked by a click
local drag             -- a tile being carried
local swapping         -- { [rack place] = true } while choosing tiles to swap
local thinker, thinkT  -- the opponent (or the hint) working, and for how long
local thinkFor         -- "foe" | "hint"
local fly              -- the opponent's tiles being laid one by one
local hintAt           -- squares the hint lit
local lastEv           -- what the tiles laid so far would score
local message          -- a line for the note box until the next change: { text, colour }
local paintAll, paintSide, paintRack, paintBoard, refresh, showResult, showSetup, foeTurn

local function save()
    local st = store()
    local g = games.play
    if g then st.game = not g.over and WF.Encode(g) or nil end
    local d = games.daily
    if d then
        local was = type(st.daily) == "table" and st.daily.day == d.daily and st.daily or {}
        st.daily = { day = d.daily, game = WF.Encode(d), done = was.done }
    end
end
local function resetRack()
    for i = 1, RACK do slots[i] = false end
    if game then for i = 1, #game.rack.me do slots[i] = i end end
    for i = #pend, 1, -1 do pend[i] = nil end
    sel, swapping, lastEv, hintAt = nil, nil, nil, nil
end
local function myTurn() return game ~= nil and not game.over and game.turn == "me" and not fly and thinkFor ~= "foe" end
local function foe() return WF.FOES[game and game.level or 1] end

-- the tiles laid, as the rules want them
local function pendTiles()
    local t = {}
    for i, p in ipairs(pend) do t[i] = { idx = p.idx, l = p.l, b = p.b, slot = p.slot } end
    return t
end
local function pendAt(idx)
    for i, p in ipairs(pend) do if p.idx == idx then return p, i end end
end
local function slotOf(place)
    for s = 1, RACK do if slots[s] == place then return s end end
end
local function freeSlot()
    for s = 1, RACK do if not slots[s] then return s end end
end

-- ---------------------------------------------------------------- moves
local function recall(i)
    local p = table.remove(pend, i)
    if not p then return end
    local s = not slots[p.home] and p.home or freeSlot()
    if s then slots[s] = p.slot end
end
local function recallAll()
    for i = #pend, 1, -1 do recall(i) end
    sel, lastEv = nil, nil
end
-- lays the tile at rack slot s on square idx; a blank asks which letter first
local function lay(s, idx, letter)
    local g = game
    local place = slots[s]
    if not (g and place and myTurn()) or g.l[idx] ~= 0 or pendAt(idx) then return false end
    local l = g.rack.me[place]
    if l == 0 and not letter then
        win.askBlank(function(pick) lay(s, idx, pick) end)
        return false
    end
    pend[#pend + 1] = { slot = place, home = s, idx = idx, l = l == 0 and letter or l, b = l == 0 and true or nil }
    slots[s] = false
    sel = nil
    snd("arc-stone")
    refresh()
    return true
end

local function conclude()
    local g = game
    local st = store()
    if g.daily then
        local d = type(st.daily) == "table" and st.daily.day == g.daily and st.daily or { day = g.daily }
        d.done, d.game = g.score.me, WF.Encode(g)
        st.daily = d
        g.record = not st.dBest or g.score.me > st.dBest
        if g.record then st.dBest = g.score.me end
        st.streak = (st.streakDay == g.daily - 1) and (st.streak or 0) + 1 or 1
        st.streakDay = g.daily
        Games.Notify("wordforge-daily")
    else
        local s = st.stats[g.level]
        s.played = s.played + 1
        if g.over == "me" then s.won = s.won + 1 end
        g.record = s.best ~= nil and g.score.me > s.best
        if not s.best or g.score.me > s.best then s.best = g.score.me end
        if g.best and (not s.word or g.best[2] > (s.wordScore or 0)) then s.word, s.wordScore = g.best[1], g.best[2] end
        st.game = nil
        Games.Notify("wordforge")
    end
    snd((g.daily or g.over == "me") and "jewel-end" or g.over == "draw" and "jewel-match2" or "sb-lose")
end
-- after anyone's turn
local function afterTurn()
    local g = game
    resetRack()
    message = nil
    if g.over then
        conclude()
        paintAll()
        showResult()
        return
    end
    save()
    paintAll()
    if g.turn == "foe" then foeTurn() end
end

local function play()
    local g = game
    if not (g and myTurn()) then return false end
    if swapping then
        local list = {}
        for place in pairs(swapping) do list[#list + 1] = place end
        if #list == 0 then return false end
        if not WF.Swap(g, "me", list) then return false end
        snd("arc-paper")
        afterTurn()
        return true
    end
    if #pend == 0 then return false end
    local res = WF.Play(g, "me", pendTiles())
    if not res.ok then
        lastEv = res
        snd("jewel-bad")
        refresh()
        return false
    end
    snd(res.all and "jewel-special" or ("jewel-match" .. min(6, max(1, floor(res.score / 8)))))
    if win then win.popScore("me") end
    afterTurn()
    return true
end
local function pass()
    if not (game and myTurn()) then return false end
    recallAll()
    WF.Pass(game, "me")
    afterTurn()
    return true
end
local function shuffle()
    if not (game and not game.over) then return end
    local list = {}
    for s = 1, RACK do if slots[s] then list[#list + 1] = slots[s] end slots[s] = false end
    for i = #list, 2, -1 do
        local j = math.random(i)
        list[i], list[j] = list[j], list[i]
    end
    for i, place in ipairs(list) do slots[i] = place end
    sel = nil
    snd("arc-paper")
    paintRack()
end
local function toggleSwap()
    local g = game
    if not (g and myTurn()) or g.daily then return end
    if swapping then
        swapping = nil
    elseif #g.bag >= RACK then
        recallAll()
        swapping = {}
    else
        message = { "Too few tiles left in the bag to swap.", RED }
    end
    refresh()
end
local function lookUp(text)
    local w = tostring(text or ""):gsub("%A", ""):upper()
    if w == "" then return nil end
    local good = WF.IsWord(w)
    message = { Addon.Tr(good and "%s is a word." or "%s is not a word."):format(w), good and GREEN or RED }
    if win then paintSide() end
    return good
end

-- ---------------------------------------------------------------- the opponent, and the hint
local function stopThinking()
    thinker, thinkFor, thinkT = nil, nil, nil
    if win then win.decided = nil end
end
function foeTurn()
    local g = game
    if not (g and not g.over and g.turn == "foe" and win and win:IsVisible()) then return end
    thinker, thinkFor, thinkT = WF.Thinker(g, "foe", g.level, 350), "foe", 0
    paintSide()
    win.loop:Start()
end
local function foeActs(d)
    local g = game
    stopThinking()
    if d.kind == "play" then
        local res = WF.Play(g, "foe", d.tiles)
        if res.ok then
            if not Games.Motion() then
                snd("jewel-match" .. min(6, max(1, floor(res.score / 8))))
                afterTurn()
                return
            end
            fly = { tiles = d.tiles, k = 0, t = 0.2, score = res.score }
            paintAll()
            return
        end
        WF.Pass(g, "foe") -- can't happen; never leave the game stuck if it does
    elseif d.kind == "swap" then
        if not WF.Swap(g, "foe", d.slots) then WF.Pass(g, "foe") end
        snd("arc-paper")
    else
        WF.Pass(g, "foe")
    end
    afterTurn()
end
local function hint()
    local g = game
    if not (g and myTurn()) or thinker or g.hints <= 0 then return false end
    recallAll()
    swapping = nil
    thinker, thinkFor, thinkT = WF.Thinker(g, "me", "best", 350), "hint", 0
    refresh()
    win.loop:Start()
    return true
end
local function hintFound(d)
    local g = game
    stopThinking()
    if d.kind ~= "play" then
        message = { (g.daily or #g.bag < RACK) and "No word fits." or "No word fits. Try Swap.", RED }
    else
        g.hints = g.hints - 1
        hintAt = {}
        for _, t in ipairs(d.tiles) do hintAt[#hintAt + 1] = t.idx end
        message = { Addon.Tr("A %d-letter word fits here for %d."):format(#d.word, d.score), GOLD }
        snd("jewel-match1")
        save()
    end
    refresh()
end

-- ---------------------------------------------------------------- starting and leaving
local function begin(level)
    recallAll()
    stopThinking()
    fly = nil
    games.play = WF.New(level, floor(math.random() * 2000000000) + 1)
    game = games.play
    store().level = level
    resetRack()
    message = nil
    save()
    if win then
        win.setup:Hide()
        win.card:Close()
        paintAll()
        snd("arc-paper")
        if game.turn == "foe" then foeTurn() end
    end
    Games.Notify("wordforge")
end
local function canEnd() return tab == "play" and game ~= nil and not game.over and game.n > 0 end
local function endGame()
    if not canEnd() then return end
    stopThinking()
    fly, drag = nil, nil
    games.play, game = nil, nil
    store().game = nil
    resetRack()
    if win then win.held:Hide() win.landing:Hide() showSetup() end
    Games.Notify("wordforge")
end
local function ensure(mode)
    local st = store()
    if mode == "daily" then
        local day = Games.Today()
        local g = games.daily
        if not g or g.daily ~= day then
            local d = st.daily
            g = type(d) == "table" and d.day == day and WF.Decode(d.game) or nil
            if g and g.daily ~= day then g = nil end
            if not g then
                g = WF.New(1, WF.DailySeed(day), day)
                g.hints = 0 -- everyone gets the same tiles and no help
            end
            if type(d) == "table" and d.day == day and d.done then g.over = "done" end
            games.daily = g
        end
    elseif not games.play and st.game then
        games.play = WF.Decode(st.game)
        if not games.play or games.play.daily then games.play, st.game = nil, nil end
    end
end

-- ---------------------------------------------------------------- drawing
local function ppuOf(frame)
    local _, h
    if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
    h = tonumber(h) or 768
    local scale = frame and frame.GetEffectiveScale and tonumber(frame:GetEffectiveScale()) or 1
    if h <= 0 or scale <= 0 then return 1 end
    return scale * h / 768
end
local function crisp(t)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(true) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    return t
end
-- A tile: three flat rectangles make the bevel, so it is sharp at any size; the letter is text.
local function newTile(parent, level)
    local f = CreateFrame("Frame", nil, parent)
    if level then f:SetFrameLevel(parent:GetFrameLevel() + level) end
    f.dark = crisp(f:CreateTexture(nil, "ARTWORK", nil, 1))
    f.light = crisp(f:CreateTexture(nil, "ARTWORK", nil, 2))
    f.face = crisp(f:CreateTexture(nil, "ARTWORK", nil, 3))
    f.letter = Kit.Text(f, 17, INK, "CENTER")
    f.letter:SetShadowColor(0, 0, 0, 0)
    f.value = Kit.Text(f, 11, INK, "RIGHT")
    f.value:SetShadowColor(0, 0, 0, 0)
    -- px: the tile's side in screen pixels; u: one pixel in units
    function f:Shape(px, u)
        if self.px == px and self.u == u then return end
        self.px, self.u = px, u
        local e = max(1, floor(px / 16))
        self:SetSize(px * u, px * u)
        self.dark:SetAllPoints()
        self.light:ClearAllPoints()
        self.light:SetPoint("TOPLEFT")
        self.light:SetSize((px - e) * u, (px - e) * u)
        self.face:ClearAllPoints()
        self.face:SetPoint("TOPLEFT", e * u, -e * u)
        self.face:SetSize((px - 2 * e) * u, (px - 2 * e) * u)
        local big = px * u >= 36
        Kit.SetFont(self.letter, big and 22 or 17)
        self.letter:ClearAllPoints()
        self.letter:SetPoint("CENTER", big and -2 or -2, big and 1 or 1)
        self.value:ClearAllPoints()
        self.value:SetPoint("BOTTOMRIGHT", -(e + 1) * u, (e + 1) * u)
    end
    -- l: the letter; blank: a blank tile; tone: nil | "new" | "last" | "bad" | "good" | "pick"
    function f:Set(l, blank, tone)
        local key = l * 100 + (blank and 50 or 0)
        if self.key ~= key then
            self.key = key
            self.letter:SetText(l > 0 and char(64 + l) or "")
            self.value:SetText((blank or l == 0) and "" or VAL[l])
            local ink = blank and INK_BLANK or INK
            self.letter:SetTextColor(ink[1], ink[2], ink[3])
        end
        if self.tone ~= (tone or "") then
            self.tone = tone or ""
            local face = TONE_FACE[tone or ""] or FACE
            local edge = tone == "last" and GOLD or tone == "bad" and RED or tone == "good" and GREEN or tone == "pick" and EMBER or nil
            self.face:SetColorTexture(face[1], face[2], face[3], 1)
            if edge then
                self.light:SetColorTexture(edge[1], edge[2], edge[3], 1)
                self.dark:SetColorTexture(edge[1] * 0.8, edge[2] * 0.8, edge[3] * 0.8, 1)
            else
                self.light:SetColorTexture(LIGHT[1], LIGHT[2], LIGHT[3], 1)
                self.dark:SetColorTexture(DARK[1], DARK[2], DARK[3], 1)
            end
        end
        self:Show()
    end
    f:Hide()
    return f
end

local function metrics()
    local f = win
    local ppu = ppuOf(f.board)
    f.ppu, f.u = ppu, 1 / ppu
    f.cell = max(8, floor(CELL * ppu))
    f.tile = max(10, floor(TILE * ppu))
    return f.u, f.cell
end
local function cellXY(idx)
    local f = win
    return (((idx - 1) % SIZE) * f.cell + 1) * f.u, (floor((idx - 1) / SIZE) * f.cell + 1) * f.u
end
local function rackX(s)
    local f = win
    local pitch = f.tile + 4
    local x0 = floor((SIZE * f.cell + 1 - (RACK * pitch - 4)) / 2)
    return (x0 + (s - 1) * pitch) * f.u
end

-- the squares themselves: laid out once per size
local function arrange()
    local f = win
    local u, cell = metrics()
    local key = floor(f.ppu * 4096 + 0.5)
    if f.shape == key then return end
    f.shape = key
    local span = (SIZE * cell + 1) * u
    f.back:ClearAllPoints()
    f.back:SetPoint("TOPLEFT")
    f.back:SetSize(span, span)
    for idx = 1, CELLS do
        local t = f.squares[idx]
        local x, y = cellXY(idx)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", f.board, "TOPLEFT", x, -y)
        t:SetSize((cell - 1) * u, (cell - 1) * u)
        local lab = f.labels[idx]
        if lab then
            lab:ClearAllPoints()
            lab:SetPoint("CENTER", t, "CENTER", 0, 0)
        end
    end
    f.star:ClearAllPoints()
    f.star:SetPoint("CENTER", f.squares[CENTRE], "CENTER", 0, 0)
    f.star:SetSize(floor(cell * .76) * u, floor(cell * .76) * u)
    for s = 1, RACK do
        local slot = f.sockets[s]
        slot:ClearAllPoints()
        slot:SetPoint("TOPLEFT", f.rack, "TOPLEFT", rackX(s), 0)
        slot:SetSize(f.tile * u, f.tile * u)
    end
    for _, t in pairs(f.tiles) do t.px = nil end
    for s = 1, RACK do f.rackTiles[s].px = nil end
end

local function settleTrade(f)
    if not f.returning then return end
    f.returning:Show()
    f.returning = nil
    f.held:Hide()
end
local function slideTrade(f, dt)
    if not f.returning then return false end
    local left = f.travel - dt
    if left <= 0 or f.paused or not Games.Motion() then settleTrade(f) return false end
    f.travel = left
    local k = (left / .17)^2
    local x = f.endX + (f.startX - f.endX) * k
    local y = f.endY + (f.startY - f.endY) * k
    f.held:ClearAllPoints()
    f.held:SetPoint("TOPLEFT", f.board, "TOPLEFT", x, -y)
    return true
end
local shown = {} -- how many of the flying tiles have landed, by square
function paintBoard()
    local f, g = win, game
    if not f then return end
    settleTrade(f)
    arrange()
    local u, cell = f.u, f.cell
    for k in pairs(shown) do shown[k] = nil end
    if fly then for i, t in ipairs(fly.tiles) do shown[t.idx] = i end end
    local bad = lastEv and not lastEv.ok
    local fault = bad and lastEv.fault
    local gaps = bad and lastEv.gaps
    local opening = g and g.l[CENTRE] == 0 and not g.over and g.turn == "me"
    f.across:SetShown(not not opening)
    f.down:SetShown(not not opening)
    local marks = f.gapMarks
    for i = 1, max(#marks, gaps and #gaps or 0) do
        local mark = marks[i]
        if gaps and gaps[i] then
            if not mark then
                mark = crisp(f.over:CreateTexture(nil, "OVERLAY"))
                mark:SetColorTexture(RED[1], RED[2], RED[3], 1)
                marks[i] = mark
            end
            mark:ClearAllPoints()
            mark:SetPoint("BOTTOM", f.squares[gaps[i]], "BOTTOM", 0, 2 * u)
            mark:SetSize(cell * u * .64, 3 * u)
            mark:Show()
        else mark:Hide() end
    end
    for idx = 1, CELLS do
        local l, blank, tone = 0, false, nil
        if g then
            l, blank = g.l[idx], g.bl[idx]
            if l ~= 0 and shown[idx] then
                if shown[idx] > fly.k then l = 0 else tone = "last" end
            elseif l ~= 0 then
                for _, at in ipairs(g.last) do if at == idx then tone = "last" break end end
            else
                local p = pendAt(idx)
                if p and not (drag and drag.moving and drag.pend == p) then
                    l, blank = p.l, p.b
                    if not lastEv or fault or gaps or lastEv.err == "short" then tone = "new"
                    else tone = bad and "bad" or "good" end
                end
            end
        end
        local t = f.tiles[idx]
        if l ~= 0 then
            if not t then
                t = newTile(f.board, 2)
                f.tiles[idx] = t
            end
            if not t.px then
                local x, y = cellXY(idx)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", f.board, "TOPLEFT", x, -y)
            end
            t:Shape(cell - 1, u)
            t:Set(l, blank, fault and fault[idx] and "bad" or tone)
        elseif t then
            t:Hide()
        end
        local lab = f.labels[idx]
        if lab then lab:SetShown(l == 0) end
        if idx == CENTRE then f.star:SetShown(l == 0) end
    end
    -- the squares a hint pointed at
    local n = hintAt and #hintAt or 0
    for i = 1, max(n, #f.hints) do
        local h = f.hints[i]
        if i <= n then
            if not h then
                h = crisp(f.over:CreateTexture(nil, "OVERLAY"))
                h:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
                h.anim = h:CreateAnimationGroup()
                h.anim:SetLooping("BOUNCE")
                local a = h.anim:CreateAnimation("Alpha")
                a:SetFromAlpha(0.15)
                a:SetToAlpha(0.55)
                a:SetDuration(0.6)
                f.hints[i] = h
            end
            local x, y = cellXY(hintAt[i])
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", f.board, "TOPLEFT", x, -y)
            h:SetSize((cell - 1) * u, (cell - 1) * u)
            h:SetAlpha(0.4)
            h:Show()
            if not Games.Motion() then h.anim:Stop() elseif not h.anim:IsPlaying() then h.anim:Play() end
        elseif h then
            h.anim:Stop()
            h:Hide()
        end
    end
end
function paintRack()
    local f, g = win, game
    if not f then return end
    arrange()
    f.shelf:SetShown(g ~= nil)
    for s = 1, RACK do
        local t = f.rackTiles[s]
        local place = g and slots[s]
        f.sockets[s]:SetShown(g ~= nil and (not place or (drag and drag.moving and drag.slot == s)) or false)
        local l = place and g.rack.me[place]
        if l and not (drag and drag.moving and drag.slot == s) then
            if not t.px then
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", f.rack, "TOPLEFT", rackX(s), 0)
            end
            t:Shape(f.tile, f.u)
            t:Set(l, l == 0, (swapping and swapping[place] and "bad") or (sel == s and "pick") or nil)
        else
            t:Hide()
        end
    end
end

local function logLine(line)
    local who, what, n = line:match("^(.-)|(.-)|(%-?%d+)$")
    if not who then return line end
    if who ~= "You" then who = foe().short else who = Addon.Tr(who) end
    if what == "pass" then return Addon.Tr("%s passed"):format(who) end
    if what == "swap" then return Addon.Tr("%s swapped %s"):format(who, n) end
    return who .. "  " .. what .. "  " .. n
end
function paintSide()
    local f, g = win, game
    if not (f and g) then return end
    local st = store()
    local mine = myTurn()
    local daily = g.daily ~= nil
    -- the two score plates
    f.me.name:SetText("You")
    f.me.score:SetText(g.score.me)
    f.me:SetEdge(GOLD[1], GOLD[2], GOLD[3], (not g.over and g.turn == "me" and not fly) and 1 or 0.15)
    for i, pip in ipairs(f.turns) do
        pip:SetShown(daily)
        if daily then pip:SetAlpha(i <= WF.DAILY_TURNS - g.n and .9 or .18) end
    end
    if daily then
        f.them.name:SetText("Turns left")
        f.them.score:SetText(max(0, WF.DAILY_TURNS - g.n))
        f.them:SetEdge(GOLD[1], GOLD[2], GOLD[3], 0.15)
    else
        f.them.name:SetText(foe().name)
        f.them.score:SetText(fly and (g.score.foe - fly.score) or g.score.foe)
        f.them:SetEdge(GOLD[1], GOLD[2], GOLD[3], (not g.over and (g.turn == "foe" or fly)) and 1 or 0.15)
    end
    f.bag:SetText(Addon.Tr("Tiles in the bag: %d"):format(#g.bag))
    -- the note box: what your tiles would score, what is wrong, or what to do
    local big, small, col = "", "", C.white
    local ev = lastEv
    if g.over then
        big, col = daily and "Finished" or g.over == "me" and "You won" or g.over == "foe" and Addon.Tr("%s won"):format(foe().short) or "A draw", GOLD
        small = daily and ("Next one in " .. (Games.NextIn()) .. ".") or ""
    elseif thinkFor == "foe" or fly then
        big, col = foe().short .. (fly and " plays" or " is thinking..."), SOFT
    elseif thinkFor == "hint" then
        big, col = "Looking...", SOFT
    elseif swapping then
        local n = 0
        for _ in pairs(swapping) do n = n + 1 end
        big = n == 0 and "Swap tiles" or ("Swap " .. n)
        small = "Click the tiles to put back, then Swap."
    elseif message then
        big, col = message[1], message[2] or C.white
    elseif ev and ev.ok then
        big, col = ev.words[1][1] .. "  +" .. ev.score, GREEN
        local parts = {}
        for i = 2, #ev.words do parts[#parts + 1] = Addon.Tr("also %s"):format(ev.words[i][1]) end
        for kind = 1, 4 do if ev.bonus[kind] then parts[#parts + 1] = WF.BONUS_NAME[kind] end end
        if ev.all then parts[#parts + 1] = "+40 for all seven" end
        small = table.concat(parts, "  ·  ")
    elseif ev and ev.err == "word" then
        big, col = Addon.Tr("Not a word: %s"):format(ev.bad), RED
    elseif ev and ERRORS[ev.err] then
        big, col = ERRORS[ev.err], RED
    else
        local empty = true
        for i = 1, CELLS do if g.l[i] ~= 0 then empty = false break end end
        big = empty and "Your first word must cross the star." or "Your turn. Lay tiles to make a word."
        small = "Drag a tile to the board, or click it and then a square."
        col = SOFT
    end
    f.note:SetText(big)
    f.note:SetTextColor(col[1], col[2], col[3])
    f.noteSmall:SetText(small)
    -- what happened lately
    local n = #g.log
    for i = 1, 5 do
        local line = g.log[n > 5 and n - 5 + i or i]
        f.logs[i]:SetText(line and logLine(line) or "")
    end
    -- buttons
    local idle = mine and not thinker
    local ended = g.over and not fly
    f.play:SetLabel(ended and "Results" or swapping and "Swap" or "Play")
    local nSwap = 0
    if swapping then for _ in pairs(swapping) do nSwap = nSwap + 1 end end
    f.play:SetEnabled(ended or (idle and ((swapping and nSwap > 0) or (not swapping and ev ~= nil and ev.ok))))
    f.recall:SetEnabled(idle and #pend > 0)
    f.shuffle:SetEnabled(not g.over)
    f.swap:SetLabel(swapping and "Cancel" or "Swap")
    f.swap:SetEnabled(idle and not daily and (swapping ~= nil or #g.bag >= RACK))
    f.pass:SetEnabled(idle and not swapping)
    f.hint:SetLabel(Addon.Tr("Hint (%d)"):format(g.hints))
    f.hint:SetEnabled(idle and not swapping and g.hints > 0)
end
function paintAll()
    if not win then return end
    paintBoard()
    paintRack()
    paintSide()
end
-- after the tiles you have laid change
function refresh()
    lastEv = (#pend > 0 and game) and WF.Evaluate(game, pendTiles()) or nil
    if #pend > 0 then message, hintAt = nil, nil end
    paintAll()
end

function showResult()
    local f, g = win, game
    if not (f and g and g.over) then return end
    local st = store()
    local lines, buttons = {}, nil
    if g.daily then
        local streak = (st.streakDay and st.streakDay >= Games.Today() - 1) and st.streak or 0
        lines[1] = g.best and Addon.Tr("Best word: %s for %s"):format(g.best[1], tostring(g.best[2])) or "No words today."
        lines[2] = Addon.Tr("Daily streak %d  ·  your best ever %d"):format(streak, st.dBest or g.score.me)
        lines[3] = "Next one in " .. (Games.NextIn()) .. "."
        buttons = { { Addon.TrAs("Look", "board") }, { "Free play", function() f.tabs:Select("play") end } }
        f.card:Open({ title = "Today's forge is done", tone = "win", big = g.score.me, lines = lines, best = g.record and "New best!" or nil, buttons = buttons })
        return
    end
    local s = st.stats[g.level]
    local e = g.endNote
    if e and e.who then
        lines[1] = e.who == "me" and Addon.Tr("You went out: +%d from the tiles left."):format(e.value) or Addon.Tr("%s went out: +%d from the tiles left."):format(foe().short, e.value)
    else
        lines[1] = "Nobody could move. Tiles left count against you."
    end
    if g.best then lines[#lines + 1] = Addon.Tr("Your best word: %s for %s"):format(g.best[1], tostring(g.best[2])) end
    lines[#lines + 1] = Addon.Tr("Won %d of %d against %s  ·  best %d"):format(s.won, s.played, foe().short, s.best or g.score.me)
    f.card:Open({
        title = g.over == "me" and "You win!" or g.over == "foe" and Addon.Tr("%s wins"):format(foe().short) or "A draw",
        tone = g.over == "foe" and "lose" or "win", big = g.score.me .. " - " .. g.score.foe,
        lines = lines, best = g.record and "New best!" or nil,
        buttons = {
            { Addon.TrAs("Look", "board") },
            { "Opponent", function() games.play, game = nil, nil showSetup() end },
            { "Rematch", function() begin(g.level) end },
        },
    })
end
function showSetup()
    local f = win
    if not f then return end
    local st = store()
    for i, row in ipairs(f.setup.rows) do
        local s = st.stats[i]
        row.record:SetText(s.played > 0 and Addon.Tr("Won %d of %d  ·  best %d"):format(s.won, s.played, s.best or 0) or "Not played yet")
    end
    f.card:Close()
    f.setup:Show()
    for _, pip in ipairs(f.turns) do pip:Hide() end
    resetRack()
    paintBoard()
    paintRack()
    f.play:SetLabel("Play")
    f.note:SetText("Pick an opponent.")
    f.note:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    f.noteSmall:SetText("")
    f.bag:SetText("")
    f.me.score:SetText("")
    f.them.score:SetText("")
    f.them.name:SetText("Opponent")
    for i = 1, 5 do f.logs[i]:SetText("") end
    for _, b in ipairs({ f.play, f.recall, f.shuffle, f.swap, f.pass, f.hint }) do b:SetEnabled(false) end
end

local function choose(mode)
    local f = win
    if fly and game and game.over then conclude() end
    if game then recallAll() save() end
    stopThinking()
    fly, drag = nil, nil
    f.held:Hide() f.landing:Hide()
    tab = mode
    store().tab = mode
    if f.paused then f:Resume(true) end
    f.card:Close()
    f.picker:Hide()
    ensure(mode)
    game = games[mode]
    resetRack()
    message = nil
    if game then
        f.setup:Hide()
        paintAll()
        if game.over then
            if mode == "daily" then showResult() end
        elseif game.turn == "foe" then
            foeTurn()
        end
    else
        showSetup()
    end
end

-- ---------------------------------------------------------------- the mouse
local function cursorIn(frame)
    local scale = frame:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local left, top = frame:GetLeft(), frame:GetTop()
    if not (left and top) then return nil end
    return cx / scale - left, top - cy / scale
end
local function cellAt()
    local f = win
    local x, y = cursorIn(f.board)
    if not x then return nil end
    local c, r = floor(x / f.u / f.cell) + 1, floor(y / f.u / f.cell) + 1
    if c < 1 or r < 1 or c > SIZE or r > SIZE then return nil end
    return (r - 1) * SIZE + c
end
local function slotAt()
    local f = win
    local x, y = cursorIn(f.rack)
    if not x or y < -6 or y > f.tile * f.u + 6 then return nil end
    local pitch = (f.tile + 4) * f.u
    local s = floor((x - rackX(1) + 2 * f.u) / pitch) + 1
    if s < 1 or s > RACK then return nil end
    return s
end
local function pickUp(d)
    settleTrade(win)
    drag = d
    d.x0, d.y0 = GetCursorPosition()
    win.loop:Start()
end
local function exchanged(idx, other)
    sel = nil
    snd("arc-stone")
    refresh()
    local good = lastEv and lastEv.ok
    Games.Glint(win.tiles[idx], good and "mint" or "gold", 26, good, true)
    Games.Pop(win.tiles[idx], 1.12, .17)
    if other and Games.Motion() then
        local p = pendAt(other)
        win.returning, win.travel = win.tiles[other], .17
        win.startX, win.startY = cellXY(idx)
        win.endX, win.endY = cellXY(other)
        win.returning:Hide()
        win.held:Shape(win.cell - 1, win.u)
        win.held:Set(p.l, p.b, "pick")
        slideTrade(win, 0)
        win.loop:Start()
    end
end
local function replace(s, target, letter)
    local place = slots[s]
    if not (place and myTurn()) or thinker or swapping or win.paused or pendAt(target.idx) ~= target then return end
    local l = game.rack.me[place]
    if l == 0 and not letter then
        win.askBlank(function(pick)
            if slots[s] == place then replace(s, target, pick) end
        end)
        return
    end
    local home = not slots[target.home] and target.home or s
    slots[s] = false
    slots[home] = target.slot
    target.slot, target.home = place, s
    target.l, target.b = l == 0 and letter or l, l == 0 and true or nil
    exchanged(target.idx)
end
local function boardDown(button)
    local g = game
    if not (g and myTurn()) or thinker or swapping or win.paused then return end
    local idx = cellAt()
    if not idx then return end
    local p, i = pendAt(idx)
    if p then
        if button == "RightButton" then recall(i) snd("arc-stone") refresh() return end
        if sel and slots[sel] then replace(sel, p) return end
        pickUp({ pend = p, l = p.l, b = p.b })
    elseif button == "RightButton" then
        sel = nil
        paintRack()
    elseif sel and g.l[idx] == 0 then
        lay(sel, idx)
    end
end
local function rackDown()
    local g = game
    if not (g and not g.over) or win.paused then return end
    local s = slotAt()
    if not (s and slots[s]) then return end
    if swapping then
        if not myTurn() then return end
        local place = slots[s]
        swapping[place] = not swapping[place] or nil
        snd("arc-stone")
        paintRack()
        paintSide()
        return
    end
    local l = g.rack.me[slots[s]]
    pickUp({ slot = s, l = l, b = l == 0 })
end
-- Score the proposed landing only on crossing a square. Never mutate the
-- pending move, spend a hint or consult the opponent's search.
local function landing(f, d)
    local idx = cellAt()
    if idx == d.aim then return end
    d.aim = idx
    local tag = f.landing
    tag:Hide()
    if d.offer then d.offer=nil paintSide() end
    if not idx or not myTurn() or thinker or game.l[idx] ~= 0 then return end
    local target, at = pendAt(idx)
    if target and target == d.pend then return end
    local score, word
    if d.l ~= 0 then
        local tiles = pendTiles()
        if d.pend then
            local _, i = pendAt(d.pend.idx)
            if not i then return end
            if at then tiles[at].idx = d.pend.idx end
            tiles[i].idx = idx
        elseif at then
            tiles[at] = {idx = idx, l = d.l}
        else
            tiles[#tiles+1] = {idx = idx, l = d.l}
        end
        local ev = WF.Evaluate(game, tiles)
        if ev.ok then score, word = ev.score, ev.words[1][1] end
    end
    local bonus = SQUARE_TEXT[BONUS[idx]]
    if not score and not bonus then return end
    local colour = score and GREEN or GOLD
    if word then
        bonus = word
        d.offer = true
        f.note:SetText(word .. "  +" .. score)
        f.note:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
        f.noteSmall:SetText("Release to place the tile.")
    end
    tag.txt:SetText((bonus and bonus .. (score and "   " or "") or "") .. (score and "+" .. score or ""))
    tag.txt:SetTextColor(colour[1], colour[2], colour[3])
    local x, y = cellXY(idx)
    local half = max(27, (tag.txt:GetStringWidth() or 52) * .5 + 9)
    tag:SetWidth(half*2)
    local cx = max(half, min(SIZE * f.cell * f.u - half, x + f.cell * f.u / 2))
    tag:ClearAllPoints()
    if idx <= SIZE then
        tag:SetPoint("TOP", f.board, "TOPLEFT", cx, -y - f.tile * f.u - 5)
    else
        tag:SetPoint("BOTTOM", f.board, "TOPLEFT", cx, -y + (f.tile-f.cell) * f.u + 6)
    end
    tag:Show()
end
local function drop()
    local d, g = drag, game
    drag = nil
    if not (d and g) then return end
    win.held:Hide()
    win.landing:Hide()
    if not d.moving then
        -- a click: a rack tile is picked (then click a square); a laid tile comes back
        if d.slot then
            sel = sel ~= d.slot and d.slot or nil
            paintRack()
        elseif d.pend then
            local _, i = pendAt(d.pend.idx)
            if i then recall(i) end
            snd("arc-stone")
            refresh()
        end
        return
    end
    local idx, s = cellAt(), slotAt()
    if idx and g.l[idx] == 0 and myTurn() and not thinker and not swapping and not win.paused then
        local target = pendAt(idx)
        if target and target ~= d.pend then
            if d.slot then
                refresh()
                replace(d.slot, target)
            else
                target.idx, d.pend.idx = d.pend.idx, idx
                exchanged(idx, target.idx)
            end
            return
        elseif d.slot then
            if lay(d.slot, idx) then return end
        else
            d.pend.idx = idx
            snd("arc-stone")
        end
    elseif s then
        if d.slot then
            slots[d.slot], slots[s] = slots[s], slots[d.slot]
        else
            local _, i = pendAt(d.pend.idx)
            local place = d.pend.slot
            table.remove(pend, i)
            if slots[s] then
                local free = freeSlot()
                slots[free], slots[s] = slots[s], place
            else
                slots[s] = place
            end
        end
        snd("arc-stone")
    end
    refresh()
end

local function step(dt, loop)
    local f = win
    local busy = false
    if drag then
        local cx, cy = GetCursorPosition()
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            drop()
        else
            if not drag.moving and (abs(cx - drag.x0) > 4 or abs(cy - drag.y0) > 4) then
                drag.moving = true
                f.held:Shape(f.tile, f.u)
                f.held:Set(drag.l, drag.b, "pick")
                paintBoard()
                paintRack()
            end
            if drag.moving then
                landing(f, drag)
                local x, y = cursorIn(f)
                if x then
                    local half = f.tile * f.u / 2
                    f.held:ClearAllPoints()
                    f.held:SetPoint("TOPLEFT", f, "TOPLEFT", floor((x - half) * f.ppu + 0.5) * f.u, -floor((y - half) * f.ppu + 0.5) * f.u)
                end
            end
            busy = true
        end
    end
    if slideTrade(f, dt) then busy = true end
    if thinker and not f.paused then
        thinkT = thinkT + dt
        if not f.decided then
            -- a few milliseconds of thought a frame, never more
            local t0 = debugprofilestop and debugprofilestop() or 0
            for _ = 1, 24 do
                local d = thinker()
                if d then f.decided = d break end
                if debugprofilestop and debugprofilestop() - t0 > 3 then break end
            end
        end
        -- a moment's pause even when the answer comes at once, so a move never just appears
        if f.decided and thinkT >= (thinkFor == "foe" and 0.7 or 0.2) then
            local d = f.decided
            f.decided = nil
            if thinkFor == "foe" then foeActs(d) else hintFound(d) end
        end
        busy = true
    end
    if fly then
        fly.t = fly.t - dt
        if fly.t <= 0 then
            if fly.k < #fly.tiles then
                fly.k = fly.k + 1
                fly.t = 0.14
                snd("arc-stone")
                paintBoard()
            else
                local sc = fly.score
                fly = nil
                snd("jewel-match" .. min(6, max(1, floor(sc / 8))))
                f.popScore("foe")
                afterTurn()
            end
        end
        busy = true
    end
    if not busy then loop:Stop() end
end

-- ---------------------------------------------------------------- the window
local function buildSide(f, board)
    -- the side: scores, the bag, the note box, what happened, the buttons
    local side = CreateFrame("Frame", nil, f)
    side:SetPoint("TOPLEFT", board, "TOPRIGHT", 10, 0)
    side:SetSize(SIDE, H - TOP - 12)
    Games.Panel(side, "dark")
    f.side = side
    local function plate(y)
        local p = Games.Chip(side, SIDE - 16, 40)
        p:SetPoint("TOPLEFT", 8, -y)
        p.text:Hide()
        p.name = Kit.Text(p, 11, SOFT, "LEFT")
        p.name:SetPoint("LEFT", 8, 0)
        p.name:SetPoint("RIGHT", -52, 0)
        p.score = Kit.Text(p, 20, C.white, "RIGHT")
        p.score:SetPoint("RIGHT", -8, 0)
        return p
    end
    f.me, f.them = plate(8), plate(52)
    f.turns = {}
    local step = (SIDE - 32) / WF.DAILY_TURNS
    for i = 1, WF.DAILY_TURNS do
        local pip = f.them:CreateTexture(nil, "ARTWORK")
        pip:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        pip:SetPoint("BOTTOMLEFT", 8 + (i - 1) * step, 3)
        pip:SetSize(step - 3, 3)
        pip:Hide()
        f.turns[i] = pip
    end
    function f.popScore(who)
        local score = (who == "me" and f.me or f.them).score
        Games.Pop(score, 1.15, 0.18)
        Games.Glint(score, who == "me" and "mint" or "sky", 40, true)
    end
    f.bag = Kit.Text(side, 11, SOFT, "LEFT")
    f.bag:SetPoint("TOPLEFT", 10, -100)
    local box = CreateFrame("Frame", nil, side)
    box:SetPoint("TOPLEFT", 8, -118)
    box:SetSize(SIDE - 16, 84)
    Games.Panel(box, "raised")
    f.note = Kit.Text(box, 13, C.white, "LEFT")
    f.note:SetPoint("TOPLEFT", 8, -8)
    f.note:SetWidth(SIDE - 32)
    f.note:SetWordWrap(true)
    f.noteSmall = Kit.Text(box, 11, SOFT, "LEFT")
    f.noteSmall:SetPoint("TOPLEFT", f.note, "BOTTOMLEFT", 0, -4)
    f.noteSmall:SetWidth(SIDE - 32)
    f.noteSmall:SetWordWrap(true)

    local bw = (SIDE - 16 - 6) / 2
    f.play = Kit.Button(side, "Play", SIDE - 16, 30, function()
        if game and game.over and not fly then showResult() else play() end
    end, "primary")
    f.play:SetPoint("TOPLEFT", 8, -208)
    f.recall = Kit.Button(side, "Recall", bw, 26, function() recallAll() snd("arc-stone") refresh() end)
    f.recall:SetPoint("TOPLEFT", 8, -244)
    f.recall.tip, f.recall.tipBody = "Recall", "Take back the tiles you've laid this turn."
    f.shuffle = Kit.Button(side, "Shuffle", bw, 26, function() shuffle() end)
    f.shuffle:SetPoint("LEFT", f.recall, "RIGHT", 6, 0)
    f.swap = Kit.Button(side, "Swap", bw, 26, function() toggleSwap() end)
    f.swap:SetPoint("TOPLEFT", 8, -276)
    f.swap.tip, f.swap.tipBody = "Swap", "Trade tiles for new ones. It uses your turn."
    f.pass = Kit.Button(side, "Pass", bw, 26, function()
        if game and myTurn() then Kit.Confirm("Pass your turn?", function() pass() end) end
    end)
    f.pass:SetPoint("LEFT", f.swap, "RIGHT", 6, 0)
    f.hint = Kit.Button(side, "Hint (3)", bw, 26, function() hint() end)
    f.hint:SetPoint("TOPLEFT", 8, -308)
    f.hint.tip, f.hint.tipBody = "Hint", "Shows where your best word goes. Three a game."
    f.look = Kit.Input(side, bw, 26, "Look up", nil, function(self, text)
        lookUp(text)
        self:SetText("")
    end)
    f.look:SetPoint("LEFT", f.hint, "RIGHT", 6, 0)
    f.look:SetMaxLetters(15)
    f.look:SetScript("OnEnter", function(self) Kit.Tip(self, "Look up a word", "Type a word and press Enter to see if it counts.") end)
    f.look:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    f.logs = {}
    for i = 1, 5 do
        local l = Kit.Text(side, 11, SOFT, "LEFT")
        l:SetPoint("TOPLEFT", 10, -(344 + (i - 1) * 15))
        l:SetPoint("RIGHT", -8, 0)
        f.logs[i] = l
    end
    -- what the coloured squares do, always in view
    local names = { "Double letter", "Triple letter", "Double word", "Triple word" }
    for kind = 1, 4 do
        local sw = side:CreateTexture(nil, "ARTWORK")
        sw:SetColorTexture(SQUARE[kind][1], SQUARE[kind][2], SQUARE[kind][3], 1)
        sw:SetSize(12, 12)
        sw:SetPoint("BOTTOMLEFT", 10, 10 + (4 - kind) * 16)
        local l = Kit.Text(side, 11, SOFT, "LEFT")
        l:SetPoint("LEFT", sw, "RIGHT", 6, 0)
        l:SetText(SQUARE_TEXT[kind] .. "  " .. Addon.Tr(names[kind]))
    end
end

local function buildOverlays(f, board)
    -- picking an opponent
    local setup = CreateFrame("Frame", nil, board)
    setup:SetAllPoints()
    setup:SetFrameLevel(board:GetFrameLevel() + 12)
    setup:EnableMouse(true)
    local veil = setup:CreateTexture(nil, "BACKGROUND")
    veil:SetAllPoints()
    veil:SetColorTexture(.035, .019, .012, .81)
    local cover = setup:CreateTexture(nil, "ARTWORK")
    cover:SetTexture(MEDIA .. "cover-wordforge", nil, nil, "TRILINEAR")
    cover:SetPoint("TOPLEFT", f.me)
    cover:SetPoint("BOTTOMRIGHT", f.them)
    local title = Kit.Text(setup, 22, C.white, "CENTER")
    title:SetPoint("TOP", 0, -55)
    title:SetText("Pick an opponent")
    local sub = Kit.Text(setup, 12, SOFT, "CENTER")
    sub:SetPoint("TOP", title, "BOTTOM", 0, -8)
    sub:SetWidth(BOARD - 30)
    sub:SetWordWrap(true)
    sub:SetText("Make words on the board, crossword style. Most points wins.")
    setup.rows = {}
    for i, o in ipairs(WF.FOES) do
        local row = CreateFrame("Button", nil, setup)
        row:SetSize(368, 74)
        row:SetPoint("TOP", 0, -(139 + (i - 1) * 84))
        Games.Panel(row, "raised")
        local stripe = row:CreateTexture(nil, "ARTWORK")
        stripe:SetPoint("TOPLEFT", 1, -1)
        stripe:SetPoint("BOTTOMLEFT", 1, 1)
        stripe:SetWidth(3)
        stripe:SetColorTexture(EMBER[1], EMBER[2], EMBER[3], .35 + i * .2)
        for k = 1, #WF.FOES do
            local star = row:CreateTexture(nil, "ARTWORK")
            star:SetPoint("TOPRIGHT", -12 - (#WF.FOES - k) * 18, -10)
            star:SetTexture(MEDIA .. "gui-star", nil, nil, "TRILINEAR")
            star:SetSize(16, 16)
            star:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], k <= i and 1 or .19)
        end
        row.name = Kit.Text(row, 15, C.white, "LEFT")
        row.name:SetPoint("TOPLEFT", 16, -10)
        row.name:SetText(o.name)
        row.blurb = Kit.Text(row, 12, SOFT, "LEFT")
        row.blurb:SetPoint("TOPLEFT", 16, -31)
        row.blurb:SetText(o.blurb)
        row.record = Kit.Text(row, 11, EMBER, "LEFT")
        row.record:SetPoint("TOPLEFT", 16, -51)
        row:SetScript("OnEnter", function(self) Kit.EdgeColor(self, EMBER, 1) end)
        row:SetScript("OnLeave", function(self) Kit.EdgeColor(self, C.borderDim, 1) end)
        row:SetScript("OnClick", function() begin(i) end)
        setup.rows[i] = row
    end
    setup:Hide()
    f.setup = setup

    -- which letter a blank tile stands for
    local picker = CreateFrame("Frame", nil, board)
    picker:SetSize(7 * 38 + 16, 4 * 34 + 52)
    picker:SetPoint("CENTER")
    picker:SetFrameLevel(board:GetFrameLevel() + 30)
    picker:EnableMouse(true)
    Games.Panel(picker, "raised")
    local pt = Kit.Text(picker, 13, C.white, "CENTER")
    pt:SetPoint("TOP", 0, -10)
    pt:SetText("Which letter is the blank?")
    picker:Hide()
    f.picker = picker
    function f.askBlank(fn)
        if not picker.built then
            picker.built = true
            for l = 1, 26 do
                local b = Kit.Button(picker, char(64 + l), 34, 30, function()
                    picker:Hide()
                    local go = picker.fn
                    picker.fn = nil
                    if go then go(l) end
                end)
                b:SetPoint("TOPLEFT", 10 + ((l - 1) % 7) * 38, -(34 + floor((l - 1) / 7) * 34))
                picker["b" .. l] = b
            end
            local cancel = Kit.Button(picker, "Cancel", 80, 26, function() picker.fn = nil picker:Hide() end)
            cancel:SetPoint("BOTTOMRIGHT", -10, 8)
        end
        picker.fn = fn
        picker:Show()
    end
end

local function build()
    local f = Kit.Window("FojjiCoreWordforge", "Wordforge", W, H)
    Games.Dress(f, "wordforge")
    f:SetFrameStrata("DIALOG")
    win = f
    sound.frame = f

    local band = f:CreateTexture(nil, "BACKGROUND", nil, 4)
    band:SetPoint("TOPLEFT", 1, -(HEAD + 1))
    band:SetPoint("TOPRIGHT", -1, -(HEAD + 1))
    band:SetHeight(TABS)
    band:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.86)
    f.ready = false
    f.tabs = Kit.Tabs(f, { { "play", "Play" }, { "daily", "Daily" } }, function(k) if f.ready then choose(k) end end)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -HEAD)

    local board = CreateFrame("Frame", nil, f)
    board:SetPoint("TOPLEFT", 12, -TOP)
    board:SetSize(BOARD, BOARD)
    f.board = board
    f.back = crisp(board:CreateTexture(nil, "BACKGROUND"))
    f.back:SetColorTexture(0.05, 0.05, 0.07, 1)
    f.squares, f.labels, f.tiles, f.hints, f.gapMarks = {}, {}, {}, {}, {}
    for idx = 1, CELLS do
        local t = crisp(board:CreateTexture(nil, "BORDER"))
        local col = BONUS[idx] == 0 and idx % 2 == 0 and STONE or SQUARE[BONUS[idx]]
        t:SetColorTexture(col[1], col[2], col[3], 1)
        f.squares[idx] = t
        if BONUS[idx] > 0 and idx ~= CENTRE then
            local lab = Kit.Text(board, 11, { 1, 1, 1 }, "CENTER", "ARTWORK")
            lab:SetText(SQUARE_TEXT[BONUS[idx]])
            lab:SetAlpha(.97)
            f.labels[idx] = lab
        end
    end
    local function axis(from, to)
        local t = board:CreateTexture(nil, "BORDER", nil, 1)
        t:SetPoint("TOPLEFT", f.squares[from])
        t:SetPoint("BOTTOMRIGHT", f.squares[to])
        t:SetColorTexture(.98, .68, .32, .115)
        t:Hide()
        return t
    end
    local half = floor(SIZE / 2)
    f.across = axis(CENTRE - half, CENTRE + half)
    f.down = axis(half + 1, CELLS - half)
    f.star = board:CreateTexture(nil, "ARTWORK")
    f.star:SetTexture(MEDIA .. "gui-star", nil, nil, "TRILINEAR")
    f.star:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.95)
    f.over = CreateFrame("Frame", nil, board)
    f.over:SetAllPoints()
    f.over:SetFrameLevel(board:GetFrameLevel() + 4)
    board:EnableMouse(true)
    board:SetScript("OnMouseDown", function(_, button) boardDown(button) end)
    board:SetScript("OnMouseUp", function() if drag then drop() end end)

    -- your rack
    local rack = CreateFrame("Frame", nil, f)
    rack:SetPoint("TOPLEFT", board, "BOTTOMLEFT", 0, -8)
    rack:SetSize(BOARD, TILE + 2)
    f.rack = rack
    local shelf = rack:CreateTexture(nil, "BACKGROUND")
    f.shelf = shelf
    shelf:SetColorTexture(.17, .11, .085, .91)
    f.rackTiles, f.sockets = {}, {}
    for s = 1, RACK do
        local slot = crisp(rack:CreateTexture(nil, "BORDER"))
        slot:SetColorTexture(.046, .034, .03, 1)
        f.sockets[s] = slot
        f.rackTiles[s] = newTile(rack, 2)
    end
    shelf:SetPoint("TOPLEFT", f.sockets[1], "TOPLEFT", -8, 5)
    shelf:SetPoint("BOTTOMRIGHT", f.sockets[RACK], "BOTTOMRIGHT", 8, -5)
    rack:EnableMouse(true)
    rack:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then rackDown() end end)
    rack:SetScript("OnMouseUp", function() if drag then drop() end end)
    f.held = newTile(f, 60)
    local tag = CreateFrame("Frame", nil, board)
    tag:SetFrameLevel(f:GetFrameLevel() + 63)
    tag:SetSize(74, 22)
    local ink = tag:CreateTexture(nil, "BACKGROUND")
    ink:SetAllPoints()
    ink:SetColorTexture(.055, .065, .08, .97)
    tag.txt = Kit.Text(tag, 13, GOLD, "CENTER")
    tag.txt:SetPoint("CENTER")
    tag:Hide()
    f.landing = tag

    buildSide(f, board)
    buildOverlays(f, board)

    f.cover = CreateFrame("Frame", nil, f)
    f.cover:SetPoint("TOPLEFT", board, "TOPLEFT", 0, 0)
    f.cover:SetPoint("BOTTOMRIGHT", rack, "BOTTOMRIGHT", 0, -4)
    f.cover:SetFrameLevel(board:GetFrameLevel() + 40)
    f.top = CreateFrame("Frame", nil, board)
    f.top:SetAllPoints()
    f.top:SetFrameLevel(board:GetFrameLevel() + 50)
    f.card = Games.ResultCard(f.top)

    Games.Loop(f, step)
    Games.Pausable(f, {
        running = function() return game ~= nil and not game.over and game.n > 0 end,
        loop = { On = function() return false end, Start = function() end, Stop = function() end },
        cover = f.cover,
        hideBoard = true,
        theme = "wordforge",
        onPause = function()
            settleTrade(f)
            if drag then drag = nil f.held:Hide() f.landing:Hide() refresh() end
        end,
    })
    Games.HeaderTools(f, { help = HELP, sound = sound, pause = true, endGame = {
        active = canEnd, finish = endGame,
        ask = "End this game? It won't be counted.",
        tip = "Leave this game and pick an opponent again.",
    } })

    f:HookScript("OnShow", function()
        if tab == "daily" then
            local g = games.daily
            if not g or g.daily ~= Games.Today() then choose("daily") end
        end
        if game then
            paintAll()
            if not game.over and game.turn == "foe" and not thinker and not fly then foeTurn() end
        else
            showSetup()
        end
    end)
    f:HookScript("OnHide", function()
        -- nothing is left working: a move half thought out is thought out afresh next time
        settleTrade(f)
        if drag then drag = nil f.held:Hide() f.landing:Hide() end
        local wasFly = fly
        stopThinking()
        f.decided = nil
        fly = nil
        for _, h in ipairs(f.hints) do h.anim:Stop() h:Hide() end
        hintAt = nil
        f.picker:Hide()
        if f.loop then f.loop:Stop() end
        if game then
            recallAll()
            if wasFly then afterTurn() else save() end
        end
    end)
    Games.Window(f, "wordforge")

    local st = store()
    tab = st.tab == "daily" and "daily" or "play"
    f.ready = true
    f.tabs:Select(tab)
    return f
end

-- WF.Open() shows the window where you left it; WF.Open("daily") shows today's.
-- Asking for the page that is already up closes the window.
function WF.Open(arg)
    local daily = type(arg) == "string" and arg:lower():match("^%s*daily") ~= nil
    local target = daily and "daily" or arg == "play" and "play" or nil
    if not win then
        build()
        if target and tab ~= target then win.tabs:Select(target) end
        win:Show()
    elseif win:IsShown() and (not target or tab == target) then
        win:Hide()
        return
    else
        if target and tab ~= target then win.tabs:Select(target) end
        win:Show()
    end
    if daily then Games.Played("wordforge-daily") end
end
function WF.IsOpen() return win ~= nil and win:IsShown() end

Games.Register({
    key = "wordforge", name = "Wordforge", category = "classic", order = 50, players = "1",
    desc = "Build words on the board and outscore a rival scribe.",
    slash = { "wordforge", "words", "wf" },
    theme = "wordforge", cover = "cover-wordforge",
    icon = MEDIA .. "icon-wordforge",
    open = function(arg) WF.Open(arg or "play") end,
    isOpen = function() return WF.IsOpen() and tab ~= "daily" end,
    status = function()
        local st = FojjiCoreDB and FojjiCoreDB.wordforge
        if type(st) ~= "table" then return nil end
        local rec = st.game
        if type(rec) == "table" and WF.FOES[rec.level or 0] and tonumber(rec.s1) and tonumber(rec.s2) then
            return { stat = Addon.Tr("%d - %d against %s"):format(rec.s1, rec.s2, WF.FOES[rec.level].short), badge = rec.turn == "foe" and "live" or "turn",
                badgeText = rec.turn == "foe" and "In progress" or "Your turn" }
        end
        local played, won, best = 0, 0, 0
        if type(st.stats) == "table" then
            for i = 1, #WF.FOES do
                local s = st.stats[i]
                if type(s) == "table" then played, won, best = played + (s.played or 0), won + (s.won or 0), max(best, s.best or 0) end
            end
        end
        if played == 0 then return nil end
        return { stat = Addon.Tr("Won %d of %d  ·  best %d"):format(won, played, best) }
    end,
})
Games.Register({
    key = "wordforge-daily", name = "Daily Wordforge", category = "daily", order = 40, players = "1",
    desc = "How much can you score in eight turns with today’s tiles?",
    theme = "wordforge", cover = "cover-wordforge",
    icon = MEDIA .. "icon-wordforge-daily",
    open = function() WF.Open("daily") end,
    isOpen = function() return WF.IsOpen() and tab == "daily" end,
    status = function()
        local day = Games.Today()
        local d = FojjiCoreDB and FojjiCoreDB.wordforge and FojjiCoreDB.wordforge.daily
        if type(d) == "table" and d.day == day then
            if d.done then return { stat = "Scored " .. d.done, badge = "done" } end
            local n = type(d.game) == "table" and tonumber(d.game.n) or 0
            if n > 0 then return { stat = Addon.Tr("%d turns left"):format(max(0, WF.DAILY_TURNS - n)), badge = "new" } end
        end
        return { stat = "Eight turns today", badge = "new" }
    end,
})

-- test hooks
function WF._state() return game, { tab = tab, games = games, win = win, pend = pend, slots = slots, sel = sel, drag = drag, swapping = swapping,
    thinking = thinkFor, fly = fly, hintAt = hintAt, ev = lastEv, message = message } end
function WF._win() return win end
function WF._begin(level) begin(level) end
function WF._lay(s, idx, letter) return lay(s, idx, letter) end
function WF._recall() recallAll() refresh() end
function WF._play() return play() end
function WF._pass() return pass() end
function WF._shuffle() shuffle() end
function WF._swap() toggleSwap() end
function WF._hint() return hint() end
function WF._look(text) return lookUp(text) end
function WF._select(mode) win.tabs:Select(mode) end
function WF._forget() games = {} game = nil stopThinking() fly, drag = nil, nil resetRack() end
function WF._step(dt) if win and win.loop and win.loop:On() then win.loop:Tick(dt or 0.05) end end
function WF._down(where, button) if where == "rack" then rackDown() else boardDown(button or "LeftButton") end end
function WF._up() if drag then drop() end end
function WF._xy(idx) return cellXY(idx) end
function WF._rackX(s) return rackX(s) end
