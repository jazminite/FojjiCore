local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local Tables = Games and Games.Tables
if not Tables then return end
local FDJ = Games.Base
local Kit, C = FDJ.Kit, FDJ.Colors
local Stage, DR = Games.Stage, Games.Deathroll
local P = DR.Parts
local MEDIA = Games.Media
local KEY, NAME, snd = Tables.KEY, Tables.NAME, Tables.snd
local GOLD, LOSS, PALE, SOFT, INK = P.GOLD, P.LOSS, P.PALE, P.SOFT, { 1, .95, .86 }
local words, short, say = Stage.Text, Tables.Short, Tables.Say

local BOARD, LEFT, TOP, SPREAD = 476, 211, 50, 340
local SEAT, FACE_Y, FOOT_Y, ROW_Y = { 106, 792 }, 58, 571, 514
local PILE_Y = BOARD + TOP + 32 - ROW_Y
local TT, FX = MEDIA .. "tt-pieces", MEDIA .. "tt-fx"
local HELP = {}
local win, tabs, at, hold, page, menu, band, loop
local seats = {}
local paint, lag, air
local flights, aloft = {}, 0

local function me() return FDJ.PlayerName() end
local function fit(fs, text, size, width, least) return Stage.Fit(fs, say(text), size, width, least) end
local function flat(t, r, g, b, a) t:SetColorTexture(r, g, b, a or 1) return t end

function Tables.Piece(t, n)
    if t.piece == n then return end
    t.piece = n
    local x, y = (n - 1) % 4, n > 4 and .5 or 0
    t:SetTexCoord(x / 4, (x + 1) / 4, y, y + .5)
end
function Tables.NewPiece(parent, size, n, sub)
    local t = parent:CreateTexture(nil, "ARTWORK", nil, sub or 2)
    t:SetTexture(TT, nil, nil, "TRILINEAR")
    t:SetSize(size, size)
    Tables.Piece(t, n or 1)
    return t
end
local MARKS = { ring = 1, spark = 2, crown = 3, burst = 4, frame = 5, halo = 6 }
function Tables.NewMark(parent, kind, size, add, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 1)
    local n = MARKS[kind]
    local x, y = (n - 1) % 4, n > 4 and .5 or 0
    t:SetTexture(FX, nil, nil, "TRILINEAR")
    t:SetTexCoord(x / 4, (x + 1) / 4, y, y + .5)
    t:SetSize(size, size)
    if add then t:SetBlendMode("ADD") end
    t:Hide()
    return t
end
function Tables.Pulse(region, low, secs)
    local g = region:CreateAnimationGroup()
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(low)
    a:SetDuration(secs)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    g:SetLooping("BOUNCE")
    function g:Set(on)
        if on and Games.Motion() then
            if not self:IsPlaying() then self:Play() end
        elseif self:IsPlaying() then self:Stop() end
    end
    return g
end
function Tables.Badge(host, size, font)
    local f = CreateFrame("Frame", nil, host)
    f:SetSize(size, size)
    local t = f:CreateTexture(nil, "ARTWORK")
    t:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\ui-disc", nil, nil, "TRILINEAR")
    t:SetVertexColor(.055, .04, .065, .96)
    t:SetAllPoints()
    f.value = Kit.Text(f, font, INK, "CENTER")
    f.value:SetPoint("CENTER")
    f.value:SetShadowColor(0, 0, 0, .9)
    f.value:SetShadowOffset(1, -1)
    f:Hide()
    return f
end
function Tables.Guides(host, size)
    local f = CreateFrame("Frame", nil, host)
    f:SetAllPoints()
    f.pulse = Tables.Pulse(f, .75, .60)
    f.pool, f.count = {}, 0
    function f:Clear()
        for i = 1, self.count do
            local t = self.pool[i]
            if t.ghost then t.ghost:Hide() end
            t:Hide()
        end
        self.count = 0
        self.pulse:Set(false)
    end
    function f:Add(cell, danger, x, y, piece)
        local k = self.count + 1
        local t = self.pool[k]
        if not t then
            t = Tables.NewMark(self, "frame", size, false, "OVERLAY")
            self.pool[k] = t
        end
        self.count, t.cell = k, cell
        if piece then
            if not t.ghost then
                t.ghost = Tables.NewPiece(self, size - 7, piece)
                t.ghost:SetPoint("CENTER", t)
                t.ghost:SetAlpha(.80)
            end
            Tables.Piece(t.ghost, piece)
            t.ghost:Show()
        end
        if danger then t:SetVertexColor(1, .30, .18) else t:SetVertexColor(1, .85, .32) end
        t:SetPoint("CENTER", host, "BOTTOMLEFT", x, y)
        t:Show()
        if k == 1 then self.pulse:Set(true) end
    end
    return f
end
function Tables.Sparks(host, most, size)
    local S, all = { live = 0 }, {}
    if host.SetClipsChildren then host:SetClipsChildren(true) end
    function S:Burst(x, y, tint, n, speed)
        if not Games.Motion() then return end
        for k = 1, most do
            if n <= 0 then return end
            local s = all[k]
            if not s then
                s = { t = Tables.NewMark(host, "spark", size or 20, true, "OVERLAY", 3), life = 0 }
                all[k] = s
            end
            if s.life <= 0 then
                local a, v = math.random() * 6.283, (speed or 130) * (.5 + math.random())
                s.x, s.y, s.vx, s.vy, s.life = x, y, math.cos(a) * v, math.sin(a) * v + 40, .45 + math.random() * .35
                s.t:SetVertexColor(tint[1], tint[2], tint[3])
                s.t:SetPoint("CENTER", host, "BOTTOMLEFT", x, y)
                s.t:SetAlpha(1)
                s.t:Show()
                self.live, n = self.live + 1, n - 1
            end
        end
    end
    function S:Step(dt)
        if self.live == 0 then return false end
        for _, s in ipairs(all) do
            if s.life > 0 then
                s.life = s.life - dt
                if s.life <= 0 then
                    s.t:Hide()
                    self.live = self.live - 1
                else
                    s.vy = s.vy - 260 * dt
                    s.x, s.y = s.x + s.vx * dt, s.y + s.vy * dt
                    s.t:SetPoint("CENTER", host, "BOTTOMLEFT", s.x, s.y)
                    s.t:SetAlpha(math.min(1, s.life * 2.5))
                end
            end
        end
        return self.live > 0
    end
    function S:Clear()
        for _, s in ipairs(all) do s.life = 0 s.t:Hide() end
        self.live = 0
    end
    return S
