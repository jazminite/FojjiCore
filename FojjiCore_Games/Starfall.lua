local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Starfall: aim the falling star, light the pegs, clear every orange one.
local SF = {}
Games.Starfall = SF

local W, H = 500, 520                 -- the playfield
local PEG_R, BALL_R = 9, 7
local GRAVITY, LAUNCH = 760, 545
local MAX_SPEED = 900
local STEP = 1 / 240                  -- physics runs in fixed small steps so fast balls never pass through pegs
local BALLS = 10
local ORANGES = 25
local LAUNCH_X, LAUNCH_Y = W / 2, 26
local BUCKET_W, BUCKET_Y = 96, H - 16
local floor, abs, max, min, sqrt, sin, cos = math.floor, math.abs, math.max, math.min, math.sqrt, math.sin, math.cos
local MEDIA = "Interface\\AddOns\\FojjiCore_Games\\media\\"
local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"

local KINDS = {
    blue = { col = { 0.30, 0.56, 1.00 }, lit = { 0.62, 0.86, 1.00 }, pts = 10, size = PEG_R * 2 + 2 },
    orange = { col = { 1.00, 0.50, 0.10 }, lit = { 1.00, 0.80, 0.35 }, pts = 100, size = PEG_R * 2 + 4, mark = 0 },
    purple = { col = { 0.80, 0.36, 1.00 }, lit = { 0.95, 0.70, 1.00 }, pts = 500, size = PEG_R * 2 + 4, mark = 1 },
    green = { col = { 0.25, 0.95, 0.40 }, lit = { 0.70, 1.00, 0.70 }, pts = 10, size = PEG_R * 2 + 4, mark = 2 },
}
-- Orange, purple and green pegs each carry their own mark (dot, star, plus), so they never
-- rely on colour alone.
local POWERS = {
    sight = { name = "Starsight", text = "Starsight! Your next three shots show the way", col = { 0.45, 0.85, 1 } },
    twin = { name = "Twin Stars", text = "Twin Stars! A second star joins in", col = { 1, 0.85, 0.35 } },
    nova = { name = "Supernova", text = "Supernova! Nearby pegs all light up", col = { 1, 0.45, 0.25 } },
}
local FEVER = { 10000, 50000, 100000, 50000, 10000 }
local FEVER_HUES = { { 0.3, 0.6, 1 }, { 0.6, 0.4, 1 }, { 1, 0.75, 0.2 }, { 1, 0.45, 0.6 }, { 0.4, 1, 0.7 } }
local TRAIL = 12
local STAR_SLOTS = 10                 -- star icons in the HUD; any more show as "+3"
local SOFT = { 0.78, 0.80, 0.84 }     -- secondary text that still reads on a dark plate
local HELP = {
    "Light every orange peg to clear the board.",
    "Click to launch a star where you aim.",
    "Use the mouse wheel to fine-tune your aim.",
    "Right-click to recall the last angle.",
    "Catch it in the bucket to get it back.",
    "Green pegs give a power-up.",
    "Earn an extra star at 25,000, 75,000 and 125,000 points in a single shot.",
}

-- ---------------------------------------------------------------- small helpers
-- Sounds go through the shared switch, which plays on the Master channel like the other games.
-- (They used to play on the Sound Effects channel, so they were silent for anyone who keeps
-- that slider down or switched off.) The old starfallSounds switch is still honoured.
local sound = Games.Sound("starfall")
function SF.SoundsOn() return sound.On() and not (FojjiCoreDB and FojjiCoreDB.starfallSounds == false) end
function SF.SetSounds(on)
    on = on and true or false
    sound.Set(on)
    if FojjiCoreDB then FojjiCoreDB.starfallSounds = on end
end
local win
-- The loop only runs while something is moving: a star in flight, sparks settling, or the mouse
-- aiming over the field. wake() starts it; the loop puts itself back to sleep.
local loop
local hover = false
local busy = false
local function wake()
    if loop and win and not win.paused and not loop:On() and win.play:IsVisible() then loop:Start() end
end
local function snd(name)
    if SF.SoundsOn() and win and win:IsVisible() then sound.Play(name) end
end
local function commas(n)
    local s = tostring(floor(n + 0.5))
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end
local function rng(seed)
    local s = seed % 2147483646 + 1
    return function(a, b)
        s = s * 16807 % 2147483647
        local r = (s - 1) / 2147483646
        if a then return a + floor(r * (b - a + 1)) end
        return r
    end
end
local function realmNow()
    local now = (GetServerTime and GetServerTime()) or time()
    if GetGameTime then
        local h, m = GetGameTime()
        if type(h) == "number" and type(m) == "number" then
            local off = floor(((h * 3600 + m * 60) - (now % 86400)) / 900 + 0.5) * 900
            if off > 50400 then off = off - 86400 elseif off < -50400 then off = off + 86400 end
            return now + off
        end
    end
    return now
end
local EPOCH = 1792368000
local function today() return max(0, floor((realmNow() - EPOCH) / 86400)) end
local function nextIn()
    local left = max(0, EPOCH + (today() + 1) * 86400 - realmNow())
    return ("%d:%02d:%02d"):format(floor(left / 3600), floor(left / 60) % 60, left % 60)
end
local function me() return FDJ.PlayerName() end
local plain = Games.Key
local function paintName(name) return "|cff" .. Games.ClassHex(Games.Name(name)) .. (Games.Name(name) or "?") .. "|r" end

