local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local FDJ = Addon.Games.Base
local Games = Addon.Games
local Kit, C = FDJ.Kit, FDJ.Colors

local DR = {}
Games.Deathroll = DR

local CHALLENGE_TIME = 60
local IDLE_TIME = 300
local game, invite, setup, view
local seen = {}

local function me() return FDJ.PlayerName() end
local function short(n) return n and Games.Name(n) or n end
local function key(n) return Games.Key(n) or "" end
local same = Games.Same
local function side(s, who) if same(who, s.a) then return "a" elseif same(who, s.b) then return "b" end end
-- names are always painted in a class colour lifted until it reads on a dark background
local function paint(name) return "|cff" .. Games.ClassHex(short(name), true) .. (short(name) or "?") .. "|r" end
local function other(s, who) return same(who, s.a) and s.b or s.a end
local function amIn(s) return s and (same(s.a, me()) or same(s.b, me())) end
local function wagerText(s) return s.wager and (" for " .. s.wager) or "" end
local function cleanWager(value)
    if type(value) ~= "string" then return nil end
    local text = value:gsub("[~|%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    -- Older clients cap wagers at 40 bytes. Keep the last character intact.
    local n = 40
    while n > 0 and (text:byte(n + 1) or 0) >= 128 and text:byte(n + 1) < 192 do n = n - 1 end
    text = text:sub(1, n)
    return text ~= "" and text or nil
end

local function moneyOf(w)
    if type(w) ~= "string" then return nil end
    local gold = w:match("^%s*(%d+)%s*[gG]?%s*$")
    return gold and tonumber(gold) or nil
end
local function coins(g)
    return tostring(math.floor(g or 0)) .. "|cffffd100g|r"
end

local plainName = Games.Key
local function myStats()
    FojjiCoreDB.drStats = FojjiCoreDB.drStats or {}
    local k = Games.Slot(FojjiCoreDB.drStats, me()) or "?"
    FojjiCoreDB.drStats[k] = FojjiCoreDB.drStats[k] or { won = 0, lost = 0, w = 0, l = 0, gold = true }
    local m = FojjiCoreDB.drStats[k]
    if not m.gold then m.won, m.lost, m.gold = math.floor(m.won / 10000), math.floor(m.lost / 10000), true end
    return m
end
local function guildStore()
    FojjiCoreDB.drGuild = FojjiCoreDB.drGuild or {}
    if not FojjiCoreDB.drNames4 then
        FojjiCoreDB.drNames4 = true
        Games.Rekey(FojjiCoreDB.drGuild, function(e, was) return (e.t or 0) > (was.t or 0) end)
    end
    return FojjiCoreDB.drGuild
end
local send
local refreshBoard
local function share(force)
    if not Addon.Games.CanShare() then return end
    if not (IsInGuild and IsInGuild()) then return end
    local m = myStats()
    if m.w + m.l == 0 then return end
    if not force and time() - (m.sent or 0) < 3600 then return end
    m.sent = time()
    send("G", ("%d~%d~%d~%d"):format(m.won, m.lost, m.w, m.l), "GUILD")
end
C_Timer.After(50, function() if FojjiCoreDB then share() end end)
table.insert(Games.onOpen, function() if not (game and game.spectating) then share() end end)

local function say(text)
    local channel = FDJ.GroupChannel()
    if not (channel and FDJ.Say(text, channel)) then FDJ.Print(text) end
end

local ROLL
do
    local fmt = type(RANDOM_ROLL_RESULT) == "string" and RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    fmt = fmt:gsub("%%%d%$", "%%")
    ROLL = "^" .. fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
end
local function parseRoll(text)
    text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local who, roll, lo, hi = text:match(ROLL)
    if not who then who, roll, lo, hi = text:match("^(.-)%s+%S+%s+(%d+)%s*%((%d+)%s*%-%s*(%d+)%)") end
    return who, tonumber(roll), tonumber(lo), tonumber(hi)
end

-- ------------------------------------------------------------------ the game window
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local SOFT = { 0.682, 0.702, 0.737 }
local PALE = { 0.82, 0.84, 0.88 }
local GOLD = { 1, 0.81, 0.39 }
local LOSS = { 1, 0.478, 0.42 }
local AMBER = { 1, 0.76, 0.30 }
local WIN_W, WIN_H, PAD = 500, 468, 14
local CARD_W, CARD_H, CARD_Y = 230, 146, 166
local BAR_W = WIN_W - PAD * 2 - 2
local TRAIL_MAX, TRAIL_X, TRAIL_STEP = 10, 106, 30
local GOLD_ICON = "|TInterface\\MoneyFrame\\UI-GoldIcon:14:14:2:0|t"
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"

local function commas(n)
    n = math.floor(tonumber(n) or 0)
    if Games.Commas then return Games.Commas(n) end
    local text = tostring(n)
    while true do
        local out, k = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
        text = out
        if k == 0 then return text end
    end
end
-- 1234 -> "1.2k": the trail chips are small, the tooltip has the full number
local function brief(n)
    if n < 1000 then return tostring(n) end
    if n < 10000 then
        local t = math.floor(n / 100)
        return t % 10 == 0 and ("%dk"):format(t / 10) or ("%d.%dk"):format(math.floor(t / 10), t % 10)
    end
    if n < 1000000 then return ("%dk"):format(math.floor(n / 1000)) end
    local t = math.floor(n / 100000)
    return t % 10 == 0 and ("%dM"):format(t / 10) or ("%d.%dM"):format(math.floor(t / 10), t % 10)
end
local function put(fs, text)
    if fs.drText ~= text then
        fs.drText = text
        fs:SetText(text)
    end
end
local function tone(fs, c)
    if fs.drTone ~= c then
        fs.drTone = c
        fs:SetTextColor(c[1], c[2], c[3])
    end
end
local function hexOf(name) return Games.ClassHex(short(name), true) end
local function rgbOf(hex)
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255, (tonumber(hex:sub(3, 4), 16) or 255) / 255, (tonumber(hex:sub(5, 6), 16) or 255) / 255
end
local function goldText(g, sign) return (sign or "") .. commas(g) .. " " .. GOLD_ICON end

-- a glow that breathes by itself: an animation the game client runs, no code per frame
local function pulser(region, hi, lo, secs)
    local g = region:CreateAnimationGroup()
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(hi)
    a:SetToAlpha(lo)
    a:SetDuration(secs)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    g:SetLooping("BOUNCE")
    return g
end
-- a one-off fade: the region rests invisible and flashes from the given alpha down to nothing
local function fader(region, from, secs)
    region:SetAlpha(0)
    local g = region:CreateAnimationGroup()
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(from)
    a:SetToAlpha(0)
    a:SetDuration(secs)
    if a.SetSmoothing then a:SetSmoothing("OUT") end
    return g
end
local function run(g, on)
    if on then
        -- the game client stops these when the window is hidden, so look as well as remember
        if not g.drOn or not g:IsPlaying() then g.drOn = true g:Play() end
    elseif g.drOn then
        g.drOn = nil
        g:Stop()
    end
end
local function replay(g)
    if g:IsPlaying() then g:Stop() end
    g:Play()
end

local function rollClick(self)
    local s = game
    if not s or s.done or s.spectating or not amIn(s) or not RandomRoll then return end
    if s.rolling and GetTime() - s.rolling < 3 then return end
    if s.phase == "rolloff" then
        if s.off[side(s, me()) or "?"] ~= nil then return end
        s.rolling = GetTime()
        RandomRoll(1, 100)
    elseif same(s.turn, me()) then
        s.rolling = GetTime()
        RandomRoll(1, s.max)
    else
        return
    end
    if self.SetEnabled then self:SetEnabled(false) end
    if view and view.session == s then put(view.status, "Rolling...") end
    C_Timer.After(3, function()
        if game == s and s.rolling and GetTime() - s.rolling >= 3 then s.rolling = nil end
        if view and view.session == s and DR.PaintView then DR.PaintView() end
    end)
end

local function canPost(s)
    return s and s.done and not s.ended and not s.spectating and amIn(s) and side(s, s.loser)
        and IsInGuild and IsInGuild()
end

local function postResult(self)
    local s = view.session
    if not canPost(s) or s.posted or not view:IsShown() then return end
    local winner = short(other(s, s.loser))
    local loser = short(s.loser)
    local gold = moneyOf(s.wager)
    local stake = gold and (commas(gold) .. "g") or s.wager
    local n = s.log and #s.log or 0
    local line = ("Deathroll: %s beat %s%s in %d %s. Started at %s."):format(winner, loser,
        stake and (" for " .. stake) or "", n, n == 1 and "roll" or "rolls", commas(s.start or 0))
    if #line > 255 or line:find("[|%c]") then
        line = ("Deathroll: %s beat %s in %d %s."):format(winner, loser, n, n == 1 and "roll" or "rolls")
    end
    if #line > 255 or line:find("[|%c]") or not FDJ.Say(line, "GUILD") then
        FDJ.Print("Deathroll: couldn't post to guild chat.")
        return
    end
    s.posted = true
    self:SetLabel("Shared")
    self:SetEnabled(false)
end

local function fit(fs, text, size, width)
    if fs.drFitText == text and fs.drFitWidth == width then return end
    fs.drFitText, fs.drFitWidth = text, width
    if Addon.UIKit.TextWidth then
        while size > 10 and Addon.UIKit.TextWidth(text, size) > width do size = size - 1 end
    end
    Kit.SetFont(fs, size)
    fs:SetWidth(width)
    fs:SetWordWrap(true)
end

local function card(parent)
    local col = CreateFrame("Frame", nil, parent)
    col:SetSize(CARD_W, CARD_H)
    Games.Panel(col)
    col.wash = Kit.Gradient(col, "VERTICAL", AMBER, 0, 0.12, "BACKGROUND", 2)
    col.plate = col:CreateTexture(nil, "BORDER", nil, 1)
    col.plate:SetPoint("TOPLEFT", 1, -1)
    col.plate:SetPoint("TOPRIGHT", -1, -1)
    col.plate:SetHeight(33)
    col.plate:SetColorTexture(0, 0, 0, 0.36)
    col.rule = Kit.Line(col, "TOP", C.borderDim, 1, 1, 2)
    col.rule:SetColorTexture(1, 1, 1, 1)
    col.name = Kit.Text(col, 14, C.white, "LEFT")
    col.name:SetPoint("LEFT", col, "TOPLEFT", 12, -18)
    col.you = Kit.Text(col, 10, SOFT, "RIGHT")
    col.you:SetPoint("RIGHT", col, "TOPRIGHT", -12, -18)
    col.you:SetText("YOU")
    col.you:Hide()
    col.nameHit = CreateFrame("Frame", nil, col)
    col.nameHit:SetPoint("TOPLEFT", 1, -1)
    col.nameHit:SetPoint("TOPRIGHT", -1, -1)
    col.nameHit:SetHeight(34)
    col.nameHit:EnableMouse(true)
    col.nameHit:SetScript("OnEnter", function(self)
        if col.who then Kit.Tip(self, short(col.who) or "?", nil, "ANCHOR_TOP") end
    end)
    col.nameHit:SetScript("OnLeave", function() Kit.HideTip() end)

    -- everything under the name plate dims together while it is the other player's go
    local body = CreateFrame("Frame", nil, col)
    body:SetPoint("TOPLEFT", 1, -34)
    body:SetPoint("BOTTOMRIGHT", -1, 1)
    col.body = body
    col.bigBox = CreateFrame("Frame", nil, body)
    col.bigBox:SetSize(10, 10)
    col.bigBox:SetPoint("CENTER", col, "TOP", 0, -63)
    col.glow = body:CreateTexture(nil, "BACKGROUND", nil, 3)
    col.glow:SetTexture(UI .. "glow-soft")
    col.glow:SetBlendMode("ADD")
    col.glow:SetSize(170, 96)
    col.glow:SetPoint("CENTER", col.bigBox, "CENTER", 0, 0)
    col.glow:SetVertexColor(1, 0.55, 0.25)
    col.flare = fader(col.glow, 0.9, 0.6)
    col.big = Kit.Text(col.bigBox, 34, C.white, "CENTER")
    col.big:SetPoint("CENTER")
    -- a die that tumbles beside the number while the roll is in the air
    col.die = body:CreateTexture(nil, "ARTWORK", nil, 2)
    col.die:SetTexture("Interface\\Icons\\INV_Misc_Dice_02")
    col.die:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    col.die:SetSize(26, 26)
    col.die:SetPoint("RIGHT", col.big, "LEFT", -10, 0)
    col.die:Hide()
    -- the loser's skull sits next to the 1, it never covers it
    col.skull = body:CreateTexture(nil, "OVERLAY", nil, 4)
    col.skull:SetTexture(SKULL)
    col.skull:SetSize(32, 32)
    col.skull:SetPoint("RIGHT", col.big, "LEFT", -8, 0)
    col.skull:Hide()
    col.note = Kit.Text(body, 11, SOFT, "CENTER")
    col.note:SetPoint("TOP", col, "TOP", 0, -85)
    col.note:SetWidth(CARD_W - 16)
    col.foot = Kit.Text(body, 12, SOFT, "CENTER")
    col.foot:SetPoint("BOTTOM", col, "BOTTOM", 0, 16)
    col.foot:SetWidth(CARD_W - 16)
    col.roll = Kit.Button(body, "", 176, 28, rollClick, "primary")
    col.roll:SetPoint("BOTTOM", col, "BOTTOM", 0, 9)
    col.roll:Hide()

    col.tag = Kit.Text(body, 11, AMBER, "LEFT")
    col.tag:SetPoint("BOTTOMLEFT", col, "BOTTOMLEFT", 14, 16)
    col.tag:Hide()
    return col
end

local function dress(window)
    local th = Games.Themes and Games.Themes.deathroll
    local fx = th and th.fx
    if th then th.fx = nil end
    Games.Dress(window, "deathroll")
    if th then th.fx = fx end
    if window.backdrop then window.backdrop:SetVertexColor(0.38, 0.38, 0.38) end
end

local function build()
    view = Kit.Window("FojjiCoreDeathroll", "Deathroll", WIN_W, WIN_H)
    view:SetFrameStrata("DIALOG")
    Games.Window(view, "deathroll")
    dress(view)
    Games.HeaderTools(view, {
        help = {
            "Take turns rolling. Whoever rolls a 1 loses.",
            "Each roll sets the top number for the next.",
        },
        sound = { On = function() return DR.SoundsOn() end, Set = function(on) FojjiCoreDB.drSounds = on and true or false end },
        -- the same as the End game button under the rolls: the game is called off and the other player is told
        endGame = {
            active = function()
                local s = view.session
                return s ~= nil and s == game and not s.done and not s.ended and amIn(s) and true or false
            end,
            finish = function() DR.End() end,
            ask = function()
                local log = view.session.log
                return log and #log > 0 and "End this game? Nobody wins." or nil
            end,
            tip = "Call this game off. Nobody wins.",
        },
    })

    local p = CreateFrame("Frame", nil, view)
    p:SetSize(WIN_W - PAD * 2, 108)
    p:SetPoint("TOP", 0, -48)
    Games.Panel(p, "dark")
    p.warm = Kit.Gradient(p, "HORIZONTAL", AMBER, 0.14, 0, "BACKGROUND", 2)
    p.cold = Kit.Gradient(p, "HORIZONTAL", LOSS, 0.15, 0, "BACKGROUND", 2)
    p.cap = Kit.Text(p, 11, AMBER, "LEFT")
    p.cap:SetPoint("TOPLEFT", 16, -12)
    local pill = CreateFrame("Frame", nil, p)
    pill:SetPoint("TOPRIGHT", -16, -5)
    pill:SetSize(320, 26)
    pill.text = Kit.Text(pill, 13, GOLD, "RIGHT")
    pill.text:SetPoint("RIGHT")
    view.pill = pill
    p.num = Kit.Text(p, 40, C.white, "LEFT")
    p.num:SetPoint("LEFT", p, "TOPLEFT", 16, -64)
    p.turn = Kit.Text(p, 17, C.white, "RIGHT")
    p.turn:SetPoint("RIGHT", p, "TOPRIGHT", -16, -50)
    p.sub = Kit.Text(p, 12, SOFT, "RIGHT")
    p.sub:SetPoint("RIGHT", p, "TOPRIGHT", -16, -81)
    p.sub:SetWidth(248)
    p.verdict = Kit.Text(p, 25, GOLD, "CENTER")
    p.verdict:SetPoint("CENTER", p, "TOP", 0, -51)
    p.verdictSub = Kit.Text(p, 13, PALE, "CENTER")
    p.verdictSub:SetPoint("CENTER", p, "TOP", 0, -82)
    view.plate = p

    local d = CreateFrame("Frame", nil, p)
    d:SetSize(BAR_W, 3)
    d:SetPoint("BOTTOM", 0, 1)
    d.track = d:CreateTexture(nil, "BACKGROUND")
    d.track:SetAllPoints()
    d.track:SetColorTexture(1, 1, 1, 0.08)
    view.danger = d
    view.dangerBar = d:CreateTexture(nil, "ARTWORK")
    view.dangerBar:SetPoint("TOPLEFT", 1, 0)
    view.dangerBar:SetPoint("BOTTOMLEFT", 1, 0)
    view.dangerBar:SetColorTexture(1, 1, 1, 1)
    view.dangerBar:SetWidth(1)
    view.dangerBar:Hide()
    view.dangerPulse = pulser(view.dangerBar, 1, 0.55, 0.55)

    view.left = card(view)
    view.left:SetPoint("TOPLEFT", PAD, -CARD_Y)
    view.right = card(view)
    view.right:SetPoint("TOPRIGHT", -PAD, -CARD_Y)
    view.cols = { view.left, view.right }

    local tr = CreateFrame("Frame", nil, view)
    tr:SetSize(WIN_W - PAD * 2, 62)
    tr:SetPoint("TOP", 0, -322)
    Games.Panel(tr, "dark")
    tr.names = {}
    for i = 1, 2 do
        local t = Kit.Text(tr, 11, C.white, "LEFT")
        t:SetPoint("LEFT", tr, "TOPLEFT", 10, i == 1 and -17 or -45)
        t:SetWidth(TRAIL_X - 12)
        tr.names[i] = t
    end
    tr.hint = Kit.Text(tr, 11, SOFT, "CENTER")
    tr.hint:SetPoint("CENTER", 68, 0)
    tr.chips, tr.links = {}, {}
    view.trail = tr

    view.status = Kit.Text(view, 12, PALE, "CENTER")
    view.status:SetPoint("CENTER", view, "TOP", 0, -404)
    view.endBtn = Kit.Button(view, "End game", 110, 28, function() DR.End() end)
    view.endBtn:SetPoint("BOTTOMLEFT", PAD, 14)
    view.leaveBtn = Kit.Button(view, "Stop watching", 138, 28, function() view:Hide() end)
    view.leaveBtn:SetPoint("BOTTOM", 0, 14)
    view.newBtn = Kit.Button(view, "Back to menu", 112, 28, function()
        view:Hide()
        DR.Setup(true)
    end)
    view.newBtn:SetPoint("BOTTOMLEFT", PAD, 14)
    view.rematchBtn = Kit.Button(view, "Rematch", 114, 28, function()
        local s = view.session
        view:Hide()
        if s then DR.Rematch(s) else DR.Setup(true) end
    end, "primary")
    view.rematchBtn:SetPoint("BOTTOMRIGHT", -PAD, 14)
    view.share = Kit.Button(view, "Share to guild", 132, 28, postResult, nil, "fc:icon-export")
    view.share:SetPoint("RIGHT", view.rematchBtn, "LEFT", -8, 0)
    view.share:Hide()
    -- a shortcut to pay up, for a gold game you lost to someone in your group
    view.tradeBtn = Kit.Button(view, "Trade", 86, 28, function()
        local s = view.session
        local foe = s and amIn(s) and other(s, me())
        local unit = foe and DR.UnitOf and DR.UnitOf(foe)
        if not unit then FDJ.Print(("Deathroll: %s isn't in your group any more."):format(foe and short(foe) or "They")) return end
        if InCombatLockdown and InCombatLockdown() then FDJ.Print("Deathroll: you can trade once the fight is over.") return end
        local okNear, near = pcall(CheckInteractDistance, unit, 2)
        if okNear and near == false then FDJ.Print(("Deathroll: %s is too far away to trade."):format(short(foe))) return end
        if InitiateTrade then pcall(InitiateTrade, unit) end
    end)
    view.tradeBtn:SetPoint("LEFT", view.newBtn, "RIGHT", 8, 0)
    view.tradeBtn:Hide()

    view.fx = CreateFrame("Frame", nil, view)
    view.fx:SetAllPoints(view)
    view.fx:SetFrameLevel(view:GetFrameLevel() + 40)
    view.flash = view.fx:CreateTexture(nil, "OVERLAY")
    view.flash:SetAllPoints(view)
    view.flash:SetColorTexture(1, 1, 1, 1)
    view.flash:SetBlendMode("ADD")
    view.flashAnim = fader(view.flash, 0.18, 0.32)
    view.shake = view:CreateAnimationGroup()
    for i, dx in ipairs({ 3, -6, 5, -3, 1 }) do
        local a = view.shake:CreateAnimation("Translation")
        a:SetOffset(dx, 0)
        a:SetDuration(0.05)
        a:SetOrder(i)
    end
    -- the loop only runs while dice spin, the number counts down or sparks fly
    Games.Loop(view, function(dt, loop) DR.Animate(dt, loop) end)
    view:HookScript("OnShow", function() if view.session and DR.PaintView then DR.PaintView() end end)
    view:HookScript("OnHide", function()
        DR.Settle()
        if view.session and view.session.spectating then DR.LeaveWatch() end
    end)
end

-- ------------------------------------------------------------------ painting
local function setDanger(s, value)
    local frac = 0
    if value and s.start and s.start > 1 then
        frac = 1 - math.log(math.max(1, value)) / math.log(s.start)
        frac = math.max(0, math.min(1, frac))
    end
    local w = math.floor((BAR_W - 2) * frac + 0.5)
    if w == view.dangerW then return end
    view.dangerW = w
    view.dangerBar:SetShown(w > 0)
    if w > 0 then
        view.dangerBar:SetWidth(w)
        -- amber at the start, red by the end
        view.dangerBar:SetVertexColor(1, 0.74 - 0.60 * frac, 0.22 - 0.16 * frac)
    end
end

local function showNumber(text)
    local num = view.plate.num
    local size = #text > 7 and 30 or 40
    if num.drSize ~= size then
        num.drSize = size
        Kit.SetFont(num, size)
    end
    put(num, text)
end

local function rollCount(s) return s.log and #s.log or 0 end

local function paintPlate(s, live)
    local p, stake = view.plate, view.pill.text
    local n = rollCount(s)
    local gold = moneyOf(s.wager)
    local watching = not amIn(s)
    local loss = s.done and not watching and same(s.loser, me())
    local header = s.done and "RESULT" or s.ended and "CANCELLED" or s.phase == "rolloff" and "OPENING ROLL" or "ROLL LIMIT"
    put(p.cap, watching and "SPECTATING" or header)
    tone(p.cap, loss and LOSS or s.ended and SOFT or AMBER)
    p.warm:SetShown(not s.ended and not loss)
    p.cold:SetShown(loss and true or false)
    p.num:SetShown(live)
    p.turn:SetShown(live)
    p.sub:SetShown(live)
    p.verdict:SetShown(not live)
    p.verdictSub:SetShown(not live)
    view.danger:SetShown(live and s.phase == "play")
    local caption
    if s.done and (gold or not s.wager) then
        caption = "Started at " .. commas(s.start)
    elseif gold then
        caption = goldText(gold)
    else
        caption = s.wager or "Friendly match"
    end
    fit(stake, caption, 13, 320)
    tone(stake, s.wager and not (s.done and gold) and GOLD or SOFT)
    put(stake, caption)
    if not live then
        local title, detail
        if s.done then
            local prize = gold and (" " .. goldText(gold)) or ""
            local after = n == 1 and "on the first roll" or ("on roll %d"):format(n)
            if watching then
                title = short(other(s, s.loser)) .. " wins" .. prize
            else
                title = (loss and "You lost" or "You win") .. prize
            end
            detail = (loss and "You" or paint(s.loser)) .. " rolled a 1 " .. after .. "."
        else
            title, detail = "Match cancelled", s.note or "No winner."
        end
        fit(p.verdict, title, 25, WIN_W - 2 * PAD - 34)
        fit(p.verdictSub, detail, 13, WIN_W - 2 * PAD - 24)
        tone(p.verdict, loss and LOSS or s.done and GOLD or SOFT)
        put(p.verdict, title)
        put(p.verdictSub, detail)
        if s.done and view.verdictFor ~= s then
            view.verdictFor = s
            Games.Pop(p.verdict, 1.06, 0.24)
        end
        return
    end
    local mine, turn, sub
    if s.phase == "rolloff" then
        tone(p.num, C.white)
        showNumber("1-100")
        mine = not watching and s.off[side(s, me())] == nil
        local nextUp = s.off.a and s.b or s.off.b and s.a
        turn = mine and "Your roll" or nextUp and paint(nextUp) or "Opening roll"
        sub = s.tie and ("Tied at %d  ·  Roll again"):format(s.tie) or "Highest roll goes first"
    else
        local m = s.max
        tone(p.num, m <= 5 and LOSS or m <= 20 and AMBER or C.white)
        if not view.count then showNumber(commas(m)) end
        mine = not watching and same(s.turn, me())
        turn = mine and "Your turn" or paint(s.turn)
        if m <= 20 then
            sub = ("Roll %d   ·   %.1f%% risk of a 1"):format(n + 1, 100 / math.max(1, m))
        else
            sub = ("Roll %d   ·   Started at %s"):format(n + 1, commas(s.start or m))
        end
    end
    fit(p.turn, turn, 17, 228)
    tone(p.turn, mine and AMBER or C.white)
    put(p.turn, turn)
    put(p.sub, sub)
end

local function paintCard(col, s, who, live)
    local sd = side(s, who) or "?"
    local mine = amIn(s) and same(who, me())
    local hex = hexOf(who)
    col.who, col.mine = who, mine
    put(col.name, "|cff" .. hex .. (short(who) or "?") .. "|r")
    fit(col.name, short(who), 14, CARD_W - (mine and 59 or 24))
    col.you:SetShown(mine)
    local lost = s.done and same(s.loser, who)
    local won = s.done and not lost
    if lost then
        col.rule:SetVertexColor(0.42, 0.43, 0.46)
    else
        col.rule:SetVertexColor(rgbOf(hex))
    end
    local active, value, note, foot, button = false, "-", "No roll yet", "Waiting", nil
    if s.phase == "rolloff" then
        local r = s.off[sd]
        active = live and r == nil
        if r then
            value, note = tostring(r), "opening roll"
        elseif s.tie then
            note = ("tied at %d, roll again"):format(s.tie)
        end
        if active and mine then button = "Roll 1-100" elseif active then foot = "Opening roll" end
    else
        local rolls = s.rolls[sd] or {}
        local last = rolls[#rolls]
        if last then
            local hi = s.his and s.his[sd]
            value = tostring(last)
            note = hi and ("out of %s"):format(commas(hi)) or "Last roll"
        elseif s.opening and s.opening[sd] then
            value = tostring(s.opening[sd])
            note = same(s.first, who) and "won the opening roll" or "opening roll"
        end
        active = live and same(s.turn, who)
        if active and mine then button = "Roll 1-" .. commas(s.max) elseif active then foot = "Rolling next" end
    end
    local gold = moneyOf(s.wager)
    if lost then
        foot = gold and ("|cff%s%s|r"):format(FDJ.Hex(LOSS), goldText(gold, "-")) or ""
    elseif won then
        foot = gold and ("|cff%s%s|r"):format(FDJ.Hex(C.good), goldText(gold, "+")) or ""
    elseif s.ended then
        foot = "Game called off"
    end
    col.big:SetText(value)
    if lost then col.big:SetTextColor(1, 0.36, 0.30) else col.big:SetTextColor(1, 1, 1) end
    -- make room for the skull beside the loser's 1
    if col.shift ~= (lost and true or false) then
        col.shift = lost and true or false
        col.bigBox:ClearAllPoints()
        col.bigBox:SetPoint("CENTER", col, "TOP", lost and 18 or 0, -63)
    end
    col.skull:SetShown(lost and true or false)
    col.die:Hide()
    put(col.note, note)
    col.roll:SetShown(button ~= nil)
    col.foot:SetShown(button == nil)
    if button then
        col.roll:SetLabel(button)
        col.roll:SetWidth(CARD_W - 24)
        col.roll:SetEnabled(not s.rolling)
    else
        put(col.foot, foot)
    end
    local result = won or lost
    col.tag:SetShown(result and true or false)
    col.foot:ClearAllPoints()
    if result then
        tone(col.tag, won and GOLD or LOSS)
        put(col.tag, won and "WON" or "LOST")
        col.foot:SetJustifyH("RIGHT")
        col.foot:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", -14, 16)
        col.foot:SetWidth(CARD_W - 92)
    else
        col.foot:SetJustifyH("CENTER")
        col.foot:SetPoint("BOTTOM", col, "BOTTOM", 0, 16)
        col.foot:SetWidth(CARD_W - 16)
    end
    col.wash:SetShown(active or won or false)
    Kit.EdgeColor(col, (active or won) and AMBER or C.borderDim, (active or won) and 0.78 or 1)
    col.active = active
end

local function chipTip(self)
    if self.tipTitle then Kit.Tip(self, self.tipTitle, self.tipBody, "ANCHOR_TOP") end
end
local function trailChip(tr, i)
    local chip = tr.chips[i]
    if chip then return chip end
    chip = Games.Chip(tr, 36, 20)
    chip:EnableMouse(true)
    chip:SetScript("OnEnter", chipTip)
    chip:SetScript("OnLeave", function() Kit.HideTip() end)
    chip.skull = chip:CreateTexture(nil, "ARTWORK")
    chip.skull:SetTexture(SKULL)
    chip.skull:SetSize(12, 12)
    chip.skull:SetPoint("LEFT", 5, 0)
    chip.skull:Hide()
    tr.chips[i] = chip
    return chip
end
local function trailLink(tr, i)
    local line = tr.links[i]
    if line == nil then
        line = tr.CreateLine and tr:CreateLine(nil, "ARTWORK") or false
        if line then
            line:SetThickness(1)
            line:SetColorTexture(1, 1, 1, 0.3)
        end
        tr.links[i] = line
    end
    return line
end

local function paintTrail(s)
    local tr = view.trail
    local log = s.log or {}
    local n = #log
    -- nothing moved since the last paint: leave the chips alone
    if tr.session == s and tr.count == n and tr.phase == s.phase then return end
    tr.session, tr.count, tr.phase = s, n, s.phase
    local hexA, hexB = hexOf(s.a), hexOf(s.b)
    for i = 1, 2 do
        local who = i == 1 and s.a or s.b
        fit(tr.names[i], short(who), 11, TRAIL_X - 16)
        put(tr.names[i], paint(who))
    end
    local shown = math.min(n, TRAIL_MAX)
    local skipped = n - shown
    -- the first chip is where the game started, or a count of the rolls that no longer fit
    local lead = trailChip(tr, 1)
    lead:ClearAllPoints()
    lead:SetSize(36, 20)
    lead:SetPoint("LEFT", tr, "TOPLEFT", TRAIL_X, -31)
    lead:SetFill(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.92)
    lead:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
    lead.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    lead.text:ClearAllPoints()
    lead.text:SetPoint("CENTER")
    lead.skull:Hide()
    if skipped > 0 then
        lead.text:SetText("+" .. skipped)
        lead.tipTitle = skipped == 1 and "1 earlier roll" or (skipped .. " earlier rolls")
        local lines = { ("Started at %s"):format(commas(s.start or 0)) }
        for i = 1, skipped do
            local e = log[i]
            lines[#lines + 1] = ("%s rolled %s (1-%s)"):format(short(e[1] == "a" and s.a or s.b), commas(e[2]), commas(e[3]))
        end
        lead.tipBody = lines
    else
        lead.text:SetText(brief(s.start or s.max or 0))
        lead.tipTitle = ("Started at %s"):format(commas(s.start or s.max or 0))
        lead.tipBody = "The starting number."
    end
    lead:Show()
    put(tr.hint, s.ended and "No rolls" or "Waiting for the first roll")
    tr.hint:SetShown(n == 0)
    local prev
    for j = 1, shown do
        local e = log[skipped + j]
        local chip = trailChip(tr, j + 1)
        local newest = j == shown
        local top = e[1] == "a"
        local hex = top and hexA or hexB
        local r, g, b = rgbOf(hex)
        local dead = e[2] == 1
        chip:ClearAllPoints()
        chip:SetSize(newest and 42 or 36, newest and 22 or 20)
        chip:SetPoint("LEFT", tr, "TOPLEFT", TRAIL_X + 42 + (j - 1) * TRAIL_STEP, top and -17 or -45)
        chip:SetFrameLevel(tr:GetFrameLevel() + 1 + j)
        chip.text:ClearAllPoints()
        if dead then
            chip:SetFill(0.42, 0.05, 0.04, 0.96)
            chip:SetEdge(1, 0.42, 0.36, 1)
            chip.text:SetPoint("CENTER", 6, 0)
        else
            if newest then chip:SetFill(0.11, 0.11, 0.13, 0.96) else chip:SetFill(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.92) end
            chip:SetEdge(r, g, b, newest and 1 or 0.6)
            chip.text:SetPoint("CENTER")
        end
        chip.skull:SetShown(dead)
        chip.text:SetTextColor(1, 1, 1)
        chip.text:SetText(brief(e[2]))
        chip.tipTitle = ("%s rolled %s (1-%s)"):format(short(top and s.a or s.b) or "?", commas(e[2]), commas(e[3]))
        chip.tipBody = dead and "Rolled a 1. Game over." or nil
        chip:Show()
        if prev then
            local line = trailLink(tr, j - 1)
            if line then
                local down = top and 1 or -1
                line:SetStartPoint("CENTER", prev, 12, 10 * down)
                line:SetEndPoint("CENTER", chip, newest and -15 or -12, -(newest and 11 or 10) * down)
                line:Show()
            end
        end
        prev = chip
    end
    for j = shown + 2, #tr.chips do tr.chips[j]:Hide() end
    for j = math.max(shown, 1), #tr.links do
        if tr.links[j] then tr.links[j]:Hide() end
    end
    if shown > 0 and tr.popped ~= n then Games.Pop(tr.chips[shown + 1], 1.2, 0.2) end
    tr.popped = n
end

local function record()
    local m = myStats()
    local n = m.won - m.lost
    local net = n > 0 and FDJ.Paint("good", "+" .. commas(n) .. "g") or n < 0 and ("|cff" .. FDJ.Hex(LOSS) .. "-" .. commas(-n) .. "g|r") or "0g"
    return ("Gold games    |cffffffff%d W|r   /   |cffffffff%d L|r      ·      Net  %s"):format(m.w, m.l, net)
end

local function paintFoot(s, live)
    local player = amIn(s) and not s.spectating
    view.endBtn:SetShown(live and player or false)
    view.leaveBtn:SetShown(live and not player)
    view.newBtn:SetShown(not live)
    view.rematchBtn:SetShown(not live and player or false)
    local trade = s.done and player and same(s.loser, me()) and moneyOf(s.wager) and DR.UnitOf(other(s, me()))
    view.tradeBtn:SetShown(trade and true or false)
    local shareable = not live and canPost(s)
    view.share:SetShown(shareable and true or false)
    view.share:SetEnabled(shareable and not s.posted or false)
    if shareable then view.share:SetLabel(s.posted and "Shared" or "Share to guild") end
    local text
    if s.ended and not s.done then
        text = "No result"
    elseif s.done then
        if player and moneyOf(s.wager) then
            text = record()
        else
            text = ("%s   ·   %s"):format(commas(s.start) .. " start", rollCount(s) == 1 and "1 roll" or (rollCount(s) .. " rolls"))
        end
    elseif s.phase == "rolloff" then
        text = s.tie and ("Tied on %d. Roll again."):format(s.tie) or "Both players roll from 1 to 100."
    elseif s.opening and rollCount(s) == 0 then
        text = ("%s goes first, %d to %d."):format(paint(s.first),
            s.opening[side(s, s.first)] or 0, s.opening[side(s, other(s, s.first))] or 0)
    elseif player and same(s.turn, me()) then
        text = s.rolling and "Rolling..." or ("/roll %d"):format(s.max)
    else
        text = ("%s rolls next."):format(paint(s.turn))
    end
    fit(view.status, text, 12, WIN_W - PAD * 2 - 16)
    put(view.status, text)
end

-- the heartbeat: a ticker that only exists while it's your go and the number is 10 or less
local snd
local function syncBeat()
    local s = view and view.session
    local want = s and s == game and not s.done and not s.ended and s.phase == "play" and amIn(s) and same(s.turn, me())
        and (s.max or 1000) <= 10 and view:IsVisible() or false
    if want and not view.beat then
        view.beat = C_Timer.NewTicker(1.1, function() snd("heart") end)
    elseif not want and view.beat then
        view.beat:Cancel()
        view.beat = nil
    end
end

local function paintView()
    local s = view and view.session
    if not s then return end
    if view.left.spin or view.right.spin then view.held = true return end
    view.held = nil
    local live = not (s.done or s.ended)
    paintPlate(s, live)
    paintCard(view.left, s, s.a, live)
    paintCard(view.right, s, s.b, live)
    -- the card whose go it isn't steps back a little
    local la, ra = view.left.active, view.right.active
    view.left.body:SetAlpha((live and ra and not la) and 0.7 or 1)
    view.right.body:SetAlpha((live and la and not ra) and 0.7 or 1)
    paintTrail(s)
    paintFoot(s, live)
    if not view.count then setDanger(s, s.done and 1 or (s.phase == "play" and not s.ended) and s.max or nil) end
    run(view.dangerPulse, live and s.phase == "play" and (s.max or 1000) <= 20)
    syncBeat()
end
DR.PaintView = paintView

-- ------------------------------------------------------------------ sound and motion
local SND = "Interface\\AddOns\\FojjiCore_Games\\media\\deathroll-"
local DICE = { spin = Games.Media .. "arc-roll.ogg", land = Games.Media .. "arc-dice.ogg" }
function DR.SoundsOn() return not (FojjiCoreDB and FojjiCoreDB.drSounds == false) end
function snd(name)
    if DR.SoundsOn() and PlaySoundFile and view and view:IsVisible() then pcall(PlaySoundFile, DICE[name] or SND .. name .. ".ogg", "SFX") end
end
local parts = {}
local function spark(x, y, vx, vy, life, size, r, g, b, rise)
    local p
    for i = 1, #parts do if not parts[i].on then p = parts[i] break end end
    if not p then
        p = { t = view.fx:CreateTexture(nil, "OVERLAY", nil, 3) }
        p.t:SetTexture(UI .. "ui-disc")
        p.t:SetBlendMode("ADD")
        parts[#parts + 1] = p
    end
    p.on, p.x, p.y, p.vx, p.vy, p.age, p.life, p.rise = true, x, y, vx, vy, 0, life, rise
    p.t:SetSize(size, size)
    p.t:SetVertexColor(r, g, b, 1)
    p.t:Show()
end
local function numberAt(col)
    local x = col == view.left and (PAD + CARD_W / 2) or (WIN_W - PAD - CARD_W / 2)
    return x, CARD_Y + 63
end
local function burst(col, n, r, g, b, speed)
    local x, y = numberAt(col)
    for _ = 1, n do
        local a = math.random() * 6.283
        local v = (speed or 120) * (0.4 + math.random())
        spark(x, y, math.cos(a) * v, math.sin(a) * v - 40, 0.5 + math.random() * 0.4, 4 + math.random() * 6, r, g, b)
    end
end

-- a roll came in: spin the number on that player's card for half a second before it lands
function DR.OnRoll(s, who, roll, hi, opening)
    if not (view and view.session == s and view:IsVisible()) then return end
    local col = same(who, s.a) and view.left or view.right
    col.spin = { t = 0, roll = roll, hi = math.max(2, hi or roll), tick = 0, opening = opening }
    col.big:SetTextColor(0.75, 0.75, 0.78)
    col.skull:Hide()
    col.die:Show()
    snd("spin")
    view.loop:Start()
end

local function flash(r, g, b)
    view.flash:SetVertexColor(r, g, b)
    view.flash:SetAlpha(0) -- it rests invisible; only the fade shows it
    replay(view.flashAnim)
end

local function land(col, s)
    local sp = col.spin
    col.spin = nil
    col.big:SetText(tostring(sp.roll))
    col.big:SetTextColor(1, 1, 1)
    col.die:Hide()
    if col.die.SetRotation then col.die:SetRotation(0) end
    Games.Pop(col.bigBox, 1.22, 0.21)
    Games.Glint(col.big, sp.roll <= 5 and "fire" or "ivory", 42, sp.roll == 1)
    replay(col.flare)
    snd("land")
    if sp.opening then
        burst(col, 6, 1, 0.9, 0.6, 90)
        return
    end
    if sp.roll == 1 and s.done then
        if Games.Motion() then flash(1, 0.1, 0.05) end
        burst(col, 40, 1, 0.25, 0.1, 220)
        burst(col, 12, 1, 1, 1, 260)
        if Games.Motion() then view.shake:Play() end
        snd("death")
        col.skull:Show()
        Games.Pop(col.skull, 1.9, 0.35)
        local win = col == view.left and view.right or view.left
        win.shine = 0
        C_Timer.After(0.6, function() if view and view.session == s and view:IsVisible() then snd("win") end end)
        return
    end
    -- the big number counts down from the old limit to the new one
    view.count = { from = sp.hi, to = sp.roll, t = 0, shown = sp.hi }
    if sp.roll <= 10 then
        burst(col, 16, 1, 0.45, 0.1, 150)
        if Games.Motion() then view.shake:Play() end
        if Games.Motion() then flash(1, 0.3, 0.1) end
    else
        burst(col, 6, 1, 0.9, 0.6, 90)
    end
end

-- One frame of motion. Stops its own loop as soon as nothing is moving any more.
function DR.Animate(dt, loop)
    local s = view.session
    local busy = false
    for i = 1, 2 do
        local col = view.cols[i]
        local sp = col.spin
        if sp then
            busy = true
            sp.t = sp.t + dt
            sp.tick = sp.tick - dt
            if sp.tick <= 0 then
                sp.tick = 0.03 + sp.t * 0.12
                col.big:SetText(tostring(math.random(1, sp.hi)))
            end
            if col.die.SetRotation then col.die:SetRotation(sp.t * 14) end
            if sp.t >= 0.5 then
                land(col, s)
                if view.session then paintView() end
            end
        end
        if col.shine then
            col.shine = col.shine + dt
            if col.shine < 2.5 then
                busy = true
                if math.random() < dt * 30 then
                    local x, y = numberAt(col)
                    spark(x + (math.random() - 0.5) * 170, y + (math.random() - 0.5) * 110, 0, -20, 0.6, 3 + math.random() * 5, 1, 0.82, 0.2, true)
                end
            else
                col.shine = nil
            end
        end
    end
    local c = view.count
    if c then
        busy = true
        c.t = c.t + dt
        local k = c.t / 0.4
        if k >= 1 or not s then
            view.count = nil
            if s and not (s.done or s.ended) and s.phase == "play" then
                showNumber(commas(s.max))
                setDanger(s, s.max)
                Games.Pop(view.plate.num, 1.25, 0.2)
            end
        else
            local v = math.floor(c.from + (c.to - c.from) * (1 - (1 - k) * (1 - k)) + 0.5)
            if v ~= c.shown then
                c.shown = v
                showNumber(commas(v))
                setDanger(s, v)
            end
        end
    end
    for i = 1, #parts do
        local p = parts[i]
        if p.on then
            p.age = p.age + dt
            if p.age >= p.life then
                p.on = nil
                p.t:Hide()
            else
                busy = true
                if not p.rise then p.vy = p.vy + 220 * dt end
                p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                p.t:ClearAllPoints()
                p.t:SetPoint("CENTER", view, "TOPLEFT", p.x, -p.y)
                p.t:SetAlpha(1 - p.age / p.life)
            end
        end
    end
    if not busy and loop then loop:Stop() end
end

-- The window was closed, or a new game takes it over: drop anything half-way through its motion.
function DR.Settle()
    if not view then return end
    for i = 1, 2 do
        local col = view.cols[i]
        col.spin, col.shine = nil, nil
        col.die:Hide()
    end
    view.count, view.held = nil, nil
    for i = 1, #parts do
        local p = parts[i]
        if p.on then p.on = nil p.t:Hide() end
    end
    if view.loop then view.loop:Stop() end
    if view.beat then view.beat:Cancel() view.beat = nil end
end

local function open(s)
    if not view then build() end
    DR.Settle()
    view.session = s
    view.gameKey = not s.spectating and "deathroll" or nil
    view.dangerW = nil
    for i = 1, 2 do
        local col = view.cols[i]
        col.skull:Hide()
        col.tag:Hide()
    end
    view:Show()
    paintView()
end

local function grouped(name)
    if not name or name == "" then return false end
    local n = IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
    local prefix = IsInRaid() and "raid" or "party"
    for i = 1, n do
        local u = prefix .. i
        if UnitExists(u) and not UnitIsUnit(u, "player") then
            if same(Games.UnitFullName(u), name) or same(UnitName(u), name) then return true end
        end
    end
    return false
end
DR.Grouped = grouped

local listener = CreateFrame("Frame")

-- A group offer follows the same public rolls as the players. It has no player controls.
local watch, watchToast
local WATCH_TIME = 20
local function syncListener()
    if game or watch then listener:RegisterEvent("CHAT_MSG_SYSTEM")
    else listener:UnregisterEvent("CHAT_MSG_SYSTEM") end
    if watch or (game and not game.remote) then listener:RegisterEvent("GROUP_ROSTER_UPDATE")
    else listener:UnregisterEvent("GROUP_ROSTER_UPDATE") end
end

local function clearWatch()
    local toast = watchToast
    watch, watchToast = nil, nil
    if toast then toast.Dismiss() end
    syncListener()
end

function DR.SpectateOn()
    return not (FojjiCoreDB and FojjiCoreDB.drSpectate == false)
end

function DR.SetSpectate(on)
    FojjiCoreDB.drSpectate = on and true or false
    if setup and setup.spectate then setup.spectate:SetValue(DR.SpectateOn()) end
    if not on and watch then clearWatch() end
end

local function stop()
    local s = game
    if s and s.watchChannel and not s.done and FDJ.GroupChannel() == s.watchChannel then
        FDJ.Comm.Send("DR", "Z~" .. s.id, s.watchChannel, nil, true)
    end
    game = nil
    syncListener()
    Games.Notify("deathroll")
end

function DR.LeaveWatch()
    if game and game.spectating then stop() end
end

local function watchEnd(s, note)
    if s == watch then clearWatch() return end
    if s ~= game or not s.spectating then return end
    s.ended, s.note = true, note
    stop()
    if view and view.session == s then paintView() end
end

local function watchName(a, b)
    local x, y = Games.Key(a), Games.Key(b)
    if not x or not y then return false end
    if x == y then return true end
    if FDJ.CrossRealm or (x:find(" ") and y:find(" ")) then return false end
    return x:gsub("%s", "") == y:gsub("%s", "")
end

local function watchSide(s, name)
    if watchName(name, s.a) then return s.a end
    if watchName(name, s.b) then return s.b end
end

local function watchGroup(s)
    if FDJ.GroupChannel() ~= s.channel then return false end
    local raid = IsInRaid()
    local a, b
    for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
        local u = (raid and "raid" or "party") .. i
        if UnitExists(u) and not UnitIsUnit(u, "player") and (not UnitIsConnected or UnitIsConnected(u)) then
            local n = (Addon.ForeverClient and Addon.FullName and Addon.FullName(u)) or Games.UnitFullName(u)
            if n and not (issecretvalue and issecretvalue(n)) then
                local k = key(n)
                if k == key(s.a) then a = true end
                if k == key(s.b) then b = true end
                if a and b then return true end
            end
        end
    end
    return false
end

local function newRolls(s)
    s.t = GetTime()
    s.rolls = { a = {}, b = {} }
    s.log, s.his, s.off = {}, {}, {}
    s.phase = s.turn == "*" and "rolloff" or "play"
end

local function watchIdle(s)
    local function idle()
        if game ~= s or s.done then return end
        if GetTime() - s.t >= IDLE_TIME then
            stop()
            if view and view.session == s then view:Hide() end
        else
            C_Timer.After(30, idle)
        end
    end
    C_Timer.After(30, idle)
end

local function showWatch()
    local s = watch
    if not s or watchToast then return end
    local left = s.expires - GetTime()
    if left < 1 or not DR.SpectateOn() or game or invite or not watchGroup(s) then clearWatch() return end
    if Games.Fighting() then Games.AfterCombat(showWatch) return end
    local token = s.token
    local text = "Deathroll    " .. paint(s.a) .. "  vs  " .. paint(s.b)
    watchToast = Kit.Toast(text, {
        { "Dismiss", function()
            if watch and watch.token == token then clearWatch() end
        end },
        { "Spectate", function()
            local match = watch
            if not match or match.token ~= token then return end
            if game or invite or Games.Fighting() or not DR.SpectateOn() or GetTime() >= match.expires or not watchGroup(match) then
                clearWatch()
                return
            end
            game = match
            clearWatch()
            if setup then setup:Hide() end
            open(match)
            watchIdle(match)
            Games.Notify("deathroll")
        end },
    }, left)
    if watchToast and watchToast.HookScript then
        watchToast:HookScript("OnHide", function()
            -- Toast buttons dismiss the frame just before their action runs.
            C_Timer.After(0, function()
                if watch and watch.token == token then clearWatch() end
            end)
        end)
    end
end

local lastWatch = {}
local function offerWatch(rest, who, channel)
    if game or invite or watch or not DR.SpectateOn() or #rest > 230 then return end
    local id, a, b, limit, first, wager = rest:match("^(%d+)~([^~]+)~([^~]+)~(%d+)~([^~]+)~([^~]*)$")
    if not id or #id ~= 6 or #a > 64 or #b > 64 or #wager > 40 or rest:find("[|%c]") then return end
    limit = tonumber(limit)
    if limit < 2 or limit > 1000000 or not watchName(who, a) or watchName(a, b) then return end
    if watchName(a, me()) or watchName(b, me()) or (first ~= "*" and first ~= a and first ~= b) then return end
    local now, k = GetTime(), key(a)
    if not k then return end
    local last = lastWatch[k]
    if last and (now - last.at < 5 or (last.id == id and now - last.at < 60)) then return end
    local s = { id = id, a = a, b = b, start = limit, max = limit, turn = first, channel = channel,
        wager = wager ~= "" and wager or nil, spectating = true, token = {}, expires = now + WATCH_TIME }
    if not watchGroup(s) then return end
    for name, entry in pairs(lastWatch) do if now - entry.at > 60 then lastWatch[name] = nil end end
    lastWatch[k] = { at = now, id = id }
    newRolls(s)
    watch = s
    syncListener()
    local token = s.token
    C_Timer.After(WATCH_TIME, function() if watch and watch.token == token then clearWatch() end end)
    showWatch()
end

local function finish(s, loser)
    s.done, s.loser = true, loser
    if s == watch then clearWatch() return end
    if s.spectating then
        if view and view.session == s then paintView() end
        stop()
        return
    end
    local winner = other(s, loser)
    local c = moneyOf(s.wager)
    if c and c > 0 and amIn(s) then
        local m = myStats()
        if same(loser, me()) then m.lost, m.l = m.lost + c, m.l + 1 else m.won, m.w = m.won + c, m.w + 1 end
        share(true)
        if refreshBoard then refreshBoard() end
    end
    if same(s.a, me()) or s.remote then
        local line = ("Deathroll: %s wins%s!"):format(short(winner), s.wager and (" " .. s.wager) or "")
        if s.remote then FDJ.Print(line) else say(line) end
    end
    if view and view.session == s then
        paintView()
    end
    stop()
end

local groupGone
local function onRoll(s, who, roll, lo, hi)
    if not roll or not hi or lo ~= 1 or roll < 1 or roll > hi or s.done or s.ended then return end
    if s.spectating then
        who = watchSide(s, who)
        if not who then return end
    end
    if s.phase == "rolloff" then
        if lo ~= 1 or hi ~= 100 or not (same(who, s.a) or same(who, s.b)) or s.off[side(s, who) or "?"] ~= nil then return end
        s.off[side(s, who) or "?"] = roll
        if s ~= watch and DR.OnRoll then DR.OnRoll(s, who, roll, 100, true) end
        s.t = GetTime()
        if same(who, me()) then s.rolling = nil end
        local ra, rb = s.off.a, s.off.b
        if ra and rb then
            if ra == rb then
                s.off, s.tie = {}, ra
            else
                s.tie = nil
                s.turn = ra > rb and s.a or s.b
                s.first, s.opening = s.turn, { a = ra, b = rb }
                s.phase = "play"
            end
        end
        if view and view.session == s then paintView() end
        if s ~= watch then Games.Notify("deathroll") end
        return
    end
    if not same(who, s.turn) or lo ~= 1 or hi ~= s.max then return end
    local sd = side(s, who) or "?"
    local list = s.rolls[sd]
    if not list then return end
    list[#list + 1] = roll
    -- for the window only: the order the rolls came in, and what each was out of
    s.log[#s.log + 1] = { sd, roll, hi }
    s.his[sd] = hi
    if same(who, me()) then s.rolling = nil end
    if s ~= watch and DR.OnRoll then DR.OnRoll(s, who, roll, hi) end
    s.max, s.t = roll, GetTime()
    if roll == 1 then return finish(s, who) end
    s.turn = other(s, who)
    if view and view.session == s then paintView() end
    if s ~= watch then Games.Notify("deathroll") end
end

listener:SetScript("OnEvent", function(_, event, text)
    if event == "GROUP_ROSTER_UPDATE" then
        if groupGone then groupGone() end
        return
    end
    local s = game or watch
    if not s or s.done or type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end
    local who, roll, lo, hi = parseRoll(text)
    if DR.debug then FDJ.Print("deathroll saw: " .. text .. " -> " .. tostring(who) .. " " .. tostring(roll) .. " (" .. tostring(lo) .. "-" .. tostring(hi) .. "), waiting for " .. tostring(s.turn) .. " 1-" .. s.max) end
    if not who then return end
    if s.remote then
        if not same(who, me()) then return end
        if amIn(s) then send("R", ("%s~%d~%d~%d"):format(s.id, roll, lo, hi), "WHISPER", other(s, me())) end
    end
    onRoll(s, who, roll, lo, hi)
end)

local function begin(s)
    if watch then clearWatch() end
    game = s
    newRolls(s)
    s.remote = amIn(s) and not grouped(other(s, me())) or false
    syncListener()
    if amIn(s) then open(s) end
    watchIdle(s)
    Games.Notify("deathroll")
end

function send(kind, payload, channel, target)
    FDJ.Comm.Send("DR", kind .. "~" .. payload, channel, target)
end

local function unitOf(name)
    local n = IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers()
    local prefix = IsInRaid() and "raid" or "party"
    for i = 1, n do
        local u = prefix .. i
        if UnitExists(u) and not UnitIsUnit(u, "player") and (same(Games.UnitFullName(u), name) or same(UnitName(u), name)) then return u end
    end
end

DR.UnitOf = unitOf

local function quit(why)
    local s = game
    if not s or s.done then return end
    if s.spectating then
        stop()
        if view and view.session == s then view:Hide() end
        return
    end
    if amIn(s) then send("E", s.id, "WHISPER", other(s, me())) end
    stop()
    s.ended = true
    s.note = "You started another game."
    if why then FDJ.Print(why) end
    if view and view.session == s then paintView() end
end
DR.Quit = quit

function groupGone()
    local s = game or watch
    if s and s.spectating then
        if not watchGroup(s) then watchEnd(s, "The players are no longer in your group.") end
        return
    end
    if not s or s.done or not amIn(s) or s.remote then return end
    local foe = other(s, me())
    local u = unitOf(foe)
    if not u or (UnitIsConnected and not UnitIsConnected(u)) then
        stop()
        s.ended = true
        s.note = ("%s left the group."):format(short(foe))
        FDJ.Print(("Deathroll: %s left the group. Game over."):format(short(foe)))
        if view and view.session == s then paintView() end
    end
end

function DR.Challenge(target, max, wager, rollFirst)
    target = target and target:gsub("^%s+", ""):gsub("%s+$", "") or ""
    max = math.floor(tonumber(max) or 0)
    if target == "" or same(target, me()) then FDJ.Print("Deathroll: pick someone to challenge.") return end
    if max < 2 then FDJ.Print("Deathroll: pick a number above 1.") return end
    local u = unitOf(target)
    if u and UnitIsConnected and not UnitIsConnected(u) then FDJ.Print(("Deathroll: %s is offline."):format(short(target))) return end
    max = math.min(max, 1000000)
    if watch then clearWatch() end
    if invite then send("X", invite.id, "WHISPER", invite.b) invite = nil end
    if game then quit(("Deathroll: your game with %s is over."):format(short(other(game, me())))) end
    wager = cleanWager(wager)
    invite = { id = tostring(math.random(100000, 999999)), a = me(), b = target, max = max, start = max, wager = wager, t = GetTime(), rollFirst = rollFirst }
    send("C", ("%s~%d~%s"):format(invite.id, max, wager or ""), "WHISPER", target)
    FDJ.Print(("Deathroll challenge sent to %s%s."):format(short(target), wagerText(invite)))
    local mine = invite
    C_Timer.After(CHALLENGE_TIME, function()
        if invite == mine then
            invite = nil
            FDJ.Print(("Deathroll: %s didn't answer."):format(short(target)))
        end
    end)
    return true
end

function DR.PopupsOn() return not (FojjiCoreDB and FojjiCoreDB.drPopups == false) end

local accepted = {}
local asking = {}
local function askAccept(from, id, max, wager)
    if not max or max < 2 or max > 1000000 then return end
    local k = key(from)
    local was = asking[k]
    if was and was.toast then was.toast.Dismiss() end
    wager = cleanWager(wager)
    local text = ("%s challenges you to a deathroll from %d%s."):format(paint(from), max, wager and (" for " .. FDJ.Paint("quest", wager)) or "")
    FDJ.Print(text)
    local entry = { id = id, from = from, text = text, t = GetTime(), max = max, wager = wager }
    asking[k] = entry
    C_Timer.After(CHALLENGE_TIME, function() if asking[k] == entry then asking[k] = nil end end)
    if not DR.PopupsOn() then return end
    if Games.Fighting() then Games.AfterCombat(DR.ShowAsks) return end
    DR.ShowAsk(k, entry)
end

function DR.ShowAsk(k, entry)
    if entry.toast or asking[k] ~= entry then return end
    local left = CHALLENGE_TIME - (GetTime() - entry.t)
    if left < 1 then return end
    local id, from = entry.id, entry.from
    entry.toast = Kit.Toast(entry.text, {
        { "Decline", function() if asking[k] == entry then asking[k] = nil end send("D", id, "WHISPER", from) end },
        { "Accept", function()
            if asking[k] == entry then asking[k] = nil end
            if game then quit() end
            accepted[id] = { from = from, max = entry.max, wager = entry.wager, t = GetTime() }
            send("A", id, "WHISPER", from)
        end },
    }, left)
end
function DR.ShowAsks()
    for k, entry in pairs(asking) do DR.ShowAsk(k, entry) end
end

FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if kind ~= "DR" or type(payload) ~= "string" then return end
    local op, rest = payload:match("^(%a)~(.*)$")
    if op == "W" or op == "Z" then
        if channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" then return end
        if op == "W" then
            offerWatch(rest, who, channel)
        else
            local s = game or watch
            if s and s.spectating and s.id == rest and s.channel == channel and watchName(who, s.a) then
                watchEnd(s, "The players ended the match.")
            end
        end
        return
    elseif op == "G" then
        if channel ~= "GUILD" or same(who, me()) then return end
        local won, lost, w, l = rest:match("^(%d+)~(%d+)~(%d+)~(%d+)$")
        won, lost, w, l = tonumber(won), tonumber(lost), tonumber(w), tonumber(l)
        if not won or won > 1e8 or lost > 1e8 or w + l == 0 or w + l > 100000 then return end
        local k = Games.Slot(guildStore(), who)
        if not k then return end
        local was = guildStore()[k]
        guildStore()[k] = { won = won, lost = lost, w = w, l = l, t = time(), full = Games.Fuller(was and was.full, who) }
        if refreshBoard then refreshBoard() end
        return
    elseif op == "C" then
        local id, max, wager = rest:match("^(%d+)~(%d+)~(.*)$")
        if id then askAccept(who, id, tonumber(max), wager ~= "" and wager or nil) end
    elseif op == "X" then
        local k = key(who)
        local was = asking[k]
        if was and was.id == rest then
            asking[k] = nil
            if was.toast then was.toast.Dismiss() end
        end
    elseif (op == "A" or op == "D") and invite and rest == invite.id and same(who, invite.b) then
        local s = invite
        invite = nil
        if op == "D" then
            FDJ.Print(("Deathroll: %s declined."):format(short(who)))
            return
        end
        if game then quit() end
        s.b = who
        local say = grouped(who) and say or FDJ.Print
        if s.rollFirst then
            s.turn = "*"
            say(("Deathroll: %s vs %s%s, starting at %d. Rolling 1-100 for who goes first!"):format(short(s.a), short(s.b), wagerText(s), s.max))
        else
            s.turn = math.random(2) == 1 and s.a or s.b
            say(("Deathroll: %s vs %s%s, starting at %d. %s rolls first!"):format(short(s.a), short(s.b), wagerText(s), s.max, short(s.turn)))
        end
        local wire = Games.Wire
        local msg = ("%s~%s~%s~%d~%s~%s"):format(s.id, wire(s.a), wire(s.b), s.max, s.turn == "*" and "*" or wire(s.turn), s.wager or "")
        send("S", msg, "WHISPER", s.b)
        begin(s)
        local channel = not s.remote and FDJ.GroupChannel()
        if channel and GetNumGroupMembers() > 2 and not FDJ.ChatLocked() then
            s.watchChannel = channel
            -- Use the second lane so the private start packet can't delay the prompt past the first roll.
            FDJ.Comm.Send("DR", "W~" .. msg, channel, nil, true)
        end
    elseif op == "R" then
        local s = game
        local id, roll, lo, hi = rest:match("^(%d+)~(%d+)~(%d+)~(%d+)$")
        if not (s and not s.done and s.remote and s.id == id and amIn(s) and same(who, other(s, me()))) then return end
        roll, lo, hi = tonumber(roll), tonumber(lo), tonumber(hi)
        if not roll or roll < lo or roll > hi then return end
        onRoll(s, who, roll, lo, hi)
    elseif op == "E" then
        if game and game.id == rest and amIn(game) and same(who, other(game, me())) then
            local s = game
            stop()
            s.ended = true
            s.note = ("%s ended the game."):format(short(who))
            FDJ.Print(("Deathroll: %s ended the game."):format(short(who)))
            if view and view.session == s then paintView() end
        end
    elseif op == "S" then
        local id, a, b, max, first, wager = rest:match("^(%d+)~([^~]+)~([^~]+)~(%d+)~([^~]+)~(.*)$")
        if not id or (game and game.id == id) or seen[id] then return end
        local offer = accepted[id]
        if not (offer and same(who, offer.from)) then return end
        if GetTime() - offer.t > 120 then accepted[id] = nil return end
        max = tonumber(max)
        if not (max and max == offer.max and max >= 2 and max <= 1000000) then return end
        if (wager or "") ~= (offer.wager or "") then return end
        if not ((same(a, me()) and same(b, who)) or (same(b, me()) and same(a, who))) then return end
        if not (same(first, a) or same(first, b) or first == "*") then return end
        accepted[id] = nil
        seen[id] = true
        if game then quit() end
        local s = { id = id, a = a, b = b, max = tonumber(max), start = tonumber(max), turn = first, wager = wager ~= "" and wager or nil }
        if same(b, me()) or same(a, me()) then begin(s) end
    end
end)

function DR.End()
    local s = view and view.session
    if not s then return end
    if s.spectating then view:Hide() return end
    if s == game and not s.done then
        if amIn(s) then
            local foe = other(s, me())
            send("E", s.id, "WHISPER", foe)
            if same(s.a, me()) then say(("Deathroll between %s and %s was called off."):format(short(s.a), short(s.b))) end
        end
        stop()
        s.note = "You ended the game."
    end
    s.ended = true
    paintView()
end

local function arrows(box, step, lo, hi, onChange)
    local function bump(d)
        local mult = IsShiftKeyDown and IsShiftKeyDown() and 10 or 1
        local v = math.max(lo, math.min(hi, (tonumber(box:GetText()) or 0) + d * step * mult))
        box:SetText(tostring(v))
        if onChange then onChange() end
    end
    for i, d in ipairs({ 1, -1 }) do
        local b = CreateFrame("Button", nil, box)
        b:SetSize(16, 11)
        b:SetPoint("RIGHT", box, "RIGHT", box.arrowX or -26, d == 1 and 6 or -6)
        b.g = Kit.Glyph(b, "fc:icon-chevron-down", 10, C.dim)
        b.g:SetPoint("CENTER")
        if d == 1 and b.g.SetRotation then b.g:SetRotation(math.pi) end
        b:SetScript("OnEnter", function(self) self.g:SetVertexColor(C.accent[1], C.accent[2], C.accent[3]) end)
        b:SetScript("OnLeave", function(self) self.g:SetVertexColor(C.dim[1], C.dim[2], C.dim[3]) end)
        b:SetScript("OnClick", function() bump(d) end)
    end
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", function(_, d) bump(d > 0 and 1 or -1) end)
end

local ROW = 24
local COLS = { { 6, 20, "RIGHT", "#" }, { 32, 120, "LEFT", "Player" }, { 156, 58, "RIGHT", "Won" }, { 218, 58, "RIGHT", "Lost" }, { 280, 58, "RIGHT", "Net" } }
local board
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
local function net(e)
    local n = e.won - e.lost
    if n > 0 then return FDJ.Paint("good", "+" .. n .. "g") end
    if n < 0 then return FDJ.Paint("bad", "-" .. -n .. "g") end
    return FDJ.Paint("dim", "0g")
end
local function fillRow(r, i, e)
    r.stripe:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.035 or 0)
    r.hl:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], e.me and 0.16 or 0)
    r.cells[1]:SetText(tostring(i))
    fit(r.cells[2], short(e.name), 12, COLS[2][2])
    r.cells[2]:SetText(paint(e.name))
    r.cells[3]:SetText(coins(e.won))
    r.cells[4]:SetText(coins(e.lost))
    r.cells[5]:SetText(net(e))
end
local function pinMe()
    local p = board
    if not (p and p.myIndex) then if p then p.pin:Hide() end return end
    local top, h = p.list:GetVerticalScroll() or 0, p.list:GetHeight() or 0
    local y = (p.myIndex - 1) * ROW
    p.pin:SetShown(y < top - 1 or y + ROW > top + h + 1)
end

local function buildBoard(p)
    board = p
    local function stats(y, h, title)
        local card = CreateFrame("Frame", nil, p)
        card:SetPoint("TOPLEFT", 18, y)
        card:SetPoint("TOPRIGHT", -18, y)
        card:SetHeight(h)
        Kit.Fill(card, C.field, 0.95)
        Kit.Edge(card, C.borderDim)
        local cap = Kit.Text(card, "tiny", C.muted, "LEFT")
        cap:SetPoint("TOPLEFT", 12, -9)
        card.cap = cap
        cap:SetText(title)
        card.games = Kit.Text(card, "tiny", C.dim, "RIGHT")
        card.games:SetPoint("TOPRIGHT", -12, -9)
        card.nums = {}
        for i, name in ipairs({ "Won", "Lost", "Net" }) do
            local n = Kit.Text(card, h > 60 and 22 or "large", C.white, "CENTER")
            n:SetPoint("TOP", card, "TOPLEFT", 344 / 3 * (i - 0.5), h > 60 and -26 or -24)
            n:SetWidth(110)
            local l = Kit.Text(card, "tiny", i == 1 and C.good or i == 2 and C.bad or C.muted, "CENTER")
            l:SetPoint("TOP", n, "BOTTOM", 0, -3)
            l:SetText(name:upper())
            card.nums[i] = n
        end
        return card
    end
    p.me = stats(-12, 76, "YOUR GOLD")
    local card = p.me
    p.guild = Kit.Text(p, "small", C.muted, "LEFT")
    p.guild:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -12)
    p.guild:SetWidth(344)
    p.guild:SetWordWrap(false)
    local head = CreateFrame("Frame", nil, p)
    head:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -32)
    head:SetPoint("TOPRIGHT", card, "BOTTOMRIGHT", 0, -32)
    head:SetHeight(18)
    for _, c in ipairs(COLS) do cell(head, c, "tiny", C.muted):SetText(c[4]:upper()) end
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    box:SetPoint("BOTTOMRIGHT", -18, 40)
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
    p.empty:SetWidth(300)
    p.empty:SetWordWrap(true)
    local note = Kit.Text(p, "tiny", C.dim, "LEFT")
    note:SetPoint("BOTTOMLEFT", 18, 14)
    note:SetWidth(344)
    note:SetWordWrap(true)
    note:SetText("Only gold wagers count here.")
    p:SetScript("OnShow", function() refreshBoard() end)
