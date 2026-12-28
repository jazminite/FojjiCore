local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not (FDJ and Games.Register and Games.Loop and Games.Rng) then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media

-- Skill Check, part one: the mini-games.
--
-- Every mini-game is one table in SK.List:
--   key, name, prompt          one line of instruction
--   make(rng, level) -> p      the round itself, from a seeded dice: the same seed gives the same round.
--                              level is 0 to 4, how far into the run this round comes (see SK.Level)
--   time(p)                    seconds allowed, showing time included
--   start(r), step(r, dt)      r is the round being played: r.p, r.t (seconds played), r.done
--   act(r, what, a, b, c)      everything the player can do goes through here (the window and the tests both call it)
--   timeout(r)                 time ran out: score what is there
--   build(v), paint(v, r)      the picture: v is this mini-game's own frame on the stage
-- A round ends with SK.Done(r, accuracy 0..100, "your answer", "the target").
-- Nothing here runs by itself: the window's loop calls step and paint while a round is on screen.
local SK = { List = {}, ByKey = {}, Score = {}, V = 4 }
Games.SkillCheck = SK
local Score = SK.Score

local floor, min, max, abs, sqrt, sin, cos, pi = math.floor, math.min, math.max, math.abs, math.sqrt, math.sin, math.cos, math.pi
local atan2 = math.atan2 or math.atan
local SW, SH = 760, 470
SK.SW, SK.SH = SW, SH
local GOOD = { 0.36, 0.86, 0.46 }
local BAD = { 1.00, 0.48, 0.42 }
local INK = { 0.86, 0.88, 0.92 }
local SOFT = { 0.70, 0.72, 0.77 }
local ACCENT = { 1.00, 0.82, 0.48 }
SK.Accent, SK.Good, SK.Bad = ACCENT, GOOD, BAD
local DEG = "\194\176"

-- a clock fine enough for reaction times
function SK.Now()
    if GetTimePreciseSec then return GetTimePreciseSec() end
    if debugprofilestop then return debugprofilestop() / 1000 end
    return GetTime()
end
-- where the mouse is inside a frame, measured from its bottom left corner
function SK.Cursor(frame)
    local x, y = GetCursorPosition()
    local s = frame:GetEffectiveScale() or 1
    if s <= 0 then s = 1 end
    return x / s - (frame:GetLeft() or 0), y / s - (frame:GetBottom() or 0)
end
-- the sounds, as whole paths so playing one makes no new text
local SND = {}
for _, n in ipairs({ "tick", "tap", "step", "good", "ok", "miss", "done", "count", "whoosh" }) do SND[n] = MEDIA .. "sk-" .. n .. ".ogg" end
SK.Snd = SND
function SK.Play(what)
    if SK.snd then SK.snd.Play(SND[what] or what) end
end
-- extra is a short picture of the answer for the other players' screens (the circle's outline)
function SK.Done(r, acc, mine, target, extra)
    if r.done then return end
    acc = floor((tonumber(acc) or 0) + 0.5)
    r.done, r.acc, r.mine, r.target, r.extra = true, max(0, min(100, acc)), mine or "", target or "", extra
    if SK.onDone then SK.onDone(r) end
end

-- ---------------------------------------------------------------- scoring
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
-- 1 at "full" or closer, 0 at "zero" or further, a straight line between
local function lin(v, full, zero)
    if v <= full then return 1 end
    if v >= zero then return 0 end
    return 1 - (v - full) / (zero - full)
end
-- The shape most rounds are marked on: full marks up to "full", half marks at "half", nothing from
-- "zero" on, straight lines between. A near miss stays high, and only a wild answer gets close to 0.
local function curve(v, full, half, zero)
    if v <= full then return 1 end
    if v >= zero then return 0 end
    if v <= half then return 1 - 0.5 * (v - full) / (half - full) end
    return 0.5 * (zero - v) / (zero - half)
end
local function pct(x) return floor(clamp(x, 0, 1) * 100 + 0.5) end
SK._lin, SK._curve = lin, curve

function Score.reaction(ms)
    if not ms or ms < 0 then return 0 end
    return pct(curve(ms, 200, 500, 1000))
end
function Score.stop(target, got) return pct(curve(abs(got - target), 0.03, 0.5, 1.5)) end
function Score.angle(target, got, classic)
    return pct(curve(abs(got - target), 1, classic and 20 or 13, classic and 60 or 48))
end
-- How round is a drawn loop? Spread of the radius around the middle, and the loop has to go once round and meet itself.
function Score.circle(xs, ys, n)
    if not n or n < 12 then return 0 end
    local cx, cy = 0, 0
    for i = 1, n do cx, cy = cx + xs[i], cy + ys[i] end
    cx, cy = cx / n, cy / n
    local R = 0
    for i = 1, n do
        local dx, dy = xs[i] - cx, ys[i] - cy
        R = R + sqrt(dx * dx + dy * dy)
    end
    R = R / n
    if R < 24 then return 0, cx, cy, R end
    local var, sweep = 0, 0
    local prev = atan2(ys[1] - cy, xs[1] - cx)
    for i = 1, n do
        local dx, dy = xs[i] - cx, ys[i] - cy
        local d = sqrt(dx * dx + dy * dy) - R
        var = var + d * d
        if i > 1 then
            local a = atan2(dy, dx)
            local da = a - prev
            if da > pi then da = da - 2 * pi elseif da < -pi then da = da + 2 * pi end
            sweep, prev = sweep + da, a
        end
    end
    local spread = sqrt(var / n) / R
    local turn = abs(sweep) / (2 * pi)
    local gx, gy = xs[n] - xs[1], ys[n] - ys[1]
    local gap = sqrt(gx * gx + gy * gy) / R
    local cover = turn >= 0.95 and 1 or turn / 0.95
    if turn > 1.3 then cover = 1.3 / turn end
    return pct(curve(spread, 0.015, 0.10, 0.30) * curve(gap, 0.15, 0.8, 2.0) * cover), cx, cy, R
end
-- one target: how near the middle (a hit on the very edge still earns half of that), and how fast. A miss is nothing.
function Score.aimOne(dist, radius, secs)
    if dist > radius then return 0 end
    return 0.6 * (0.5 + 0.5 * lin(dist, 4, radius)) + 0.4 * curve(secs, 0.5, 1.0, 2.0)
end
-- the gaps between taps against the gaps between beats; a missing gap counts as a bad one
function Score.rhythm(want, got, n)
    if not n or n < 1 then return 0, 0 end
    local sum = 0
    for i = 1, n do
        local g = got and got[i]
        sum = sum + (g and min(0.40, abs(g - want[i])) or 0.40)
    end
    local e = sum / n
    return pct(curve(e, 0.02, 0.15, 0.40)), e
end
function Score.chimp(right, n) return pct(right / max(1, n)) end
function Score.colour(r1, g1, b1, r2, g2, b2)
    local dr, dg, db = r1 - r2, g1 - g2, b1 - b2
    return pct(curve(sqrt(dr * dr + dg * dg + db * db) / 1.7320508, 0.02, 0.30, 0.75))
end
-- A percentage error alone gave a streak for any middle guess on a
-- dense board. Retain the old scoring only when playing older clients.
function Score.count(n, k, classic)
    if not classic then return pct(curve(abs(n - k), 0, 4.5, 10)) end
    local off = abs(n - k) / max(1, n)
    if off <= 0.2 then return pct(1 - off) end
    return pct(0.8 * (0.6 - off) / 0.4)
end
function Score.split(want, got) return pct(curve(abs(want - got), 0.5, 12, 40)) end
function Score.size(want, got) return pct(curve(abs(got - want) / want, 0.02, 0.30, 0.80)) end

function SK.HSV(h, s, v)
    h = (h % 360) / 60
    local i = floor(h)
    local f = h - i
    local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    if i == 0 then return v, t, p elseif i == 1 then return q, v, p elseif i == 2 then return p, v, t
    elseif i == 3 then return p, q, v elseif i == 4 then return t, p, v end
    return v, p, q
end
function SK.Hex(r, g, b)
    return ("#%02x%02x%02x"):format(floor(clamp(r, 0, 1) * 255 + 0.5), floor(clamp(g, 0, 1) * 255 + 0.5), floor(clamp(b, 0, 1) * 255 + 0.5))
end
-- "#rrggbb" -> r, g, b, or nil for anything else
function SK.Unhex(s)
    if type(s) ~= "string" then return nil end
    local r, g, b = s:match("^#(%x%x)(%x%x)(%x%x)$")
    if not r then return nil end
    return tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255
end

