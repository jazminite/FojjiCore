local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local SK = Games and Games.SkillCheck
if not (SK and SK.Kit) then return end
local K, FX, Score = SK.Kit, SK.FX, SK.Score
local SW, SH, CX, CY = SK.SW, SK.SH, SK.SW / 2, SK.SH / 2
local Z = SK.IntroZone
local abs, min, max, floor, sin, cos, pi = math.abs, math.min, math.max, math.floor, math.sin, math.cos, math.pi
local put, text, setText, tint, act = K.put, K.text, K.setText, K.tint, K.act
local GOLD, GOOD, BAD, INK = SK.Accent, SK.Good, SK.Bad, K.ink
local ICE, SKY, DARK = { 0.65, 0.94, 1.0 }, { 0.24, 0.67, 0.97 }, { 0.09, 0.12, 0.18 }
local WHITE = { 1, 1, 1 }
local GLOW = "Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft"
local KEY = {}
for i = 1, 9 do KEY[tostring(i)], KEY["NUMPAD" .. i] = i, i end

-- Several short attempts, still just one result on the wire. Only the round clock
-- drives play. The break lets a wrong answer land before the next deal.
local BREAK = 0.7
local function duration(p)
    local t = (#p - 1) * BREAK
    for _, trial in ipairs(p) do t = t + trial.limit end
    return t + 0.5
end
local function deal(r)
    r.i, r.at, r.reveal, r.choice = r.i + 1, r.t, nil, nil
    r.trial = r.p[r.i]
end
local function start(r)
    r.i, r.sum, r.hits, r.secs, r.results = 0, 0, 0, 0, {}
    deal(r)
end
local function finish(r)
    local n = #r.p
    local mine, target = "No answer", r.key == "pairs" and (n .. " pairs") or "2 wisps"
    if r.key == "orbit" then
        target = "0 ms off"
        if r.hits == n then mine = floor(r.secs * 1000 / n + 0.5) .. " ms off"
        elseif r.hits > 0 then mine = "1 tap" end
    elseif r.sum > 0 or r.choice or r.i > 1 then
        mine = r.hits .. " of " .. n
        if r.hits > 0 then mine = mine .. (", %.1f s"):format(r.secs / r.hits) end
    end
    r.reveal = r.reveal or r.t
    SK.Done(r, K.pct(r.sum / n), mine, target)
end
local function mark(r, pick, score, hit, secs)
    r.reveal, r.choice = r.t, pick
    r.results[r.i], r.sum = score, r.sum + score
    if hit then r.hits, r.secs = r.hits + 1, r.secs + secs end
    if r.i == #r.p then return finish(r) end
    SK.Play(score >= 0.5 and "step" or "tap")
end
local function step(r)
    if r.reveal then
        if r.t - r.reveal >= BREAK then deal(r) end
    elseif r.t - r.at >= r.trial.limit then
        mark(r, nil, 0)
    end
end
local function ready(r)
    return not r.done and not r.reveal and r.trial and r.t - r.at < r.trial.limit
end
local function halo(v, size, col, alpha)
    local g = v:CreateTexture(nil, "BACKGROUND", nil, 1)
    g:SetTexture(GLOW)
    g:SetBlendMode("ADD")
    g:SetSize(size, size)
    tint(g, col, alpha)
    return g
end
local function marks(v, n, y, withTimer)
    if withTimer then
        v.rail = K.box(v, 200, 3, INK, 0.14, "BACKGROUND")
        put(v.rail, v, CX, y - 17)
        v.line = K.box(v, 200, 3, GOLD)
        v.line:SetPoint("LEFT", v.rail)
    end
    v.marks = {}
    for i = 1, n do
        local t = K.disc(v, 10, K.soft)
        put(t, v, CX + (i - (n + 1) / 2) * 24, y)
        v.marks[i] = t
    end
end
local function trialTimer(v, r)
    local p, t = r.trial, r.t - r.at
    local span = p.limit - (p.stop or 0)
    local width = (r.reveal or t < (p.stop or 0)) and 0 or floor(200 * K.unit((p.limit - t) / span) + 0.5)
    if v.last == width then return end
    if (v.last or 0) * width == 0 then
        v.rail:SetShown(width > 0)
        v.line:SetShown(width > 0)
    end
    if width > 0 then v.line:SetWidth(width) end
    v.last = width
end
local function changed(v, r)
    if v.trial == r.trial and v.reveal == r.reveal then return false end
    v.trial, v.reveal = r.trial, r.reveal
    for i, markTex in ipairs(v.marks) do
        local s = r.results[i]
        tint(markTex, s and (s >= 0.8 and GOOD or s >= 0.4 and GOLD or BAD) or WHITE, i > r.i and 0.24 or 1)
        local size = i == r.i and 12 or 8
        markTex:SetSize(size, size)
    end
    return true
end

-- Pairs. One shared glyph, never repeated anywhere else. The two sides
-- accept the same answer, with number keys mapped to the left grid.
local GLYPHS = {}
for _, key in ipairs({ "reaction", "chimp", "sequence", "stop", "colour", "digits", "angle", "class",
        "pattern", "circle", "count", "ink", "aim", "split", "typing", "rhythm", "size", "pairs", "orbit", "track" }) do
    GLYPHS[#GLYPHS + 1] = Games.Media .. "sk-i-" .. key
end
local PAIR_BOARDS = 4
function Score.pairOne(right, secs, limit)
    if not right then return 0 end
    -- A one-second read earns full credit. Four correct reads at the edge
    -- of the clock are worth half. A blind guess still consumes the board.
    return 0.5 + 0.5 * K.curve(secs, 1, 1.2 + limit * 0.25, limit)
end
local function pairDeal(rng, limit, last)
    local ids = {}
    for i = 1, #GLYPHS do ids[i] = i end
    for i = #ids, 2, -1 do
        local j = rng(1, i)
        ids[i], ids[j] = ids[j], ids[i]
    end
    -- The same slot across the divider or a mirrored pair can be read as
    -- one silhouette. Keep both halves worth scanning, even on board one.
    local a = rng(1, 9)
    local mirror = a + 2 - 2 * ((a - 1) % 3)
    local b = rng(1, mirror == a and 8 or 7)
    if b >= min(a, mirror) then b = b + 1 end
    if mirror ~= a and b >= max(a, mirror) then b = b + 1 end
    if ids[a] == last then ids[a], ids[19] = ids[19], ids[a] end
    ids[9 + b] = ids[a]
    for i = #ids, 19, -1 do ids[i] = nil end
    return { n = 9, cells = ids, pair = ids[a], limit = limit }
end
local function pairTile(v, i)
    local b = CreateFrame("Button", nil, v)
    b:SetSize(94, 94)
    b.edge = K.box(b, 94, 94, INK, 0.22, "BACKGROUND")
    b.base = K.box(b, 90, 90, DARK, 1, "BORDER")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(52, 52)
    b.num = text(b, 13, K.soft, 12, 81)
    b.light = K.box(b, 90, 90, WHITE, 0.07, "HIGHLIGHT")
    b.flash = K.box(b, 90, 90, WHITE, 1, "OVERLAY")
    b.flash:SetAlpha(0)
    for _, region in ipairs({ b.edge, b.base, b.icon, b.light, b.flash }) do region:SetPoint("CENTER") end
    b:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then act(v, "pick", i) end
    end)
    return b
end
K.add({
    key = "pairs", name = "Pairs", prompt = "Pick the shared symbol.",
    noTimer = true, time = duration, start = start, step = step, timeout = finish,
    make = function(rng, level)
        local p = {}
        for i = 1, PAIR_BOARDS do
            local limit = 4.8 - 0.4 * (i - 1) - 0.25 * (level or 0)
            p[i] = pairDeal(rng, limit, i > 1 and p[i - 1].pair)
        end
        return p
    end,
    wantsKey = function(r, key) return KEY[key] and KEY[key] <= r.trial.n end,
    act = function(r, what, i)
        if not ready(r) then return end
        if what == "key" then i = KEY[i] elseif what ~= "pick" then return end
        local p = r.trial
        if type(i) ~= "number" or i < 1 or i > (what == "key" and p.n or 2 * p.n) or not p.cells[i] then return end
        local hit, secs = p.cells[i] == p.pair, r.t - r.at
        mark(r, i, Score.pairOne(hit, secs, p.limit), hit, secs)
    end,
    build = function(v)
        v.cells = {}
        for i = 1, 18 do v.cells[i] = pairTile(v, i) end
        put(K.box(v, 1, 290, INK, 0.16), v, CX, CY)
        v.title = text(v, 25, WHITE, CX, SH - 40)
        marks(v, PAIR_BOARDS, 42, true)
    end,
    paint = function(v, r)
        trialTimer(v, r)
        if not changed(v, r) then return end
        local p, over = r.trial, r.reveal
        local right = r.choice and p.cells[r.choice] == p.pair
        setText(v.title, not over and "Find the pair" or right and "Match" or r.choice and "Miss" or "Time up")
        SK.Tone(v.title, not over and 50 or right and 100 or 0)
        for i, b in ipairs(v.cells) do
            b:SetShown(i <= 2 * p.n)
            if i <= 2 * p.n then
                if not over then
                    local j = (i - 1) % p.n
                    put(b, v, CX + (i > p.n and 172 or -172) + (j % 3 - 1) * 104,
                        CY + ((p.n / 3 - 1) / 2 - floor(j / 3)) * 104)
                    b.icon:SetTexture(GLYPHS[p.cells[i]], nil, nil, "TRILINEAR")
                    setText(b.num, i <= p.n and tostring(i) or "")
                    FX.Fade(b, 0.12)
                end
                local solved = over and p.cells[i] == p.pair
                local miss = over and not solved and i == r.choice
                local bright = solved or miss
                local col = solved and GOOD or miss and BAD or INK
                b:EnableMouse(not over)
                b.edge:SetColorTexture(col[1], col[2], col[3], bright and 1 or 0.2)
                tint(b.icon, col)
                b:SetAlpha(over and not bright and 0.32 or 1)
                if solved then FX.Flash(b.flash, 0.36, 0.36) Games.Pop(b.icon, 1.28, 0.28)
                elseif miss then FX.Shake(b.icon) end
            end
        end
    end,
})
K.style("pairs", {
    intro = function(I, t)
        K.icon(I, Z.x, Z.y, max(1, Z.size * SK.Spring(t / 0.34)), 1)
        local dx = 92 + 12 * cos(t * 4)
        for i = 1, 2 do
            local dot = I.dots[i]
            dot:SetSize(15, 15)
            put(dot, I, Z.x + (i == 1 and -dx or dx), Z.y)
            dot:Show()
        end
    end,
    revealTime = 0.45,
})

-- Orbit. The final arc is invisible. The dial and gate stay put, and the
-- traveller reappears where the player stopped it. No clock gives the cue away.
local RAD = 158
function Score.orbitOne(delta)
    return delta and K.curve(abs(delta), 0.05, 0.22, 0.62) or 0
end
local function orbitDeal(rng, level, dir)
    -- Vary the visible arc independently from the hidden one. Sampling
    -- within the available angle avoids a cluster of identical stop times.
    local speed = rng(148, 185) / 100 + level * 0.045
    local hidden = 0.4 + level * 0.035 + rng(0, 65 + level * 6) / 100
    local longest = min(255, floor(100 * (5.72 / speed - hidden)))
    local cross = hidden + rng(132, longest) / 100 + 0.3
    return { target = rng(0, 359) * pi / 180, speed = speed * dir, hide = cross - hidden,
        cross = cross, limit = cross + 0.82 }
end
local function atAngle(region, v, a, d)
    put(region, v, CX + cos(a) * d, CY + sin(a) * d)
end
local function carry(v, p, t, over)
    local a = p.target + (max(0.3, t) - p.cross) * p.speed
    local alpha = over and 1 or K.unit((p.hide - t) * 10)
    if v.alpha ~= alpha then
        v.spark:SetAlpha(alpha)
        for _, dot in ipairs(v.tail) do dot:SetAlpha(alpha) end
        v.alpha = alpha
    end
    if alpha <= 0 then return end
    atAngle(v.spark, v, a, RAD)
    for i, dot in ipairs(v.tail) do
        atAngle(dot, v, a - i * p.speed * 0.034, RAD)
    end
end
K.add({
    key = "orbit", name = "Orbit", prompt = "Tap as the hidden ball reaches the ring.",
    noTimer = true, time = duration, start = start, step = step, timeout = finish,
    make = function(rng, level)
        local dir = rng(0, 1) == 0 and 1 or -1
        return { orbitDeal(rng, level or 0, dir), orbitDeal(rng, min(4, (level or 0) + 1), -dir) }
    end,
    wantsKey = function(_, key) return key == "SPACE" end,
    act = function(r, what, key)
        if not ready(r) or (what ~= "tap" and not (what == "key" and key == "SPACE")) then return end
        local t = r.t - r.at
        if t < 0.3 then return end
        local delta = t - r.trial.cross
        mark(r, t, Score.orbitOne(delta), true, abs(delta))
    end,
    build = function(v)
        put(K.ring(v, 322, SKY, 0.28, "BACKGROUND"), v, CX, CY)
        for i = 1, 36 do
            local major = i % 3 == 0
            atAngle(K.disc(v, major and 6 or 3, INK, major and 0.56 or 0.25), v, i * pi / 18, RAD - 14)
        end
        v.gate = K.ring(v, 57, GOLD, 1, "OVERLAY", 3)
        v.aura = halo(v, 120, GOLD, 0.5)
        v.wave = K.ring(v, 60, GOLD, 1, "OVERLAY", 4)
        v.wave:SetAlpha(0)
        v.tail = {}
        for i = 1, 7 do v.tail[i] = K.disc(v, 18 - i * 2, ICE, 0.85 - i * 0.1) end
        v.spark = CreateFrame("Frame", nil, v)
        v.spark:SetSize(26, 26)
        halo(v.spark, 85, SKY, 0.78):SetPoint("CENTER")
        K.disc(v.spark, 26, SKY):SetPoint("CENTER")
        K.disc(v.spark, 18, ICE, 1, "ARTWORK", 1):SetPoint("CENTER")
        K.disc(v.spark, 10, WHITE, 1, "ARTWORK", 2):SetPoint("CENTER")
        v.title = text(v, 25, WHITE, CX, CY + 18)
        v.hint = text(v, 17, K.soft, CX, CY - 11)
        marks(v, 2, CY - 42)
        v:EnableMouse(true)
        v:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" then act(v, "tap") end
        end)
    end,
    paint = function(v, r)
        local p = r.trial
        if changed(v, r) then
            if r.reveal then
                local ms = r.choice and floor(abs(r.choice - p.cross) * 1000 + 0.5)
                local label = not ms and "Missed" or ms == 0 and "Spot on" or
                    (ms .. (r.choice < p.cross and " ms early" or " ms late"))
                setText(v.title, label)
                SK.Tone(v.title, K.pct(r.results[r.i] or 0))
                setText(v.hint, "")
                if r.choice then carry(v, p, r.choice, true) else v.spark:Hide() end
                FX.Ripple(v.wave, 1.72, 0.5)
                Games.Pop(v.title, 1.12, 0.2)
                return
            end
            atAngle(v.gate, v, p.target, RAD)
            atAngle(v.aura, v, p.target, RAD)
            atAngle(v.wave, v, p.target, RAD)
            setText(v.title, "Stop in the ring")
            setText(v.hint, "Click or press Space")
            SK.Tone(v.title, 50)
            v.spark:Show()
            FX.Flash(v.wave, 0.78)
        end
        if not r.reveal then carry(v, p, r.t - r.at) end
    end,
})
K.style("orbit", {
    intro = function(I, t)
        K.icon(I, Z.x, Z.y, Z.size, K.unit(t / 0.18))
        I.pen:SetSize(18, 18)
        tint(I.pen, ICE)
        put(I.pen, I, Z.x + 72 * cos(3 * t), Z.y + 72 * sin(3 * t))
        I.pen:Show()
    end,
    revealTime = 0.5,
})

