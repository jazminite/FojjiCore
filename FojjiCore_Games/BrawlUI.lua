local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local Brawl = Games and Games.Brawl
if not (Brawl and Brawl.Net and Brawl.Hud and Games.Deathroll and Games.Deathroll.Parts) then return end

local FDJ = Games.Base
local Kit, C = FDJ.Kit, FDJ.Colors
local Stage, Scene, Net, Hud, Sim, Bot = Games.Stage, Brawl.Scene, Brawl.Net, Brawl.Hud, Brawl.Sim, Brawl.Bot
local CLASSES, ORDER, JOBS, TPS = Brawl.Classes, Brawl.Order, Brawl.Jobs, Brawl.TPS
local DR = Games.Deathroll
local MEDIA = Games.Media
local W, H = Scene.W, Scene.H
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil
local E = Sim.E

local UI = {}
Brawl.UI = UI

local GOLD, INK, PALE, SOFT, LOSS = { 1, .81, .39 }, { 1, .95, .86 }, { .80, .77, .72 }, { .62, .60, .58 }, { 1, .42, .32 }
local ANY = "ANY"
local view, ui, hud, snd, page
local pick = {}
local totals = { {}, {} }
local fitText = Stage.Fit
local hexOf = Hud.ClassHex

Games.Themes.brawl = Games.Themes.brawl or { accent = { 1, .66, .26 }, head = { .055, .042, .050 } }

Brawl.Board = Games.Scores.Make("CB", "brawl", {
    title = "FIGHTS WON", max = 100000,
    format = function(v) return Games.Commas(v) end,
})

local function me() return FDJ.PlayerName() end
local function short(n) return n and Games.Name(n) or "?" end
local function inClass(class, text) return "|cff" .. hexOf(class) .. text .. "|r" end
local function classText(class) return inClass(class, Brawl.ClassName(class)) end
local function secs(v) return (("%.2f"):format(v):gsub("%.?0+$", "")) .. " " .. Addon.Tr("s") end
local function levelName(i) return Bot.Levels[i] and Bot.Levels[i].name or "" end
local function scoreText(e)
    if not e or (e.w + e.l + (e.d or 0)) == 0 then return "–" end
    return ("%d–%d"):format(e.w, e.l)
end
local function classOf(name)
    local known = FojjiCoreDB and FojjiCoreDB.gameClasses
    local c = known and known[Games.Key(name) or ""]
    if c and CLASSES[c] and not FDJ.Secret(c) then return c end
end

