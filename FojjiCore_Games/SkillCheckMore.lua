local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
local SK = Games.SkillCheck
if not (FDJ and SK and SK.Kit) then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Skill Check, more mini-games: Sequence, Digits, Pattern, Ink and Typing. Each is one table, made the
-- same way as the ones in SkillCheckRounds.lua (see the top of that file), and each gets a little harder
-- the further into a run it comes up. They are added after the others, so the order on the wire holds.
local K = SK.Kit
local Score, FX = SK.Score, SK.FX
local SW, SH = SK.SW, SK.SH
local floor, min, max = math.floor, math.min, math.max
local GOOD, BAD, ACCENT = SK.Good, SK.Bad, SK.Accent
local INK = K.ink
local bigDisc, put, text, setText, act, add, style = K.bigDisc, K.put, K.text, K.setText, K.act, K.add, K.style
local icon, unit, clamp, curve, pct = K.icon, K.unit, K.clamp, K.curve, K.pct
local spring = SK.Spring
local Z_X, Z_Y, Z_S = SK.IntroZone.x, SK.IntroZone.y, SK.IntroZone.size
local DARK, MID = { 0.16, 0.17, 0.22 }, { 0.24, 0.27, 0.35 }

local function paintFill(tex, c, a) tex:SetColorTexture(c[1], c[2], c[3], a or 1) end

-- ---------------------------------------------------------------- scoring
-- how much of a number was remembered: the longest run of digits in the right order, against the
-- longer of the two numbers, squared so that a near miss is far better than half right
function Score.digits(want, got)
    local n, m = #want, #got
    if n == 0 or m == 0 then return 0, 0 end
    local prev = {}
    for j = 0, m do prev[j] = 0 end
    for i = 1, n do
        local cur = { [0] = 0 }
        local a = want:byte(i)
        for j = 1, m do
            if a == got:byte(j) then cur[j] = prev[j - 1] + 1 else cur[j] = max(prev[j], cur[j - 1]) end
        end
        prev = cur
    end
    local same = prev[m]
    local frac = same / max(n, m)
    return pct(frac * frac), same
end
-- tiles found, less what picking blind would find
function Score.pattern(hits, n, cells)
    local blind = n * n / cells
    return pct((hits - blind) / (n - blind))
end
-- one word: right or nothing, and faster is better
function Score.inkOne(right, secs)
    if not right then return 0 end
    return 0.6 + 0.4 * curve(secs, 0.6, 1.2, 2.5)
end
-- how much of the line was typed, and how fast: full marks from 66 words a minute (5.5 letters a second)
function Score.typing(frac, perSec)
    return pct(clamp(frac, 0, 1) * (0.35 + 0.65 * clamp((perSec - 1) / 4.5, 0, 1)))
end

-- ---------------------------------------------------------------- Sequence
local SQ_PAD, SQ_GAP, SQ_LEAD = 96, 12, 0.5
local SQ_SIDE = 3 * SQ_PAD + 2 * SQ_GAP
local SQ_X0, SQ_Y0 = (SW - SQ_SIDE) / 2, (SH - SQ_SIDE) / 2 + 10
local function padsText(a, b)
    if a >= b then return "all " .. b .. " pads" end
    return a .. " of " .. b .. " pads"
end
-- the pad that is lit this moment while the sequence plays
local function padLit(r)
    local p = r.p
    local t = r.t - SQ_LEAD
    if r.state ~= "show" or t < 0 then return nil end
    local k = floor(t / p.beat) + 1
    if k > p.n or t - (k - 1) * p.beat > p.beat * 0.7 then return nil end
    return p.seq[k]
end
local function padsEnd(r)
    SK.Done(r, Score.chimp(r.next - 1, r.p.n), padsText(r.next - 1, r.p.n), padsText(r.p.n, r.p.n))