-- ---------------------------------------------------------------- drawing helpers
local function disc(parent, size, c, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(MEDIA .. "sk-disc", nil, nil, "TRILINEAR")
    t:SetSize(size, size)
    t:SetVertexColor(c[1], c[2], c[3], a or 1)
    return t
end
local function ring(parent, size, c, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(MEDIA .. "sk-ring", nil, nil, "TRILINEAR")
    t:SetSize(size, size)
    t:SetVertexColor(c[1], c[2], c[3], a or 1)
    return t
end
local function bigDisc(parent, size, c, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(MEDIA .. "sk-disc-big", nil, nil, "TRILINEAR")
    t:SetSize(size, size)
    t:SetVertexColor(c[1], c[2], c[3], a or 1)
    return t
end
local function boldRing(parent, size, c, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(MEDIA .. "sk-ring-bold", nil, nil, "TRILINEAR")
    t:SetSize(size, size)
    t:SetVertexColor(c[1], c[2], c[3], a or 1)
    return t
end
local function box(parent, w, h, c, a, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetSize(w, h)
    t:SetColorTexture(c[1], c[2], c[3], a or 1)
    return t
end
local function put(region, v, x, y)
    region:ClearAllPoints()
    region:SetPoint("CENTER", v, "BOTTOMLEFT", x, y)
end
local function text(v, size, color, x, y, justify)
    local fs = Kit.Text(v, size, color or INK, justify or "CENTER")
    if x then fs:SetPoint(justify == "LEFT" and "LEFT" or "CENTER", v, "BOTTOMLEFT", x, y) end
    return fs
end
local function setText(fs, s)
    if fs.skText ~= s then
        fs.skText = s
        fs:SetText(s)
    end
end
local function swatch(v, w, h, x, y)
    local f = CreateFrame("Frame", nil, v)
    f:SetSize(w, h)
    f:SetPoint("CENTER", v, "BOTTOMLEFT", x, y)
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetAllPoints()
    f.fill:SetColorTexture(0.5, 0.5, 0.5, 1)
    Kit.Edge(f, C.borderDim)
    f.label = Kit.Text(f, 11, SOFT, "CENTER")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, -5)
    return f
end
local function lockButton(v, x, y, fn)
    local b = Kit.Button(v, "Lock in", 170, 46, fn, "primary")
    b:SetPoint("CENTER", v, "BOTTOMLEFT", x, y)
    if b.label then Kit.SetFont(b.label, 18) end
    return b
end
-- four corner marks: "this whole space is yours to draw or click in"
local function brackets(v, inset)
    for i = 0, 3 do
        local right, top = i % 2 == 1, i >= 2
        local corner = (top and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT")
        local dx, dy = right and -inset or inset, top and -inset or inset
        box(v, 30, 4, INK, 0.9, "BORDER"):SetPoint(corner, v, corner, dx, dy)
        box(v, 4, 30, INK, 0.9, "BORDER"):SetPoint(corner, v, corner, dx, dy)
    end
end
-- the player did something on this frame: only counts while its round is being played
local function act(v, what, a, b, c)
    local r = v.r
    if r and v.live and not r.done then v.def.act(r, what, a, b, c) end
end
local function held()
    return not IsMouseButtonDown or IsMouseButtonDown("LeftButton")
end

-- ---------------------------------------------------------------- little animations
-- All of these are the game client's own animations: set off once, they play and end by themselves.
local FX = {}
SK.FX = FX
local function ease(k)
    local left = 1 - (k < 0 and 0 or k > 1 and 1 or k)
    return 1 - left * left * left
end
SK.Ease = ease
local function group(region, key)
    local g = region[key]
    if not g then
        g = region:CreateAnimationGroup()
        region[key] = g
        return g, true
    end
    if g:IsPlaying() then g:Stop() end
    return g, false
end
local function scaleFromTo(a, from, to)
    if a.SetScaleFrom then
        a:SetScaleFrom(from, from)
        a:SetScaleTo(to, to)
    else
        a:SetScale(to / from, to / from)
    end
end
-- fade in; with a wait, the thing stays unseen until its turn (for things that arrive one after another)
function FX.Fade(region, secs, delay)
    if delay and delay > 0 then
        local late, fresh = group(region, "skFadeLate")
        if fresh then
            late.wait = late:CreateAnimation("Alpha")
            late.wait:SetOrder(1)
            late.wait:SetFromAlpha(0)
            late.wait:SetToAlpha(0)
            late.a = late:CreateAnimation("Alpha")
            late.a:SetOrder(2)
            late.a:SetFromAlpha(0)
            late.a:SetToAlpha(1)
        end
        late.wait:SetDuration(delay)
        late.a:SetDuration(secs or 0.2)
        late:Play()
        return
    end
    local g, new = group(region, "skFade")
    if new then
        g.a = g:CreateAnimation("Alpha")
        g.a:SetFromAlpha(0)
        g.a:SetToAlpha(1)
    end
    g.a:SetDuration(secs or 0.2)
    g:Play()
end
-- arrive: from small and unseen, a little past full size, then settle. Every step has a start and an end
-- written out, and the wait before it is never zero long, so nothing shows for a frame where it shouldn't.
function FX.PopIn(region, delay, over)
    if not Games.Motion() then over = 1 end
    local g, new = group(region, "skPopIn")
    if new then
        g.wait = g:CreateAnimation("Alpha")
        g.wait:SetOrder(1)
        g.wait:SetFromAlpha(0)
        g.wait:SetToAlpha(0)
        g.a = g:CreateAnimation("Alpha")
        g.a:SetOrder(2)
        g.a:SetFromAlpha(0)
        g.a:SetToAlpha(1)
        g.a:SetDuration(0.10)
        g.up = g:CreateAnimation("Scale")
        g.up:SetOrder(2)
        g.up:SetDuration(0.17)
        if g.up.SetOrigin then g.up:SetOrigin("CENTER", 0, 0) end
        if g.up.SetSmoothing then g.up:SetSmoothing("OUT") end
        g.down = g:CreateAnimation("Scale")
        g.down:SetOrder(3)
        g.down:SetDuration(0.13)
        if g.down.SetOrigin then g.down:SetOrigin("CENTER", 0, 0) end
        if g.down.SetSmoothing then g.down:SetSmoothing("IN_OUT") end
    end
    over = over or 1.15
    g.wait:SetDuration(max(0.02, delay or 0))
    scaleFromTo(g.up, Games.Motion() and 0.3 or 1, over)
    scaleFromTo(g.down, over, 1)
    g:Play()
end
local SHAKE = { 6, -12, 9, -3 }
function FX.Shake(region)
    if not Games.Motion() then return end
    local g, new = group(region, "skShake")
    if new then
        for i = 1, #SHAKE do
            local a = g:CreateAnimation("Translation")
            a:SetOrder(i)
            a:SetOffset(SHAKE[i], 0)
            a:SetDuration(0.05)
        end
    end
    g:Play()
end
-- a texture that sits unseen (alpha 0) and lights up for a moment
function FX.Flash(tex, from, secs)
    local g, new = group(tex, "skFlash")
    if new then
        g.a = g:CreateAnimation("Alpha")
        g.a:SetToAlpha(0)
    end
    g.a:SetFromAlpha(from or 0.6)
    g.a:SetDuration(secs or 0.3)
    g:Play()
end
-- an unseen texture that spreads out and fades: a ripple
function FX.Ripple(tex, to, secs)
    local g, new = group(tex, "skRipple")
    if new then
        g.s = g:CreateAnimation("Scale")
        if g.s.SetOrigin then g.s:SetOrigin("CENTER", 0, 0) end
        if g.s.SetSmoothing then g.s:SetSmoothing("OUT") end
        g.a = g:CreateAnimation("Alpha")
        g.a:SetFromAlpha(0.9)
        g.a:SetToAlpha(0)
    end
    scaleFromTo(g.s, 0.4, to or 1.6)
    g.s:SetDuration(secs or 0.35)
    g.a:SetDuration(secs or 0.35)
    g:Play()
end
-- unseen text that floats up and fades
function FX.Rise(fs, dy, secs)
    local g, new = group(fs, "skRise")
    if new then
        g.m = g:CreateAnimation("Translation")
        if g.m.SetSmoothing then g.m:SetSmoothing("OUT") end
        g.a = g:CreateAnimation("Alpha")
        g.a:SetFromAlpha(1)
        g.a:SetToAlpha(0)
        if g.a.SetSmoothing then g.a:SetSmoothing("IN") end
    end
    g.m:SetOffset(0, dy or 24)
    g.m:SetDuration(secs or 0.5)
    g.a:SetDuration(secs or 0.5)
    g:Play()
end
-- text colour by how well it went
local function tone(fs, acc)
    if acc >= 80 then fs:SetTextColor(GOOD[1], GOOD[2], GOOD[3]) elseif acc < 40 then fs:SetTextColor(BAD[1], BAD[2], BAD[3]) else fs:SetTextColor(1, 1, 1) end
end
SK.Tone = tone

local function add(def)
    SK.List[#SK.List + 1] = def
    SK.ByKey[def.key] = def
    def.n = #SK.List
    return def
end
-- a fresh round of one mini-game
function SK.NewRound(key, seed, level, classic)
    local def = SK.ByKey[key]
    if not def then return nil end
    local r = { def = def, key = key, t = 0, done = false }
    -- the first numbers off the dice barely differ between seeds that sit close together
    local rng = Games.Rng(seed)
    rng() rng()
    r.p = def.make(rng, max(0, min(4, floor(tonumber(level) or 0))), classic)
    r.classic = classic
    r.limit = def.time(r.p)
    return r
end

-- ---------------------------------------------------------------- Reaction
add({
    key = "reaction", name = "Reaction", prompt = "Click when it turns green.",
    noTimer = true, -- a clock running down would give the moment away
    make = function(rng) return { delay = 1.5 + rng(0, 300) / 100 } end,
    time = function(p) return p.delay + 2 end,
    start = function(r) r.state = "wait" end,
    step = function(r)
        if r.state == "wait" and r.t >= r.p.delay then r.state, r.t0 = "go", SK.Now() end
    end,
    act = function(r, what)
        if what ~= "click" or r.done then return end
        if r.state ~= "go" then return SK.Done(r, 0, "Too soon", "200 ms or faster") end
        local ms = (SK.Now() - r.t0) * 1000
        r.ms = ms
        SK.Done(r, Score.reaction(ms), floor(ms + 0.5) .. " ms", "200 ms or faster")
    end,
    timeout = function(r) SK.Done(r, 0, "No click", "200 ms or faster") end,
    build = function(v)
        v.fill = v:CreateTexture(nil, "BACKGROUND", nil, 1)
        v.fill:SetAllPoints()
        v.big = text(v, 84, C.white, SW / 2, SH / 2 + 6)
        v.flash = v:CreateTexture(nil, "OVERLAY")
        v.flash:SetAllPoints()
        v.flash:SetColorTexture(1, 1, 1, 1)
        v.flash:SetAlpha(0)
        v:EnableMouse(true)
        v:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" then act(self, "click") end end)
    end,
    paint = function(v, r)
        local s = r.done and "done" or r.state
        if v.state == s and v.shownFor == r then return end
        v.state, v.shownFor = s, r
        if s == "go" then
            v.fill:SetColorTexture(0.10, 0.56, 0.24, 1)
            v.big:SetTextColor(1, 1, 1)
            setText(v.big, "Click!")
            FX.Flash(v.flash, 0.5, 0.22)
            Games.Pop(v.big, 1.25, 0.2)
        elseif s == "done" then
            v.fill:SetColorTexture(0.08, 0.09, 0.11, 1)
            tone(v.big, r.acc)
            setText(v.big, r.mine)
            FX.PopIn(v.big)
            if r.acc == 0 then FX.Shake(v.big) end
        else
            v.fill:SetColorTexture(0.50, 0.10, 0.13, 1)
            v.big:SetTextColor(1, 1, 1)
            setText(v.big, "Wait...")
        end
    end,
})

-- ---------------------------------------------------------------- Stop
local CENTI = {}
local function secs2(x) return ("%.2f"):format(x) end
add({
    key = "stop", name = "Stop", prompt = "Stop the clock on the time shown.",
    noTimer = true,
    make = function(rng) return { target = rng(200, 600) / 100 } end,
    time = function(p) return p.target + 2.5 end,
    start = function(r) r.state, r.t0 = "run", SK.Now() end,
    act = function(r, what)
        if what ~= "stop" or r.done or r.state ~= "run" then return end
        local got = SK.Now() - r.t0
        r.got = got
        SK.Done(r, Score.stop(r.p.target, got), secs2(got) .. " s", secs2(r.p.target) .. " s")
    end,
    timeout = function(r) SK.Done(r, 0, "No stop", secs2(r.p.target) .. " s") end,
    build = function(v)
        local px, py = SW - 200, SH / 2 - 10
        v.goal = text(v, 30, INK, 250, SH - 60)
        v.big = text(v, 110, C.white, 250, SH / 2 - 10)
        v.halo = bigDisc(v, 300, ACCENT, 0.14, "BACKGROUND", 2)
        put(v.halo, v, px, py)
        v.pad = bigDisc(v, 260, ACCENT, 1, "BORDER")
        put(v.pad, v, px, py)
        v.glyph = box(v, 70, 70, { 0.07, 0.08, 0.13 }, 1, "ARTWORK")
        put(v.glyph, v, px, py)
        v.delta = text(v, 46, C.white, px, py)
        v.hint = text(v, 14, SOFT, SW / 2, 24)
        v.hint:SetText("Click anywhere to stop")
        v:EnableMouse(true)
        v:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" then act(self, "stop") end end)
    end,
    paint = function(v, r)
        if v.goalFor ~= r then
            v.goalFor, v.idx = r, nil
            setText(v.goal, "Stop at " .. secs2(r.p.target))
            setText(v.delta, "")
            v.glyph:Show()
            v.pad:SetVertexColor(ACCENT[1], ACCENT[2], ACCENT[3], 1)
            v.big:SetTextColor(1, 1, 1)
        end
        if r.done then
            if v.idx ~= -2 then
                v.idx = -2
                setText(v.big, r.got and secs2(r.got) or "-")
                v.hint:Hide()
                -- the pad goes down and dark, and says how far out you were
                v.glyph:Hide()
                v.pad:SetVertexColor(0.22, 0.25, 0.34, 1)
                Games.Pop(v.pad, 0.9, 0.16)
                Games.Pop(v.big, 1.15, 0.2)
                if r.got then
                    local d = r.got - r.p.target
                    setText(v.delta, (d >= 0 and "+" or "-") .. secs2(abs(d)))
                    tone(v.delta, r.acc)
                    FX.PopIn(v.delta, 0.1)
                end
            end
            return
        end
        v.hint:Show()
        -- the clock runs in full view the whole time
        local el = SK.Now() - (r.t0 or SK.Now())
        local idx = floor(max(0, el) * 100)
        if v.idx == idx then return end
        v.idx = idx
        local s = CENTI[idx]
        if not s then
            s = secs2(idx / 100)
            CENTI[idx] = s
        end
        setText(v.big, s)
    end,
})

-- ---------------------------------------------------------------- Angle
local A_CX, A_CY, A_R = SW / 2, 64, 260
local function armTo(line, v, deg, len)
    local a = deg * pi / 180
    line:SetStartPoint("BOTTOMLEFT", v, A_CX, A_CY)
    line:SetEndPoint("BOTTOMLEFT", v, A_CX + cos(a) * len, A_CY + sin(a) * len)
end
add({
    key = "angle", name = "Angle", prompt = "Drag the arm to the angle shown.",
    make = function(rng, level, classic)
        local gap = classic and 5 or level <= 1 and 15 or level <= 3 and 30 or 90
        return { target = rng(10, 170), gap = gap }
    end,
    time = function() return 10 end,
    start = function(r) r.deg, r.touched = 0, false end,
    act = function(r, what, deg)
        if r.done then return end
        if what == "set" then
            r.deg, r.touched = clamp(tonumber(deg) or 0, 0, 180), true
        elseif what == "lock" and r.touched then
            SK.Done(r, Score.angle(r.p.target, r.deg, r.classic), floor(r.deg + 0.5) .. DEG, r.p.target .. DEG)
        end
    end,
    timeout = function(r)
        if r.touched then return SK.Done(r, Score.angle(r.p.target, r.deg, r.classic), floor(r.deg + 0.5) .. DEG, r.p.target .. DEG) end
        SK.Done(r, 0, "No answer", r.p.target .. DEG)
    end,
    build = function(v)
        local arc = boldRing(v, 2 * A_R, INK, 1, "BORDER")
        arc:SetSize(2 * A_R, A_R)
        arc:SetTexCoord(0, 1, 0, 0.5)
        arc:ClearAllPoints()
        arc:SetPoint("BOTTOM", v, "BOTTOMLEFT", A_CX, A_CY)
        put(box(v, 2 * A_R + 36, 8, INK, 1, "BORDER"), v, A_CX, A_CY)
        -- Thin out the guides as the run progresses. Restore the full dial
        -- for the reveal, so you can read the error after locking in.
        v.guides = {}
        for d = 5, 175, 5 do
            local a = d * pi / 180
            local long, thick = 18, 3
            if d % 30 == 0 then long, thick = 46, 6 elseif d % 10 == 0 then long, thick = 30, 4 end
            local l = v:CreateLine(nil, "BORDER")
            v.guides[d] = l
            l:SetThickness(thick)
            l:SetColorTexture(INK[1], INK[2], INK[3], 1)
            l:SetStartPoint("BOTTOMLEFT", v, A_CX + cos(a) * (A_R - 18), A_CY + sin(a) * (A_R - 18))
            l:SetEndPoint("BOTTOMLEFT", v, A_CX + cos(a) * (A_R - 18 - long), A_CY + sin(a) * (A_R - 18 - long))
        end
        -- the dotted inner arc
        v.arc = {}
        for d = 0, 180, 4 do
            local a = d * pi / 180
            local dot = disc(v, 5, INK, 0.9, "BORDER")
            put(dot, v, A_CX + cos(a) * A_R * 0.56, A_CY + sin(a) * A_R * 0.56)
            v.arc[#v.arc + 1] = dot
        end
        v.goal = text(v, 92, C.white, 36, SH - 66, "LEFT")
        v.want = v:CreateLine(nil, "ARTWORK", nil, 1)
        v.want:SetThickness(8)
        v.want:SetColorTexture(GOOD[1], GOOD[2], GOOD[3], 1)
        v.wantKnob = bigDisc(v, 30, GOOD, 1, "OVERLAY")
        v.arm = v:CreateLine(nil, "ARTWORK", nil, 2)
        v.arm:SetThickness(8)
        v.arm:SetColorTexture(1, 1, 1, 1)
        v.knob = bigDisc(v, 46, ACCENT, 1, "OVERLAY", 1)
        v.knobCore = bigDisc(v, 20, C.white, 1, "OVERLAY", 2)
        put(bigDisc(v, 34, INK, 1, "OVERLAY", 3), v, A_CX, A_CY)
        v.lock = lockButton(v, SW - 190, SH - 46, function() act(v, "lock") end)
        v:EnableMouse(true)
        v:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" then return end
            self.drag = true
            if self.live then Games.Pop(self.knob, 1.25, 0.15) end
        end)
        v:SetScript("OnMouseUp", function(self) self.drag = false end)
    end,
    paint = function(v, r)
        if v.goalFor ~= r then
            v.goalFor, v.deg, v.drag, v.over = r, nil, false, nil
            setText(v.goal, r.p.target .. DEG)
        end
        if v.drag and v.live and not r.done then
            if held() then
                local x, y = SK.Cursor(v)
                local deg = y <= A_CY and (x >= A_CX and 0 or 180) or atan2(y - A_CY, x - A_CX) * 180 / pi
                act(v, "set", deg)
            else
                v.drag = false
            end
        end
        if v.deg ~= r.deg then
            v.deg = r.deg
            local a = (r.deg or 0) * pi / 180
            local x, y = A_CX + cos(a) * (A_R - 4), A_CY + sin(a) * (A_R - 4)
            armTo(v.arm, v, r.deg or 0, A_R - 4)
            put(v.knob, v, x, y)
            put(v.knobCore, v, x, y)
        end
        local over = r.done and true or false
        if v.over ~= over then
            v.over = over
            v.want:SetShown(over)
            v.wantKnob:SetShown(over)
            for d = 5, 175, 5 do v.guides[d]:SetShown(over or d % r.p.gap == 0) end
            for i = 1, #v.arc do v.arc[i]:SetShown(over or r.classic == true) end
            v.lock:SetShown(not over)
            if over then r.def.reveal(v, r, 1) end
        end
    end,
    -- the true angle sweeps round from where you left the arm
    reveal = function(v, r, k)
        local from = r.touched and r.deg or 0
        local deg = from + (r.p.target - from) * ease(k)
        local a = deg * pi / 180
        armTo(v.want, v, deg, A_R - 4)
        put(v.wantKnob, v, A_CX + cos(a) * (A_R - 4), A_CY + sin(a) * (A_R - 4))
    end,
})

-- ---------------------------------------------------------------- Circle
local DOTS = 400
-- The drawn shape as 14 points, each a pair of letters (0-9, a-z: 36 steps across and up), so
-- everyone else can see it on your card. 28 characters.
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local OUTLINE = 14
function SK.Outline(xs, ys, n)
    if not n or n < 2 then return nil end
    local x0, x1, y0, y1 = xs[1], xs[1], ys[1], ys[1]
    for i = 2, n do
        x0, x1, y0, y1 = min(x0, xs[i]), max(x1, xs[i]), min(y0, ys[i]), max(y1, ys[i])
    end
    local span = max(1, x1 - x0, y1 - y0)
    local ox, oy = (x0 + x1) / 2 - span / 2, (y0 + y1) / 2 - span / 2
    local out = {}
    for k = 1, OUTLINE do
        local i = 1 + floor((k - 1) * (n - 1) / (OUTLINE - 1) + 0.5)
        local a = floor(clamp((xs[i] - ox) / span, 0, 1) * 35 + 0.5) + 1
        local b = floor(clamp((ys[i] - oy) / span, 0, 1) * 35 + 0.5) + 1
        out[k] = B36:sub(a, a) .. B36:sub(b, b)
    end
    return table.concat(out)
end
-- back to points 0..1; fills xs and ys and returns how many (0 if the text is not an outline)
function SK.Inline(text, xs, ys)
    if type(text) ~= "string" or #text < 4 or #text % 2 == 1 or #text > 2 * OUTLINE or text:find("[^0-9a-z]") then return 0 end
    local n = #text / 2
    for k = 1, n do
        xs[k] = (B36:find(text:sub(2 * k - 1, 2 * k - 1), 1, true) - 1) / 35
        ys[k] = (B36:find(text:sub(2 * k, 2 * k), 1, true) - 1) / 35
    end
    return n
end
local function circleEnd(r)
    local acc, cx, cy, R = Score.circle(r.xs, r.ys, r.n)
    r.cx, r.cy, r.R = cx, cy, R
    SK.Done(r, acc, acc .. "% round", "a perfect circle", SK.Outline(r.xs, r.ys, r.n))
end
add({
    key = "circle", name = "Circle", prompt = "Hold and draw one round circle.",
    make = function() return {} end,
    time = function() return 10 end,
    start = function(r) r.n, r.xs, r.ys, r.drawing = 0, {}, {}, false end,
    act = function(r, what, x, y)
        if r.done then return end
        if what == "down" then
            r.n, r.drawing = 1, true
            r.xs[1], r.ys[1] = clamp(x, 0, SW), clamp(y, 0, SH)
        elseif what == "move" and r.drawing then
            x, y = clamp(x, 0, SW), clamp(y, 0, SH)
            local n = r.n
            local dx, dy = x - r.xs[n], y - r.ys[n]
            if dx * dx + dy * dy >= 16 and n < DOTS then
                r.n = n + 1
                r.xs[n + 1], r.ys[n + 1] = x, y
            end
        elseif what == "up" and r.drawing then
            r.drawing = false
            -- a dab is not a circle: have another go
            if r.n >= 12 then circleEnd(r) else r.n = 0 end
        end
    end,
    timeout = function(r)
        if r.n >= 12 then return circleEnd(r) end
        SK.Done(r, 0, "No circle", "a perfect circle")
    end,
    build = function(v)
        brackets(v, 18)
        v.segs, v.n = {}, 0
        v.fit = boldRing(v, 100, GOOD, 0.8, "BORDER")
        v.fit:Hide()
        v.tip = bigDisc(v, 14, ACCENT, 1, "OVERLAY")
        v.tip:Hide()
        v:EnableMouse(true)
        v:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" then return end
            local x, y = SK.Cursor(self)
            self.drag = true
            act(self, "down", x, y)
        end)
        v:SetScript("OnMouseUp", function(self)
            if self.drag then
                self.drag = false
                act(self, "up")
            end
        end)
    end,
    paint = function(v, r)
        if v.shownFor ~= r then
            v.shownFor, v.drag = r, false
            v.fit:Hide()
        end
        if v.drag and v.live and not r.done then
            if held() then
                local x, y = SK.Cursor(v)
                act(v, "move", x, y)
            else
                v.drag = false
                act(v, "up")
            end
        end
        -- the stroke is one short thick line from each point to the next
        local n = r.n or 0
        if n < v.n then
            for i = n + 1, v.n do
                if v.segs[i] then v.segs[i]:Hide() end
            end
            v.n = n
            v.tip:SetShown(n > 0)
        end
        if v.n < n then
            while v.n < n do
                local i = v.n + 1
                if i > 1 then
                    local l = v.segs[i]
                    if not l then
                        l = v:CreateLine(nil, "ARTWORK")
                        l:SetThickness(7)
                        l:SetColorTexture(1, 1, 1, 1)
                        v.segs[i] = l
                    end
                    l:SetStartPoint("BOTTOMLEFT", v, r.xs[i - 1], r.ys[i - 1])
                    l:SetEndPoint("BOTTOMLEFT", v, r.xs[i], r.ys[i])
                    l:Show()
                end
                v.n = i
            end
            put(v.tip, v, r.xs[n], r.ys[n])
            v.tip:Show()
        end
        if r.done then
            if v.tip:IsShown() then v.tip:Hide() end
            if r.R and not v.fit:IsShown() then
                put(v.fit, v, r.cx, r.cy)
                v.fit:Show()
                r.def.reveal(v, r, 1)
            end
        end
    end,
    -- the true circle grows into place over your line
    reveal = function(v, r, k)
        if not r.R then return end
        local size = r.R * 2 * (0.7 + 0.3 * ease(k))
        v.fit:SetSize(size, size)
        v.fit:SetAlpha(0.2 + 0.7 * k)
    end,
})

-- ---------------------------------------------------------------- Aim
local AIM_N, AIM_R = 10, 32
local TENTHS = {}
for i = 0, AIM_N do TENTHS[i] = i .. "/" .. AIM_N end
local AIM_GOAL = AIM_N .. "/" .. AIM_N .. " hit"
local function aimEnd(r)
    local mine = TENTHS[r.hits] .. " hit"
    if r.hits > 0 then mine = mine .. (", %.2f s"):format(r.tsum / r.hits) end
    SK.Done(r, r.sum / AIM_N * 100, mine, AIM_GOAL)
end
add({
    key = "aim", name = "Aim", prompt = "Click each target, fast and dead centre.",
    make = function(rng)
        local xs, ys = {}, {}
        for i = 1, AIM_N do
            local x, y
            for _ = 1, 20 do
                x, y = rng(70, SW - 70), rng(60, SH - 120)
                if i == 1 then break end
                local dx, dy = x - xs[i - 1], y - ys[i - 1]
                if dx * dx + dy * dy >= 170 * 170 then break end
            end
            xs[i], ys[i] = x, y
        end
        return { xs = xs, ys = ys }
    end,
    time = function() return 12 end,
    start = function(r) r.i, r.sum, r.hits, r.tsum, r.at, r.hit = 1, 0, 0, 0, SK.Now(), {} end,
    act = function(r, what, x, y)
        if what ~= "click" or r.done or r.i > AIM_N then return end
        local now = SK.Now()
        local dx, dy = x - r.p.xs[r.i], y - r.p.ys[r.i]
        local d = sqrt(dx * dx + dy * dy)
        r.sum = r.sum + Score.aimOne(d, AIM_R, now - r.at)
        r.hit[r.i] = d <= AIM_R
        if r.i < AIM_N then SK.Play(d <= AIM_R * 0.3 and "sk-centre" or d <= AIM_R and "tap" or "sk-edge") end
        if d <= AIM_R then r.hits, r.tsum = r.hits + 1, r.tsum + (now - r.at) end
        r.i, r.at = r.i + 1, now
        if r.i > AIM_N then aimEnd(r) end
    end,
    timeout = aimEnd,
    build = function(v)
        brackets(v, 18)
        v.tgt = CreateFrame("Frame", nil, v)
        v.tgt:SetSize(AIM_R * 2, AIM_R * 2)
        bigDisc(v.tgt, AIM_R * 2, { 0.92, 0.18, 0.30 }, 1, "ARTWORK", 0):SetPoint("CENTER")
        bigDisc(v.tgt, AIM_R * 1.3, C.white, 1, "ARTWORK", 1):SetPoint("CENTER")
        bigDisc(v.tgt, AIM_R * 0.6, { 0.92, 0.18, 0.30 }, 1, "ARTWORK", 2):SetPoint("CENTER")
        v.count = text(v, 56, C.white, SW / 2, SH - 52)
        v.ripple = boldRing(v, AIM_R * 3, GOOD, 1, "OVERLAY")
        v.ripple:SetAlpha(0)
        v.float = Kit.Text(v, 26, GOOD, "CENTER")
        v.float:SetAlpha(0)
        v:EnableMouse(true)
        v:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" then return end
            local x, y = SK.Cursor(self)
            local r = self.r
            local playing = r and self.live and not r.done
            local hits = r and r.hits
            act(self, "click", x, y)
            if not playing then return end
            -- a ripple where you clicked, and a word on how it went
            local c = r.hits > hits and GOOD or BAD
            self.ripple:SetVertexColor(c[1], c[2], c[3])
            put(self.ripple, self, x, y)
            FX.Ripple(self.ripple, 1.6, 0.3)
            self.float:SetTextColor(c[1], c[2], c[3])
            setText(self.float, r.hits > hits and "+" or "miss")
            put(self.float, self, x, y + 30)
            FX.Rise(self.float, 30, 0.45)
            Games.Pop(self.count, 1.2, 0.15)
        end)
    end,
    paint = function(v, r)
        local i = (r.done or not r.i) and 0 or r.i
        if v.shownFor == r and v.i == i then return end
        v.shownFor, v.i = r, i
        if i < 1 or i > AIM_N then
            v.tgt:Hide()
            setText(v.count, r.done and TENTHS[r.hits or 0] or "")
        else
            put(v.tgt, v, r.p.xs[i], r.p.ys[i])
            v.tgt:Show()
            FX.PopIn(v.tgt, 0, 1.2)
            setText(v.count, TENTHS[r.hits or 0])
        end
    end,
})

-- ---------------------------------------------------------------- Rhythm
local R_LEAD, R_REST, R_MAX = 0.8, 0.6, 6
local function rhythmEnd(r)
    local n = r.p.n
    r.gaps = {}
    for i = 1, r.taps - 1 do r.gaps[i] = r.times[i + 1] - r.times[i] end
    local acc, e = Score.rhythm(r.p.gaps, r.gaps, n - 1)
    SK.Done(r, acc, floor(e * 1000 + 0.5) .. " ms off the beat", "on the beat")
end
add({
    key = "rhythm", name = "Rhythm", prompt = "Watch the beat, then click it back.",
    quiet = true, -- no last-seconds tick over the top of your own beat
    make = function(rng)
        local n = rng(4, R_MAX)
        local gaps, at, t = {}, { R_LEAD }, R_LEAD
        for i = 1, n - 1 do
            gaps[i] = rng(1, 2) * 0.3
            t = t + gaps[i]
            at[i + 1] = t
        end
        return { n = n, gaps = gaps, at = at, span = t - R_LEAD }
    end,
    time = function(p) return R_LEAD + p.span + R_REST + p.span + 5 end,
    start = function(r) r.state, r.t0, r.beat, r.taps, r.times, r.pulse = "listen", SK.Now(), 0, 0, {}, 0 end,
    step = function(r)
        if r.state ~= "listen" then return end
        local el, p = SK.Now() - r.t0, r.p
        while r.beat < p.n and el >= p.at[r.beat + 1] do
            r.beat, r.pulse = r.beat + 1, r.pulse + 1
            SK.Play("tick")
        end
        if r.beat >= p.n and el >= p.at[p.n] + R_REST then r.state = "tap" end
    end,
    act = function(r, what)
        if what ~= "tap" or r.done or r.state ~= "tap" then return end
        r.taps, r.pulse = r.taps + 1, r.pulse + 1
        r.times[r.taps] = SK.Now()
        SK.Play("tap")
        if r.taps >= r.p.n then rhythmEnd(r) end
    end,
    timeout = function(r)
        if (r.taps or 0) >= 2 then return rhythmEnd(r) end
        SK.Done(r, 0, "No beat", "on the beat")
    end,
    build = function(v)
        v.say = text(v, 44, C.white, SW / 2, SH - 62)
        -- the strip: fixed bars, taller here and there
        v.strip = CreateFrame("Frame", nil, v)
        v.strip:SetSize(SW - 40, 90)
        v.strip:SetPoint("CENTER", v, "BOTTOMLEFT", SW / 2, SH / 2)
        for i = 1, 56 do
            local h = 14 + floor(46 * abs(sin(i * 0.9) * sin(i * 0.23)))
            box(v.strip, 8, h, SOFT, 0.55, "ARTWORK"):SetPoint("CENTER", v.strip, "LEFT", (i - 0.5) * (SW - 40) / 56, 0)
        end
        v.flash = box(v.strip, SW - 40, 70, ACCENT, 1, "OVERLAY")
        v.flash:SetPoint("CENTER")
        v.flash:SetAlpha(0)
        v.pips, v.want, v.got = {}, {}, {}
        for i = 1, R_MAX do
            v.pips[i] = bigDisc(v, 30, C.white, 1, "ARTWORK")
            v.want[i] = bigDisc(v, 20, GOOD, 1, "OVERLAY")
            v.got[i] = bigDisc(v, 20, C.white, 1, "OVERLAY")
        end
        v.wantLabel = text(v, 14, GOOD, 24, SH / 2 + 66, "LEFT")
        v.wantLabel:SetText("Beat")
        v.gotLabel = text(v, 14, INK, 24, SH / 2 - 66, "LEFT")
        v.gotLabel:SetText("You")
        v:EnableMouse(true)
        v:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" then act(self, "tap") end end)
    end,
    paint = function(v, r)
        local p = r.p
        if v.shownFor ~= r then
            v.shownFor, v.pulse, v.lit, v.state = r, r.pulse or 0, nil, nil
            v.scale = min(200, (SW - 220) / max(0.3, p.span))
            for i = 1, R_MAX do
                v.pips[i]:SetShown(i <= p.n)
                put(v.pips[i], v, SW / 2 + (i - (p.n + 1) / 2) * 46, 70)
                v.want[i]:Hide()
                v.got[i]:Hide()
            end
            v.wantLabel:Hide()
            v.gotLabel:Hide()
        end
        if r.pulse and v.pulse ~= r.pulse then
            v.pulse = r.pulse
            FX.Flash(v.flash, 0.55, 0.22)
            Games.Pop(v.strip, 1.05, 0.16)
        end
        local state = r.done and "done" or r.state
        local lit = state == "listen" and r.beat or (r.taps or 0)
        if v.state == state and v.lit == lit then return end
        if v.state ~= state and state == "tap" then FX.PopIn(v.say) end
        v.state = state
        setText(v.say, state == "listen" and "Watch" or state == "tap" and "Your turn" or "")
        local taps = state == "listen" and 0 or (r.taps or 0)
        for i = 1, p.n do
            v.pips[i]:SetShown(state ~= "done")
            v.pips[i]:SetAlpha(i <= lit and 1 or 0.22)
            if i == lit and lit ~= v.lit then Games.Pop(v.pips[i], 1.35, 0.18) end
            -- each tap drops its own marker under the strip
            if i <= taps and not v.got[i]:IsShown() then
                put(v.got[i], v, clamp(110 + (r.times[i] - r.times[1]) * v.scale, 110, SW - 30), SH / 2 - 66)
                v.got[i]:Show()
                FX.PopIn(v.got[i])
            end
        end
        v.lit = lit
        v.gotLabel:SetShown(taps > 0)
    end,
    -- the real beats land above the strip, one after another
    reveal = function(v, r, k)
        local p = r.p
        v.wantLabel:Show()
        for i = 1, p.n do
            if k >= (i - 1) / p.n and not v.want[i]:IsShown() then
                put(v.want[i], v, 110 + (p.at[i] - R_LEAD) * (v.scale or 100), SH / 2 + 66)
                v.want[i]:Show()
                FX.PopIn(v.want[i])
            end
        end
    end,
})

-- ---------------------------------------------------------------- Chimp
local G_COLS, G_ROWS, G_CELL, G_GAP = 8, 4, 80, 10
local G_X0 = (SW - (G_COLS * G_CELL + (G_COLS - 1) * G_GAP)) / 2
local G_Y0 = 40   -- clear of the countdown badge in the top corner
local OFS = {}
for a = 0, 8 do for b = 1, 8 do OFS[a * 10 + b] = a .. " of " .. b .. " in order" end end
local function ofText(a, b)
    if a >= b then return "all " .. b .. " in order" end
    return OFS[a * 10 + b] or (a .. " of " .. b .. " in order")
end
add({
    key = "chimp", name = "Chimp", prompt = "Remember the numbers. Pick in order.",
    make = function(rng)
        local n = rng(5, 7)
        local cells, at, free = {}, {}, {}
        for i = 1, G_COLS * G_ROWS do free[i] = i end
        for i = 1, n do
            local k = rng(1, #free)
            cells[i] = table.remove(free, k)
            at[cells[i]] = i
        end
        return { n = n, cells = cells, at = at, show = 0.4 * n + 0.6 }
    end,
    time = function(p) return p.show + 8 end,
    start = function(r) r.state, r.next = "show", 1 end,
    step = function(r)
        if r.state == "show" and r.t >= r.p.show then r.state = "hide" end
    end,
    act = function(r, what, cell)
        if what ~= "cell" or r.done or r.state ~= "hide" then return end
        local p = r.p
        if cell == p.cells[r.next] then
            r.next = r.next + 1
            SK.Play("step")
            if r.next > p.n then SK.Done(r, 100, ofText(p.n, p.n), ofText(p.n, p.n)) end
        elseif not p.at[cell] or p.at[cell] >= r.next then
            r.wrong = cell
            SK.Done(r, Score.chimp(r.next - 1, p.n), ofText(r.next - 1, p.n), ofText(p.n, p.n))
        end
    end,
    timeout = function(r) SK.Done(r, Score.chimp(r.next - 1, r.p.n), ofText(r.next - 1, r.p.n), ofText(r.p.n, r.p.n)) end,
    build = function(v)
        v.cells = {}
        for i = 1, G_COLS * G_ROWS do
            local col, row = (i - 1) % G_COLS, floor((i - 1) / G_COLS)
            local b = CreateFrame("Button", nil, v)
            b:SetSize(G_CELL, G_CELL)
            b:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", G_X0 + col * (G_CELL + G_GAP), G_Y0 + (G_ROWS - 1 - row) * (G_CELL + G_GAP))
            b.fill = b:CreateTexture(nil, "BACKGROUND")
            b.fill:SetAllPoints()
            b.num = Kit.Text(b, 40, C.white, "CENTER")
            b.num:SetPoint("CENTER")
            b:SetScript("OnMouseDown", function(self, button)
                if button ~= "LeftButton" then return end
                local r = v.r
                local was = r and v.live and not r.done and r.state == "hide" and r.next
                act(v, "cell", i)
                if not was then return end
                -- right: a little jump. wrong: a shake.
                if r.next > was then Games.Pop(self, 1.12, 0.16) elseif r.wrong == i then FX.Shake(self) end
            end)
            v.cells[i] = b
        end
    end,
    paint = function(v, r)
        local state = r.done and "done" or r.state
        if v.shownFor == r and v.state == state and v.next == r.next then return end
        local fresh = v.shownFor ~= r
        v.shownFor, v.state, v.next = r, state, r.next
        local p = r.p
        for i = 1, G_COLS * G_ROWS do
            local b, order = v.cells[i], p.at[i]
            if order or (state == "done" and r.wrong == i) then
                local open = order and (state ~= "hide" or order < (r.next or 1))
                b:Show()
                setText(b.num, open and tostring(order) or "")
                if r.wrong == i and state == "done" then
                    b.fill:SetColorTexture(0.62, 0.18, 0.18, 1)
                elseif order and state ~= "show" and order < (r.next or 1) then
                    b.fill:SetColorTexture(0.16, 0.44, 0.24, 1)
                else
                    b.fill:SetColorTexture(0.22, 0.24, 0.30, 1)
                end
                -- the numbers arrive in order, quickly
                if fresh and order then FX.PopIn(b, (order - 1) * 0.05) end
            else
                b:Hide()
            end
        end
    end,
})

-- ---------------------------------------------------------------- colour picker (Colour and Class Colour)
local PK = 240
local function gradient(t, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
    if not (t.SetGradient and CreateColor) then return false end
    t:SetColorTexture(1, 1, 1, 1)
    return (pcall(t.SetGradient, t, orientation, CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2)))
end
local function makePicker(v, x, y)
    local pk = { x = x, y = y }
    local sq = CreateFrame("Frame", nil, v)
    sq:SetSize(PK, PK)
    sq:SetPoint("BOTTOMLEFT", v, "BOTTOMLEFT", x, y)
    pk.sq = sq
    pk.base = sq:CreateTexture(nil, "BACKGROUND")
    pk.base:SetAllPoints()
    local white = sq:CreateTexture(nil, "BORDER")
    white:SetAllPoints()
    local black = sq:CreateTexture(nil, "ARTWORK")
    black:SetAllPoints()
    -- white fades out to the right, black fades out to the top: together the usual colour square
    if not (gradient(white, "HORIZONTAL", 1, 1, 1, 1, 1, 1, 1, 0) and gradient(black, "VERTICAL", 0, 0, 0, 1, 0, 0, 0, 0)) then
        white:Hide()
        black:Hide()
    end
    Kit.Edge(sq, C.borderDim)
    pk.dotEdge = disc(sq, 24, { 0, 0, 0 }, 1, "OVERLAY", 1)
    pk.dot = disc(sq, 18, C.white, 1, "OVERLAY", 2)
    local strip = CreateFrame("Frame", nil, v)
    strip:SetSize(PK, 30)
    strip:SetPoint("TOPLEFT", sq, "BOTTOMLEFT", 0, -14)
    pk.strip = strip
    for i = 0, 5 do
        local t = strip:CreateTexture(nil, "ARTWORK")
        t:SetSize(PK / 6 + 0.5, 30)
        t:SetPoint("LEFT", strip, "LEFT", i * PK / 6, 0)
        local r1, g1, b1 = SK.HSV(i * 60, 1, 1)
        local r2, g2, b2 = SK.HSV((i + 1) * 60, 1, 1)
        if not gradient(t, "HORIZONTAL", r1, g1, b1, 1, r2, g2, b2, 1) then t:SetColorTexture(r1, g1, b1, 1) end
    end
    Kit.Edge(strip, C.borderDim)
    pk.bar = box(strip, 6, 40, C.white, 1, "OVERLAY")
    sq:EnableMouse(true)
    sq:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then pk.drag = "sv" end end)
    sq:SetScript("OnMouseUp", function() pk.drag = nil end)
    strip:EnableMouse(true)
    strip:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then pk.drag = "hue" end end)
    strip:SetScript("OnMouseUp", function() pk.drag = nil end)
    function pk:Shown(on)
        sq:SetShown(on)
        strip:SetShown(on)
        if not on then self.drag = nil end
    end
    function pk:Drag(r)
        if not self.drag then return end
        if not (held() and v.live) or r.done then
            self.drag = nil
            return
        end
        local cx, cy = SK.Cursor(v)
        if self.drag == "sv" then
            act(v, "pick", r.h, clamp((cx - x) / PK, 0, 1), clamp((cy - y) / PK, 0, 1))
        else
            act(v, "pick", clamp((cx - x) / PK, 0, 1) * 359.9, r.s, r.v)
        end
    end
    function pk:Paint(r)
        if self.h ~= r.h then
            self.h = r.h
            self.base:SetColorTexture(SK.HSV(r.h, 1, 1))
            self.bar:ClearAllPoints()
            self.bar:SetPoint("CENTER", strip, "LEFT", r.h / 360 * PK, 0)
            self.s = nil
        end
        if self.s ~= r.s or self.v ~= r.v then
            self.s, self.v = r.s, r.v
            self.dot:ClearAllPoints()
            self.dot:SetPoint("CENTER", sq, "BOTTOMLEFT", r.s * PK, r.v * PK)
            self.dotEdge:ClearAllPoints()
            self.dotEdge:SetPoint("CENTER", self.dot, "CENTER")
            self.dot:SetVertexColor(SK.HSV(r.h, r.s, r.v))
            return true
        end
        return false
    end
    return pk
end
local function colourEnd(r)
    local tr, tg, tb = r.def.target(r.p)
    local mr, mg, mb = SK.HSV(r.h, r.s, r.v)
    SK.Done(r, Score.colour(tr, tg, tb, mr, mg, mb), SK.Hex(mr, mg, mb), SK.Hex(tr, tg, tb))
end
local function colourAct(r, what, h, s, v)
    if r.done or r.state ~= "pick" then return end
    if what == "pick" then
        r.h, r.s, r.v, r.touched = clamp(tonumber(h) or 0, 0, 359.9), clamp(tonumber(s) or 0, 0, 1), clamp(tonumber(v) or 0, 0, 1), true
    elseif what == "lock" and r.touched then
        colourEnd(r)
    end
end
local function colourTimeout(r)
    if r.touched then return colourEnd(r) end
    local tr, tg, tb = r.def.target(r.p)
    SK.Done(r, 0, "No answer", SK.Hex(tr, tg, tb))
end
-- the parts both colour rounds share: the picker in the middle, your colour and the lock on the right
local function colourBuild(v)
    v.pk = makePicker(v, SW / 2 - PK / 2 + 30, 170)
    v.mine = swatch(v, 130, 130, SW - 110, 330)
    v.mine.label:SetText("Yours")
    Kit.SetFont(v.mine.label, 14)
    v.lock = lockButton(v, SW - 110, 150, function() act(v, "lock") end)
    v.want = swatch(v, 180, 180, 140, 290)
    v.want.label:SetText("Target")
    Kit.SetFont(v.want.label, 14)
end
-- the real colour fades in beside yours
local function colourReveal(v, r, k)
    v.want:SetAlpha(k)
end
local function colourPaint(v, r, picking)
    local mode = picking and 1 or r.done and 2 or 0
    if v.mode ~= mode then
        if mode == 2 and v.mode == 1 then Games.Pop(v.mine, 1.12, 0.2) end
        if mode == 1 then FX.Fade(v.pk.sq, 0.2) end
        v.mode = mode
        v.pk:Shown(picking)
        v.lock:SetShown(picking)
        v.mine:SetShown(mode > 0)
    end
    if picking then v.pk:Drag(r) end
    if v.pk:Paint(r) or v.mineFor ~= r then
        v.mineFor = r
        v.mine.fill:SetColorTexture(SK.HSV(r.h or 0, r.s or 0, r.v or 0.5))
    end
end

add({
    key = "colour", name = "Colour", prompt = "Remember this colour, then mix it again.",
    make = function(rng) return { h = rng(0, 359), s = rng(35, 100) / 100, v = rng(45, 100) / 100, show = 3 } end,
    time = function(p) return p.show + 12 end,
    target = function(p) return SK.HSV(p.h, p.s, p.v) end,
    start = function(r) r.state, r.h, r.s, r.v, r.touched = "show", 0, 0, 0.5, false end,
    step = function(r)
        if r.state == "show" and r.t >= r.p.show then r.state = "pick" end
    end,
    act = colourAct,
    timeout = colourTimeout,
    build = colourBuild,
    reveal = colourReveal,
    paint = function(v, r)
        local state = r.done and "done" or r.state
        if v.shownFor ~= r or v.state ~= state then
            v.shownFor, v.state = r, state
            v.pk.h, v.mineFor = nil, nil
            v.want:SetAlpha(1)
            if state == "show" then Games.Pop(v.want, 1.08, 0.25) end
            v.want:SetShown(state ~= "pick")
            v.want.label:SetShown(state == "done")
            v.want:ClearAllPoints()
            v.want:SetPoint("CENTER", v, "BOTTOMLEFT", state == "show" and SW / 2 or 140, state == "show" and SH / 2 or 290)
            v.want:SetSize(state == "show" and 280 or 180, state == "show" and 280 or 180)
            v.want.fill:SetColorTexture(SK.HSV(r.p.h, r.p.s, r.p.v))
        end
        colourPaint(v, r, state == "pick")
    end,
})

-- ---------------------------------------------------------------- Class Colour
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CLASS_FALLBACK = {
    WARRIOR = { "Warrior", 0.78, 0.61, 0.43 }, PALADIN = { "Paladin", 0.96, 0.55, 0.73 }, HUNTER = { "Hunter", 0.67, 0.83, 0.45 },
    ROGUE = { "Rogue", 1.00, 0.96, 0.41 }, PRIEST = { "Priest", 1.00, 1.00, 1.00 }, SHAMAN = { "Shaman", 0.00, 0.44, 0.87 },
    MAGE = { "Mage", 0.25, 0.78, 0.92 }, WARLOCK = { "Warlock", 0.53, 0.53, 0.93 }, DRUID = { "Druid", 1.00, 0.49, 0.04 },
}
local QUALITY = { { 2, "Uncommon", 0.12, 1.00, 0.00 }, { 3, Addon.TrAs("Rare", "quality"), 0.00, 0.44, 0.87 }, { 4, "Epic", 0.64, 0.21, 0.93 }, { 5, "Legendary", 1.00, 0.50, 0.00 } }
SK.Classes, SK.Quality = CLASSES, QUALITY
-- r, g, b, name of what this round asks for; the game client's own colours when it has them
local function classTarget(p)
    if p.q then
        local q = QUALITY[p.q]
        local c = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[q[1]]
        if type(c) == "table" and type(c.r) == "number" and not (c.r == 1 and c.g == 1 and c.b == 1) then return c.r, c.g, c.b, q[2] end
        return q[3], q[4], q[5], q[2]
    end
    local token = CLASSES[p.c]
    local fb = CLASS_FALLBACK[token]
    local names = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE or nil
    local name = names and type(names[token]) == "string" and names[token] or fb[1]
    local c = type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[token]
    if type(c) == "table" and type(c.r) == "number" then return c.r, c.g, c.b, name end
    return fb[2], fb[3], fb[4], name
end
add({
    key = "class", name = "Class Colour", prompt = "Pick this class's colour.",
    promptFor = function(p) return p.q and "Pick this item quality's colour." or "Pick this class's colour." end,
    make = function(rng)
        if rng(1, 4) == 1 then return { q = rng(1, #QUALITY) } end
        return { c = rng(1, #CLASSES) }
    end,
    time = function() return 12 end,
    target = classTarget,
    start = function(r) r.state, r.h, r.s, r.v, r.touched = "pick", 0, 0, 0.5, false end,
    act = colourAct,
    timeout = colourTimeout,
    reveal = colourReveal,
    build = function(v)
        colourBuild(v)
        v.want:ClearAllPoints()
        v.want:SetPoint("CENTER", v, "BOTTOMLEFT", 140, 110)
        v.want:SetSize(150, 60)
        v.crest = v:CreateTexture(nil, "ARTWORK")
        v.crest:SetSize(140, 140)
        put(v.crest, v, 140, 340)
        v.name = text(v, 38, SOFT, 140, 236)
        v.kind = text(v, 14, SOFT, 140, 202)
    end,
    paint = function(v, r)
        local over = r.done and true or false
        if v.shownFor ~= r or v.over ~= over then
            v.shownFor, v.over = r, over
            v.pk.h, v.mineFor = nil, nil
            local tr, tg, tb, name = classTarget(r.p)
            setText(v.name, name)
            setText(v.kind, r.p.q and "item quality" or "")
            -- grey until the answer is in
            if over then v.name:SetTextColor(Games.Readable(tr, tg, tb)) else v.name:SetTextColor(SOFT[1], SOFT[2], SOFT[3]) end
            local coords = r.p.c and type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[CLASSES[r.p.c]]
            if type(coords) == "table" and coords[4] then
                v.crest:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
                v.crest:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
                if v.crest.SetDesaturated then v.crest:SetDesaturated(not over) end
                v.crest:Show()
            else
                v.crest:Hide()
            end
            v.want:SetShown(over)
            v.want:SetAlpha(1)
            v.want.fill:SetColorTexture(tr, tg, tb, 1)
            if over then Games.Pop(v.name, 1.2, 0.25) else FX.PopIn(v.name) end
        end
        colourPaint(v, r, not over)
    end,
})

-- ---------------------------------------------------------------- Count
-- The further into a run, the more dots there are, the less time to look and the closer they crowd.
-- They mostly sit in clumps, which is far harder to take in than an even scatter. From the third
-- step on some dots are another colour and don't count, and from the fourth the sizes vary.
-- Two dots never sit closer than "gap" from middle to middle, so each one can still be told apart.
local CNT_LO, CNT_HI = 5, 36
local CNT_MAX, CNT_ODD_MAX = 30, 8
local CNT_LEVELS = {
    { lo = 8, hi = 14, show = 2.2, gap = 46, odd = 0 },
    { lo = 11, hi = 18, show = 2.0, gap = 40, odd = 0 },
    { lo = 14, hi = 22, show = 1.9, gap = 34, odd = 4 },
    { lo = 17, hi = 26, show = 1.8, gap = 28, odd = 6 },
    { lo = 20, hi = 30, show = 1.7, gap = 24, odd = CNT_ODD_MAX },
}
local CNT_ODD = { { 1.00, 0.40, 0.36 }, { 0.36, 0.60, 1.00 } }
local CNT_X0, CNT_X1, CNT_Y0, CNT_Y1 = 44, SW - 44, 44, SH - 92
local COUNTS = {}
for i = 0, CNT_HI do COUNTS[i] = tostring(i) end
local function countTarget(p) return p.n .. (p.odd > 0 and " white dots" or " dots") end
add({
    key = "count", name = "Count", prompt = "How many dots did you see?",
    promptFor = function(p) return p.odd > 0 and "Count the white dots only." or "How many dots did you see?" end,
    make = function(rng, level)
        level = level or 0
        local L = CNT_LEVELS[min(#CNT_LEVELS, level + 1)]
        local n = rng(L.lo, L.hi)
        local odd = L.odd > 0 and rng(floor(L.odd / 2), L.odd) or 0
        local clumps = {}
        if rng(1, 10) <= (level > 0 and 7 or 5) then
            for i = 1, rng(2, 4) do clumps[i] = { rng(140, SW - 140), rng(120, SH - 160), rng(60, 110) } end
        end
        local xs, ys, ss, oc = {}, {}, {}, {}
        for i = 1, n + odd do
            local x, y, gap = 0, 0, L.gap
            for try = 1, 160 do
                local c = try <= 60 and clumps[1] and clumps[rng(1, #clumps)]
                if c then
                    x = c[1] + floor((rng(-100, 100) + rng(-100, 100)) / 200 * c[3] * 1.7)
                    y = c[2] + floor((rng(-100, 100) + rng(-100, 100)) / 200 * c[3] * 1.3)
                else
                    x, y = rng(CNT_X0, CNT_X1), rng(CNT_Y0, CNT_Y1)
                end
                local clear = x >= CNT_X0 and x <= CNT_X1 and y >= CNT_Y0 and y <= CNT_Y1
                if clear then
                    for k = 1, i - 1 do
                        local dx, dy = x - xs[k], y - ys[k]
                        if dx * dx + dy * dy < gap * gap then clear = false break end
                    end
                end
                if clear then break end
            end
            xs[i], ys[i] = x, y
            ss[i] = level >= 3 and rng(24, 32) or 30
            if i > n then oc[i - n] = level >= 4 and rng(1, 2) or 1 end
        end
        return { n = n, odd = odd, xs = xs, ys = ys, ss = ss, oc = oc, show = L.show, gap = L.gap }
    end,
    time = function(p) return p.show + 8 end,
    start = function(r) r.state = "show" end,
    step = function(r)
        if r.state == "show" and r.t >= r.p.show then r.state = "pick" end
    end,
    act = function(r, what, k)
        if what ~= "pick" or r.done or r.state ~= "pick" then return end
        k = tonumber(k) or 0
        SK.Done(r, Score.count(r.p.n, k, r.classic), k .. " dots", countTarget(r.p))
    end,
    timeout = function(r) SK.Done(r, 0, "No answer", countTarget(r.p)) end,
    build = function(v)
        v.dots, v.keys = {}, {}
        for i = 1, CNT_MAX + CNT_ODD_MAX do v.dots[i] = bigDisc(v, 30, C.white, 1, "ARTWORK") end
        v.ask = text(v, 40, C.white, SW / 2, SH - 86)
        v.ask:SetText("How many?")
        for k = CNT_LO, CNT_HI do
            local i = k - CNT_LO
            local b = Kit.Button(v, COUNTS[k], 78, 54, function() act(v, "pick", k) end)
            b:SetPoint("CENTER", v, "BOTTOMLEFT", SW / 2 + (i % 8 - 3.5) * 88, 304 - floor(i / 8) * 62)
            if b.label then Kit.SetFont(b.label, 24) end
            v.keys[#v.keys + 1] = b
        end
    end,
    paint = function(v, r)
        local state = r.done and "done" or r.state
        if v.shownFor == r and v.state == state then return end
        v.shownFor, v.state = r, state
        local p = r.p
        local all = p.n + p.odd
        local beat = min(0.012, 0.2 / all)
        for i = 1, #v.dots do
            local d = v.dots[i]
            if i <= all and state ~= "pick" then
                local c = i > p.n and CNT_ODD[p.oc[i - p.n]] or C.white
                d:SetVertexColor(c[1], c[2], c[3], 1)
                d:SetSize(p.ss[i], p.ss[i])
                put(d, v, p.xs[i], p.ys[i])
                d:Show()
                -- they all arrive within a fifth of a second; at the end they are counted back one by one (see reveal)
                if state == "show" then FX.PopIn(d, (i - 1) * beat) end
            else
                d:Hide()
            end
        end
        v.ask:SetShown(state == "pick")
        if state == "pick" then FX.PopIn(v.ask) end
        for n, b in ipairs(v.keys) do
            b:SetShown(state == "pick")
            if state == "pick" then FX.Fade(b, 0.12, 0.02 + (n - 1) * 0.005) end
        end
    end,
})

-- ---------------------------------------------------------------- Split
local BAR_W, BAR_H = 640, 84
local BAR_X, BAR_Y = (SW - BAR_W) / 2, SH / 2 - 50
add({
    key = "split", name = "Split", prompt = "Cut the bar where the number says.",
    make = function(rng)
        local want = rng(10, 90)
        if want == 50 then want = 45 end
        return { want = want }
    end,
    time = function() return 8 end,
    start = function(r) r.state = "cut" end,
    act = function(r, what, frac)
        if what ~= "cut" or r.done then return end
        r.got = clamp(tonumber(frac) or 0, 0, 1) * 100
        SK.Done(r, Score.split(r.p.want, r.got), ("cut at %.1f%%"):format(r.got), r.p.want .. "% from the left")
    end,
    timeout = function(r) SK.Done(r, 0, "No cut", r.p.want .. "% from the left") end,
    build = function(v)
        v.goal = text(v, 92, C.white, 36, SH - 66, "LEFT")
        v.say = text(v, 20, SOFT, 40, SH - 132, "LEFT")
        v.say:SetText("from the left")
        v.bar = box(v, BAR_W, BAR_H, { 0.26, 0.29, 0.37 }, 1, "BORDER")
        put(v.bar, v, SW / 2, BAR_Y)
        v.left = box(v, 8, BAR_H + 16, ACCENT, 1, "ARTWORK")
        put(v.left, v, BAR_X, BAR_Y)
        v.mark = box(v, 6, BAR_H + 40, C.white, 1, "OVERLAY", 2)
        v.truth = box(v, 6, BAR_H + 40, GOOD, 1, "OVERLAY", 1)
        v:EnableMouse(true)
        v:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" then return end
            local x, y = SK.Cursor(self)
            if abs(y - BAR_Y) <= BAR_H / 2 + 14 and x >= BAR_X - 8 and x <= BAR_X + BAR_W + 8 then act(self, "cut", (x - BAR_X) / BAR_W) end
        end)
    end,
    paint = function(v, r)
        if v.shownFor ~= r then
            v.shownFor, v.x, v.over = r, nil, nil
            setText(v.goal, r.p.want .. "%")
            v.truth:Hide()
            v.mark:Hide()
        end
        if r.done then
            if not v.over then
                v.over = true
                v.truth:Show()
                v.mark:SetShown(r.got ~= nil)
                if r.got then put(v.mark, v, BAR_X + r.got / 100 * BAR_W, BAR_Y) end
                r.def.reveal(v, r, 1)
            end
            return
        end
        -- the cut line follows the mouse along the bar
        local x, y = SK.Cursor(v)
        if abs(y - BAR_Y) > BAR_H / 2 + 14 or x < BAR_X - 8 or x > BAR_X + BAR_W + 8 then x = -1 else x = floor(clamp(x, BAR_X, BAR_X + BAR_W)) end
        if v.x ~= x then
            v.x = x
            v.mark:SetShown(x >= 0)
            if x >= 0 then put(v.mark, v, x, BAR_Y) end
        end
    end,
    -- the true cut slides along from yours
    reveal = function(v, r, k)
        local from = r.got or r.p.want
        put(v.truth, v, BAR_X + (from + (r.p.want - from) * ease(k)) / 100 * BAR_W, BAR_Y)
    end,
})

-- ---------------------------------------------------------------- Size
local SZ_SHOW, SZ_GAP, SZ_RATE, SZ_MAX = 2.0, 0.6, 85, 200
local function sizeEnd(r)
    r.holding = false
    local off = floor((r.rad - r.p.want) / r.p.want * 100 + 0.5)
    SK.Done(r, Score.size(r.p.want, r.rad), off == 0 and "spot on" or off > 0 and (off .. "% too big") or (-off .. "% too small"), "the same size")
end
add({
    key = "size", name = "Size", prompt = "Match the circle from memory.",
    make = function(rng) return { want = rng(45, 160) } end,
    time = function() return SZ_SHOW + SZ_GAP + 7 end,
    start = function(r) r.state, r.rad, r.holding, r.used = "show", 0, false, false end,
    step = function(r, dt)
        if r.state == "show" and r.t >= SZ_SHOW then r.state = "gap" end
        if r.state == "gap" and r.t >= SZ_SHOW + SZ_GAP then r.state = "grow" end
        if r.holding then
            r.rad = r.rad + SZ_RATE * dt
            if r.rad >= SZ_MAX then
                r.rad = SZ_MAX
                sizeEnd(r)
            end
        end
    end,
    act = function(r, what)
        if r.done or r.state ~= "grow" then return end
        if what == "down" and not r.used then
            r.holding, r.used = true, true
        elseif what == "up" and r.holding then
            sizeEnd(r)
        end
    end,
    timeout = function(r)
        if r.used then return sizeEnd(r) end
        SK.Done(r, 0, "No answer", "the same size")
    end,
    build = function(v)
        v.want = boldRing(v, 100, GOOD, 1, "ARTWORK", 1)
        v.mine = bigDisc(v, 2, ACCENT, 0.9, "BORDER")
        v.halo = bigDisc(v, 2, ACCENT, 0.3, "BACKGROUND", 2)
        v.halo:Hide()
        put(v.mine, v, SW / 2, SH / 2)
        put(v.halo, v, SW / 2, SH / 2)
        put(v.want, v, SW / 2, SH / 2)
        v.say = text(v, 22, INK, SW / 2, 26)
        v:EnableMouse(true)
        v:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" then act(self, "down") end end)
        v:SetScript("OnMouseUp", function(self) act(self, "up") end)
    end,
    paint = function(v, r)
        local state = r.done and "done" or r.state
        if v.shownFor ~= r or v.state ~= state then
            v.shownFor, v.state, v.rad = r, state, nil
            v.want:SetSize(r.p.want * 2, r.p.want * 2)
            v.want:SetAlpha(1)
            v.want:SetShown(state == "show" or state == "done")
            if state == "show" then Games.Pop(v.want, 1.1, 0.25) end
            setText(v.say, state == "grow" and "Hold to grow, let go to lock" or "")
            if state == "done" then Games.Pop(v.mine, 1.06, 0.2) end
        end
        if r.holding and not held() then act(v, "up") end
        local rad = (state == "grow" or state == "done") and (r.rad or 0) or 0
        if v.rad ~= rad then
            v.rad = rad
            v.mine:SetShown(rad > 0)
            v.mine:SetSize(max(2, rad * 2), max(2, rad * 2))
        end
        -- a soft halo breathes round the circle while you hold
        if r.holding then
            v.halo:Show()
            v.halo:SetSize(rad * 2 + 18, rad * 2 + 18)
            v.halo:SetAlpha(0.22 + 0.14 * sin(r.t * 9))
        elseif v.halo:IsShown() then
            v.halo:Hide()
        end
    end,
    -- the circle you were shown comes back over yours
    reveal = function(v, r, k)
        local size = r.p.want * 2 * (0.8 + 0.2 * ease(k))
        v.want:SetSize(size, size)
        v.want:SetAlpha(k)
    end,
})

-- ---------------------------------------------------------------- each game's own motion
-- So that no two rounds feel alike, every mini-game brings its own:
--   intro(I, t)       what its icon does while the round is announced. I is the window's intro frame with a
--                     few spare shapes (I.icon, I.wash, I.loop, I.pen, I.l1, I.l2, I.bars, I.dots); t is seconds.
--   idle(v, r)        a little life on the stage while you play (optional).
--   reveal(v, r, k)   how the answer is set against the target when the round ends, k from 0 to 1.
--   revealTime        how long that takes (0.45 s if not given).
--   fresh(v, r)       puts back whatever the reveal moved, when the next round of that game starts.
-- All of it is driven by the window's loop: plain numbers in, positions and sizes out, nothing kept running.
local Z_X, Z_Y, Z_S = SW / 2, SH / 2 + 140, 104
local NAVY = { 0.05, 0.06, 0.11 }
local NUM = {}
for i = 0, 40 do NUM[i] = tostring(i) end
local function unit(x) return x < 0 and 0 or x > 1 and 1 or x end
-- past the mark by a few per cent, then back
local function spring(k)
    local t = unit(k) - 1
    return 1 + 2.4 * t * t * t + 1.4 * t * t
end
SK.Spring = spring
local function tint(tex, c, a) tex:SetVertexColor(c[1], c[2], c[3], a or 1) end
local function icon(I, x, y, size, alpha)
    put(I.icon, I, x, y)
    I.icon:SetSize(size, size)
    I.icon:SetAlpha(alpha or 1)
end
local function seg(line, I, x1, y1, x2, y2)
    line:SetStartPoint("BOTTOMLEFT", I, x1, y1)
    line:SetEndPoint("BOTTOMLEFT", I, x2, y2)
    line:Show()
end
local function classRGB(i)
    local c = CLASS_FALLBACK[CLASSES[(i - 1) % #CLASSES + 1]]
    return c[2], c[3], c[4]
end

-- the spare shapes, made once for the window's intro frame
function SK.IntroKit(I)
    I.wash = I:CreateTexture(nil, "BACKGROUND")
    I.wash:SetAllPoints()
    I.wash:SetColorTexture(1, 1, 1, 1)
    I.wash:SetAlpha(0)
    I.loop = boldRing(I, 100, ACCENT, 1, "BORDER")
    I.icon = I:CreateTexture(nil, "ARTWORK", nil, 2)
    I.pen = bigDisc(I, 16, ACCENT, 1, "ARTWORK", 3)
    I.l1 = I:CreateLine(nil, "ARTWORK", nil, 1)
    I.l2 = I:CreateLine(nil, "ARTWORK", nil, 1)
    I.bars, I.dots = {}, {}
    for i = 1, 9 do I.bars[i] = box(I, 10, 10, INK, 1, "ARTWORK") end
    for i = 1, 12 do I.dots[i] = bigDisc(I, 14, INK, 1, "ARTWORK") end
    return I
end
-- before a round is announced: this game's icon, at rest in its place, and the spare shapes put away
function SK.IntroReset(I, key)
    I.key = key
    I.icon:SetTexture(MEDIA .. "sk-i-" .. key, nil, nil, "TRILINEAR")
    if I.icon.SetRotation then I.icon:SetRotation(0) end
    tint(I.icon, ACCENT)
    icon(I, Z_X, Z_Y, Z_S, 1)
    I.icon:Show()
    I.wash:SetColorTexture(1, 1, 1, 1)
    I.wash:SetAlpha(0)
    I.loop:Hide()
    I.loop:SetAlpha(1)
    tint(I.loop, ACCENT)
    I.pen:Hide()
    I.pen:SetAlpha(1)
    tint(I.pen, ACCENT)
    I.l1:Hide()
    I.l2:Hide()
    for i = 1, 9 do
        I.bars[i]:Hide()
        I.bars[i]:SetAlpha(1)
    end
    for i = 1, 12 do
        I.dots[i]:Hide()
        I.dots[i]:SetAlpha(1)
    end
end
SK.IntroZone = { x = Z_X, y = Z_Y, size = Z_S }

local function style(key, t)
    local def = SK.ByKey[key]
    def.intro, def.idle, def.revealTime = t.intro, t.idle, t.revealTime
    if t.reveal then def.reveal = t.reveal end
    if t.fresh then
        local paint, fresh = def.paint, t.fresh
        def.paint = function(v, r)
            if v.styledFor ~= r then
                v.styledFor = r
                fresh(v, r)
            end
            return paint(v, r)
        end
    end
end

-- Reaction: the bolt drops out of the sky, strikes, and the stage flashes. At the end a gauge runs out to your time.
style("reaction", {
    revealTime = 0.5,
    intro = function(I, t)
        local k = unit(t / 0.22)
        local since = t - 0.22
        if since < 0 then
            icon(I, Z_X, Z_Y + 170 * (1 - k * k), Z_S, k)
            return
        end
        tint(I.icon, GOOD)
        icon(I, Z_X + (since < 0.5 and (1 - since / 0.5) * 7 * sin(since * 70) or 0), Z_Y, Z_S, 1)
        I.wash:SetAlpha(since < 0.3 and 0.5 * (1 - since / 0.3) or 0)
    end,
    idle = function(v, r)
        -- "Wait..." breathes, at a pace that says nothing about when
        local a = r.state == "wait" and 0.78 + 0.22 * sin(r.t * 4.2) or 1
        if v.bigA ~= a then
            v.bigA = a
            v.big:SetAlpha(a)
        end
    end,
    fresh = function(v)
        if not v.track then
            v.track = box(v, 440, 12, INK, 0.18, "ARTWORK")
            put(v.track, v, SW / 2, SH / 2 - 96)
            v.fillBar = box(v, 1, 12, GOOD, 1, "ARTWORK", 1)
            v.fillBar:SetPoint("LEFT", v.track, "LEFT", 0, 0)
            v.lo = text(v, 13, SOFT, SW / 2 - 220, SH / 2 - 120, "LEFT")
            v.lo:SetText("200 ms")
            v.hi = Kit.Text(v, 13, SOFT, "RIGHT")
            v.hi:SetPoint("RIGHT", v, "BOTTOMLEFT", SW / 2 + 220, SH / 2 - 120)
            v.hi:SetText("1 s")
        end
        v.track:Hide()
        v.fillBar:Hide()
        v.lo:Hide()
        v.hi:Hide()
        v.bigA = 1
        v.big:SetAlpha(1)
    end,
    reveal = function(v, r, k)
        v.big:SetAlpha(1)
        if not (r.ms and v.track) then return end
        local c = r.acc >= 80 and GOOD or r.acc < 40 and BAD or ACCENT
        v.track:Show()
        v.lo:Show()
        v.hi:Show()
        v.fillBar:Show()
        v.fillBar:SetColorTexture(c[1], c[2], c[3], 1)
        v.fillBar:SetWidth(max(2, 440 * unit((r.ms - 200) / 800) * ease(k)))
    end,
})

-- Stop: the watch lands and its hand runs once round. At the end a dial of dots round the pad fills as far as you scored.
local STOP_PX, STOP_PY = SW - 200, SH / 2 - 10
style("stop", {
    revealTime = 0.55,
    intro = function(I, t)
        local s = Z_S * spring(t / 0.35)
        icon(I, Z_X, Z_Y, s, unit(t / 0.15))
        local a = pi / 2 - 2 * pi * ease(t / 1.5)
        I.l1:SetThickness(5)
        I.l1:SetColorTexture(BAD[1], BAD[2], BAD[3], unit(t / 0.2))
        seg(I.l1, I, Z_X, Z_Y - 6, Z_X + cos(a) * 30, Z_Y - 6 + sin(a) * 30)
    end,
    idle = function(v, r)
        -- the glow behind the pad beats once a second, with the clock
        local el = SK.Now() - (r.t0 or SK.Now())
        local s = 300 + 16 * (1 - (el % 1))
        v.halo:SetSize(s, s)
    end,
    fresh = function(v)
        if not v.dial then
            v.dial = {}
            for i = 1, 24 do
                local a = pi / 2 - (i - 1) / 24 * 2 * pi
                v.dial[i] = bigDisc(v, 12, INK, 1, "ARTWORK", 3)
                put(v.dial[i], v, STOP_PX + cos(a) * 152, STOP_PY + sin(a) * 152)
            end
        end
        for i = 1, 24 do v.dial[i]:Hide() end
        v.halo:SetSize(300, 300)
    end,
    reveal = function(v, r, k)
        if not v.dial then return end
        local lit = floor(24 * r.acc / 100 * ease(k) + 0.5)
        local c = r.acc >= 80 and GOOD or r.acc < 40 and BAD or ACCENT
        for i = 1, 24 do
            local d = v.dial[i]
            d:Show()
            if i <= lit then tint(d, c, 1) else tint(d, INK, 0.15) end
        end
    end,
})

-- Angle: two arms, one swinging open and settling. At the end the true arm sweeps round and the gap between lights up.
do
    local sweep = SK.ByKey.angle.reveal
    style("angle", {
        revealTime = 0.65,
        intro = function(I, t)
            icon(I, Z_X - 150, Z_Y, 64 * spring(t / 0.3), 1)
            local vx, vy = Z_X - 70, Z_Y - 44
            local a = (58 * spring(t / 0.7) + (t > 0.7 and 3 * sin((t - 0.7) * 5) or 0)) * pi / 180
            I.l1:SetThickness(7)
            I.l1:SetColorTexture(INK[1], INK[2], INK[3], 1)
            seg(I.l1, I, vx, vy, vx + 170, vy)
            I.l2:SetThickness(7)
            I.l2:SetColorTexture(1, 1, 1, 1)
            seg(I.l2, I, vx, vy, vx + cos(a) * 170, vy + sin(a) * 170)
            I.pen:SetSize(22, 22)
            put(I.pen, I, vx + cos(a) * 170, vy + sin(a) * 170)
            I.pen:Show()
        end,
        idle = function(v, r)
            -- until you take hold of it, the handle beckons
            local s = r.touched and 46 or 46 + 7 * sin(r.t * 5)
            if v.knobS ~= s then
                v.knobS = s
                v.knob:SetSize(s, s)
            end
        end,
        fresh = function(v)
            for i = 1, #v.arc do tint(v.arc[i], INK, 0.9) end
            v.knobS = 46
            v.knob:SetSize(46, 46)
        end,
        reveal = function(v, r, k)
            sweep(v, r, k)
            v.knob:SetSize(46, 46)
            if not r.touched then return end
            local now = r.deg + (r.p.target - r.deg) * ease(k)
            local lo, hi = min(r.deg, now), max(r.deg, now)
            for i = 1, #v.arc do
                local d = (i - 1) * 4
                if d >= lo and d <= hi and hi - lo > 1 then tint(v.arc[i], BAD, 1) else tint(v.arc[i], INK, 0.9) end
            end
        end,
    })
end

-- Circle: a pen runs round and leaves a ring behind it. At the end the perfect circle is drawn over yours the same way.
style("circle", {
    revealTime = 0.7,
    intro = function(I, t)
        icon(I, Z_X - 150, Z_Y, 64 * spring(t / 0.3), 1)
        local cx, cy, R = Z_X + 20, Z_Y, 54
        local q = ease(t / 0.95)
        local a = pi / 2 - q * 2 * pi
        for i = 1, 12 do
            local d = I.dots[i]
            local on = q < 1 and (i - 1) / 12 <= q
            d:SetShown(on)
            if on then
                local b = pi / 2 - (i - 1) / 12 * 2 * pi
                d:SetSize(10, 10)
                put(d, I, cx + cos(b) * R, cy + sin(b) * R)
            end
        end
        I.pen:SetShown(q < 1)
        I.pen:SetSize(18, 18)
        put(I.pen, I, cx + cos(a) * R, cy + sin(a) * R)
        I.loop:SetShown(q >= 1)
        if q >= 1 then
            local s = 2 * R * (1 + 0.05 * sin((t - 0.95) * 4))
            put(I.loop, I, cx, cy)
            I.loop:SetSize(s, s)
            I.loop:SetAlpha(unit((t - 0.95) / 0.2))
        end
    end,
    fresh = function(v)
        if not v.trace then
            v.trace = {}
            for i = 1, 36 do
                v.trace[i] = bigDisc(v, 9, GOOD, 1, "OVERLAY")
                v.trace[i]:Hide()
            end
        end
        for i = 1, 36 do v.trace[i]:Hide() end
    end,
    reveal = function(v, r, k)
        if not (r.R and v.trace) then return end
        v.fit:SetSize(r.R * 2, r.R * 2)
        v.fit:SetAlpha(k >= 0.8 and (k - 0.8) / 0.2 * 0.9 or 0)
        local n = floor(36 * unit(k / 0.8) + 0.5)
        for i = 1, 36 do
            local d = v.trace[i]
            local on = i <= n and k < 1
            if on and not d:IsShown() then
                local a = pi / 2 - (i - 1) / 36 * 2 * pi
                put(d, v, r.cx + cos(a) * r.R, r.cy + sin(a) * r.R)
            end
            d:SetShown(on)
        end
    end,
})

-- Aim: the sights close in from far out and lock. While you play the target pulses; at the end every shot is marked.
style("aim", {
    revealTime = 0.6,
    intro = function(I, t)
        local k = ease(t / 0.5)
        icon(I, Z_X, Z_Y, Z_S * (2.4 - 1.4 * k), unit(t / 0.3))
        local d = 150 - 84 * k
        for i = 1, 4 do
            local b = I.bars[i]
            local flat = i <= 2
            b:SetSize(flat and 30 or 6, flat and 6 or 30)
            b:SetColorTexture(INK[1], INK[2], INK[3], 1)
            put(b, I, Z_X + (i == 1 and -d or i == 2 and d or 0), Z_Y + (i == 3 and -d or i == 4 and d or 0))
            b:Show()
        end
        local since = t - 0.5
        I.loop:SetShown(since >= 0 and since < 1.2)
        if since >= 0 and since < 1.2 then
            local f = (since / 0.6) % 1
            put(I.loop, I, Z_X, Z_Y)
            I.loop:SetSize(60 + 110 * f, 60 + 110 * f)
            I.loop:SetAlpha(1 - f)
            tint(I.loop, BAD)
        end
    end,
    idle = function(v, r)
        if not v.pulse then v.pulse = boldRing(v, 10, BAD, 1, "BORDER") end
        local i = r.i or 0
        if r.done or i < 1 or i > AIM_N then
            if v.pulse:IsShown() then v.pulse:Hide() end
            return
        end
        local f = (r.t * 1.5) % 1
        local s = AIM_R * 2 * (1 + 0.7 * f)
        v.pulse:Show()
        put(v.pulse, v, r.p.xs[i], r.p.ys[i])
        v.pulse:SetSize(s, s)
        v.pulse:SetAlpha(0.7 * (1 - f))
    end,
    fresh = function(v)
        if not v.marks then
            v.marks = {}
            for i = 1, AIM_N do v.marks[i] = bigDisc(v, 22, GOOD, 1, "ARTWORK") end
        end
        for i = 1, AIM_N do v.marks[i]:Hide() end
        if v.pulse then v.pulse:Hide() end
    end,
    reveal = function(v, r, k)
        if not v.marks then return end
        if v.pulse then v.pulse:Hide() end
        local n = floor(AIM_N * k + 0.5)
        for i = 1, AIM_N do
            local m = v.marks[i]
            if i <= n and not m:IsShown() then
                local hit = r.hit and r.hit[i]
                if hit then tint(m, GOOD) elseif hit == false then tint(m, BAD) else tint(m, INK, 0.25) end
                put(m, v, r.p.xs[i], r.p.ys[i])
                m:Show()
            elseif i > n and m:IsShown() then
                m:Hide()
            end
        end
    end,
})

-- Rhythm: the note bounces in time and four dots count the bar. At the end each of your taps is tied to its beat.
do
    local beats = SK.ByKey.rhythm.reveal
    style("rhythm", {
        revealTime = 0.7,
        intro = function(I, t)
            local b = abs(sin(t * pi / 0.45))
            icon(I, Z_X, Z_Y - 14 + 34 * b, Z_S, 1)
            I.icon:SetSize(Z_S * (1 + 0.14 * (1 - b)), Z_S * (1 - 0.14 * (1 - b)))
            local now = floor(t / 0.45) % 4 + 1
            for i = 1, 4 do
                local d = I.dots[i]
                d:SetSize(i == now and 20 or 14, i == now and 20 or 14)
                d:SetAlpha(i == now and 1 or 0.3)
                put(d, I, Z_X + (i - 2.5) * 34, Z_Y - 84)
                d:Show()
            end
        end,
        fresh = function(v)
            if not v.ties then
                v.ties = {}
                for i = 1, R_MAX do
                    v.ties[i] = v:CreateLine(nil, "ARTWORK")
                    v.ties[i]:SetThickness(3)
                end
            end
            for i = 1, R_MAX do v.ties[i]:Hide() end
        end,
        reveal = function(v, r, k)
            beats(v, r, k)
            if not (v.ties and r.times and r.times[1]) then return end
            local p = r.p
            for i = 1, p.n do
                local l = v.ties[i]
                local on = k >= i / p.n and i <= (r.taps or 0)
                if on and not l:IsShown() then
                    local want = p.at[i] - R_LEAD
                    local got = r.times[i] - r.times[1]
                    local c = abs(got - want) <= 0.06 and GOOD or abs(got - want) >= 0.2 and BAD or ACCENT
                    l:SetColorTexture(c[1], c[2], c[3], 0.9)
                    l:SetStartPoint("BOTTOMLEFT", v, 110 + want * (v.scale or 100), SH / 2 + 56)
                    l:SetEndPoint("BOTTOMLEFT", v, clamp(110 + got * (v.scale or 100), 110, SW - 30), SH / 2 - 56)
                end
                l:SetShown(on)
            end
        end,
    })
end

-- Chimp: four tiles turn face down one after another. At the end the numbers you never reached turn back up in order.
style("chimp", {
    revealTime = 0.6,
    intro = function(I, t)
        icon(I, Z_X - 150, Z_Y, 64 * spring(t / 0.3), 1)
        for i = 1, 4 do
            local b = I.bars[i]
            local ph = unit((t - 0.35 - (i - 1) * 0.14) / 0.36)
            local w = abs(cos(ph * pi))
            b:SetSize(max(2, 46 * w), 46)
            if ph < 0.5 then b:SetColorTexture(1, 1, 1, 1) else b:SetColorTexture(0.26, 0.30, 0.42, 1) end
            put(b, I, Z_X - 6 + ((i - 1) % 2) * 54, Z_Y + 27 - floor((i - 1) / 2) * 54)
            b:Show()
        end
    end,
    fresh = function(v)
        for i = 1, #v.cells do v.cells[i].num:SetAlpha(1) end
    end,
    reveal = function(v, r, k)
        local p = r.p
        local from = (r.next or 1) - 1
        local left = p.n - from
        for i = 1, #v.cells do
            local order = p.at[i]
            if order and order > from then
                v.cells[i].num:SetAlpha((left <= 0 or k * left >= order - from - 0.5) and 1 or 0)
            end
        end
    end,
})

-- Colour: the drop falls and splashes, and the whole stage takes its colour. At the end the two swatches come together.
style("colour", {
    revealTime = 0.6,
    intro = function(I, t)
        local r, g, b = SK.HSV((t * 150) % 360, 0.75, 1)
        I.icon:SetVertexColor(r, g, b, 1)
        local k = unit(t / 0.35)
        icon(I, Z_X, Z_Y + 150 * (1 - k * k), Z_S, unit(t / 0.15))
        I.wash:SetColorTexture(r, g, b, 1)
        I.wash:SetAlpha(0.20 * unit((t - 0.35) / 0.4))
        local f = (t - 0.35) / 0.6
        I.loop:SetShown(f >= 0 and f < 1)
        if f >= 0 and f < 1 then
            put(I.loop, I, Z_X, Z_Y - 30)
            I.loop:SetSize(50 + 170 * f, (50 + 170 * f) * 0.45)
            I.loop:SetVertexColor(r, g, b, 1)
            I.loop:SetAlpha(1 - f)
        end
    end,
    idle = function(v, r)
        -- the colour to remember swells a little, like a held breath
        if r.state ~= "show" then return end
        local s = 280 + 10 * sin(r.t * 2.6)
        v.want:SetSize(s, s)
    end,
    fresh = function(v)
        v.mine:ClearAllPoints()
        v.mine:SetPoint("CENTER", v, "BOTTOMLEFT", SW - 110, 330)
        v.mine:SetSize(130, 130)
    end,
    reveal = function(v, r, k)
        local e = ease(k)
        local size = 130 + 50 * e
        v.want:SetAlpha(1)
        v.want:ClearAllPoints()
        v.want:SetPoint("CENTER", v, "BOTTOMLEFT", 140 + (SW / 2 - 90 - 140) * e, 290 - 40 * e)
        v.mine:ClearAllPoints()
        v.mine:SetPoint("CENTER", v, "BOTTOMLEFT", SW - 110 + (SW / 2 + 90 - (SW - 110)) * e, 330 - 80 * e)
        v.mine:SetSize(size, size)
    end,
})

-- Class Colour: the nine class colours rise behind the crest in a row. At the end the name is underlined in its colour.
do
    local fadeIn = SK.ByKey.class.reveal
    style("class", {
        revealTime = 0.5,
        intro = function(I, t)
            local now = floor(t / 0.27) % 9 + 1
            I.icon:SetVertexColor(classRGB(now))
            icon(I, Z_X, Z_Y + 8, Z_S * spring(t / 0.3), 1)
            for i = 1, 9 do
                local b = I.bars[i]
                local h = 8 + 86 * spring((t - 0.15 - (i - 1) * 0.07) / 0.32) * (i == now and 1 or 0.72)
                b:SetSize(20, max(2, h))
                b:SetColorTexture(classRGB(i))
                b:SetAlpha(0.55)
                b:ClearAllPoints()
                b:SetPoint("BOTTOM", I, "BOTTOMLEFT", Z_X + (i - 5) * 26, Z_Y - 62)
                b:Show()
            end
        end,
        fresh = function(v)
            if not v.under then
                v.under = box(v, 1, 8, C.white, 1, "ARTWORK")
                v.under:SetPoint("LEFT", v, "BOTTOMLEFT", 40, 204)
            end
            v.under:Hide()
        end,
        reveal = function(v, r, k)
            fadeIn(v, r, k)
            if not v.under then return end
            local tr, tg, tb = classTarget(r.p)
            v.under:Show()
            v.under:SetColorTexture(tr, tg, tb, 1)
            v.under:SetWidth(max(2, 200 * ease(k)))
        end,
    })
end

-- Count: dots pop out round the icon one by one. At the end the real dots come back one at a time and are counted aloud.
local CX = { -78, 64, -30, 88, -92, 36, 0, 70 }
local CY = { 30, 44, -62, -20, -36, -70, 72, 8 }
style("count", {
    revealTime = 0.9,
    intro = function(I, t)
        icon(I, Z_X, Z_Y, 60 * spring(t / 0.3), 1)
        for i = 1, 8 do
            local d = I.dots[i]
            local s = 22 * spring((t - 0.2 - (i - 1) * 0.11) / 0.24)
            d:SetShown(s > 1)
            if s > 1 then
                d:SetSize(s, s)
                put(d, I, Z_X + CX[i], Z_Y + CY[i])
            end
        end
    end,
    fresh = function(v)
        if not v.tally then
            v.tally = text(v, 56, GOOD, SW - 64, SH - 40)
        end
        setText(v.tally, "")
        for i = 1, #v.dots do v.dots[i]:SetAlpha(1) end
    end,
    reveal = function(v, r, k)
        local p = r.p
        local seen = floor(p.n * k + 0.5)
        for i = 1, p.n do v.dots[i]:SetAlpha(i <= seen and 1 or 0) end
        -- the ones that never counted stay faint
        for i = p.n + 1, p.n + p.odd do v.dots[i]:SetAlpha(0.3) end
        if v.tally then setText(v.tally, NUM[seen] or "") end
    end,
})

-- Split: a blade comes down through a bar and the two pieces part. At the end your bar is cut at the true mark the same way.
do
    local slide = SK.ByKey.split.reveal
    style("split", {
        revealTime = 0.55,
        intro = function(I, t)
            icon(I, Z_X - 150, Z_Y, 64 * spring(t / 0.3), 1)
            local cx, cy = Z_X + 20, Z_Y - 6
            local gap = 18 * ease((t - 0.55) / 0.3)
            local a, b = I.bars[1], I.bars[2]
            a:SetSize(130, 40)
            a:SetColorTexture(INK[1], INK[2], INK[3], 1)
            put(a, I, cx - 35 - gap / 2, cy)
            a:Show()
            b:SetSize(70, 40)
            b:SetColorTexture(INK[1], INK[2], INK[3], 0.7)
            put(b, I, cx + 65 + gap / 2, cy)
            b:Show()
            local drop = ease((t - 0.25) / 0.3)
            I.l1:SetThickness(5)
            I.l1:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], unit((t - 0.2) / 0.1))
            seg(I.l1, I, cx + 30, cy + 110 - 80 * drop, cx + 30, cy + 40 - 80 * drop)
        end,
        fresh = function(v)
            if not v.gap then v.gap = box(v, 1, BAR_H + 4, NAVY, 1, "ARTWORK", 3) end
            v.gap:Hide()
        end,
        reveal = function(v, r, k)
            slide(v, r, k)
            if not v.gap then return end
            v.gap:Show()
            v.gap:SetWidth(max(1, 16 * ease(k)))
            put(v.gap, v, BAR_X + r.p.want / 100 * BAR_W, BAR_Y)
        end,
    })
end

-- Size: the circle breathes inside its dashed ring, which turns slowly. At the end the true ring springs back into place.
style("size", {
    revealTime = 0.6,
    intro = function(I, t)
        icon(I, Z_X, Z_Y, Z_S * 1.15, unit(t / 0.2))
        if I.icon.SetRotation then I.icon:SetRotation(t * 0.5) end
        local s = 44 + 26 * sin(t * 3.0)
        I.pen:SetSize(s, s)
        I.pen:SetAlpha(0.85)
        put(I.pen, I, Z_X, Z_Y)
        I.pen:Show()
    end,
    reveal = function(v, r, k)
        -- past its size and back, like something let go
        local size = r.p.want * 2 * (1 + 0.28 * (1 - k) * cos(k * 9))
        v.want:SetSize(size, size)
        v.want:SetAlpha(unit(k / 0.25))
    end,
})

-- the drawing and scoring pieces, for the mini-games kept in the next file
SK.Kit = { disc = disc, ring = ring, bigDisc = bigDisc, boldRing = boldRing, box = box, put = put, text = text, setText = setText,
    lockButton = lockButton, act = act, add = add, style = style, icon = icon, tint = tint, unit = unit, clamp = clamp, curve = curve,
    lin = lin, pct = pct, ink = INK, soft = SOFT }

-- ---------------------------------------------------------------- which rounds, in what order
-- Every game in the list comes up once before any comes round again, and never twice running.
function SK.Plan(seed, rounds, keys)
    local rng = Games.Rng(seed)
    rng() rng()
    local list, bag, last = {}, {}, nil
    for i = 1, rounds do
        if #bag == 0 then
            for k = 1, #keys do bag[k] = keys[k] end
            for k = #bag, 2, -1 do
                local j = rng(1, k)
                bag[k], bag[j] = bag[j], bag[k]
            end
            -- the bag is dealt from its end: don't open with the game that was just played
            if #bag > 1 and bag[#bag] == last then bag[1], bag[#bag] = bag[#bag], bag[1] end
        end
        last = table.remove(bag)
        list[i] = last
    end
    return list
end
-- How hard a round is, 0 to 4: a step up every three rounds, and one more each time the same game
-- comes round again. Every player works it out from the same list, so they all get the same round.
function SK.Level(list, i)
    local again = 0
    for k = 1, i - 1 do
        if list[k] == list[i] then again = again + 1 end
    end
    return min(4, floor((i - 1) / 3) + again)
end
-- up to 150 for the round, and 5 more for each round in a row at 80% or better (25 at most)
function SK.Points(acc, streak)
    local s = acc >= 80 and (streak or 0) + 1 or 0
    return floor(acc * 1.5 + 0.5) + (s > 1 and min(s - 1, 5) * 5 or 0), s
end
-- the picked games as one number for the wire, and back
function SK.Mask(keys)
    local m = 0
    for _, k in ipairs(keys) do
        local d = SK.ByKey[k]
        if d then m = m + 2 ^ (d.n - 1) end
    end
    return m
end
function SK.Unmask(m)
    local keys = {}
    m = floor(tonumber(m) or 0)
    for i, d in ipairs(SK.List) do
        if floor(m / 2 ^ (i - 1)) % 2 == 1 then keys[#keys + 1] = d.key end
    end
    return keys
end
