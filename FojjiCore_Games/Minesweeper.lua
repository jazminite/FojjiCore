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
    if not Games.Motion() then
        if kind == "flag" then g.cells[i].late = nil end
        if kind == "blast" then g.cells[i].scorch = true end
        if kind ~= "card" then return end
        delay = 0
    end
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

local function step(dt, loop)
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
    if puffStep(dt) then busy = true end
    if not busy then loop:Stop() end
end

-- everything still waiting happens at once (the window is closing, or a new dig starts)
local function flush()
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
        g.animN = 0
    end
    if win.shake then win.shake = nil settleFrame() end
    puffClear()
    if win.loop then win.loop:Stop() end
    if g then paintAll() end
    if card then showCard() end
end

---------------------------------------------------------------- playing

local function finish(won, at)
    local g = game
    clockStop(g)
    g.over, g.won = true, won
    g.time = g.elapsed
    local s = store()
    local st = s.stats[g.level]
    st.played = st.played + 1
    local size = g.cols
    local ac, ar = (at - 1) % size, floor((at - 1) / size)
    if won then
        st.won = st.won + 1
        g.oldBest = st.best
        if not st.best or g.time < st.best then st.best = g.time g.record = true end
        -- flags pop up on the mines you never marked, rippling out from the last dig
        for i, cell in ipairs(g.cells) do
            if cell.mine and not cell.flag then
                cell.flag, cell.late = true, true
                local c, r = (i - 1) % size, floor((i - 1) / size)
                queue(i, 0.10 + min(0.7, math.sqrt((c - ac) ^ 2 + (r - ar) ^ 2) * 0.045), "flag")
            end
        end
        g.flags = g.mines
        g.line = LINES.win[random(#LINES.win)]
        setFace("win")
        snd.Play("jewel-end")
        queue(at, 1.0, "card")
    else
        g.line = LINES.lose[random(#LINES.lose)]
        setFace("lose")
        snd.Play("sb-explode")
        win.shake = Games.Motion() and 0.22 or nil
        g.cells[at].scorch = true
        puff(at, 8, true)
        -- the other mines go off one after another, nearest first
        local n = 0
        for i, cell in ipairs(g.cells) do
            if cell.mine and i ~= at and not cell.flag then
                local c, r = (i - 1) % size, floor((i - 1) / size)
                n = n + 1
                queue(i, 0.15 + min(1.3, math.sqrt((c - ac) ^ 2 + (r - ar) ^ 2) * 0.07), "blast")
            end
        end
        if win.loop then win.loop:Start() end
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
    local stepN, total = 0, 0
    local cols, rows = g.cols, g.rows
    while #wave > 0 do
        wipe(nextWave)
        for _, j in ipairs(wave) do
            local c = g.cells[j]
            if not c.open and not c.flag and not c.mine then
                c.open = true
                total = total + 1
                g.opened = g.opened + 1
                if stepN > 0 then queue(j, min(0.5, stepN * 0.035), "open") end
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
    if button == "RightButton" then
        if cell.open then return end
        cell.flag = not cell.flag
        g.flags = g.flags + (cell.flag and 1 or -1)
        snd.Play("arc-click")
        paintCell(i)
        if cell.flag then Games.Pop(win.cells[i].flag, 1.4, 0.18) end
        paintHud()
        win.hud:Pop("flags")
        return
    end
    -- Digging a marked square must not deal the field or start the clock.
    if cell.flag or (button == "chord" and not cell.open) then return end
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
            else
                Games.Pop(win.cells[i].num, 1.3, 0.16)
            end
        end
    else
        dug = open(i)
    end
    if dug > 0 and not g.over then
        snd.Play(dug > 6 and "arc-resolve" or "arc-chalk")
    end
    paintAll()
end

---------------------------------------------------------------- chord highlight
-- A number inspects its neighbours on hover. Only shown numbers and flags
-- count here. A matching flag count is never a guarantee of safety.
local FOCUS = { { 1, .78, .34 }, { .38, .83, 1 }, { 1, .31, .18 } }
local function pressOn(j)
    local c = game.cells[j]
    if not c.open and not c.flag then
        win.targets = win.targets + 1
        c.press = win.focus
        paintCell(j)
    end
end
local function pressOff(j)
    local c = game.cells[j]
    if c.press then c.press = nil paintCell(j) end
end
local function chordHide()
    if not (win and win.chordAt) then return end
    local i = win.chordAt
    win.chordAt, win.focus, win.inspect = nil, nil, nil
    if game and game.cells[i] then around(i, pressOff) paintFoot() end
end
local function chordShow(i)
    chordHide()
    local g = game
    if not g or g.over then return end
    local cell = g.cells[i]
    if not (cell and cell.open and not cell.pending and cell.n > 0) or win.paused then return end
    chordFlags = 0
    around(i, countFlag)
    local need = cell.n - chordFlags
    win.chordAt, win.targets = i, 0
    win.focus = need == 0 and 2 or need < 0 and 3 or 1
    around(i, pressOn)
    local tally = ("%d/%d flagged"):format(chordFlags, cell.n)
    if need < 0 then
        win.inspect = FDJ.Paint("bad", tally .. "  ·  Too many flags")
    elseif win.targets > 0 then
        if need == 0 then
            local verb = store().swap and "Right-click" or "Click"
            win.inspect = tally .. "  ·  " .. verb .. " to dig " .. win.targets .. (win.targets == 1 and " square" or " squares")
        else
            win.inspect = tally .. "  ·  " .. need .. (need == 1 and " more flag needed" or " more flags needed")
        end
    end
    if win.inspect then paintFoot() end
end

---------------------------------------------------------------- drawing

function setFace(mood)
    if not win or win.mood == mood then return end
    win.mood = mood
    local file = mood == "win" and "mf-clear" or mood == "lose" and "mf-blast"
        or mood == "worry" and "mf-panic" or "mf-tinker"
    win.face.icon:SetTexture(MEDIA .. file, nil, nil, "TRILINEAR")
    if mood == "win" or mood == "lose" then
        Games.Pop(win.face, 1.09, 0.21)
        if mood == "win" then Games.Glint(win.face, "gold", 44, true) end
    end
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
        if b.face ~= "tile" then b.face = "tile" b.tile:SetTexture(MEDIA .. "mf-plate") end
        local v = cell.press and 0.60 or hot and 1 or b.shade
        b.tile:SetVertexColor(v, v, v * (hot and 0.87 or 1))
    else
        if b.face ~= "open" then b.face = "open" b.tile:SetTexture(MEDIA .. "mf-earth") end
        if cell.mine and g.boom == i then b.tile:SetVertexColor(1, 0.45, 0.35) else b.tile:SetVertexColor(1, 1, 1) end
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
        local tex, col = pressTex(b), FOCUS[cell.press]
        tex:SetVertexColor(col[1], col[2], col[3])
        tex:Show()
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
    local foot = ("%d × %d   ·   %d mines   ·   Best  %s   ·   Wins  %d/%d"):format(
        L.cols, L.rows, L.mines, st.best and clock(st.best) or "-", st.won, st.played)
    if win.footText ~= foot then win.footText = foot win.foot:SetText(foot) end
    local msg
    if g.over then
        if g.won then
            msg = FDJ.Paint("good", g.line)
        else
            msg = FDJ.Paint("bad", g.line) .. "   Click the goblin to restart."
        end
    elseif win.inspect then
        msg = win.inspect
    elseif g.laid then
        local left = g.cols * g.rows - g.mines - g.opened
        msg = left == 1 and "1 safe square left" or (left .. " safe squares left")
    else
        msg = s.swap and "Right-click to dig  ·  Left-click to flag  ·  First dig is safe"
            or "Left-click to dig  ·  Right-click to flag  ·  First dig is safe"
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
    if g.record then
        second = g.oldBest and ("Your old best here was " .. clock(g.oldBest)) or "Your first clear of this field"
    else
        second = "Your best here is " .. clock(s.stats[g.level].best or g.time)
    end
    local buttons = { { "Look at the field" }, { "Dig again", function() newGame(game and game.level) end } }
    win.card:Open({
        title = "Field cleared!", tone = "win", big = clock(g.time),
        lines = { L.name .. "  ·  " .. L.sub, second, table.concat(bests, "  ·  ") },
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
    if self.hot then chordShow(self.i) end
end
local function cellEnter(self)
    self.hot = true
    chordShow(self.i)
    if game and self.i <= #game.cells then paintCell(self.i) end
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
    b.mine:SetTexture(MEDIA .. "mf-bomb", nil, nil, "TRILINEAR")
    b.mine:SetPoint("CENTER")
    b.mine:Hide()
    b.boom = b:CreateTexture(nil, "OVERLAY", nil, 1)
    b.boom:SetTexture(TEX .. "ms-boom", nil, nil, "TRILINEAR")
    b.boom:SetPoint("CENTER")
    b.boom:SetBlendMode("ADD")
    b.boom:Hide()
    b.flag = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.flag:SetTexture(MEDIA .. "mf-flag", nil, nil, "TRILINEAR")
    b.flag:SetPoint("CENTER")
    b.flag:Hide()
    b.cross = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.cross:SetTexture(TEX .. "wp-cancel", nil, nil, "TRILINEAR")
    b.cross:SetVertexColor(1, 0.3, 0.25)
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
    b:SetSize(cell, cell)
    b.num:SetFont(FDJ.Font(), floor(cell * 0.62), "OUTLINE")
    b.mine:SetSize(cell - 4, cell - 4)
    b.boom:SetSize(floor(cell * 1.5), floor(cell * 1.5))
    b.flag:SetSize(cell - 2, cell - 2)
    b.cross:SetSize(floor(cell * 0.62), floor(cell * 0.62))
end

local HEAD, TABS, HUD, FOOT, PAD = 38, 34, 44, 50, 16

function newGame(level)
    local s = store()
    level = LEVELS[level or ""] and level or s.level
    if win.paused then win:Resume(true) end
    if game then flush() end
    win.card:Close()
    chordHide()
    wipe(held)
    win.gesture, win.gestureDid = nil, nil
    s.level = level
    local L = LEVELS[level]
    game = { level = level, cols = L.cols, rows = L.rows, mines = L.mines, cells = {}, opened = 0, flags = 0,
        anim = {}, animN = 0, elapsed = 0 }
    for i = 1, L.cols * L.rows do game.cells[i] = { n = 0 } end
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
        b.shade = (c + r) % 2 == 0 and 0.86 or 0.78
        b.hot, b.code = nil, nil
        b:Show()
    end
    for i = L.cols * L.rows + 1, #win.cells do win.cells[i]:Hide() end
    win.board:SetSize(bw, bh)
    if win.levels.current ~= level then win.levels:Select(level) end
    setFace("idle")
    paintAll()
    Games.Notify("mines")
end

local function rivet(parent, point, x, y)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetTexture(TEX .. "ui-dot")
    t:SetSize(4, 4)
    t:SetVertexColor(0.95, 0.80, 0.45)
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
    f.levels.first:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -(HEAD + TABS))
    rule:SetPoint("TOPRIGHT", -12, -(HEAD + TABS))
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)

    -- flags left, the goblin (new dig), the clock
    local hud = Games.Hud(f, { { "FLAGS LEFT", "flags", "LEFT" }, { "TIME", "time", "RIGHT" } })
    hud:SetPoint("TOPLEFT", PAD, -(HEAD + TABS + 6))
    hud:SetPoint("TOPRIGHT", -PAD, -(HEAD + TABS + 6))
    hud.plate:SetColorTexture(0.070, 0.074, 0.101, 0.93)
    Kit.Edge(hud, BRASS, 0.60)
    f.hud = hud
    local flagIcon = hud:CreateTexture(nil, "ARTWORK")
    flagIcon:SetTexture(MEDIA .. "mf-flag", nil, nil, "TRILINEAR")
    flagIcon:SetSize(30, 30)
    flagIcon:SetPoint("LEFT", 8, 0)
    local glass = hud:CreateTexture(nil, "ARTWORK")
    glass:SetTexture(MEDIA .. "mf-watch", nil, nil, "TRILINEAR")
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
    face:SetSize(54, 48)
    face:SetPoint("CENTER")
    face.glow = face:CreateTexture(nil, "BACKGROUND", nil, -1)
    face.glow:SetTexture(TEX .. "glow-soft")
    face.glow:SetBlendMode("ADD")
    face.glow:SetVertexColor(1, 0.72, 0.30, 0.55)
    face.glow:SetPoint("TOPLEFT", -14, 14)
    face.glow:SetPoint("BOTTOMRIGHT", 14, -14)
    face.glow:Hide()
    face.ring = face:CreateTexture(nil, "BACKGROUND")
    face.ring:SetPoint("CENTER")
    face.ring:SetSize(40, 40)
    face.ring:SetTexture(TEX .. "ui-dot")
    face.ring:SetVertexColor(0.085, 0.048, 0.046)
    face.icon = face:CreateTexture(nil, "ARTWORK")
    face.icon:SetPoint("CENTER", 0, 1)
    face.icon:SetSize(54, 54)
    for _, side in ipairs({ -1, 1 }) do
        local stripe = hud:CreateTexture(nil, "ARTWORK")
        stripe:SetColorTexture(0.92, 0.69, 0.32, 0.41)
        stripe:SetPoint("CENTER", hud, "CENTER", side * 63, 0)
        stripe:SetSize(40, 1)
        for i = 0, 1 do
            local pin = hud:CreateTexture(nil, "ARTWORK")
            pin:SetColorTexture(1, 0.77, 0.33, i == 0 and 0.82 or 0.35)
            pin:SetSize(2, i == 0 and 9 or 5)
            pin:SetPoint("CENTER", hud, "CENTER", side * (34 + 5 * i), 0)
        end
    end
    face:SetScript("OnEnter", function(self)
        self.ring:SetVertexColor(BRASS[1], BRASS[2], BRASS[3])
        self.glow:Show()
        Kit.Tip(self, "New dig", "Start a new minefield.")
    end)
    face:SetScript("OnLeave", function(self)
        self.ring:SetVertexColor(0.085, 0.048, 0.046)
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
    rivet(frame, "TOPLEFT", 1, -1)
    rivet(frame, "TOPRIGHT", -1, -1)
    rivet(frame, "BOTTOMLEFT", 1, 1)
    rivet(frame, "BOTTOMRIGHT", -1, 1)
    f.frame = frame
    f.board = CreateFrame("Frame", nil, frame)
    f.board:SetPoint("CENTER")
    -- dust and embers fly above the squares and never take clicks
    f.fx = CreateFrame("Frame", nil, f.board)
    f.fx:SetAllPoints()
    f.fx:SetFrameLevel(f.board:GetFrameLevel() + 6)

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
    f.foot:SetPoint("RIGHT", f.swap, "LEFT", -8, 0)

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
    icon:SetTexture(MEDIA .. "mf-tinker", nil, nil, "TRILINEAR")
    icon:SetSize(36, 36)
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
            out.stat = LEVELS[s.level].name .. " best " .. clock(st.best)
        elseif st.played > 0 then
            out.stat = ("Won %d of %d"):format(st.won, st.played)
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