end

function refreshBoard()
    local p = board
    if not (p and p:IsVisible()) then return end
    local m = myStats()
    p.me.nums[1]:SetText(coins(m.won, 16))
    p.me.nums[2]:SetText(coins(m.lost, 16))
    p.me.nums[3]:SetText(net(m, 16))
    p.me.games:SetText(("%d games  ·  %d won"):format(m.w + m.l, m.w))
    local guildName = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    local roster = guildName and Games.Roster() or { full = {}, firsts = {} }
    local myName = plainName(me()) or "?"
    local list = { { name = Games.Name(me()) or "?", won = m.won, lost = m.lost, g = m.w + m.l, me = true } }
    for name, e in pairs(guildStore()) do
        if Games.InRoster(roster, name) and name ~= myName then list[#list + 1] = { name = e.full or name, won = e.won, lost = e.lost, g = e.w + e.l } end
    end
    table.sort(list, function(a, b)
        local na, nb = a.won - a.lost, b.won - b.lost
        if na ~= nb then return na > nb end
        return a.name < b.name
    end)
    local won, lost, games = 0, 0, 0
    p.myIndex = nil
    for i, e in ipairs(list) do
        won, lost, games = won + e.won, lost + e.lost, games + e.g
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
    local guildTitle = guildName or "Guild leaderboard"
    fit(p.guild, guildTitle, 12, 344)
    p.guild:SetText(guildTitle)
    p.empty:SetText(not guildName and "Join a guild to see its leaderboard." or (#list <= 1 and "No one else in your guild has played yet.") or "")
    pinMe()
end

local function label(parent, text, x, y)
    local t = Kit.Text(parent, 11, AMBER, "LEFT")
    t:SetPoint("TOPLEFT", x, y)
    t:SetText(text:upper())
    return t
end

local HELP = {
    "Challenge someone and take turns rolling.",
    "Each roll sets the top number for the next.",
    "Whoever rolls a 1 loses.",
}

local function buildSetup()
    local win = Kit.Window("FojjiCoreDeathrollStart", "Deathroll", 380, 500)
    win:SetFrameStrata("DIALOG")
    Games.Window(win)
    dress(win)
    Games.HeaderTools(win, {
        help = HELP,
        sound = { On = function() return DR.SoundsOn() end, Set = function(on) FojjiCoreDB.drSounds = on and true or false end },
    })
    local f = CreateFrame("Frame", nil, win)
    f:SetPoint("TOPLEFT", 0, -74)
    f:SetPoint("BOTTOMRIGHT")
    local lb = CreateFrame("Frame", nil, win)
    lb:SetPoint("TOPLEFT", 0, -74)
    lb:SetPoint("BOTTOMRIGHT")
    lb:Hide()
    win.page = f
    local W = 356
    local function section(y, h)
        local box = CreateFrame("Frame", nil, f)
        box:SetSize(W, h)
        box:SetPoint("TOPLEFT", 12, y)
        Games.Panel(box)
        return box
    end

    -- who
    local who = section(-8, 98)
    label(who, "Opponent", 12, -10)
    win.target = Kit.Input(who, 250, 28, "Name")
    win.target:SetPoint("TOPLEFT", 12, -28)
    local tgt = Kit.Button(who, "Target", 76, 28, function()
        if UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
            win.target:SetText(Games.UnitFullName("target") or "")
        end
    end)
    tgt:SetPoint("LEFT", win.target, "RIGHT", 6, 0)
    tgt.tip = "Use your target."
    win.people = Games.PeopleRow(who, function(n) win.target:SetText(n or "") end, nil, 106)
    win.people:SetPoint("TOPLEFT", 12, -64)

    local from = section(-114, 72)
    label(from, "Starting roll", 12, -10)
    win.num = Kit.Input(from, 130, 28, "1000")
    win.num:SetPoint("TOPLEFT", 12, -30)
    win.num:SetNumeric(true)
    win.num:SetMaxLetters(7)
    win.num:SetText("1000")
    win.num.arrowX = -8

    -- for what
    local stake = section(-194, 72)
    label(stake, "Stake", 12, -10)
    win.kind = "money"
    win.rollPicks = {}
    local function preset(b, amount)
        b.amount = amount
        b.mark = b:CreateTexture(nil, "OVERLAY")
        b.mark:SetSize(42, 2)
        b.mark:SetPoint("BOTTOM", 0, 2)
        b.mark:SetColorTexture(AMBER[1], AMBER[2], AMBER[3], 1)
    end
    local function sync()
        local name = win.target:GetText():match("^%s*(.-)%s*$")
        local roll = tonumber(win.num:GetText()) or 0
        local g = tonumber(win.gold:GetText()) or 0
        local custom = cleanWager(win.wager:GetText())
        local ready = (win.kind == "money" and g > 0) or (win.kind == "custom" and custom ~= nil) or win.kind == "none"
        for _, b in ipairs(win.rollPicks) do b.mark:SetShown(b.amount == roll) end
        for _, b in ipairs(win.goldPicks) do b.mark:SetShown(b.amount == g) end
        local text = "Send challenge"
        if win.kind == "money" then
            text = g > 0 and ("Challenge for " .. commas(g) .. "g") or "Enter a gold amount"
        elseif win.kind == "custom" and not custom then
            text = "Enter a stake"
        end
        if name == "" or same(name, me()) then
            text, ready = "Choose an opponent", false
        elseif roll < 2 or roll > 1000000 then
            text, ready = "Roll from 2 to 1,000,000", false
        end
        win.go:SetEnabled(ready)
        win.go:SetAlpha(ready and 1 or .60)
        win.go:SetLabel(text)
        win.go:SetWidth(W)
    end
    win.sync = sync
    win.mode = Kit.Segmented(stake, { { "money", "Gold" }, { "custom", "Other" }, { "none", "For fun" } }, function(k)
        win.kind = k
        win.gold:SetShown(k == "money")
        for _, b in ipairs(win.goldPicks) do b:SetShown(k == "money") end
        win.wager:SetShown(k == "custom")
        win.funNote:SetShown(k == "none")
        sync()
    end)
    win.mode:SetSize(200, 22)
    win.mode:SetPoint("TOPRIGHT", -12, -5)
    win.gold = Kit.Input(stake, 130, 28, "0")
    win.gold:SetNumeric(true)
    win.gold:SetMaxLetters(6)
    win.gold:SetPoint("TOPLEFT", 12, -32)
    local icon = win.gold:CreateTexture(nil, "OVERLAY")
    icon:SetSize(14, 14)
    icon:SetPoint("RIGHT", -8, 0)
    icon:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    win.goldPicks = {}
    for i, n in ipairs({ 10, 50, 100 }) do
        local b = Kit.Button(stake, n .. "g", 62, 28, function() win.gold:SetText(tostring(n)) sync() end)
        b:SetPoint("TOPLEFT", 150 + (i - 1) * 66, -32)
        preset(b, n)
        win.goldPicks[i] = b
    end
    win.wager = Kit.Input(stake, W - 24, 28, "A drink at the inn")
    win.wager:SetMaxLetters(40)
    if win.wager.SetMaxBytes then win.wager:SetMaxBytes(40) end
    win.wager:SetPoint("TOPLEFT", 12, -32)
    win.wager:Hide()
    win.funNote = Kit.Text(stake, 12, SOFT, "LEFT")
    win.funNote:SetPoint("TOPLEFT", 12, -40)
    win.funNote:SetText("No stake")
    win.funNote:Hide()

    local alerts = section(-274, 42)
    local eye = Kit.Glyph(alerts, "fc:icon-eye", 16, SOFT)
    eye:SetPoint("LEFT", 12, 0)
    local notice = Kit.Text(alerts, 12, PALE, "LEFT")
    notice:SetPoint("LEFT", eye, "RIGHT", 8, 0)
    notice:SetText("Spectator invites from my group")
    win.spectate = Addon.UIKit.Switch(alerts, DR.SetSpectate)
    win.spectate:SetPoint("RIGHT", -12, 0)
    win.spectate:SetValue(DR.SpectateOn())
    win.record = Kit.Text(f, "small", C.muted, "CENTER")
    win.record:SetPoint("CENTER", f, "TOP", 0, -346)
    win.record:SetWidth(W)
    win.go = Kit.Button(f, "Challenge", W, 34, function()
        local n = tonumber(win.num:GetText()) or 1000
        local wager
        if win.kind == "money" then
            local g = tonumber(win.gold:GetText()) or 0
            if g <= 0 then win.gold:SetFocus() return end
            wager = g .. "g"
        elseif win.kind == "custom" then
            wager = win.wager:GetText()
        end
        if DR.Challenge(win.target:GetText(), n, wager, true) then win:Hide() end
    end, "primary")
    win.go:SetPoint("BOTTOM", 0, 16)

    arrows(win.num, 100, 2, 1000000, sync)
    for i, n in ipairs({ 100, 1000, 10000 }) do
        local b = Kit.Button(from, commas(n), 62, 28, function() win.num:SetText(tostring(n)) sync() end)
        b:SetPoint("TOPLEFT", 150 + (i - 1) * 66, -30)
        preset(b, n)
        win.rollPicks[i] = b
    end
    arrows(win.gold, 1, 0, 999999, sync)
    win.num:HookScript("OnTextChanged", sync)
    win.target:HookScript("OnTextChanged", sync)
    win.gold:HookScript("OnTextChanged", sync)
    win.wager:HookScript("OnTextChanged", sync)
    win.mode:Select("money")

    buildBoard(lb)
    win.tabs = Kit.Tabs(win, { { "play", "Challenge" }, { "board", "Guild leaderboard" } }, function(k)
        f:SetShown(k == "play")
        lb:SetShown(k == "board")
        if k == "board" then refreshBoard() end
    end)
    win.tabs.first:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -38)
    local rule = win:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -70)
    rule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)
    win.tabs:Select("play")
    return win
