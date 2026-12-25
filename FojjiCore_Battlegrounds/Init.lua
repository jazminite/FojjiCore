local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.UIKit) then return end
-- a module from a newer zip next to an older FojjiCore (or the other way round) can't work: say so once
local function versionOf(name)
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local ok, v = pcall(get, name, "Version")
    return ok and v or nil
end
local function mismatched(module)
    local mine, core = versionOf(module), versionOf("FojjiCore")
    if not (mine and core) or mine == core then return false end
    if not FojjiCore_VersionWarned then
        FojjiCore_VersionWarned = true
        local text = ("|cffff6666FojjiCore:|r %s is %s but FojjiCore is %s. Delete every FojjiCore folder in Interface\\AddOns, install the whole zip again, then restart the game."):format(module, mine, core)
        if C_Timer and C_Timer.After then C_Timer.After(5, function() print(text) end) else print(text) end
    end
    return true
end
-- the battleground windows redraw many times a second, so with the wrong FojjiCore they stay off
if mismatched("FojjiCore_Battlegrounds") then return end

local BG = {}
Addon.BG = BG
BG.MEDIA = "Interface\\AddOns\\FojjiCore_Battlegrounds\\media\\"

-- the battleground HUD is written in Expressway: narrow and easy to read at a glance
BG.FONT = Addon.LocalFont("Interface\\AddOns\\FojjiCore\\font\\Expressway.ttf")
function BG.T(parent, size, colorName, justify, exact)
    local K = Addon.UIKit
    local fs = K.T(parent, size, colorName, justify, exact)
    local _, px, flags = fs:GetFont()
    px = tonumber(px) or size or 12
    fs.fcFontPath, fs.fcFontFlags = BG.FONT, flags
    fs:SetFont(BG.FONT, px, flags or "")
    if not fs:GetFont() then fs:SetFont(STANDARD_TEXT_FONT, px, flags or "") end
    return fs
end

---------------------------------------------------------------- the window heading
-- Every battleground window wears the same heading as the other FojjiCore windows: a darker strip
-- with a line in the theme colour along its top, the logo, a white title, and small buttons on the
-- right. The strip is what the window is dragged by, and a click on it folds a window that can fold.
BG.HEAD = 27
BG.TITLE = 12   -- heading text, the same size as the levelling windows
function BG.IconButton(parent, glyph, tip, onClick)
    local K = Addon.UIKit
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(20, 20)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetTexture(K.WHITE)
    b.bg:SetVertexColor(1, 1, 1, 0)
    b.glyph = K.Glyph(b, glyph, 12, "text")
    b.glyph:SetPoint("CENTER")
    function b:SetIcon(name) self.glyph:SetTexture(K.TEX .. name) end
    b:SetScript("OnEnter", function(self)
        self.bg:SetVertexColor(1, 1, 1, 0.08)
        self.glyph:SetColorName("white")
    end)
    b:SetScript("OnLeave", function(self)
        self.bg:SetVertexColor(1, 1, 1, 0)
        self.glyph:SetColorName("text")
        if GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self)
        if onClick then onClick(self) end
    end)
    return b
end

