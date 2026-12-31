local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

local JC = {}
Games.Jewel = JC

local N, CELL = 8, 46
local function cellXY(c, r) return (c - 0.5) * CELL, (r - 0.5) * CELL end
local MOVES = 25
local STARS = { 8000, 13000, 18000 }
local ART = Games.Media .. "jewel-"
local GEMS = {
    { ART .. "gem1", { 1, 0.3, 0.3 } },
    { ART .. "gem2", { 0.35, 0.6, 1 } },
    { ART .. "gem3", { 0.35, 0.95, 0.45 } },
    { ART .. "gem4", { 1, 0.7, 0.2 } },
    { ART .. "gem5", { 0.75, 0.45, 1 } },
    { ART .. "gem6", { 0.9, 0.95, 1 } },
}
local META_ICON = ART .. "gem-meta"
local CORNER_ICON = ART .. "gem4"
local BLANK = "Interface\\Buttons\\WHITE8X8"
local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local sin, cos, random = math.sin, math.cos, math.random
local WHITE = { 1, 1, 1 }
local AMBER = { 1, 0.72, 0.22 }
local LIGHT = { 0.78, 0.80, 0.84 }
-- one sound switch, kept in step with the older saved setting
local sound = Games.Sound("jewel")
function JC.SoundsOn() return sound.On() and not (FojjiCoreDB and FojjiCoreDB.jewelSounds == false) end
function JC.SetSounds(on)
    on = on and true or false
    sound.Set(on)
    if FojjiCoreDB then FojjiCoreDB.jewelSounds = on end
end
local function snd(name)
    if JC.SoundsOn() and JC.win and JC.win:IsVisible() then sound.Play("jewel-" .. name) end
end

local function commas(n)
    local s = tostring(floor(n))
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end
local function me() return FDJ.PlayerName() end
local plain = Games.Key
local function paint(name) return "|cff" .. Games.ClassHex(Games.Name(name)) .. (Games.Name(name) or "?") .. "|r" end

local today, rng = Games.Today, Games.Rng
local function nextIn() return (Games.NextIn()) end
local function starsFor(score)
    local n = 0
    for i, t in ipairs(STARS) do if score >= t then n = i end end
    return n
end

local game

local function at(c, r) return game.grid[c] and game.grid[c][r] end
local function newGem(k, sp)
    local g = { k = k, sp = sp }
    if JC.OnNew then JC.OnNew(g) end
    return g
end