-- ---------------------------------------------------------------- level layouts
-- Every layout adds pegs in field coordinates (x right, y down). The play area for pegs sits
-- between the launcher and the bucket; anything too close to another peg is skipped.
local TOP, BOTTOM, LEFT, RIGHT = 118, H - 92, 26, W - 26
local MID = (TOP + BOTTOM) / 2
local function builder()
    local pegs, orbits = {}, {}
    local b = {}
    -- a static peg may not sit on the path of a spinning ring
    local function onOrbit(x, y)
        for _, o in ipairs(orbits) do
            local dx, dy = x - o.cx, y - o.cy
            local d = sqrt(dx * dx + dy * dy)
            if abs(d - o.r) < 25 then return true end
        end
        return false
    end
    function b.add(x, y, extra)
        if x < LEFT or x > RIGHT or y < TOP or y > BOTTOM then return end
        if not (extra and extra.orbit) and onOrbit(x, y) then return end
        for _, p in ipairs(pegs) do
            local dx, dy = p.x - x, p.y - y
            if dx * dx + dy * dy < 24 * 24 then return end
        end
        local p = { x = x, y = y }
        if extra then for k, v in pairs(extra) do p[k] = v end end
        pegs[#pegs + 1] = p
        return p
    end
    function b.arc(cx, cy, r, a0, a1, n)
        for i = 0, n - 1 do
            local a = a0 + (a1 - a0) * (n == 1 and 0.5 or i / (n - 1))
            b.add(cx + cos(a) * r, cy + sin(a) * r)
        end
    end
    -- a ring of pegs; with spin it turns (radians a second) and clears anything in its way
    function b.ring(cx, cy, r, n, spin)
        if spin then
            orbits[#orbits + 1] = { cx = cx, cy = cy, r = r }
            for i = #pegs, 1, -1 do
                local p = pegs[i]
                if not p.orbit and onOrbit(p.x, p.y) then table.remove(pegs, i) end
            end
        end
        for i = 0, n - 1 do
            local a = i / n * 2 * math.pi
            local extra = spin and { orbit = { cx = cx, cy = cy, r = r, a = a, w = spin } } or nil
            if spin then
                -- spinning pegs skip the overlap test with each other only
                local p = { x = cx + cos(a) * r, y = cy + sin(a) * r }
                for k, v in pairs(extra) do p[k] = v end
                pegs[#pegs + 1] = p
            else
                b.add(cx + cos(a) * r, cy + sin(a) * r)
            end
        end
    end
    function b.line(x0, y0, x1, y1, n)
        for i = 0, n - 1 do
            local k = n == 1 and 0.5 or i / (n - 1)
            b.add(x0 + (x1 - x0) * k, y0 + (y1 - y0) * k)
        end
    end
    b.pegs = pegs
    return b
end
local LEVELS = {
    { name = "First Light", power = "sight", make = function(b)
        for r = 0, 9 do
            local y = TOP + 6 + r * 30
            local shift = (r % 2) * 22
            for c = 0, 10 do b.add(48 + shift + c * 44, y) end
        end
    end },
    { name = "Twin Moons", power = "twin", make = function(b)
        for _, cx in ipairs({ 140, 360 }) do
            b.ring(cx, MID, 96, 22)
            b.ring(cx, MID, 58, 14)
            b.ring(cx, MID, 22, 5)
        end
        b.line(50, BOTTOM - 2, 450, BOTTOM - 2, 12)
        b.line(70, TOP + 2, 430, TOP + 2, 11)
    end },
    { name = "Shooting Stars", power = "nova", make = function(b)
        for i = 0, 7 do
            local x = 30 + i * 62
            b.line(x, TOP + 4, x + 64, BOTTOM - 6, 11)
        end
        b.line(40, MID - 40, 460, MID - 40, 14)
        b.line(40, MID + 50, 460, MID + 50, 14)
    end },
    { name = "The Spiral", power = "sight", make = function(b)
        local cx, cy = W / 2, MID
        for arm = 0, 2 do
            for i = 0, 60 do
                local a = arm * 2.094 + i * 0.12
                local r = 14 + i * 2.6
                b.add(cx + cos(a) * r * 1.25, cy + sin(a) * r)
            end
        end
        b.line(40, BOTTOM, 460, BOTTOM, 12)
    end },
    { name = "Moonlit Arches", power = "twin", make = function(b)
        for r = 0, 2 do for c = 0, 9 do b.add(50 + c * 44 + (r % 2) * 22, TOP + 4 + r * 28) end end
        for i = 0, 3 do
            local cx = 72 + i * 119
            b.arc(cx, BOTTOM - 4, 64, math.pi, 2 * math.pi, 10)
            b.arc(cx, BOTTOM - 4, 34, math.pi * 1.1, math.pi * 1.9, 4)
            b.add(cx, BOTTOM - 4)
        end
        b.line(40, MID - 40, 460, MID - 40, 15)
    end },
    { name = "Diamond Dust", power = "nova", make = function(b)
        local cx, cy = W / 2, MID
        for i = -6, 6 do for j = -6, 6 do
            if abs(i) + abs(j) <= 7 then b.add(cx + (i - j) * 25, cy + (i + j) * 19) end
        end end
    end },
    { name = "Tides", power = "sight", make = function(b)
        for r = 0, 6 do
            local y0 = TOP + 14 + r * 42
            for c = 0, 13 do b.add(34 + c * 33, y0 + sin(c * 0.75 + r) * 15) end
        end
    end },
    { name = "Constellations", power = "twin", make = function(b)
        local R = rng(4242)
        for _ = 1, 600 do
            if #b.pegs >= 95 then break end
            b.add(LEFT + R() * (RIGHT - LEFT), TOP + R() * (BOTTOM - TOP))
        end
    end },
    { name = "Hourglass", power = "nova", make = function(b)
        b.ring(W / 2, MID, 52, 9, 1.3)
        for r = 0, 10 do
            local y = TOP + 4 + r * 30
            local half = 60 + abs(r - 5) * 36
            local n = max(2, floor(half * 2 / 34) + 1)
            b.line(W / 2 - half, y, W / 2 + half, y, n)
        end
    end },
    { name = "Wild Rose", power = "sight", make = function(b)
        for i = 0, 359 do
            local a = i / 360 * 2 * math.pi
            local r = 165 * cos(2 * a)
            b.add(W / 2 + cos(a) * r * 1.15, MID + sin(a) * r * 0.82)
        end
        b.ring(W / 2, MID, 26, 6)
        b.line(40, BOTTOM, 460, BOTTOM, 12)
        b.line(40, TOP, 460, TOP, 12)
        for _, x in ipairs({ 60, 440 }) do b.line(x, TOP + 60, x, BOTTOM - 60, 6) end
    end },
    { name = "Pillars of Night", power = "twin", make = function(b)
        b.ring(W / 2, MID, 70, 12, 0.9)
        for c = 0, 7 do
            local x = 40 + c * 60
            for r = 0, 10 do
                if (r + c) % 4 ~= 0 then b.add(x, TOP + 6 + r * 29) end
            end
        end
    end },
    { name = "The Galaxy", power = "nova", make = function(b)
        local cx, cy = W / 2, MID
        b.ring(cx, cy, 148, 22, 0.32)
        for arm = 0, 1 do
            for i = 0, 34 do
                local a = arm * math.pi + i * 0.17
                local r = 26 + i * 3.4
                b.add(cx + cos(a) * r * 1.1, cy + sin(a) * r)
            end
        end
        b.ring(cx, cy, 14, 4)
        for _, x in ipairs({ 40, 70, 430, 460 }) do b.line(x, TOP, x, BOTTOM, 10) end
    end },
}
SF.LEVELS = LEVELS

-- ---------------------------------------------------------------- saved progress
local function store()
    FojjiCoreDB.starfall = FojjiCoreDB.starfall or {}
    local s = FojjiCoreDB.starfall
    s.unlocked = s.unlocked or 1
    s.best = s.best or {}
    s.cleared = s.cleared or {}
    s.guild = s.guild or {}
    local d = today()
    if s.day ~= d then s.day, s.dailyBest = d, 0 end
    return s
end
local function send(kind, payload, channel) FDJ.Comm.Send("SF", kind .. "~" .. payload, channel) end
local function share(force)
    if not Games.CanShare() or not (IsInGuild and IsInGuild()) then return end
    local s = store()
    if (s.dailyBest or 0) <= 0 then return end
    if not force and time() - (s.sent or 0) < 3600 then return end
    s.sent = time()
    send("B", ("%d~%d"):format(s.day, s.dailyBest), "GUILD")
end
C_Timer.After(65, function() if FojjiCoreDB then share() end end)
table.insert(Games.onOpen, function() share() end)
local refreshBoard
FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if kind ~= "SF" or channel ~= "GUILD" or type(payload) ~= "string" then return end
    if plain(who) == plain(me()) then return end
    local day, score = payload:match("^B~(%d+)~(%d+)$")
    day, score = tonumber(day), tonumber(score)
    if not day or day ~= today() or score > 50000000 then return end
    local s = store()
    local k = Games.Slot(s.guild, who)
    if not k then return end
    local was = s.guild[k]
    if was and was.day == day and (was.s or 0) >= score then return end
    s.guild[k] = { day = day, s = score, full = Games.Fuller(was and was.full, who) }
    if refreshBoard then refreshBoard() end
end)

-- ---------------------------------------------------------------- game state
local game
local world -- the frame everything is drawn on, in field coordinates

local function place(t, x, y)
    t:ClearAllPoints()
    t:SetPoint("CENTER", world, "TOPLEFT", x, -y)
end

-- pegs sit in a coarse grid so each ball only checks the few pegs around it
local CELL = 40
local function cellKey(cx, cy) return cy * 64 + cx end
local function rebuildGrid(g)
    local grid = {}
    for _, p in ipairs(g.pegs) do
        if not p.orbit then
            local k = cellKey(floor(p.x / CELL), floor(p.y / CELL))
            local list = grid[k]
            if not list then list = {} grid[k] = list end
            list[#list + 1] = p
        end
    end
    g.grid = grid
    local movers = {}
    for _, p in ipairs(g.pegs) do if p.orbit then movers[#movers + 1] = p end end
    g.movers = movers
end
-- calls fn(peg) for every peg that could touch a ball at (x, y)
local near = {}
local function nearPegs(g, x, y)
    local n = 0
    local cx, cy = floor(x / CELL), floor(y / CELL)
    for dy = -1, 1 do for dx = -1, 1 do
        local list = g.grid[cellKey(cx + dx, cy + dy)]
        if list then for i = 1, #list do n = n + 1 near[n] = list[i] end end
    end end
    for i = 1, #g.movers do n = n + 1 near[n] = g.movers[i] end
    for i = n + 1, #near do near[i] = nil end
    return near, n
end

-- ---------------------------------------------------------------- drawing pools
local sparks, popups, guideDots, ripples = {}, {}, {}, {}
-- a ring that spreads out from a peg when it is lit
local function ripple(x, y, col)
    if not Games.Motion() then return end
    local r
    for i = 1, #ripples do if not ripples[i].on then r = ripples[i] break end end
    if not r then
        if #ripples >= 14 then return end
        r = { t = world:CreateTexture(nil, "OVERLAY", nil, 3) }
        r.t:SetTexture(MEDIA .. "sf-ring")
        r.t:SetBlendMode("ADD")
        ripples[#ripples + 1] = r
    end
    r.on, r.age, r.x, r.y = true, 0, x, y
    r.t:SetVertexColor(col[1], col[2], col[3], 1)
    r.t:SetSize(16, 16)
    place(r.t, x, y)
    r.t:Show()
end
local function takeSpark()
    for _, s in ipairs(sparks) do if not s.on then s.on = true return s end end
    if #sparks >= 260 then return nil end
    local t = world:CreateTexture(nil, "OVERLAY", nil, 5)
    t:SetTexture(MEDIA .. "sf-spark")
    t:SetBlendMode("ADD")
    local s = { t = t, on = true }
    sparks[#sparks + 1] = s
    return s
end
local function burst(x, y, col, n, speed, life, size)
    if not Games.Motion() then return end
    local R = math.random
    for _ = 1, n do
        local s = takeSpark()
        if not s then return end
        local a = R() * 6.283
        local v = (speed or 120) * (0.35 + R() * 0.8)
        s.x, s.y, s.vx, s.vy, s.age, s.life = x, y, cos(a) * v, sin(a) * v - 40, 0, (life or 0.6) * (0.6 + R() * 0.6)
        s.size = (size or 12) * (0.5 + R() * 0.7)
        s.g = 220
        s.t:SetSize(s.size, s.size)
        s.t:SetVertexColor(col[1], col[2], col[3], 1)
        place(s.t, x, y)
        s.t:Show()
    end
    wake()
end
local function popup(x, y, text, col, big)
    local f
    for _, p in ipairs(popups) do if not p.on then f = p break end end
    if not f then
        f = Kit.Text(world, 14, C.white, "CENTER")
        f:SetDrawLayer("OVERLAY", 7)
        if f.SetShadowOffset then f:SetShadowOffset(1, -1) f:SetShadowColor(0, 0, 0, 1) end
        popups[#popups + 1] = f
    end
    f.on, f.age, f.x, f.y, f.big = true, 0, x, y, big
    Addon.UIKit.Type(f, big and 22 or 13, nil, nil, "OUTLINE")
    f:SetText(text)
    local c = col or C.quest
    f:SetTextColor(c[1], c[2], c[3])
    place(f, x, y)
    f:SetAlpha(1)
    f:Show()
    wake()
end

local function pegArt(p)
    if p.tex then return end
    p.glow = world:CreateTexture(nil, "ARTWORK", nil, 1)
    p.glow:SetTexture(MEDIA .. "sf-glow")
    p.glow:SetBlendMode("ADD")
    p.glow:SetSize(PEG_R * 5, PEG_R * 5)
    p.tex = world:CreateTexture(nil, "ARTWORK", nil, 3)
    p.tex:SetTexture(MEDIA .. "sf-peg")
    p.tex:SetSize(PEG_R * 2 + 2, PEG_R * 2 + 2)
    p.mark = world:CreateTexture(nil, "ARTWORK", nil, 4)
    p.mark:SetTexture(MEDIA .. "sf-marks")
    p.mark:SetSize(11, 11)
    p.mark:Hide()
end
local function paintPeg(p)
    local k = KINDS[p.kind]
    local c = p.lit and k.lit or k.col
    p.tex:SetVertexColor(c[1], c[2], c[3], 1)
    if not (p.flash or p.pop) then p.tex:SetSize(k.size, k.size) end
    p.glow:SetVertexColor(k.col[1], k.col[2], k.col[3], 1)
    p.glow:SetShown(p.lit or p.kind ~= "blue")
    p.glow:SetAlpha(p.lit and 0.9 or (p.kind == "orange" and 0.34 or 0.28))
    if k.mark and not p.gone then
        p.mark:SetTexCoord(k.mark * 0.25, k.mark * 0.25 + 0.25, 0, 1)
        if p.lit then p.mark:SetVertexColor(1, 1, 1, 1)
        elseif p.kind == "orange" then p.mark:SetVertexColor(1, 0.93, 0.68, 0.95)
        else p.mark:SetVertexColor(1, 1, 1, 0.95) end
        p.mark:Show()
    else
        p.mark:Hide()
    end
end
local function placePeg(p)
    place(p.tex, p.x, p.y)
    place(p.glow, p.x, p.y)
    place(p.mark, p.x, p.y)
end
local spare = {}
local function freePegs(g)
    if not g then return end
    for _, p in ipairs(g.pegs) do
        if p.tex then
            p.tex:Hide() p.glow:Hide() p.mark:Hide()
            spare[#spare + 1] = { p.tex, p.glow, p.mark }
            p.tex, p.glow, p.mark = nil, nil, nil
        end
    end
end
local function reuseArt(p)
    local s = table.remove(spare)
    if s then
        p.tex, p.glow, p.mark = s[1], s[2], s[3]
        p.tex:Show() p.tex:SetAlpha(1) p.glow:SetAlpha(1) p.mark:SetAlpha(1)
        return
    end
    pegArt(p)
end

-- ---------------------------------------------------------------- HUD
local paintHud, paintTicks
-- the multiplier rises as the orange pegs go: x2 at 40%, x3 at 60%, x5 at 76%, x10 at 88%
local STAGES = { { 0.40, 2 }, { 0.60, 3 }, { 0.76, 5 }, { 0.88, 10 } }
local function stageAt(g, i) return floor(g.orangeTotal * STAGES[i][1] + 0.5) end
local function multiplier(g)
    local hit = g.orangeTotal - g.orangeLeft
    local m = 1
    for i = 1, #STAGES do if hit >= stageAt(g, i) then m = STAGES[i][2] end end
    return m
end
function paintTicks(g)
    for i, tick in ipairs(win.ticks) do
        tick:ClearAllPoints()
        tick:SetPoint("TOPLEFT", win.pipStart + stageAt(g, i) * (win.pipW + 2) - 2, -23)
    end
end

-- ---------------------------------------------------------------- building a level
local function pickPurple(g)
    if g.purple and not g.purple.gone and g.purple.kind == "purple" then g.purple.kind = "blue" paintPeg(g.purple) end
    g.purple = nil
    local blues = g.bluePool
    local n = 0
    for _, p in ipairs(g.pegs) do if p.kind == "blue" and not p.lit and not p.gone then n = n+1; blues[n] = p end end
    if n > 0 then
        local p = blues[g.roll(1,n)]
        p.kind = "purple"
        g.purple = p
        paintPeg(p)
    end
end

local drawGuide, sweepOff
local function newGame(mode, levelIndex)
    if win.paused then win:Resume(true) end
    freePegs(game)
    local s = store()
    local seed, lv
    if mode == "daily" then
        local d = today()
        local R = rng(d * 7919 + 77)
        lv = (d % #LEVELS) + 1
        seed = d * 31337 + R(1, 100000)
    else
        lv = levelIndex or s.unlocked or 1
        seed = math.random(1, 2000000000)
    end
    local def = LEVELS[lv]
    local b = builder()
    def.make(b)
    local R = rng(seed)
    local pegs = b.pegs
    -- orange and green pegs are picked at random each time the level starts
    local idx = {}
    for i = 1, #pegs do idx[i] = i end
    for i = #idx, 2, -1 do local j = R(1, i) idx[i], idx[j] = idx[j], idx[i] end
    local nOrange = min(ORANGES, floor(#pegs * 0.32))
    for i, k in ipairs(idx) do
        local p = pegs[k]
        p.kind = i <= nOrange and "orange" or (i <= nOrange + 2 and "green" or "blue")
    end
    game = {
        mode = mode, level = lv, def = def, pegs = pegs, balls = BALLS, score = 0, shown = 0,
        -- Daily purple pegs and bounce jitter use the board seed. Cosmetic
        -- effects and other addons cannot change a guildmate's opening shot.
        day = s.day, bluePool = {}, roll = mode == "daily" and R or math.random,
        orangeTotal = nOrange, orangeLeft = nOrange, state = "aim", aimA = math.pi / 2, live = {},
        bucketT = 0, shot = nil, guideShots = 0, time = 0, zoom = 1, slow = 1, launcherDirty = true,
    }
    rebuildGrid(game)
    for _, p in ipairs(pegs) do reuseArt(p) paintPeg(p) placePeg(p) p.pop = nil p.flash = nil end
    pickPurple(game)
    win.feverAge, win.feverSlotAge, win.ringAge, win.bucketFlash = nil, nil, nil, nil
    win.powerSay, win.powerSayAge = nil, nil
    win.feverBox:Hide()
    win.ring:Hide()
    win.bucket:SetVertexColor(0.65, 0.85, 1)
    sweepOff()
    for _, r in ipairs(ripples) do r.on = nil r.t:Hide() end
    for _, sp in ipairs(sparks) do sp.on = nil sp.t:Hide() end
    for _, pf in ipairs(popups) do pf.on = nil pf:Hide() end
    for _, c in ipairs(win.feverCells) do c.fill:SetAlpha(0.25) end
    for _, slot in ipairs(win.balls) do
        slot.owner = nil
        slot.tex:Hide() slot.glow:Hide() slot.flare:Hide()
        for _, t in ipairs(slot.trail) do t:Hide() end
    end
    world:SetScale(1)
    world:ClearAllPoints()
    world:SetPoint("TOPLEFT", win.field, "TOPLEFT")
    paintTicks(game)
    win.card:Close()
    win.feverRow:Hide()
    win.bucket:Show() win.bucketGlow:Show()
    for i = 1, 2 do win.rims[i]:Show() end
    place(win.bucket, W / 2, BUCKET_Y + 4)
    place(win.bucketGlow, W / 2, BUCKET_Y + 10)
    win.levelName = def.name
    win.scoreShown = nil
    paintHud()
    drawGuide(game, true)
    snd("sf-power")
    win.banner:SetText((mode == "daily" and "Daily board  ·  " or (Addon.Tr("Level %d"):format(lv) .. "  ·  ")) .. def.name)
    win.bannerBox:SetWidth(max(180, (win.banner:GetStringWidth() or 200) + 40))
    win.bannerAge = 0
    win.bannerBox:SetAlpha(0)
    win.bannerBox:Show()
    wake()
end
SF.NewGame = newGame

-- ---------------------------------------------------------------- physics
-- one small step for one ball; live = false is used to draw the aiming guide
local function stepBall(g, b, dt, live, onHit)
    b.vy = b.vy + GRAVITY * dt
    b.x = b.x + b.vx * dt
    b.y = b.y + b.vy * dt
    -- walls and ceiling
    if b.x < BALL_R then b.x = BALL_R b.vx = abs(b.vx) * 0.92 if live then b.wall = true end
    elseif b.x > W - BALL_R then b.x = W - BALL_R b.vx = -abs(b.vx) * 0.92 if live then b.wall = true end end
    if b.y < BALL_R then b.y = BALL_R b.vy = abs(b.vy) * 0.9 end
    local list, n = nearPegs(g, b.x, b.y)
    local RR = PEG_R + BALL_R
    for i = 1, n do
        local p = list[i]
        if not p.gone then
            local dx, dy = b.x - p.x, b.y - p.y
            local d2 = dx * dx + dy * dy
            if d2 < RR * RR and d2 > 0.0001 then
                local d = sqrt(d2)
                local nx, ny = dx / d, dy / d
                b.x, b.y = p.x + nx * RR, p.y + ny * RR
                -- moving pegs push the ball along with them
                local pvx, pvy = 0, 0
                if p.orbit then pvx, pvy = -sin(p.orbit.a) * p.orbit.r * p.orbit.w, cos(p.orbit.a) * p.orbit.r * p.orbit.w end
                local rvx, rvy = b.vx - pvx, b.vy - pvy
                local vn = rvx * nx + rvy * ny
                if vn < 0 then
                    local e = 0.74
                    b.vx = b.vx - (1 + e) * vn * nx
                    b.vy = b.vy - (1 + e) * vn * ny
                    -- a touch of spin so a ball can't balance on a peg forever
                    local tx, ty = -ny, nx
                    local vt = b.vx * tx + b.vy * ty
                    if abs(vt) < 20 then
                        local push = (live and (g.roll() < 0.5 and -1 or 1) or (nx >= 0 and 1 or -1)) * 25
                        b.vx, b.vy = b.vx + tx * push, b.vy + ty * push
                    end
                end
                if onHit then
                    if onHit(p, b) then return true end
                end
            end
        end
    end
    local sp2 = b.vx * b.vx + b.vy * b.vy
    if sp2 > MAX_SPEED * MAX_SPEED then
        local k = MAX_SPEED / sqrt(sp2)
        b.vx, b.vy = b.vx * k, b.vy * k
    end
    return false
end

-- the dotted aiming line: where the star goes until it first touches a peg
-- (with Starsight, until its fourth touch). The dots fade as they go, and the spot where
-- the star first lands is marked brightly.
local guideBall, gPts, gSeen, firstPeg = {}, {}, {}
local gTouches, gWant, gStop, gN, gFirst, gLX, gLY = 0, 1, false, 0, nil, 0, 0
local function guideHit(p, b)
    if not gSeen[p] then
        gSeen[p] = true
        gTouches = gTouches + 1
        if gTouches == 1 then
            gPts[gN + 1], gPts[gN + 2], gN = b.x, b.y, gN + 2
            gFirst = gN / 2
            firstPeg = p
            gLX, gLY = b.x, b.y
        end
        if gTouches >= gWant then gStop = true return true end
    end
end
local function guidePath(g)
    local a = g.aimA
    local b = guideBall
    b.x, b.y, b.vx, b.vy = LAUNCH_X + cos(a) * 30, LAUNCH_Y + sin(a) * 30, cos(a) * LAUNCH, sin(a) * LAUNCH
    gTouches, gWant, gStop, gN, gFirst = 0, g.guideShots > 0 and 4 or 1, false, 0, nil
    firstPeg = nil
    wipe(gSeen)
    gLX, gLY = b.x, b.y
    for _ = 1, (gWant > 1 and 1580 or 960) do
        stepBall(g, b, gFirst and STEP * 2 or STEP, false, guideHit)
        local dx, dy = b.x - gLX, b.y - gLY
        if dx * dx + dy * dy > 13 * 13 then
            gPts[gN + 1], gPts[gN + 2], gN = b.x, b.y, gN + 2
            gLX, gLY = b.x, b.y
        end
        if gStop or b.y > H then break end
    end
    -- the end of the line (unless it ended on the first landing, which is marked already)
    if gFirst ~= gN / 2 then gPts[gN + 1], gPts[gN + 2], gN = b.x, b.y, gN + 2 end
    for i = gN + 1, #gPts do gPts[i] = nil end
    return gPts
end
local function stopGuide() return true end
local NOPTS = {}
function drawGuide(g, on)
    local pts = on and guidePath(g) or NOPTS
    local n = on and gN / 2 or 0
    local first = on and gFirst or nil
    local sight = on and g.guideShots > 0
    local cr, cg = sight and 0.45 or 0.85, sight and 0.85 or 0.9
    for i = 1, max(n, #guideDots) do
        local d = guideDots[i]
        if i <= n then
            if not d then
                d = world:CreateTexture(nil, "OVERLAY", nil, 1)
                d:SetTexture(TEX .. "ui-disc")
                d:SetBlendMode("ADD")
                guideDots[i] = d
            end
            if i == first then
                d:SetSize(10, 10)
                d:SetVertexColor(1, 0.95, 0.7, 1)
            elseif first and i > first then
                -- after the first landing (Starsight only): fainter, fading out
                local k = (i - first) / max(1, n - first)
                local size = i == n and 7 or (4.5 - 1.5 * k)
                d:SetSize(size, size)
                d:SetVertexColor(cr, cg, 1, 0.1 + 0.4 * (1 - k) * (1 - k))
            else
                -- from the launcher down: bright and large at first, fading as it goes
                local k = (i - 1) / max(1, (first or n) - 1)
                local size = 6 - 2.2 * k
                d:SetSize(size, size)
                d:SetVertexColor(cr, cg, 1, first and (0.95 - 0.55 * k) or (0.95 - 0.85 * k * k))
            end
            place(d, pts[i * 2 - 1], pts[i * 2])
            d:Show()
        elseif d then
            d:Hide()
        end
    end
    local echo = win.rebound
    local used = 0
    if first and not sight and #g.movers == 0 then
        local b = guideBall
        local x,y = b.x,b.y
        for _ = 1, 24 do
            if stepBall(g,b,STEP,false,stopGuide) or b.y >= H-BALL_R then break end
            if (b.x-x)^2 + (b.y-y)^2 >= 64 then
                used = used+1
                x,y = b.x,b.y
                place(echo[used],x,y)
                if used == 3 then break end
            end
        end
    end
    for i = 1, 3 do echo[i]:SetShown(i<=used) end
    local halo = win and win.guideHalo
    if win and win.focus then
        if first and firstPeg and #g.movers == 0 then
            place(win.focus, firstPeg.x, firstPeg.y)
            win.focus:Show()
        else
            win.focus:Hide()
        end
    end
    if halo then
        if first then
            place(halo, pts[first * 2 - 1], pts[first * 2])
            halo:Show()
        else
            halo:Hide()
        end
    end
end

-- ---------------------------------------------------------------- scoring
local function addScore(g, pts, x, y, col)
    g.score = g.score + pts
    if g.shot then g.shot.score = g.shot.score + pts end
    popup(x, y - 12, commas(pts), col)
end
local function freeBall(g, why)
    g.balls = g.balls + 1
    snd("arc-coin")
    popup(W / 2, H / 2, Addon.Tr("Free Star!") .. (why and ("  " .. Addon.Tr(why)) or ""), KINDS.green.lit, true)
    paintHud()
end
local function lastOrange(g)
    if g.orangeLeft ~= 1 then return nil end
    for _, p in ipairs(g.pegs) do if p.kind == "orange" and not p.lit and not p.gone then return p end end
end

local usePower
local function lightPeg(g, p, b)
    if p.lit then return end
    p.lit = true
    p.flash = 0
    paintPeg(p)
    local shot = g.shot
    shot.hits = shot.hits + 1
    shot.lit[#shot.lit + 1] = p
    -- one note per frame at most; a Supernova lighting twenty pegs plays one rising note
    if not g.noteThisFrame then g.noteThisFrame = true snd("sf-note" .. min(20, shot.hits)) end
    local k = KINDS[p.kind]
    local mult = multiplier(g)
    addScore(g, k.pts * mult, p.x, p.y, k.lit)
    burst(p.x, p.y, k.lit, 5, 90, 0.4, 10)
    ripple(p.x, p.y, k.lit)
    if p.kind == "orange" then
        g.orangeLeft = g.orangeLeft - 1
        if b and b.lastOrange and Games.Motion() then
            local x, y = b.lastOrange[1], b.lastOrange[2]
            local dx, dy = p.x-x, p.y-y
            local n = min(22, floor(sqrt(dx*dx+dy*dy)/11))
            for i = 1, n do
                local s = takeSpark()
                if not s then break end
                local u = i/(n+1)
                s.x, s.y, s.vx, s.vy, s.g = x+dx*u, y+dy*u, 0, 0, 0
                s.life, s.age, s.size = .13+.24*u, 0, 5+7*u
                s.t:SetSize(s.size,s.size)
                s.t:SetVertexColor(1,.6+.4*u,.24+.42*u,1)
                place(s.t,s.x,s.y)
                s.t:Show()
            end
        end
        -- a long shot: two orange pegs far apart in one bounce
        if b and b.lastOrange then
            local dx, dy = p.x - b.lastOrange[1], p.y - b.lastOrange[2]
            if dx * dx + dy * dy > 260 * 260 and not shot.long then
                shot.long = true
                addScore(g, 25000, p.x, p.y - 18, POWERS.twin.col)
                popup(W / 2, H * 0.36, "Long Shot!", POWERS.twin.col, true)
            end
        end
        if b then b.lastOrange = { p.x, p.y } end
        if g.orangeLeft == 0 then
            g.fever = true
            g.feverAt = { p.x, p.y }
        end
        local m2 = multiplier(g)
        if m2 > mult then popup(W / 2, H * 0.28, "Score x" .. m2 .. "!", KINDS.orange.lit, true) end
    elseif p.kind == "purple" then
        burst(p.x, p.y, k.lit, 14, 160, 0.6, 14)
    elseif p.kind == "green" then
        usePower(g, p, b)
    end
    g.hudDirty = true
end

function usePower(g, p, b)
    local key = g.def.power
    local pw = POWERS[key]
    snd("sf-power")
    popup(p.x, p.y - 26, pw.name .. "!", pw.col, true)
    win.powerSay, win.powerSayAge = pw.text, 0
    g.hudDirty = true
    burst(p.x, p.y, pw.col, 18, 180, 0.7, 14)
    if key == "sight" then
        g.guideShots = g.guideShots + 3
    elseif key == "twin" and b then
        local nb = { x = p.x, y = p.y - PEG_R - BALL_R - 1, vx = -b.vx * 0.8 + (g.roll() * 60 - 30), vy = -abs(b.vy) * 0.6 - 120, trail = {}, twin = true }
        g.live[#g.live + 1] = nb
    elseif key == "nova" then
        win.ringAt, win.ringAge = { p.x, p.y }, 0
        for _, q in ipairs(g.pegs) do
            if q ~= p and not q.lit and not q.gone then
                local dx, dy = q.x - p.x, q.y - p.y
                if dx * dx + dy * dy < 95 * 95 then lightPeg(g, q, nil) end
            end
        end
    end
end

-- ---------------------------------------------------------------- shooting
local function fire()
    local g = game
    if not g or g.state ~= "aim" or g.balls <= 0 or (win and win.paused) then return end
    g.lastAngle = g.aimA
    g.balls = g.balls - 1
    win.bannerAge = nil
    win.bannerBox:Hide()
    local a = g.aimA
    local b = { x = LAUNCH_X + cos(a) * 30, y = LAUNCH_Y + sin(a) * 30, vx = cos(a) * LAUNCH, vy = sin(a) * LAUNCH, trail = {} }
    g.live = { b }
    g.shot = { hits = 0, lit = {}, score = 0, free = 0 }
    g.state = "fly"
    g.still, g.stillT = { b.x, b.y }, 0
    if g.guideShots > 0 then g.guideShots = g.guideShots - 1 end
    g.guideDirty = nil
    drawGuide(g, false)
    win.launchKick = Games.Motion() and 0 or nil
    burst(b.x, b.y, KINDS.blue.lit, 10, 120, 0.35, 10)
    snd("sf-launch")
    paintHud()
    wake()
end
SF.Fire = fire

local function endShot()
    local g = game
    g.state = "clear"
    g.popQueue = {}
    for _, p in ipairs(g.shot.lit) do g.popQueue[#g.popQueue + 1] = p end
    g.popIn = 0.25
    -- free stars for a big shot
    local sc = g.shot.score
    if sc > (g.bestShot or 0) then g.bestShot = sc end
    for _, t in ipairs({ 25000, 75000, 125000 }) do
        if sc >= t then g.shot.free = g.shot.free + 1 end
    end
    if g.shot.free > 0 then
        g.balls = g.balls + g.shot.free
        snd("arc-coin")
        popup(W / 2, H / 2, (g.shot.free == 1 and "+1 star" or "+"..g.shot.free.." stars").."  ·  "..commas(sc), KINDS.green.lit, true)
        paintHud()
    end
    if g.shot.hits == 0 and not g.fever then
        popup(W / 2, H / 2, "Missed!", SOFT, true)
    end
end

-- ---------------------------------------------------------------- end of level
local levelMenu
local function finish(won)
    local g = game
    g.state = "over"
    g.over = true
    drawGuide(g, false)
    local s = store()
    local bonus = 0
    if won then
        bonus = g.balls * 10000
        g.score = g.score + bonus
        snd("sf-win")
    else
        snd("sf-lose")
    end
    local lines = {}
    if won then
        if bonus > 0 then lines[#lines + 1] = "Unused stars: +" .. commas(bonus) end
    else
        lines[#lines + 1] = g.orangeLeft == 1 and "1 orange peg left" or Addon.Tr("%d orange pegs left"):format(g.orangeLeft)
    end
    -- the best single shot of this game, against your best ever
    local shot = g.bestShot or 0
    local record = s.shotBest or 0
    if shot > record then
        s.shotBest = shot
        lines[#lines + 1] = "Best shot " .. commas(shot) .. ". A new record!"
    else
        lines[#lines + 1] = Addon.Tr("Best shot %s  ·  record %s"):format(commas(shot), commas(record))
    end
    local newBest = false
    local buttons
    if g.mode == "daily" then
        if g.day == s.day then
            if g.score > (s.dailyBest or 0) then s.dailyBest = g.score newBest = true share(true) end
            lines[#lines + 1] = (newBest and "" or ("Best today " .. commas(s.dailyBest or 0) .. "  ·  ")) .. Addon.Tr("Next in %s"):format(nextIn())
        else
            lines[#lines + 1] = "Daily board ended. Today's board is ready."
        end
        buttons = {
            { "Leaderboard", function() win.tabs:Select("board") end },
            { won and "Play again" or "Try again", function() newGame("daily") end },
        }
    else
        local lv = g.level
        local was = s.best[lv] or 0
        if won then
            s.cleared[lv] = true
            if lv >= s.unlocked and lv < #LEVELS then s.unlocked = lv + 1 end
        end
        if g.score > was then s.best[lv] = g.score newBest = true else lines[#lines + 1] = "Level best " .. commas(was) end
        local again = function() newGame("adventure", lv) end
        if won and lv < #LEVELS then
            buttons = { { "Play again", again }, { "Next level", function() newGame("adventure", lv + 1) end } }
        elseif won then
            buttons = { { Addon.TrAs("Levels", "stage"), function() levelMenu(win.levels) end }, { "Play again", again } }
        else
            buttons = { { Addon.TrAs("Levels", "stage"), function() levelMenu(win.levels) end }, { "Try again", again } }
        end
    end
    s.played = (s.played or 0) + 1
    if won then win.sweepOut = win.sweepAge and 0 or nil else sweepOff() end
    win.card:Open({
        title = won and (g.mode == "daily" and "Board cleared!" or "Level cleared!") or "Out of stars",
        tone = won and "win" or "lose",
        big = commas(g.score),
        lines = lines,
        best = newBest and (g.mode == "daily" and "Best today!" or "New best!") or nil,
        buttons = buttons,
    })
    paintHud()
    Games.Notify("starfall")
    Games.Notify("starfall-daily")
end

-- ---------------------------------------------------------------- the fever finish
local function startFever()
    local g = game
    g.state = "fever"
    g.feverT = 0
    snd("sf-fever")
    win.bucket:Hide() win.bucketGlow:Hide()
    for i = 1, 2 do win.rims[i]:Hide() end
    win.feverRow:Show()
    win.feverAge = 0
    win.feverBox:SetAlpha(1)
    win.feverBox:Show()
    if Games.Motion() then
        win.sweepAge, win.sweepOut = 0, nil
        win.sweep:Show()
    end
    for i = 1, 6 do burst(math.random(40, W - 40), math.random(140, 360), FEVER_HUES[i % 5 + 1], 16, 220, 1.1, 16) end
    -- hold the slow-motion close-up on the last peg for a moment
    g.zoomHold = 1.1
end

-- ---------------------------------------------------------------- the frame loop
local function cursorWorld()
    local scale = world:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local left, top = world:GetLeft(), world:GetTop()
    if not (left and top) then return nil end
    return cx / scale - left, top - cy / scale
end

local function updateAim(g, dt, firing)
    if #g.movers > 0 then
        g.guideAge = (g.guideAge or 0) + dt
        if g.guideAge > 0.1 then g.guideDirty = true end
    end
    -- the launcher follows the mouse only while it is over the field
    local a = g.aimA
    if hover then
        local x, y = cursorWorld()
        if x and (not g.trimX or abs(x - g.trimX) > 2 or abs(y - g.trimY) > 2) then
            g.trimX, g.trimY = nil, nil
            local dx, dy = x - LAUNCH_X, max(0, y - LAUNCH_Y)
            if dx ~= 0 or dy > 0 then
                a = math.atan2 and math.atan2(dy, dx) or math.atan(dy, dx)
                a = max(0.12, min(math.pi - 0.12, a))
            end
        end
    end
    if firing then
        g.aimA, g.launcherDirty = a, true
    elseif abs(a - (g.lastGuideA or -9)) > 0.001 or g.guideDirty then
        g.aimA = a
        g.lastGuideA = a
        g.guideDirty = nil
        g.guideAge = 0
        g.launcherDirty = true
        drawGuide(g, true)
    end
end

local function moveOrbits(g, dt)
    for _, p in ipairs(g.movers) do
        if not p.gone then
            local o = p.orbit
            o.a = o.a + o.w * dt
            p.x, p.y = o.cx + cos(o.a) * o.r, o.cy + sin(o.a) * o.r
            placePeg(p)
        end
    end
end

local function popOne(g, p)
    p.gone = true
    p.pop = 0
    local k = KINDS[p.kind]
    burst(p.x, p.y, k.lit, p.kind == "orange" and 8 or 4, 110, 0.45, 9)
end

local function liveHit(p, b) lightPeg(game, p, b) end
local function bucketX(g) return W / 2 + sin(g.bucketT * 0.55) * (W / 2 - BUCKET_W / 2 - 8) end

local function flyBalls(g, dt)
    local steps = floor(dt / STEP + 0.5)
    if steps < 1 then steps = 1 end
    local sdt = dt / steps
    local bx = bucketX(g)
    for _ = 1, steps do
        for i = #g.live, 1, -1 do
            local b = g.live[i]
            stepBall(g, b, sdt, true, liveHit)
            if b.wall then
                b.wall = nil
                if not g.wallThisFrame then g.wallThisFrame = true snd("sf-wall") end
            end
            -- bucket: rims bounce, the inside catches
            if not g.fever and b.y > BUCKET_Y - 10 and b.y < BUCKET_Y + 12 then
                for side = -1, 1, 2 do
                    local rx = bx + side * (BUCKET_W / 2 - 4)
                    local dx, dy = b.x - rx, b.y - (BUCKET_Y - 6)
                    local d2 = dx * dx + dy * dy
                    if d2 < (BALL_R + 5) ^ 2 and d2 > 0.01 then
                        local d = sqrt(d2)
                        local nx, ny = dx / d, dy / d
                        b.x, b.y = rx + nx * (BALL_R + 5), BUCKET_Y - 6 + ny * (BALL_R + 5)
                        local vn = b.vx * nx + b.vy * ny
                        if vn < 0 then b.vx, b.vy = b.vx - 1.7 * vn * nx, b.vy - 1.7 * vn * ny end
                    end
                end
                if b.vy > 0 and abs(b.x - bx) < BUCKET_W / 2 - 10 and b.y > BUCKET_Y - 4 then
                    table.remove(g.live, i)
                    snd("sf-bucket")
                    burst(b.x, BUCKET_Y - 4, KINDS.blue.lit, 20, 160, 0.7, 14)
                    win.bucketFlash = 0
                    freeBall(g)
                    b.dead = true
                end
            end
            if not b.dead and g.fever and b.y > H - 34 then
                -- which fever bucket
                local slot = max(1, min(5, floor(b.x / (W / 5)) + 1))
                table.remove(g.live, i)
                b.dead = true
                if not g.feverPaid then
                    g.feverPaid = true
                    local pts = FEVER[slot]
                    g.score = g.score + pts
                    popup((slot - 0.5) * W / 5, H - 60, "+" .. commas(pts), POWERS.twin.col, true)
                    for j = 1, 5 do burst((slot - 0.5) * W / 5 + math.random(-30, 30), H - 50, FEVER_HUES[(slot + j) % 5 + 1], 14, 260, 1.0, 16) end
                    win.feverSlot = slot
                    win.feverSlotAge = 0
                end
            end
            if not b.dead and b.y > H + 20 then
                table.remove(g.live, i)
                b.dead = true
            end
        end
        if #g.live == 0 then break end
    end
end

local function stuckCheck(g, dt)
    local b = g.live[1]
    if not b then return end
    g.stillT = g.stillT + dt
    if g.stillT >= 1.4 then
        local dx, dy = b.x - g.still[1], b.y - g.still[2]
        if dx * dx + dy * dy < 14 * 14 then
            -- stuck on lit pegs: clear the ones it is resting on
            local cleared = false
            for _, p in ipairs(g.shot.lit) do
                if not p.gone then
                    local ex, ey = p.x - b.x, p.y - b.y
                    if ex * ex + ey * ey < 40 * 40 then popOne(g, p) cleared = true end
                end
            end
            if not cleared then b.vy = b.vy - 220 b.vx = b.vx + (g.roll() < 0.5 and -90 or 90) end
        end
        g.still[1], g.still[2], g.stillT = b.x, b.y, 0
    end
end

local function zoomTo(g, dt, want, fx, fy)
    if want == 1 and g.zoom == 1 and (g.zx or 0) == 0 and (g.zy or 0) == 0 and g.placed then return end
    g.placed = true
    if not Games.Motion() then want = 1 end
    g.zoom = g.zoom + (want - g.zoom) * min(1, dt * 4)
    if want == 1 and abs(g.zoom - 1) < 0.002 then g.zoom = 1 end
    local z = g.zoom
    local ox, oy = 0, 0
    if z > 1.001 and fx then
        ox = max(W - W * z, min(0, W / 2 - fx * z))
        oy = max(H - H * z, min(0, H / 2 - fy * z))
    end
    g.zx = g.zx and (g.zx + (ox - g.zx) * min(1, dt * 5)) or ox
    g.zy = g.zy and (g.zy + (oy - g.zy) * min(1, dt * 5)) or oy
    if g.zoom == 1 and abs(g.zx) < 0.3 and abs(g.zy) < 0.3 then g.zx, g.zy = 0, 0 end
    world:SetScale(z)
    world:ClearAllPoints()
    world:SetPoint("TOPLEFT", win.field, "TOPLEFT", g.zx / z, -g.zy / z)
end

-- the rainbow that runs round the edge of the field during the finale
local SWEEP_N = 62
function sweepOff()
    if not win then return end
    win.sweepAge, win.sweepOut = nil, nil
    if win.sweep then win.sweep:Hide() end
end
local function paintSweep(real)
    local t = win.sweepAge + real
    win.sweepAge = t
    local k = min(1, t / 0.3)
    if win.sweepOut then
        win.sweepOut = win.sweepOut + real
        k = k * max(0, 1 - win.sweepOut / 1.4)
        if k <= 0 then sweepOff() return end
    end
    local segs = win.sweepSegs
    for i = 1, SWEEP_N do
        local ph = i / SWEEP_N * 6.2832
        local hue = ph * 2 - t * 2.4
        -- a bright band that travels round the edge
        local w = sin(ph - t * 5.5)
        w = 0.3 + 0.7 * (w > 0 and w * w or 0)
        segs[i]:SetVertexColor(0.6 + 0.4 * sin(hue), 0.6 + 0.4 * sin(hue + 2.1), 0.6 + 0.4 * sin(hue + 4.2), k * w)
    end
end

local function ballSlot(bi)
    local slot = { trail = {} }
    slot.glow = world:CreateTexture(nil, "OVERLAY", nil, 2)
    slot.glow:SetTexture(MEDIA .. "sf-glow")
    slot.glow:SetBlendMode("ADD")
    slot.glow:SetSize(44, 44)
    slot.flare = world:CreateTexture(nil, "OVERLAY", nil, 3)
    slot.flare:SetTexture(MEDIA .. "sf-spark")
    slot.flare:SetBlendMode("ADD")
    slot.flare:SetSize(34, 34)
    slot.tex = world:CreateTexture(nil, "OVERLAY", nil, 4)
    slot.tex:SetTexture(MEDIA .. "sf-ball")
    slot.tex:SetSize(BALL_R * 2 + 5, BALL_R * 2 + 5)
    for i = 1, TRAIL do
        local t = world:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexture(MEDIA .. "sf-glow")
        t:SetBlendMode("ADD")
        local k = 1 - i / (TRAIL + 1)
        t:SetSize(18 * k + 4, 18 * k + 4)
        slot.trail[i] = t
    end
    win.balls[bi] = slot
    return slot
end

-- moves everything that is drawn; sets busy when anything is still in motion
local function animate(g, dt, real)
    busy = false
    for i = 1, #sparks do
        local s = sparks[i]
        if s.on then
            busy = true
            s.age = s.age + dt
            s.vy = s.vy + s.g * dt
            s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
            place(s.t, s.x, s.y)
            s.t:SetAlpha(max(0, 1 - s.age / s.life))
            if s.age >= s.life then s.on = nil s.t:Hide() end
        end
    end
    for i = 1, #ripples do
        local r = ripples[i]
        if r.on then
            busy = true
            r.age = r.age + real
            local k = min(1, r.age / 0.32)
            local size = 16 + 36 * (1 - (1 - k) * (1 - k))
            r.t:SetSize(size, size)
            r.t:SetAlpha(0.8 * (1 - k))
            if k >= 1 then r.on = nil r.t:Hide() end
        end
    end
    for i = 1, #popups do
        local f = popups[i]
        if f.on then
            busy = true
            f.age = f.age + real
            local life = f.big and 1.3 or 0.8
            if Games.Motion() then place(f, f.x, f.y - f.age * (f.big and 14 or 26)) end
            f:SetAlpha(max(0, 1 - max(0, f.age - life * 0.5) / (life * 0.5)))
            if f.age >= life then f.on = nil f:Hide() end
        end
    end
    -- pegs: flash when hit, pop when cleared
    local now = Games.Motion() and win.clock or 0
    local pegs = g.pegs
    for i = 1, #pegs do
        local p = pegs[i]
        if p.tex then
            if p.flash then
                busy = true
                p.flash = p.flash + dt
                local k = min(1, p.flash / 0.25)
                local s = KINDS[p.kind].size * (1 + 0.35 * sin(k * math.pi))
                p.tex:SetSize(s, s)
                if k >= 1 then p.flash = nil end
            end
            if p.pop then
                busy = true
                p.pop = p.pop + real
                local k = min(1, p.pop / 0.22)
                local s = KINDS[p.kind].size * (1 + 0.6 * k)
                p.tex:SetSize(s, s)
                p.tex:SetAlpha(1 - k)
                p.glow:SetAlpha(0.9 * (1 - k))
                p.mark:SetAlpha(1 - k)
                if k >= 1 then p.pop = nil p.tex:Hide() p.glow:Hide() p.mark:Hide() end
            elseif p.lit and not p.gone then
                p.glow:SetAlpha(0.65 + 0.3 * sin(now * 8 + p.x))
            elseif not p.gone and p.kind == "orange" and g.orangeLeft == 1 then
                p.glow:SetAlpha(0.5 + 0.45 * sin(now * 10))
            end
        end
    end
    -- the stars in flight and their trails (art is kept per slot and reused shot after shot)
    for bi = 1, #g.live do
        local b = g.live[bi]
        local slot = win.balls[bi] or ballSlot(bi)
        if slot.owner ~= b then
            slot.owner = b
            b.hx, b.hy, b.head, b.count = {}, {}, 0, 0
            local tw = b.twin
            slot.glow:SetVertexColor(tw and 1 or 0.55, tw and 0.8 or 0.75, tw and 0.35 or 1, 0.7)
            slot.flare:SetVertexColor(1, 1, tw and 0.7 or 1, 0.85)
            for i, t in ipairs(slot.trail) do
                local k = 1 - i / (TRAIL + 1)
                t:SetVertexColor(tw and 1 or 0.55, tw and 0.85 or 0.75, tw and 0.4 or 1, 0.55 * k)
                t:Hide()
            end
            slot.tex:Show() slot.glow:Show() slot.flare:Show()
        end
        place(slot.tex, b.x, b.y)
        place(slot.glow, b.x, b.y)
        place(slot.flare, b.x, b.y)
        if slot.flare.SetRotation then slot.flare:SetRotation(now * 2.5) end
        -- a ring buffer of recent positions
        b.head = b.head % TRAIL + 1
        b.hx[b.head], b.hy[b.head] = b.x, b.y
        if b.count < TRAIL then b.count = b.count + 1 end
        for i = 1, TRAIL do
            local t = slot.trail[i]
            if i <= b.count and Games.Motion() then
                local j = (b.head - i) % TRAIL + 1
                place(t, b.hx[j], b.hy[j])
                t:Show()
            else
                t:Hide()
            end
        end
    end
    -- hide any ball art no longer used
    for i = #g.live + 1, #win.balls do
        local slot = win.balls[i]
        if slot.owner then
            slot.owner = nil
            slot.tex:Hide() slot.glow:Hide() slot.flare:Hide()
            for _, t in ipairs(slot.trail) do t:Hide() end
        end
    end
    -- bucket
    if not g.fever then
        g.bucketT = g.bucketT + dt
        local bx = bucketX(g)
        place(win.bucket, bx, BUCKET_Y + 4)
        place(win.bucketGlow, bx, BUCKET_Y + 10)
        if win.bucketFlash then
            busy = true
            win.bucketFlash = win.bucketFlash + real
            local k = min(1, win.bucketFlash / 0.45)
            win.bucket:SetVertexColor(1 - 0.35 * k, 1 - 0.15 * k, 1)
            win.bucketGlow:SetAlpha(0.9 - 0.55 * k)
            if k >= 1 then win.bucketFlash = nil end
        end
    end
    -- launcher points where you aim and kicks back when it fires
    if g.launcherDirty or win.launchKick then
        g.launcherDirty = nil
        local a = g.aimA
        -- the art points down; the field's y axis points down too, so turn the other way
        if win.launcher.SetRotation then win.launcher:SetRotation(math.pi / 2 - a) end
        local kick = 0
        if win.launchKick then
            busy = true
            win.launchKick = win.launchKick + real
            kick = max(0, 6 * (1 - win.launchKick / 0.2))
            if win.launchKick > 0.2 then win.launchKick = nil end
        end
        place(win.launcher, LAUNCH_X - cos(a) * kick, LAUNCH_Y - 8 - sin(a) * kick)
    end
    -- supernova ring
    if win.ringAge then
        busy = true
        win.ringAge = win.ringAge + dt
        local k = min(1, win.ringAge / 0.5)
        local s = 30 + 220 * (1 - (1 - k) * (1 - k))
        win.ring:SetSize(s, s)
        place(win.ring, win.ringAt[1], win.ringAt[2])
        win.ring:SetAlpha(1 - k)
        win.ring:SetShown(k < 1)
        if k >= 1 then win.ringAge = nil end
    end
    if win.bannerAge and hover then win.bannerAge = nil; win.bannerBox:Hide() end
    if win.bannerAge then
        busy = true
        win.bannerAge = win.bannerAge + real
        local t = win.bannerAge
        win.bannerBox:SetAlpha(t < 0.3 and t / 0.3 or (t < 2 and 1 or max(0, 1 - (t - 2) / 0.6)))
        if t > 2.6 then win.bannerAge = nil win.bannerBox:Hide() end
    end
    if win.powerSayAge then
        -- what the power-up does stays in the footer for a few seconds
        busy = true
        win.powerSayAge = win.powerSayAge + real
        if win.powerSayAge > 4 then win.powerSay, win.powerSayAge = nil, nil g.hudDirty = true end
    end
    if win.feverAge then
        busy = true
        win.feverAge = win.feverAge + real
        local t = win.feverAge
        win.feverBox:SetScale(not Games.Motion() and 1 or t < 0.25 and (0.4 + t / 0.25 * 0.9) or max(1, 1.3 - (t - 0.25) * 0.6))
        local hue = now * 3
        win.feverWord:SetTextColor(0.6 + 0.4 * sin(hue), 0.6 + 0.4 * sin(hue + 2.1), 0.6 + 0.4 * sin(hue + 4.2))
        win.feverBox:SetAlpha(t < 2.4 and 1 or max(0, 1 - (t - 2.4) / 0.6))
        if t > 3 then win.feverAge = nil win.feverBox:Hide() end
    end
    if win.feverSlotAge then
        busy = true
        win.feverSlotAge = win.feverSlotAge + real
        for i, cellF in ipairs(win.feverCells) do
            local lit = i == win.feverSlot and (not Games.Motion() or floor(win.feverSlotAge * 8) % 2 == 0)
            cellF.fill:SetAlpha(lit and 0.65 or 0.25)
        end
        if win.feverSlotAge > 2.5 then win.feverSlotAge = nil end
    end
    if win.sweepAge then
        -- the rainbow keeps running through the finale; it only holds the loop awake while it fades out
        if win.sweepOut then busy = true end
        paintSweep(real)
    end
    -- score counts up
    if g.shown ~= g.score then
        busy = true
        local d = g.score - g.shown
        g.shown = abs(d) < 5 and g.score or g.shown + d * min(1, real * 9)
        local whole = floor(g.shown + 0.5)
        if whole ~= win.scoreShown then
            win.scoreShown = whole
            win.hud:Set("score", commas(whole))
        end
    end
end

local function settled(g)
    return g.zoom == 1 and (g.zx or 0) == 0 and (g.zy or 0) == 0 and g.slow == 1
end

local function step(real)
    local g = game
    if not g then if loop then loop:Stop() end return end
    win.clock = (win.clock or 0) + real
    g.noteThisFrame, g.wallThisFrame = nil, nil
    -- slow motion as the star closes in on the last orange peg
    local want, fx, fy = 1, nil, nil
    if g.state == "fly" then
        local last = lastOrange(g)
        local b = g.live[1]
        if last and b then
            local dx, dy = last.x - b.x, last.y - b.y
            local d2 = dx * dx + dy * dy
            if d2 < 85 * 85 and (dx * b.vx + dy * b.vy) > 0 then
                want, fx, fy = 1.7, (b.x + last.x) / 2, (b.y + last.y) / 2
                if not g.tense then g.tense = true snd("sf-tension") end
            end
        end
        if g.fever and g.feverAt and not g.feverShown then
            g.feverShown = true
            startFever()
            g.state = "fly"
        end
    end
    if g.zoomHold and g.zoomHold > 0 then
        g.zoomHold = g.zoomHold - real
        want, fx, fy = 1.7, g.feverAt[1], g.feverAt[2]
    end
    g.slow = g.slow + ((want > 1 and 0.22 or 1) - g.slow) * min(1, real * 6)
    if want == 1 and g.slow > 0.995 then g.slow = 1 end
    local dt = real * g.slow
    zoomTo(g, real, want, fx or g.zfx, fy or g.zfy)
    if fx then g.zfx, g.zfy = fx, fy end
    g.time = g.time + dt
    moveOrbits(g, dt)
    if g.state == "aim" then
        updateAim(g, dt)
    elseif g.state == "fly" then
        flyBalls(g, dt)
        stuckCheck(g, dt)
        if #g.live == 0 then
            g.tense = nil
            if g.fever then g.feverDone = true end
            endShot()
        end
    elseif g.state == "clear" then
        g.popIn = g.popIn - real
        while g.popIn <= 0 do
            local p = table.remove(g.popQueue, 1)
            if not p then break end
            if not p.gone then popOne(g, p) snd("sf-pop") end
            g.popIn = g.popIn + 0.045
        end
        if #g.popQueue == 0 then g.linger = (g.linger or 0.35) - real end
        if #g.popQueue == 0 and g.linger <= 0 then
            g.linger = nil
            -- the shot is over: what next?
            if g.feverDone or g.orangeLeft <= 0 then
                finish(true)
            elseif g.balls <= 0 then
                finish(false)
            else
                g.state = "aim"
                g.shot = nil
                g.guideDirty = true
                pickPurple(g)
                paintHud()
            end
        end
    end
    animate(g, dt, real)
    if g.hudDirty then g.hudDirty = nil paintHud() end
    -- nothing left to move: sleep until the mouse comes back or a shot is fired
    if not busy and loop and settled(g) and (g.state == "over" or (g.state == "aim" and not hover and not g.guideDirty)) then
        loop:Stop()
    end
end

-- ---------------------------------------------------------------- HUD painting
function paintHud()
    local g = game
    if not (g and win) then return end
    -- stars left, as icons
    if win.ballsShown ~= g.balls then
        local was = win.ballsShown
        win.ballsShown = g.balls
        for i, star in ipairs(win.stars) do
            local on = i <= g.balls
            if on then star:SetVertexColor(1, 0.86, 0.36, 1) else star:SetVertexColor(0.30, 0.31, 0.36, 0.9) end
            if was and (i == g.balls and g.balls > was or i == was and g.balls < was) then Games.Pop(star, 1.5, 0.25) end
        end
        win.starsMore:SetText(g.balls > STAR_SLOTS and ("+" .. (g.balls - STAR_SLOTS)) or "")
    end
    -- the orange pegs still on the board, one pip each; the row empties from the left
    local hit = g.orangeTotal - g.orangeLeft
    if win.pipsShown ~= hit or win.pipsTotal ~= g.orangeTotal then
        local was = win.pipsTotal == g.orangeTotal and win.pipsShown or nil
        win.pipsShown, win.pipsTotal = hit, g.orangeTotal
        for i, pip in ipairs(win.pips) do
            pip:SetShown(i <= g.orangeTotal)
            if i <= hit then pip:SetVertexColor(0.30, 0.24, 0.24, 1) else pip:SetVertexColor(1, 0.55, 0.12, 1) end
            if was and i > was and i <= hit then Games.Pop(pip, 1.6, 0.25) end
        end
        local left = g.orangeLeft
        win.pegText:SetText(left == 0 and "All orange pegs lit!" or (left == 1 and "1 orange peg left" or Addon.Tr("%d orange pegs left"):format(left)))
    end
    local m = multiplier(g)
    if win.multM ~= m or win.multLine ~= g then
        if win.multM and m > win.multM and win.multLine == g then
            Games.Pop(win.multText, 1.2, .21)
            Games.Glint(win.multText, "violet", 38, true)
        end
        win.multM, win.multLine = m, g
        win.multText:SetText("x" .. m)
        if m == 1 then win.multText:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
        else win.multText:SetTextColor(1, m >= 5 and 0.62 or 0.82, m >= 5 and 0.25 or 0.36) end
    end
    if not win.scoreShown then
        win.scoreShown = floor(g.shown + 0.5)
        win.hud:Set("score", commas(win.scoreShown))
    end
    local s = store()
    local line, best
    if g.mode == "daily" then
        line, best = Addon.Tr("Daily board #%d"):format(Games.Number(g.day, EPOCH)), g.day == s.day and s.dailyBest or 0
    else
        line, best = Addon.Tr("Level %d of %d  ·  %s"):format(g.level, #LEVELS, g.def.name), s.best[g.level] or 0
    end
    if best > 0 then line = line .. "  ·  Best " .. commas(best) end
    local pw = POWERS[g.def.power]
    local hint
    local shot = g.shot
    if win.powerSay then
        hint = win.powerSay
    elseif shot and not g.over then
        local points = shot.score
        local goal = points < 25000 and 25000 or points < 75000 and 75000 or points < 125000 and 125000
        hint = ("%d %s   ·   %s   ·   %s"):format(shot.hits,shot.hits==1 and "hit" or "hits",commas(points),
            goal and ("Next star at "..commas(goal)) or "All 3 stars earned")
    elseif g.guideShots > 0 then
        hint = g.guideShots == 1 and "Starsight: 1 shot left" or Addon.Tr("Starsight: %d shots left"):format(g.guideShots)
    else
        hint = Addon.Tr("%s give %s"):format(FDJ.Paint("good", Addon.Tr("Green pegs")), Addon.Tr(pw.name))
    end
    win.shotBar:SetShown(shot ~= nil and not g.over)
    if shot and not g.over then
        local sc = shot.score
        local start, goal = 0, 25000
        if sc >= 75000 then start, goal = 75000, 125000 elseif sc >= 25000 then start, goal = 25000, 75000 end
        win.shotBar:SetWidth(max(1, min(311, 311 * (sc-start) / (goal-start))))
        if win.shotStart ~= start then
            if start > 0 then Games.Glint(win.shotBar, "gold", 31) end
            win.shotStart = start
        end
    else win.shotStart = nil end
    if win.subShown ~= line then win.subShown = line win.sub:SetText(line) end
    if win.hintShown ~= hint then win.hintShown = hint win.powerText:SetText(hint) end
end

-- ---------------------------------------------------------------- leaderboard (daily board)
local ROW = 24
local lb
local function boardRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(ROW)
    r.stripe = r:CreateTexture(nil, "BACKGROUND")
    r.stripe:SetAllPoints()
    r.n = Kit.Text(r, "small", SOFT, "RIGHT") r.n:SetPoint("LEFT", 6, 0) r.n:SetWidth(22)
    r.name = Kit.Text(r, "small", C.text, "LEFT") r.name:SetPoint("LEFT", 40, 0) r.name:SetWidth(220)
    r.s = Kit.Text(r, "small", C.text, "RIGHT") r.s:SetPoint("RIGHT", -12, 0) r.s:SetWidth(120)
    return r
end
function refreshBoard()
    local p = lb
    if not (p and p:IsVisible()) then return end
    local s = store()
    p.big:SetText(commas(s.dailyBest or 0))
    local guildName = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    local roster = guildName and Games.Roster() or { full = {}, firsts = {} }
    local myName = plain(me()) or "?"
    local list = { { name = Games.Name(me()) or "?", s = s.dailyBest or 0, me = true } }
    for k, e in pairs(s.guild) do
        if e.day == s.day and Games.InRoster(roster, k) and k ~= myName then list[#list + 1] = { name = e.full or k, s = e.s } end
    end
    table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.name < b.name end)
    for i, e in ipairs(list) do
        local r = p.rows[i]
        if not r then
            r = boardRow(p.list.content)
            r:SetPoint("LEFT") r:SetPoint("RIGHT", p.list, "RIGHT") r:SetPoint("TOP", 0, -(i - 1) * ROW)
            p.rows[i] = r
        end
        r.stripe:SetColorTexture(e.me and C.accent[1] or 1, e.me and C.accent[2] or 1, e.me and C.accent[3] or 1, e.me and 0.16 or (i % 2 == 0 and 0.035 or 0))
        r.n:SetText(tostring(i))
        r.name:SetText(paintName(e.name))
        r.s:SetText(e.s > 0 and commas(e.s) or FDJ.Paint("dim", "–"))
        r:Show()
    end
    for i = #list + 1, #p.rows do p.rows[i]:Hide() end
    p.list:SetContentHeight(#list * ROW + 2)
    p.empty:SetText(not guildName and "Join a guild to see its leaderboard." or (#list <= 1 and "No one else in your guild has played today's board yet.") or "")
    p.note:SetText(Addon.Tr("Daily board #%d. Same for everyone. Next in %s."):format(Games.Number(s.day, EPOCH), nextIn()))
    -- adventure progress
    local cleared = 0
    for i = 1, #LEVELS do if s.cleared[i] then cleared = cleared + 1 end end
    p.mine:SetText(Addon.Tr("Adventure: %d of %d levels cleared  ·  %d games played"):format(cleared, #LEVELS, s.played or 0))
end
local function buildBoard(p)
    lb = p
    local card = CreateFrame("Frame", nil, p)
    card:SetPoint("TOPLEFT", 20, -12) card:SetPoint("TOPRIGHT", -20, -12)
    card:SetHeight(58)
    Kit.Fill(card, C.field, 0.95) Kit.Edge(card, C.borderDim)
    local cap = Kit.Text(card, "small", C.muted, "LEFT") cap:SetPoint("TOPLEFT", 16, -12) cap:SetText("YOUR BEST TODAY")
    p.mine = Kit.Text(card, "small", C.text, "LEFT") p.mine:SetPoint("TOPLEFT", cap, "BOTTOMLEFT", 0, -6)
    p.big = Kit.Text(card, "title", C.white, "RIGHT") p.big:SetPoint("RIGHT", -14, 0)
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -16)
    box:SetPoint("BOTTOMRIGHT", -20, 40)
    Kit.Fill(box, C.field, 0.6) Kit.Edge(box, C.borderDim)
    p.list = Kit.Scroller(box)
    p.list:SetPoint("TOPLEFT", 1, -1) p.list:SetPoint("BOTTOMRIGHT", -1, 1)
    p.rows = {}
    p.empty = Kit.Text(box, "small", SOFT, "CENTER") p.empty:SetPoint("CENTER") p.empty:SetWidth(320)
    p.note = Kit.Text(p, 11, SOFT, "LEFT") p.note:SetPoint("BOTTOMLEFT", 20, 14) p.note:SetWidth(440)
    p:SetScript("OnShow", function() refreshBoard() end)
end

-- ---------------------------------------------------------------- the window
function levelMenu(anchor)
    local s = store()
    local items = { { text = Addon.TrAs("Levels", "stage"), title = true } }
    for i, def in ipairs(LEVELS) do
        local open = i <= s.unlocked
        local mark = s.cleared[i] and Addon.UIKit.InlineTick(12) .. " " or ""
        items[#items + 1] = {
            text = mark .. i .. ". " .. def.name .. (s.best[i] and ("  " .. FDJ.Paint("dim", commas(s.best[i]))) or ""),
            disabled = not open,
            onClick = function()
                -- start the level first, so switching to the tab sees a game in progress and leaves it alone
                newGame("adventure", i)
                win.tabs:Select("adventure")
            end,
        }
    end
    Kit.Menu(anchor, items, 240)
end

-- the rainbow edge: short strips all the way round the field, each fading inwards
local function buildSweep(field, level)
    local sweep = CreateFrame("Frame", nil, field)
    sweep:SetAllPoints()
    sweep:SetFrameLevel(level)
    local segs = {}
    local DEEP = 18
    local function seg(side, at, len)
        local t = sweep:CreateTexture(nil, "OVERLAY")
        t:SetTexture(MEDIA .. "sf-fade")
        t:SetBlendMode("ADD")
        -- the art is solid along its top; turn it so the solid side sits on the field's edge
        if side == "top" then
            t:SetSize(len, DEEP) t:SetPoint("TOPLEFT", at, 0)
        elseif side == "right" then
            t:SetSize(DEEP, len) t:SetPoint("TOPRIGHT", 0, -at)
            t:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
        elseif side == "bottom" then
            t:SetSize(len, DEEP) t:SetPoint("BOTTOMRIGHT", -at, 0)
            t:SetTexCoord(0, 1, 1, 0)
        else
            t:SetSize(DEEP, len) t:SetPoint("BOTTOMLEFT", 0, at)
            t:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1)
        end
        segs[#segs + 1] = t
    end
    -- clockwise from the top left, so the bright band travels round in one direction
    for i = 0, 14 do seg("top", i * W / 15, W / 15) end
    for i = 0, 15 do seg("right", i * H / 16, H / 16) end
    for i = 0, 14 do seg("bottom", i * W / 15, W / 15) end
    for i = 0, 15 do seg("left", i * H / 16, H / 16) end
    sweep:Hide()
    return sweep, segs
end

local function build()
    local f = Kit.Window("FojjiCoreStarfall", "Starfall", W + 48, H + 182)
    f:SetFrameStrata("DIALOG")
    win = f
    SF.win = f
    Games.Dress(f, "starfall")
    local play = CreateFrame("Frame", nil, f)
    play:SetPoint("TOPLEFT", 0, -74) play:SetPoint("BOTTOMRIGHT")
    f.play = play
    local board = CreateFrame("Frame", nil, f)
    board:Hide()
    board:SetPoint("TOPLEFT", 0, -74) board:SetPoint("BOTTOMRIGHT")

    -- HUD: score, the orange pegs still to clear with the multiplier, and the stars left
    local hud = Games.Hud(play, { { "SCORE", "score", "LEFT" }, { "STARS", "stars", "RIGHT" } })
    hud:SetPoint("TOPLEFT", 24, -5)
    hud:SetSize(W, 44)
    f.hud = hud
    f.stars = {}
    for i = 1, STAR_SLOTS do
        local t = hud:CreateTexture(nil, "ARTWORK")
        t:SetTexture(TEX .. "ui-star-32", nil, nil, "TRILINEAR")
        t:SetSize(16, 16)
        -- the first star sits at the right-hand end, so the row empties towards it
        t:SetPoint("BOTTOMRIGHT", hud, "BOTTOMRIGHT", -12 - (i - 1) * 15, 6)
        f.stars[i] = t
    end
    f.starsMore = Kit.Text(hud, 13, { 1, 0.86, 0.36 }, "RIGHT")
    f.starsMore:SetPoint("BOTTOMRIGHT", hud, "BOTTOMRIGHT", -14 - STAR_SLOTS * 15, 7)
    -- the orange pegs: how many are left in words, the score multiplier, and one block per peg
    f.pips = {}
    local pipW, pipH = 5, 11
    local startX = 128
    local barW = ORANGES * (pipW + 2) - 2
    f.pegText = Kit.Text(hud, 12, { 1, 0.84, 0.58 }, "LEFT")
    f.pegText:SetPoint("TOPLEFT", hud, "TOPLEFT", startX, -6)
    f.multText = Kit.Text(hud, 14, C.white, "RIGHT")
    f.multText:SetPoint("TOPRIGHT", hud, "TOPLEFT", startX + barW, -5)
    for i = 1, ORANGES do
        local t = hud:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(1, 1, 1, 1)
        t:SetSize(pipW, pipH)
        t:SetPoint("TOPLEFT", startX + (i - 1) * (pipW + 2), -25)
        f.pips[i] = t
    end
    -- small marks on the row show where the multiplier rises
    f.ticks = {}
    f.pipStart, f.pipW = startX, pipW
    for i = 1, 4 do
        local tick = hud:CreateTexture(nil, "ARTWORK", nil, 2)
        tick:SetColorTexture(1, 0.9, 0.6, 0.9)
        tick:SetSize(2, pipH + 4)
        f.ticks[i] = tick
    end

    -- the playfield: a clipping frame, with the world inside so it can zoom
    local field = CreateFrame("Frame", nil, play)
    field:SetSize(W, H)
    field:SetPoint("TOPLEFT", 24, -54)
    if field.SetClipsChildren then field:SetClipsChildren(true) end
    f.field = field
    local bg = field:CreateTexture(nil, "BACKGROUND", nil, -6)
    bg:SetAllPoints()
    bg:SetTexture(MEDIA .. "sf-bg")
    -- the sky is painted dark and quiet already; a thin shade keeps it behind the pegs
    local shade = field:CreateTexture(nil, "BACKGROUND", nil, -5)
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, 0.12)
    local edge = CreateFrame("Frame", nil, play)
    edge:SetPoint("TOPLEFT", field, -1, 1) edge:SetPoint("BOTTOMRIGHT", field, 1, -1)
    edge:SetFrameLevel(field:GetFrameLevel() + 40)
    Kit.Edge(edge, { 0.40, 0.50, 0.90 }, 0.9)
    world = CreateFrame("Frame", nil, field)
    world:SetSize(W, H)
    world:SetPoint("TOPLEFT")
    f.world = world
    f.balls = {}
    local lglow = world:CreateTexture(nil, "ARTWORK", nil, 0)
    lglow:SetTexture(MEDIA .. "sf-glow")
    lglow:SetBlendMode("ADD")
    lglow:SetSize(120, 120)
    lglow:SetVertexColor(0.5, 0.6, 1, 0.45)
    place(lglow, LAUNCH_X, LAUNCH_Y - 4)
    local compass = world:CreateTexture(nil, "ARTWORK", nil, 0)
    compass:SetTexture(MEDIA .. "su-rune", nil, nil, "TRILINEAR")
    compass:SetBlendMode("ADD")
    compass:SetSize(104,104)
    compass:SetVertexColor(.55,.68,1,.46)
    place(compass, LAUNCH_X, LAUNCH_Y - 22)
    f.launcher = world:CreateTexture(nil, "OVERLAY", nil, 3)
    f.launcher:SetTexture(MEDIA .. "sf-launcher")
    f.launcher:SetSize(32, 64)
    f.bucketGlow = world:CreateTexture(nil, "ARTWORK", nil, 4)
    f.bucketGlow:SetTexture(MEDIA .. "sf-glow")
    f.bucketGlow:SetBlendMode("ADD")
    f.bucketGlow:SetSize(BUCKET_W * 1.5, 46)
    f.bucketGlow:SetVertexColor(0.45, 0.75, 1, 1)
    f.bucketGlow:SetAlpha(0.35)
    f.bucket = world:CreateTexture(nil, "ARTWORK", nil, 5)
    f.bucket:SetTexture(MEDIA .. "sf-bucket")
    f.bucket:SetSize(BUCKET_W, BUCKET_W / 2)
    f.bucket:SetVertexColor(0.65, 0.85, 1)
    f.rims = {}
    for i = 1, 2 do
        local t = world:CreateTexture(nil, "ARTWORK", nil, 6)
        t:SetTexture(MEDIA .. "arc-spark", nil, nil, "TRILINEAR")
        t:SetSize(18,18)
        t:SetBlendMode("ADD")
        t:SetVertexColor(.46,.84,1,.89)
        t:SetPoint("CENTER", f.bucket, "CENTER", (i == 1 and -1 or 1) * (BUCKET_W / 2 - 4), 10)
        f.rims[i] = t
    end
    f.ring = world:CreateTexture(nil, "OVERLAY", nil, 6)
    f.ring:SetTexture(MEDIA .. "sf-ring")
    f.ring:SetBlendMode("ADD")
    f.ring:SetVertexColor(1, 0.55, 0.3)
    f.ring:Hide()
    f.focus = world:CreateTexture(nil, "ARTWORK", nil, 5)
    f.focus:SetTexture(MEDIA .. "arc-pulse",nil,nil,"TRILINEAR")
    f.focus:SetSize(29,29)
    f.focus:SetVertexColor(.66,.95,1,.92)
    f.focus:Hide()
    f.guideHalo = world:CreateTexture(nil, "OVERLAY", nil, 1)
    f.guideHalo:SetTexture(MEDIA .. "sf-aim",nil,nil,"TRILINEAR")
    f.guideHalo:SetBlendMode("ADD")
    f.guideHalo:SetSize(30, 30)
    f.guideHalo:SetVertexColor(1, 0.9, 0.55, 0.85)
    f.guideHalo:Hide()
    f.rebound = {}
    for i = 1, 3 do
        local t = world:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexture(TEX .. "ui-disc")
        t:SetBlendMode("ADD")
        t:SetSize(7-i, 7-i)
        t:SetVertexColor(.32,1,.76,1-i*.17)
        t:Hide()
        f.rebound[i] = t
    end
    -- finale buckets along the bottom
    local row = CreateFrame("Frame", nil, field)
    row:SetPoint("BOTTOMLEFT") row:SetPoint("BOTTOMRIGHT")
    row:SetHeight(34)
    row:SetFrameLevel(world:GetFrameLevel() + 5)
    f.feverCells = {}
    for i, pts in ipairs(FEVER) do
        local c = CreateFrame("Frame", nil, row)
        c:SetSize(W / 5 - 4, 30)
        c:SetPoint("BOTTOMLEFT", (i - 1) * W / 5 + 2, 2)
        local plate = c:CreateTexture(nil, "BACKGROUND")
        plate:SetAllPoints()
        plate:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.88)
        c.fill = c:CreateTexture(nil, "BORDER")
        c.fill:SetAllPoints()
        local hue = ({ { 0.3, 0.6, 1 }, { 0.6, 0.4, 1 }, { 1, 0.75, 0.2 }, { 0.6, 0.4, 1 }, { 0.3, 0.6, 1 } })[i]
        c.fill:SetColorTexture(hue[1], hue[2], hue[3], 1)
        c.fill:SetAlpha(0.25)
        Kit.Edge(c, hue, 0.9)
        local t = Kit.Text(c, "small", C.white, "CENTER")
        t:SetPoint("CENTER")
        t:SetText(commas(pts))
        f.feverCells[i] = c
    end
    row:Hide()
    f.feverRow = row
    f.sweep, f.sweepSegs = buildSweep(field, world:GetFrameLevel() + 20)
    -- big words, each on its own dark plate
    local fx = CreateFrame("Frame", nil, field)
    fx:SetAllPoints()
    fx:SetFrameLevel(world:GetFrameLevel() + 30)
    local function plated(box, h)
        local t = box:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints()
        t:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.86)
        box:SetHeight(h)
    end
    f.feverBox = CreateFrame("Frame", nil, fx)
    f.feverBox:SetWidth(330)
    plated(f.feverBox, 52)
    f.feverBox:SetPoint("CENTER", 0, 60)
    f.feverWord = Kit.Text(f.feverBox, 30, C.white, "CENTER")
    f.feverWord:SetPoint("CENTER")
    f.feverWord:SetText("STARSTORM!")
    f.feverBox:Hide()
    f.bannerBox = CreateFrame("Frame", nil, fx)
    f.bannerBox:SetWidth(260)
    plated(f.bannerBox, 32)
    f.bannerBox:SetPoint("CENTER", field, "TOP", 0, -(BOTTOM + 34))
    for _,side in ipairs({"LEFT","RIGHT"}) do
        local t = f.bannerBox:CreateTexture(nil, "BORDER")
        t:SetTexture(MEDIA .. "arc-spark",nil,nil,"TRILINEAR")
        t:SetSize(23,23)
        t:SetPoint("CENTER", f.bannerBox, side)
        t:SetVertexColor(.67,.81,1,.91)
        t:SetBlendMode("ADD")
    end
    local light = f.bannerBox:CreateTexture(nil, "BORDER")
    light:SetTexture(MEDIA .. "arc-sheen",nil,nil,"TRILINEAR")
    light:SetPoint("BOTTOMLEFT",0,-4)
    light:SetPoint("BOTTOMRIGHT",0,-4)
    light:SetHeight(11)
    light:SetVertexColor(.43,.57,1)
    light:SetBlendMode("ADD")
    f.banner = Kit.Text(f.bannerBox, 16, { 0.85, 0.9, 1 }, "CENTER")
    f.banner:SetPoint("CENTER")
    f.bannerBox:Hide()

    field:EnableMouse(true)
    field:EnableMouseWheel(true)
    field:SetScript("OnMouseWheel", function(_, delta)
        local g = game
        if not g or g.state ~= "aim" or f.paused or delta == 0 then return end
        hover = true
        updateAim(g, 0, true)
        g.trimX, g.trimY = cursorWorld()
        g.aimA = max(.12, min(math.pi - .12, g.aimA + delta * .0025))
        g.guideDirty = true
        updateAim(g, 0)
        wake()
    end)
    field:SetScript("OnMouseDown", function(_, button)
        if not game or f.paused or game.state ~= "aim" then return end
        if button == "RightButton" and game.lastAngle then
            hover = true
            game.trimX, game.trimY = cursorWorld()
            game.aimA, game.guideDirty = game.lastAngle, true
            updateAim(game, 0)
            Games.Pop(f.guideHalo, 1.65, .25)
            Games.Glint(f.launcher, "sky", 42)
            wake()
        elseif button == "LeftButton" then
            hover = true
            updateAim(game, 0, true)
            fire()
        end
    end)
    -- the launcher follows the mouse only while it is over the field; away from it the window rests
    field:SetScript("OnEnter", function()
        hover = true
        if game and game.state == "aim" and f.bannerAge then f.bannerAge = nil; f.bannerBox:Hide() end
        wake()
    end)
    field:SetScript("OnLeave", function() hover = false end)

    f.card = Games.ResultCard(field)

    -- footer, on its own dark plate: where you are, what the green pegs do, and the two buttons
    local foot = CreateFrame("Frame", nil, play)
    foot:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -6)
    foot:SetPoint("TOPRIGHT", field, "BOTTOMRIGHT", 0, -6)
    foot:SetHeight(42)
    local footPlate = foot:CreateTexture(nil, "BACKGROUND")
    footPlate:SetAllPoints()
    footPlate:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.85)
    local restart = Kit.Button(foot, "Restart", 76, 24, function() if game then newGame(game.mode, game.level) end end)
    restart:SetPoint("RIGHT", -9, 0)
    f.levels = Kit.Button(foot, Addon.TrAs("Levels", "stage"), 70, 24, function(self) levelMenu(self) end)
    f.levels:SetPoint("RIGHT", restart, "LEFT", -6, 0)
    f.sub = Kit.Text(foot, 12, C.white, "LEFT")
    f.sub:SetPoint("TOPLEFT", 12, -7)
    f.sub:SetPoint("RIGHT", f.levels, "LEFT", -10, 0)
    f.shotBar = foot:CreateTexture(nil,"ARTWORK")
    f.shotBar:SetHeight(2)
    f.shotBar:SetPoint("BOTTOMLEFT", 12, 1)
    f.shotBar:SetColorTexture(1,.73,.28,.92)
    f.shotBar:Hide()
    f.powerText = Kit.Text(foot, 12, SOFT, "LEFT")
    f.powerText:SetPoint("BOTTOMLEFT", 12, 7)
    f.powerText:SetPoint("RIGHT", f.levels, "LEFT", -10, 0)
    if f.sub.SetWordWrap then f.sub:SetWordWrap(false) f.powerText:SetWordWrap(false) end

    -- the loop belongs to the play page, so it also stops when the leaderboard tab is showing
    loop = Games.Loop(play, step)
    SF.loop = loop
    Games.Pausable(f, {
        running = function() return game ~= nil and not game.over end,
        cover = field,
        countdown = 0,
        loop = loop,
        onResume = function()
            if field.IsMouseOver and field:IsMouseOver() then hover = true end
            wake()
        end,
    })
    -- While you are only aiming nothing moves, so closing the window or a fight starting has
    -- nothing to pause; the pause button and P still work then.
    local basePause = f.Pause
    function f:Pause(why)
        why = why or "manual"
        if why ~= "manual" and game and game.state == "aim" then return false end
        local did = basePause(self, why)
        local veil = self.pausable.veil
        if veil and not veil.starfall then
            veil.starfall = true
            -- the veil belongs to the field: keep it off the leaderboard tab
            veil:HookScript("OnShow", function(v) if f.tabs.current == "board" then v:Hide() end end)
            if f.tabs.current == "board" then veil:Hide() end
        end
        return did
    end
    Games.HeaderTools(f, {
        help = HELP,
        -- turning the sound on plays a note straight away, so you can hear that it works
        sound = { On = SF.SoundsOn, Set = function(on) SF.SetSounds(on) if on then snd("sf-note8") end end },
        pause = true,
        -- there is always a board on the table here, so ending one sets the same board up fresh
        -- (what Restart does). The board that was ended is not scored.
        endGame = {
            active = function()
                local g = game
                return g ~= nil and not g.over and f.tabs ~= nil and f.tabs.current ~= "board"
                    and (g.state ~= "aim" or g.balls < BALLS or g.score > 0)
            end,
            finish = function() newGame(game.mode, game.level) end,
            ask = "End this game? It won't be scored.",
            tip = "Stop this board and set it up fresh. It won't be scored.",
        },
    })

    buildBoard(board)
    f.tabs = Kit.Tabs(f, { { "adventure", "Adventure" }, { "daily", "Daily board" }, { "board", "Guild leaderboard" } }, function(k)
        play:SetShown(k ~= "board")
        board:SetShown(k == "board")
        f.levels:SetShown(k == "adventure")
        local veil = f.pausable.veil
        if veil then veil:SetShown(f.paused and k ~= "board") end
        if k == "board" then refreshBoard()
        elseif k == "daily" then if not (game and game.mode == "daily" and not game.over and game.day == today()) then newGame("daily") end
        else if not (game and game.mode == "adventure" and not game.over) then newGame("adventure", store().unlocked) end end
        if k ~= "board" then wake() end
    end)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -70) rule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)
    -- coming back to the window: carry on anything that was still settling, and pick the mouse up again
    f:HookScript("OnShow", function()
        hover = field.IsMouseOver and field:IsMouseOver() and true or false
        if game and game.mode == "daily" and game.day ~= today() and game.state == "aim" and f.tabs.current == "daily" then
            newGame("daily")
        elseif game then game.guideDirty = game.state == "aim" or nil end
        wake()
    end)
    f:HookScript("OnHide", function() hover = false end)
    Games.Window(f, "starfall")
    f.tabs:Select("adventure")
    return f
end

-- SF.Open("daily") shows the window on that tab; SF.Toggle() opens or closes it
function SF.Open(tab)
    if not win then build() end
    if not win:IsShown() then win:Show() end
    if tab and win.tabs.current ~= tab then win.tabs:Select(tab) end
end
function SF.Toggle()
    if win and win:IsShown() then win:Hide() return end
    SF.Open()
end

local function drawTile(t)
    if t.starfallArt then return end
    local icon = t:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\Spell_Arcane_Starfire")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetSize(28, 28)
    icon:SetPoint("CENTER")
    t.starfallArt = true
end
Games.Register({
    key = "starfall", name = "Starfall", category = "arcade", order = 20, players = "1",
    desc = "Aim the falling star and light every orange peg.",
    slash = { "starfall", "pegs", "peg" },
    icon = "Interface\\Icons\\Spell_Arcane_Starfire", draw = drawTile, cover = "cover-starfall", theme = "starfall",
    open = function() SF.Toggle() end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        local s = store()
        local best = 0
        for _, v in pairs(s.best) do if v > best then best = v end end
        if best > 0 then return { stat = "Best " .. commas(best) } end
        return { stat = Addon.Tr("Level %d of %d"):format(s.unlocked, #LEVELS) }
    end,
})
-- the same game, opened straight on today's board
Games.Register({
    key = "starfall-daily", name = "Starfall Daily", category = "daily", order = 60, players = "1",
    desc = "One board a day, the same for everyone. Beat your guild.",
    slash = { "stardaily", "starfalldaily" },
    icon = "Interface\\Icons\\Spell_Arcane_Starfire", draw = drawTile, cover = "cover-starfall", theme = "starfall",
    open = function()
        if win and win:IsShown() and win.tabs.current == "daily" then win:Hide() return end
        SF.Open("daily")
    end,
    isOpen = function() return win ~= nil and win:IsShown() and win.tabs.current == "daily" end,
    status = function()
        local s = store()
        if (s.dailyBest or 0) > 0 then return { stat = "Today " .. commas(s.dailyBest), badge = "done" } end
        return { stat = "Next in " .. nextIn(), badge = "new" }
    end,
})

-- test hooks
function SF._state() return game end
function SF._step(dt) step(min(dt or 0, 0.05)) end
function SF._aim(a) if game then game.aimA = a game.lastGuideA = a end end
function SF._hover(on) hover = on and true or false if hover then wake() end end
function SF._busy() return busy end
function SF._guide() return gN / 2, gFirst, guideDots end
