local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local P = Games and Games.Poker
if not (P and P.Room and Games.Cards) then return end
local Kit, Tr = Games.Base.Kit, Addon.Tr
local R, L, Cards = P.Room, P.Lobby, Games.Cards
local W, H = 928, 626
local CX, CY = W / 2, 240
local GOLD, WHITE, DIM = { 1, .8, .41 }, { .99, .98, .94 }, { .72, .79, .83 }
local DARK, WIN, RED = { .045, .045, .07 }, { .47, 1, .71 }, { 1, .53, .45 }
local ARENAS = {
    { "Goldshire Inn", "st-room", { .055, .31, .25 }, GOLD, { .23, .105, .068 } },
    { "Gurubashi Arena", "br-arena", { .40, .095, .078 }, { 1, .69, .29 }, { .20, .083, .042 } },
    { "The Great Sea", "dive-sea", { .047, .25, .40 }, { .43, .90, .98 }, { .055, .12, .17 } },
    { "The Twisting Nether", "sf-bg", { .235, .115, .385 }, { .89, .67, 1 }, { .115, .059, .19 } },
}
local STREETS = { "Pre-flop", "Flop", "Turn", "River", "Showdown" }
local ACTIONS = { "Small blind", "Big blind", "Folded", "Check", "Call", "Raise" }
local RANKS = { "High card", "One pair", "Two pair", "Three of a kind", "Straight", "Flush", "Full house", "Four of a kind", "Straight flush" }
local ui, f, snd
local function place(a, x, y, w, h)
    a:SetPoint("CENTER", a:GetParent(), "TOPLEFT", x, -y)
    if w then a:SetSize(w, h) end
    return a
end
local function panel(parent, x, y, w, h, kind)
    return place(CreateFrame(kind or "Frame", nil, parent), x, y, w, h)
end
local function texture(parent, name, x, y, w, h, c, alpha, layer, sub)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    if name then
        t:SetTexture(Games.Media .. name, nil, nil, "TRILINEAR")
        if c then t:SetVertexColor(c[1], c[2], c[3]) end
    else t:SetColorTexture(c[1], c[2], c[3], 1) end
    if alpha then t:SetAlpha(alpha) end
    return place(t, x, y, w, h)
end
local function disc(parent, x, y, w, h, c, alpha, layer, sub)
    return texture(parent, "sk-disc-big", x, y, w, h, c, alpha, layer, sub)
end
local function label(parent, x, y, width, size, color, text, side)
    local t = Kit.Text(parent, size, color or WHITE, side or "CENTER")
    place(t, x, y, width, size + 7)
    t.pkSize, t.pkWidth = size, width
    if text then Games.Stage.Fit(t, Tr(text), size, width, 10) end
    return t
end
local function write(t, str, tone)
    Games.Stage.Fit(t, str or "", t.pkSize, t.pkWidth, 10)
    if tone then t:SetTone(tone) end
end
local function playerName(field, text, tone)
    if field.trSetText then field.SetText = field.trSetText end
    if Addon.UIKit.TextWidth and Addon.UIKit.TextWidth(text, 11) > field.pkWidth - 5 then
        text = text:gsub(" ", "\n", 1)
    end
    write(field, text, tone)
end
local TOOL, FOLD, CALL, RAISE, PRESET = 0, 1, 2, 3, 4
local PLATES = Games.Media .. "pk-controls"
local function sheet(parent, layer)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(PLATES, nil, nil, "TRILINEAR")
    return t
end
local function plate(t, row, small)
    local y = 2 + row * (small and 80 or 88)
    if small then t:SetTexCoord(356/512, 508/512, y/512, (y+76)/512)
    else t:SetTexCoord(4/512, 348/512, y/512, (y+84)/512) end
end
local function paint(b)
    local on, small = b:IsEnabled(), b.style == PRESET
    local down = on and b.down
    local tint = down and .66 or on and b.hot and 1 or .89
    if small then plate(b.face, not on and 2 or b.chosen and 1 or 0, true)
    else plate(b.face, on and b.style or 4) end
    b.face:SetVertexColor(tint, tint, tint)
    b.label:SetTone(not on and DIM or small and b.chosen and GOLD or WHITE)
    b.label:SetAlpha(on and 1 or .75)
    b.label:SetPoint("CENTER", b, "CENTER", b.offset or 0, down and -1 or 0)
    if b.art then
        b.art:SetDesaturated(not on)
        b.art:SetAlpha(on and 1 or .42)
    end
end
local function title(b, str, style, symbol)
    local size = b:GetHeight() >= 36 and 14 or 13
    local width = b:GetWidth() - (b.style == PRESET and 10 or 20)
    if style then b.style = style end
    if symbol and Addon.UIKit.TextWidth(str, size - 1, b) > width - 26 then symbol = nil end
    if symbol then
        if not b.art then
            b.art = sheet(b, "ARTWORK")
            b.art:SetSize(20, 20)
            b.art:SetPoint("RIGHT", b.label, "LEFT", -6, 0)
        end
        local x = 2 + symbol * 50
        b.art:SetTexCoord(x/512, (x+48)/512, 452/512, 500/512)
        b.art:Show()
    elseif b.art then b.art:Hide() end
    b.offset = symbol and 13 or 0
    Games.Stage.Fit(b.label, str, size, width - 2*b.offset, 10)
    paint(b)