local function runs()
    local out = {}
    for r = 1, N do
        local c = 1
        while c <= N do
            local g = at(c, r)
            local e = c
            if g and g.k > 0 then while e < N and at(e + 1, r) and at(e + 1, r).k == g.k do e = e + 1 end end
            if g and g.k > 0 and e - c >= 2 then
                local cells = {}
                for x = c, e do cells[#cells + 1] = { x, r } end
                out[#out + 1] = { dir = "h", cells = cells }
            end
            c = e + 1
        end
    end
    for c = 1, N do
        local r = 1
        while r <= N do
            local g = at(c, r)
            local e = r
            if g and g.k > 0 then while e < N and at(c, e + 1) and at(c, e + 1).k == g.k do e = e + 1 end end
            if g and g.k > 0 and e - r >= 2 then
                local cells = {}
                for y = r, e do cells[#cells + 1] = { c, y } end
                out[#out + 1] = { dir = "v", cells = cells }
            end
            r = e + 1
        end
    end
    return out
end

local function matchSize(c, r, dx, dy)
    local k, n = at(c, r).k, 1
    for dir = -1, 1, 2 do
        local x, y = c + dx * dir, r + dy * dir
        while at(x, y) and at(x, y).k == k do
            n = n + 1
            x, y = x + dx * dir, y + dy * dir
        end
    end
    return n >= 3 and n or 0
end

local function swapWorks(c1, r1, c2, r2)
    local a, b = at(c1, r1), at(c2, r2)
    if not (a and b) then return false end
    if a.sp and b.sp then return 30 end
    if a.sp == "meta" or b.sp == "meta" then return 20 end
    game.grid[c1][r1], game.grid[c2][r2] = b, a
    local n = matchSize(c1, r1, 1, 0) + matchSize(c1, r1, 0, 1)
            + matchSize(c2, r2, 1, 0) + matchSize(c2, r2, 0, 1)
    game.grid[c1][r1], game.grid[c2][r2] = a, b
    if n > 0 then return n end
end

local function findMove(hint)
    local sel = hint and game.sel
    local best, a, b, x, y = 0
    for c = 1, N do
        for r = 1, N do
            for axis = 1, 2 do
                local nc, nr = axis == 1 and c + 1 or c, axis == 2 and r + 1 or r
                local worth = swapWorks(c, r, nc, nr)
                if worth then
                    if not hint then return c, r, nc, nr end
                    if sel and ((sel[1] == c and sel[2] == r) or (sel[1] == nc and sel[2] == nr)) then
                        worth = worth + 100
                    end
                    if worth > best then best, a, b, x, y = worth, c, r, nc, nr end
                end
            end
        end
    end
    return a, b, x, y
end

local function freshKind(c, r)
    local R = game.R
    for _ = 1, 20 do
        local k = R(1, #GEMS)
        local left = c > 2 and at(c - 1, r) and at(c - 2, r) and at(c - 1, r).k == k and at(c - 2, r).k == k
        local up = r > 2 and at(c, r - 1) and at(c, r - 2) and at(c, r - 1).k == k and at(c, r - 2).k == k
        if not (left or up) then return k end
    end
    return R(1, #GEMS)
end

local function fill()
    for c = 1, N do
        game.grid[c] = game.grid[c] or {}
        for r = 1, N do game.grid[c][r] = newGem(freshKind(c, r)) end
    end
end

local function reshuffle()
    for _ = 1, 30 do
        for c = 1, N do for r = 1, N do
            local g = at(c, r)
            if g and not g.sp then g.k = 0 end
        end end
        for c = 1, N do for r = 1, N do
            local g = at(c, r)
            if g and g.k == 0 and not g.sp then g.k = freshKind(c, r) end
        end end
        if findMove() then return end
    end
end

local function clearRuns(swapped)
    local list = runs()
    if #list == 0 then return nil end
    local doomed, made = {}, {}
    local inH, inV = {}, {}
    local points = 0
    for _, run in ipairs(list) do
        for _, p in ipairs(run.cells) do
            local g = at(p[1], p[2])
            doomed[g] = p
            if run.dir == "h" then inH[g] = true else inV[g] = true end
        end
        local n = #run.cells
        points = points + (n == 3 and 60 or n == 4 and 160 or 300)
        local pivot = run.cells[math.ceil(n / 2)]
        for _, p in ipairs(run.cells) do
            if swapped and ((p[1] == swapped[1] and p[2] == swapped[2]) or (p[1] == swapped[3] and p[2] == swapped[4])) then pivot = p end
        end
        if n >= 5 then made[#made + 1] = { pivot, "meta", run }
        elseif n == 4 then made[#made + 1] = { pivot, run.dir == "h" and "row" or "col", run } end
    end
    for g, p in pairs(doomed) do
        if inH[g] and inV[g] then
            local both = {}
            for _, run in ipairs(list) do
                for _, q in ipairs(run.cells) do
                    if q[1] == p[1] and q[2] == p[2] then both[#both + 1] = run break end
                end
            end
            made[#made + 1] = { p, "bomb", both }
        end
    end
    local keep = {}
    for _, m in ipairs(made) do
        local g = at(m[1][1], m[1][2])
        if g and not keep[g] and not g.sp then
            keep[g] = true
            g.sp = m[2]
            game.made = (game.made or 0) + 1
            if m[2] == "meta" then g.k = 0 end
            doomed[g] = nil
            local tx, ty = cellXY(m[1][1], m[1][2])
            local groups = m[3] and (m[3].cells and { m[3] } or m[3]) or {}
            for _, run in ipairs(groups) do
                for _, q in ipairs(run.cells) do
                    local o = at(q[1], q[2])
                    if o and o ~= g then o.mergeTo = { tx, ty } end
                end
            end
            g.cut = 0
            game.cuts = game.cuts or {}
            game.cuts[#game.cuts + 1] = { g, tx, ty, m[2] }
            if JC.OnChange then JC.OnChange(g) end
        end
    end
    return points, doomed
end

local function blast(doomed, metaKind)
    local queue, seen = {}, {}
    for g, p in pairs(doomed) do queue[#queue + 1] = { g, p[1], p[2] } end
    local points, count = 0, 0
    local i = 1
    while i <= #queue do
        local g, c, r = queue[i][1], queue[i][2], queue[i][3]
        i = i + 1
        if not seen[g] and at(c, r) == g then
            seen[g] = true
            count = count + 1
            points = points + 20
            local function take(x, y)
                local o = at(x, y)
                if o and not seen[o] then queue[#queue + 1] = { o, x, y } end
            end
            if g.sp then game.fx[#game.fx + 1] = { kind = g.sp, c = c, r = r, k = g.k } end
            if g.sp == "row" then for x = 1, N do take(x, r) end points = points + 100
            elseif g.sp == "col" then for y = 1, N do take(c, y) end points = points + 100
            elseif g.sp == "bomb" then for x = c - 1, c + 1 do for y = r - 1, r + 1 do take(x, y) end end points = points + 150
            elseif g.sp == "meta" then
                local k = metaKind or game.R(1, #GEMS)
                metaKind = nil
                for x = 1, N do for y = 1, N do local o = at(x, y) if o and o.k == k then take(x, y) end end end
                points = points + 300
            end
        end
    end
    local gone = {}
    for g in pairs(seen) do
        for c = 1, N do for r = 1, N do if game.grid[c][r] == g then game.grid[c][r] = nil gone[#gone + 1] = { g, c, r } end end end
    end
    return points, gone
end

local function settle()
    local fell = {}
    for c = 1, N do
        local col = game.grid[c]
        local w = N
        for r = N, 1, -1 do
            if col[r] then
                if r ~= w then col[w] = col[r] col[r] = nil end
                w = w - 1
            end
        end
        local made = 0
        for r = w, 1, -1 do
            made = made + 1
            local g = newGem(game.R(1, #GEMS))
            g.spawn = made
            col[r] = g
            fell[#fell + 1] = g
        end
    end
    return fell
end

local function store()
    FojjiCoreDB.jewel = FojjiCoreDB.jewel or { bestEver = 0, played = 0 }
    local s = FojjiCoreDB.jewel
    local d = today()
    if s.day ~= d then s.day, s.best, s.stars, s.dailyState, s.dailyScore = d, 0, 0, nil, nil end
    s.guild = s.guild or {}
    if not s.names4 then
        s.names4 = true
        Games.Rekey(s.guild, function(e, was) return (e.day or 0) > (was.day or 0) end)
    end
    return s
end
local function send(kind, payload, channel)
    FDJ.Comm.Send("JC", kind .. "~" .. payload, channel)
end
local function share(force)
    if not Addon.Games.CanShare() then return end
    if not (IsInGuild and IsInGuild()) then return end
    local s = store()
    if (s.best or 0) <= 0 then return end
    if not force and time() - (s.sent or 0) < 3600 then return end
    s.sent = time()
    send("B", ("%d~%d~%d"):format(s.day, s.best, s.stars or 0), "GUILD")
end
C_Timer.After(55, function() if FojjiCoreDB then share() end end)
table.insert(Games.onOpen, function() share() end)

local refreshBoard
FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if kind ~= "JC" or channel ~= "GUILD" or type(payload) ~= "string" then return end
    if plain(who) == plain(me()) then return end
    local day, score, stars = payload:match("^B~(%d+)~(%d+)~(%d)$")
    day, score = tonumber(day), tonumber(score)
    if not day or day ~= today() or score > 10000000 then return end
    local k = Games.Slot(store().guild, who)
    if not k then return end
    local was = store().guild[k]
    store().guild[k] = { day = day, s = score, st = tonumber(stars), full = Games.Fuller(was and was.full, who) }
    if refreshBoard then refreshBoard() end
end)

local win
local loop
local pool = {}
local function wake() if loop and win and win:IsShown() then loop:Start() end end

-- looping glows are animations the client runs by itself, so a still board costs nothing
local function loopAlpha(region, from, to, secs)
    local g = region:CreateAnimationGroup()
    g:SetLooping("BOUNCE")
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(from)
    a:SetToAlpha(to)
    a:SetDuration(secs)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    return g
end
local function playIf(g, on)
    if on and Games.Motion() then
        if not g:IsPlaying() then g:Play() end
    elseif g:IsPlaying() then
        g:Stop()
    end
end
local function look(g)
    local f = g.frame
    if not f then return end
    local sp = g.sp
    local tex = sp == "meta" and META_ICON or GEMS[g.k][1]
    if f.tex ~= tex then
        f.tex = tex
        f.icon:SetTexture(tex,nil,nil,"TRILINEAR")
        f.flash:SetTexture(tex,nil,nil,"TRILINEAR")
    end
    local col = sp ~= "meta" and g.k > 0 and GEMS[g.k][2] or WHITE
    f.bandH:SetShown(sp == "row")
    f.bandV:SetShown(sp == "col")
    local ringed = sp == "bomb" or sp == "meta"
    f.ring:SetShown(ringed)
    f.ring:SetVertexColor(col[1], col[2], col[3], 0.95)
    f.glow:SetShown(sp ~= nil)
    f.glow:SetVertexColor(col[1], col[2], col[3], .75)
    playIf(f.glowPulse, sp ~= nil)
    playIf(f.bandPulseH, sp == "row")
    playIf(f.bandPulseV, sp == "col")
end

local function sizeGem(f, s, squash)
    s = s or 1
    local q = squash or 0
    local w, h = (CELL - 6) * s * (1 + q), (CELL - 6) * s * (1 - q)
    f.icon:SetSize(w, h)
    f.flash:SetSize(w, h)
    f.shade:SetSize(w * 0.95, h * 0.95)
    f.ring:SetSize((CELL + 2) * s, (CELL + 2) * s)
    f.glow:SetSize((CELL + 14) * s, (CELL + 14) * s)
    f.bandH:SetSize(w, h)
    f.bandV:SetSize(w, h)
end

local function frameFor(g)
    local f = table.remove(pool)
    if not f then
        f = CreateFrame("Frame", nil, win.board)
        f:SetSize(CELL, CELL)
        f.glow = f:CreateTexture(nil, "BACKGROUND")
        f.glow:SetTexture(TEX .. "glow-soft")
        f.glow:SetPoint("CENTER")
        f.glow:SetBlendMode("ADD")
        -- a soft drop shadow so the gems sit in their sockets
        f.shade = f:CreateTexture(nil, "BORDER")
        f.shade:SetTexture(TEX .. "ui-disc")
        f.shade:SetVertexColor(0, 0, 0, 0.45)
        f.shade:SetPoint("CENTER", 2, -3)
        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetPoint("CENTER")
        f.flash = f:CreateTexture(nil, "ARTWORK", nil, 2)
        f.flash:SetPoint("CENTER")
        f.flash:SetBlendMode("ADD")
        f.bandH = f:CreateTexture(nil, "OVERLAY")
        f.bandH:SetPoint("CENTER")
        f.bandH:SetTexture(ART .. "band",nil,nil,"TRILINEAR")
        f.bandH:SetBlendMode("ADD")
        f.bandV = f:CreateTexture(nil, "OVERLAY")
        f.bandV:SetPoint("CENTER")
        f.bandV:SetTexture(ART .. "band",nil,nil,"TRILINEAR")
        f.bandV:SetRotation(math.pi/2)
        f.bandV:SetBlendMode("ADD")
        f.ring = f:CreateTexture(nil, "OVERLAY", nil, 1)
        f.ring:SetTexture(ART .. "volatile",nil,nil,"TRILINEAR")
        f.ring:SetPoint("CENTER")
        f.ring:SetBlendMode("ADD")
        f.glowPulse = loopAlpha(f.glow, 0.5, 0.11, 0.63)
        f.bandPulseH = loopAlpha(f.bandH, 0.76, 0.12, 0.45)
        f.bandPulseV = loopAlpha(f.bandV, 0.76, 0.12, 0.45)
    end
    f:SetAlpha(1)
    f.flash:SetAlpha(0)
    sizeGem(f, 1)
    f:Show()
    g.frame = f
    look(g)
    return f
end

local function release(g)
    local f = g.frame
    if not f then return end
    f.glowPulse:Stop() f.bandPulseH:Stop() f.bandPulseV:Stop()
    f:Hide()
    pool[#pool + 1] = f
    g.frame = nil
end

local function placeFrame(g)
    if g.frame then
        g.frame:ClearAllPoints()
        g.frame:SetPoint("CENTER", win.board, "TOPLEFT", floor(g.x + 0.5), -floor(g.y + 0.5))
    end
end

local function aim()
    for c = 1, N do for r = 1, N do
        local g = at(c, r)
        if g then
            g.tx, g.ty = cellXY(c, r)
            if not g.x then g.x, g.y = g.tx, -(g.spawn or 1) * CELL + CELL / 2 g.vy = 0 placeFrame(g) end
        end
    end end
end

local function tween(g, dur)
    local tw = g.twBox
    if not tw then tw = {} g.twBox = tw end
    tw.x0, tw.y0, tw.t, tw.d = g.x, g.y, 0, dur or 0.17
    g.tw = tw
end

-- ---------------------------------------------------------------- score tags and combo words
local popups = {}
local CUT_NAME = { row = "Prismatic!", col = "Prismatic!", bomb = "Volatile!", meta = "Meta!" }
local META_GOLD = { 1, 0.82, 0.2 }
local BOARD = N * CELL
local function popup(x, y, text, color)
    local f
    for i = 1, #popups do if not popups[i].on then f = popups[i] break end end
    if not f then
        f = Kit.Text(win.fx, "large", C.white, "CENTER")
        f:SetDrawLayer("OVERLAY", 7)
        f:SetShadowColor(0, 0, 0, 1)
        popups[#popups + 1] = f
    end
    local c = color or C.quest
    f:SetText(text)
    f:SetTextColor(c[1], c[2], c[3])
    -- keep the whole tag on the board
    local half = (f:GetStringWidth() or 40) / 2 + 4
    if half * 2 >= BOARD then x = BOARD / 2 else x = max(half, min(BOARD - half, x)) end
    y = max(40, min(BOARD - 12, y))
    f.on, f.age, f.x, f.y = true, 0, x, y
    f:SetAlpha(1)
    f:ClearAllPoints()
    f:SetPoint("CENTER", win.board, "TOPLEFT", x, -y)
    f:Show()
    wake()
end
local function stepPopups(dt)
    local live = false
    for i = 1, #popups do
        local f = popups[i]
        if f.on then
            live = true
            local a = f.age + dt
            f.age = a
            f:ClearAllPoints()
            f:SetPoint("CENTER", win.board, "TOPLEFT", f.x, -(f.y - (Games.Motion() and a * 30 or 0)))
            f:SetAlpha(max(0, 1 - a / 0.9))
            if a >= 0.9 then f.on = nil f:Hide() end
        end
    end
    return live
end

-- ---------------------------------------------------------------- bursts, beams and shockwaves
local sparks, beams, rings = {}, {}, {}
local WORDS = { [2] = { "Nice", { 0.12, 1, 0 } }, [3] = { "Great!", { 0, 0.44, 0.87 } }, [4] = { "Brilliant!", { 0.64, 0.21, 0.93 } },
    [5] = { "Epic!", { 0.64, 0.21, 0.93 } }, [6] = { "Legendary!", { 1, 0.5, 0 } } }
local function take(list, make)
    for i = 1, #list do
        local t = list[i]
        if not t.on then t.on = true return t end
    end
    local t = make()
    t.on = true
    list[#list + 1] = t
    return t
end
local function fxTex(layer, path)
    local t = win.fx:CreateTexture(nil, "OVERLAY", nil, layer)
    if path then t:SetTexture(path) else t:SetColorTexture(1, 1, 1, 1) end
    t:SetBlendMode("ADD")
    return t
end
local function makeSpark() return { t = fxTex(6, TEX .. "ui-disc") } end
local function makeBeam() return { t = fxTex(5), core = fxTex(6) } end
local function makeRing() return { t = fxTex(5, TEX .. "ui-ring"), d = fxTex(4, TEX .. "ui-disc") } end
local function place(t, x, y)
    t:ClearAllPoints()
    t:SetPoint("CENTER", win.board, "TOPLEFT", x, -y)
end
function JC.Burst(gone, fx, chain, made)
    if not Games.Motion() then
        snd(#fx > 0 and "blast" or made and "special" or "match" .. min(6, chain))
        return
    end
    -- seven sparks a gem, two of them big and white; fewer each when a lot goes at once
    local per = #gone > 14 and 4 or 7
    for i = 1, #gone do
        local e = gone[i]
        local gem = e[1]
        local col = gem.k > 0 and GEMS[gem.k][2] or WHITE
        local x, y = cellXY(e[2], e[3])
        for j = 1, per do
            local p = take(sparks, makeSpark)
            local a = random() * 6.283
            local v = 70 + random() * 150
            p.x, p.y, p.vx, p.vy, p.age, p.life = x, y, cos(a) * v, sin(a) * v - 60, 0, 0.5 + random() * 0.35
            local size = j <= 2 and 12 or (5 + random() * 4)
            p.t:SetSize(size, size)
            if j <= 2 then p.t:SetVertexColor(1, 1, 1, 1) else p.t:SetVertexColor(col[1], col[2], col[3], 1) end
            p.t:Show()
        end
    end
    local big = false
    for i = 1, #fx do
        local f = fx[i]
        local col = f.k and f.k > 0 and GEMS[f.k][2] or WHITE
        local x, y = cellXY(f.c, f.r)
        if f.kind == "row" or f.kind == "col" then
            local b = take(beams, makeBeam)
            b.kind, b.x, b.y, b.age = f.kind, x, y, 0
            b.t:SetVertexColor(col[1], col[2], col[3], 1)
            b.t:Show()
            b.core:Show()
        else
            local r = take(rings, makeRing)
            r.x, r.y, r.age, r.size = x, y, 0, f.kind == "meta" and BOARD * 1.4 or CELL * 3.4
            r.t:SetVertexColor(col[1], col[2], col[3], 1)
            r.d:SetVertexColor(col[1], col[2], col[3], 1)
            r.t:Show()
            r.d:Show()
            win.flashAge = 0
        end
        big = true
    end
    if big then
        if Games.Motion() then win.shake = 0.19 end
        snd("blast")
    elseif made then
        snd("special")
    else
        snd("match" .. min(6, chain))
    end
    if chain >= 4 and Games.Motion() then win.flashAge = 0 end
    local w = WORDS[min(6, chain)]
    if w then
        win.word:SetText(w[1])
        win.word:SetTextColor(w[2][1], w[2][2], w[2][3])
        win.wordAge = 0
        win.wordBox:Show()
    end
    wake()
end

-- moves every live effect on by dt; true while anything is still going
function JC.Animate(dt)
    local live = false
    for i = 1, #sparks do
        local p = sparks[i]
        if p.on then
            live = true
            p.age = p.age + dt
            p.vy = p.vy + 260 * dt
            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            place(p.t, p.x, p.y)
            p.t:SetAlpha(max(0, 1 - p.age / p.life))
            if p.age >= p.life then p.on = nil p.t:Hide() end
        end
    end
    for i = 1, #beams do
        local b = beams[i]
        if b.on then
            live = true
            b.age = b.age + dt
            local grow = min(1, b.age / 0.12)
            local k = min(1, max(0, (b.age - 0.12) / 0.3))
            local thick = CELL * 0.8 * (1 - k)
            local along = b.kind == "row" and b.x or b.y
            local lo, hi = max(0, along - BOARD * grow), min(BOARD, along + BOARD * grow)
            if b.kind == "row" then
                b.t:SetSize(max(1, hi - lo), max(1, thick)) place(b.t, (lo + hi) / 2, b.y)
                b.core:SetSize(max(1, hi - lo), max(1, thick * 0.25)) place(b.core, (lo + hi) / 2, b.y)
            else
                b.t:SetSize(max(1, thick), max(1, hi - lo)) place(b.t, b.x, (lo + hi) / 2)
                b.core:SetSize(max(1, thick * 0.25), max(1, hi - lo)) place(b.core, b.x, (lo + hi) / 2)
            end
            b.t:SetAlpha(0.7 * (1 - k))
            b.core:SetAlpha(1 - k)
            if k >= 1 then b.on = nil b.t:Hide() b.core:Hide() end
        end
    end
    for i = 1, #rings do
        local r = rings[i]
        if r.on then
            live = true
            r.age = r.age + dt
            local k = min(1, r.age / 0.45)
            local e = 1 - (1 - k) * (1 - k)
            local size = CELL + (r.size - CELL) * e
            r.t:SetSize(size, size)
            place(r.t, r.x, r.y)
            r.t:SetAlpha(1 - k)
            r.d:SetSize(size * 0.8, size * 0.8)
            place(r.d, r.x, r.y)
            r.d:SetAlpha(0.6 * (1 - k) * (1 - k))
            if k >= 1 then r.on = nil r.t:Hide() r.d:Hide() end
        end
    end
    if win.flashAge then
        live = true
        win.flashAge = win.flashAge + dt
        local k = min(1, win.flashAge / 0.3)
        win.flash:SetAlpha(0.28 * (1 - k))
        win.flash:SetShown(k < 1)
        if k >= 1 then win.flashAge = nil end
    end
    if win.wordAge then
        live = true
        win.wordAge = win.wordAge + dt
        local a = win.wordAge
        win.wordBox:SetScale(a < 0.12 and (0.6 + a / 0.12 * 0.6) or max(1, 1.2 - (a - 0.12) * 0.8))
        win.wordBox:SetAlpha(a < 0.7 and 1 or max(0, 1 - (a - 0.7) / 0.4))
        if a > 1.1 then win.wordAge = nil win.wordBox:Hide() end
    end
    if win.shake then
        live = true
        win.shake = win.shake - dt
        local m = win.shake > 0 and 3 * win.shake / 0.28 or 0
        win.board:ClearAllPoints()
        win.board:SetPoint("TOPLEFT", win.boardAt[1] + (random() * 2 - 1) * m, win.boardAt[2] + (random() * 2 - 1) * m)
        if win.shake <= 0 then win.shake = nil end
    end
    -- the score counts up to its new value instead of jumping
    local target = win.target
    if target and win.shown ~= target then
        live = true
        local shown = win.shown or 0
        local d = target - shown
        if abs(d) < 5 then shown = target else shown = shown + d * min(1, dt * 10) end
        win.shown = shown
        win.hud:Set("score", commas(shown))
    end
    return live
end

-- ---------------------------------------------------------------- the top strip
local function paintHud()
    local g = game
    local hud = win.hud
    if win.target ~= g.score then
        if g.score > (win.target or 0) and not g.fresh then hud:Pop("score") end
        win.target = g.score
    end
    if not Games.Motion() then win.shown = g.score end
    if win.shown == g.score then hud:Set("score", commas(g.score)) end
    -- five moves or fewer: the count turns amber and pulses
    local low = g.moves <= 5 and not g.over
    hud:Set("moves", g.moves, low and AMBER or C.white)
    playIf(win.movesPulse, low and g.moves > 0)
    if low and win.movesWas ~= g.moves and not g.fresh then hud:Pop("moves") end
    if win.movesWas ~= g.moves or win.warning ~= low then
        win.warning = low
        for i = 1, 5 do
            local gem = win.lastMoves[i]
            gem:SetShown(low)
            if low then gem:SetAlpha(i <= g.moves and 1 or .20) end
        end
    end
    win.movesWas = g.moves
    local s = store()
    win.sub:SetWidth(g.daily and BOARD - 22 or BOARD - 114)
    local sub = g.daily and Addon.Tr("Daily puzzle #%d  ·  today's best %s"):format(Games.Number(s.day), commas(s.best or 0)) or Addon.Tr("Free play  ·  your best %s"):format(commas(s.bestFree or 0))
    if not g.over and g.score > 0 then
        local nextStar = STARS[starsFor(g.score) + 1]
        local goal = nextStar and (commas(nextStar - g.score) .. " to next star") or "All 3 stars"
        sub = (g.daily and ("Daily #" .. Games.Number(s.day)) or "Free play") .. "  ·  " .. goal
        if (g.longest or 0) >= 2 then sub = sub .. "  ·  Best x" .. g.longest end
    end
    if g.practice then
        sub = Addon.Tr("Practice") .. "   ·   " .. Addon.Tr("Your best: %d"):format(g.practice)
        if not g.beaten and g.score > g.practice then
            g.beaten = true
            Games.Glint(win.barFill, "gold", 35, true)
        end
    end
    local mark = win.pace
    local points = g.reference and g.reference[MOVES-g.moves]
    mark:SetShown(points ~= nil)
    if points then
        mark:SetPoint("LEFT", win.barFill, "LEFT", min(win.barW-2, points*win.barW/STARS[3]),0)
        if g.score >= points then mark:SetVertexColor(.32,1,.62) else mark:SetVertexColor(1,.65,.25) end
    end
    if win.subText ~= sub then
        win.subText = sub
        Games.Stage.Fit(win.sub, Addon.TrText(sub), 11, win.sub:GetWidth() - 4, 10)
    end
    local frac = min(1, g.score / STARS[3])
    win.barFill:SetWidth(max(1, win.barW * frac))
    for i, st in ipairs(win.stars) do
        local on = g.score >= STARS[i]
        st:SetVertexColor(on and 1 or 0.3, on and 0.82 or 0.3, on and 0.2 or 0.33)
        if on and (g.lit or 0) < i then
            g.lit = i
            if not g.fresh then
                Games.Pop(st, 1.26, .25)
                Games.Glint(st, "gold", 40, true)
                if JC.SoundsOn() then sound.Play("arc-glass") end
            end
        end
    end
    g.fresh = nil
    wake()
end

-- ---------------------------------------------------------------- picking and hints
local function choices(c, r)
    for i = 1, 4 do
        local t = win.choices[i]
        local x = c and c + (i == 1 and -1 or i == 2 and 1 or 0)
        local y = r and r + (i == 3 and -1 or i == 4 and 1 or 0)
        local worth = x and swapWorks(c, r, x, y)
        t:SetShown(worth and true or false)
        t.socket:SetShown(worth and true or false)
        t.shade:SetShown(worth and true or false)
        if worth then
            local big = worth >= 4
            t.socket:SetVertexColor(big and 1 or .18, big and .75 or .83, big and .22 or 1,.83)
            place(t.socket, cellXY(x,y))
            local size = big and 23 or 20
            t:SetSize(size,size)
            if t.SetRotation then t:SetRotation(i == 1 and math.pi*.5 or i == 2 and -math.pi*.5 or i == 3 and 0 or math.pi) end
            if big then t:SetVertexColor(1,.79,.22) else t:SetVertexColor(.32,.98,1) end
            local a, b = cellXY(c, r)
            place(t, a + (x-c) * 29, b + (y-r) * 29)
            if Games.Motion() then Games.Pop(t, 1.6, .24) end
        end
    end
end
local function deselect()
    local g = game
    if g and g.sel then
        local gem = at(g.sel[1], g.sel[2])
        if gem and gem.frame then sizeGem(gem.frame, 1) end
        choices()
        g.sel = nil
    end
    if win then win.sel:Hide() end
end
local function select(c, r)
    deselect()
    local g = game
    g.selBox = g.selBox or {}
    g.selBox[1], g.selBox[2] = c, r
    g.sel, g.selAge = g.selBox, 0
    local x, y = cellXY(c, r)
    win.sel:ClearAllPoints()
    win.sel:SetPoint("CENTER", win.board, "TOPLEFT", x, -y)
    win.sel:Show()
    choices(c,r)
end

local hintTok = 0
local function clearHint()
    hintTok = hintTok + 1
    local g = game
    if not (g and g.hint) then return end
    for i = 1, 3, 2 do
        local gem = at(g.hint[i], g.hint[i + 1])
        if gem and gem.x then placeFrame(gem) end
    end
    g.hint, g.hintAge = nil, nil
    win.haloA:Hide()
    win.haloB:Hide()
end
local function showHint()
    local g = game
    if not g or g.over or g.state ~= "idle" or g.hint or g.press or win.mode == "board" or not win:IsVisible() then return end
    local c1, r1, c2, r2 = findMove(true)
    if not c1 then return end
    g.hintBox = g.hintBox or {}
    local h = g.hintBox
    h[1], h[2], h[3], h[4] = c1, r1, c2, r2
    g.hint, g.hintAge = h, 0
    place(win.haloA, cellXY(c1,r1))
    place(win.haloB, cellXY(c2,r2))
    win.haloA:Show()
    win.haloB:Show()
    wake()
end
-- six quiet seconds, then two gems lean toward each other; asking twice does not start it again
local function armHint()
    local g = game
    if not (g and win and win:IsShown()) or g.over or g.hint or g.armed == hintTok then return end
    hintTok = hintTok + 1
    local tok = hintTok
    g.armed = tok
    C_Timer.After(6, function()
        if tok ~= hintTok or game ~= g or not (win and win:IsVisible()) then return end
        if win.mode == "board" then return end
        showHint()
    end)
end

-- a shine on a random gem now and then (a slow ticker that only lives while the window is open)
local GLINT_EVERY = 0.55
local function twinkle()
    local g = game
    if not g or g.over or g.state ~= "idle" or win.mode == "board" or not win:IsVisible() then return end
    local gem = at(random(N), random(N))
    if gem and gem.frame and not gem.glint and not gem.cut then
        gem.glint = 0
        wake()
    end
end

-- ---------------------------------------------------------------- game flow
local games = {}
local function letGo(g)
    if not g then return end
    for _, col in ipairs(g.grid or {}) do for _, gem in pairs(col) do release(gem) end end
    for _, gem in ipairs(g.dying or {}) do release(gem) end
    g.dying = {}
end
local function calm()
    clearHint()
    deselect()
    if game then game.press, game.unpick = nil, nil end
end
local function newGame(daily, previous)
    if game then calm() end
    letGo(game)
    local seed = previous and previous.seed or daily and (today() * 7919 + 101) or random(1, 2000000000)
    game = { daily = daily, day = today(), R = rng(seed), grid = {}, score = 0, moves = MOVES, state = "idle", dying = {}, chain = 0, fx = {}, fresh = true }
    game.seed = seed
    game.pace = {}
    if previous then
        game.practice = max(previous.practice or 0, previous.score)
        game.reference = previous.score >= game.practice and previous.pace or previous.reference
    end
    games[daily and "daily" or "free"] = game
    win.shown, win.target = 0, 0
    win.hud:Set("score", "0")
    fill()
    if not findMove() then reshuffle() end
    for c = 1, N do for r = 1, N do
        local g = at(c, r)
        g.x, g.y = cellXY(c, r)
        g.y = g.y - (N + 1) * CELL
        g.vy = 0
        g.delay = (c - 1) * 0.035 + (N - r) * 0.025
    end end
    aim()
    win.result:Close()
    paintHud()
    Games.Notify("jewel")
end

local function showCard(g)
    if not g.card then return end
    win.result:Open(g.card)
    if #g.card.buttons == 3 then
        local buttons = win.result.box.buttons
        local x = 138
        for i = 1, 3 do
            local w = i == 1 and 104 or i == 2 and 90 or 66
            buttons[i]:SetWidth(w)
            buttons[i]:ClearAllPoints()
            buttons[i]:SetPoint("BOTTOMRIGHT", win.result.box, "BOTTOM", x, 14)
            x = x - w - 8
        end
    end
end
local function toFree() win.tabs:Select("free") end
local function toBoard() win.tabs:Select("board") end
local function again() newGame(false) end
local function repeatBoard()
    if not game or not game.over then return end
    if game.daily and game.day ~= today() then newGame(true)
    else newGame(game.daily, game) end
end

local function lockedDaily()
    local st = store()
    if st.dailyState == "started" then
        st.dailyState = "done"
        st.best = max(st.best or 0, st.dailyScore or 0)
        st.stars = starsFor(st.best)
        st.played = (st.played or 0) + 1
        share(true)
        Games.Notify("jewel-daily")
    end
    newGame(true)
    game.day = today()
    game.over, game.score = true, st.best or 0
    win.shown, win.target = game.score, game.score
    game.fresh = true
    game.lit = 3
    game.card = { title = "Today's puzzle is done", tone = (st.stars or 0) > 0 and "win" or nil, big = commas(st.best or 0), stars = st.stars or 0,
        lines = { "Next puzzle in " .. nextIn() }, buttons = { { "Guild", toBoard }, { "Practice", repeatBoard }, { "Free play", toFree } } }
    paintHud()
    showCard(game)
end
JC.LockedDaily = lockedDaily

local function useMode(mode)
    local daily = mode == "daily"
    local keep = games[mode]
    if keep and daily and keep.day ~= today() then keep = nil end
    if daily and (not keep or keep.over) and store().dailyState then
        if game then calm() end
        letGo(game)
        lockedDaily()
        games.daily = game
        win.restart:Hide()
        return
    end
    win.restart:SetShown(not daily)
    if keep == game and game then
        if game.over then showCard(game) end
        return
    end
    if not keep then newGame(daily) game.day = today() return end
    calm()
    letGo(game)
    game = keep
    win.shown, win.target = game.score, game.score
    win.hud:Set("score", commas(game.score))
    -- Releasing a tab removes its dying sprites. Leave the clearing state
    -- intact so the next step still refills the holes and resolves cascades.
    if game.over then showCard(game) else win.result:Close() end
    game.fresh = true
    paintHud()
end

local function endGame()
    local g = game
    g.over = true
    calm()
    local stars = starsFor(g.score)
    local card = { title = stars == 3 and "Flawless!" or stars == 2 and "Well cut!" or stars == 1 and "Not bad!" or "Out of moves",
        tone = stars > 0 and "win" or nil, big = commas(g.score), stars = stars }
    if g.practice then
        card.title = "Practice"
        card.lines = { Addon.Tr("Your best: %d"):format(max(g.score, g.practice)) }
        card.buttons = { { g.daily and "Free play" or "New game", g.daily and toFree or again }, { "Practice", repeatBoard } }
    elseif not g.daily then
        local s = store()
        if g.score > (s.bestFree or 0) then
            s.bestFree = g.score
            card.best = true
            card.lines = { "Your best free play yet." }
        else
            card.lines = { "Your best: " .. commas(s.bestFree) }
        end
        card.buttons = { { "Practice", repeatBoard }, { "Play again", again } }
    elseif g.day ~= today() then
        card.lines = { "That puzzle has ended. Today's is ready." }
        card.buttons = { { "Free play", toFree } }
    else
        local s = store()
        s.played = (s.played or 0) + 1
        card.best = g.score > (s.bestEver or 0) and (s.bestEver or 0) > 0 and "Best ever!" or nil
        s.bestEver = max(s.bestEver or 0, g.score)
        s.best, s.stars, s.dailyState, s.dailyScore = g.score, stars, "done", g.score
        share(true)
        card.lines = { "Next puzzle in " .. nextIn() }
        card.buttons = { { "Guild", toBoard }, { "Practice", repeatBoard }, { "Free play", toFree } }
    end
    if (g.longest or 0) >= 2 then
        card.lines[#card.lines+1] = "Best chain x" .. g.longest
    end
    if g.bestTurn then card.lines[#card.lines + 1] = Addon.Tr("Best move +%s"):format(commas(g.bestTurn)) end
    g.card = card
    showCard(g)
    snd("end")
    paintHud()
    Games.Notify("jewel")
    Games.Notify("jewel-daily")
end

local function resolve(swapped, metaKind, forced)
    local g = game
    local points, doomed = clearRuns(swapped)
    if not points and not forced then return false end
    doomed = doomed or {}
    if forced then for gem, p in pairs(forced) do doomed[gem] = p end end
    local more, gone = blast(doomed, metaKind)
    g.chain = g.chain + 1
    g.longest = max(g.longest or 0, g.chain)
    local total = ((points or 0) + more) * g.chain
    g.score = g.score + total
    g.turnScore = (g.turnScore or 0) + total
    g.bestTurn = max(g.bestTurn or 0, g.turnScore)
    if g.daily and not g.practice and g.day == today() then store().dailyScore = g.score end
    local sx, sy, n = 0, 0, 0
    for _, e in ipairs(gone) do
        local x, y = cellXY(e[2], e[3])
        sx, sy, n = sx + x, sy + y, n + 1
        e[1].die = 0
        g.dying[#g.dying + 1] = e[1]
    end
    if n > 0 then popup(sx / n, sy / n, (g.chain > 1 and ("x%d  "):format(g.chain) or "") .. commas(total), g.chain > 1 and C.good or C.quest) end
    JC.Burst(gone, g.fx, g.chain, (g.made or 0) > 0)
    for _, cut in ipairs(g.cuts or {}) do
        local gem, kind = cut[1], cut[4]
        local col = kind == "meta" and META_GOLD or (gem.k > 0 and GEMS[gem.k][2]) or WHITE
        popup(cut[2], cut[3] - CELL * 0.6, CUT_NAME[kind] or "", col)
    end
    g.fx, g.made, g.cuts = {}, 0, nil
    g.state = "clearing"
    paintHud()
    return true
end

local function trySwap(c1, r1, c2, r2)
    local g = game
    if g.over or g.state ~= "idle" then return end
    if abs(c1 - c2) + abs(r1 - r2) ~= 1 then return end
    local a, b = at(c1, r1), at(c2, r2)
    if not (a and b) then return end
    calm()
    g.grid[c1][r1], g.grid[c2][r2] = b, a
    g.swap = { c1, r1, c2, r2, a = a, b = b }
    aim()
    tween(a) tween(b)
    snd("swap")
    g.state = "swapping"
    wake()
end

local function drag(g)
    local p = g.press
    if not p or g.state ~= "idle" or g.over then return false end
    local x, y = JC.Cursor()
    if not x then return false end
    local c, r = p[1], p[2]
    local cx, cy = cellXY(c, r)
    local dx, dy = x - cx, y - cy
    if max(abs(dx), abs(dy)) <= CELL * 0.55 then return false end
    if max(abs(x - p[3]), abs(y - p[4])) < 5 then return false end
    g.press = nil
    if abs(dx) > abs(dy) then trySwap(c, r, c + (dx > 0 and 1 or -1), r)
    else trySwap(c, r, c, r + (dy > 0 and 1 or -1)) end
    return g.state == "swapping"
end

local function afterSwap()
    local g = game
    local sw = g.swap
    local a, b = sw.a, sw.b
    g.chain, g.turnScore = 0, 0
    local works = false
    if a.sp == "meta" or b.sp == "meta" then
        local meta, other = (a.sp == "meta") and a or b, (a.sp == "meta") and b or a
        local mc, mr = (meta == a) and sw[3] or sw[1], (meta == a) and sw[4] or sw[2]
        local forced = { [meta] = { mc, mr } }
        if other.sp == "meta" then
            for x = 1, N do for y = 1, N do forced[at(x, y)] = { x, y } end end
        end
        works = resolve(nil, other.k > 0 and other.k or nil, forced)
    elseif a.sp and b.sp then
        works = resolve(nil, nil, { [a] = { sw[3], sw[4] }, [b] = { sw[1], sw[2] } })
    else
        works = resolve(sw)
    end
    if works then
        g.moves = g.moves - 1
        if g.daily and not g.practice and g.day == today() then
            local st = store()
            local first = not st.dailyState
            st.dailyState = st.dailyState or "started"
            st.dailyScore = g.score
            if first then Games.Notify("jewel-daily") end
        end
        paintHud()
    else
        g.grid[sw[1]][sw[2]], g.grid[sw[3]][sw[4]] = a, b
        aim()
        tween(a, 0.2) tween(b, 0.2)
        snd("bad")
        g.state = "unswap"
    end
    g.swap = nil
end

-- One pass over everything that can move. It runs only while something is moving: when the board
-- is still and every effect has finished, the loop switches itself off until the next click.
local function step(dt)
    local g = game
    if not g or win.mode == "board" or not win:IsVisible() then if loop then loop:Stop() end return end
    local motion = Games.Motion()
    local busy, moving = false, false
    local grid = g.grid
    for c = 1, N do
        local col = grid[c]
        for r = 1, N do
            local gem = col and col[r]
            if gem then
                local f = gem.frame
                if not f then f = frameFor(gem) placeFrame(gem) end
                local moved = false
                if not motion then
                    if gem.tw or gem.x ~= gem.tx or gem.y ~= gem.ty or gem.cut or gem.glint or gem.squash then
                        gem.x, gem.y, gem.tw, gem.delay, gem.vy = gem.tx, gem.ty, nil, nil, 0
                        gem.cut, gem.glint, gem.squash = nil, nil, nil
                        f.flash:SetAlpha(0)
                        sizeGem(f, 1)
                        moved = true
                    end
                elseif gem.delay and gem.delay > 0 then
                    gem.delay = gem.delay - dt
                elseif gem.tw then
                    local tw = gem.tw
                    tw.t = tw.t + dt
                    local k = min(1, tw.t / tw.d)
                    local e = k < 0.5 and 2 * k * k or 1 - 2 * (1 - k) * (1 - k)
                    gem.x, gem.y = tw.x0 + (gem.tx - tw.x0) * e, tw.y0 + (gem.ty - tw.y0) * e
                    sizeGem(f, 1 + 0.12 * sin(k * math.pi))
                    if k >= 1 then gem.tw = nil gem.x, gem.y = gem.tx, gem.ty end
                    moved = true
                elseif gem.y ~= gem.ty or (gem.vy or 0) ~= 0 or gem.x ~= gem.tx then
                    gem.x = gem.tx
                    gem.vy = (gem.vy or 0) + 2600 * dt
                    gem.y = gem.y + gem.vy * dt
                    if gem.y >= gem.ty then
                        gem.y = gem.ty
                        if gem.vy > 320 then gem.vy = -gem.vy * 0.18 gem.squash = 0.12 else gem.vy = 0 end
                    end
                    moved = true
                end
                if moved then placeFrame(gem) end
                if gem.squash then
                    busy = true
                    gem.squash = gem.squash - dt
                    if gem.squash <= 0 then gem.squash = nil sizeGem(f, 1) else sizeGem(f, 1, gem.squash) end
                end
                if gem.cut then
                    busy = true
                    gem.cut = gem.cut + dt
                    local k = gem.cut / 0.45
                    if k >= 1 then
                        gem.cut = nil
                        f.flash:SetAlpha(0)
                        sizeGem(f, 1)
                    else
                        f.flash:SetAlpha(0.9 * (1 - k))
                        sizeGem(f, 1 + 0.35 * sin(k * math.pi))
                    end
                end
                if gem.glint then
                    busy = true
                    gem.glint = gem.glint + dt
                    local k = gem.glint / 0.35
                    if k >= 1 then gem.glint = nil end
                    if not gem.cut then f.flash:SetAlpha(k < 1 and 0.55 * sin(k * math.pi) or 0) end
                end
                if gem.tw or gem.x ~= gem.tx or gem.y ~= gem.ty or (gem.vy or 0) ~= 0 or (gem.delay or 0) > 0 then moving = true end
            end
        end
    end
    local dying = g.dying
    for i = #dying, 1, -1 do
        busy = true
        local gem = dying[i]
        gem.die = motion and (gem.die + dt) or 0.28
        local f = gem.frame
        local t = gem.die
        if f and gem.mergeTo then
            local e = min(1, t / 0.24)
            e = e * e
            gem.x = gem.x + (gem.mergeTo[1] - gem.x) * e
            gem.y = gem.y + (gem.mergeTo[2] - gem.y) * e
            placeFrame(gem)
        end
        if f then
            if t < 0.08 then
                f.flash:SetAlpha(t / 0.08)
                sizeGem(f, 1 + 0.2 * t / 0.08)
            else
                local k = min(1, (t - 0.08) / 0.2)
                f.flash:SetAlpha(1 - k)
                sizeGem(f, 1.2 * (1 - k) + 0.05)
                f:SetAlpha(1 - k * k)
            end
        end
        if t >= 0.28 then release(gem) table.remove(dying, i) end
    end
    if JC.Animate(dt) then busy = true end
    if stepPopups(dt) then busy = true end
    if moving then return end
    if g.state == "swapping" then afterSwap()
    elseif g.state == "unswap" then g.state = "idle"
    elseif g.state == "clearing" then
        if #g.dying == 0 then settle() aim() g.state = "falling" end
    elseif g.state == "falling" then
        if not resolve() then
            g.state = "idle"
            g.pace[MOVES-g.moves] = g.score
            if g.moves <= 0 and not g.over then endGame() return end
            if not g.over and not findMove() then
                reshuffle()
                popup(BOARD / 2, BOARD / 2, "No moves left. Reshuffled!", LIGHT)
                for c = 1, N do for r = 1, N do look(at(c, r)) end end
            end
        end
    end
    if g.state ~= "idle" then return end
    -- dragging a gem: watch the cursor only while the button is held
    if g.press and not g.over then
        if IsMouseButtonDown and IsMouseButtonDown("LeftButton") then
            busy = true
            if drag(g) then return end
        else
            g.press = nil
        end
    end
    if not g.over then
        -- the picked gem swells and shrinks a little while it waits
        if g.sel and motion and g.selAge < 1.2 then
            g.selAge = g.selAge + dt
            busy = true
            local gem = at(g.sel[1], g.sel[2])
            if gem and gem.frame and not gem.squash and not gem.cut then sizeGem(gem.frame, 1 + max(0, 1 - g.selAge/1.2) * (0.08 + 0.07 * sin(g.selAge * 10))) end
        end
        local h = g.hint
        if h and motion and g.hintAge < 1.8 then
            g.hintAge = g.hintAge + dt
            busy = true
            local a, b = at(h[1], h[2]), at(h[3], h[4])
            local k = g.hintAge < 1.8 and max(0, sin(g.hintAge * 7)) * 4 or 0
            local dx, dy = (h[3] - h[1]) * k, (h[4] - h[2]) * k
            if a and a.frame then a.frame:ClearAllPoints() a.frame:SetPoint("CENTER", win.board, "TOPLEFT", a.x + dx, -(a.y + dy)) end
            if b and b.frame then b.frame:ClearAllPoints() b.frame:SetPoint("CENTER", win.board, "TOPLEFT", b.x - dx, -(b.y - dy)) end
        end
        armHint()
    end
    if not busy then loop:Stop() end
end

function JC.Cursor()
    local scale = win.board:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local left, top = win.board:GetLeft(), win.board:GetTop()
    if not (left and top) then return nil end
    return cx / scale - left, top - cy / scale
end
local function cellAtCursor()
    local x, y = JC.Cursor()
    if not x then return nil end
    local c, r = floor(x / CELL) + 1, floor(y / CELL) + 1
    if c < 1 or c > N or r < 1 or r > N then return nil end
    return c, r, x, y
end

local function onDown()
    local g = game
    if not g or g.over or g.state ~= "idle" then return end
    local c, r, x, y = cellAtCursor()
    if not c then return end
    clearHint()
    for i = 1, #popups do
        local p = popups[i]
        if p.on then p.on = nil p:Hide() end
    end
    if win.wordAge then win.wordAge = nil win.wordBox:Hide() end
    if g.sel and abs(g.sel[1] - c) + abs(g.sel[2] - r) == 1 then
        local sc, sr = g.sel[1], g.sel[2]
        deselect()
        return trySwap(sc, sr, c, r)
    end
    -- a second click on the picked gem lets it go (unless it turns into a drag)
    g.unpick = g.sel and g.sel[1] == c and g.sel[2] == r or nil
    if not g.unpick then select(c, r) end
    g.pressBox = g.pressBox or {}
    g.pressBox[1], g.pressBox[2], g.pressBox[3], g.pressBox[4] = c, r, x, y
    g.press = g.pressBox
    wake()
end

local ROW = 24
local COLS = { { 6, 22, "RIGHT", "#" }, { 36, 170, "LEFT", "Player" }, { 210, 92, "RIGHT", "Score" }, { 310, 54, "RIGHT", "Stars" } }
local lb
local function cell(parent, c, size, color)
    local t = Kit.Text(parent, size or "small", color or C.text, c[3])
    t:SetPoint("LEFT", c[1], 0)
    t:SetWidth(c[2])
    return t
end
local function newRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(ROW)
    r.stripe = r:CreateTexture(nil, "BACKGROUND")
    r.stripe:SetAllPoints()
    r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.hl:SetAllPoints()
    r.cells = {}
    for k, c in ipairs(COLS) do r.cells[k] = cell(r, c, "small", k == 1 and C.dim or C.text) end
    return r
end
local function fillRow(r, i, e)
    r.stripe:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.035 or 0)
    r.hl:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], e.me and 0.16 or 0)
    r.cells[1]:SetText(tostring(i))
    r.cells[2]:SetText(paint(e.name))
    r.cells[3]:SetText(e.s > 0 and commas(e.s) or FDJ.Paint("dim", "–"))
    r.cells[4]:SetText(e.st and e.st > 0 and FDJ.Paint("quest", tostring(e.st) .. " / 3") or FDJ.Paint("dim", "–"))
end
local function pinMe()
    if not (lb and lb.myIndex) then if lb then lb.pin:Hide() end return end
    local top, h = lb.list:GetVerticalScroll() or 0, lb.list:GetHeight() or 0
    local y = (lb.myIndex - 1) * ROW
    lb.pin:SetShown(y < top - 1 or y + ROW > top + h + 1)
end

local function buildBoard(p)
    lb = p
    local card = CreateFrame("Frame", nil, p)
    card:SetPoint("TOPLEFT", 20, -12)
    card:SetPoint("TOPRIGHT", -20, -12)
    card:SetHeight(58)
    Kit.Fill(card, C.field, 0.95)
    Kit.Edge(card, C.borderDim)
    local bar = card:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMLEFT", 1, 1)
    bar:SetWidth(3)
    Kit.Paint(bar, C.accent)
    local cap = Kit.Text(card, "small", C.muted, "LEFT")
    cap:SetPoint("TOPLEFT", 16, -12)
    cap:SetText("YOUR BEST TODAY")
    p.mine = Kit.Text(card, "small", C.text, "LEFT")
    p.mine:SetPoint("TOPLEFT", cap, "BOTTOMLEFT", 0, -6)
    p.big = Kit.Text(card, "title", C.white, "RIGHT")
    p.big:SetPoint("RIGHT", -14, 0)
    p.guild = Kit.Text(p, "small", C.muted, "LEFT")
    p.guild:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -14)
    p.guild:SetWidth(380)
    p.guild:SetWordWrap(false)
    local head = CreateFrame("Frame", nil, p)
    head:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -34)
    head:SetPoint("TOPRIGHT", card, "BOTTOMRIGHT", 0, -34)
    head:SetHeight(18)
    for _, c in ipairs(COLS) do cell(head, c, "tiny", C.muted):SetText(c[4]:upper()) end
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    box:SetPoint("BOTTOMRIGHT", -20, 40)
    Kit.Fill(box, C.field, 0.6)
    Kit.Edge(box, C.borderDim)
    p.list = Kit.Scroller(box)
    p.list:SetPoint("TOPLEFT", 1, -1)
    p.list:SetPoint("BOTTOMRIGHT", -1, 1)
    p.list:HookScript("OnVerticalScroll", pinMe)
    p.list:HookScript("OnSizeChanged", pinMe)
    p.rows = {}
    local pin = newRow(box)
    pin:SetPoint("BOTTOMLEFT", 1, 1)
    pin:SetPoint("BOTTOMRIGHT", -1, 1)
    pin:SetFrameLevel(p.list:GetFrameLevel() + 5)
    local under = pin:CreateTexture(nil, "BACKGROUND", nil, -1)
    under:SetAllPoints()
    Kit.Paint(under, C.frame, 0.98)
    local line = pin:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    Addon.UIKit.PixelLine(line)
    Kit.Paint(line, C.accent, 0.6)
    pin:Hide()
    p.pin = pin
    p.empty = Kit.Text(box, "small", C.dim, "CENTER")
    p.empty:SetPoint("CENTER")
    p.empty:SetWidth(320)
    p.empty:SetWordWrap(true)
    p.note = Kit.Text(p, "tiny", C.dim, "LEFT")
    p.note:SetPoint("BOTTOMLEFT", 20, 14)
    p.note:SetWidth(380)
    p:SetScript("OnShow", function() refreshBoard() end)
end

function refreshBoard()
    local p = lb
    if not (p and p:IsVisible()) then return end
    local s = store()
    p.big:SetText(commas(s.best or 0))
    p.mine:SetText(Addon.Tr("%s   ·   best ever %s   ·   %d played"):format(s.stars and s.stars > 0 and FDJ.Paint("quest", Addon.Tr("%d / 3 stars"):format(s.stars)) or FDJ.Paint("dim", Addon.Tr("no stars yet")), commas(s.bestEver or 0), s.played or 0))
    local guildName = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    local roster = guildName and Games.Roster() or { full = {}, firsts = {} }
    local myName = plain(me()) or "?"
    local list = { { name = Games.Name(me()) or "?", s = s.best or 0, st = s.stars, me = true } }
    for k, e in pairs(s.guild) do
        if e.day == s.day and Games.InRoster(roster, k) and k ~= myName then list[#list + 1] = { name = e.full or k, s = e.s, st = e.st } end
    end
    table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.name < b.name end)
    p.myIndex = nil
    for i, e in ipairs(list) do
        local r = p.rows[i]
        if not r then
            r = newRow(p.list.content)
            r:SetPoint("LEFT")
            r:SetPoint("RIGHT", p.list, "RIGHT")
            r:SetPoint("TOP", 0, -(i - 1) * ROW)
            p.rows[i] = r
        end
        fillRow(r, i, e)
        r:Show()
        if e.me then p.myIndex = i fillRow(p.pin, i, e) end
    end
    for i = #list + 1, #p.rows do p.rows[i]:Hide() end
    p.list:SetContentHeight(#list * ROW + 2)
    p.guild:SetText(Addon.Tr("GUILD LEADERBOARD  ·  DAILY #%d"):format(Games.Number(s.day)) .. (guildName and ("  ·  " .. guildName:upper()) or ""))
    p.empty:SetText(not guildName and "Join a guild to see its leaderboard." or (#list <= 1 and "No one else in your guild has played today's puzzle yet.") or "")
    p.note:SetText("Today's best scores. New puzzle in " .. nextIn() .. ".")
    pinMe()
end

local function starTex(parent, size)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetTexture(TEX .. (size > 24 and "ui-star-64" or "ui-star-32"))
    t:SetSize(size, size)
    return t
end

local HELP = {
    "Swap two gems to line up three or more.",
    "Click a gem and then its neighbour, or drag it.",
    "Match four or more to make a special gem.",
    "You get " .. MOVES .. " moves.",
}
local LEGEND = {
    { "Prismatic", "4 in a row", "Line up 4 to make one. It clears a whole line." },
    { "Volatile", "L or T shape", "Match an L or T to make one. It blows up nearby gems." },
    { "Meta", "5 in a row", "Line up 5 to make one. Swap it to clear a whole colour." },
}

local function legendIcon(parent, i)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(28, 28)
    local col = i == 1 and GEMS[2][2] or i == 2 and GEMS[1][2] or WHITE
    local glow = b:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture(TEX .. "ui-disc")
    glow:SetPoint("CENTER")
    glow:SetSize(30, 30)
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(col[1], col[2], col[3], 0.4)
    local gem = b:CreateTexture(nil, "ARTWORK")
    gem:SetPoint("CENTER")
    gem:SetSize(22, 22)
    gem:SetTexture(i == 1 and GEMS[2][1] or i == 2 and GEMS[1][1] or META_ICON)
    local over = b:CreateTexture(nil, "OVERLAY")
    over:SetPoint("CENTER")
    over:SetBlendMode("ADD")
    if i == 1 then
        over:SetTexture(ART .. "band",nil,nil,"TRILINEAR")
        over:SetVertexColor(1, 1, 1, 0.8)
        over:SetSize(24, 24)
    else
        over:SetTexture(ART .. "volatile",nil,nil,"TRILINEAR")
        over:SetSize(27, 27)
        over:SetVertexColor(col[1], col[2], col[3], 0.95)
    end
    return b
end

local function build()
    local BW = BOARD
    local f = Kit.Window("FojjiCoreJewel", "Jewelcrafter", BW + 48, 588)
    f:SetFrameStrata("DIALOG")
    win = f
    JC.win = f
    sound.frame = f
    Games.Dress(f, "jewel")
    -- Only free play can be ended (it deals a fresh board, unscored). The daily puzzle is one go a
    -- day: ending it would either throw that go away or hand out a second one.
    Games.HeaderTools(f, { help = HELP, sound = { On = JC.SoundsOn, Set = JC.SetSounds }, endGame = {
        active = function()
            local g = game
            return g ~= nil and f.mode == "free" and not g.daily and not g.over and (g.moves < MOVES or g.score > 0)
        end,
        finish = function() newGame(false) end,
        ask = "End this game? It won't be scored.",
        tip = "Stop this game and deal a fresh board. It won't be scored.",
    } })
    local play = CreateFrame("Frame", nil, f)
    play:SetPoint("TOPLEFT", 0, -74)
    play:SetPoint("BOTTOMRIGHT")
    local board = CreateFrame("Frame", nil, f)
    board:Hide()
    board:SetPoint("TOPLEFT", 0, -74)
    board:SetPoint("BOTTOMRIGHT")

    -- score on the left, the star track in the middle, moves on the right
    local hud = Games.Hud(play, { { "SCORE", "score", "LEFT" }, { "MOVES", "moves", "RIGHT" } })
    hud:SetPoint("TOPLEFT", 24, -4)
    hud:SetPoint("TOPRIGHT", -24, -4)
    f.hud = hud
    f.movesPulse = loopAlpha(hud.blocks.moves.value, 1, 0.4, 0.45)
    f.lastMoves = {}
    for i = 1, 5 do
        local gem = hud:CreateTexture(nil, "ARTWORK")
        gem:SetTexture(CORNER_ICON,nil,nil,"TRILINEAR")
        gem:SetPoint("BOTTOMRIGHT", -34 - 10*(5-i), 8)
        gem:SetSize(11,11)
        gem:Hide()
        f.lastMoves[i] = gem
    end
    f.barW = 150
    local track = hud:CreateTexture(nil, "ARTWORK")
    track:SetSize(f.barW, 6)
    track:SetPoint("CENTER", hud, "CENTER", 0, -10)
    track:SetColorTexture(1, 1, 1, 0.12)
    f.barFill = hud:CreateTexture(nil, "ARTWORK", nil, 1)
    f.barFill:SetHeight(6)
    f.pace = hud:CreateTexture(nil, "OVERLAY")
    f.pace:SetColorTexture(1,1,1,1)
    f.pace:SetSize(3,10)
    f.pace:Hide()
    f.barFill:SetPoint("LEFT", track, "LEFT")
    f.barFill:SetColorTexture(1, 1, 1, 1)
    if f.barFill.SetGradient and CreateColor then
        f.barFill:SetGradient("HORIZONTAL", CreateColor(0.62, 0.40, 1.0, 1), CreateColor(1.0, 0.80, 0.30, 1))
    else
        Kit.Paint(f.barFill, C.quest)
    end
    f.stars = {}
    for i, t in ipairs(STARS) do
        local st = starTex(hud, 18)
        st:SetPoint("CENTER", track, "LEFT", f.barW * t / STARS[3], 14)
        f.stars[i] = st
    end

    local bd = CreateFrame("Frame", nil, play)
    bd:SetSize(BW, BW)
    bd:SetPoint("TOPLEFT", 24, -54)
    f.boardAt = { 24, -54 }
    if bd.SetClipsChildren then bd:SetClipsChildren(true) end
    Kit.Fill(bd, C.shadow, 0.55)
    Kit.Edge(bd, { 0.86, 0.68, 0.30 }, 0.85)
    -- a velvet socket for every cell, two shades in a checker
    for c = 1, N do for r = 1, N do
        local t = bd:CreateTexture(nil, "BACKGROUND", nil, 1)
        t:SetSize(CELL, CELL)
        t:SetPoint("TOPLEFT", (c - 1) * CELL, -(r - 1) * CELL)
        t:SetTexture(ART .. "socket",nil,nil,"TRILINEAR")
        if (c + r) % 2 == 0 then t:SetVertexColor(.42, .36, .62, 1) else t:SetVertexColor(.30, .27, .46, 1) end
    end end
    -- a soft glow around the board and a gem on each corner
    local halo = play:CreateTexture(nil, "BACKGROUND", nil, 4)
    halo:SetTexture(TEX .. "glow-soft")
    halo:SetBlendMode("ADD")
    halo:SetVertexColor(0.70, 0.45, 1.0, 0.45)
    halo:SetPoint("TOPLEFT", bd, "TOPLEFT", -40, 40)
    halo:SetPoint("BOTTOMRIGHT", bd, "BOTTOMRIGHT", 40, -40)
    for _, corner in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
        local g = play:CreateTexture(nil, "OVERLAY", nil, 6)
        g:SetTexture(CORNER_ICON)
        g:SetSize(14, 14)
        g:SetPoint("CENTER", bd, corner, 0, 0)
    end
    f.board = bd
    f.fx = CreateFrame("Frame", nil, bd)
    f.fx:SetAllPoints(bd)
    f.fx:SetFrameLevel(bd:GetFrameLevel() + 25)
    f.flash = f.fx:CreateTexture(nil, "OVERLAY", nil, 1)
    f.flash:SetAllPoints(bd)
    f.flash:SetColorTexture(1, 1, 1, 1)
    f.flash:SetBlendMode("ADD")
    f.flash:Hide()
    -- the chain word, on its own patch of shade
    f.wordBox = CreateFrame("Frame", nil, f.fx)
    f.wordBox:SetSize(10, 10)
    f.wordBox:SetPoint("CENTER", bd, "CENTER", 0, 0)
    f.wordBox:SetFrameLevel(f.fx:GetFrameLevel() + 3)
    for i = 1, 2 do
        local shade = f.wordBox:CreateTexture(nil, "ARTWORK", nil, i)
        shade:SetTexture(TEX .. "glow-soft")
        shade:SetVertexColor(0, 0, 0, 0.9)
        shade:SetSize(330 - i * 40, 96 - i * 12)
        shade:SetPoint("CENTER", 0, 30)
    end
    f.word = Kit.Text(f.wordBox, 34, C.white, "CENTER")
    f.word:SetPoint("CENTER", 0, 30)
    f.word:SetDrawLayer("OVERLAY", 7)
    if f.word.SetShadowOffset then f.word:SetShadowOffset(2, -2) f.word:SetShadowColor(0, 0, 0, 1) end
    f.wordBox:Hide()

    -- Keep suggested swaps easy to see after two short nudges. These
    -- rings remain still, including when motion is reduced.
    local function hintRing()
        local tex = f.fx:CreateTexture(nil, "OVERLAY")
        tex:SetTexture(TEX .. "ui-ring", nil, nil, "TRILINEAR")
        tex:SetSize(CELL-3, CELL-3)
        tex:SetVertexColor(.34, .97, 1, .94)
        tex:SetBlendMode("ADD")
        tex:Hide()
        return tex
    end
    f.haloA, f.haloB = hintRing(), hintRing()
    f.choices = {}
    for i = 1, 4 do
        local t = f.fx:CreateTexture(nil, "OVERLAY", nil, 1)
        t:SetTexture(Games.Media .. "gd-chevron",nil,nil,"TRILINEAR")
        t:Hide()
        t.socket = bd:CreateTexture(nil, "BORDER", nil, 1)
        t.socket:SetTexture(ART .. "socket",nil,nil,"TRILINEAR")
        t.socket:SetSize(CELL,CELL)
        t.socket:Hide()
        t.shade = f.fx:CreateTexture(nil, "ARTWORK")
        t.shade:SetTexture(TEX .. "glow-soft")
        t.shade:SetVertexColor(.015,.02,.10,.95)
        t.shade:SetSize(31,31)
        t.shade:SetPoint("CENTER",t)
        t.shade:Hide()
        f.choices[i] = t
    end
    -- the picked gem: a glowing gold socket that breathes
    f.sel = CreateFrame("Frame", nil, bd)
    f.sel:SetSize(CELL, CELL)
    f.sel:SetFrameLevel(bd:GetFrameLevel() + 30)
    local selGlow = f.sel:CreateTexture(nil, "BACKGROUND")
    selGlow:SetTexture(TEX .. "jewel-cell")
    selGlow:SetAllPoints()
    selGlow:SetVertexColor(1, 0.85, 0.40, 1)
    selGlow:SetBlendMode("ADD")
    local selRing = f.sel:CreateTexture(nil, "OVERLAY")
    selRing:SetTexture(ART .. "selring",nil,nil,"TRILINEAR")
    selRing:SetPoint("CENTER")
    selRing:SetSize(CELL + 10, CELL + 10)
    selRing:SetVertexColor(1, 0.85, 0.40, 1)
    selRing:SetBlendMode("ADD")
    local breathe = loopAlpha(selGlow, 1, 0.55, 0.5)
    local breathe2 = loopAlpha(selRing, 0.9, 0.5, 0.5)
    f.sel:SetScript("OnShow", function() if Games.Motion() then breathe:Play() breathe2:Play() end end)
    f.sel:SetScript("OnHide", function() breathe:Stop() breathe2:Stop() end)
    f.sel:Hide()

    bd:EnableMouse(true)
    bd:SetScript("OnMouseDown", function(_, button) if button == "LeftButton" then onDown() end end)
    bd:SetScript("OnMouseUp", function(_, button)
        local g = game
        if button ~= "LeftButton" or not g or drag(g) then return end
        if g.unpick and g.state == "idle" then deselect() end
        g.press, g.unpick = nil, nil
    end)

    f.result = Games.ResultCard(bd)

    -- under the board: what the special gems are, then the mode line and the button
    local foot = CreateFrame("Frame", nil, play)
    foot:SetPoint("TOPLEFT", bd, "BOTTOMLEFT", 0, -8)
    foot:SetPoint("TOPRIGHT", bd, "BOTTOMRIGHT", 0, -8)
    foot:SetHeight(76)
    Games.Panel(foot, "dark")
    local third = BW / 3
    for i, def in ipairs(LEGEND) do
        local cellF = CreateFrame("Frame", nil, foot)
        cellF:SetSize(third + (i == 2 and 12 or -12), 34)
        local offset = i == 1 and 0 or i == 2 and -8 or 8
        cellF:SetPoint("TOPLEFT", (i - 1) * third + 2 + offset, -4)
        local icon = legendIcon(cellF, i)
        icon:SetPoint("LEFT", 6, 0)
        local name = Kit.Text(cellF, 11, C.white, "LEFT")
        name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 6, -1)
        name:SetText(def[1])
        local how = Kit.Text(cellF, 11, LIGHT, "LEFT")
        how:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
        how:SetText(def[2])
        cellF:EnableMouse(true)
        cellF:SetScript("OnEnter", function(self) Kit.Tip(self, def[1] .. " gem", def[3]) end)
        cellF:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    local split = foot:CreateTexture(nil, "ARTWORK")
    split:SetPoint("TOPLEFT", 8, -41)
    split:SetPoint("TOPRIGHT", -8, -41)
    Addon.UIKit.PixelLine(split)
    Kit.Paint(split, C.borderDim)
    f.sub = Kit.Text(foot, 11, LIGHT, "LEFT")
    f.sub:SetPoint("BOTTOMLEFT", 10, 12)
    f.sub:SetWidth(BW - 120)
    local restart = Kit.Button(foot, "New game", 90, 24, function() if game and not game.daily then newGame(false) end end)
    f.restart = restart
    restart:SetPoint("BOTTOMRIGHT", -6, 5)

    loop = Games.Loop(f, step)
    local function resumeBoard()
        if f.mode == "board" or not f:IsVisible() then return end
        wake()
        if not f.twinkleTicker and Games.Motion() then f.twinkleTicker = C_Timer.NewTicker(GLINT_EVERY, twinkle) end
    end
    f.resumeBoard = resumeBoard
    f:HookScript("OnShow", resumeBoard)
    f:HookScript("OnHide", function()
        loop:Stop()
        if f.twinkleTicker then f.twinkleTicker:Cancel() f.twinkleTicker = nil end
        if game then calm() end
    end)

    buildBoard(board)
    f.tabs = Kit.Tabs(f, { { "daily", "Daily puzzle" }, { "free", "Free play" }, { "board", "Guild leaderboard" } }, function(k)
        f.mode = k
        play:SetShown(k ~= "board")
        board:SetShown(k == "board")
        if k == "board" then
            if game then calm() end
            loop:Stop()
            if f.twinkleTicker then f.twinkleTicker:Cancel() f.twinkleTicker = nil end
            refreshBoard()
        else
            useMode(k)
            resumeBoard()
        end
    end)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -70)
    rule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)
    Games.Window(f, "jewel")
    return f
end

-- JC.Open("daily" | "free") shows the window on that tab; with no mode it comes back as it was left
function JC.Open(mode)
    if mode ~= "daily" and mode ~= "free" then mode = nil end
    local fresh = not win
    if fresh then
        build()
        win.tabs:Select(mode or "free")
    elseif mode and win.mode ~= mode then
        win.tabs:Select(mode)
    end
    if not win:IsShown() then
        win:Show()
    elseif fresh then
        -- a new window is already on screen: start what Show would have started
        win.resumeBoard()
    end
    if win.Raise then win:Raise() end
end
function JC.Toggle(mode)
    if win and win:IsShown() and (not mode or win.mode == mode) then win:Hide() return end
    JC.Open(mode)
end

local function tile(t, gemIndex)
    if t.jewelArt then return end
    t.jewelArt = true
    local icon = t:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(GEMS[gemIndex][1])
    icon:SetSize(32, 32)
    icon:SetPoint("CENTER")
end
local function modeWord(arg)
    arg = type(arg) == "string" and arg:lower() or ""
    if arg:find("daily") or arg:find("today") then return "daily" end
    if arg:find("free") then return "free" end
end
Games.Register({
    key = "jewel", name = "Jewelcrafter", category = "arcade", order = 10, players = "1",
    desc = "Swap gems, set off chains and chase three stars.",
    slash = { "jewel", "jc", "gems" }, cover = "cover-jewel", theme = "jewel",
    draw = function(t) tile(t, 1) end,
    open = function(arg)
        local mode = modeWord(arg)
        if mode then JC.Open(mode) else JC.Toggle(win and win.mode == "daily" and "free" or nil) end
    end,
    isOpen = function() return win ~= nil and win:IsShown() and win.mode ~= "daily" end,
    status = function()
        if not FojjiCoreDB then return nil end
        local s = FojjiCoreDB.jewel
        local best = s and max(s.bestFree or 0, s.bestEver or 0) or 0
        local g = games.free
        local live = g and not g.over and g.moves < MOVES
        return { stat = best > 0 and ("Best " .. commas(best)) or nil, badge = live and "live" or nil }
    end,
})
Games.Register({
    key = "jewel-daily", name = "Jewelcrafter Daily", category = "daily", order = 50, players = "1",
    desc = "You have 25 moves on today’s shared board.",
    slash = { "jeweldaily", "dailyjewel", "dailygems" }, cover = "cover-jewel", theme = "jewel",
    draw = function(t) tile(t, 3) end,
    open = function()
        local was = win and win:IsShown() and win.mode == "daily"
        JC.Toggle("daily")
        if not was and Games.Played then Games.Played("jewel-daily") end
    end,
    isOpen = function() return win ~= nil and win:IsShown() and win.mode == "daily" end,
    status = function()
        if not FojjiCoreDB then return nil end
        local s = store()
        if s.dailyState == "done" then return { stat = "Today " .. commas(s.best or 0), badge = "done" } end
        if s.dailyState == "started" then return { stat = "In progress", badge = "live" } end
        return { stat = (s.bestEver or 0) > 0 and ("Best " .. commas(s.bestEver)) or "Ready to play", badge = "new" }
    end,
})

-- test hooks
function JC._state() return game end
function JC._step(dt) if win and game then step(dt or 0.016) end end
function JC._loop() return loop end
function JC._new(d) newGame(d) end
function JC._swap(c1, r1, c2, r2) trySwap(c1, r1, c2, r2) end
function JC._findMove() return findMove() end
function JC._hint() showHint() end
function JC._try(c1, r1, c2, r2)
    local g = game
    local saved, fx, made, R = g.grid, g.fx, g.made, g.R
    local copy = {}
    for c = 1, N do copy[c] = {} for r = 1, N do local o = saved[c][r] copy[c][r] = o and { k = o.k, sp = o.sp } end end
    g.grid, g.fx, g.made, g.R = copy, {}, 0, function(a) return a or 0.5 end
    local pts = 0
    if swapWorks(c1, r1, c2, r2) then
        copy[c1][r1], copy[c2][r2] = copy[c2][r2], copy[c1][r1]
        local p, doomed = clearRuns({ c1, r1, c2, r2 })
        if p then local more = blast(doomed) pts = p + more + (g.made or 0) * 200 end
    end
    g.grid, g.fx, g.made, g.R = saved, fx, made, R
    return pts
end