end
add({
    key = "sequence", name = "Sequence", prompt = "Repeat the flashing pattern.",
    make = function(rng, level)
        level = level or 0
        local n = 5 + min(3, level) + rng(0, 1)
        local seq = {}
        for i = 1, n do
            local pad = rng(1, 9)
            if pad == seq[i - 1] then pad = pad % 9 + 1 end
            seq[i] = pad
        end
        local beat = max(0.42, 0.56 - 0.03 * level)
        return { n = n, seq = seq, beat = beat, show = SQ_LEAD + n * beat }
    end,
    time = function(p) return p.show + 3 + p.n * 1.1 end,
    start = function(r) r.state, r.next = "show", 1 end,
    step = function(r)
        if r.state == "show" and r.t >= r.p.show then r.state = "play" end
    end,
    act = function(r, what, pad)
        if what ~= "pad" or r.done or r.state ~= "play" then return end
        local p = r.p
        if pad == p.seq[r.next] then
            r.next = r.next + 1
            SK.Play("step")
            if r.next > p.n then padsEnd(r) end
        else
            r.wrong = pad
            padsEnd(r)
        end
    end,
    timeout = padsEnd,
    build = function(v)
        v.pads = {}
        for i = 1, 9 do
            local col, row = (i - 1) % 3, floor((i - 1) / 3)
            local b = CreateFrame("Button", nil, v)
            b:SetSize(SQ_PAD, SQ_PAD)
            b:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", SQ_X0 + col * (SQ_PAD + SQ_GAP), SQ_Y0 + (2 - row) * (SQ_PAD + SQ_GAP))
            b.fill = b:CreateTexture(nil, "BACKGROUND")
            b.fill:SetAllPoints()
            b.glow = b:CreateTexture(nil, "ARTWORK")
            b.glow:SetAllPoints()
            b.glow:SetColorTexture(1, 1, 1, 1)
            b.glow:SetAlpha(0)
            b:SetScript("OnMouseDown", function(self, button)
                if button ~= "LeftButton" then return end
                local r = v.r
                local was = r and v.live and not r.done and r.state == "play" and r.next
                act(v, "pad", i)
                if not was then return end
                if r.next > was then
                    FX.Flash(self.glow, 0.6, 0.28)
                    Games.Pop(self, 1.06, 0.14)
                elseif r.wrong == i then
                    FX.Shake(self)
                end
            end)
            v.pads[i] = b
        end
        v.say = text(v, 20, INK, SW / 2, 26)
    end,
    paint = function(v, r)
        local state = r.done and "done" or r.state
        local lit = padLit(r)
        if v.shownFor == r and v.state == state and v.lit == lit then return end
        if lit and (v.lit ~= lit or v.shownFor ~= r) then SK.Play("tick") end
        v.shownFor, v.state, v.lit, v.rev = r, state, lit, nil
        for i = 1, 9 do
            local fill = v.pads[i].fill
            if state == "done" and r.wrong == i then
                paintFill(fill, BAD, 0.85)
            elseif lit == i then
                paintFill(fill, ACCENT)
            else
                paintFill(fill, state == "play" and MID or DARK)
            end
        end
        setText(v.say, state == "show" and "Watch" or state == "play" and "Your turn" or "")
    end,
})
-- Sequence: four tiles light up one after another. At the end the whole sequence plays back in green.
style("sequence", {
    revealTime = 1.1,
    intro = function(I, t)
        icon(I, Z_X - 170, Z_Y, 64 * spring(t / 0.3), 1)
        local now = floor(max(0, t - 0.3) / 0.28) % 4 + 1
        for i = 1, 4 do
            local b = I.bars[i]
            b:SetSize(46, 46)
            if i == now and t >= 0.3 then paintFill(b, ACCENT) else b:SetColorTexture(0.26, 0.30, 0.42, 1) end
            put(b, I, Z_X - 70 + (i - 1) * 54, Z_Y)
            b:Show()
        end
    end,
    reveal = function(v, r, k)
        local p = r.p
        local now = k < 1 and p.seq[min(p.n, floor(k * p.n) + 1)] or 0
        if v.rev == now then return end
        v.rev = now
        for i = 1, 9 do
            local fill = v.pads[i].fill
            if now == i then
                paintFill(fill, GOOD)
            elseif r.wrong == i then
                paintFill(fill, BAD, 0.85)
            else
                paintFill(fill, DARK)
            end
        end
    end,
})

-- ---------------------------------------------------------------- Digits
-- "48291305" -> "482 913 05": easier to read, and it can go onto two lines on a narrow result card
local function grouped(s)
    return (s:gsub("(...)", "%1 "):gsub(" $", ""))