end
local function reset(b)
    b.hot, b.down = nil, nil
    paint(b)
end
local function makeButton(parent, text, w, h, fn, style, symbol)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b:RegisterForClicks("LeftButtonUp")
    b.face = sheet(b, "BACKGROUND")
    b.face:SetAllPoints()
    b.label = Kit.Text(b, 13, WHITE, "CENTER")
    if b.label.trSetText then b.label.SetText = b.label.trSetText end
    b.style = style or TOOL
    title(b, Tr(text), b.style, symbol)
    b:SetScript("OnClick", fn)
    b:SetScript("OnEnter", function(self) self.hot = true paint(self) end)
    b:SetScript("OnLeave", reset)
    b:SetScript("OnMouseDown", function(self, key)
        if key == "LeftButton" and self:IsEnabled() then self.down = true paint(self) end
    end)
    b:SetScript("OnMouseUp", function(self) self.down = nil paint(self) end)
    b:SetScript("OnDisable", reset)
    b:SetScript("OnEnable", paint)
    b:SetScript("OnHide", reset)
    return b
end
local function button(parent, x, y, w, h, text, fn, style, symbol)
    return place(makeButton(parent, text, w, h, fn, style, symbol), x, y)
end
local function field(e)
    local row = not e:IsEnabled() and 5 or e:HasFocus() and 4 or 3
    if e.left then
        local y = 2 + row * 80
        e.left:SetTexCoord(356/512, 380/512, y/512, (y+76)/512)
        e.face:SetTexCoord(380/512, 484/512, y/512, (y+76)/512)
        e.right:SetTexCoord(484/512, 508/512, y/512, (y+76)/512)
    else
        plate(e.face, row, true)
    end
    e.hint:SetShown(e:GetText() == "" and not e:HasFocus())
end
local function makeInput(parent, w, h, hint, fn, enter)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(w, h)
    e:SetAutoFocus(false)
    Kit.SetFont(e, hint == "" and 15 or 13)
    e:SetTextColor(1, .89, .68)
    e:SetTextInsets(10, 10, 0, 0)
    e.face = sheet(e, "BACKGROUND")
    if hint == "" then
        e.face:SetAllPoints()
    else
        e.left, e.right = sheet(e, "BACKGROUND"), sheet(e, "BACKGROUND")
        e.left:SetPoint("TOPLEFT")
        e.left:SetPoint("BOTTOMLEFT")
        e.left:SetWidth(11)
        e.right:SetPoint("TOPRIGHT")
        e.right:SetPoint("BOTTOMRIGHT")
        e.right:SetWidth(11)
        e.face:SetPoint("TOPLEFT", 11, 0)
        e.face:SetPoint("BOTTOMRIGHT", -11, 0)
    end
    e.hint = Kit.Text(e, 13, DIM)
    e.hint:SetPoint("LEFT", 10, 0)
    e.hint:SetPoint("RIGHT", -10, 0)
    e.hint:SetText(hint)
    e:SetScript("OnEditFocusGained", field)
    e:SetScript("OnEditFocusLost", field)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnHide", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if enter and self:IsVisible() and not ui.confirm:IsShown() then enter() end
    end)
    e:SetScript("OnTextChanged", function(self, user)
        field(self)
        if fn then fn(self, self:GetText(), user) end
    end)
    field(e)
    return e
end
local function input(parent, x, y, w, max, fn)
    local box = makeInput(parent, w, 38, "", fn)
    box:SetNumeric(true)
    box:SetJustifyH("CENTER")
    box:SetMaxLetters(max)
    return place(box, x, y)
end
local function card(parent, x, y, width)
    local o = panel(parent, x, y, width, width * 1.39)
    o.w = width
    o.shade = texture(o, "da-shadow", width * .53, width * .746, width * 1.35, width * 1.65, nil, .85)
    o.face = o:CreateTexture(nil, "ARTWORK")
    o.face:SetPoint("CENTER")
    return o
end
local function paintCard(o, id, animate)
    o:SetShown(id ~= nil)
    if id then
        local fit = Cards.Fit(o, o.w)
        o.face:SetSize(fit.w, fit.h)
        Cards.Set(o.face, fit, id)
        if animate and id ~= o.id and Games.Motion() then Games.Pop(o, 1.09, .21) end
    end
    o.id = id
end
local function chips(parent, x, y, size)
    local b = panel(parent, x, y, size, size)
    local function stack(cx, cy, n, color)
        for i = 1, n do
            local yy = cy - (i - 1) * size * .11
            disc(b, cx, yy + 1, size * .66, size * .40, DARK)
            disc(b, cx, yy, size * .64, size * .39, color)
            if i == n then
                disc(b, cx, yy, size * .48, size * .29, WHITE)
                disc(b, cx, yy, size * .39, size * .22, color)
            end
        end
    end
    stack(size * .33, size * .55, 4, { .93, .31, .21 })
    stack(size * .72, size * .78, 3, GOLD)
    return b
end