-- o.which: the element's name for BG.Dragged; o.dropped(f): called instead after a drag;
-- o.canDrag(): false to refuse; o.fold / o.close: functions for the buttons; o.foldTip, o.closeTip;
-- o.headFolds = false: only the button folds, not a click on the strip.
function BG.Header(f, o)
    local K = Addon.UIKit
    o = o or {}
    local head = CreateFrame("Frame", nil, f)
    f.head = head
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(BG.HEAD - 1)
    head.bg = K.solid(head:CreateTexture(nil, "BACKGROUND"), "header", 1)
    head.bg:SetAllPoints()
    head.glow = head:CreateTexture(nil, "BACKGROUND", nil, 1)
    head.glow:SetAllPoints()
    head.glow:SetTexture(K.WHITE)
    K.paint(function()
        local r, g, b = K.C("accent")
        local done = false
        if head.glow.SetGradient and CreateColor then
            done = pcall(head.glow.SetGradient, head.glow, "VERTICAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, 0.09))
        end
        if not done then head.glow:SetVertexColor(r, g, b, 0.045) end
    end)
    head.line = K.solid(head:CreateTexture(nil, "BORDER"), "borderDim", 0.6)
    head.line:SetPoint("BOTTOMLEFT")
    head.line:SetPoint("BOTTOMRIGHT")
    Addon.UIKit.PixelLine(head.line)
    head.top = K.solid(head:CreateTexture(nil, "ARTWORK"), "accent", 0.8)
    head.top:SetPoint("TOPLEFT")
    head.top:SetPoint("TOPRIGHT")
    Addon.UIKit.PixelLine(head.top)
    f.logo = head:CreateTexture(nil, "ARTWORK")
    f.logo:SetTexture(K.TEX .. "logo-small-base", nil, nil, "TRILINEAR")
    f.logo:SetPoint("LEFT", 8, 0)
    -- square on whole screen pixels: a size that leaves an even gap above and below, so the centred
    -- logo doesn't lose a row to rounding and look squashed
    local function fitLogo()
        local _, ph = GetPhysicalScreenSize()
        local ppu = (head:GetEffectiveScale() or 1) * ((type(ph) == "number" and ph > 0) and ph or 1080) / 768
        local n = math.floor(16 * ppu + 0.5)
        local h = math.floor((head:GetHeight() or 0) * ppu + 0.5)
        if h > 0 and (h - n) % 2 == 1 then n = n + 1 end
        f.logo:SetSize(n / ppu, n / ppu)
    end
    fitLogo()
    head:HookScript("OnSizeChanged", fitLogo)
    head:HookScript("OnShow", fitLogo)
    f.logoArc = K.solid(head:CreateTexture(nil, "ARTWORK", nil, 1), "accent", 1)
    f.logoArc:SetTexture(K.TEX .. "logo-small-arc", nil, nil, "TRILINEAR")
    f.logoArc:SetAllPoints(f.logo)
    f.title = BG.T(head, BG.TITLE, "white", "LEFT", true)
    f.title:SetPoint("LEFT", f.logo, "RIGHT", 7, 0)
    local last
    local function button(glyph, tip, fn)
        local b = BG.IconButton(head, glyph, tip, fn)
        if last then b:SetPoint("RIGHT", last, "LEFT", 0, 0) else b:SetPoint("RIGHT", -2, 0) end
        last = b
        return b
    end
    if o.close then
        f.close = button("close-cross", o.closeTip or "Close", o.close)
        f.close.glyph:SetSize(13, 13)
    end
    if o.fold then f.fold = button("icon-chevron-down", o.foldTip, o.fold) end
    if o.cog then f.cog = button("icon-gear", o.cogTip or "Settings", o.cog) end
    head.last = last
    f:SetMovable(true)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function()
        if o.canDrag and not o.canDrag() then return end
        if Addon.Movers and Addon.Movers.IsActive() then return end
        f.dragging, f.dragged = true, true
        f:StartMoving()
    end)
    head:SetScript("OnDragStop", function()
        if not f.dragging then return end
        f.dragging = nil
        f:StopMovingOrSizing()
        if f.SetUserPlaced then pcall(f.SetUserPlaced, f, false) end
        if o.dropped then o.dropped(f) elseif o.which and BG.Dragged then BG.Dragged(o.which, f) end
    end)
    head:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and not f.dragged and o.fold and o.headFolds ~= false then o.fold(f.fold) end
        f.dragged = nil
    end)
    return head
end
---------------------------------------------------------------- battleground marks
-- Each battleground's Mark of Honor, for its icon: the game's own picture when it gives one.
local MARKS = { WSG = 20558, AB = 20559, AV = 20560, DS = 274895 }
local MARK_ART = { WSG = "Interface\\Icons\\INV_Misc_Rune_07", AB = "Interface\\Icons\\INV_Jewelry_Amulet_07",
    AV = "Interface\\Icons\\INV_Jewelry_Necklace_21" }
local markCache = {}
function BG.KeyFor(name)
    if type(name) ~= "string" or not BG.Plain(name) then return nil end
    local low = name:lower()
    for _, key in ipairs(BG.Order or {}) do
        local d = BG.Defs[key]
        for _, word in ipairs(d and d.match or {}) do
            if low:find(word, 1, true) then return key end
        end
    end
end
function BG.MarkIcon(key)
    if not key then return nil end
    if markCache[key] then return markCache[key] end
    local id, icon = MARKS[key], nil
    if id then
        if C_Item and C_Item.GetItemIconByID then icon = BG.Ask(C_Item.GetItemIconByID, id) end
        if not icon and GetItemIcon then icon = BG.Ask(GetItemIcon, id) end
    end
    icon = icon or MARK_ART[key]
    if icon then markCache[key] = icon end
    return icon
