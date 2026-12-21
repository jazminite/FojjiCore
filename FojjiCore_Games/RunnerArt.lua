local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local RN = Games.Runner
if not (RN and RN.Sim) then return end

-- Stormwind Run: the pictures. The world is painted: every stage has its own sky, ground, walls and
-- a sheet of things to run into, all in the media folder as kr-*.tga. This file says where on
-- those sheets each thing is and how big it stands in the world.
-- A picture is a list of parts, drawn back to front on one small frame; the frame is then scaled
-- as it comes closer.
--   pic(file, x, y, w, h [, r, g, b, a [, add]])     a texture, tinted; add = true makes it glow
--   rect(x, y, w, h, r, g, b [, a [, r2, g2, b2]])   a plain box; with a second colour it shades upwards
-- x is measured from the middle of the lane and y up from the ground, at full size.
-- A stage (Art.Stages) is everything that makes one stretch of the run its own place.
-- Each kr-set-*.tga sheet is 512 x 512 and laid out the same way:
--   top half:    the thing to roll under | the thing to go round | two low things over the wagon's end and a small prop
--   bottom half: three tall props
local Art = {}
RN.Art = Art

local min, max = math.min, math.max
local MEDIA = Games.Media
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local GLOW, DISC, FLOOR = UI .. "glow-soft", UI .. "badge-disc", UI .. "stage-floor"
local ROCK, FLAME, RING = MEDIA .. "wy-rock", MEDIA .. "dw-flame", MEDIA .. "wy-ring"
Art.GLOW, Art.DISC, Art.FLOOR, Art.ROCK, Art.FLAME, Art.RING = GLOW, DISC, FLOOR, ROCK, FLAME, RING
Art.SHADE = UI .. "node-shadow"
Art.VIGNETTE = MEDIA .. "sb-vignette"

-- A picture that moves must be free to sit between two pixels, or it shudders as it goes.
function Art.Loose(t)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
    if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
    return t
end

local function rect(x, y, w, h, r, g, b, a, r2, g2, b2)
    return { x = x, y = y, w = w, h = h, c = { r, g, b, a or 1 }, top = r2 and { r2, g2, b2, a or 1 } or nil }
end
local function pic(file, x, y, w, h, r, g, b, a, add)
    return { file = file, x = x, y = y, w = w, h = h, c = { r or 1, g or 1, b or 1, a or 1 }, add = add }
end
-- the soft oval only fills the middle band of its file
local OVAL = { 0.05, 0.95, 0.34, 0.66 }
local function oval(x, y, w, h, r, g, b, a, add)
    local p = pic(FLOOR, x, y, w, h, r, g, b, a, add)
    p.tc = OVAL
    return p
end
Art.OVAL = OVAL
Art.rect, Art.pic, Art.oval = rect, pic, oval

-- Shades a texture from one colour (bottom or left) to another. False if this client can't.
local WHITE
function Art.Grad(tex, orient, a, b)
    if not (tex.SetGradient and CreateColor) then return false end
    a.mix = a.mix or CreateColor(a[1], a[2], a[3], a[4] or 1)
    b.mix = b.mix or CreateColor(b[1], b[2], b[3], b[4] or 1)
    local ok = pcall(tex.SetGradient, tex, orient, a.mix, b.mix)
    if ok then tex.rnGrad = true end
    return ok
end
local function plain(tex)
    if tex.rnGrad then
        tex.rnGrad = nil
        WHITE = WHITE or CreateColor(1, 1, 1, 1)
        pcall(tex.SetGradient, tex, "VERTICAL", WHITE, WHITE)
    end
end