-- Track. Each beat turns four wisps through a quarter circle and exchanges
-- the other two. Even at the closest pass the six cores stay separate.
local GAP, LEAD = 192, 1.05
local function dx(i) return ((i - 1) % 3 - 1) * GAP end
local function dy(i) return (i <= 3 and 0.5 or -0.5) * GAP end
local function shuffle(rng, level)
    local p = { first = rng(1, 6), beat = 0.78 - level * 0.052, turns = {} }
    local spot, last = p.first
    for n = 1, 3 + floor(level / 2) do
        local left = n == 1 and rng(1, 2) or 3 - last
        local dir = rng(0, 1) == 1 and 1 or -1
        local cycle = { left, left + 1, left + 4, left + 3 }
        local side = left == 1 and 3 or 1
        if spot == side or spot == side + 3 then
            spot = spot == side and side + 3 or side
        else
            for i, pos in ipairs(cycle) do
                if spot == pos then spot = cycle[(i - 1 + dir) % 4 + 1] break end
            end
        end
        p.turns[n] = { cx = dx(left) + GAP / 2, side = side, angle = dir * -pi / 2,
            flip = (rng(0, 1) == 1 and pi or -pi) }
        last = left
    end
    p.goal, p.stop = spot, LEAD + #p.turns * p.beat
    p.limit = p.stop + 3
    return p