end

---------------------------------------------------------------- the small cog menus
-- They open in the addon's shared menu. items: { head = "..." }, { text, on, fn, toggle = true }
-- (a switch: its dot always shows, dim when off), { text, on, fn } (a choice: dot only when picked)
-- or { text, fn, action = true } (a plain button). Entries left out (nil) are skipped.
BG.TONE = { 1.0, 0.58, 0.25 }
function BG.Menu(anchor, items, width)
    local Menu = Addon.OptionsMenu
    if not (Menu and Menu.Open) then return end
    Menu.Open(anchor, items, { width = width or 200, maxRows = 30, tone = BG.TONE, quiet = true, bare = true })
end

-- After a setting changes from a cog menu: lay out and paint everything again.
function BG.Apply()
    if BG.Hud and BG.Hud.chart then BG.Hud.chart.laid = nil end
    if BG.Redraw then BG.Redraw() end
    if BG.Place then BG.Place("hud") BG.Place("bars") BG.Place("queue") end
    if BG.Bars then BG.Bars.changed = true end
    if BG.Enemies then BG.Enemies.needSync = true end
    -- the settings page shows the change when it is next open
    local page = Addon.bgPage
    if page and page.bgGrid and page:IsShown() then page.bgGrid:Refresh() end
end
-- cog menu helpers: a switch, and one of a set of choices
function BG.Switch(text, key, after)
    local db = BG.Cfg()
    return { text = text, toggle = true, on = db[key] and true or false, fn = function()
        db[key] = not db[key]
        if after then after(db[key]) end
        BG.Apply()
    end }
end
function BG.Choice(text, key, value, after)
    local db = BG.Cfg()
    return { text = text, on = db[key] == value, fn = function()
        db[key] = value
        if after then after(value) end
        BG.Apply()
    end }
end
-- Hides one of the windows, and says where to bring it back.
function BG.HideItem(text, key, what)
    return { text = text, action = true, fn = function()
        BG.Cfg()[key] = false
        BG.Apply()
        Addon.Print(what .. " hidden. Turn it back on in /fc, Battlegrounds.")
    end }
end
function BG.SettingsItem()
    return { text = "All settings", action = true, fn = function()
        if FojjiCore and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("battlegrounds") end
    end }
end

-- how much of a window's width its heading leaves for the title, given what else stands in it
function BG.TitleRoom(width, buttons, extra) return width - 2 - 31 - 2 - (buttons or 0) * 20 - (extra or 0) - 6 end

---------------------------------------------------------------- settings
local DEFAULTS = {
    enabled = true,
    hud = true, map = true, mapSize = 200, scale = 1, backdrop = 0.92, artAlpha = 0.85, mapStyle = "dark",
    names = "auto", captureTimers = true, predict = true, teamDots = true, flagsOnMap = true,
    carriers = true, generals = true,
    bars = true, barWidth = 210, queueBar = true, enterBar = true, enterSound = true, spiritBar = true, flagBar = true, startBar = true, hideGameStart = true,
    enemies = true, enemyWidth = 150, enemyHealth = true, keepSeen = 5, clickTarget = true, enemySnap = true,
    history = true, historyKeep = 100, others = true,
    guildQueue = true, queueShare = true, queueSame = false, queueAlone = true, queueEstimate = true,
    queueSound = false, queueRows = 20,
}
BG.DEFAULTS = DEFAULTS

function BG.Store()
    FojjiCoreDB = FojjiCoreDB or {}
    local db = FojjiCoreDB.battlegrounds
    if type(db) ~= "table" then db = {} FojjiCoreDB.battlegrounds = db end
    if db ~= BG.db then
        for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
        for _, k in ipairs({ "pos", "learned", "log" }) do if type(db[k]) ~= "table" then db[k] = {} end end
        for _, k in ipairs({ "capture", "flagReset", "pace", "mapID" }) do
            if type(db.learned[k]) ~= "table" then db.learned[k] = {} end
        end
        -- the slimmer window: the size it used to start at comes down with it, and names turned off stay off
        if db.look ~= 2 then
            if db.mapSize == 250 then db.mapSize = DEFAULTS.mapSize end
            if db.labels == false then db.names = "off" end
            db.labels, db.look = nil, 2
        end
        -- the guild queue came out off; it is on now
        if not db.queueOn then db.guildQueue, db.queueOn = true, true end
        -- the switch for the battleground windows as a whole is gone: each window has its own
        if not db.windowsOn then db.enabled, db.others, db.windowsOn = true, true, true end
        -- twenty guildmates shown now, up from eight
        if not db.queueRows20 then
            if db.queueRows == 8 then db.queueRows = 20 end
            db.queueRows20 = true
        end
        BG.db = db
    end
    return db