local function tableArt(parent)
    local a = {}
    disc(parent, CX, CY + 13, 851, 407, DARK, .76)
    for _, k in ipairs({ -1, 1 }) do
        local x = CX + k * 210
        local rail = texture(parent, "pk-rail", x, CY, 420, 430)
        local felt = texture(parent, "pk-felt", x, CY, 420, 430, WHITE, 1, "BORDER")
        if k < 0 then rail:SetTexCoord(1, 0, 0, 1) felt:SetTexCoord(1, 0, 0, 1) end
        a[#a + 1] = felt
    end
    return a
end
local function paintArena()
    local room = ARENAS[R.arena]
    ui.room:SetTexture(Games.Media .. room[2], nil, nil, "TRILINEAR")
    ui.room:SetTexCoord(0, 1, .125, .875)
    local c = room[3]
    for _, felt in ipairs(ui.art) do felt:SetVertexColor(c[1] * 1.15, c[2] * 1.24, c[3] * 1.23) end
    ui.arena = R.arena
end
local function buildWelcome(parent)
    local s = panel(parent, CX, 292, W, 584)
    ui.welcome = s
    label(s, CX, 26, 540, 14, GOLD, "No limit  ·  2–6 players")
    label(s, CX, 91, 600, 33, WHITE, "Texas Hold'em")
    s.ac = {}
    for i, id in ipairs({ 1, 14, 27, 40 }) do
        local x = CX + (i - 2.5) * 51
        local o = card(s, x, 177 + math.abs(2.5 - i) * 6, 72)
        s.ac[i] = o
        paintCard(o, id)
        o.face:SetRotation((2.5 - i) * .1)
    end
    chips(s, CX - 161, 205, 49)
    chips(s, CX + 160, 205, 49)
    label(s, CX, 267, 660, 14, WHITE, "1,000 chips each   ·   Blinds start at 10 / 20 and double every 5 hands")
    texture(s, nil, CX, 454, W - 6, 258, DARK, .95)
    texture(s, nil, CX, 326, W - 6, 1, GOLD, .4)
    label(s, CX, 345, 440, 13, GOLD, "Choose your table")
    s.choices = {}
    for i, room in ipairs(ARENAS) do
        local b = panel(s, 155 + (i - 1) * 206, 399, 194, 78, "Button")
        local art = texture(b, room[2], 97, 39, 194, 78)
        art:SetTexCoord(0, 1, .23, .77)
        Kit.Gradient(b, "VERTICAL", DARK, .97, .04, "ARTWORK"):SetAllPoints()
        b.line = texture(b, nil, 97, 77, 194, 2, room[4], 1, "OVERLAY")
        b.tick = texture(b, "sk-crown", 172, 16, 23, 23, nil, 1, "OVERLAY")
        b.name = label(b, 97, 58, 180, 15, WHITE, room[1])
        b:SetScript("OnClick", function()
            R.arena, R.note = i, nil
            if FojjiCoreDB then FojjiCoreDB.pokerArena = i end
            snd.Play("arc-paper")
            P.Paint()
        end)
        b:SetScript("OnEnter", function(self) self:SetAlpha(1) end)
        b:SetScript("OnLeave", function(self) self:SetAlpha(R.arena == i and 1 or .75) end)
        s.choices[i] = b
    end
    s.buy = label(s, 146, 470, 172, 14, WHITE, "Buy-in (gold)", "LEFT")
    s.amount = input(s, 260, 470, 88, 4, function() if s.host then P.Paint() end end)
    s.amount:SetText("0")
    s.price = label(s, 390, 470, 150, 14, GOLD)
    s.practice = button(s, 576, 470, 184, 40, "Free practice", function() P.Practice(R.arena) end, CALL, 4)
    s.host = button(s, 773, 470, 193, 40, "Open table", function()
        if not P.Host(tonumber(s.amount:GetText()) or 0, R.arena) then
            R.note = "WoW has paused invites. Try again when chat is available."
            P.Paint()
        end
    end, RAISE, 5)
    s.info = label(s, CX, 522, 850, 13, WHITE)
    s.note = label(s, CX, 548, 850, 13, DIM)
end
local function welcome()
    local s = ui.welcome
    for i, b in ipairs(s.choices) do
        b.tick:SetShown(i == R.arena)
        b.line:SetShown(i == R.arena)
        b.name:SetTone(i == R.arena and ARENAS[i][4] or WHITE)
        b:SetAlpha(i == R.arena and 1 or .75)
    end
    local n = tonumber(s.amount:GetText()) or 0
    write(s.price, P.Price(n))
    write(s.info, Tr(n > 0 and "Last player standing wins. Each loser trades the winner their buy-in." or "Play free with friends or practise against five bots."))
    write(s.note, Tr(R.note or "The host deals the cards. Play with people you trust. Gold trades are manual."), R.note and RED or DIM)
end

local PLACES = { { 464, 430 }, { 155, 359 }, { 155, 120 }, { 464, 61 }, { 773, 120 }, { 773, 359 } }
local SEATS = { [2] = {1,4}, [3] = {1,3,5}, [4] = {1,3,4,5}, [5] = {1,2,3,5,6}, [6] = {1,2,3,4,5,6} }
local function buildSeat(parent, pos)
    local b = panel(parent, pos[1], pos[2], 186, 74)
    b.rim = texture(b, "sf-glow", 93, 37, 308, 126, GOLD)
    b.rim:SetBlendMode("ADD")
    b.plate = texture(b, "pk-seat", 93, 37, 190, 80, WHITE)
    b.dash = texture(b, nil, 93, 1, 109, 2, GOLD, 1, "ARTWORK")
    b.tint = Kit.Gradient(b, "HORIZONTAL", GOLD, .25, .015, "BORDER")
    b.tint:SetPoint("TOPLEFT", 10, -2)
    b.tint:SetPoint("BOTTOMRIGHT", -10, 2)
    b.hand = { card(b, 25, 35, 38), card(b, 46, 35, 38) }
    b.hand[2]:SetFrameLevel(b.hand[1]:GetFrameLevel() + 1)
    if pos == PLACES[1] then
        for i, o in ipairs(b.hand) do
            o.w = 52
            o:ClearAllPoints()
            place(o, -58 + i * 46, 34, 52, 72)
            o.shade:SetAllPoints(o)
        end
    end
    b.dealer = panel(b, pos == PLACES[1] and 186 or 3, 0, 22, 22)
    disc(b.dealer, 11, 12, 24, 24, DARK)
    disc(b.dealer, 11, 11, 21, 21, WHITE)
    label(b.dealer, 11, 11, 20, 13, DARK, "D")
    b.title = label(b, 124, 15, 110, 13, WHITE)
    b.title:SetHeight(27)
    b.title:SetSpacing(0)
    b.chips = label(b, 124, 37, 110, 17, GOLD)
    b.info = label(b, 124, 56, 116, 12, DIM)
    b.timer = texture(b, nil, 93, 72, 182, 2, GOLD, 1, "OVERLAY")
    b.timer:ClearAllPoints()
    b.timer:SetPoint("BOTTOMLEFT", 14, 1)
    b.indicator = texture(b, "sk-crown", 93, -9, 25, 25, nil, 1, "ARTWORK")
    return b
end
local function showSeat(b, g, p, i, changed)
    local win = p.won and p.won > 0
    local turn, mine = g.turn == i, R.mine == i
    local c = win and WIN or turn and GOLD or ARENAS[R.arena][4]
    b:Show()
    b.rim:SetVertexColor(c[1], c[2], c[3])
    b.rim:SetAlpha((turn or win) and .92 or mine and .40 or 0)
    b.dash:SetShown(turn or win or mine)
    b.dash:SetVertexColor(c[1], c[2], c[3])
    b.tint:SetShown(turn or win)
    b.dealer:SetShown(g.dealer == i)
    b.timer:SetShown(turn and not R.bot and not R.sending)
    b.indicator:SetShown(win and true or false)
    if turn and not R.bot and not R.sending then ui.timer = b.timer end
    local dim = (p.left or p.fold and not mine) and .61 or 1
    b.title:SetAlpha(dim)
    b.chips:SetAlpha(dim)
    b.info:SetAlpha(dim)
    b.plate:SetVertexColor(dim, dim, dim)
    local name = mine and Tr("You") or Games.Name(p.name)
    playerName(b.title, name, mine and ARENAS[R.arena][4] or WHITE)
    write(b.chips, ("%d"):format(p.chips), win and WIN or GOLD)
    local note, tone = "", DIM
    if p.left then note = Tr("Left")
    elseif win then note, tone = Tr("Won %d"):format(p.won), WIN
    elseif turn then note, tone = Tr(mine and (R.sending and "Waiting" or "Your turn") or "To act"), GOLD
    elseif p.fold then note = Tr(p.chips == 0 and "Out" or "Folded")
    elseif p.rank then note = Tr(RANKS[p.rank])
    elseif p.chips == 0 then note, tone = Tr("All-in"), RED
    elseif p.action then
        note = p.action == 4 and Addon.TrAs("Check", "poker") or Tr(ACTIONS[p.action])
        if p.bet > 0 then note = note .. ("  %d"):format(p.bet) end
    end
    write(b.info, note, tone)
    for n = 1, 2 do
        local id = (mine or p.rank) and p.cards and p.cards[n] or (not p.fold and 53 or nil)
        paintCard(b.hand[n], id, changed)
        b.hand[n]:SetAlpha(p.fold and .45 or 1)
    end
    if win and changed and Games.Motion() then Games.Glint(b, "gold", 86, true) end
end
local invites = { height = 34, Input = makeInput, SetFont = Kit.SetFont }
function invites.Button(parent, text, w, h, fn)
    return makeButton(parent, text, math.max(w, math.ceil(Addon.UIKit.TextWidth(Tr(text), 13)) + 20), h, fn)
end
function invites.IconButton(parent, icon, size, _, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b:RegisterForClicks("LeftButtonUp")
    b.glyph = Kit.Glyph(b, icon, 14, GOLD)
    b.glyph:SetPoint("CENTER")
    b:SetScript("OnClick", fn)
    b:SetScript("OnEnter", function(self) self.glyph:SetVertexColor(1, 1, 1) end)
    b:SetScript("OnLeave", function(self) self.glyph:SetVertexColor(GOLD[1], GOLD[2], GOLD[3]) end)
    return b
end
local function buildLobby(parent)
    local s = panel(parent, CX, 294, W, 588)
    ui.lobby = s
    s.head = label(s, CX, 92, 570, 16, GOLD)
    s.pot = label(s, CX, 128, 600, 27, WHITE)
    s.rules = label(s, CX, 161, 610, 13, WHITE)
    s.seats = {}
    for i = 1, 6 do
        local x, y = 272 + ((i - 1) % 3) * 192, 218 + math.floor((i - 1) / 3) * 73
        local b = panel(s, x, y, 184, 63)
        texture(b, nil, 92, 31, 184, 62, DARK, .78)
        b.line = texture(b, nil, 92, 61, 184, 2, WIN)
        b.name = label(b, 92, 19, 178, 15, WHITE)
        b.name:SetHeight(32)
        b.name:SetSpacing(0)
        b.state = label(b, 92, 46, 174, 12, GOLD)
        s.seats[i] = b
    end
    s.rule = label(s, CX, 356, 620, 13, WHITE)
    s.count = label(s, CX, 395, 530, 16, GOLD)
    texture(s, nil, CX, 535, W - 6, 99, DARK, .93)
    s.row = Games.InviteRow(s, L, 484, nil, invites)
    place(s.row, 267, 520)
    s.agree = button(s, 612, 520, 173, 36, "Ready", P.Agree, CALL)
    s.go = button(s, 810, 520, 186, 36, "Deal cards", function() if L:IsHost() then L:Start() else P.Sync() end end, RAISE)
    s.wait = label(s, 265, 520, 456, 14, DIM)
    s.note = label(s, CX, 560, W - 50, 13, DIM)
end
local function lobby()
    local s, names = ui.lobby, L:Players()
    local count, yes, host = #names, 0, L:IsHost()
    local mine = R.agreed[Games.Key(Games.Base.PlayerName())]
    local same = R.lobbyID == table.concat(names, ",")
    write(s.head, Tr(ARENAS[R.arena][1]) .. "   ·   " .. P.Price(R.stake))
    write(s.pot, R.stake > 0 and Tr("Prize pool   %s"):format(Addon.Money(count * R.stake * 10000, 19)) or Tr("Free play"))
    write(s.rules, Tr("1,000 chips each   ·   Blinds start at 10 / 20 and double every 5 hands"))
    for i, b in ipairs(s.seats) do
        local name = names[i]
        local accepted = same and name and R.agreed[Games.Key(name)]
        if accepted then yes = yes + 1 end
        playerName(b.name, name and Games.Name(name) or Tr("Open seat"), name and WHITE or DIM)
        write(b.state, name and ((i == 1 and (Tr("Host") .. "   ·   ") or "") .. Tr(accepted and "Ready" or "Waiting")) or "", accepted and WIN or GOLD)
        b.line:SetShown(accepted and true or false)
        b:SetAlpha(name and 1 or .46)
    end
    write(s.rule, Tr(R.stake > 0 and "Last player standing wins. Each loser trades the winner their buy-in." or "Last player standing wins."))
    write(s.count, L.started and Tr("Dealing…") or (R.lock or R.acks) and Tr("Waiting for everyone to confirm.") or count == 1 and Tr("Invite someone to play.") or Tr("%d of %d ready"):format(yes, count))
    s.row:SetShown(host and not L.started and count < P.MAX)
    s.wait:SetShown(not host or count == P.MAX)
    write(s.wait, host and Tr("That lobby is full.") or Tr("Waiting for %s to deal."):format(Games.Name(L.host)))
    title(s.agree, mine and Tr("Not ready") or R.stake > 0 and Tr("Agree to %s"):format(Addon.Money(R.stake * 10000)) or Tr("Ready"), mine and TOOL or CALL, not mine and 3 or nil)
    s.agree:SetEnabled(same and count > 1 and not R.awaiting and not R.lock and not R.acks and not L.started)
    title(s.go, Tr(host and "Deal cards" or "Refresh"), host and RAISE or TOOL, host and 4 or 6)
    s.go:SetEnabled(not host or not R.acks and P.Ready())
    write(s.note, Tr("The host deals the cards. Play with people you trust. Gold trades are manual."))
end
local function leave()
    if not (R.g or L.sid) then return end
    if not (R.bot or R.g and (R.g.cancelled or R.g.champ)) and not ui.confirm:IsShown() then
        ui.lobby.row.box:ClearFocus()
        ui.actions.amount:ClearFocus()
        ui.confirm:Show()
        write(ui.confirm.text, Tr(L:IsHost() and "Close the table for everyone?" or R.g and "Leave the table and forfeit your chips?" or "Leave the table?"))
        return
    end
    ui.confirm:Hide()
    P.Leave()
end
local function act(op)
    local g = R.g
    if not g or g.turn ~= R.mine or ui.confirm:IsShown() then return end
    local target
    if op == "R" then
        local _, low, cap = P.Limits(g)
        target = tonumber(ui.actions.amount:GetText())
        if not low or not target or target > cap or target < low then return end
    end
    P.Move(op, target)
end
local function choosePreset(a, selected)
    if a.preset == selected then return end
    if a.preset then a.preset.chosen = nil paint(a.preset) end
    a.preset = selected
    if selected then selected.chosen = true paint(selected) end
end
local function updateBet(box)
    local g, a = R.g, ui.actions
    if box then choosePreset(a) end
    if not g or g.turn ~= R.mine or not a.bet then return end
    local _, low, cap = P.Limits(g)
    local n = tonumber(a.amount:GetText()) or 0
    a.bet:SetEnabled(low and n >= low and n <= cap and not R.sending or false)
    local text = Tr(n == cap and "All-in" or g.price > 0 and "Raise to" or "Bet")
    if a.bet:IsEnabled() then text = text .. (" %d"):format(n) end
    title(a.bet, text, RAISE, 2)
end
local function setBet(frac, preset)
    local g = R.g
    if not g or g.turn ~= R.mine then return end
    local call, low, cap = P.Limits(g)
    if not low then return end
    local n = frac and math.max(low, math.min(cap, g.price + math.floor((g.pot + call) * frac))) or cap
    ui.actions.amount:SetText(("%d"):format(n))
    choosePreset(ui.actions, preset)
    updateBet()
end
local function buildPlay(parent)
    local s = panel(parent, CX, 294, W, 588)
    ui.play, ui.seats, ui.cards = s, {}, {}
    for i, pos in ipairs(PLACES) do ui.seats[i] = buildSeat(s, pos) end
    for i = 1, 5 do
        local x = CX + (i - 3) * 74
        texture(s, nil, x, CY, 66, 92, WHITE, .13)
        texture(s, nil, x, CY, 64, 90, DARK, .40)
        ui.cards[i] = card(s, x, CY, 64)
    end
    s.stage = label(s, CX, 125, 395, 13, DIM)
    s.pot = label(s, CX, 158, 252, 24, GOLD)
    s.coins = panel(s, CX - 86, 157, 48, 44)
    texture(s.coins, "pk-chip", 16, 18, 28, 28)
    texture(s.coins, "pk-chip", 30, 27, 27, 27)
    s.outcome = label(s, CX, 313, 384, 16, WHITE)
    s.detail = label(s, CX, 341, 384, 13, DIM)
    texture(s, nil, 106, 36, 206, 53, DARK, .72)
    s.meta = label(s, 165, 25, 294, 13, GOLD, nil, "LEFT")
    s.blinds = label(s, 164, 48, 292, 13, WHITE, nil, "LEFT")
    texture(s, nil, W - 77, 53, 120, 23, DARK, .85)
    s.price = label(s, W - 77, 53, 112, 13, GOLD)
    local a = panel(s, CX, 535, W - 6, 98)
    ui.actions = a
    texture(a, nil, CX - 3, 49, W - 6, 98, DARK, .95)
    texture(a, nil, CX - 3, 0, W - 6, 1, GOLD, .32)
    a.hint = label(a, 166, 22, 286, 13, DIM, nil, "LEFT")
    a.fold = button(a, 83, 60, 120, 40, "Fold", function() act("F") end, FOLD, 0)
    a.call = button(a, 231, 60, 160, 40, "Check", function() act("C") end, CALL, 3)
    a.low = button(a, 363, 60, 58, 32, "Min", function(b) setBet(0, b) end, PRESET)
    a.half = button(a, 437, 60, 80, 32, "Half pot", function(b) setBet(.5, b) end, PRESET)
    a.pot = button(a, 514, 60, 64, 32, "Pot", function(b) setBet(1, b) end, PRESET)
    a.max = button(a, 590, 60, 78, 32, "All-in", function(b) setBet(nil, b) end, PRESET)
    a.amount = input(a, 692, 60, 82, 4, updateBet)
    a.bet = button(a, 820, 60, 160, 40, "Raise to", function() act("R") end, RAISE, 2)
    a.range = label(a, 617, 22, 563, 13, DIM, nil, "RIGHT")
    a.settlement = label(a, CX - 3, 25, W - 38, 16, WIN)
    a.done = button(a, CX - 3, 64, 198, 38, "Back to tables", P.Leave, TOOL, 4)
    a.retry = button(a, CX - 116, 64, 194, 38, "Play again", function() P.Leave() P.Practice(R.arena) end, CALL, 6)
    a.controls = { a.hint, a.fold, a.call, a.low, a.half, a.pot, a.max, a.amount, a.bet, a.range }
end

local FACES = { "A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A" }
local function best(g, hand)
    local v, rank = P.Eval(g.board, hand.cards)
    local a, b, c, d, e = math.floor(v / 50625) % 15, math.floor(v / 3375) % 15, math.floor(v / 225) % 15, math.floor(v / 15) % 15, v % 15
    if rank == 2 then b, c, d, e = a, b, c, d
    elseif rank == 3 then b, c, d, e = a, b, b, c
    elseif rank == 4 then b, c, d, e = a, a, b, c
    elseif rank == 5 or rank == 9 then b, c, d, e = a-1, a-2, a-3, a-4
    elseif rank == 7 then b, c, d, e = a, a, b, b
    elseif rank == 8 then b, c, d, e = a, a, a, b end
    return Tr(RANKS[rank]) .. "   ·   " .. table.concat({ FACES[a], FACES[b], FACES[c], FACES[d], FACES[e] }, " ")
end
local function actions(g, changed)
    local a = ui.actions
    local over = P.Finished()
    for _, t in ipairs(a.controls) do t:SetShown(not over) end
    a.settlement:SetShown(over)
    a.done:SetShown(over)
    a.retry:SetShown(over and R.bot or false)
    if over then
        title(a.done, Tr("Back to tables"), R.bot and TOOL or RAISE, 4)
        a.done:ClearAllPoints()
        place(a.done, R.bot and CX + 105 or CX - 3, 64)
        local message = Tr("Table closed")
        if g.champ then
            local winner = Games.Name(g.seats[g.champ].name)
            if g.stake > 0 then
                message = Tr("%s wins %s. Each other player trades %s to %s."):format(winner, Addon.Money(g.stake * #g.seats * 10000), Addon.Money(g.stake * 10000), winner)
            else message = g.champ == R.mine and Tr("You win the table!") or Tr("%s wins the table!"):format(winner) end
        elseif R.bot then message = Tr("Out of chips") end
        write(a.settlement, message, g.champ == R.mine and WIN or g.champ and GOLD or DIM)
        return
    end
    local turn = g.turn == R.mine and not R.sending
    local call, low, cap = P.Limits(g)
    a.fold:SetEnabled(turn)
    a.call:SetEnabled(turn)
    local callText = turn and call > 0 and Tr("Call %d"):format(call) or Addon.TrAs("Check", "poker")
    if turn and call > 0 and call == g.seats[R.mine].chips then callText = callText .. "  ·  " .. Tr("All-in") end
    title(a.call, callText, CALL, turn and call > 0 and 1 or 3)
    if not turn or not low then low = nil end
    a.amount:SetEnabled(low ~= nil)
    field(a.amount)
    if changed or not low then
        choosePreset(a)
        a.amount:ClearFocus()
        a.amount:SetText(low and ("%d"):format(low) or "")
    end
    for _, b in ipairs({ a.low, a.half, a.pot, a.max }) do b:SetEnabled(low ~= nil) end
    if low then updateBet() else a.bet:SetEnabled(false) title(a.bet, Tr("Raise to"), RAISE, 2) end
    local info = ""
    if low then info = Tr("Total bet this round   ·   %d to %d"):format(low, cap)
    elseif turn then info = Tr("You can call or fold.")
    elseif g.street == 4 then info = Tr("Next hand shortly")
    end
    write(a.range, info)
    local hand = g.seats[R.mine]
    local status = Tr("Your cards")
    if hand.fold then status = Tr(hand.chips == 0 and "Out" or "Folded")
    elseif #g.board >= 3 and hand.cards then
        status = best(g, hand)
    end
    write(a.hint, status .. (g.street < 4 and hand.bet > 0 and ("   ·   " .. Tr("Bet %d"):format(hand.bet)) or ""), turn and GOLD or DIM)
end

local function clock()
    if not (ui.timer and R.stamp) then return end
    local n = math.max(0, 60 - (GetTime() - R.stamp))
    ui.timer:SetWidth(math.max(1, 158 * n / 60))
    local c = n <= 10 and RED or GOLD
    ui.timer:SetVertexColor(c[1], c[2], c[3])
    if n <= 10 and R.g and R.g.turn == R.mine and not R.sending then
        local sec = math.ceil(n)
        if sec ~= ui.seconds then
            write(ui.play.outcome, Tr("Your turn") .. "   ·   " .. sec, RED)
            ui.seconds = sec
        end
    end
end
local function countdown(self, dt)
    self.elapsed = (self.elapsed or 0) + dt
    if self.elapsed >= .25 then self.elapsed = 0 clock() end
end
local function play()
    local s, g = ui.play, R.g
    ui.seconds = nil
    local changed = ui.rev ~= R.rev or ui.session ~= (L.sid or R.bot)
    ui.rev, ui.session, ui.timer = R.rev, L.sid or R.bot, nil
    for _, b in ipairs(ui.seats) do b:Hide() end
    for i, p in ipairs(g.seats) do
        local pos = SEATS[#g.seats][(i - R.mine) % #g.seats + 1]
        showSeat(ui.seats[pos], g, p, i, changed)
    end
    write(s.meta, Tr(ARENAS[g.arena][1]))
    write(s.blinds, Tr("Blinds %d / %d"):format(g.bb / 2, g.bb))
    write(s.price, R.bot and Tr("Free practice") or P.Price(g.stake))
    local stage = g.street == 2 and Addon.TrAs("Turn", "poker") or Tr(STREETS[g.street + 1])
    if g.street == 4 then
        local showdown
        for _, p in ipairs(g.seats) do if p.rank then showdown = true break end end
        if not showdown then stage = Tr("Hand over") end
    end
    write(s.stage, Tr("Hand %d"):format(g.hand) .. "   ·   " .. stage)
    write(s.pot, Tr("Pot %d"):format(g.pot))
    for i, o in ipairs(ui.cards) do paintCard(o, g.board[i], changed) end
    local main, detail, col
    if g.street == 4 then
        local winners, rank, first = {}, nil, nil
        for i, p in ipairs(g.seats) do
            if p.won then
                winners[#winners + 1] = i == R.mine and Tr("You") or Games.Name(p.name)
                rank, first = p.rank, p
            end
        end
        main = #winners == 1 and Tr("Winner   ·   %s"):format(winners[1]) or g.pots > 1 and Tr("%d pots awarded"):format(g.pots) or Tr("Split pot")
        if g.pots > 1 and #winners == 1 then detail = Tr("%d pots awarded"):format(g.pots)
        elseif g.pots > 1 then detail = ""
        else detail = rank and best(g, first) or Tr("Everyone else folded.") end
        col = WIN
    elseif g.turn == 0 then
        main = Tr("Dealing…")
    else
        local mine = g.turn == R.mine
        main = R.sending and Tr("Waiting for the host") or mine and Tr("Your turn") or Tr("Waiting for %s"):format(Games.Name(g.seats[g.turn].name))
        col = mine and GOLD or WHITE
        local call = P.Limits(g)
        detail = R.sending and "" or mine and (call > 0 and Tr("%d to call"):format(call) or Tr("You can check.")) or Tr("Current bet %d"):format(g.price)
    end
    write(s.outcome, main, col or WHITE)
    write(s.detail, detail)
    actions(g, changed)
    s:SetScript("OnUpdate", ui.timer and countdown or nil)
    clock()
    if g.champ or g.cancelled then ui.confirm:Hide() end
    if changed then
        if g.street == 4 then snd.Play(g.champ == R.mine and "arc-victory" or g.seats[R.mine].won and "arc-coin" or "arc-paper")
        elseif ui.lastHand ~= g.hand or ui.lastStreet ~= g.street then snd.Play("arc-deal")
        elseif not R.bot or not g.seats[R.mine].fold then snd.Play(ui.lastPot ~= g.pot and "arc-coin" or "arc-click") end
        if Games.Motion() and ui.lastPot ~= g.pot then Games.Pop(s.coins, 1.19, .24) end
        ui.lastHand, ui.lastStreet, ui.lastPot = g.hand, g.street, g.pot
    end
end
function P.Paint()
    if not f or not f:IsShown() then return end
    if ui.arena ~= R.arena then paintArena() end
    local inRoom = L.sid ~= nil or R.g ~= nil
    ui.welcome:SetShown(not inRoom)
    ui.lobby:SetShown(inRoom and not R.g)
    ui.play:SetShown(R.g ~= nil)
    ui.exit:SetShown(inRoom)
    ui.sync:SetShown(L.started and R.g and not R.g.champ and not L:IsHost() or false)
    if not inRoom then
        ui.confirm:Hide()
        ui.rev, ui.session, ui.timer, ui.lastHand = nil, nil, nil, nil
        welcome()
    elseif R.g then play() else lobby() end
end
local function build()
    f = Kit.Window("FojjiCorePoker", "Texas Hold'em", W, H)
    snd = Games.Sound("poker", f)
    Games.HeaderTools(f, {
        sound = snd,
        help = "Make the best five-card hand from your two cards and the five on the table. Raise to the total you want to bet this round. The last player with chips wins. After 60 seconds you check if possible, otherwise you fold.",
        closeTip = function() return "Hide the table. Type /fc poker to return." end,
    })
    ui = { win = f }
    local page = panel(f, CX, 332, W - 6, H - 42)
    page:ClearAllPoints()
    page:SetPoint("TOPLEFT", 0, -40)
    ui.room = texture(page, ARENAS[1][2], CX, 292, W - 6, H - 42)
    texture(page, nil, CX, 292, W - 6, H - 42, DARK, .28)
    ui.art = tableArt(page)
    buildWelcome(page)
    buildLobby(page)
    buildPlay(page)
    ui.exit = button(page, W - 77, 23, 120, 30, "Leave table", leave, TOOL)
    ui.sync = button(page, W - 196, 23, 102, 30, "Refresh", P.Sync, TOOL, 6)
    local c = panel(page, CX, 292, W - 6, H - 42)
    c:SetFrameLevel(page:GetFrameLevel() + 20)
    c:EnableMouse(true)
    texture(c, nil, CX - 3, 292, W - 6, H - 42, DARK, .84)
    c.text = label(c, CX - 3, 255, 690, 21, WHITE)
    c.yes = button(c, CX + 85, 318, 156, 36, "Leave table", leave, FOLD)
    c.no = button(c, CX - 91, 318, 156, 36, "Cancel", function() c:Hide() end, TOOL)
    c:Hide()
    ui.confirm = c

    f:HookScript("OnHide", function() c:Hide() end)
    Games.Window(f, "poker")
    f:HookScript("OnShow", function() P.Resume() P.Paint() end)
    if FojjiCoreDB and ARENAS[FojjiCoreDB.pokerArena] and not L.sid then R.arena = FojjiCoreDB.pokerArena end
end
function P.Open()
    if not f then build() end
    if f:IsShown() then P.Paint() else f:Show() end
end
function P.Visible() return f and f:IsShown() end
function P._ui() return ui end
Games.Register({
    key = "poker", name = "Texas Hold'em", category = "party", order = 24, players = "2-6",
    desc = "Host a no-limit table or practise against bots.",
    slash = { "poker", "holdem" }, theme = "solitaire",
    open = function() if P.Visible() then f:Hide() else P.Open() end end,
    isOpen = P.Visible,
    status = function()
        if not P.Finished() and (L.sid or R.bot) then return { badge = "live", badgeText = R.g and "Playing" or "In a lobby" } end
    end,
})
