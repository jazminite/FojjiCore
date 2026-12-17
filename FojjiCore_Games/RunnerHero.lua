local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local RN = Games.Runner
if not (RN and RN.Art) then return end
local Art = RN.Art

-- Stormwind Run: the runner and the one chasing them. Both are painted sprite sheets of 128 pixel
-- cells, seen from behind. The runner's sheet (kr-hero.tga, four across) is:
--   0-7 the stride, 8 jumping, 9 falling, 10 rolled up, 11 stumbling, 12 standing, 13-14 a wing
-- kr-hero-cloak.tga has the hood and cloak for the same cells in grey, tinted to your class colour.
-- kr-chaser.tga has four strides for each of the four chasers, one to a row.
--   local h = Hero.New(parent, r, g, b)      Hero.Pose(h) reads h.mode ("idle" "run" "air" "roll" "fly"
--                                            "reel"), h.phase, h.lean, h.rise, h.squash, h.spin, h.flap
--   local c = Hero.NewChaser(parent)         Hero.PoseChaser(c, row, phase)
local Hero = {}
RN.Hero = Hero

local sin, cos, floor, pi = math.sin, math.cos, math.floor, math.pi
local SIZE = 122          -- how big a cell is drawn
local FOOT = 10 * SIZE / 128

Hero.SIZE, Hero.FOOT = SIZE, FOOT

local function cell(t, i)
    local c, r = i % 4, floor(i / 4)
    t:SetTexCoord(c / 4 + 0.001, (c + 1) / 4 - 0.001, r / 4 + 0.001, (r + 1) / 4 - 0.001)
end

Hero.Cell = cell

function Hero.New(parent, r, g, b)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(2, 2)
    local h = { frame = f, mode = "idle", phase = 0, lean = 0, rise = 0, squash = 0, spin = 0, flap = 0 }
    h.wingL = f:CreateTexture(nil, "ARTWORK", nil, 0)
    h.wingR = f:CreateTexture(nil, "ARTWORK", nil, 0)
    h.base = f:CreateTexture(nil, "ARTWORK", nil, 1)
    h.cloak = f:CreateTexture(nil, "ARTWORK", nil, 2)
    h.base:SetTexture(Art.HERO)
    h.cloak:SetTexture(Art.CLOAK)
    h.cloak:SetVertexColor(r, g, b)
    Art.Loose(h.base)
    Art.Loose(h.cloak)
    for _, w in ipairs({ h.wingL, h.wingR }) do
        w:SetTexture(Art.HERO)
        w:SetSize(SIZE, SIZE)
        w:Hide()
    end
    h.wingL:SetPoint("BOTTOMRIGHT", f, "BOTTOM", 8, 22)
    h.wingR:SetPoint("BOTTOMLEFT", f, "BOTTOM", -8, 22)
    h.canTurn = h.base.SetRotation ~= nil
    return h
end

function Hero.Pose(h)
    local mode = h.mode
    local i
    if mode == "run" then
        i = floor(h.phase / (2 * pi) * 8) % 8
    elseif mode == "air" or mode == "fly" then
        i = h.rise > 0 and 8 or 9
    elseif mode == "roll" then
        i = 10
    elseif mode == "reel" then
        i = 11
    else
        i = 12
    end
    local base, cloak = h.base, h.cloak
    local rolling = mode == "roll"
    if h.cell ~= i then
        h.cell = i
        if rolling then
            -- only the ball itself, so that it can spin about its own middle
            local l, r, t, b = 0.5 + 30 / 512, 0.5 + 98 / 512, 0.5 + 60 / 512, 0.5 + 126 / 512
            base:SetTexCoord(l, r, t, b)
            cloak:SetTexCoord(l, r, t, b)
        else
            cell(base, i)
            cell(cloak, i)
        end
    end
    local lean = h.lean
    if rolling then
        local s = SIZE * 68 / 128
        base:SetSize(s, s)
        cloak:SetSize(s, s)
        base:SetPoint("CENTER", h.frame, "BOTTOM", 0, 24)
        cloak:SetPoint("CENTER", h.frame, "BOTTOM", 0, 24)
        lean = h.spin
    else
        -- a landing squashes the figure for a moment and a leap draws it out; a lean swings it about its feet
        local q = h.squash
        local w, hh = SIZE * (1 + 0.14 * q), SIZE * (1 - 0.16 * q)
        base:SetSize(w, hh)
        cloak:SetSize(w, hh)
        local x, y = -sin(lean) * 52, hh / 2 - FOOT * (1 - 0.16 * q) - (1 - cos(lean)) * 52
        base:SetPoint("CENTER", h.frame, "BOTTOM", x, y)
        cloak:SetPoint("CENTER", h.frame, "BOTTOM", x, y)
    end
    if h.canTurn and h.turned ~= lean then
        h.turned = lean
        base:SetRotation(lean)
        cloak:SetRotation(lean)
    end
    local flying = mode == "fly"
    if h.winged ~= flying then
        h.winged = flying
        h.wingL:SetShown(flying)
        h.wingR:SetShown(flying)
    end
    if flying then
        local w = sin(h.flap) > 0 and 13 or 14
        if h.wing ~= w then
            h.wing = w
            cell(h.wingL, w)
            local c, r = w % 4, floor(w / 4)
            h.wingR:SetTexCoord((c + 1) / 4 - 0.001, c / 4 + 0.001, r / 4 + 0.001, (r + 1) / 4 - 0.001)
        end
    end
end

function Hero.NewChaser(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(2, 2)
    local c = { frame = f }
    c.tex = f:CreateTexture(nil, "ARTWORK")
    c.tex:SetTexture(Art.CHASER)
    Art.Loose(c.tex)
    c.tex:SetSize(SIZE, SIZE)
    c.tex:SetPoint("BOTTOM", f, "BOTTOM", 0, -FOOT)
    return c
end
function Hero.PoseChaser(c, row, phase)
    local i = row * 4 + floor(phase / (2 * pi) * 4) % 4
    if c.cell ~= i then
        c.cell = i
        cell(c.tex, i)
    end
end