function Brawl.Describe(m)
    local out = {}
    local function add(text, ...) out[#out + 1] = Addon.Tr(text):format(...) end
    if m.kind == "dash" then add("Runs at the opponent") end
    if m.height then
        if m.height > 150 then add("High shot · duck") else add("Low shot · jump") end
    elseif m.brk then add("Breaks guard") end
    if m.counter then add("Interrupts a cast and cancels one incoming shot within %s", secs(m.counter))
    elseif m.stop then add("Interrupts") end
    if m.dmg > 0 and not m.brk and not m.height then add("Guard blocks most of it") end
    if m.stun then add("Stuns for %s", secs(m.stun)) end
    if m.slow then add("Slows for %s", secs(m.slow)) end
    if m.shove then add("Pushes back") end
    if m.dot then add("%d more damage over %s", m.dot.n * m.dot.dmg, secs(m.dot.n * m.dot.every)) end
    if m.kind == "totem" then add("Shoots for %d every %s, for %s", m.zone.dmg, secs(m.zone.every), secs(m.zone.last))
    elseif m.zone then add("The ground deals %d every %s, for %s", m.zone.dmg, secs(m.zone.every), secs(m.zone.last)) end
    if m.missing > 0 then add("Hits harder the less life they have") end
    if m.leech > 0 then add("Heals you for %d", m.leech) end
    if m.heal > 0 then add("Heals you for %d", m.heal) end
    if m.mend then add("Heals you for %d over %s", m.mend.n * m.mend.heal, secs(m.mend.n * m.mend.every)) end
    if m.ward > 0 then add("Absorbs %d damage, for %s", m.ward, secs(m.last)) end
    if m.kind == "parry" then add("Stops every hit for %s and stuns a close attacker", secs(m.last)) end
    if m.kind == "veil" then add("Hidden for %s, and the next hit is 40%% harder", secs(m.last)) end
    if m.kind == "blink" then add("Teleports away") elseif m.kind == "leap" then add("Leaps away") end
    if m.gain then add("Gives %d rage", m.gain) end
    return out
end
local function rangeOf(m)
    if m.dmg == 0 and m.kind ~= "totem" then return "–" end
    local r = m.kind == "totem" and 520 or m.reach or 0
    return r <= 200 and "Near" or r <= 500 and "Middle" or "Far"
end

local function letter(b, size)
    Kit.SetFont(b.label, size)
    b.label.nativeSize = size
end
local function pane(parent, x, y, w, h)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetSize(w, h)
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(.030, .025, .036, .95)
    Kit.Edge(f, GOLD, .42)
    return f
end
local function caption(parent, x, y, text)
    local t = Kit.Text(parent, 14, SOFT, "LEFT")
    t:SetPoint("LEFT", parent, "TOPLEFT", x, -y)
    t:SetText(text)
    return t
end

local function classTile(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.rim = b:CreateTexture(nil, "BACKGROUND")
    b.rim:SetAllPoints()
    b.icon = Hud.Icon(b, size - 4)
    b.icon:SetPoint("CENTER")
    b.hot = b:CreateTexture(nil, "HIGHLIGHT")
    b.hot:SetAllPoints(b.icon)
    b.hot:SetColorTexture(1, 1, 1, .20)
    b.hot:SetBlendMode("ADD")
    b:SetScript("OnEnter", function(self) Kit.Tip(self, self.class == ANY and "Any class" or classText(self.class), nil, "ANCHOR_TOP") end)
    b:SetScript("OnLeave", Addon.UIKit.DropTip)
    b:SetScript("OnHide", Addon.UIKit.DropTip)
    return b
end
local function classRow(parent, x, y, width, size, list, onPick)
    local row = { tiles = {} }
    local step = (width - size) / (#list - 1)
    for i, class in ipairs(list) do
        local b = classTile(parent, size)
        b.class = class
        b:SetPoint("TOPLEFT", floor(x + (i - 1) * step + .5), -y)
        if class == ANY then b.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark") else Hud.ClassIcon(b.icon, class) end
        b:SetScript("OnClick", function() onPick(class) end)
        row.tiles[i] = b
    end
    function row:Mark(class)
        for _, b in ipairs(self.tiles) do
            local on = b.class == class
            b.rim:SetColorTexture(on and 1 or .24, on and .81 or .22, on and .39 or .23, 1)
            b.icon:SetVertexColor(on and 1 or .62, on and 1 or .62, on and 1 or .64)
        end
    end
    return row
end
local function moveTip(self) if self.move then Kit.Tip(self, Brawl.MoveName(self.move), Brawl.Describe(self.move), "ANCHOR_TOP") end end
local function moveIcon(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.rim = b:CreateTexture(nil, "BACKGROUND")
    b.rim:SetAllPoints()
    b.gap = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.gap:SetPoint("TOPLEFT", 2, -2)
    b.gap:SetPoint("BOTTOMRIGHT", -2, 2)
    b.gap:SetColorTexture(0, 0, 0, 1)
    b.icon = Hud.Icon(b, size - 6)
    b.icon:SetPoint("CENTER")
    b:SetScript("OnEnter", moveTip)
    b:SetScript("OnLeave", Addon.UIKit.DropTip)
    b:SetScript("OnHide", Addon.UIKit.DropTip)
    function b:Fill(m)
        self.move = m
        local c = JOBS[m.slot].color
        self.rim:SetColorTexture(c[1], c[2], c[3], 1)
        self.icon:SetTexture(Brawl.MoveIcon(m))
    end
    return b
end
local function moveRow(parent, y, width, size)
    local row = { icons = {} }
    local x = (parent:GetWidth() - width) / 2
    local step = (width - size) / 4
    for i = 1, 5 do
        local b = moveIcon(parent, size)
        b:SetPoint("TOPLEFT", floor(x + (i - 1) * step + .5), -y)
        b.key = Stage.Text(b, 5, 11, 12, C.white, "LEFT", 1)
        b.key:SetText(("%d"):format(i))
        b:SetScript("OnClick", function() UI.Moves(row.class) end)
        row.icons[i] = b
    end
    function row:Fill(class)
        self.class = class
        for i, b in ipairs(self.icons) do b:Fill(CLASSES[class][i]) end
    end
    return row
end

local act, map, labels = {}, {}, {}
local down, latest = { left = 0, right = 0, guard = 0, duck = 0 }, nil
local function linkNow()
    local m = Net.Match()
    if page == "fight" and m and m.link and not m.outcome and not view.paused then return m.link end
end
local function steer()
    local l = linkNow()
    if not l or l.review then return end
    local h = 0
    if down.guard > 0 then h = Sim.GUARD
    elseif down.duck > 0 then h = Sim.DUCK
    else
        local d = down.left > 0 and down.right > 0 and latest or down.left > 0 and "left" or down.right > 0 and "right"
        if d then h = (d == "left") == (l.me == 1) and 1 or 2 end
    end
    l:Hold(h)
    Scene.Stance(l)
end
function act.Hold(name, on)
    local l = linkNow()
    if l and l.review then return end
    local was = down[name]
    down[name] = max(0, was + (on and 1 or -1))
    if on and (name == "left" or name == "right") then latest = name end
    if hud then hud:Holding(name, down[name] > 0) end
    steer()
end
function act.Drill(change)
    local l = linkNow()
    if not l or not l.practice then return end
    l:Reset(change and l.practice % 3 + 1 or l.practice)
    if l.g.tick == 0 then Scene.Snap(l) hud:Fresh() end
end
function act.Press(k)
    local l = linkNow()
    if not l or l.review then return end
    local v = l.view
    local f, t = v[l.me], v.tick + max(1, l.lead)
    local fast = k == 7 or k == 8
    local takes = v.phase ~= Sim.FIGHT or Sim.Takes(f, k, t)
    local preview
    if fast then
        local pending = k == 7 and Scene.left.jumpAt or k == 8 and Scene.left.jabAt
        if pending and pending > v.tick and (k == 7 or t + Sim.BUFFER < pending + CLASSES[f.cls][8].tCd) then return end
        if takes then
            local at, prev = l:Press(k)
            takes = at ~= nil
            preview = Scene.Press(l, k, at, prev)
            if preview then snd.Play(k == 7 and "arc-wing" or "arc-glide") end
        end
    elseif takes or f[k] - t <= Sim.QUEUE * 3 then l:Press(k) end
    hud:Tap(k, takes, preview)
end
local function letGo()
    for name in pairs(down) do
        down[name] = 0
        if hud then hud:Holding(name, false) end
    end
    steer()
end

local function playback(l)
    Scene.Snap(l)
    Scene.Hush()
    hud:Fresh()
    hud:Update(l, 0, 0)
end
function act.Replay()
    local l = linkNow()
    if l and l.practice and l:Replay() then
        letGo()
        playback(l)
    end
end

local BOUND = {
    { "ACTIONBUTTON1", 1 }, { "ACTIONBUTTON2", 2 }, { "ACTIONBUTTON3", 3 }, { "ACTIONBUTTON4", 4 }, { "ACTIONBUTTON5", 5 },
    { "TURNLEFT", "left" }, { "TURNRIGHT", "right" }, { "MOVEBACKWARD", "duck" }, { "JUMP", "dodge" },
    { "STRAFELEFT", "left" }, { "STRAFERIGHT", "right" }, { "MOVEFORWARD", 7 },
}
local PLAIN = {
    ["1"] = 1, ["2"] = 2, ["3"] = 3, ["4"] = 4, ["5"] = 5, NUMPAD1 = 1, NUMPAD2 = 2, NUMPAD3 = 3, NUMPAD4 = 4, NUMPAD5 = 5,
    LEFT = "left", RIGHT = "right", DOWN = "duck", UP = 7, SPACE = "dodge", A = "left", D = "right", S = "duck", W = 7,
    F = "guard", R = 8, ["6"] = 8, NUMPAD6 = 8,
}
local SHOWN = { [1] = "1", [2] = "2", [3] = "3", [4] = "4", [5] = "5", left = "A", right = "D", guard = "F", dodge = "SPACE", duck = "S", [7] = "W", [8] = "R" }
local function keyName(key)
    local text = GetBindingText and GetBindingText(key) or key
    if type(text) ~= "string" or text == "" or FDJ.Secret(text) then text = key end
    if key == "SPACE" and #text > 6 then text = "Space" end
    return text
end
local function learnKeys()
    wipe(map)
    wipe(labels)
    for _, b in ipairs(BOUND) do
        local a, c = nil, nil
        if GetBindingKey then a, c = GetBindingKey(b[1]) end
        for _, key in ipairs({ a or false, c or false }) do
            if type(key) == "string" and not key:find("%-.") and not key:find("BUTTON") and not key:find("MOUSE") and not map[key] then
                map[key] = b[2]
                if not labels[b[2]] then labels[b[2]] = keyName(key) end
            end
        end
    end
    for _, key in ipairs({ "F", "G", "V", "B", "X", "C", "T", "H", "Z", "Q", "E", "Y" }) do
        if not map[key] then map[key], labels.guard = "guard", keyName(key) break end
    end
    if not map.R then map.R, labels[8] = 8, "R"
    elseif not map["6"] then map["6"], labels[8] = 8, "6" end
    for key, what in pairs(PLAIN) do if map[key] == nil then map[key] = what end end
    for what, key in pairs(SHOWN) do
        if not labels[what] and map[key] == what then labels[what] = keyName(key) end
    end
    for key, what in pairs(map) do if not labels[what] then labels[what] = keyName(key) end end
    for what in pairs(SHOWN) do labels[what] = labels[what] or "–" end
end

local endedAt = 0
local function wants(key)
    if view.paused or map[key] == nil then return false end
    if page == "fight" then return true end
    return page == "over" and GetTime() - endedAt < 1
end
local function keyDown(key)
    local what = map[key]
    if type(what) == "number" then act.Press(what)
    elseif what == "dodge" then act.Press(6)
    elseif what then act.Hold(what, true) end
end
local function keyUp(key)
    local what = map[key]
    if what and down[what] then act.Hold(what, false) end
end

local menu, versus, over
local function header()
    local tools = view.tools
    if not tools then return end
    local m = Net.Match()
    local p, stop = tools.pause, tools.endGame
    p.away = not (page == "fight" and m ~= nil and m.solo and not m.outcome)
    p:SetShown(not p.away)
    stop.away = nil
    tools:Sync()
end
local function show(name)
    page = name
    menu.frame:SetShown(name == "menu")
    versus.frame:SetShown(name == "vs")
    over.frame:SetShown(name == "over")
    hud.frame:SetShown(name == "fight" or name == "over" and Net.Match() ~= nil and Net.Match().link ~= nil)
    hud.pad:SetShown(name == "fight")
    if name ~= "fight" then letGo() end
    if name == "menu" then menu.Sync() else
        Scene.Cast(true)
        Scene.Dim(0)
    end
    header()
end
function UI.Page() return page end

local function dressMine(class)
    Scene.left:Set({ kind = "me", class = class })
    Scene.left:Tint(Hud.ClassRGB(class))
end
local function dressFoe(m)
    local a = Scene.right
    if m.solo then a:Set({ kind = "bot", class = m.theirs })
    else a:Set({ kind = "foe", who = m.foe, class = m.theirs, look = m.look }) end
    if m.theirs then a:Tint(Hud.ClassRGB(m.theirs)) else a:Tint(.75, .55, .35) end
end
local function names(m)
    return { m.solo and m.mine ~= Net.MyClass() and Brawl.ClassName(m.mine) or short(me()), m.practice and Brawl.ClassName(m.theirs) or m.solo and levelName(m.level) .. " " .. Brawl.ClassName(m.theirs) or short(m.foe) }
end

local PANEL_X, PANEL_Y, PANEL_W, PANEL_H, IN = 235, 46, 428, 396, 20
local FIELD = PANEL_W - IN * 2

local function buildFriend(f)
    local p = {}
    local art = f:CreateTexture(nil, "BACKGROUND")
    art:SetTexture(MEDIA .. "cover-brawl", nil, nil, "TRILINEAR")
    art:SetSize(180, 72)
    art:SetTexCoord(0, 1, .10, .90)
    art:SetPoint("TOPRIGHT", -1, -1)
    local veil = Kit.Gradient(f, "HORIZONTAL", { .031, .025, .036 }, 1, .02, "BORDER")
    veil:SetAllPoints(art)
    p.banner = f:CreateTexture(nil, "BACKGROUND")
    p.banner:SetPoint("TOPLEFT", 2, -2)
    p.banner:SetSize(3, 70)
    p.icon = Hud.Icon(f, 48)
    p.icon:SetPoint("TOPLEFT", IN, -18)
    p.class = Kit.Text(f, 22, C.white, "LEFT")
    p.class:SetPoint("LEFT", f, "TOPLEFT", IN + 62, -31)
    p.stat = Kit.Text(f, 14, PALE, "LEFT")
    p.stat:SetPoint("LEFT", f, "TOPLEFT", IN + 62, -55)
    p.moves = moveRow(f, 82, FIELD, 50)
    caption(f, IN, 154, "Opponent")
    p.box = Games.NameBox(f, FIELD, 32, "Name", function() UI.Challenge() end, function() menu.Sync() end, function() return Net.Duel():Recent() end)
    p.box:SetPoint("TOPLEFT", IN, -168)
    p.box:HookScript("OnTextChanged", function() menu.Sync() end)
    p.rows = {}
    for i = 1, 3 do
        local r = CreateFrame("Button", nil, f)
        r:SetSize(FIELD, 26)
        r:SetPoint("TOPLEFT", IN, -206 - (i - 1) * 27)
        r.hot = r:CreateTexture(nil, "HIGHLIGHT")
        r.hot:SetAllPoints()
        r.hot:SetColorTexture(1, 1, 1, .07)
        r.icon = Hud.Icon(r, 20)
        r.icon:SetPoint("LEFT", 8, 0)
        r.name = Kit.Text(r, 14, C.white, "LEFT")
        r.name:SetPoint("LEFT", 36, 0)
        r.score = Kit.Text(r, 14, PALE, "RIGHT")
        r.score:SetPoint("RIGHT", -10, 0)
        r:SetScript("OnClick", function(self)
            p.box:SetText(self.who)
            p.box:SetCursorPosition(0)
            p.box:ClearFocus()
        end)
        p.rows[i] = r
    end
    p.note = Kit.Text(f, 14, GOLD, "CENTER")
    p.note:SetPoint("CENTER", f, "TOP", 0, -302)
    return p
end
local function buildSolo(f)
    local p = {}
    caption(f, IN, 22, "Your class")
    p.mine = classRow(f, IN, 36, FIELD, 38, ORDER, function(c) pick.mine = c menu.Sync() end)
    caption(f, IN, 92, "Opponent")
    local list = { ANY }
    for _, c in ipairs(ORDER) do list[#list + 1] = c end
    p.foe = classRow(f, IN, 106, FIELD, 34, list, function(c) pick.foe = c menu.Sync() end)
    caption(f, IN, 158, "Level")
    local defs = {}
    for i, l in ipairs(Bot.Levels) do defs[i] = { i, l.name } end
    p.level = Kit.Segmented(f, defs, function(k) pick.level = k menu.Sync() end)
    p.level:SetSize(FIELD, 32)
    p.level:SetPoint("TOPLEFT", IN, -172)
    for _, b in ipairs(p.level.buttons) do Kit.SetFont(b.t, 14) end
    p.moves = moveRow(f, 226, FIELD, 50)
    p.stat = Kit.Text(f, 14, PALE, "CENTER")
    p.stat:SetPoint("CENTER", f, "TOP", 0, -298)
    return p
end

local COLS = { { Addon.TrAs("Damage", "amount"), 374 }, { "Cast", 438 }, { "Cooldown", 504 }, { "Range", 570 } }
local function buildMoves(f)
    local p = { rows = {} }
    p.classes = classRow(f, 104, 16, 412, 40, ORDER, function(c) pick.show = c menu.Sync() end)
    p.class = Kit.Text(f, 22, C.white, "LEFT")
    p.class:SetPoint("LEFT", f, "TOPLEFT", 24, -82)
    p.life = Kit.Text(f, 14, PALE, "LEFT")
    p.life:SetPoint("LEFT", p.class, "RIGHT", 14, -1)
    for _, c in ipairs(COLS) do
        local t = Kit.Text(f, 12, SOFT, "CENTER")
        t:SetPoint("CENTER", f, "TOPLEFT", c[2], -84)
        t:SetText(c[1])
    end
    for i = 1, 5 do
        local r = CreateFrame("Frame", nil, f)
        r:SetPoint("TOPLEFT", 12, -98 - (i - 1) * 83)
        r:SetSize(596, 79)
        r.back = r:CreateTexture(nil, "BACKGROUND")
        r.back:SetAllPoints()
        r.back:SetColorTexture(1, 1, 1, .035)
        r.bar = r:CreateTexture(nil, "BORDER")
        r.bar:SetPoint("TOPLEFT")
        r.bar:SetPoint("BOTTOMLEFT")
        r.bar:SetWidth(3)
        local c = JOBS[i].color
        r.bar:SetColorTexture(c[1], c[2], c[3], 1)
        r.icon = moveIcon(r, 54)
        r.icon:SetPoint("LEFT", 14, 0)
        r.icon:EnableMouse(false)
        r.name = Kit.Text(r, 17, C.white, "LEFT")
        r.name:SetPoint("LEFT", r, "TOPLEFT", 80, -16)
        r.job = Kit.Text(r, 13, c, "LEFT")
        r.job:SetPoint("BOTTOMLEFT", r.name, "BOTTOMRIGHT", 9, 1)
        r.job:SetText(JOBS[i].name)
        r.text = Kit.Text(r, 12, PALE, "LEFT")
        r.text:SetPoint("TOPLEFT", 80, -31)
        r.text:SetWidth(256)
        r.text:SetWordWrap(true)
        r.cells = {}
        for k, col in ipairs(COLS) do
            local t = Kit.Text(r, 15, INK, "CENTER")
            t:SetPoint("CENTER", r, "TOPLEFT", col[2] - 12, -39)
            r.cells[k] = t
        end
        p.rows[i] = r
    end
    return p
end
local function fillMoves(p)
    local class = pick.show or Net.MyClass()
    local c = CLASSES[class]
    p.classes:Mark(class)
    p.class:SetText(classText(class))
    p.life:SetText(Addon.Tr("%s life"):format(Games.Commas(c.hp)))
    for i, r in ipairs(p.rows) do
        local m = c[i]
        r.icon:Fill(m)
        fitText(r.name, Brawl.MoveName(m), 17, 247 - Addon.UIKit.OwnWidth(r.job))
        local desc = Brawl.Describe(m)
        r.text:SetText(table.concat(desc, ". ") .. (#desc > 0 and "." or ""))
        Kit.SetFont(r.text, 12)
        if r.text:GetStringHeight() > 46 then Kit.SetFont(r.text, 11) end
        r.cells[1]:SetText(m.dmg > 0 and ("%d"):format(m.dmg) or "–")
        fitText(r.cells[2], m.wind == 0 and Addon.Tr("Instant") or secs(m.wind), 14, 58, 9)
        fitText(r.cells[3], i == 5 and Addon.Tr("Full bar") or secs(m.cd), 14, 60, 9)
        fitText(r.cells[4], rangeOf(m), 15, 60)
    end
end

local function recordRow(parent, w)
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(w, 30)
    r.stripe = r:CreateTexture(nil, "BACKGROUND")
    r.stripe:SetAllPoints()
    r.icon = Hud.Icon(r, 22)
    r.icon:SetPoint("LEFT", 8, 0)
    r.name = Kit.Text(r, 14, C.white, "LEFT")
    r.name:SetPoint("LEFT", 38, 0)
    r.score = Kit.Text(r, 14, INK, "RIGHT")
    r.score:SetPoint("RIGHT", -12, 0)
    return r
end
local function buildRecord(f)
    local p = { classes = {}, levels = {}, foes = {} }
    caption(f, 24, 24, "Your classes")
    for i, class in ipairs(ORDER) do
        local r = recordRow(f, 270)
        r:SetPoint("TOPLEFT", 20, -40 - (i - 1) * 32)
        r.stripe:SetColorTexture(1, 1, 1, i % 2 == 1 and .035 or 0)
        Hud.ClassIcon(r.icon, class)
        r.name:SetText(classText(class))
        r.class = class
        r:EnableMouse(false)
        p.classes[i] = r
    end
    caption(f, 24, 352, "Computer")
    for i, l in ipairs(Bot.Levels) do
        local r = recordRow(f, 270)
        r:SetPoint("TOPLEFT", 20, -368 - (i - 1) * 32)
        r.stripe:SetColorTexture(1, 1, 1, i % 2 == 1 and .035 or 0)
        r.icon:Hide()
        r.name:SetPoint("LEFT", 12, 0)
        r.name:SetText(l.name)
        r:EnableMouse(false)
        p.levels[i] = r
    end
    caption(f, 326, 24, "Opponents")
    local box = CreateFrame("Frame", nil, f)
    box:SetPoint("TOPLEFT", 322, -40)
    box:SetSize(278, 466)
    Kit.Fill(box, C.field, .5)
    Kit.Edge(box, C.borderDim)
    p.list = Kit.Scroller(box)
    p.list:SetPoint("TOPLEFT", 1, -1)
    p.list:SetPoint("BOTTOMRIGHT", -1, 1)
    p.none = Kit.Text(box, 14, SOFT, "CENTER")
    p.none:SetPoint("CENTER")
    return p
end
local function foeList()
    local list = {}
    for k, e in pairs(Net.Stats().foes) do if type(e) == "table" and e.w then list[#list + 1] = { name = e.full or k, class = e.class, e = e, t = e.t or 0 } end end
    table.sort(list, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.name < b.name end)
    return list
end
local function fillRecord(p)
    local s = Net.Stats()
    for _, r in ipairs(p.classes) do r.score:SetText(scoreText(s.class[r.class])) end
    for i, r in ipairs(p.levels) do r.score:SetText(scoreText(s.bots[i])) end
    local list = foeList()
    for i, o in ipairs(list) do
        local r = p.foes[i]
        if not r then
            r = recordRow(p.list.content, 270)
            r:SetPoint("TOPLEFT", 2, -(i - 1) * 31 - 2)
            r:SetScript("OnClick", function(self)
                menu.friend.box:SetText(self.who)
                menu.friend.box:SetCursorPosition(0)
                menu.tabs:Select("friend")
            end)
            r.hot = r:CreateTexture(nil, "HIGHLIGHT")
            r.hot:SetAllPoints()
            r.hot:SetColorTexture(1, 1, 1, .07)
            p.foes[i] = r
        end
        r.who = o.name
        r.stripe:SetColorTexture(1, 1, 1, i % 2 == 1 and .035 or 0)
        if o.class and CLASSES[o.class] then Hud.ClassIcon(r.icon, o.class) else r.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark") end
        fitText(r.name, "|cff" .. Games.ClassHex(short(o.name), true) .. short(o.name) .. "|r", 14, 150)
        r.score:SetText(scoreText(o.e))
        r:Show()
    end
    for i = #list + 1, #p.foes do p.foes[i]:Hide() end
    p.list:SetContentHeight(#list * 31 + 4)
    p.none:SetText(#list == 0 and "No fights yet" or "")
end

function UI.Moves(class)
    pick.show = class
    menu.tabs:Select("moves")
end
local function peopleKnown(n)
    if Stage.UnitFor(n) then return true end
    for _, e in ipairs(menu.people or {}) do if Games.Same(e.name, n) then return true end end
    return false
end
local invited
function UI.Challenge()
    local name = menu.friend.box:GetText():match("^%s*(.-)%s*$")
    if Net.Duel().invite then
        Net.Cancel()
        return
    end
    if name == "" or Games.Same(name, me()) then return end
    menu.friend.box:ClearFocus()
    if Games.Fighting() then
        FDJ.Print("Class Brawl: you can start once the fight is over.")
        return
    end
    if FDJ.ChatLocked and FDJ.ChatLocked() then
        FDJ.Print("WoW has paused invites. Try again when chat is available.")
        return
    end
    if type(Net.Stats().pick) == "table" then Net.Stats().pick.solo = nil end
    Net.Challenge(name)
end
function UI.Solo(practice)
    if Games.Fighting() then
        FDJ.Print("Class Brawl: you can start once the fight is over.")
        return
    end
    local foe = pick.foe
    if foe == ANY then foe = ORDER[math.random(#ORDER)] end
    Net.Stats().pick = { foe = pick.foe, level = pick.level, solo = true }
    Net.Fight(pick.mine, foe, pick.level, practice == true)
end

local function fillFriend(p)
    local class = Net.MyClass()
    p.banner:SetColorTexture(Hud.ClassRGB(class))
    Hud.ClassIcon(p.icon, class)
    p.class:SetText(classText(class))
    local e = Net.Stats().class[class]
    p.stat:SetText(e and Addon.Tr("%d won, %d lost"):format(e.w, e.l) or "No fights yet")
    p.moves:Fill(class)
    local typed = p.box:GetText():match("^%s*(.-)%s*$")
    local n = 0
    for _, o in ipairs(foeList()) do
        if n >= 3 then break end
        n = n + 1
        local r = p.rows[n]
        r.who = o.name
        if o.class and CLASSES[o.class] then Hud.ClassIcon(r.icon, o.class) else r.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark") end
        fitText(r.name, "|cff" .. Games.ClassHex(short(o.name), true) .. short(o.name) .. "|r", 14, 230)
        r.score:SetText(scoreText(o.e))
        r:Show()
    end
    for i = n + 1, 3 do p.rows[i]:Hide() end
    local inv = Net.Duel().invite
    local text, tone = "", GOLD
    if inv then
        local wait = GetTime() - inv.t
        text = Net.invite and Net.invite.heard and Addon.Tr("Waiting for %s"):format(short(inv.to)) or wait > 4 and Addon.Tr("%s may not have this version of FojjiCore"):format(short(inv.to)) or Addon.Tr("Challenge sent to %s"):format(short(inv.to))
    elseif invited then text, tone = invited, LOSS end
    fitText(p.note, text, 14, FIELD, 10)
    p.note:SetTone(tone)
    return inv and "Cancel" or "Challenge", inv ~= nil or typed ~= "" and not Games.Same(typed, me())
end
local function fillSolo(p)
    p.mine:Mark(pick.mine)
    p.foe:Mark(pick.foe)
    if p.level.value ~= pick.level then p.level:Select(pick.level, true) end
    p.moves:Fill(pick.mine)
    local e = Net.Stats().bots[pick.level]
    p.stat:SetText(e and Addon.Tr("%s: %d won, %d lost"):format(levelName(pick.level), e.w, e.l) or "")
    return "Fight", true
end

local function buildMenu()
    menu = { frame = CreateFrame("Frame", nil, ui) }
    local f = menu.frame
    f:SetAllPoints()
    local strip = f:CreateTexture(nil, "BACKGROUND")
    strip:SetPoint("TOPLEFT")
    strip:SetPoint("TOPRIGHT")
    strip:SetHeight(34)
    strip:SetColorTexture(.020, .017, .026, .90)
    local card = pane(f, PANEL_X, PANEL_Y, PANEL_W, PANEL_H)
    local wide = pane(f, (W - 620) / 2, 52, 620, 526)
    local pages = {}
    for _, k in ipairs({ "friend", "solo", "moves", "record", "board" }) do
        local parent = (k == "friend" or k == "solo") and card or wide
        pages[k] = CreateFrame("Frame", nil, parent)
        pages[k]:SetSize(parent:GetSize())
        pages[k]:SetPoint("TOPLEFT")
        pages[k]:Hide()
    end
    menu.friend, menu.solo = buildFriend(pages.friend), buildSolo(pages.solo)
    menu.go = Kit.Button(card, "Challenge", FIELD, 52, function()
        if menu.tabs.current == "friend" then UI.Challenge() else UI.Solo() end
    end, "primary")
    letter(menu.go, 21)
    menu.practice = Kit.Button(pages.solo, "Practice", 150, 52, function() UI.Solo(true) end)
    letter(menu.practice, 16)
    menu.practice:SetPoint("BOTTOMLEFT", IN, 22)
    menu.practice:HookScript("OnEnter", function(self)
        Kit.Tip(self, "Practice", "Practice lets you reset the fight and change how your opponent reacts. It never counts towards your record.", "ANCHOR_TOP")
    end)
    menu.practice:HookScript("OnLeave", Addon.UIKit.DropTip)
    menu.practice:HookScript("OnHide", Addon.UIKit.DropTip)
    menu.go:SetPoint("BOTTOMRIGHT", -IN, 22)
    menu.plates = {}
    for i, x in ipairs({ 119, W - 119 }) do
        local plate = CreateFrame("Frame", nil, f)
        plate:SetSize(216, 56)
        plate:SetPoint("CENTER", f, "TOPLEFT", x, -526)
        local ink = Kit.Gradient(plate, "VERTICAL", { .025, .016, .028 }, .95, .75, "BACKGROUND")
        ink:SetAllPoints()
        plate.rule = plate:CreateTexture(nil, "BORDER")
        plate.rule:SetHeight(2)
        plate.rule:SetPoint("TOPLEFT")
        plate.rule:SetPoint("TOPRIGHT")
        menu.plates[i] = plate
    end
    menu.name1 = Stage.Text(menu.plates[1], 108, 18, 22, C.white, "CENTER", 2)
    menu.name2 = Stage.Text(menu.plates[2], 108, 18, 22, C.white, "CENTER", 2)
    menu.sub1 = Stage.Text(menu.plates[1], 108, 41, 14, PALE, "CENTER", 1)
    menu.sub2 = Stage.Text(menu.plates[2], 108, 41, 14, PALE, "CENTER", 1)
    menu.grid = Stage.Tiles(f, 16, 8, 48, 6)
    menu.grid:SetPoint("TOP", f, "TOPLEFT", W / 2, -466)
    function menu.grid.onPick(e, anchor)
        local box = menu.friend.box
        box:ClearFocus()
        local function set(n)
            box:SetText(n)
            box:SetCursorPosition(0)
        end
        if e.more then Games.PeopleMenu(anchor, set, nil, function() return Net.Duel():Recent() end) else set(e.name) end
    end
    function menu.Sync()
        if not menu.tabs or page ~= "menu" or not view:IsVisible() then return end
        local tab = menu.tabs.current
        local small = tab == "friend" or tab == "solo"
        card:SetShown(small)
        wide:SetShown(not small)
        for k, p in pairs(pages) do p:SetShown(k == tab) end
        menu.grid:SetShown(tab == "friend")
        menu.plates[1]:SetShown(small)
        if not small then menu.plates[2]:Hide() end
        Scene.Cast(small)
        Scene.Dim(small and 0 or .55)
        if tab == "moves" then
            if not menu.moves then menu.moves = buildMoves(pages.moves) end
            fillMoves(menu.moves)
        elseif tab == "record" then
            if not menu.record then menu.record = buildRecord(pages.record) end
            fillRecord(menu.record)
        elseif tab == "board" then
            if not menu.board then
                menu.board = Brawl.Board:Panel(pages.board)
                menu.board:SetAllPoints()
            end
            Brawl.Board:Refresh()
        end
        if not small then return end
        local label, ready
        if tab == "friend" then label, ready = fillFriend(menu.friend) else label, ready = fillSolo(menu.solo) end
        menu.go:SetLabel(label)
        menu.go:SetWidth(tab == "solo" and FIELD - 158 or FIELD)
        menu.go:SetEnabled(ready and true or false)
        local class = tab == "friend" and Net.MyClass() or pick.mine
        menu.plates[1].rule:SetColorTexture(Hud.ClassRGB(class))
        dressMine(class)
        fitText(menu.name1, inClass(class, short(me())), 22, 206)
        fitText(menu.sub1, Brawl.ClassName(class), 14, 206)
        local rival
        if tab == "friend" then
            local typed = menu.friend.box:GetText():match("^%s*(.-)%s*$")
            local on = typed ~= "" and not Games.Same(typed, me())
            menu.plates[2]:SetShown(on)
            local known = on and peopleKnown(typed)
            local c = on and classOf(typed)
            rival = c
            Scene.right:Set(known and { kind = "foe", who = typed, class = c } or nil)
            if c then Scene.right:Tint(Hud.ClassRGB(c)) else Scene.right:Tint(.75, .55, .35) end
            fitText(menu.name2, on and "|cff" .. Games.ClassHex(short(typed), true) .. short(typed) .. "|r" or "", 22, 206)
            fitText(menu.sub2, c and Brawl.ClassName(c) or "", 14, 206)
            menu.grid:Fill(menu.people or {}, function(n) return Games.Same(n, typed) end)
        else
            local c = pick.foe ~= ANY and pick.foe or nil
            rival = c
            menu.plates[2]:Show()
            Scene.right:Set(c and { kind = "bot", class = c } or nil)
            if c then Scene.right:Tint(Hud.ClassRGB(c)) else Scene.right:Tint(.75, .55, .35) end
            fitText(menu.name2, c and inClass(c, Brawl.ClassName(c)) or "Any class", 22, 206)
            fitText(menu.sub2, levelName(pick.level), 14, 206)
        end
        menu.name2:SetPoint("CENTER", menu.plates[2], "TOPLEFT", 108, tab == "friend" and not rival and -28 or -18)
        if rival and CLASSES[rival] then menu.plates[2].rule:SetColorTexture(Hud.ClassRGB(rival))
        else menu.plates[2].rule:SetColorTexture(unpack(GOLD)) end
        Scene.Stand(119, W - 119)
    end
    function menu.Crowd()
        menu.people = Games.People()
        menu.Sync()
    end
    local defs = { { "friend", "Friend" }, { "solo", "Computer" }, { "moves", Addon.TrAs("Moves", "brawl") }, { "record", "Record" }, { "board", "Leaderboard" } }
    menu.tabs = Kit.Tabs(f, defs, function()
        invited = nil
        menu.friend.box:ClearFocus()
        menu.Sync()
    end)
    menu.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -3)
    menu.pages = pages
end

local function buildVersus()
    versus = { frame = CreateFrame("Frame", nil, ui) }
    local f = versus.frame
    f:SetAllPoints()
    f:Hide()
    local sky = f:CreateTexture(nil, "BACKGROUND")
    sky:SetPoint("TOPLEFT")
    sky:SetPoint("TOPRIGHT")
    sky:SetHeight(230)
    sky:SetTexture(MEDIA .. "st-fade")
    sky:SetVertexColor(0, 0, 0, .8)
    local art = f:CreateTexture(nil, "ARTWORK")
    art:SetTexture(MEDIA .. "st-vs", nil, nil, "TRILINEAR")
    art:SetSize(330, 165)
    art:SetPoint("CENTER", f, "TOPLEFT", W / 2, -112)
    versus.art = art
    local plate = f:CreateTexture(nil, "BACKGROUND")
    plate:SetPoint("BOTTOMLEFT")
    plate:SetPoint("BOTTOMRIGHT")
    plate:SetHeight(200)
    plate:SetTexture(MEDIA .. "st-fade")
    plate:SetTexCoord(0, 1, 1, 0)
    plate:SetVertexColor(0, 0, 0, .8)
    versus.sides = {}
    for i, x in ipairs({ 189, W - 189 }) do
        local s = { icons = {} }
        s.name = Stage.Text(f, x, 496, 26, C.white, "CENTER", 3)
        s.class = Stage.Text(f, x, 520, 15, PALE, "CENTER", 1)
        for k = 1, 5 do
            local b = moveIcon(f, 34)
            b:SetPoint("TOPLEFT", x - 99 + (k - 1) * 41, -534)
            s.icons[k] = b
        end
        s.ready = Stage.Text(f, i == 1 and x + 118 or x - 118, 551, 17, GOLD, i == 1 and "LEFT" or "RIGHT", 1)
        versus.sides[i] = s
    end
    versus.score = Stage.Text(f, W / 2, 214, 26, GOLD, "CENTER")
    versus.delay = Stage.Text(f, W / 2, 244, 16, INK, "CENTER", 1)
    versus.go = Kit.Button(f, "Ready", 270, 50, function() Net.Ready() end, "primary")
    Stage.Solid(versus.go)
    letter(versus.go, 21)
    versus.go:SetPoint("CENTER", f, "TOPLEFT", W / 2, -505)
    versus.back = Kit.Button(f, "Leave", 140, 34, function()
        Net.Clear()
        Net.Cancel()
        Net.Clear()
        UI.Menu()
    end)
    Stage.Solid(versus.back)
    letter(versus.back, 14)
    versus.back:SetPoint("CENTER", f, "TOPLEFT", W / 2, -555)
end
local function paintVersus(m)
    dressMine(m.mine)
    dressFoe(m)
    Scene.Stand(189, W - 189)
    local s = versus.sides
    fitText(s[1].name, inClass(m.mine, short(me())), 26, 236)
    fitText(s[1].class, Brawl.ClassName(m.mine), 16, 236)
    local hex = m.theirs and hexOf(m.theirs) or Games.ClassHex(short(m.foe), true)
    fitText(s[2].name, "|cff" .. hex .. short(m.foe) .. "|r", 26, 236)
    fitText(s[2].class, m.theirs and Brawl.ClassName(m.theirs) or "", 16, 236)
    for i = 1, 2 do
        local class = i == 1 and m.mine or m.theirs
        for k, b in ipairs(s[i].icons) do
            b:SetShown(class ~= nil)
            if class then b:Fill(CLASSES[class][k]) end
        end
    end
    s[1].ready:SetText(m.ready and "Ready" or "")
    s[2].ready:SetText(m.hisReady and "Ready" or "")
    local e = Net.Against(m.foe)
    fitText(versus.score, e and Addon.Tr("You %d – %d %s"):format(e.w, e.l, short(m.foe)) or "", 22, 420)
    versus.delay:SetText(m.delay and Addon.Tr("Delay %d ms"):format(floor(m.delay * 100 + .5) * 10) or "")
    fitText(versus.go.label, not m.theirs and "Connecting" or m.ready and Addon.Tr("Waiting for %s"):format(short(m.foe)) or "Ready", 21, 246)
    versus.go:SetEnabled(m.theirs ~= nil and not m.ready)
end

local STATS = { { Addon.TrAs("Damage", "amount"), "dealt" }, { "Biggest hit", "best" }, { "Blocked", "blocked" }, { "Dodged", "dodged" }, { "Interrupted", "stopped" } }
local function shareLine(m)
    local won, lost = m.score[1], m.score[2]
    local mine, theirs = ("%s (%s)"):format(short(me()), Brawl.ClassName(m.mine)), nil
    if m.solo then theirs = ("a %s %s"):format(levelName(m.level), Brawl.ClassName(m.theirs))
    else theirs = ("%s (%s)"):format(short(m.foe), Brawl.ClassName(m.theirs)) end
    if m.outcome == "draw" then return ("Class Brawl: %s and %s drew %d-%d."):format(mine, theirs, won, lost) end
    if m.outcome == "win" then return ("Class Brawl: %s beat %s %d-%d."):format(mine, theirs, won, lost) end
    return ("Class Brawl: %s beat %s %d-%d."):format(theirs:gsub("^a ", "A "), mine, lost, won)
end
local function canShare()
    local m = Net.Match()
    return page == "over" and m ~= nil and m.outcome ~= nil and m.outcome ~= "none" and not m.shared and IsInGuild and IsInGuild() and true or false
end
local function share()
    local m = Net.Match()
    if not canShare() then return end
    local line = shareLine(m)
    if #line > 255 or line:find("[|%c]") or not FDJ.Say(line, "GUILD") then
        FDJ.Print("Class Brawl: couldn't post to guild chat.")
        return
    end
    m.shared = true
    over.share:SetLabel("Shared")
    over.share:SetEnabled(false)
    header()
end
local function buildOver()
    over = { frame = CreateFrame("Frame", nil, ui) }
    local f = over.frame
    f:SetAllPoints()
    f:SetFrameLevel(ui:GetFrameLevel() + 6)
    f:Hide()
    local foot = f:CreateTexture(nil, "BACKGROUND")
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(56)
    foot:SetColorTexture(.020, .017, .026, .88)
    local halo = f:CreateTexture(nil, "BACKGROUND", nil, -1)
    halo:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\glow-soft")
    halo:SetVertexColor(0, 0, 0, .75)
    halo:SetSize(620, 330)
    halo:SetPoint("CENTER", f, "TOPLEFT", W / 2, -196)
    over.title = Stage.Text(f, W / 2, 142, 48, GOLD, "CENTER", 3)
    over.score = Stage.Text(f, W / 2, 192, 38, C.white, "CENTER", 3)
    over.why = Stage.Text(f, W / 2, 226, 16, INK, "CENTER", 1)
    local box = pane(f, W / 2 - 150, 250, 300, 146)
    over.box = box
    over.rows = {}
    for i, d in ipairs(STATS) do
        local r = {}
        local y = 23 + (i - 1) * 25
        if i % 2 == 1 then
            local band = box:CreateTexture(nil, "BACKGROUND", nil, 2)
            band:SetColorTexture(.72, .57, .35, .10)
            band:SetPoint("TOPLEFT", 6, -y + 12)
            band:SetPoint("TOPRIGHT", -6, -y + 12)
            band:SetHeight(24)
        end
        r.a = Kit.Text(box, 16, C.white, "LEFT")
        r.a:SetPoint("LEFT", box, "TOPLEFT", 18, -y)
        r.b = Kit.Text(box, 16, C.white, "RIGHT")
        r.b:SetPoint("RIGHT", box, "TOPRIGHT", -18, -y)
        r.t = Kit.Text(box, 14, SOFT, "CENTER")
        r.t:SetPoint("CENTER", box, "TOP", 0, -y)
        r.t:SetText(d[1])
        over.rows[i] = r
    end
    over.record = Stage.Text(f, W / 2, 416, 17, GOLD, "CENTER")
    over.go = Kit.Button(f, "Rematch", 270, 50, function() UI.Again() end, "primary")
    Stage.Solid(over.go)
    letter(over.go, 21)
    over.go:SetPoint("CENTER", f, "TOPLEFT", W / 2, -505)
    over.note = Stage.Text(f, W / 2, 466, 15, INK, "CENTER", 1)
    over.back = Kit.Button(f, "Back to menu", 140, 34, function() UI.Menu(true) end)
    over.back:SetPoint("BOTTOMLEFT", 22, 11)
    over.share = Kit.Button(f, "Share to guild", 200, 34, share, nil, "fc:icon-export")
    over.share:SetPoint("BOTTOMRIGHT", -22, 11)
    letter(over.back, 14)
    letter(over.share, 14)
end
local function paintAgain()
    local m = Net.Match()
    if page ~= "over" or not m or not m.outcome then return end
    local label, on, note = "Rematch", true, ""
    if not m.solo then
        local d = Net.Duel()
        local s = d:Session()
        if Net.Asked() then label, note = "Accept rematch", Addon.Tr("%s wants a rematch"):format(short(m.foe))
        elseif d.invite then label, on, note = "Rematch", false, Addon.Tr("Waiting for %s"):format(short(m.foe))
        elseif m.refused then note = m.refused
        elseif not s or s.gone then note = m.outcome ~= "none" and Addon.Tr("%s has left"):format(short(m.foe)) or "" end
    end
    over.go:SetLabel(label)
    over.go:SetWidth(270)
    over.go:SetEnabled(on)
    fitText(over.note, note, 15, 400)
end
local function paintOver(m)
    local title, tone = "No result", INK
    if m.outcome == "win" then title, tone = "You win", GOLD
    elseif m.outcome == "loss" then title, tone = "You lose", LOSS
    elseif m.outcome == "draw" then title = "It's a draw" end
    over.title:SetText(title)
    over.title:SetTone(tone)
    local fought = m.link ~= nil and m.outcome ~= "none"
    local scored = fought and m.score[1] + m.score[2] > 0
    over.score:SetText(scored and ("%d – %d"):format(m.score[1], m.score[2]) or "")
    local whys = m.note and m.note ~= "" and Addon.Tr(m.note) .. "." or ""
    fitText(over.why, whys, scored and 16 or 19, 520)
    over.why:ClearAllPoints()
    over.why:SetPoint("CENTER", over.frame, "TOPLEFT", W / 2, scored and -226 or -192)
    over.box:SetShown(fought)
    if fought then
        local a, b = totals[m.link.me], totals[m.link.foe]
        for i, d in ipairs(STATS) do
            local r, x, y = over.rows[i], a[d[2]] or 0, b[d[2]] or 0
            r.a:SetText(Games.Commas(x))
            r.b:SetText(Games.Commas(y))
            r.a:SetTone(x > y and GOLD or C.white)
            r.b:SetTone(y > x and GOLD or C.white)
        end
    end
    local text = ""
    if fought then
        if m.solo then
            local e = Net.Stats().bots[m.level]
            text = e and Addon.Tr("%s: %d won, %d lost"):format(levelName(m.level), e.w, e.l) or ""
        else
            local e = Net.Against(m.foe)
            text = e and Addon.Tr("You %d – %d %s"):format(e.w, e.l, short(m.foe)) or ""
        end
    end
    fitText(over.record, text, 17, 420)
    local guild = IsInGuild and IsInGuild() and fought
    over.share:SetShown(guild and true or false)
    over.share:SetLabel(m.shared and "Shared" or "Share to guild")
    over.share:SetWidth(200)
    over.share:SetEnabled(not m.shared)
    paintAgain()
end

function UI.Again()
    local m = Net.Match()
    if not m or not m.outcome then return end
    if Games.Fighting() then
        FDJ.Print("Class Brawl: you can start once the fight is over.")
        return
    end
    m.refused = nil
    if m.solo then Net.Again() return end
    Net.Again()
    paintAgain()
end
function UI.Menu(tidy)
    local m = Net.Match()
    if m and not m.outcome then return end
    if tidy and m and not m.solo then
        local d = Net.Duel()
        if d:Session() then d:Leave() end
    end
    Net.Clear()
    Scene.Reset()
    if m and m.solo then menu.tabs.current = "solo" elseif m then menu.tabs.current = "friend" end
    for _, b in pairs(menu.tabs.buttons) do b:Paint() end
    show("menu")
    menu.Crowd()
end

local function step(dt)
    local m = Net.Match()
    local l = m and m.link
    if l and (page == "fight" or page == "over") then
        if page == "fight" then
            local reviewing = l.review
            Net.Tick()
            if Net.Match() ~= m then return end
            if reviewing and not l.review then playback(l) end
        end
        if page == "fight" then
            local frac = l.review and l.subtick or max(0, min(1, (GetTime() - l.start) * TPS - l.clock))
            if l.review then dt = dt * .5 end
            local v = l.view
            if v.phase == Sim.READY then
                local left = v.till - l.clock - frac
                if m.called ~= v.round and left < 96 then
                    m.called = v.round
                    Scene.Say("round", v.round, 1.2)
                    snd.Play("chess-start")
                end
            elseif v.phase == Sim.FIGHT and not m.practice and m.started ~= v.round then
                m.started = v.round
                Scene.Say("FIGHT", nil, .29)
                snd.Play("dr-fight")
            end
            Scene.Frame(l, dt, frac)
            hud:Update(l, dt, frac)
            return
        end
        hud:Settle(dt)
    end
    Scene.Quiet(dt)
end

local HELP = {
    "Best of three rounds. A round ends when a life bar is empty or after 60 seconds.",
    "",
    "",
    "Jab in the air or catch a jumper from the ground. Follow a clean jab with a quick hit.",
    "Guard blocks most damage from spells and quick hits. Let go to recover.",
    "Heavy melee hits break guard. Jump over ground effects.",
    "Shots at the same height collide. Finishers beat ordinary shots.",
    "Practice lets you reset the fight and change how your opponent reacts. It never counts towards your record.",
    "Blue: stoppers. They interrupt whoever is casting.",
    "Green: your class trick.",
    "Gold: finishers. Yours is ready once the gold bar is full.",
}

local EVENTS = { "GROUP_ROSTER_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED" }
local function tellKeys()
    hud:Keys(labels)
    HELP[2] = Addon.Tr("Move with %s and %s. Jab with %s, guard with %s and dodge with %s."):format(labels.left, labels.right, labels[8], labels.guard, labels.dodge)
    HELP[3] = Addon.Tr("Duck under high shots with %s. Jump over low shots with %s."):format(labels.duck, labels[7])
end
local function build()
    view = Kit.Window("FojjiCoreBrawl", "Class Brawl", 900, 640)
    view:SetFrameStrata("DIALOG")
    Games.Window(view, "brawl")
    DR.Parts.dress(view)
    snd = Games.Sound("brawl", view)
    Games.HeaderTools(view, {
        help = HELP, sound = "brawl", pause = true,
        endGame = {
            active = function()
                local m = Net.Match()
                return m ~= nil and not m.outcome
            end,
            finish = function() Net.GiveUp() end,
            ask = function()
                local m = Net.Match()
                if m and m.stage == "fight" and not m.solo then return Addon.Tr("Give up? %s wins the fight."):format(short(m.foe)) end
            end,
        },
        share = { can = canShare, run = share, tip = "Share result to guild" },
        closeTip = function()
            local m = Net.Match()
            if m and not m.outcome and not m.solo then return m.stage == "fight" and "Closing gives up the fight." or "Closing leaves the fight." end
        end,
    })
    ui = CreateFrame("Frame", nil, view)
    ui:SetPoint("TOPLEFT", 1, -39)
    ui:SetSize(W, H)
    ui:SetFrameLevel(view:GetFrameLevel() + 21)
    view.ui = ui
    view:HookScript("OnMouseDown", function() C_Timer.After(0, function() if view:IsShown() then Scene.Layers() end end) end)
    Scene.Mount(view)
    hud = Hud.New(ui, act)
    hud.onSecond = function() snd.Play("sk-tick") end
    hud.frame:Hide()
    buildMenu()
    buildVersus()
    buildOver()
    local loop = Games.Loop(view, step)
    Games.Pausable(view, {
        running = function()
            local m = Net.Match()
            return m ~= nil and m.solo and not m.outcome and page == "fight"
        end,
        cover = ui, keyboard = true, countdown = 3, loop = loop,
        onPause = function()
            local m = Net.Match()
            letGo()
            if m and m.solo and m.link then m.link:Pause(true) end
        end,
        onResume = function()
            local m = Net.Match()
            if m and m.solo and m.link then m.link:Pause(false) end
        end,
    })
    Games.Keys(view, keyDown, keyUp, wants)
    local saved = Net.Stats().pick
    pick.mine, pick.foe, pick.level = Net.MyClass(), ANY, 1
    if type(saved) == "table" then
        if saved.foe == ANY or CLASSES[saved.foe] then pick.foe = saved.foe end
        if Bot.Levels[saved.level] then pick.level = saved.level end
        pick.solo = saved.solo
    end
    view:SetScript("OnEvent", function(self, event)
        if event == "PLAYER_REGEN_DISABLED" then self:Pause("combat") return end
        if page ~= "menu" or not self:IsShown() or self.waiting then return end
        self.waiting = true
        C_Timer.After(.3, function()
            self.waiting = nil
            if self:IsShown() and page == "menu" then menu.Crowd() end
        end)
    end)
    view:HookScript("OnShow", function(self)
        for _, event in ipairs(EVENTS) do self:RegisterEvent(event) end
        Scene.Mount(self)
        learnKeys()
        tellKeys()
        if not self.paused then loop:Start() end
        if page == "menu" then
            if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
            menu.Crowd()
        end
    end)
    view:HookScript("OnHide", function(self)
        self:UnregisterAllEvents()
        DR.Hush()
        letGo()
        if menu.friend.box:HasFocus() then menu.friend.box:ClearFocus() end
        C_Timer.After(.3, function()
            local m = Net.Match()
            if view:IsShown() or Games.InTransit(view) or not m or m.outcome or m.solo then return end
            if Games.Fighting() then Net.Stop("combat") else Net.GiveUp() end
        end)
    end)
    menu.tabs.current = pick.solo and "solo" or "friend"
    for _, b in pairs(menu.tabs.buttons) do b:Paint() end
    show("menu")
end

local function sum(m)
    local g = m.link.g
    m.summed = g.round
    for p = 1, 2 do
        local t, f = totals[p], g[p]
        t.dealt, t.blocked, t.dodged, t.stopped = (t.dealt or 0) + f.dealt, (t.blocked or 0) + f.blocked, (t.dodged or 0) + f.dodged, (t.stopped or 0) + f.stopped
        t.best = max(t.best or 0, f.best)
    end
end

local HEARD = {}
function UI.Heard(what, ...)
    local fn = HEARD[what]
    if fn then fn(...) end
end
local function open()
    if not view then build() end
    if not view:IsShown() then view:Show() end
end
local function wake() if view and view.paused then view:Resume(true) end end
function HEARD.show(m)
    open()
    wake()
    if m.outcome then paintOver(m) show("over") return end
    if m.stage == "vs" then
        Scene.Reset()
        show("vs")
        paintVersus(m)
        snd.Play("sk-join")
    end
end
function HEARD.vs(m)
    if view and page == "vs" and m == Net.Match() then paintVersus(m) end
end
function HEARD.begin(m)
    open()
    Scene.Reset()
    DR.Hush()
    wake()
    for p = 1, 2 do wipe(totals[p]) end
    m.score = { 0, 0 }
    dressMine(m.mine)
    dressFoe(m)
    show("fight")
    hud.waitText = Addon.Tr("Waiting for %s"):format(short(m.foe))
    hud:Open(m.link, names(m))
    if not m.practice then hud:Note("Round 1", m.solo and levelName(m.level) or nil) end
    Scene.Snap(m.link)
    Scene.Frame(m.link, .001, 0)
    m.first = true
    view.loop:Start()
end

local HARD = { [2] = "deathroll-land", [5] = "arc-cannon" }
local CASTS = { heal = "ice-catch1", mend = "ice-catch1", ward = "ice-light", veil = "ice-slide", blink = "sf-pop", leap = "arc-wing", totem = "arc-stone", area = "sb-power", burst = "jewel-blast", parry = "arc-wing", dash = "arc-glide" }
local function noise(m, kind, p, a, b)
    local v = m.link.view
    if kind == E.HIT or kind == E.BREAK then
        snd.Play("arc-impact")
        if kind == E.BREAK then snd.Play("sb-explode") elseif HARD[b] then snd.Play(HARD[b]) end
    elseif kind == E.CLASH or kind == E.COUNTER then snd.Play("arc-glass")
    elseif kind == E.EXHAUST then snd.Play("arc-crack")
    elseif kind == E.JUMP then snd.Play("arc-wing")
    elseif kind == E.BLOCK then snd.Play("sb-metal")
    elseif kind == E.PARRY then snd.Play("arc-glass")
    elseif kind == E.STOP then snd.Play("arc-crack")
    elseif kind == E.DODGE or kind == E.ROLL then snd.Play("sk-whoosh")
    elseif kind == E.START then
        if a == 5 then snd.Play("arc-warning") elseif a == 2 then snd.Play("arc-glide") end
    elseif kind == E.CAST then
        local move = CLASSES[v[p].cls][a]
        if a == 8 then snd.Play("arc-glide")
        elseif CASTS[move.kind] then snd.Play(CASTS[move.kind])
        elseif move.kind == "shot" then snd.Play((a == 2 or a == 5) and "sf-launch" or "sb-laser")
        elseif move.kind == "ray" then snd.Play("sb-laser")
        elseif move.kind == "melee" then snd.Play("arc-wing") end
    elseif kind == E.KO then snd.Play("arc-cannon") end
end
function HEARD.event(m, t, kind, p, a, b, c)
    if m ~= Net.Match() or page ~= "fight" then return end
    local l = m.link
    local previewed = Scene.Event(l, t, kind, p, a, b, c)
    if not previewed then noise(m, kind, p, a, b) end
    if kind == E.NEXT then
        m.down = nil
        Scene.Snap(l)
        hud:Fresh()
        if m.practice then Scene.Hush()
        else hud:Note(Addon.Tr("Round %d"):format(a), m.solo and levelName(m.level) or nil) end
    elseif kind == E.KO then
        m.down = true
        Scene.Say("KO", nil, 1.2)
    elseif kind == E.ROUND then
        if m.practice then Scene.Ends(l, p) return end
        sum(m)
        local won = p
        local mine = l.me == 1
        m.score[1], m.score[2] = mine and a or b, mine and b or a
        hud:Score(m.score[1], m.score[2])
        Scene.Ends(l, won)
        local round = l.g.round
        local flawless = won > 0 and m.down and l.g[won].hp >= l.g[won].max
        if not m.down then Scene.Say(won == 0 and "DRAW" or "TIME", nil, 1.2) snd.Play("chess-end") end
        if flawless or won == 0 and m.down then
            C_Timer.After(1.45, function()
                if Net.Match() == m and l.g.round == round and page == "fight" then Scene.Say(flawless and "PERFECT" or "DRAW", nil, 1.1) end
            end)
        end
    end
end
function HEARD.over(m)
    if not view then return end
    wake()
    if not view:IsShown() then
        if m.note and m.outcome == "none" then FDJ.Print(Addon.Tr("Class Brawl: %s. No result."):format(Addon.Tr(m.note))) end
        if m.solo or m.outcome == "none" then
            Net.Clear()
            show("menu")
            return
        end
    end
    if m.solo and m.outcome == "none" then UI.Menu() return end
    m.score = m.score or { 0, 0 }
    endedAt = GetTime()
    if m.link and m.summed ~= m.link.g.round then sum(m) end
    Scene.Reset()
    dressMine(m.mine)
    dressFoe(m)
    if m.link then hud:Rest() end
    if m.outcome == "win" or m.outcome == "loss" then
        local a, b = Scene.left, Scene.right
        if m.outcome == "loss" then a, b = b, a end
        a.mood, b.mood = "win", m.down and "dead" or "lose"
    end
    Scene.Stand(170, W - 170)
    show("over")
    paintOver(m)
    if m.outcome == "win" then
        snd.Play("arc-victory")
        Games.Pop(over.title, 1.3, .3)
    elseif m.outcome == "loss" then snd.Play("arc-rest")
    elseif m.outcome == "draw" then snd.Play("arc-draw") end
    if not m.solo and (m.outcome == "win" or m.outcome == "loss") and snd.On() then
        local mine = m.outcome == "win"
        DR.Verdict(view, mine and me() or m.foe, mine and m.foe or me(), false, snd)
    end
end
function HEARD.invite(state, name)
    if state == "declined" then invited = Addon.Tr("%s declined"):format(short(name))
    elseif state == "expired" then invited = Addon.Tr("%s didn't answer"):format(short(name))
    else invited = nil end
    if not view then return end
    local m = Net.Match()
    if page == "over" and m and not m.solo then
        m.refused = invited
        paintAgain()
    end
    menu.Sync()
    if state == "sent" then C_Timer.After(4.2, function() if Net.Duel().invite then menu.Sync() end end) end
end
function HEARD.gone() if view then paintAgain() end end
function HEARD.asked() C_Timer.After(0, function() if view then paintAgain() end end) end

function UI.Open(arg)
    open()
    local m = Net.Match()
    if m and not m.outcome then return end
    if m and m.outcome and page == "over" and not arg then return end
    Net.Clear()
    if page ~= "menu" then show("menu") end
    if type(arg) == "string" and arg ~= "" then
        menu.friend.box:SetText(arg)
        menu.friend.box:SetCursorPosition(0)
        menu.tabs:Select("friend")
    elseif menu.tabs.current == "friend" and menu.friend.box:GetText() == "" then
        local ok, n = pcall(function() return UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") and Games.UnitFullName("target") end)
        if ok and type(n) == "string" and not FDJ.Secret(n) then menu.friend.box:SetText(n) end
    end
    menu.Crowd()
end
function UI.Parts() return { view = view, hud = hud, menu = menu, versus = versus, over = over, pick = pick, act = act, map = map, sound = snd } end

Games.Register({
    key = "brawl", name = "Class Brawl", category = "party", order = 12, players = "1-2",
    desc = "Fight a friend or the computer with your class.",
    slash = { "brawl", "fight", "cb" },
    icon = "Interface\\Icons\\Ability_DualWield",
    cover = "cover-brawl",
    theme = "brawl",
    draw = function(a)
        if a.brawl then return end
        a.brawl = a:CreateTexture(nil, "ARTWORK")
        a.brawl:SetPoint("CENTER")
        a.brawl:SetSize(34, 34)
        a.brawl:SetTexture(MEDIA .. "icon-brawl", nil, nil, "TRILINEAR")
    end,
    open = function(arg) UI.Open(arg) end,
    isOpen = function() return view ~= nil and view:IsShown() end,
    status = function()
        local st = {}
        if not FojjiCoreDB then return st end
        local w, l = 0, 0
        for _, e in pairs(Net.Stats().class) do if type(e) == "table" then w, l = w + (e.w or 0), l + (e.l or 0) end end
        if w + l > 0 then st.stat = Addon.Tr("%d won, %d lost"):format(w, l) end
        local m = Net.Match()
        if m and not m.outcome then
            if m.solo and not (view and view:IsShown()) then return st end
            if m.stage == "vs" and not m.ready then st.badge, st.badgeText = "turn", "Get ready" else st.badge, st.badgeText = "live", m.solo and "Paused" or "Fighting" end
        elseif Net.Duel().invite then st.badge, st.badgeText = "live", "Challenge sent" end
        return st
    end,
})
