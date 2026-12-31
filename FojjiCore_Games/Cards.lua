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
function Cards.Guide(t, f, stop, width, height, current, eligible, canDrop, pileXY, priority)
    local Kit = Games.Base.Kit
    local function marker(rgb)
        local m = CreateFrame("Frame", nil, t)
        m:SetFrameLevel(t:GetFrameLevel() + 240)
        local edges = Kit.Edge(m, rgb, 1)
        for i, edge in ipairs(edges) do Addon.UIKit.PixelLine(edge, i > 2, 2) end
        local badge = CreateFrame("Frame", nil, m)
        badge:SetPoint("TOPRIGHT", -1, -1)
        badge:SetSize(19, 19)
        Kit.Edge(badge, rgb, 1)
        local bg = badge:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.035, .06, .09, 1)
        m.label = Kit.Text(badge, 14, rgb, "CENTER")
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
    function t.PickGuide(drag, guide)
        if not guide then return end
        local p = drag.p
        for j = 1, drag.i do
            if p[j] == guide[1] and canDrop(guide[1], #p - j + 1, guide[2], p) then
                drag.hinted, drag.to = j, guide[2]
                return
            end
        end
    end
    function t.ClearGuide()
        src:Hide()
        dst:Hide()
        list, index, t.guided = nil, 0, nil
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
                            local otherSuit = piles.stock and q.kind == "found" and c.r == 1 and q.n ~= c.s and #piles.found[c.s] == 0
                            if not otherSuit and not (#q == 0 and (empty[q.kind] or (i == 1 and p.kind == q.kind)))
                                and canDrop(c, n, q, p) then
                                if #q == 0 then empty[q.kind] = true end
                                local rank = priority(p, i, q)
                                if c == piles.lastCard and q == piles.lastPile then rank = rank - 300 end
                                list[#list + 1] = { c, q, p[#p].ty - c.ty, rank + n, #list }
                            end
                        end
                    end
                end
            end
            if piles.stock and (#piles.stock > 0 or #piles.waste > 0) then
                list[#list + 1] = { nil, nil, nil, 25, #list }
            end
            table.sort(list, function(a, b) if a[4] == b[4] then return a[5] < b[5] end return a[4] > b[4] end)
        end
        if #list == 0 then return end
        index = index % #list + 1
        local m = list[index]
        t.guided = m[1] and m or nil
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

function Cards.Remember(g, state)
    g.hist[#g.hist + 1] = { state, g.moves }
    if #g.hist > 300 then table.remove(g.hist, 1) end
    if #g.future > 0 then wipe(g.future) end
end

function Cards.Restore(g, state, forward)
    local stack = forward and g.hist or g.future
    stack[#stack + 1] = { state, g.moves, g.sweep, g.p.lastCard, g.p.lastPile }
    local step = table.remove(forward and g.future or g.hist)
    g.moves, g.sweep = step[2], step[3]
    if g.sweep then g.sweepIn = .22 end
    g.p.lastCard, g.p.lastPile = step[4], step[5]
    return step[1]
end

function Cards.History(f, undo)
    local Kit = Games.Base.Kit
    f.undo = Kit.Button(f, "Undo", 68, 26, function() undo() end)
    f.undo:SetPoint("BOTTOMLEFT", 12, 14)
    f.undo.tip = "Undo"
    f.undo.tipBody = "Take back your last move."
    f.redo = Kit.Button(f, "Redo", 68, 26, function() undo(true) end)
    f.redo:SetPoint("LEFT", f.undo, "RIGHT", 6, 0)
end

function Cards.Footer(f, restart, stop, newDeal)
    local function fit(b, w)
        local text = b.label
        local width = text.GetUnboundedStringWidth and text:GetUnboundedStringWidth() or text:GetStringWidth()
        b:SetWidth(math.max(w, math.ceil(width) + 12))
    end
    local function arrange()
        fit(f.undo, 62)
        fit(f.redo, 62)
        fit(restart, 85)
        fit(stop, 72)
        fit(f.hint, 58)
        fit(newDeal, 96)
    end
    arrange()
    f:HookScript("OnShow", function() C_Timer.After(0, arrange) end)
end

local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"

function Cards.Inlay(t, y, ink)
    local shade = t:CreateTexture(nil, "BACKGROUND", nil, 2)
    shade:SetPoint("TOPLEFT", 7, -7)
    shade:SetPoint("TOPRIGHT", -7, -7)
    shade:SetHeight(y - 10)
    shade:SetColorTexture(.008, .026, .042, .34)
    local rule = t:CreateTexture(nil, "BACKGROUND", nil, 3)
    rule:SetPoint("TOPLEFT", 8, -y + 2)
    rule:SetPoint("TOPRIGHT", -8, -y + 2)
    rule:SetHeight(1)
    rule:SetColorTexture(ink[1], ink[2], ink[3], .31)
end

function Cards.SpareSlot(e)
    local ring = e:CreateTexture(nil, "ARTWORK")
    ring:SetTexture(UI .. "ui-ring", nil, nil, "TRILINEAR")
    ring:SetPoint("CENTER")
    ring:SetSize(33, 33)
    ring:SetVertexColor(.46, .89, 1, .32)
    local star = e:CreateTexture(nil, "ARTWORK")
    star:SetTexture(UI .. "ui-star-32", nil, nil, "TRILINEAR")
    star:SetPoint("CENTER")
    star:SetSize(18, 18)
    star:SetVertexColor(.58, .91, 1, .52)
end

local ruby, ivory = { 1, .41, .39 }, { .84, .89, 1 }

function Cards.Ranks(t, x, y, k, ink, e)
    local emblem = e:CreateTexture(nil, "ARTWORK")
    emblem:SetTexture(MEDIA .. "sol-suits", nil, nil, "TRILINEAR")
    emblem:SetTexCoord((k - 1) / 4, k / 4, 0, 1)
    emblem:SetSize(38, 38)
    emblem:SetPoint("CENTER")
    local color = k <= 2 and ruby or ivory
    emblem:SetVertexColor(color[1], color[2], color[3], .61)
    t.ranks = t.ranks or {}
    local bar = { ink = ink, emblem = emblem }
    t.ranks[k] = bar
    for i = 1, 13 do
        local tick = t:CreateTexture(nil, "ARTWORK")
        tick:SetSize(4, 4)
        tick:SetPoint("TOPLEFT", x + (i - 1) * 5 + 1, -y)
        bar[i] = tick
    end
end

function Cards.ShowRanks(t, piles, instant)
    for k, p in ipairs(piles) do
        local bar, n = t.ranks[k], #p
        local suit = p[1] and p[1].s
        local used = false
        if not suit then
            for _, other in ipairs(piles) do
                if other[1] and other[1].s == k then used = true break end
            end
        end
        if used ~= bar.used then
            bar.used = used
            bar.emblem:SetShown(not used)
        end
        if n ~= bar.n or suit ~= bar.suit then
            bar.suit = suit
            local color = n == 13 and bar.ink or (suit or k) <= 2 and ruby or ivory
            for i, tick in ipairs(bar) do
                if i <= n then tick:SetColorTexture(color[1], color[2], color[3], 1)
                else tick:SetColorTexture(.74, .83, .91, .27) end
            end
            if not instant and bar.n and n > bar.n then Games.Pop(bar[n], 2, .28) end
            bar.n = n
        end
    end
end

function Cards.Settle(t, particles)
    for _, q in ipairs(particles) do q.on = nil q.t:Hide() end
    for _, tex in ipairs(t.pulse) do tex.age = nil tex:Hide() end
end

function Cards.Flight(c, e)
    local dx = c.tx - c.fromX
    local x = c.fromX + dx * e
    local y = c.fromY + (c.ty - c.fromY) * e
    local lift = math.min(25, math.abs(dx) * .075, y - 5)
    return x, y - math.max(0, lift) * 4 * e * (1 - e)
end