end

function DR.Rematch(s)
    DR.Setup(true)
    if not (setup and s) then return end
    setup.target:SetText(other(s, me()) or "")
    setup.num:SetText(tostring(s.start or s.max or 1000))
    local g = moneyOf(s.wager)
    if g then
        setup.mode:Select("money")
        setup.gold:SetText(tostring(g))
    elseif s.wager then
        setup.mode:Select("custom")
        setup.wager:SetText(s.wager)
    else
        setup.mode:Select("none")
    end
    setup.tabs:Select("play")
    if setup.sync then setup.sync() end
end

function DR.Setup(fresh, name)
    if game and game.spectating then
        if not fresh then open(game) return end
        view:Hide()
    end
    if not fresh and game and not game.done and amIn(game) then open(game) return end
    if not setup then setup = buildSetup() end
    if type(name) == "string" and name ~= "" then
        setup.target:SetText(name)
    elseif UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") then
        setup.target:SetText(Games.UnitFullName("target") or "")
    end
    local m = myStats()
    setup.spectate:SetValue(DR.SpectateOn())
    setup.record:SetText(m.w + m.l > 0 and record() or "Roll a 1 and you lose.")
    if setup.sync then setup.sync() end
    setup:Show()
    DR.ShowAsks()
end

-- ------------------------------------------------------------------ the games menu
Games.Register({
    key = "deathroll", name = "Deathroll", category = "party", order = 10, players = "2",
    desc = "Take turns rolling lower. Whoever rolls a 1 loses.",
    slash = { "deathroll", "dr" },
    icon = "Interface\\Icons\\INV_Misc_Dice_02",
    cover = "cover-deathroll",
    theme = "deathroll",
    -- "/fc dr" opens the game in play or the challenge window; "/fc dr Name" fills in who to challenge
    open = function(arg) DR.Setup(arg ~= nil, arg) end,
    isOpen = function() return (view and view:IsShown()) or (setup and setup:IsShown()) or false end,
    status = function()
        local st = {}
        if FojjiCoreDB then
            local m = myStats()
            if m.w + m.l > 0 then st.stat = ("Won %sg · %d-%d"):format(commas(m.won), m.w, m.l) end
        end
        local s = game
        if s and s.spectating then
            st.badge, st.badgeText = "live", "Spectating"
        elseif s and not s.done and amIn(s) then
            local mine = (s.phase == "rolloff" and s.off[side(s, me()) or "?"] == nil) or (s.phase == "play" and same(s.turn, me()))
            if mine then st.badge, st.badgeText = "turn", "Your roll" else st.badge, st.badgeText = "live", "Game on" end
        end
        return st
    end,
})

-- test hooks
function DR._open(s) open(s) end
function DR._view() return view end
function DR._setup() return setup end
function DR._state()
    return {
        game = game, invite = invite, view = view, setup = setup, session = view and view.session,
        looping = view and view.loop and view.loop:On() or false,
        beat = view and view.beat ~= nil or false,
        counting = view and view.count ~= nil or false,
        sparks = (function() local n = 0 for i = 1, #parts do if parts[i].on then n = n + 1 end end return n end)(),
    }
end
function DR._step(dt)
    if view and view.loop and view.loop:On() then view.loop:Tick(dt or 0.05) end
end