end

local function wake() if win and win:IsShown() then loop:Start() end end

function Tables.Fly(piece, x, y, mine)
    if not Games.Motion() or not hold:IsVisible() then return end
    if not air then
        air = CreateFrame("Frame", nil, hold)
        air:SetAllPoints()
        air:SetFrameLevel(hold:GetFrameLevel() + 30)
    end
    local f
    for _, o in ipairs(flights) do if not o.on then f = o break end end
    if not f then
        f = { t = Tables.NewPiece(air, 52, piece, 3) }
        flights[#flights + 1] = f
    end
    Tables.Piece(f.t, piece)
    f.t:SetSize(52, 52)
    f.on, f.age, f.x, f.y, f.to = true, 0, x, y, SEAT[mine and 1 or 2] - LEFT
    f.t:SetPoint("CENTER", air, "BOTTOMLEFT", x, y)
    f.t:Show()
    aloft = aloft + 1
end
local function soar(dt)
    if aloft == 0 then return false end
    for _, f in ipairs(flights) do
        if f.on then
            f.age = f.age + dt
            local u = f.age / .46
            if u >= 1 then
                f.on, aloft = false, aloft - 1
                f.t:Hide()
            else
                local e, size = u * u * (3 - 2 * u), 52 - 28 * u
                f.t:SetSize(size, size)
                f.t:SetPoint("CENTER", air, "BOTTOMLEFT", f.x + (f.to - f.x) * e, f.y + (PILE_Y - f.y) * e + 46 * math.sin(u * math.pi))
            end
        end
    end
    return aloft > 0
end
local function land()
    for _, f in ipairs(flights) do f.on = false f.t:Hide() end
    aloft, lag = 0, false
end

local function standIn(f, id, tint, again)
    local tag = "table " .. id
    f.ring:SetVertexColor(tint[1], tint[2], tint[3])
    f.beam:SetVertexColor(.55 + tint[1] * .45, .5 + tint[2] * .45, .42 + tint[3] * .45)
    if f.who == tag and not again then return end
    if f.who ~= tag then f:Set(nil) end
    local m = f:Model("PlayerModel")
    if not m then return end
    m:Show()
    if not pcall(function() m:SetDisplayInfo(id) end) then m:Hide() return end
    f:Use(m)
    f.who, f.rank, f.bad = tag, 3, nil
    f:Check(m, 3)
end

local function sameAs(name) return function(e) return Games.Same(e.name, name) end end
local function around(name)
    if Stage.UnitFor(name) then return true end
    local is = sameAs(name)
    for _, e in ipairs(menu.people or {}) do if is(e) then return true end end
    return false
end
local function friend()
    local name = menu.name:GetText():match("^%s*(.-)%s*$")
    return name ~= "" and name or nil
end
local function rival()
    local g = at.game
    if g then return g.mode == "duel" and g.foe or nil, g.level end
    local name = at.Pending() or friend()
    return name, not name and at.Level() or nil
end

local function cast(again)
    if not Stage.Mounted(win) then return end
    local g = at.game
    Stage.left:Set(me(), P.rgbOf(P.hexOf(me())))
    local name, level = rival()
    if level then standIn(Stage.right, at.Face(level), at.FoeTint(g), again)
    else
        local r, gg, b = P.rgbOf(P.hexOf(name))
        local who = (g or around(name)) and not Games.Same(name, me()) and name or nil
        Stage.right:Set(who, r, gg, b)
        if not who then Stage.right.ring:SetVertexColor(r, gg, b) end
    end
    local over, mine = g and g.over, at.OwnTurn()
    Stage.left:Light(not g or over and g.result ~= "lose" or mine)
    Stage.right:Light(not g or over and g.result ~= "win" or not over and not mine)
end
local function hexOf(tint) return ("%02x%02x%02x"):format(tint[1] * 255, tint[2] * 255, tint[3] * 255) end

local JOY, WOE = { "cheer", "laugh", "flex", "applaud" }, { "cry", "beg", "cry" }
local NOD = 185
local function nod(f)
    local m = f.live
    if not m or f.acting or not Games.Motion() then return end
    f.token = f.token + 1
    local token = f.token
    pcall(function() m:SetAnimation(NOD) end)
    C_Timer.After(1.7, function() if f.token == token and f.live == m then pcall(function() m:SetAnimation(0) end) end end)
end
local function any(list) return list[math.random(#list)] end
local function later(secs, g, fn)
    C_Timer.After(secs, function() if win:IsVisible() and at.game == g and Stage.Mounted(win) then fn() end end)
end
local function seatOf(g, side) return side == g.me and Stage.left or Stage.right end
local function feel(T, g, step)
    local mood = not step.ended and T.Mood and T.Mood(g, step)
    local now = GetTime()
    if not mood or now - (g.felt or -20) < (mood == "good" and 16 or 9) then return end
    g.felt = now
    local who, other = seatOf(g, step.side), seatOf(g, 3 - step.side)
    if mood == "good" then later(.5, g, function() nod(other) end) return end
    later(.35, g, function() who:Act(any(JOY)) end)
    later(.9, g, function() if not g.over then other:Act(any(WOE)) end end)
end
local function curtain(g)
    local lost = g.result == "lose"
    local best, sad = lost and Stage.right or Stage.left, lost and Stage.left or Stage.right
    if g.result == "draw" then
        nod(best)
        later(.6, g, function() nod(sad) end)
        return
    end
    best:Act("cheer")
    later(.5, g, function() sad:Act(g.why == "leave" and "wave" or "cry") end)
    later(3.2, g, function() best:Act("dance") end)
    for i = 0, 2 do later(i * .28, g, function() Stage.Burst(450 - best.dir * SPREAD + math.random(-60, 60), 190 + math.random(-30, 40), 12, 1, .82, .25, 170) end) end
end

local pokeWas, poked
local TAUNTS = { "laugh", "rude", "flex", "roar", "chicken", "kiss", "applaud", "bow", "cheer", "point", "beg", "cry" }
local KNOWN = {}
for _, k in ipairs(TAUNTS) do KNOWN[k] = true end
local function poke(f)
    if not (win and Stage.Mounted(win)) then return pokeWas and pokeWas(f) end
    if not f.who or poked and GetTime() - poked < 1.6 then return end
    local kind = any(TAUNTS)
    poked = GetTime()
    f:Act(kind)
    if f == Stage.left and at.Playing() then at.Send("G", kind) end
end
function Tables.Heard(T, kind)
    if KNOWN[kind] and T == at and win:IsVisible() and Stage.Mounted(win) then Stage.right:Act(kind) end
end

local function seatShade(parent, x, y, height)
    local t = Kit.Gradient(parent, "VERTICAL", { .035, .026, .045 }, .94, 0, "BACKGROUND", 2)
    t:SetPoint("BOTTOM", parent, "TOPLEFT", x, -y)
    t:SetSize(LEFT - 1, height)
end

local function makeSeat(i)
    local s, x = {}, SEAT[i]
    s.dark = page:CreateTexture(nil, "BACKGROUND", nil, 1)
    s.dark:SetTexture("Interface\\Buttons\\WHITE8X8")
    s.dark:SetPoint("TOPLEFT", i == 1 and 0 or LEFT + BOARD, -34)
    s.dark:SetSize(LEFT, 509)
    s.dark:SetVertexColor(.01, .01, .02, .56)
    s.dark:SetAlpha(0)
    s.shade = 0
    seatShade(page, x, 543, 82)
    s.name = words(page, x, FACE_Y, 20, C.white, "CENTER", 2)
    s.turn = words(page, x, FACE_Y + 23, 15, GOLD, "CENTER", 1)
    s.row = CreateFrame("Frame", nil, page)
    s.row:SetSize(200, 40)
    s.row:SetPoint("CENTER", page, "TOPLEFT", x, -ROW_Y)
    s.icon = Tables.NewPiece(s.row, 36)
    s.count = Kit.Text(s.row, 28, INK, "LEFT")
    s.count:SetShadowColor(0, 0, 0, .9)
    s.count:SetShadowOffset(2, -2)
    s.unit = Kit.Text(s.row, 14, PALE, "LEFT")
    s.unit:SetShadowColor(0, 0, 0, .9)
    s.loot = {}
    local inner, outer = i == 1 and "RIGHT" or "LEFT", i == 1 and "LEFT" or "RIGHT"
    s.track = flat(page:CreateTexture(nil, "BORDER"), 0, 0, 0, .6)
    s.track:SetPoint("BOTTOM" .. inner, hold, "BOTTOM" .. outer)
    s.track:SetSize(4, BOARD)
    s.light = CreateFrame("Frame", nil, page)
    s.light:SetPoint("BOTTOM" .. inner, hold, "BOTTOM" .. outer)
    s.light:SetSize(38, BOARD)
    local glow = Kit.Gradient(s.light, "HORIZONTAL", GOLD, i == 1 and 0 or .36, i == 1 and .36 or 0, "ARTWORK", 1)
    glow:SetBlendMode("ADD")
    glow:SetAllPoints()
    s.bar = flat(s.light:CreateTexture(nil, "ARTWORK", nil, 2), GOLD[1], GOLD[2], GOLD[3])
    s.bar:SetPoint("TOP" .. inner)
    s.bar:SetPoint("BOTTOM" .. inner)
    s.bar:SetWidth(4)
    s.light:Hide()
    s.beat = Tables.Pulse(s.light, .5, .8)
    seats[i] = s
end
local function paintSeat(s, T, g, mine)
    local info = T.Info(g.review or g, mine)
    local who = mine and "|cff" .. P.hexOf(me()) .. short(me()) .. "|r" or g.mode == "duel" and Tables.Paint(g.foe) or "|cff" .. hexOf(T.FoeTint(g)) .. T.FoeName(g) .. "|r"
    fit(s.name, who, 20, 200, 11)
    local live = not g.over
    local on = live and T.OwnTurn() == mine or g.review and (T.Side(g.review.pos) == g.me) == mine
    local lit = g.review or on or g.over and (g.result == "draw" or (g.result == "win") == mine)
    local secs, hot, share
    if T.Clock then secs, hot, share = T.Clock(g) end
    local note = on and g.review and "Replay" or on and (mine and "Your turn" or g.mode == "bot" and "Thinking" or "Their turn") or ""
    if on and secs then note = say(note) .. "   " .. secs end
    P.put(s.turn, note)
    s.turn:SetTone(hot and on and LOSS or GOLD)
    s.name:SetAlpha(lit and 1 or .91)
    s.goal = lit and 0 or 1
    s.light:SetShown(on)
    s.light:SetHeight(math.max(1, BOARD * (share or 1)))
    s.track:SetShown(on and share ~= nil)
    s.bar:SetColorTexture(unpack(hot and LOSS or GOLD))
    s.beat:Set(on and mine)
    if lag and s.game == g then return end
    Tables.Piece(s.icon, info.piece)
    P.put(s.count, tostring(info.count))
    P.put(s.unit, info.unit or "")
    local w = 36 + 7 + s.count:GetStringWidth() + (info.unit and 6 + s.unit:GetStringWidth() or 0)
    s.icon:ClearAllPoints()
    s.icon:SetPoint("LEFT", s.row, "CENTER", -w / 2, 0)
    s.count:SetPoint("LEFT", s.icon, "RIGHT", 7, 0)
    s.unit:SetPoint("LEFT", s.count, "RIGHT", 6, -2)
    if s.had and s.had ~= info.count and s.game == g then Games.Pop(s.count, 1.35, .24) end
    s.had, s.game = info.count, g
    local n = info.loot or 0
    for k = 1, math.max(n, #s.loot) do
        local t = s.loot[k]
        if not t then
            t = Tables.NewPiece(page, 24, 1, 2)
            s.loot[k] = t
        end
        t:SetShown(k <= n)
        if k <= n then
            Tables.Piece(t, info.taken)
            t:SetPoint("CENTER", s.row, "CENTER", (k - (n + 1) / 2) * math.min(17, 168 / n), 32)
        end
    end
end
local function shadeSeats(dt)
    local busy = false
    for _, s in ipairs(seats) do
        local goal = s.goal or 0
        if s.shade ~= goal then
            local d = Games.Motion() and dt * 3.6 or 1
            s.shade = goal > s.shade and math.min(goal, s.shade + d) or math.max(goal, s.shade - d)
            s.dark:SetAlpha(s.shade)
            busy = busy or s.shade ~= goal
        end
    end
    return busy
end

local GAVE = { resign = { "%s gave up", "You gave up" }, leave = { "%s left the game", "You left the game" } }
local function reason(T, g)
    local both = GAVE[g.why]
    if both then return g.result == "win" and say(both[1], T.FoeText(g)) or both[2] end
    return T.Reason(g, T.FoeText(g))
end
local function openBand(T, g)
    local won, lost = g.result == "win", g.result == "lose"
    local r = T.Record(g)
    band:SetPoint("TOPLEFT", 0, -(T.above or 163))
    band:SetPoint("TOPRIGHT", 0, -(T.above or 163))
    fit(band.title, won and "You won" or lost and "You lost" or "It's a draw", 48, 440, 20)
    band.title:SetTone(won and GOLD or lost and LOSS or PALE)
    fit(band.why, reason(T, g), 17, 440)
    fit(band.record, r.d > 0 and say("Against %s: won %d, lost %d, drawn %d", T.FoeText(g), r.w, r.l, r.d) or say("Against %s: won %d, lost %d", T.FoeText(g), r.w, r.l), 14, 440)
    if g.practice then fit(band.record, "Practice", 14, 440) end
    band.crest:SetPoint("CENTER", band, "TOP", 0, T.above == 0 and -11 or 0)
    local size = T.above == 0 and 30 or 38
    band.crest:SetSize(size, size)
    if won or lost then Tables.Piece(band.crest, T.Info(g, won).piece) end
    band.crest:SetShown(won or lost)
    band:Show()
end

local function paintFoot(T, g)
    local duel, over = g.mode == "duel", g.over and g.shown or false
    local asked = not over and g.offer == "theirs"
    page.quit:SetLabel(g.practice and "Back" or over and "Back to menu" or duel and "Give up" or "End game")
    page.draw:SetShown(not asked and T.CanOffer ~= nil and T.CanOffer(g))
    page.yes:SetShown(asked)
    page.no:SetShown(asked)
    local claim = not over and T.CanClaim and T.CanClaim(g) or false
    page.claim:SetShown(claim)
    local again = over and T.CanAgain()
    page.again:SetShown(again)
    page.practice:SetShown(over and not duel and not g.practice and g.pos.n >= 2)
    if again then
        page.again:SetLabel(duel and "Rematch" or g.practice and "Retry" or "Play again")
    end
    local n = (g.review or g).pos.n
    page.review:SetShown(over and g.pos.n > 0)
    if over then
        page.review.count:SetText(n .. " / " .. g.pos.n)
        for k, b in ipairs(page.review.buttons) do
            b:SetEnabled((k <= 2 and n > 0) or (k > 2 and n < g.pos.n))
        end
    end
    local line, tone = nil, C.white
    if over then
        if duel and g.session.gone then line = "They have left the table"
        elseif g.asked and T.Pending() then line = say("Waiting for %s", T.FoeText(g))
        elseif T.said and not again then line = T.said end
    elseif asked then line = say("%s offers a draw", T.FoeText(g))
    elseif g.offer then line = "Draw offered"
    elseif g.note then line = g.note
    elseif T.Hint then line, tone = T.Hint(g) end
    if g.practice and not over and not line then line, tone = "Practice", GOLD end
    fit(page.line, (over and again) and "" or line or "", 16, 300, 11)
    page.line:SetTone(tone or C.white)
end

local function paintTabs()
    for _, T in ipairs(Tables.list) do
        local b = tabs.buttons[T.key]
        Tables.Piece(b.pic, T.Emblem())
        b.pic:SetAlpha(T == at and 1 or b.hot and .85 or .55)
        local on = T ~= at and T.Playing() and T.MyTurn()
        b.dot:SetShown(on)
        b.beat:Set(on)
    end
end

local function paintPage(T, g, full)
    local view = T.view
    if full then
        land()
        view:Paint(g.review or g)
        for _, s in ipairs(seats) do s.game = nil end
    end
    paintSeat(seats[1], T, g, true)
    paintSeat(seats[2], T, g, false)
    view:Marks(g)
    if g.review then band:Hide()
    elseif g.over and full then
        g.shown, g.carded = true, true
        view:End(g, true)
        openBand(T, g)
    elseif not g.over then band:Hide() end
    paintFoot(T, g)
    wake()
end

local function recordText(r)
    if not r or r.w + r.l + r.d == 0 then return "" end
    return r.d > 0 and say("%d won, %d lost, %d drawn", r.w, r.l, r.d) or say("%d won, %d lost", r.w, r.l)
end
local function paintMenu(T)
    local waiting = T.Pending()
    local name = waiting or friend()
    local level = not name and T.Level()
    if menu.for_ ~= T then
        menu.for_ = T
        local row = T.order - 1
        menu.art:SetTexCoord(0, 1, row / 4, (row + 1) / 4)
        fit(menu.rule, T.rule, 16, BOARD - 24, 11)
    end
    for i, b in ipairs(menu.foes) do
        b.on = level == i
        b.face:SetCreature(T.Face(i))
        fit(b.name, T.RankName(i), 14, 84, 10)
        local r = T.BotRecord(i)
        P.put(b.record, r.w + r.l + r.d > 0 and ("%d – %d"):format(r.w, r.l) or "")
        b.name:SetPoint("LEFT", b, "LEFT", 52, r.w + r.l + r.d > 0 and 12 or 5)
        b:Paint()
    end
    local mine = name and Games.Same(name, me())
    menu.go:SetKind(not waiting and "primary" or nil)
    menu.go:SetLabel(waiting and "Cancel" or name and "Challenge" or "Start")
    menu.go:SetEnabled(not mine)
    fit(menu.line, mine and "Pick someone else to play" or waiting and say("Waiting for %s", Tables.Paint(waiting)) or T.said or "", 15, BOARD - 40)
    menu.line:SetTone(mine and LOSS or C.white)
    local st = T.Store()
    fit(menu.names[1], "|cff" .. P.hexOf(me()) .. short(me()) .. "|r", 22, 204, 12)
    fit(menu.scores[1], recordText(st), 13, 204, 10)
    fit(menu.names[2], name and Tables.Paint(name) or level and "|cff" .. hexOf(T.FoeTint()) .. say(T.RankName(level)) .. "|r" or "", 22, 204, 12)
    local r = name and T.Against(name) or level and T.BotRecord(level)
    fit(menu.scores[2], r and recordText({ w = r.l, l = r.w, d = r.d }) or "", 13, 204, 10)
    local people = menu.people or {}
    menu.grid:Fill(people, function(n) return name ~= nil and Games.Same(n, name) end, true)
    local columns = math.max(1, math.min(#people, 8))
    menu.grid:SetWidth(columns * 56 - 6)
end

function paint(full)
    if not (win and win:IsShown() and at) then return end
    if not at.game and at.Resume() then
        full = true
        at.StartThinking()
    end
    local g = at.game
    page:SetShown(g ~= nil)
    hold:SetShown(g ~= nil)
    menu:SetShown(g == nil)
    Stage.root.dim:SetAlpha(g and .34 or 0)
    Stage.root.dim:SetShown(g ~= nil)
    paintTabs()
    if g then paintPage(at, g, full) else
        band:Hide()
        paintMenu(at)
    end
    cast(full)
end

local function crowd()
    menu.people = Games.People()
end

local function ending(dt, moving)
    local T, g = at, at.game
    if not (g and g.over) or g.carded or moving then return false end
    if not g.shown then
        g.shown, g.wait = true, 0
        paintFoot(T, g)
        T.view:End(g, false)
        snd.Play(g.result == "win" and "sf-win" or g.result == "lose" and "sf-lose" or "arc-draw")
        curtain(g)
        return true
    end
    g.wait = g.wait + dt
    if g.wait < (T.linger or .8) then return true end
    g.carded = true
    openBand(T, g)
    Games.Pop(band.title, 1.3, .3)
    return false
end
local function step(dt)
    local T = at
    local busy, moving = false, false
    if T.game then
        busy, moving = T.view:Step(dt)
        if soar(dt) then busy = true
        elseif lag and not moving then
            lag = false
            Tables.Ticked(T)
        end
        if ending(dt, moving) then busy = true end
        if T.Ponder(dt, not moving) or lag then busy = true end
    end
    if shadeSeats(dt) then busy = true end
    if not busy then loop:Stop() end
end

local function pick(key)
    local T = Tables.by[key]
    if at and at ~= T and at.view then at.view:Settle(true) end
    at = T
    Tables.Mine().at = key
    if not T.view then
        T.view = T.Build(hold)
        T.view.frame:SetAllPoints(hold)
    end
    for _, o in ipairs(Tables.list) do if o.view then o.view.frame:SetShown(o == T) end end
    for i = 1, math.max(#HELP, #T.help) do HELP[i] = T.help[i] end
    band:Hide()
    paint(true)
end

local function letters(b, size)
    Kit.SetFont(b.label, size)
    if b.label.nativeSize then b.label.nativeSize = select(2, b.label:GetFont()) end
end
local function caption(parent, y, label)
    local t = Kit.Text(parent, 14, GOLD, "LEFT")
    t:SetPoint("LEFT", parent, "TOPLEFT", 20, -y)
    t:SetText(label)
    return t
end
local function foeButton(parent, i)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(140, 58)
    b:SetPoint("TOPLEFT", 20 + (i - 1) * 148, -254)
    b.back = flat(b:CreateTexture(nil, "BACKGROUND"), .085, .076, .092, .95)
    b.back:SetAllPoints()
    Kit.Edge(b, C.borderDim)
    b.face = Kit.Portrait(b, 40)
    b.face:SetPoint("LEFT", 6, 0)
    b.name = Kit.Text(b, 14, C.white, "LEFT")
    b.record = Kit.Text(b, 13, SOFT, "LEFT")
    b.record:SetPoint("LEFT", b, "LEFT", 52, -4)
    b.steps = {}
    for k = 1, 3 do
        local mark = b:CreateTexture(nil, "ARTWORK")
        mark:SetSize(14, 3)
        mark:SetPoint("BOTTOMLEFT", 52 + (k - 1) * 17, 7)
        if k <= i then Kit.Paint(mark, GOLD, .96) else Kit.Paint(mark, SOFT, .25) end
        b.steps[k] = mark
    end
    function b:Paint()
        Kit.EdgeColor(self, self.on and GOLD or self.hot and C.accent or C.borderDim, 1)
        self.back:SetColorTexture(self.on and .17 or self.hot and .12 or .085, self.on and .125 or self.hot and .105 or .076, self.on and .075 or self.hot and .12 or .092, .95)
        self.name:SetTone(self.on and GOLD or C.white)
        for k = 1, 3 do self.steps[k]:SetAlpha(self.on and 1 or .72) end
    end
    b:SetScript("OnEnter", function(self) self.hot = true self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hot = nil self:Paint() end)
    b:SetScript("OnClick", function()
        if at.Pending() then return end
        at.Store().level = i
        menu.name:ClearFocus()
        menu.name:SetText("")
        paint()
        Stage.right:Act("talk")
    end)
    return b
end
local function go()
    if at.Pending() then at.Duel:Cancel() return end
    local name = friend()
    menu.name:ClearFocus()
    if name then at.Challenge(name) else at.StartBot(at.Level()) end
    paint()
end
local function buildMenu(ui)
    menu = CreateFrame("Frame", nil, ui)
    menu:SetAllPoints()
    local card = CreateFrame("Frame", nil, menu)
    card:SetPoint("TOPLEFT", LEFT, -44)
    card:SetSize(BOARD, 412)
    flat(card:CreateTexture(nil, "BACKGROUND"), .030, .025, .036, .95):SetAllPoints()
    Kit.Edge(card, GOLD, .42)
    menu.art = card:CreateTexture(nil, "ARTWORK")
    menu.art:SetTexture(MEDIA .. "tt-menu", nil, nil, "TRILINEAR")
    menu.art:SetPoint("TOPLEFT", 1, -1)
    menu.art:SetPoint("TOPRIGHT", -1, -1)
    menu.art:SetHeight(118.5)
    local fade = Kit.Gradient(card, "VERTICAL", { .030, .025, .036 }, 1, 0, "ARTWORK", 2)
    fade:SetPoint("BOTTOMLEFT", menu.art)
    fade:SetPoint("BOTTOMRIGHT", menu.art)
    fade:SetHeight(46)
    menu.rule = Kit.Text(card, 16, C.white, "CENTER")
    menu.rule:SetPoint("CENTER", card, "TOP", 0, -138)
    caption(card, 168, "Friend")
    menu.name = Games.NameBox(card, BOARD - 40, 34, "Name", function() if friend() then go() end end, nil, function() return at.Duel:Recent() end)
    menu.name:SetPoint("LEFT", card, "TOPLEFT", 20, -196)
    Kit.SetFont(menu.name, 15)
    Kit.SetFont(menu.name.hint, 15)
    menu.name:SetTextInsets(12, 32, 0, 0)
    menu.name.hint:SetPoint("LEFT", 12, 0)
    menu.name:HookScript("OnTextChanged", function() at.said = nil paint() end)
    caption(card, 238, "Computer")
    menu.foes = {}
    for i = 1, 3 do menu.foes[i] = foeButton(card, i) end
    menu.line = Kit.Text(card, 15, C.white, "CENTER")
    menu.line:SetPoint("CENTER", card, "TOP", 0, -331)
    menu.go = Kit.Button(card, "Start", BOARD - 40, 46, go, "primary")
    letters(menu.go, 21)
    menu.go:SetPoint("BOTTOM", 0, 18)
    for _, x in ipairs(SEAT) do seatShade(menu, x, 598, 158) end
    menu.names = { words(menu, SEAT[1], 522, 22, C.white, "CENTER", 3), words(menu, SEAT[2], 522, 22, C.white, "CENTER", 3) }
    menu.scores = { words(menu, SEAT[1], 546, 13, PALE, "CENTER", 1), words(menu, SEAT[2], 546, 13, PALE, "CENTER", 1) }
    menu.grid = Stage.Tiles(menu, 16, 8, 50, 6)
    menu.grid:SetPoint("TOP", menu, "TOPLEFT", LEFT + BOARD / 2, -472)
    function menu.grid.onPick(e, anchor)
        menu.name:ClearFocus()
        if at.Pending() then return end
        local function choose(n)
            menu.name:SetText(n)
            menu.name:SetCursorPosition(0)
            Stage.right:Act("wave")
        end
        if e.more then Games.PeopleMenu(anchor, choose) else choose(e.name) end
    end
end

local function small(label, width, onClick, kind)
    local b = Kit.Button(page, label, nil, 34, onClick, kind)
    b.minWidth = width
    letters(b, 14)
    b:SetLabel(label)
    return b
end
local function review(delta)
    local g = at.game
    if not (g and g.over and g.shown) then return end
    local n = math.max(0, math.min(g.pos.n, (g.review or g).pos.n + delta))
    g.review = nil
    if n < g.pos.n then
        local pos = at.FromText(at.MovesText({ moves = g.pos.moves, n = n }))
        g.review = { pos = pos, me = g.me, mode = g.mode, level = g.level, foe = g.foe, over = true }
    end
    g.carded = true
    paintPage(at, g, true)
    band:Hide()
end

local function buildPage(ui)
    page = CreateFrame("Frame", nil, ui)
    page:SetAllPoints()
    local sky = page:CreateTexture(nil, "BACKGROUND")
    sky:SetTexture(MEDIA .. "st-fade")
    sky:SetVertexColor(0, 0, 0, .8)
    sky:SetPoint("TOPLEFT", 0, -34)
    sky:SetPoint("TOPRIGHT", 0, -34)
    sky:SetHeight(110)
    local foot = flat(page:CreateTexture(nil, "BACKGROUND", nil, 2), .020, .017, .026, .88)
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(56)
    local rule = flat(page:CreateTexture(nil, "BORDER"), 1, .81, .39, .38)
    rule:SetPoint("BOTTOMLEFT", 0, 56)
    rule:SetPoint("BOTTOMRIGHT", 0, 56)
    rule:SetHeight(1)

    hold = CreateFrame("Frame", nil, ui)
    hold:SetFrameLevel(page:GetFrameLevel() + 3)
    hold:SetPoint("TOPLEFT", LEFT, -TOP)
    hold:SetSize(BOARD, BOARD)
    hold:EnableMouse(true)
    makeSeat(1)
    makeSeat(2)
    page.line = words(page, 449, FOOT_Y, 16, C.white, "CENTER", 1)
    page.quit = small("End game", 140, function()
        local g = at.game
        if not g then return end
        if g.practice then at.Back()
        elseif g.over then at.Menu()
        elseif g.mode == "duel" then Kit.Confirm(say("Give up this game against %s?", at.FoeName(g)), at.GiveUp)
        else Games.EndGame(win) end
    end)
    page.quit:SetPoint("BOTTOMLEFT", 22, 11)
    page.draw = small("Offer draw", 130, function() at.OfferDraw() end)
    page.draw:SetPoint("BOTTOMRIGHT", -22, 11)
    page.yes = small("Accept", 100, function() at.AnswerDraw(true) end, "primary")
    page.yes:SetPoint("BOTTOMRIGHT", -22, 11)
    page.no = small("Decline", 100, function() at.AnswerDraw(false) end)
    page.no:SetPoint("RIGHT", page.yes, "LEFT", -8, 0)
    page.claim = small("Claim win", 130, function() at.Claim() end, "primary")
    page.claim:SetPoint("BOTTOMRIGHT", -22, 11)
    page.again = Kit.Button(page, "Play again", 230, 40, function() at.Again() end, "primary")
    letters(page.again, 18)
    page.again:SetPoint("CENTER", page, "TOPLEFT", 449, -FOOT_Y)
    page.practice = small("Practice", 126, function() at.Practice() end)
    page.practice:SetPoint("RIGHT", page.again, "LEFT", -12, 0)

    local nav = CreateFrame("Frame", nil, page)
    page.review = nav
    nav:SetSize(246, 34)
    nav:SetPoint("BOTTOMRIGHT", -22, 11)
    nav.count = Kit.Text(nav, 14, GOLD, "CENTER")
    nav.count:SetPoint("CENTER")
    nav.buttons = {}
    for i, spec in ipairs({ { "«", -math.huge }, { "<", -1 }, { ">", 1 }, { "»", math.huge } }) do
        local b = Kit.Button(nav, spec[1], 38, 34, function() review(spec[2]) end)
        b:SetPoint("LEFT", nav, "LEFT", (i - 1) * 42 + (i > 2 and 82 or 0), 0)
        nav.buttons[i] = b
    end
    nav:Hide()

    band = CreateFrame("Button", nil, hold)
    band:SetFrameLevel(hold:GetFrameLevel() + 40)
    band:SetHeight(150)
    band.crest = Tables.NewPiece(band, 38, 1, 4)
    band.crest:Hide()
    flat(band:CreateTexture(nil, "BACKGROUND"), .022, .018, .028, .93):SetAllPoints()
    Kit.Line(band, "TOP", GOLD, .8)
    Kit.Line(band, "BOTTOM", GOLD, .8)
    band.title = words(band, BOARD / 2, 50, 48, GOLD, "CENTER", 3)
    band.why = words(band, BOARD / 2, 94, 17, C.white, "CENTER", 1)
    band.record = words(band, BOARD / 2, 122, 14, PALE, "CENTER", 1)
    band:SetScript("OnClick", function(self) self:Hide() end)
    band:Hide()
end

local function build()
    win = Kit.Window("FojjiCoreTables", NAME, Stage.W, Stage.H)
    snd.frame = win
    win:SetFrameStrata("DIALOG")
    win:HookScript("OnShow", function(self) Stage.Mount(self, SPREAD) Stage.Cast(true) end)
    Games.Window(win, KEY)
    P.shell(win)
    P.dress(win)
    Games.HeaderTools(win, { help = HELP, sound = KEY, closeTip = function()
        local g = at and at.game
        return g and not g.over and "Your game stays on the table." or nil
    end })
    win.endGame = {
        active = function() return at ~= nil and at.game ~= nil and not at.game.over end,
        finish = function() if at.game and at.game.practice then at.Back() else at.Menu() end end,
        ask = function()
            local g = at.game
            if g.mode == "duel" then return say("Leave your game with %s? You'll forfeit.", at.FoeName(g)) end
            return g.pos.n >= 2 and say("End this game against %s?", at.FoeName(g)) or nil
        end,
    }
    local ui = Stage.Surface(win)
    buildPage(ui)
    buildMenu(ui)
    loop = Games.Loop(win, step)
    local strip = CreateFrame("Frame", nil, ui)
    strip:SetPoint("TOPLEFT")
    strip:SetPoint("TOPRIGHT")
    strip:SetHeight(34)
    strip:SetFrameLevel(hold:GetFrameLevel() + 2)
    flat(strip:CreateTexture(nil, "BACKGROUND"), .020, .017, .026, .90):SetAllPoints()
    local defs = {}
    for i, T in ipairs(Tables.list) do defs[i] = { T.key, T.name } end
    tabs = Kit.Tabs(strip, defs, pick)
    win.tabs = tabs
    tabs.first:SetPoint("TOPLEFT", strip, "TOPLEFT", Kit.TabX(), -3)
    for _, T in ipairs(Tables.list) do
        local b = tabs.buttons[T.key]
        local _, _, _, _, y = b.label:GetPoint(1)
        b.pic = Tables.NewPiece(b, 20, T.Emblem(), 1)
        b.pic:SetPoint("RIGHT", b.label, "LEFT", -6, 0)
        b.label:SetPoint("CENTER", 12, y or 1)
        b:SetWidth(b.plain + 30)
        b.extra = 26
        b.dot = Tables.NewMark(b, "halo", 18, true, "OVERLAY")
        b.dot:SetVertexColor(1, .72, .30)
        b.dot:SetPoint("LEFT", b.label, "RIGHT", -1, 0)
        b.beat = Tables.Pulse(b.dot, .35, .7)
        b:HookScript("OnEnter", paintTabs)
        b:HookScript("OnLeave", paintTabs)
    end
    pokeWas, Stage.poke = Stage.poke, poke
    win:SetScript("OnEvent", function(self)
        if not self:IsShown() or self.waiting or at.game then return end
        self.waiting = true
        C_Timer.After(.3, function()
            self.waiting = nil
            if self:IsShown() and not at.game then crowd() paint() end
        end)
    end)
    win:HookScript("OnShow", function(self)
        for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED" }) do self:RegisterEvent(e) end
        Stage.left:Stand()
        Stage.right:Stand()
        Stage.left.idle, Stage.right.idle = nil, nil
        Stage.Danger(0)
        Stage.Pot(nil)
        crowd()
        paint(true)
    end)
    win:HookScript("OnHide", function(self)
        self:UnregisterAllEvents()
        if at.view then at.view:Settle(true) end
        land()
        for _, s in ipairs(seats) do s.shade = s.goal or 0 s.dark:SetAlpha(s.shade) end
        if at.game and at.game.over then at.game.shown, at.game.carded = true, true end
    end)
end

local function pictured(T) return win ~= nil and win:IsShown() and at == T end
Tables.Seen = pictured
Tables.Wake = function(T) if pictured(T) then wake() end end
Tables.Ticked = function(T)
    if not pictured(T) or not T.game then return end
    paintSeat(seats[1], T, T.game, true)
    paintSeat(seats[2], T, T.game, false)
end
Tables.Changed = function(T, full)
    if not (win and win:IsShown()) then return end
    if at == T then paint(full) else paintTabs() end
end
Tables.Started = function(T)
    if not pictured(T) then return end
    paint(true)
    snd.Play("chess-start")
    if T.Greet then
        local g = T.game
        later(.3, g, function() Stage.left:Act(T.Greet) end)
        later(.9, g, function() Stage.right:Act(T.Greet) end)
    end
end
Tables.Moved = function(T, step, shown)
    if not pictured(T) then return end
    lag = true
    T.view:Move(T.game, step, shown)
    feel(T, T.game, step)
    wake()
end
function Tables.Open(T, name)
    if not win then build() end
    if at ~= T then tabs:Select(T.key) end
    if not win:IsShown() then win:Show() else paint(true) end
    if name and not T.game then
        menu.name:SetText(name)
        menu.name:SetCursorPosition(0)
        if not T.Pending() then T.Challenge(name) end
    end
    if win.Raise then win:Raise() end
end

local ALIAS = {
    draughts = "draughts", checkers = "draughts", wartable = "draughts", reversi = "reversi", lightshadow = "reversi",
    totems = "totems", totem = "totems", four = "totems",
}
Games.Register({
    key = KEY, name = NAME, category = "party", order = 30, players = "1-2",
    desc = "War Table, Light and Shadow, Four Totems.",
    cover = "cover-tables", theme = KEY,
    slash = { "tables", "tavern", "draughts", "checkers", "wartable", "reversi", "lightshadow", "totems", "totem", "four" },
    open = function(arg, word)
        local asked = Tables.by[ALIAS[word or ""] or ""]
        local waiting = Tables.Waiting()
        if not arg and win and win:IsShown() and (asked or waiting or at) == at then win:Hide() return end
        Tables.Open(asked or waiting or Tables.Live() or at or Tables.by[Tables.Mine().at or ""] or Tables.list[1], arg)
    end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        local out, w, l, d = {}, 0, 0, 0
        for _, T in ipairs(Tables.list) do
            local st = FojjiCoreDB and FojjiCoreDB[T.key]
            if type(st) == "table" then w, l, d = w + (st.w or 0), l + (st.l or 0), d + (st.d or 0) end
        end
        if w + l + d > 0 then out.stat = say("Won %d, lost %d", w, l) end
        if Tables.Waiting() then out.badge, out.badgeText = "turn", "Your turn"
        elseif Tables.Live() then out.badge, out.badgeText = "live", "Their turn" end
        return out
    end,
})

function Tables._win() return win, at, menu, page, band, seats end
function Tables._step(dt) if win and loop:On() then loop:Tick(dt or .016) end end
