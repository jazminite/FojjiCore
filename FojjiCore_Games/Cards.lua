local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games

-- Playing cards drawn texel for pixel.
-- The big card art is 288x400 a card. Squeezed onto a card about 66 wide it is shrunk more than
-- four times by the game client, which only blends neighbouring texels: edges turn jagged and
-- the small print wobbles. So the same art is also kept ready-shrunk at a ladder of sizes
-- (media/cards-w<width>.tga), and a card is drawn from the sheet nearest to its size on screen,
-- at exactly that sheet's size: one texel per screen pixel, at any UI scale.
--
--   local fit = Games.Cards.Fit(frame, 66)     the sheet for cards about 66 wide inside `frame`
--   fit.w, fit.h                               the size to give the card's texture
--   fit.unit                                   one screen pixel, in the frame's units
--   Games.Cards.Set(texture, fit, i)           card i: 1-13 hearts, 14-26 diamonds, 27-39 spades, 40-52 clubs, 53 the back
--   Games.Cards.Snap(fit, v)                   v moved to the nearest whole screen pixel
local Cards = {}
Games.Cards = Cards

local floor, abs = math.floor, math.abs
local MEDIA = Games.Media or "Interface\\AddOns\\FojjiCore_Games\\media\\"
local BIG = "Interface\\AddOns\\FojjiCore\\textures\\UI\\cards-"

-- width, height, cards per row, sheet width, sheet height (each card has a one-texel margin)
local SHEETS = {
    { 56, 78, 17, 1024, 512 },
    { 59, 82, 16, 1024, 512 },
    { 62, 86, 16, 1024, 512 },
    { 65, 90, 15, 1024, 512 },
    { 68, 94, 14, 1024, 512 },
    { 72, 100, 13, 1024, 512 },
    { 76, 106, 6, 512, 1024 },
    { 80, 111, 6, 512, 1024 },
    { 84, 117, 11, 1024, 1024 },
    { 88, 122, 11, 1024, 1024 },
    { 93, 129, 10, 1024, 1024 },
    { 98, 136, 10, 1024, 1024 },
    { 103, 143, 9, 1024, 1024 },
    { 108, 150, 9, 1024, 1024 },
    { 114, 158, 17, 2048, 1024 },
    { 120, 167, 16, 2048, 1024 },
    { 126, 175, 16, 2048, 1024 },
    { 133, 185, 15, 2048, 1024 },
    { 140, 194, 14, 2048, 1024 },
    { 147, 204, 6, 1024, 2048 },
}
Cards.sheets = SHEETS

-- screen pixels per unit inside a frame
function Cards.PixelsPerUnit(frame)
    local _, h
    if GetPhysicalScreenSize then _, h = GetPhysicalScreenSize() end
    h = tonumber(h) or 768
    local scale = frame and frame.GetEffectiveScale and tonumber(frame:GetEffectiveScale()) or 1
    if h <= 0 or scale <= 0 then return 1 end
    return scale * h / 768
end

local fits = {}
function Cards.Fit(frame, units)
    local ppu = Cards.PixelsPerUnit(frame)
    local key = floor(ppu * 4096 + 0.5) .. ":" .. units
    local fit = fits[key]
    if fit then return fit end
    local px = units * ppu
    local best
    for _, s in ipairs(SHEETS) do
        if not best or abs(s[1] - px) < abs(best[1] - px) then best = s end
    end
    fit = { key = key, ppu = ppu, unit = 1 / ppu }
    if px > best[1] * 1.04 then
        -- bigger than any ready sheet: the big art, shrunk less than twice, which the client does cleanly
        local w = floor(px + 0.5)
        local h = floor(w * 400 / 288 + 0.5)
        fit.big, fit.w, fit.h = true, w / ppu, h / ppu
    elseif px < best[1] * 0.96 then
        -- smaller than the smallest sheet: that sheet, shrunk a little
        local w = floor(px + 0.5)
        local h = floor(w * best[2] / best[1] + 0.5)
        fit.sheet, fit.w, fit.h = best, w / ppu, h / ppu
    else
        fit.sheet, fit.exact, fit.w, fit.h = best, true, best[1] / ppu, best[2] / ppu
    end
    if fit.sheet then fit.path = MEDIA .. "cards-w" .. fit.sheet[1] end
    fits[key] = fit
    return fit
end

function Cards.Snap(fit, v)
    return floor(v * fit.ppu + 0.5) / fit.ppu
end

function Cards.Set(tex, fit, i)
    if fit.big then
        local a = i <= 35 and 1 or 2
        local k = (i - 1) % 35
        local col, row = k % 7, floor(k / 7)
        if tex.cardPath ~= a then
            tex.cardPath = a
            tex:SetTexture(BIG .. a)
        end
        tex:SetTexCoord(col * 144 / 1024, (col + 1) * 144 / 1024, row * 200 / 1024, (row + 1) * 200 / 1024)
    else
        local s = fit.sheet
        if tex.cardPath ~= fit.path then
            tex.cardPath = fit.path
            tex:SetTexture(fit.path)
        end
        local col, row = (i - 1) % s[3], floor((i - 1) / s[3])
        local x, y = 1 + col * (s[1] + 2), 1 + row * (s[2] + 2)
        tex:SetTexCoord(x / s[4], (x + s[1]) / s[4], y / s[5], (y + s[2]) / s[5])
    end
    if not tex.cardSnap then
        tex.cardSnap = true
        if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(true) end
        if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
    end
end