end
function Score.trackOne(right, secs)
    if not right then return 0 end
    return 0.7 + 0.3 * K.curve(secs, 0.88, 1.65, 3)
end
local function wisp(v, i)
    local b = CreateFrame("Button", nil, v)
    b:SetSize(84, 84)
    b.glow = halo(b, 102, SKY, 0.52)
    b.core = K.disc(b, 44, ICE)
    b.inner = K.disc(b, 38, DARK, 1, "ARTWORK", 1)
    b.light = K.disc(b, 23, ICE, 1, "ARTWORK", 2)
    b.pin = K.ring(b, 68, GOLD, 1, "BORDER")
    b.wave = K.ring(b, 56, GOLD, 1, "BORDER")
    b.wave:SetAlpha(0)
    b.hover = K.ring(b, 58, WHITE, 0.85, "HIGHLIGHT")
    b.num = text(b, 23, WHITE, 42, 42)
    for _, t in ipairs({ b.glow, b.core, b.inner, b.light, b.pin, b.wave, b.hover }) do t:SetPoint("CENTER") end
    b:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then act(v, "pick", i) end
    end)
    return b
end
local function move(v, p, elapsed)
    local u = (elapsed - LEAD) / p.beat
    local turn = p.turns[floor(u) + 1]
    if not turn then return end
    local k = u - floor(u)
    local phase = k * k * (3 - 2 * k)
    local cs, sn = cos(turn.angle * phase), sin(turn.angle * phase)
    local c2, s2 = cos(turn.flip * phase), sin(turn.flip * phase)
    for i, b in ipairs(v.balls) do
        local x, y = dx(i), dy(i)
        if i == turn.side or i == turn.side + 3 then
            put(b, v, CX + x - y * s2, CY + y * c2)
        else
            x = x - turn.cx
            put(b, v, CX + turn.cx + x * cs - y * sn, CY + x * sn + y * cs)
        end
    end