end

---------------------------------------------------------------- settings per battleground
-- Each battleground can keep its own copy of these: its own map, enemy team and timer bar settings.
-- db.per[KEY] = { own = true, ...values }; anything it hasn't set comes from the shared settings.
BG.PER = {
    hud = true, map = true, mapSize = true, scale = true, backdrop = true, artAlpha = true, mapStyle = true,
    names = true, captureTimers = true, predict = true, teamDots = true, flagsOnMap = true, carriers = true,
    generals = true, bars = true, spiritBar = true, flagBar = true, startBar = true, hideGameStart = true, barWidth = true,
    enemies = true, enemyHealth = true, clickTarget = true, enemyWidth = true, keepSeen = true,
}
local PER = BG.PER
function BG.Own(key)
    local db = BG.Store()
    local p = type(db.per) == "table" and db.per[key]
    return type(p) == "table" and p.own and p or nil
end
-- Gives a battleground its own settings, starting from the shared ones; or hands it back to them.
function BG.SetOwn(key, on)
    local db = BG.Store()
    if type(db.per) ~= "table" then db.per = {} end
    if on then
        local p = type(db.per[key]) == "table" and db.per[key] or {}
        if not p.own then
            for k in pairs(PER) do if p[k] == nil then p[k] = db[k] end end
            p.own = true
        end
        db.per[key] = p
    else
        db.per[key] = nil
    end
end
-- read many times a second while a battleground is up, so finding a view builds no text
local views, editViews, SHARED = {}, {}, {}
local function view(key, edit)
    local cache = edit and editViews or views
    local v = cache[key or SHARED]
    if v then return v end
    v = setmetatable({}, {
        __index = function(_, k)
            local db = BG.Store()
            if key and PER[k] then
                local per = db.per
                local p = type(per) == "table" and per[key]
                if type(p) == "table" and p.own and p[k] ~= nil then return p[k] end
            end
            return db[k]
        end,
        __newindex = function(_, k, value)
            local db = BG.Store()
            if key and PER[k] then
                -- the settings page's battleground tab gives it its own settings on the first change
                if edit and not BG.Own(key) then BG.SetOwn(key, true) end
                local p = BG.Own(key)
                if p then p[k] = value return end
            end
            db[k] = value
        end,
    })
    cache[key or SHARED] = v
    return v
end
-- The battleground being played (or previewed), if any.
function BG.CurrentKey()
    local S = BG.state
    return S and S.def and not S.def.other and S.def.key or nil
end
-- The settings in force now: this battleground's own where it has them, the shared ones otherwise.
function BG.Cfg() return view(BG.CurrentKey(), false) end
-- For the settings page: one battleground's settings (nil: the shared ones); changes give it its own.
function BG.CfgFor(key) return key and view(key, true) or BG.Store() end

---------------------------------------------------------------- small helpers
-- Values the client marks as secret can be shown but never read: anything read here is checked first.
local function plain(v)
    if issecretvalue ~= nil and issecretvalue(v) == true then return false end
    return v ~= nil
end
BG.Plain = plain

-- Calls a game function that may be missing or may refuse; nil when it gave nothing readable.
local function answer(ok, a, ...)
    if not ok or not plain(a) then return nil end
    return a, ...
end
function BG.Ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    return answer(pcall(fn, ...))
end

function BG.Clock(seconds)
    seconds = math.max(0, math.floor((tonumber(seconds) or 0) + 0.5))
    return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

function BG.Lower(text)
    if type(text) ~= "string" or not plain(text) then return "" end
    return text:lower()
end

