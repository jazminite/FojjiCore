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

-- On-demand move previews. The actual rules and stack limits come from the current game.
function Cards.Guide(t, f, stop, width, height, current, eligible, canDrop, pileXY)
    local Kit = Games.Base.Kit
    local function marker(rgb)
        local m = CreateFrame("Frame", nil, t)
        m:SetFrameLevel(t:GetFrameLevel() + 240)
        Kit.Edge(m, rgb, 1)
        local badge = CreateFrame("Frame", nil, m)
        badge:SetPoint("TOPRIGHT", 1, 1)
        badge:SetSize(20, 18)
        local bg = badge:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(rgb[1], rgb[2], rgb[3], 1)
        m.label = Kit.Text(badge, 13, { .04, .06, .11 }, "CENTER")
        m.label:SetPoint("CENTER")
        m:Hide()
        return m
    end
    local src, dst = marker({ .38, .95, 1 }), marker({ 1, .8, .32 })
    local function show(m, x, y, extra, label)
        m:ClearAllPoints()
        m:SetPoint("TOPLEFT", t, "TOPLEFT", x - 2, -y + 2)
        m:SetSize(width + 4, height + 4 + extra)
        m.label:SetText(label)
        m:Show()
    end
    local list, index
    function t.ClearGuide()
        src:Hide()
        dst:Hide()
        list, index = nil, 0
    end
    f:HookScript("OnHide", t.ClearGuide)
    local function suggest()
        local piles = current()
        if not piles then return end
        if not list then
            list, index = {}, 0
            for _, p in ipairs(piles.all) do
                for i, c in ipairs(p) do
                    if eligible(p, i, c) then
                        local empty, n = {}, #p - i + 1
                        for _, q in ipairs(piles.all) do
                            if not (#q == 0 and (empty[q.kind] or (i == 1 and p.kind == q.kind)))
                                and canDrop(c, n, q, p) then
                                if #q == 0 then empty[q.kind] = true end
                                local rank = q.kind == "found" and 60 or q.kind == "cell" and 0 or #q == 0 and 10 or 20
                                if p.kind == "cell" or p.kind == "waste" then rank = rank + 20 end
                                if p.kind == "tab" and i > 1 then
                                    if piles.stock and not p[i-1].up then rank = rank + 60
                                    elseif not piles.stock and p[i-1].r <= 2 then rank = rank + 25 end
                                end
                                list[#list + 1] = { c, q, p[#p].ty - c.ty, rank + n, #list }
                            end
                        end
                    end
                end
            end
            table.sort(list, function(a, b) if a[4] == b[4] then return a[5] < b[5] end return a[4] > b[4] end)
            if piles.stock and (#piles.stock > 0 or #piles.waste > 0) then list[#list + 1] = {} end
        end
        if #list == 0 then return end
        index = index % #list + 1
        local m = list[index]
        if not m[1] then
            local x, y = pileXY(piles.stock)
            show(src, x, y, 0, "1")
            dst:Hide()
        else
            local q = m[2]
            local x, y = pileXY(q)
            if #q > 0 then x, y = q[#q].tx, q[#q].ty end
            show(src, m[1].tx, m[1].ty, m[3], "1")
            show(dst, x, y, 0, "2")
        end
    end
    f.hint = Kit.Button(f, "Hint", 63, 26, suggest)
    f.hint:SetPoint("LEFT", stop, "RIGHT", 6, 0)
    f.hint.tip = "Hint"
    f.hint.tipBody = "Move 1 to 2. Click again for another move."
    t.guide = src
end