end
K.add({
    key = "track", name = "Track", prompt = "Pick the marked wisp after the shuffle.",
    noTimer = true, time = duration, start = start, step = step, timeout = finish,
    make = function(rng, level)
        return { shuffle(rng, level or 0), shuffle(rng, min(4, (level or 0) + 1)) }
    end,
    wantsKey = function(_, key) return KEY[key] and KEY[key] <= 6 end,
    act = function(r, what, i)
        if not ready(r) then return end
        if what == "key" then i = KEY[i] elseif what ~= "pick" then return end
        if type(i) ~= "number" or i < 1 or i > 6 or i ~= floor(i) then return end
        local secs = r.t - r.at - r.trial.stop
        if secs < 0 then return end
        local hit = i == r.trial.goal
        mark(r, i, Score.trackOne(hit, secs), hit, secs)
    end,
    build = function(v)
        v.balls = {}
        for i = 1, 6 do
            v.balls[i] = wisp(v, i)
            put(K.ring(v, 84, ICE, 0.11, "BACKGROUND"), v, CX + dx(i), CY + dy(i))
        end
        v.title = text(v, 24, WHITE, CX, SH - 45)
        marks(v, 2, 42, true)
    end,
    paint = function(v, r)
        trialTimer(v, r)
        local p, t = r.trial, r.t - r.at
        local phase = r.reveal and "answer" or t < LEAD and "mark" or t < p.stop and "move" or "pick"
        if changed(v, r) or v.phase ~= phase then
            v.phase = phase
            local solved = phase == "answer"
            local right = r.choice == p.goal
            local picking = phase == "pick" or solved
            setText(v.title, phase == "mark" and "Follow this wisp" or phase == "move" and "" or
                not solved and "Which one?" or right and "Found it" or "Wisp " .. p.goal)
            SK.Tone(v.title, not solved and 50 or right and 100 or 0)
            if phase == "pick" then SK.Play("tick") end
            for i, b in ipairs(v.balls) do
                local marked = phase == "mark" and i == p.first
                local found, wrong = solved and i == p.goal, solved and i == r.choice and not right
                local col = marked and GOLD or found and GOOD or wrong and BAD or ICE
                b:SetAlpha(solved and not found and not wrong and 0.36 or 1)
                b:EnableMouse(phase == "pick")
                b.pin:SetShown(marked or found)
                b.light:SetShown(not picking)
                b.num:SetShown(picking)
                if picking then setText(b.num, tostring(i)) end
                tint(b.pin, col)
                tint(b.core, col)
                tint(b.light, col)
                tint(b.glow, marked and GOLD or SKY, marked and 0.98 or 0.52)
                if phase ~= "move" then put(b, v, CX + dx(i), CY + dy(i)) end
                if marked or found then
                    tint(b.wave, col)
                    FX.Ripple(b.wave, 1.94, 0.55)
                elseif wrong then FX.Shake(b.num) end
            end
        end
        if phase == "move" then move(v, p, t) end
    end,
})
K.style("track", {
    intro = function(I, t)
        K.icon(I, Z.x, Z.y, Z.size * 0.78, K.unit(t / 0.18))
        for i = 1, 3 do
            local dot, a = i == 1 and I.pen or I.dots[i], t * 2.4 + i * 2 * pi / 3
            dot:SetSize(15, 15)
            put(dot, I, Z.x + 70 * cos(a), Z.y + 70 * sin(a))
            dot:Show()
        end
    end,
    revealTime = 0.4,
})