-- Names here can come with a realm ("Name-Realm") or a surname ("Name Surname"): the first part is the key.
-- A player by their whole name: Forever names are a first name and a surname, and many players share
-- a first name, so the first word alone would mix them up. Only a realm after a hyphen is dropped.
function BG.NameKey(name)
    if type(name) ~= "string" or not BG.Plain(name) then return nil end
    local whole = name:gsub("%-.*$", ""):gsub("%s+", " "):match("^%s*(.-)%s*$")
    return whole ~= "" and whole:lower() or nil
end

-- A unit's name as Forever gives it: the first name, and the surname apart. Both keys are handed
-- back; the surname one is nil when the surname can't be read.
function BG.UnitKeys(unit)
    local ok, name, surname = pcall(UnitName, unit)
    if not ok then return nil end
    local first = BG.NameKey(name)
    if not first then return nil end
    local sur = BG.NameKey(surname)
    if not sur then return nil, first end
    if first:sub(-#sur - 1) == " " .. sur then return first, first:match("^(%S+)") end
    return first .. " " .. sur, first
end

-- Whether a unit is the player a key names. The scoreboard may give names with or without the
-- surname, so a first name alone only stands in when the surname can't be read.
function BG.UnitIs(unit, key)
    if not key then return false end
    local whole, first = BG.UnitKeys(unit)
    if whole then return whole == key or (first == key) end
    if not first then return false end
    return key == first or key:sub(1, #first + 1) == first .. " "
end

-- The key in a list of players (keyed by name) that a unit shows, or nil.
function BG.UnitKeyIn(unit, list)
    if not list then return nil end
    local whole, first = BG.UnitKeys(unit)
    if whole then
        if list[whole] then return whole end
        if first and list[first] then return first end
        return nil
    end
    if not first then return nil end
    if list[first] then return first end
    local found
    for key in pairs(list) do
        if key:sub(1, #first + 1) == first .. " " then
            if found then return nil end
            found = key
        end
    end
    return found
end

-- The longest text that fits the room at this size, cut with an ellipsis when none of the choices does.
-- A name that has to be cut is asked for again every time its row is drawn (several times a second
-- in a match), so the cut is remembered for a couple of seconds.
local FIT_KEEP = 2
local fitKept, fitCount = {}, 0
local function cutToFit(K, text, first, size, room)
    local chars = {}
    for ch in (first or text):gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
    for n = #chars - 1, 1, -1 do
        local cut = table.concat(chars, "", 1, n) .. "."
        if K.TextWidth(cut, size) <= room then return cut end
    end
    return ""
end
function BG.Fit(text, size, room)
    local K = Addon.UIKit
    text = tostring(text or "")
    if text == "" or K.TextWidth(text, size) <= room then return text end
    local first = text:match("^([^%-%s]+)")
    if first and first ~= text and K.TextWidth(first, size) <= room then return first end
    if type(size) ~= "number" or type(room) ~= "number" or room ~= room then return cutToFit(K, text, first, size, room) end
    local now = GetTime()
    local bySize = fitKept[size]
    if not bySize then bySize = {} fitKept[size] = bySize end
    local byRoom = bySize[room]
    if not byRoom then byRoom = {} bySize[room] = byRoom end
    local hit = byRoom[text]
    if hit and hit.font == K.FONT and now >= hit.at and now - hit.at < FIT_KEEP then return hit.cut end
    local cut = cutToFit(K, text, first, size, room)
    if hit then
        hit.cut, hit.at, hit.font = cut, now, K.FONT
    else
        if fitCount >= 300 then wipe(fitKept) fitCount = 0 byRoom = nil end
        if byRoom then byRoom[text] = { cut = cut, at = now, font = K.FONT } fitCount = fitCount + 1 end
    end
    return cut
end

BG.A, BG.H = "A", "H"
function BG.Other(side) return side == "A" and "H" or (side == "H" and "A" or nil) end
function BG.SideName(side) return side == "A" and "Alliance" or (side == "H" and "Horde" or "Nobody") end
function BG.MySide()
    return BG.Ask(UnitFactionGroup, "player") == "Horde" and "H" or "A"
end

local SIDE_RGB = { A = { 0.30, 0.60, 1.00 }, H = { 0.93, 0.26, 0.22 }, N = { 0.62, 0.64, 0.68 }, C = { 1.00, 0.76, 0.28 }, X = { 0.36, 0.37, 0.40 } }
function BG.SideColor(side)
    local c = SIDE_RGB[side or "N"] or SIDE_RGB.N
    return c[1], c[2], c[3]
end
function BG.ClassColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.78, 0.80, 0.84
end

---------------------------------------------------------------- the battlegrounds
-- x, y: where an objective sits on the game's own map of the battleground (0-1), used until the client
-- reports its points of interest. poi: the texture index of the neutral base; the four after it are
-- Alliance attacking, Alliance held, Horde attacking, Horde held.
local function node(key, name, tag, kind, x, y, owner, poi, said)
    return { key = key, name = name, tag = tag, kind = kind, x = x / 100, y = y / 100, owner = owner, poi = poi, said = said }
end

BG.Defs = {
    AB = {
        key = "AB", name = "Arathi Basin", instance = 529, map = 1461, match = { "arathi" },
        style = "bases", aspect = 1.0, capture = 60, goal = 2000, team = 15, enemies = true, predict = true,
        pace = { [0] = 0, 10 / 12, 10 / 9, 10 / 6, 10 / 3, 30 },
        nodes = {
            node("stables", "Stables", "Stables", "base", 37.4, 29.3, nil, 36),
            node("mine", "Gold Mine", "Mine", "base", 57.5, 30.9, nil, 16, "mine"),
            node("smith", "Blacksmith", "Smith", "base", 46.2, 45.4, nil, 26),
            node("mill", "Lumber Mill", "Mill", "base", 40.4, 55.9, nil, 21),
            node("farm", "Farm", "Farm", "base", 56.2, 57.9, nil, 31),
        },
    },
    DS = {
        key = "DS", name = "Darkspear Islands", match = { "darkspear" },
        style = "bases", aspect = 0.8, capture = 60, goal = 2000, goalFromBar = true, team = 15, enemies = true, predict = true,
        flag = "one", flagReset = 20, flagResetSpan = 5,
        pace = { [0] = 0, 1, 1.5, 2, 10 },
        nodes = {
            node("cove", "Shipwreck Cove", "Cove", "base", 27, 36),
            node("tower", "Abandoned Tower", "Tower", "base", 74, 38),
            node("camp", "Camp", "Camp", "base", 28, 64),
            node("ruins", "Ruins", "Ruins", "base", 73, 63),
        },
        flagHome = { x = 0.50, y = 0.50, name = "Darkspear Flag" },
    },
    WSG = {
        key = "WSG", name = "Warsong Gulch", instance = 489, map = 1460, match = { "warsong" },
        style = "flags", aspect = 1.3, goal = 3, team = 10, enemies = true,
        flag = "two", flagReset = 12,
        view = { 0.20, 0.04, 0.80, 0.94 },
        nodes = {
            node("hold", "Silverwing Hold", "Silverwing", "home", 49.0, 13.5, "A"),
            node("lumber", "Warsong Lumber Mill", "Warsong", "home", 51.5, 85.5, "H"),
        },
    },
    AV = {
        key = "AV", name = "Alterac Valley", instance = 30, map = 1459, match = { "alterac" },
        style = "siege", aspect = 1.6, stretch = 1.7, capture = 300, team = 40, enemies = false,
        nodes = {
            node("irondeep", "Irondeep Mine", "Irondeep", "mine", 49.8, 10.3),
            node("dbnorth", "Dun Baldar North Bunker", "DB North", "tower", 45.3, 14.4, "A"),
            node("aid", "Stormpike Aid Station", "Aid", "gy", 42.5, 15.7, "A"),
            node("stormpike", "Stormpike Graveyard", "Stormpike", "gy", 49.3, 14.8, "A"),
            node("dbsouth", "Dun Baldar South Bunker", "DB South", "tower", 44.1, 18.7, "A"),
            node("icewing", "Icewing Bunker", "Icewing", "tower", 50.7, 31.0, "A"),
            node("shgy", "Stonehearth Graveyard", "SH GY", "gy", 51.8, 36.1, "A"),
            node("shbunker", "Stonehearth Bunker", "SH Bunker", "tower", 52.8, 44.1, "A"),
            node("snowfall", "Snowfall Graveyard", "Snowfall", "gy", 44.7, 45.6),
            node("ibtower", "Iceblood Tower", "IB Tower", "tower", 48.5, 58.3, "H"),
            node("ibgy", "Iceblood Graveyard", "IB GY", "gy", 51.6, 57.2, "H"),
            node("towerpoint", "Tower Point", "Tower Pt", "tower", 50.2, 65.3, "H"),
            node("coldtooth", "Coldtooth Mine", "Coldtooth", "mine", 46.7, 71.9),
            node("fwgy", "Frostwolf Graveyard", "FW GY", "gy", 49.3, 76.8, "H"),
            node("fwwest", "West Frostwolf Tower", "FW West", "tower", 48.3, 84.4, "H"),
            node("fweast", "East Frostwolf Tower", "FW East", "tower", 49.3, 84.5, "H"),
            node("hut", "Frostwolf Relief Hut", "Relief Hut", "gy", 49.3, 88.5, "H"),
        },
        generals = {
            { key = "vanndar", face = "Interface\\Icons\\INV_Misc_Head_Dwarf_01", name = "Vanndar", full = "Vanndar Stormpike", side = "A", npc = 11948 },
            { key = "balinda", face = "Interface\\Icons\\INV_Misc_Head_Human_02", name = "Balinda", full = "Captain Balinda Stonehearth", side = "A", npc = 11949 },
            { key = "drekthar", face = "Interface\\Icons\\INV_Misc_Head_Orc_01", name = "Drek'Thar", full = "Drek'Thar", side = "H", npc = 11946 },
            { key = "galvangar", face = "Interface\\Icons\\INV_Misc_Head_Orc_01", name = "Galvangar", full = "Captain Galvangar", side = "H", npc = 11947 },
        },
    },
}
BG.Order = { "AB", "DS", "WSG", "AV" }

-- A battleground this addon has no notes on still gets a map: its objectives are whatever the client reports.
function BG.OtherDef(name)
    return { key = "ZZ", name = name or "Battleground", style = "bases", aspect = 1.0, capture = 60, team = 15, enemies = true, nodes = {}, other = true }
end

-- What a point of interest's texture says about it.
local POI = {
    [1] = { neutral = true }, [2] = { owner = "H" }, [3] = { owner = "A" },
    [4] = { assault = "A" }, [8] = { neutral = true }, [13] = { owner = "H" }, [14] = { assault = "H" }, [15] = { owner = "A" },
    [9] = { assault = "A" }, [10] = { owner = "H" }, [11] = { owner = "A" }, [12] = { assault = "H" },
    [6] = { destroyed = true }, [55] = { destroyed = true },
}
for _, first in ipairs({ 16, 21, 26, 31, 36 }) do
    POI[first] = { neutral = true }
    POI[first + 1], POI[first + 2] = { assault = "A" }, { owner = "A" }
    POI[first + 3], POI[first + 4] = { assault = "H" }, { owner = "H" }
end
BG.POI = POI

-- Words the battleground's own announcements use, by what happened. Matched without case; the player
-- named in a line is found by looking for the names on the scoreboard, so no pattern has to capture one.
BG.Words = {
    pickup = { "picked up", "has taken the flag", "aufgenommen", "a été pris", "ha cogido", "несет флаг", "손에 넣었습니다", "拔起", "拔掉" },
    drop = { "dropped", "fallen gelassen", "a été lâché", "ha soltado", "ha dejado caer", "роняет", "сброшен", "떨어뜨렸습니다", "扔掉", "掉落" },
    back = { "returned to its base", "zurückgebracht", "renvoyé à la base", "ha devuelto", "возвращает на базу", "되찾았습니다", "还到了", "還到了" },
    capture = { "captured the", "has captured", "errungen", "a capturé", "ha capturado", "захватывает флаг", "쟁탈에 성공", "夺取了", "佔據了" },
    reset = { "placed at their bases", "has been reset", "flags are now" },
    assault = { "assaulted", "claims the", "under attack", "angegriffen", "a attaqué", "ha asaltado", "штурм" },
    taken = { "taken the", "taken control", "was taken by", "eingenommen", "s'est emparé", "ha tomado", "захватил" },
    defend = { "defended", "verteidigt", "a défendu", "ha defendido", "защитил" },
    burn = { "destroyed", "zerstört", "détruit", "destruid", "разрушен" },
    begun = { "has begun", "hat begonnen", "a commencé", "ha comenzado", "началась", "시작되었습니다", "开始了", "開始了" },
}
function BG.Says(low, kind)
    for _, w in ipairs(BG.Words[kind]) do
        if low:find(w, 1, true) then return true end
    end
    return false
end
