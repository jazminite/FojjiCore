local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Goblin Minefield: clear a goblin-mined dig site without setting anything off.
-- Nothing runs while the window is closed. While it is open the only things that tick are a
-- one-second clock (when a dig is under way) and a short-lived loop while tiles are animating.
local MS = {}
Games.Minesweeper = MS

local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local MEDIA = Games.Media or "Interface\\AddOns\\FojjiCore_Games\\media\\"
local floor, max, min, random = math.floor, math.max, math.min, math.random

local LEVELS = {
    easy = { name = "Elwynn", sub = "9 x 9  ·  10 mines", cols = 9, rows = 9, mines = 10, cell = 34 },
    medium = { name = "Badlands", sub = "16 x 16  ·  40 mines", cols = 16, rows = 16, mines = 40, cell = 27 },
    hard = { name = "Gnomeregan", sub = "30 x 16  ·  99 mines", cols = 30, rows = 16, mines = 99, cell = 25 },
}
local ORDER = { "easy", "medium", "hard" }
-- bright inks that read on the dark, dug-out tile
local INK = {
    { 0.44, 0.72, 1.00 }, { 0.48, 0.88, 0.54 }, { 1.00, 0.48, 0.42 }, { 0.72, 0.61, 1.00 },
    { 1.00, 0.72, 0.30 }, { 0.37, 0.89, 0.84 }, { 1.00, 0.95, 0.80 }, { 0.79, 0.80, 0.83 },
}
local FIELD = {
    easy = { tile = { .91, 1, .90 }, soil = { .61, .84, .91 }, trim = { .9, .76, .4 } },
    medium = { tile = { 1, .76, .60 }, soil = { .87, .71, .78 }, trim = { 1, .58, .26 } },
    hard = { tile = { .71, .88, 1 }, soil = { .48, .76, 1 }, trim = { .48, .84, 1 } },
}
local BRASS = { 0.72, 0.56, 0.28 }
local SOFT = { 0.74, 0.76, 0.80 }
local EMBER = { 1.00, 0.62, 0.25 }
local LINES = {
    win = { "Not a single goblin mine left. Gazlowe would be proud.", "Clean dig! The Venture Co. wants your number.", "Field cleared. Time to collect the bounty.", "Time is money, friend. Nicely dug." },
    lose = { "KA-BOOM! Should have hired a gnome.", "That one had your name on it.", "Goblin engineering: 1, you: 0.", "Somewhere, a goblin is laughing." },
}
local HELP = {
    "Dig up every square that isn't a mine.",
    "Left-click to dig. Right-click to flag a mine.",
    "A number shows how many mines touch it.",
    "Your first dig is always safe.",
}

local win, game
local snd = Games.Sound("mines")

local function clock(sec)
    sec = floor(sec or 0)
    return ("%d:%02d"):format(floor(sec / 60), sec % 60)
end

local function store()
    FojjiCoreDB.mines = FojjiCoreDB.mines or {}
    local s = FojjiCoreDB.mines
    s.level = LEVELS[s.level or ""] and s.level or "easy"
    s.stats = s.stats or {}
    for _, k in ipairs(ORDER) do s.stats[k] = s.stats[k] or { played = 0, won = 0 } end
    return s
end

local function around(i, fn, arg)
    local g = game
    local c, r = (i - 1) % g.cols, floor((i - 1) / g.cols)
    for dr = -1, 1 do
        for dc = -1, 1 do
            if dc ~= 0 or dr ~= 0 then
                local nc, nr = c + dc, r + dr
                if nc >= 0 and nc < g.cols and nr >= 0 and nr < g.rows then fn(nr * g.cols + nc + 1, arg) end
            end
        end
    end
end

---------------------------------------------------------------- the clock
-- Time played is kept as a total plus the stretch that is running right now, so pausing is just
-- folding the stretch into the total.
local function played(g)
    return g.elapsed + (g.since and (GetTime() - g.since) or 0)
end
local function clockStop(g)
    if g and g.since then g.elapsed, g.since = played(g), nil end
end
local function clockGo(g)
    if g and g.started and not g.over and not g.since then g.since = GetTime() end
end
local function running() return game ~= nil and game.started == true and not game.over end