end
SK.Grouped = grouped
local DIGIT_KEY = { BACKSPACE = "back", DELETE = "back", ENTER = "lock" }
for i = 0, 9 do
    DIGIT_KEY[tostring(i)] = tostring(i)
    DIGIT_KEY["NUMPAD" .. i] = tostring(i)
end
local function digitsEnd(r)
    local p = r.p
    if r.typed == "" then return SK.Done(r, 0, "No answer", grouped(p.digits)) end
    SK.Done(r, (Score.digits(p.digits, r.typed)), grouped(r.typed), grouped(p.digits))
end
add({
    key = "digits", name = "Digits", prompt = "Remember the number, then type it in.",
    make = function(rng, level)
        local n = 6 + min(4, level or 0) + rng(0, 1)
        local d = {}
        for i = 1, n do
            local x = rng(i == 1 and 1 or 0, 9)
            -- never the same digit three times running
            if x == d[i - 1] and x == d[i - 2] then x = (x + 3) % 10 end
            d[i] = x
        end
        return { n = n, digits = table.concat(d), show = 1.2 + 0.32 * n }
    end,
    time = function(p) return p.show + 4 + p.n * 0.9 end,
    start = function(r) r.state, r.typed = "show", "" end,
    step = function(r)
        if r.state == "show" and r.t >= r.p.show then r.state = "type" end
    end,
    wantsKey = function(r, key) return r.state == "type" and DIGIT_KEY[key] ~= nil end,
    act = function(r, what, d)
        if r.done or r.state ~= "type" then return end
        if what == "key" then
            d = DIGIT_KEY[d]
            if not d then return end
            what = (d == "back" or d == "lock") and d or "digit"
        end
        if what == "digit" then
            if #r.typed < r.p.n then
                r.typed = r.typed .. d
                SK.Play("tap")
            end
        elseif what == "back" then
            r.typed = r.typed:sub(1, -2)
        elseif what == "lock" then
            if r.typed ~= "" then digitsEnd(r) end
        end
    end,
    timeout = digitsEnd,
    build = function(v)
        v.big = text(v, 72, C.white, SW / 2, SH - 150)
        v.truth = text(v, 34, GOOD, SW / 2, SH - 232)
        v.keys = {}
        for i = 1, 10 do
            local d = tostring(i % 10)
            local b = Kit.Button(v, d, 64, 56, function() act(v, "digit", d) end)
            b:SetPoint("CENTER", v, "BOTTOMLEFT", SW / 2 + (i - 5.5) * 72, 156)
            if b.label then Kit.SetFont(b.label, 24) end
            v.keys[i] = b
        end
        local back = Kit.Button(v, "Delete", 130, 46, function() act(v, "back") end)
        back:SetPoint("CENTER", v, "BOTTOMLEFT", SW / 2 - 96, 84)
        if back.label then Kit.SetFont(back.label, 16) end
        v.keys[11] = back
        v.keys[12] = K.lockButton(v, SW / 2 + 76, 84, function() act(v, "lock") end)
    end,
    paint = function(v, r)
        local state = r.done and "done" or r.state
        local typed = r.typed or ""
        if v.shownFor == r and v.state == state and v.typed == typed then return end
        local turned = v.shownFor ~= r or v.state ~= state
        v.shownFor, v.state, v.typed = r, state, typed
        local p = r.p
        if state == "show" then
            v.big:SetTextColor(1, 1, 1)
            setText(v.big, grouped(p.digits))
        elseif state == "type" then
            v.big:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
            setText(v.big, grouped(typed .. ("_"):rep(p.n - #typed)))
        else
            SK.Tone(v.big, r.acc or 0)
            setText(v.big, typed ~= "" and grouped(typed) or "No answer")
        end
        if turned then
            setText(v.truth, "")
            v.truth:SetAlpha(1)
            if state ~= "done" then FX.PopIn(v.big, 0, 1.1) end
            for i, b in ipairs(v.keys) do
                b:SetShown(state == "type")
                if state == "type" then FX.Fade(b, 0.12, 0.02 + (i - 1) * 0.012) end
            end
        end
    end,
})
-- Digits: the keys of a pad pop out in a row. At the end the true number arrives under yours.
style("digits", {
    revealTime = 0.5,
    intro = function(I, t)
        icon(I, Z_X, Z_Y + 12, Z_S * spring(t / 0.3), 1)
        for i = 1, 7 do
            local d = I.dots[i]
            local s = 16 * spring((t - 0.25 - (i - 1) * 0.09) / 0.22)
            d:SetShown(s > 1)
            if s > 1 then
                d:SetSize(s, s)
                put(d, I, Z_X + (i - 4) * 26, Z_Y - 62)
            end
        end
    end,
    reveal = function(v, r, k)
        setText(v.truth, grouped(r.p.digits))
        v.truth:SetAlpha(k)
    end,
})

-- ---------------------------------------------------------------- Pattern
local PT_N, PT_CELL, PT_GAP = 5, 62, 8
local PT_CELLS = PT_N * PT_N
local PT_SIDE = PT_N * PT_CELL + (PT_N - 1) * PT_GAP
local PT_X0, PT_Y0 = (SW - PT_SIDE) / 2, (SH - PT_SIDE) / 2 - 4
local function tilesText(a, b)
    if a >= b then return "all " .. b .. " tiles" end
    return a .. " of " .. b .. " tiles"
end
local function patternEnd(r)
    local p = r.p
    local hits = 0
    for i in pairs(r.picked) do
        if p.lit[i] then hits = hits + 1 end
    end
    r.hits = hits
    if r.count == 0 then return SK.Done(r, 0, "No answer", tilesText(p.n, p.n)) end
    SK.Done(r, Score.pattern(hits, p.n, PT_CELLS), tilesText(hits, p.n), tilesText(p.n, p.n))
end
add({
    key = "pattern", name = "Pattern", prompt = "Pick the tiles that lit up.",
    make = function(rng, level)
        local n = 7 + min(4, level or 0) + rng(0, 1)
        local lit, free = {}, {}
        for i = 1, PT_CELLS do free[i] = i end
        for _ = 1, n do lit[table.remove(free, rng(1, #free))] = true end
        return { n = n, lit = lit, show = 1.3 + 0.12 * n }
    end,
    time = function(p) return p.show + 3 + p.n * 0.9 end,
    start = function(r) r.state, r.picked, r.count = "show", {}, 0 end,
    step = function(r)
        if r.state == "show" and r.t >= r.p.show then r.state = "pick" end
    end,
    act = function(r, what, cell)
        if what ~= "cell" or r.done or r.state ~= "pick" then return end
        if r.picked[cell] then
            r.picked[cell], r.count = nil, r.count - 1
        else
            r.picked[cell], r.count = true, r.count + 1
            SK.Play("tap")
        end
        if r.count >= r.p.n then patternEnd(r) end
    end,
    timeout = patternEnd,
    build = function(v)
        v.cells = {}
        for i = 1, PT_CELLS do
            local col, row = (i - 1) % PT_N, floor((i - 1) / PT_N)
            local b = CreateFrame("Button", nil, v)
            b:SetSize(PT_CELL, PT_CELL)
            b:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", PT_X0 + col * (PT_CELL + PT_GAP), PT_Y0 + (PT_N - 1 - row) * (PT_CELL + PT_GAP))
            b.fill = b:CreateTexture(nil, "BACKGROUND")
            b.fill:SetAllPoints()
            b:SetScript("OnMouseDown", function(self, button)
                if button ~= "LeftButton" then return end
                act(v, "cell", i)
                Games.Pop(self, 1.08, 0.12)
            end)
            v.cells[i] = b
        end
        v.left = text(v, 56, C.white, SW - 104, SH / 2 + 10)
        v.leftSay = text(v, 14, INK, SW - 104, SH / 2 - 34)
    end,
    paint = function(v, r)
        local state = r.done and "done" or r.state
        if v.shownFor == r and v.state == state and v.count == r.count then return end
        local turned = v.shownFor ~= r or v.state ~= state
        v.shownFor, v.state, v.count = r, state, r.count
        local p = r.p
        for i = 1, PT_CELLS do
            local fill = v.cells[i].fill
            local lit, picked = p.lit[i], r.picked and r.picked[i]
            if state == "show" then
                if lit then fill:SetColorTexture(0.92, 0.94, 0.98, 1) else paintFill(fill, DARK) end
            elseif state == "pick" then
                paintFill(fill, picked and ACCENT or MID)
            elseif picked then
                paintFill(fill, lit and GOOD or BAD, lit and 1 or 0.85)
            else
                paintFill(fill, DARK)
            end
            if turned and state == "show" and lit then FX.PopIn(v.cells[i], 0, 1.1) end
        end
        local left = state == "pick" and max(0, p.n - (r.count or 0)) or nil
        setText(v.left, left and tostring(left) or "")
        setText(v.leftSay, left and "to pick" or "")
    end,
})
-- Pattern: a little grid fills in tile by tile. At the end the tiles you missed come up faintly.
local PT_SHOW = { 1, 3, 5, 7, 8 }
style("pattern", {
    revealTime = 0.6,
    intro = function(I, t)
        icon(I, Z_X - 150, Z_Y, 64 * spring(t / 0.3), 1)
        local lit = floor(max(0, t - 0.3) / 0.18)
        for i = 1, 9 do
            local b = I.bars[i]
            local on = false
            for k = 1, min(lit, #PT_SHOW) do
                if PT_SHOW[k] == i then on = true end
            end
            b:SetSize(34, 34)
            if on then paintFill(b, ACCENT) else b:SetColorTexture(0.26, 0.30, 0.42, 1) end
            put(b, I, Z_X - 20 + ((i - 1) % 3) * 40, Z_Y + 40 - floor((i - 1) / 3) * 40)
            b:Show()
        end
    end,
    reveal = function(v, r, k)
        local p = r.p
        for i = 1, PT_CELLS do
            if p.lit[i] and not (r.picked and r.picked[i]) then
                v.cells[i].fill:SetColorTexture(GOOD[1], GOOD[2], GOOD[3], 0.12 + 0.38 * k)
            end
        end
    end,
})

-- ---------------------------------------------------------------- Ink
-- A colour's name written in another colour: click the colour you see, not the one you read.
local INKS = {
    { "Red", 0.96, 0.28, 0.26 }, { "Blue", 0.32, 0.55, 1.00 }, { "Green", 0.30, 0.82, 0.38 },
    { "Yellow", 1.00, 0.88, 0.24 }, { "Purple", 0.72, 0.42, 0.96 }, { "Orange", 1.00, 0.58, 0.16 },
}
local INK_MAX = 7
local function inkEnd(r)
    local n = r.p.n
    local mine = r.right .. " of " .. n
    if r.right > 0 then mine = mine .. (", %.1f s"):format(r.secs / r.right) end
    if r.i == 1 then mine = "No answer" end
    SK.Done(r, pct(r.sum / n), mine, "all " .. n .. ", 0.6 s each")
end
add({
    key = "ink", name = "Ink", prompt = "Click the colour of the ink, not the word.",
    quiet = true,
    make = function(rng, level)
        level = level or 0
        local n = 5 + (level >= 2 and 1 or 0) + (level >= 4 and 1 or 0)
        local trials, last = {}, 0
        for i = 1, n do
            local word = rng(1, #INKS)
            -- one in four says its own colour, to keep you honest; the ink changes every time
            local ink = rng(1, 4) == 1 and word or (word + rng(1, #INKS - 1) - 1) % #INKS + 1
            if ink == last then ink = ink % #INKS + 1 end
            trials[i], last = { word = word, ink = ink }, ink
        end
        return { n = n, trials = trials }
    end,
    time = function(p) return p.n * 2.4 + 1 end,
    start = function(r)
        r.state, r.i, r.right, r.sum, r.secs, r.res = "go", 1, 0, 0, 0, {}
        r.t0 = SK.Now()
    end,
    act = function(r, what, c)
        if what ~= "pick" or r.done or r.state ~= "go" then return end
        local trial = r.p.trials[r.i]
        if not trial then return end
        local secs = SK.Now() - r.t0
        local right = c == trial.ink
        r.res[r.i] = right
        if right then
            r.right, r.secs = r.right + 1, r.secs + secs
            SK.Play("step")
        else
            SK.Play("tap")
        end
        r.sum = r.sum + Score.inkOne(right, secs)
        r.i, r.t0 = r.i + 1, SK.Now()
        if r.i > r.p.n then inkEnd(r) end
    end,
    timeout = inkEnd,
    build = function(v)
        v.word = text(v, 96, C.white, SW / 2, SH / 2 + 84)
        v.keys = {}
        for i = 1, #INKS do
            local b = Kit.Button(v, INKS[i][1], 110, 54, function() act(v, "pick", i) end)
            b:SetPoint("CENTER", v, "BOTTOMLEFT", SW / 2 + (i - (#INKS + 1) / 2) * 120, 124)
            if b.label then Kit.SetFont(b.label, 18) end
            v.keys[i] = b
        end
        v.marks = {}
        for i = 1, INK_MAX do v.marks[i] = bigDisc(v, 16, INK, 1, "ARTWORK") end
    end,
    paint = function(v, r)
        local state = r.done and "done" or r.state
        if v.shownFor == r and v.state == state and v.i == r.i then return end
        v.shownFor, v.state, v.i = r, state, r.i
        local p = r.p
        local trial = state ~= "done" and p.trials[r.i]
        if trial then
            local c = INKS[trial.ink]
            v.word:SetTextColor(c[2], c[3], c[4])
            setText(v.word, INKS[trial.word][1])
            FX.PopIn(v.word, 0, 1.1)
        else
            SK.Tone(v.word, r.acc or 0)
            setText(v.word, (r.right or 0) .. " of " .. p.n)
        end
        for i = 1, INK_MAX do
            local m = v.marks[i]
            m:SetShown(i <= p.n)
            if i <= p.n then
                put(m, v, SW / 2 + (i - (p.n + 1) / 2) * 26, 56)
                local res = r.res and r.res[i]
                if res == true then
                    m:SetVertexColor(GOOD[1], GOOD[2], GOOD[3], 1)
                elseif res == false then
                    m:SetVertexColor(BAD[1], BAD[2], BAD[3], 1)
                else
                    m:SetVertexColor(INK[1], INK[2], INK[3], i == r.i and 0.9 or 0.25)
                end
            end
        end
    end,
})
-- Ink: the letter runs through the six colours. While you play the word swells a little.
style("ink", {
    revealTime = 0.3,
    intro = function(I, t)
        local c = INKS[floor(t / 0.3) % #INKS + 1]
        I.icon:SetVertexColor(c[2], c[3], c[4], 1)
        icon(I, Z_X, Z_Y, Z_S * spring(t / 0.3), 1)
        I.wash:SetColorTexture(c[2], c[3], c[4], 1)
        I.wash:SetAlpha(0.10 * unit((t - 0.3) / 0.3))
    end,
})

-- ---------------------------------------------------------------- Typing
local WORDS = { "sword", "shield", "potion", "dragon", "anvil", "gryphon", "totem", "murloc", "kobold", "candle", "tavern", "quest",
    "raid", "guild", "mount", "healer", "arrow", "quiver", "dagger", "hammer", "helmet", "mana", "rune", "ghoul", "ogre", "troll",
    "gnome", "dwarf", "wolf", "raptor", "tiger", "zeppelin", "forge", "ingot", "copper", "silver", "mithril", "thorium", "herb",
    "flask", "elixir", "scroll", "bandage", "fishing", "cooking", "leather", "cloth", "plate", "staff", "wand", "ring", "cloak",
    "boots", "bracer", "trinket", "bank", "auction", "mailbox", "wyvern", "kodo", "horse", "banner", "castle", "tower", "bridge",
    "cavern", "temple", "crypt", "swamp", "desert", "jungle", "tundra", "island", "portal", "summon", "spell", "frost", "fire",
    "arcane", "shadow", "holy", "nature", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid", "warrior" }
SK.Words = WORDS
local TY_FULL = "66 wpm or faster"
-- how much of the line is typed right so far, from its start
local function typedRight(want, got)
    local n = 0
    for i = 1, min(#want, #got) do
        if want:byte(i) ~= got:byte(i) then break end
        n = i
    end
    return n
end
-- Accept single characters, corrections in the middle and deleting a
-- selection. A pasted phrase would otherwise count as a single keystroke.
local function typedEdit(prev, s)
    local prefix = typedRight(prev, s)
    local left, right = #prev, #s
    while left > prefix and right > prefix and prev:byte(left) == s:byte(right) do
        left, right = left - 1, right - 1
    end
    return right - prefix <= 1
end
local function typingEnd(r)
    local p = r.p
    local good = r.good or 0
    if good == 0 then return SK.Done(r, 0, (r.typed or "") == "" and "No answer" or "0 letters", TY_FULL) end
    local secs = max(0.5, (r.tEnd or SK.Now()) - (r.t0 or SK.Now()))
    local perSec = good / secs
    local mine = good >= #p.text and (floor(perSec * 12 + 0.5) .. " wpm") or (good .. " of " .. #p.text .. " letters")
    SK.Done(r, Score.typing(good / #p.text, perSec), mine, TY_FULL)
end
add({
    key = "typing", name = "Typing", prompt = "Type the words as fast as you can.",
    quiet = true,
    make = function(rng, level)
        level = level or 0
        local n = 4 + (level >= 2 and 1 or 0) + (level >= 4 and 1 or 0)
        local words, free = {}, {}
        for i = 1, #WORDS do free[i] = WORDS[i] end
        for i = 1, n do words[i] = table.remove(free, rng(1, #free)) end
        return { n = n, text = table.concat(words, " ") }
    end,
    time = function(p) return 5 + #p.text * 0.42 end,
    start = function(r) r.state, r.typed, r.good = "type", "", 0 end,
    act = function(r, what, s)
        if r.done or r.state ~= "type" then return end
        if what == "text" then
            s = tostring(s or ""):lower():gsub("^%s+", "")
            if s == r.typed then return end
            if not typedEdit(r.typed, s) then r.blocked = true return end
            r.blocked = nil
            -- the clock starts with the first letter, so reading the line costs nothing
            if not r.t0 and s ~= "" then r.t0 = SK.Now() end
            r.typed = s
            r.good = typedRight(r.p.text, s)
            r.clean = r.good == #s
            r.tEnd = SK.Now()
            if s == r.p.text then typingEnd(r) end
        elseif what == "lock" then
            if r.typed ~= "" then typingEnd(r) end
        end
    end,
    timeout = typingEnd,
    build = function(v)
        v.line = text(v, 34, C.white, SW / 2, SH / 2 + 86)
        v.line:SetWidth(SW - 90)
        v.line:SetWordWrap(true)
        v.box = Kit.Input(v, 560, 48, "", function(self, typed, user)
            if user == false then return end
            act(v, "text", typed)
            local r = v.r
            if r and r.blocked and typed ~= r.typed then
                self:SetText(r.typed)
                self:SetCursorPosition(#r.typed)
                setText(v.say, "Type each word")
            end
        end, function() act(v, "lock") end)
        v.box:SetPoint("CENTER", v, "BOTTOMLEFT", SW / 2, 150)
        Kit.SetFont(v.box, 22)
        v.box:SetMaxLetters(90)
        v.say = text(v, 30, C.white, SW / 2, 78)
        v:SetScript("OnHide", function(self) self.box:ClearFocus() end)
    end,
    paint = function(v, r)
        local state = r.done and "done" or r.state
        local typed = r.typed or ""
        if v.shownFor ~= r then
            v.shownFor, v.state, v.typed = r, nil, nil
            v.box:SetText("")
            v.box:Enable()
            v.box:SetFocus()
        end
        if v.state == state and v.typed == typed then return end
        v.state, v.typed = state, typed
        local p = r.p
        local good = r.good or 0
        setText(v.line, "|cff5cdb75" .. p.text:sub(1, good) .. "|r" .. p.text:sub(good + 1))
        if typed ~= "" and not r.clean then v.box:SetTextColor(BAD[1], BAD[2], BAD[3]) else v.box:SetTextColor(0.95, 0.96, 0.98) end
        if state == "done" then
            v.box:ClearFocus()
            v.box:Disable()
            SK.Tone(v.say, r.acc or 0)
            setText(v.say, r.mine or "")
            FX.PopIn(v.say)
        else
            setText(v.say, "")
        end
    end,
})
-- Typing: the keys of a board go down one after another.
style("typing", {
    revealTime = 0.3,
    intro = function(I, t)
        icon(I, Z_X, Z_Y + 16, Z_S * spring(t / 0.3), 1)
        local now = floor(max(0, t - 0.3) / 0.16) % 6 + 1
        for i = 1, 6 do
            local b = I.bars[i]
            b:SetSize(26, i == now and 14 or 22)
            if i == now then paintFill(b, ACCENT) else b:SetColorTexture(0.26, 0.30, 0.42, 1) end
            b:ClearAllPoints()
            b:SetPoint("BOTTOM", I, "BOTTOMLEFT", Z_X + (i - 3.5) * 32, Z_Y - 78)
            b:Show()
        end
    end,
})