-- Puts a picture on a frame. The frame keeps its textures and reuses them for the next picture.
function Art.Dress(f, tpl)
    local parts = f.parts
    if not parts then
        parts = {}
        f.parts = parts
    end
    local n = min(#tpl, 16)
    for i = 1, n do
        local p, t = tpl[i], parts[i]
        if not t then
            t = Art.Loose(f:CreateTexture(nil, "ARTWORK", nil, i - 9))
            parts[i] = t
        end
        local c = p.c
        t:ClearAllPoints()
        t:SetPoint("BOTTOM", f, "BOTTOM", p.x, p.y)
        t:SetSize(p.w, p.h)
        if p.file then
            plain(t)
            t:SetTexture(p.file)
            if p.tc then t:SetTexCoord(p.tc[1], p.tc[2], p.tc[3], p.tc[4]) else t:SetTexCoord(0, 1, 0, 1) end
            t:SetVertexColor(c[1], c[2], c[3], c[4])
        else
            t:SetColorTexture(1, 1, 1, 1)
            t:SetTexCoord(0, 1, 0, 1)
            if not (p.top and Art.Grad(t, "VERTICAL", c, p.top)) then
                plain(t)
                t:SetVertexColor(c[1], c[2], c[3], c[4])
            end
        end
        t:SetBlendMode(p.add and "ADD" or "BLEND")
        if t.SetRotation then t:SetRotation(p.rot or 0) end
        t:Show()
    end
    for i = n + 1, #parts do parts[i]:Hide() end
    if tpl.spins == nil then
        -- which parts turn, worked out the first time the picture is used
        local list
        for i = 1, n do
            if tpl[i].spin then
                list = list or {}
                list[#list + 1] = i
            end
        end
        tpl.spins = list or false
    end
    f.tpl, f.tilted = tpl, nil
    return f
end


-- ---------------------------------------------------------------- shared pieces
local LANE_W, WALL_X, TOP = 128, 330, 430
Art.LANE_W, Art.WALL_X, Art.TOP = LANE_W, WALL_X, TOP
Art.ITEMS = MEDIA .. "kr-items"
Art.SAPPHIRE = MEDIA .. "kr-sapphire"
Art.HERO, Art.CLOAK, Art.CHASER = MEDIA .. "kr-hero", MEDIA .. "kr-hero-cloak", MEDIA .. "kr-chaser"
Art.WAGONS, Art.CARTOP, Art.CARSIDE = MEDIA .. "kr-wagons", MEDIA .. "kr-cartop", MEDIA .. "kr-carside"
Art.RAMP = MEDIA .. "kr-ramp"
Art.DECO = MEDIA .. "kr-deco"

-- a cell of the little sheet of coins, pickups and puffs (8 across, 2 down)
function Art.ItemCell(tex, c, r)
    tex:SetTexture(Art.ITEMS)
    tex:SetTexCoord(c / 8 + 0.002, (c + 1) / 8 - 0.002, r / 2 + 0.008, (r + 1) / 2 - 0.008)
end

-- one thing off a stage's sheet: where its cell is (in pixels) and how big it stands
local function cut(file, cx, cy, cw, ch, w, h, y)
    local p = pic(file, 0, y or -8, w or cw, h or ch)
    p.tc = { (cx + 0.5) / 512, (cx + cw - 0.5) / 512, (cy + 0.5) / 512, (cy + ch - 0.5) / 512 }
    return p
end
local function set(key, fullH)
    local f = MEDIA .. "kr-set-" .. key
    return f, {
        high1 = { cut(f, 0, 0, 128, 256) },
        full1 = { cut(f, 128, 0, 128, 256, 128, fullH or 256) },
        low1 = { cut(f, 256, 0, 128, 128) },
        low2 = { cut(f, 384, 0, 128, 128) },
    }, { cut(f, 256, 128, 128, 128) }, {
        { cut(f, 384, 128, 128, 128) },
        { cut(f, 0, 256, 128, 256) },
        { cut(f, 128, 256, 128, 256) },
        { cut(f, 256, 256, 128, 256) },
    }
end
local function stage(t, fullH)
    local file, obs, front, props = set(t.key, fullH)
    obs.high2, obs.full2 = obs.high1, obs.full1
    t.sheet, t.obs, t.props = file, obs, props
    t.wagon.front = front
    t.sky = MEDIA .. "kr-sky-" .. t.key
    -- the ground three times over: sharp for underfoot, and two softer ones for further off
    t.ground = MEDIA .. "kr-ground-" .. t.key
    t.groundMid, t.groundFar = t.ground .. "-m", t.ground .. "-f"
    if t.roof then t.roofFar = t.roof .. "-f" end
    if t.sea then t.seaFar = t.sea .. "-f" end
    return t
end

-- sky and ground are textures. wall.file is a sheet of n house fronts, each painted as it looks
-- standing along the street (near end on the left, at full height); wall.ends has the end wall of
-- each, seen square on with the street to its left; wall.h is how tall they stand.
-- keep and city are painted on glass and stand between the sky and the street. wagon.tile is
-- which column of kr-wagons.tga its top and side come from, chaser which row of kr-chaser.tga.
Art.Stages = {
    -- a bright day in the Trade District
    stage({
        key = "sw", name = "Stormwind", banner = { 0.62, 0.80, 1.00 },
        skyTop = { 0.16, 0.38, 0.80 }, haze = { 0.84, 0.92, 1.00 }, hazeA = 0.80,
        wall = { file = MEDIA .. "kr-bld-sw", ends = MEDIA .. "kr-end-sw", n = 8, h = 340 }, bunting = true, keep = MEDIA .. "kr-keep", city = MEDIA .. "kr-city",
        dust = { 1.00, 1.00, 0.92 }, rise = 0, spark = { 1.00, 0.92, 0.70 },
        wagon = { tile = 0, ramp = { 0.66, 0.46, 0.25 } }, chaser = 0,
        propOrder = { 2, false, 1, 4, false, 3, 2, 1, false, 4, 3, false, 2, 4, false, 1 },
    }),
    stage({
        key = "ew", name = "Elwynn Forest", banner = { 0.78, 0.97, 0.56 },
        skyTop = { 0.09, 0.47, 0.71 }, haze = { 0.91, 0.74, 0.48 }, hazeA = 0.68,
        dust = { 1.00, 0.95, 0.64 }, rise = -22, spark = { 1.00, 0.92, 0.70 },
        wagon = { tile = 0, ramp = { 0.60, 0.43, 0.23 } }, chaser = 0,
        propOrder = { 4, 2, 3, 1, 4, 3, 2, 1, 4, 2, 4, 3, 2, 1, 4, 3 },
    }),
    -- timber, lanterns and ore carts under a low roof
    stage({
        key = "dm", name = "The Deadmines", banner = { 1.00, 0.78, 0.40 },
        skyTop = { 0.03, 0.022, 0.02 }, haze = { 0.02, 0.014, 0.012 }, hazeA = 0.95,
        wall = { file = MEDIA .. "kr-bld-dm", ends = MEDIA .. "kr-end-dm", n = 4, h = TOP }, roof = MEDIA .. "kr-roof-dm",
        dust = { 1.00, 0.86, 0.62 }, rise = 0, spark = { 1.00, 0.80, 0.40 },
        wagon = { tile = 1, ramp = { 0.56, 0.37, 0.19 } }, chaser = 1,
        propOrder = { false, 3, false, 1, 2, false, 4, false, 2, false, 1, false, 3, 1, 4, false },
    }),
    stage({
        key = "ws", name = "Winterspring", banner = { 0.63, 0.90, 1.00 },
        skyTop = { 0.09, 0.13, 0.31 }, haze = { 0.62, 0.78, 0.98 }, hazeA = 0.84,
        dust = { 0.86, 0.95, 1.00 }, rise = -69, spark = { 0.64, 0.90, 1.00 },
        wagon = { tile = 1, ramp = { 0.41, 0.42, 0.51 } }, chaser = 1,
        propOrder = { 2, 4, 1, 2, 4, 3, 1, 3, 4, 3, 1, 2, 4, 3, 2, 1 },
    }),
    -- a boardwalk over the sea at sunset
    stage({
        key = "bb", name = "Booty Bay", banner = { 1.00, 0.72, 0.46 },
        skyTop = { 0.13, 0.12, 0.36 }, haze = { 1.00, 0.74, 0.48 }, hazeA = 0.75,
        deck = { half = 238 }, sea = MEDIA .. "kr-sea",
        dust = { 1.00, 0.92, 0.80 }, rise = 20, spark = { 1.00, 0.90, 0.70 },
        wagon = { tile = 2, ramp = { 0.62, 0.44, 0.26 } }, chaser = 2,
        propOrder = { 1, 2, 1, 4, 1, 3, 1, 2, 1, 4, 1, 3, 1, 2, 1, 3 },
    }),
    stage({
        key = "av", name = "Ashenvale", banner = { 0.88, 0.71, 1.00 },
        skyTop = { 0.05, 0.06, 0.21 }, haze = { 0.49, 0.31, 0.64 }, hazeA = 0.68,
        dust = { 0.73, 0.65, 1.00 }, rise = 25, spark = { 0.75, 0.49, 1.00 },
        wagon = { tile = 2, ramp = { 0.45, 0.34, 0.55 } }, chaser = 2,
        propOrder = { 2, 3, 1, 2, 4, 3, 2, 4, 2, 4, 1, 3, 4, 2, 1, 3 },
    }),
    -- black stone and running lava
    stage({
        key = "br", name = "Blackrock Depths", banner = { 1.00, 0.50, 0.25 },
        skyTop = { 0.03, 0.015, 0.015 }, haze = { 0.85, 0.28, 0.05 }, hazeA = 0.60,
        wall = { file = MEDIA .. "kr-bld-br", ends = MEDIA .. "kr-end-br", n = 4, h = TOP }, roof = MEDIA .. "kr-roof-br",
        dust = { 1.00, 0.55, 0.20 }, rise = 70, spark = { 1.00, 0.60, 0.20 },
        wagon = { tile = 3, ramp = { 0.30, 0.25, 0.25 } }, chaser = 3,
        propOrder = { 2, false, 3, false, 4, 1, false, 2, false, 3, false, 4, 1, false, 3, 2 },
    }, 440),
}

-- the gate between two stages: a dark way through a stone arch
do
    local g = pic(MEDIA .. "kr-gate", 0, 0, 2 * WALL_X + 96, 560)
    Art.Gate = { g }
end