---------------------------------------------------------------- laying the mines
-- Mines go down on the first dig, never on that square or any square touching it, so the first
-- dig always opens up a patch to work from.
local safe, spots = {}, {}
local function markSafe(j) safe[j] = true end
local function countMine(j, cell) if game.cells[j].mine then cell.n = cell.n + 1 end end
local function layMines(first)
    local g = game
    wipe(safe)
    wipe(spots)
    safe[first] = true
    around(first, markSafe)
    for i = 1, g.cols * g.rows do if not safe[i] then spots[#spots + 1] = i end end
    for n = 1, min(g.mines, #spots) do
        local k = random(n, #spots)
        spots[n], spots[k] = spots[k], spots[n]
        g.cells[spots[n]].mine = true
    end
    for i = 1, g.cols * g.rows do
        local cell = g.cells[i]
        cell.n = 0
        around(i, countMine, cell)
    end
    g.laid = true
end

local paintCell, paintAll, paintHud, paintFoot, setFace, showCard

---------------------------------------------------------------- animation
-- Things waiting to happen: { i = cell, t = seconds left, kind }. One list, reused; the loop only
-- runs while the list has something in it (or the field is shaking, or dust is in the air).
local pool = {}
local function queue(i, delay, kind)
    local g = game
    local a = table.remove(pool) or {}
    a.i, a.t, a.kind = i, delay, kind
    g.animN = g.animN + 1
    g.anim[g.animN] = a
    if kind == "open" or kind == "blast" then g.cells[i].pending = true end
    if win and win.loop then win.loop:Start() end
end

local puffs = {}
local function puff(i, n, ember)
    if not (win and win:IsVisible() and Games.Motion()) then return end
    local g = game
    local size = LEVELS[g.level].cell
    local cx, cy = ((i - 1) % g.cols + 0.5) * size, (floor((i - 1) / g.cols) + 0.5) * size
    for _ = 1, n do
        local p
        for _, q in ipairs(puffs) do if not q.on then p = q break end end
        if not p then
            if #puffs >= 28 then break end
            p = { t = win.fx:CreateTexture(nil, "OVERLAY") }
            puffs[#puffs + 1] = p
        end
        local a = random() * 6.283
        local v = (ember and 70 or 26) + random() * (ember and 90 or 30)
        p.on, p.age, p.life = true, 0, (ember and 0.35 or 0.45) + random() * 0.25
        p.x, p.y, p.vx, p.vy = cx, cy, math.cos(a) * v, math.sin(a) * v
        p.size, p.ember = size * (ember and 0.30 or 0.55) * (0.7 + random() * 0.6), ember
        if ember then
            p.t:SetTexture(TEX .. "glow-soft")
            p.t:SetBlendMode("ADD")
            p.t:SetVertexColor(EMBER[1], EMBER[2], EMBER[3])
        else
            p.t:SetTexture(MEDIA .. "ms-dust")
            p.t:SetBlendMode("BLEND")
            p.t:SetVertexColor(0.80, 0.70, 0.52)
        end
        p.t:Show()
    end
    win.loop:Start()
end
local function puffStep(dt)
    local any = false
    for _, p in ipairs(puffs) do
        if p.on then
            p.age = p.age + dt
            local k = p.age / p.life
            if k >= 1 then
                p.on = nil
                p.t:Hide()
            else
                any = true
                p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                if p.ember then p.vy = p.vy + 160 * dt end
                local s = p.size * (p.ember and (1 - k * 0.5) or (0.6 + k * 0.9))
                p.t:SetSize(s, s)
                p.t:SetAlpha((p.ember and 0.9 or 0.55) * (1 - k))
                p.t:ClearAllPoints()
                p.t:SetPoint("CENTER", win.board, "TOPLEFT", p.x, -p.y)
            end
        end
    end
    return any
end
local function puffClear()
    for _, p in ipairs(puffs) do p.on = nil p.t:Hide() end
end

local function settleFrame()
    win.frame:ClearAllPoints()
    win.frame:SetPoint("TOP", win.hud, "BOTTOM", 0, -10)
end

-- one waiting thing comes due; true if it turned into another stage and stays on the list
local function fire(a)
    local g = game
    local cell = g.cells[a.i]
    if a.kind == "open" then
        cell.pending = nil
        paintCell(a.i)
    elseif a.kind == "blast" then
        cell.pending, cell.blasting, cell.scorch = nil, true, true
        paintCell(a.i)
        puff(a.i, 2, true)
        a.kind, a.t = "settle", 0.22
        return true
    elseif a.kind == "settle" then
        cell.blasting = nil
        paintCell(a.i)
    elseif a.kind == "flag" then
        cell.late = nil
        paintCell(a.i)
        Games.Pop(win.cells[a.i].flag, 1.5, 0.22)
    elseif a.kind == "card" then
        showCard()
    end
    return false
end

local function setProgress(g, n)
    local fill = win.progress
    g.shown = n
    fill:SetShown(n > 0)
    if n > 0 then fill:SetWidth((win.board:GetWidth() - 10) * n / (g.cols * g.rows - g.mines)) end
end

local function mark(i, ink, hold)
    local cue = win.cue
    win.holdCue = hold and i or nil
    cue:ClearAllPoints()
    cue:SetAllPoints(win.cells[i])
    cue:SetVertexColor(ink[1], ink[2], ink[3])
    cue:SetAlpha(.94)
    cue:Show()
    if not hold and Games.Motion() then
        win.cueAge = 0
        win.loop:Start()
    end
end

local function clearMark()
    win.cueAge, win.holdCue = nil, nil
    win.cue:Hide()
end

local flush
local function step(dt, loop)
    if not Games.Motion() then flush() return end
    local g = game
    local busy = false
    if g and g.animN > 0 then
        local list, n = g.anim, 0
        for k = 1, g.animN do
            local a = list[k]
            a.t = a.t - dt
            if a.t > 0 or fire(a) then
                n = n + 1
                list[n] = a
            else
                pool[#pool + 1] = a
            end
        end
        for k = n + 1, g.animN do list[k] = nil end
        g.animN = n
        busy = n > 0
    end
    if win.shake then
        win.shake = win.shake - dt
        if win.shake > 0 then
            win.frame:ClearAllPoints()
            win.frame:SetPoint("TOP", win.hud, "BOTTOM", (random() * 2 - 1) * 3, -10 + (random() * 2 - 1) * 3)
            busy = true
        else
            win.shake = nil
            settleFrame()
        end
    end
    if g and g.progressTime then
        local k = min(1, g.progressTime + dt * 4)
        setProgress(g, g.opened - (g.opened - g.progressFrom) * (1 - k) ^ 3)
        if k == 1 then g.progressTime = nil else g.progressTime, busy = k, true end
    end
    if win.cueAge then
        local k = win.cueAge + dt
        if k >= .85 then clearMark() else
            win.cueAge = k
            win.cue:SetAlpha((1 - k / .85) * (.76 + .23 * math.cos(k * 14)))
            busy = true
        end
    end
    if puffStep(dt) then busy = true end
    if not busy then loop:Stop() end
end

-- everything still waiting happens at once (the window is closing, or a new dig starts)
function flush()
    local g = game
    if not win then return end
    local card = false
    if g then
        for k = 1, g.animN do
            local a = g.anim[k]
            if a.kind == "card" then card = true end
            local cell = g.cells[a.i]
            if cell then
                if a.kind == "blast" then cell.scorch = true end
                cell.pending, cell.blasting, cell.late = nil, nil, nil
            end
            pool[#pool + 1] = a
            g.anim[k] = nil
        end
        g.animN, g.progressTime = 0, nil
        setProgress(g, g.opened)
    end
    if win.shake then win.shake = nil settleFrame() end
    puffClear()
    if not win.holdCue then clearMark() end
    if win.loop then win.loop:Stop() end
    if g then paintAll() end
    if card then showCard() end
end

---------------------------------------------------------------- playing

local function finish(won, at)
    local g = game
    clockStop(g)
    g.over, g.won = true, won
    clearMark()
    g.time = g.elapsed
    local s = store()
    local st = s.stats[g.level]
    if not g.practice then st.played = st.played + 1 end
    local size, motion = g.cols, Games.Motion()
    local ac, ar = (at - 1) % size, floor((at - 1) / size)
    if won then
        if not g.practice then
            st.won = st.won + 1
            g.oldBest = st.best
            if not st.best or g.time < st.best then st.best = g.time g.record = true end
        end
        -- flags pop up on the mines you never marked, rippling out from the last dig
        for i, cell in ipairs(g.cells) do
            if cell.mine and not cell.flag then
                cell.flag = true
                if motion then
                    cell.late = true
                    local c, r = (i - 1) % size, floor((i - 1) / size)
                    queue(i, 0.10 + min(0.7, math.sqrt((c - ac) ^ 2 + (r - ar) ^ 2) * 0.045), "flag")
                end
            end
        end
        g.flags = g.mines
        g.line = LINES.win[random(#LINES.win)]
        setFace("win")
        snd.Play("jewel-end")
        if motion then queue(at, 1.0, "card") else showCard() end
    else
        g.line = LINES.lose[random(#LINES.lose)]
        setFace("lose")
        snd.Play("sb-explode")
        if motion then win.shake = 0.35 end
        if g.lastDig and g.lastDig ~= at then mark(g.lastDig, EMBER, true) end
        g.cells[at].scorch = true
        puff(at, 8, true)
        -- the other mines go off one after another, nearest first
        for i, cell in ipairs(g.cells) do
            if cell.mine and i ~= at and not cell.flag then
                if motion then
                    local c, r = (i - 1) % size, floor((i - 1) / size)
                    queue(i, 0.15 + min(1.3, math.sqrt((c - ac) ^ 2 + (r - ar) ^ 2) * 0.07), "blast")
                else
                    cell.scorch = true
                end
            end
        end
    end
    Games.Notify("mines")
end

local wave, nextWave, seen = {}, {}, {}
local function open(i)
    local g = game
    local cell = g.cells[i]
    if cell.open or cell.flag then return 0 end
    if cell.mine then
        cell.open, g.boom = true, i
        finish(false, i)
        return 0
    end
    -- flood outwards; squares further away appear a moment later
    wipe(wave)
    wipe(seen)
    wave[1], seen[i] = i, true
    local stepN, total, motion = 0, 0, Games.Motion()
    local cols, rows = g.cols, g.rows
    while #wave > 0 do
        wipe(nextWave)
        for _, j in ipairs(wave) do
            local c = g.cells[j]
            if not c.open and not c.flag and not c.mine then
                c.open, c.dugAt = true, g.turn
                total = total + 1
                g.opened = g.opened + 1
                if motion and stepN > 0 then queue(j, min(0.5, stepN * 0.035), "open") end
                if c.n == 0 then
                    local cc, cr = (j - 1) % cols, floor((j - 1) / cols)
                    for dr = -1, 1 do
                        for dc = -1, 1 do
                            local nc, nr = cc + dc, cr + dr
                            if (dc ~= 0 or dr ~= 0) and nc >= 0 and nc < cols and nr >= 0 and nr < rows then
                                local k = nr * cols + nc + 1
                                if not seen[k] and not g.cells[k].open then
                                    seen[k] = true
                                    nextWave[#nextWave + 1] = k
                                end
                            end
                        end
                    end
                end
            end
        end
        wave, nextWave = nextWave, wave
        stepN = stepN + 1
    end
    if total > 0 then puff(i, total > 6 and 5 or 3) end
    if g.opened >= g.cols * g.rows - g.mines then finish(true, i) end
    return total
end

local chordFlags
local function countFlag(j) if game.cells[j].flag then chordFlags = chordFlags + 1 end end
local chordOpened
local function openAround(j)
    if not game.over then chordOpened = chordOpened + open(j) end
end

-- button: "LeftButton" digs, "RightButton" flags, "chord" only ever digs around a number
local function click(i, button)
    local g = game
    if not g or g.over or (win and win.paused) then return end
    local cell = g.cells[i]
    if not cell then return end
    clearMark()
    if button == "RightButton" then
        if cell.open then return end
        cell.flag = not cell.flag
        g.flags = g.flags + (cell.flag and 1 or -1)
        snd.Play("chess-move")
        paintCell(i)
        if cell.flag then Games.Pop(win.cells[i].flag, 1.4, 0.18) end
        paintHud()
        win.hud:Pop("flags")
        return
    end
    if cell.flag or (button == "chord" and not cell.open) then return end
    g.turn, g.lastDig = (g.turn or 0) + 1, i
    local dug = 0
    if not g.laid then
        layMines(i)
        g.started = true
        clockGo(g)
        if win.startClock then win.startClock() end
        Games.Notify("mines")
    end
    if cell.open then
        -- a number with all its mines flagged opens everything else around it
        if cell.n > 0 then
            chordFlags = 0
            around(i, countFlag)
            if chordFlags == cell.n then
                chordOpened = 0
                around(i, openAround)
                dug = chordOpened
                if dug > 0 and not g.over and Games.Motion() then mark(i, INK[6]) end
            else
                Games.Pop(win.cells[i].num, 1.3, 0.16)
            end
        end
    else
        dug = open(i)
    end
    if g.opened ~= g.shown and not g.progressTime then
        if Games.Motion() then
            g.progressTime, g.progressFrom = 0, g.shown
            win.loop:Start()
        else
            setProgress(g, g.opened)
        end
    end
    if dug > 0 and not g.over then snd.Play(dug > 6 and "jewel-match2" or "jewel-swap") end
    paintAll()
end

---------------------------------------------------------------- chord highlight
-- While a number is held down, the squares it would dig sink a little so you can see what it checks.
local function readClue(j)
    local c = game.cells[j]
    if c.flag then win.nearFlags = win.nearFlags + 1
    elseif not c.open then win.unmarked = win.unmarked + 1 end
end
local function pressOn(j)
    local c = game.cells[j]
    if not c.open and not c.flag then c.press = win.clue paintCell(j) end
end
local function pressOff(j)
    local c = game.cells[j]
    if c.press then c.press = nil paintCell(j) end
end
local function chordHide()
    if not (win and win.chordAt) then return end
    local i = win.chordAt
    win.chordAt, win.clue = nil, nil
    win.focus:Hide()
    if game and game.cells[i] then
        around(i, pressOff)
        if not game.over then win.msgText = "" win.msg:SetText("") end
    end
end
local function chordShow(i)
    chordHide()
    local g = game
    if not g or g.over then return end
    local cell = g.cells[i]
    if not (cell and cell.open and cell.n > 0 and not cell.pending) then return end
    win.chordAt = i
    win.nearFlags, win.unmarked = 0, 0
    around(i, readClue)
    local left = cell.n - win.nearFlags
    win.clue = left < 0 and "over" or left == 0 and "matched" or left == win.unmarked and "full" or "open"
    local text = Addon.Tr("Flags %d/%d  ·  Unmarked %d"):format(win.nearFlags, cell.n, win.unmarked)
    win.msgText = left < 0 and FDJ.Paint("bad", text) or text
    win.msg:SetText(win.msgText)
    if win.unmarked > 0 and win.holdCue ~= i then
        local focus = win.focus
        focus:ClearAllPoints()
        focus:SetAllPoints(win.cells[i])
        focus:SetVertexColor(1, .90, .59, .88)
        focus:Show()
    end
    around(i, pressOn)
end

---------------------------------------------------------------- drawing

function setFace(mood)
    if not win then return end
    local trim = mood == "win" and INK[2] or mood == "lose" and INK[3] or mood == "worry" and EMBER
        or game.practice and INK[6] or FIELD[game.level].trim
    win.face.trim:SetVertexColor(trim[1], trim[2], trim[3], .84)
    if win.mood == mood then return end
    win.mood = mood
    local file = mood == "win" and "ms-face-win" or mood == "lose" and "ms-face-lose" or mood == "worry" and "ms-face-worry" or "ms-face"
    win.face.icon:SetTexture(TEX .. file, nil, nil, "TRILINEAR")
    if mood == "win" or mood == "lose" then Games.Pop(win.face, 1.2, 0.25) end
end

local function pressTex(b)
    if not b.press then
        b.press = b:CreateTexture(nil, "ARTWORK", nil, 2)
        b.press:SetTexture(MEDIA .. "ms-chord", nil, nil, "TRILINEAR")
        b.press:SetAllPoints()
        b.press:SetVertexColor(1.00, 0.82, 0.45)
        b.press:SetBlendMode("ADD")
    end
    return b.press
end
local function scorchTex(b)
    if not b.scorch then
        b.scorch = b:CreateTexture(nil, "BORDER")
        b.scorch:SetTexture(MEDIA .. "ms-scorch", nil, nil, "TRILINEAR")
        b.scorch:SetPoint("TOPLEFT", -3, 3)
        b.scorch:SetPoint("BOTTOMRIGHT", 3, -3)
    end
    return b.scorch
end

-- Each square remembers what it last drew, so repainting the whole field after a click only
-- touches the squares that changed.
function paintCell(i)
    local g = game
    local b = win.cells[i]
    local cell = g.cells[i]
    local lost = g.over and not g.won
    local raised = cell.pending or not (cell.open or (lost and cell.mine and not cell.flag))
    local flag = cell.flag and not cell.late and raised
    local hot = raised and b.hot and not g.over and not cell.press
    local code
    if raised then
        code = 1 + (flag and 2 or 0) + (hot and 4 or 0) + (cell.press and 8 or 0)
            + ((flag and lost and not cell.mine and not cell.pending) and 16 or 0)
    elseif cell.mine then
        code = 32 + (g.boom == i and 1 or 0) + (cell.blasting and 2 or 0) + (cell.scorch and 4 or 0)
    else
        code = 64 + cell.n
    end
    if b.code == code then return end
    b.code = code

    if raised then
        if b.face ~= "tile" then b.face = "tile" b.tile:SetTexture(TEX .. "ms-tile") end
        local ink = FIELD[g.level].tile
        if flag then
            local light = hot and .86 or .61
            b.tile:SetVertexColor(light, light * .92, light * .84)
        elseif hot then
            b.tile:SetVertexColor(1, 1, 1)
        else
            local v = cell.press and .57 or b.shade
            b.tile:SetVertexColor(ink[1] * v, ink[2] * v, ink[3] * v)
        end
    else
        if b.face ~= "open" then b.face = "open" b.tile:SetTexture(TEX .. "ms-open") end
        local ink = FIELD[g.level].soil
        if cell.mine then
            if g.boom == i then b.tile:SetVertexColor(1, .28, .17)
            else b.tile:SetVertexColor(.98, .61, .55) end
        else
            local v = cell.n > 0 and 1 or .8
            b.tile:SetVertexColor(ink[1] * v, ink[2] * v, ink[3] * v)
        end
    end
    if not raised and not cell.mine and cell.n > 0 then
        if b.shownN ~= cell.n then
            b.shownN = cell.n
            local ink = INK[cell.n]
            b.num:SetText(cell.n)
            b.num:SetTextColor(ink[1], ink[2], ink[3])
        end
        b.num:Show()
    else
        b.num:Hide()
    end
    b.flag:SetShown(flag and true or false)
    b.cross:SetShown(flag and lost and not cell.mine and not cell.pending or false)
    b.mine:SetShown(not raised and cell.mine or false)
    b.boom:SetShown(not raised and cell.mine and (g.boom == i or cell.blasting) or false)
    if cell.press and raised then
        local t = pressTex(b)
        if cell.press == "matched" then t:SetVertexColor(.22, .89, 1)
        elseif cell.press == "over" or cell.press == "full" then t:SetVertexColor(1, .24, .12)
        else t:SetVertexColor(1, .82, .45) end
        t:Show()
    elseif b.press then b.press:Hide() end
    if not raised and cell.mine and cell.scorch then scorchTex(b):Show() elseif b.scorch then b.scorch:Hide() end
end

function paintHud()
    local g = game
    if not (win and g) then return end
    local left = g.mines - g.flags
    win.hud:Set("flags", left, left < 0 and Games.SoftRed or C.white)
    win.hud:Set("time", clock(g.over and g.time or played(g)))
end

function paintFoot()
    local g = game
    if not (win and g) then return end
    local s = store()
    local st = s.stats[g.level]
    local L = LEVELS[g.level]
    local foot = ("%s  ·  %s  ·  best %s  ·  won %d of %d"):format(L.name, L.sub, st.best and clock(st.best) or "-", st.won, st.played)
    if g.practice then foot = Addon.Tr("Practice run. The score isn't saved.") end
    local retry = g.over and not g.won or false
    if win.retry ~= retry then
        win.retry = retry
        win.practice:SetShown(retry)
        win.again:SetShown(retry)
        win.swap:SetShown(not retry)
        win.foot:SetPoint("RIGHT", retry and win.practice or win.swap, "LEFT", -8, 0)
    end
    if retry then
        foot = g.practice and Addon.Tr("Practice") or Addon.Tr("Won %d of %d"):format(st.won, st.played)
    end
    local room = win.foot:GetWidth() or 0
    if not retry and not g.practice and room > 0 and Addon.UIKit.TextWidth(foot, 11) > room then foot = ("%s  ·  best %s  ·  won %d of %d"):format(L.name, st.best and clock(st.best) or "-", st.won, st.played) end
    if win.footText ~= foot then win.footText = foot win.foot:SetText(foot) end
    local msg
    if g.over then
        if g.won then
            msg = FDJ.Paint("good", Addon.Tr(g.line))
        else
            msg = FDJ.Paint("bad", Addon.Tr(g.line))
        end
    elseif g.laid then
        msg = win.chordAt and win.msgText or ""
    else
        msg = Addon.Tr(s.swap and "Right-click to dig, left-click to flag a mine." or "Left-click to dig, right-click to flag a mine.") .. " " .. Addon.Tr("The first dig is always safe.")
    end
    if win.msgText ~= msg then win.msgText = msg win.msg:SetText(msg) end
end

function paintAll()
    for i = 1, game.cols * game.rows do paintCell(i) end
    paintHud()
    paintFoot()
end

local newGame

function showCard()
    local g = game
    if not (win and g and g.over and g.won) then return end
    local s = store()
    local L = LEVELS[g.level]
    local bests = {}
    for _, k in ipairs(ORDER) do
        local b = s.stats[k].best
        bests[#bests + 1] = LEVELS[k].name .. " " .. (b and clock(b) or "-")
    end
    local second
    if g.practice then
        second = Addon.Tr("Practice run. The score isn't saved.")
    elseif g.record then
        second = g.oldBest and ("Your old best here was " .. clock(g.oldBest)) or "Your first clear of this field"
    else
        second = "Your best here is " .. clock(s.stats[g.level].best or g.time)
    end
    local buttons = { { "Look at the field" }, { "Dig again", function() newGame(game and game.level) end } }
    win.card:Open({
        title = "Field cleared!", tone = "win", big = clock(g.time),
        lines = { L.name .. "  ·  " .. L.sub, second, not g.practice and table.concat(bests, "  ·  ") or nil },
        best = g.record and "New best!" or nil,
        buttons = buttons,
    })
end

---------------------------------------------------------------- squares

local held = {}
local function cellDown(self, button)
    local g = game
    if not g or g.over or win.paused then return end
    if IsMouseButtonDown then
        for k in pairs(held) do if not IsMouseButtonDown(k) then held[k] = nil end end
    end
    if next(held) == nil then win.gesture, win.gestureDid = nil, nil end
    held[button] = true
    if (held.LeftButton and held.RightButton) or button == "MiddleButton" then
        -- both buttons (or the wheel button): dig around a number
        win.gesture = true
        setFace("worry")
        chordShow(self.i)
        return
    end
    local dig = store().swap and "RightButton" or "LeftButton"
    if IsShiftKeyDown and IsShiftKeyDown() then dig = dig == "LeftButton" and "RightButton" or "LeftButton" end
    if button == dig then
        setFace("worry")
        if g.cells[self.i] and g.cells[self.i].open then chordShow(self.i) end
    end
end
local function cellUp(_, button)
    held[button] = nil
    chordHide()
    if game and not game.over and win.mood == "worry" then setFace("idle") end
end
local function cellClick(self, button)
    chordHide()
    if win.gesture then
        if not win.gestureDid then
            win.gestureDid = true
            click(self.i, "chord")
        end
        if next(held) == nil then win.gesture, win.gestureDid = nil, nil end
        return
    end
    -- swapped clicks: left flags, right digs
    if store().swap then
        if button == "LeftButton" then button = "RightButton" elseif button == "RightButton" then button = "LeftButton" end
    end
    if IsShiftKeyDown and IsShiftKeyDown() then button = button == "LeftButton" and "RightButton" or "LeftButton" end
    click(self.i, button)
end
local function cellEnter(self)
    self.hot = true
    if game and self.i <= #game.cells then
        paintCell(self.i)
        if not win.paused and not next(held) then chordShow(self.i) end
    end
end
local function cellLeave(self)
    self.hot = nil
    if win.chordAt == self.i then chordHide() end
    if game and self.i <= #game.cells then paintCell(self.i) end
end

local function newCell(parent, i)
    local b = CreateFrame("Button", nil, parent)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    b.tile = b:CreateTexture(nil, "BACKGROUND")
    b.tile:SetAllPoints()
    b.num = b:CreateFontString(nil, "OVERLAY")
    b.num:SetPoint("CENTER", 0, 1)
    b.num:SetShadowColor(0, 0, 0, 1)
    b.num:SetShadowOffset(1, -1)
    b.num:Hide()
    b.mine = b:CreateTexture(nil, "ARTWORK")
    b.mine:SetTexture(TEX .. "ms-mine", nil, nil, "TRILINEAR")
    b.mine:SetPoint("CENTER")
    b.mine:Hide()
    b.boom = b:CreateTexture(nil, "OVERLAY", nil, 1)
    b.boom:SetTexture(TEX .. "ms-boom", nil, nil, "TRILINEAR")
    b.boom:SetPoint("CENTER")
    b.boom:SetBlendMode("ADD")
    b.boom:Hide()
    b.flag = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.flag:SetTexture(TEX .. "ms-flag", nil, nil, "TRILINEAR")
    b.flag:SetPoint("CENTER", -1, 1)
    b.flag:Hide()
    b.cross = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.cross:SetTexture(TEX .. "wp-cancel", nil, nil, "TRILINEAR")
    b.cross:SetVertexColor(1, .89, .7)
    b.cross:SetPoint("CENTER")
    b.cross:Hide()
    b:SetScript("OnClick", cellClick)
    b:SetScript("OnMouseDown", cellDown)
    b:SetScript("OnMouseUp", cellUp)
    b:SetScript("OnEnter", cellEnter)
    b:SetScript("OnLeave", cellLeave)
    b.i = i
    return b
end

local function sizeCell(b, cell)
    if b.sized == cell then return end
    b.sized = cell
    b.tile:SetDesaturated(game.level == "hard")
    b:SetSize(cell, cell)
    Addon.UIKit.Type(b.num, floor(cell * 0.62), nil, nil, "OUTLINE")
    b.mine:SetSize(floor(cell * 0.82), floor(cell * 0.82))
    b.boom:SetSize(floor(cell * 1.25), floor(cell * 1.25))
    b.flag:SetSize(floor(cell * .91), floor(cell * .91))
    b.cross:SetSize(floor(cell * 0.62), floor(cell * 0.62))
end

local HEAD, TABS, HUD, FOOT, PAD = 38, 34, 44, 50, 16

function newGame(level, retry)
    local s = store()
    level = LEVELS[level or ""] and level or s.level
    if win.paused then win:Resume(true) end
    if game then flush() end
    clearMark()
    win.card:Close()
    chordHide()
    wipe(held)
    win.gesture, win.gestureDid = nil, nil
    s.level = level
    local L = LEVELS[level]
    game = { level = level, cols = L.cols, rows = L.rows, mines = L.mines, cells = {}, opened = 0, flags = 0,
        anim = {}, animN = 0, elapsed = 0 }
    for i = 1, L.cols * L.rows do
        local c = { n = 0 }
        if retry then
            local old = retry.cells[i]
            c.mine, c.n, c.flag = old.mine, old.n, old.flag
            if c.flag then game.flags = game.flags + 1 end
            if old.open and not c.mine and old.dugAt ~= retry.turn then
                c.open = true
                game.opened = game.opened + 1
            end
        end
        game.cells[i] = c
    end
    local cell = L.cell
    local bw, bh = L.cols * cell, L.rows * cell
    win:SetSize(max(420, bw + PAD * 2 + 8), HEAD + TABS + 6 + HUD + 10 + bh + 8 + 8 + FOOT)
    win.frame:SetSize(bw + 8, bh + 8)
    for i = 1, L.cols * L.rows do
        local b = win.cells[i]
        if not b then
            b = newCell(win.board, i)
            win.cells[i] = b
        end
        sizeCell(b, cell)
        b:ClearAllPoints()
        local c, r = (i - 1) % L.cols, floor((i - 1) / L.cols)
        b:SetPoint("TOPLEFT", c * cell, -r * cell)
        -- a faint chequer so rows and columns are easy to follow
        b.shade = (c + r) % 2 == 0 and .95 or .82
        b.hot, b.code = nil, nil
        b:Show()
    end
    for i = L.cols * L.rows + 1, #win.cells do win.cells[i]:Hide() end
    win.board:SetSize(bw, bh)
    local trim = FIELD[level].trim
    Kit.EdgeColor(win.frame, trim, .88)
    for _, t in ipairs(win.frame.rivets) do t:SetVertexColor(trim[1], trim[2], trim[3]) end
    if retry then win.progress:SetColorTexture(.3, .88, .91, 1)
    else win.progress:SetColorTexture(1, .73, .28, 1) end
    setProgress(game, game.opened)
    if win.levels.current ~= level then win.levels:Select(level) end
    if retry then
        game.practice, game.laid, game.started = true, true, true
        mark(retry.lastDig, EMBER, true)
        clockGo(game)
        win.startClock()
    end
    setFace("idle")
    paintAll()
    Games.Notify("mines")
end

local function rivet(parent, point, x, y)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetTexture(TEX .. "ui-dot")
    t:SetSize(6, 6)
    parent.rivets[#parent.rivets + 1] = t
    t:SetPoint(point, x, y)
end
local function plate(parent, alpha)
    local t = parent:CreateTexture(nil, "BACKGROUND", nil, 4)
    local p = Games.Plate
    t:SetColorTexture(p[1], p[2], p[3], alpha or 0.86)
    return t
end

local function build()
    local f = Kit.Window("FojjiCoreMinesweeper", "Goblin Minefield", 420, 520)
    Games.Dress(f, "mines")
    f:SetFrameStrata("DIALOG")
    win = f
    f.cells = {}
    snd.frame = f

    -- a dark band behind the level tabs so they read over the painting
    local band = plate(f, 0.86)
    band:SetPoint("TOPLEFT", 1, -(HEAD + 1))
    band:SetPoint("TOPRIGHT", -1, -(HEAD + 1))
    band:SetHeight(TABS)

    local defs = {}
    for _, k in ipairs(ORDER) do defs[#defs + 1] = { k, LEVELS[k].name } end
    f.ready = false
    f.levels = Kit.Tabs(f, defs, function(k) if f.ready and (not game or game.level ~= k) then newGame(k) end end)
    f.levels.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -(HEAD + TABS))
    rule:SetPoint("TOPRIGHT", -12, -(HEAD + TABS))
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)

    -- flags left, the goblin (new dig), the clock
    local hud = Games.Hud(f, { { "FLAGS LEFT", "flags", "LEFT" }, { "TIME", "time", "RIGHT" } })
    hud:SetPoint("TOPLEFT", PAD, -(HEAD + TABS + 6))
    hud:SetPoint("TOPRIGHT", -PAD, -(HEAD + TABS + 6))
    Kit.Edge(hud, BRASS, 0.55)
    f.hud = hud
    local flagIcon = hud:CreateTexture(nil, "ARTWORK")
    flagIcon:SetTexture(TEX .. "ms-flag", nil, nil, "TRILINEAR")
    flagIcon:SetSize(30, 30)
    flagIcon:SetPoint("LEFT", 8, 0)
    local glass = hud:CreateTexture(nil, "ARTWORK")
    glass:SetTexture(TEX .. "ms-hourglass", nil, nil, "TRILINEAR")
    glass:SetSize(26, 26)
    glass:SetPoint("RIGHT", -10, 0)
    local bf, bt = hud.blocks.flags, hud.blocks.time
    bf.label:ClearAllPoints() bf.label:SetPoint("TOPLEFT", hud, "TOPLEFT", 44, -5)
    bf.value:ClearAllPoints() bf.value:SetPoint("BOTTOMLEFT", hud, "BOTTOMLEFT", 44, 4)
    bt.label:ClearAllPoints() bt.label:SetPoint("TOPRIGHT", hud, "TOPRIGHT", -44, -5)
    bt.value:ClearAllPoints() bt.value:SetPoint("BOTTOMRIGHT", hud, "BOTTOMRIGHT", -44, 4)
    Kit.SetFont(bf.label, 11) Kit.SetFont(bt.label, 11)
    bf.label:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    bt.label:SetTextColor(SOFT[1], SOFT[2], SOFT[3])

    local face = CreateFrame("Button", nil, hud)
    face:SetSize(40, 40)
    face:SetPoint("CENTER")
    face.glow = face:CreateTexture(nil, "BACKGROUND", nil, -1)
    face.glow:SetTexture(TEX .. "glow-soft")
    face.glow:SetBlendMode("ADD")
    face.glow:SetVertexColor(1, 0.72, 0.30, 0.55)
    face.glow:SetPoint("TOPLEFT", -14, 14)
    face.glow:SetPoint("BOTTOMRIGHT", 14, -14)
    face.glow:Hide()
    face.ring = face:CreateTexture(nil, "BACKGROUND")
    face.ring:SetAllPoints()
    face.ring:SetTexture(TEX .. "ui-dot")
    face.ring:SetVertexColor(BRASS[1] * 0.5, BRASS[2] * 0.5, BRASS[3] * 0.5)
    face.trim = face:CreateTexture(nil, "BORDER")
    face.trim:SetTexture(TEX .. "ui-ring", nil, nil, "TRILINEAR")
    face.trim:SetAllPoints()
    face.icon = face:CreateTexture(nil, "ARTWORK")
    face.icon:SetPoint("TOPLEFT", 3, -3)
    face.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    face:SetScript("OnEnter", function(self)
        self.ring:SetVertexColor(BRASS[1], BRASS[2], BRASS[3])
        self.glow:Show()
        Kit.Tip(self, "New dig", "Start a new minefield.")
    end)
    face:SetScript("OnLeave", function(self)
        self.ring:SetVertexColor(BRASS[1] * 0.5, BRASS[2] * 0.5, BRASS[3] * 0.5)
        self.glow:Hide()
        if GameTooltip then GameTooltip:Hide() end
    end)
    face:SetScript("OnClick", function()
        snd.Play(856)
        newGame(game and game.level)
    end)
    f.face = face

    -- brass frame around the field
    local frame = CreateFrame("Frame", nil, f)
    frame:SetPoint("TOP", hud, "BOTTOM", 0, -10)
    Kit.Fill(frame, { 0.10, 0.08, 0.06 }, 1)
    Kit.Edge(frame, BRASS, 1)
    local drop = f:CreateTexture(nil, "BACKGROUND", nil, 5)
    drop:SetColorTexture(0, 0, 0, 0.45)
    drop:SetPoint("TOPLEFT", frame, "TOPLEFT", -3, 3)
    drop:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 3, -3)
    frame.rivets = {}
    rivet(frame, "TOPLEFT", 1, -1)
    rivet(frame, "TOPRIGHT", -1, -1)
    rivet(frame, "BOTTOMLEFT", 1, 1)
    rivet(frame, "BOTTOMRIGHT", -1, 1)
    f.frame = frame
    f.board = CreateFrame("Frame", nil, frame)
    f.board:SetPoint("CENTER")
    local track = frame:CreateTexture(nil, "ARTWORK")
    track:SetPoint("BOTTOMLEFT", 9, 1)
    track:SetPoint("BOTTOMRIGHT", -9, 1)
    track:SetHeight(3)
    track:SetColorTexture(.12, .09, .06, 1)
    f.progress = frame:CreateTexture(nil, "OVERLAY")
    f.progress:SetPoint("BOTTOMLEFT", 9, 1)
    f.progress:SetHeight(3)
    f.progress:Hide()
    -- dust and embers fly above the squares and never take clicks
    f.fx = CreateFrame("Frame", nil, f.board)
    f.fx:SetAllPoints()
    f.fx:SetFrameLevel(f.board:GetFrameLevel() + 6)
    if f.fx.SetClipsChildren then f.fx:SetClipsChildren(true) end
    f.cue = f.fx:CreateTexture(nil, "OVERLAY", nil, 4)
    f.cue:SetTexture(MEDIA .. "ms-chord", nil, nil, "TRILINEAR")
    f.cue:SetBlendMode("ADD")
    f.cue:Hide()
    f.focus = f.fx:CreateTexture(nil, "OVERLAY", nil, 3)
    f.focus:SetTexture(MEDIA .. "ms-chord", nil, nil, "TRILINEAR")
    f.focus:SetBlendMode("ADD")
    f.focus:Hide()

    -- footer: a line of help or the result, then the tally and the click switch, on a dark plate
    local foot = CreateFrame("Frame", nil, f)
    foot:SetPoint("BOTTOMLEFT", 1, 1)
    foot:SetPoint("BOTTOMRIGHT", -1, 1)
    foot:SetHeight(FOOT)
    plate(foot, 0.88):SetAllPoints()
    f.msg = Kit.Text(foot, 12, C.text, "CENTER")
    f.msg:SetPoint("TOPLEFT", 10, -7)
    f.msg:SetPoint("TOPRIGHT", -10, -7)
    f.foot = Kit.Text(foot, 11, SOFT, "LEFT")
    f.foot:SetPoint("BOTTOMLEFT", 14, 9)
    f.swap = Kit.Check(foot, "Swap clicks", function() return store().swap and true or false end, function(on)
        store().swap = on and true or nil
        paintFoot()
    end, "Left-click flags and right-click digs.")
    f.swap:SetPoint("BOTTOMRIGHT", -10, 5)
    f.practice = Kit.Button(foot, "Practice", 110, 23, function()
        if game and game.over and not game.won then newGame(game.level, game) end
    end)
    f.again = Kit.Button(foot, "Dig again", 110, 23, function()
        if game and game.over then newGame(game.level) end
    end, "primary")
    f.again:SetPoint("BOTTOMRIGHT", -10, 4)
    f.practice:SetPoint("RIGHT", f.again, "LEFT", -6, 0)

    f.loop = nil
    Games.Loop(f, step)
    f.card = Games.ResultCard(frame)
    -- Only the clock pauses here. The short tile animations are left to finish on their own, so
    -- the pause is given a stand-in loop and never stops (or is tripped by) the real one.
    Games.Pausable(f, {
        running = running,
        loop = { On = function() return false end, Start = function() end, Stop = function() end },
        cover = frame,
        hideBoard = true,
        theme = "mines",
        onPause = function()
            clockStop(game)
            chordHide()
            wipe(held)
            if f.mood == "worry" then setFace("idle") end
            paintHud()
        end,
        onResume = function()
            clockGo(game)
            paintHud()
        end,
    })
    -- ending a field lays a fresh one at the same level; an unfinished field is never counted
    Games.HeaderTools(f, { help = HELP, sound = snd, pause = true, endGame = {
        active = running,
        finish = function() newGame(game and game.level) end,
        ask = "End this game?",
        tip = "Leave this field and lay a fresh one.",
    } })

    -- the clock: one tick a second, only while the window is open
    local function tick()
        if running() and not f.paused then paintHud() end
    end
    function f.startClock()
        if not f.ticker and f:IsShown() then f.ticker = C_Timer.NewTicker(1, tick) end
    end
    f:HookScript("OnShow", function()
        f.startClock()
        if game then paintHud() paintFoot() end
        f.swap:Sync()
    end)
    f:HookScript("OnHide", function()
        if f.ticker then f.ticker:Cancel() f.ticker = nil end
        chordHide()
        wipe(held)
        f.gesture, f.gestureDid = nil, nil
        flush()
        if game and not game.over and f.mood == "worry" then setFace("idle") end
    end)
    Games.Window(f, "mines")
    f.levels:Select(store().level)
    f.ready = true
    newGame(store().level)
    return f
end

function MS.Toggle()
    if not win then build() win:Show() return end
    win:SetShown(not win:IsShown())
end
function MS.Open()
    if not win then build() end
    win:Show()
end

local function drawTile(t)
    if t.minesArt then return end
    local icon = t:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(TEX .. "ms-mine", nil, nil, "TRILINEAR")
    icon:SetSize(30, 30)
    icon:SetPoint("CENTER")
    t.minesArt = true
end

Games.Register({
    key = "mines", name = "Goblin Minefield", category = "classic", order = 30, players = "1",
    desc = "Clear the field without hitting a mine.",
    slash = { "mines", "minesweeper", "ms" },
    theme = "mines", cover = "cover-mines",
    draw = drawTile,
    open = function() MS.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        if not FojjiCoreDB then return nil end
        local s = store()
        local st = s.stats[s.level]
        local out = {}
        if st.best then
            out.stat = Addon.Tr("%s best %s"):format(LEVELS[s.level].name, clock(st.best))
        elseif st.played > 0 then
            out.stat = Addon.Tr("Won %d of %d"):format(st.won, st.played)
        end
        if running() then out.badge = "live" end
        return out
    end,
})

-- test hooks
function MS._state() return game end
function MS._win() return win end
function MS._click(i, b) click(i, b) end
function MS._new(level) if not win then build() end newGame(level) end
function MS._step(dt) if win and win.loop and win.loop:On() then win.loop:Tick(dt) end end
MS._tick = MS._step
function MS._played() return game and played(game) or 0 end
function MS._cell(i) return win and win.cells[i] end
