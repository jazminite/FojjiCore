local Addon = FojjiCoreNS
if not (Addon and Addon.GamesBase) then return end
local FDJ = Addon.GamesBase

local Games = {}
Addon.Games = Games
Games.Base = FDJ

local SOUND_KEYS = { "chessSounds", "drSounds", "jewelSounds", "starfallSounds", "siegeSounds" }
local soundObjs = {}
local function soundStore()
    FojjiCoreDB.gameSounds = FojjiCoreDB.gameSounds or {}
    return FojjiCoreDB.gameSounds
end
function Games.SoundsOn()
    local db = FojjiCoreDB or {}
    for _, k in ipairs(SOUND_KEYS) do if db[k] ~= false then return true end end
    for _, sound in pairs(soundObjs) do if sound.On() then return true end end
    return false
end
function Games.SetSounds(on)
    if not FojjiCoreDB then return end
    on = on and true or false
    for _, k in ipairs(SOUND_KEYS) do FojjiCoreDB[k] = on end
    FojjiCoreDB.gamesDefaultSound = on
    local st = soundStore()
    for k in pairs(st) do st[k] = on end
    for k in pairs(soundObjs) do st[k] = on end
end

-- One sound switch per game: local snd = Games.Sound("wyrm")
--   snd.On()            is this game's sound on (FojjiCoreDB.gameSounds[key] ~= false)
--   snd.Set(on)         turn it on or off (the header speaker button calls this)
--   snd.Play(what)      what = a SoundKit number, a file name in the Games media folder without ".ogg"
--                       ("sf-note3"), or a full path. Silent when the switch is off, or when snd.frame
--                       is set and that window isn't on screen. Returns true if something played.
local MEDIA = "Interface\\AddOns\\FojjiCore_Games\\media\\"
Games.Media = MEDIA
function Games.Sound(key, frame)
    local o = soundObjs[key]
    if o then
        if frame then o.frame = frame end
        return o
    end
    o = { key = key, frame = frame }
    soundObjs[key] = o
    function o.On()
        local db = FojjiCoreDB
        if not db then return true end
        if db.gameSounds and db.gameSounds[key] ~= nil then return db.gameSounds[key] ~= false end
        return db.gamesDefaultSound ~= false
    end
    function o.Set(on) if FojjiCoreDB then soundStore()[key] = on and true or false end end
    local last, lastAt
    function o.Play(what)
        if not what or not o.On() then return false end
        local f = o.frame
        if f and not (f.IsVisible and f:IsVisible()) then return false end
        local t = GetTime()
        if last == what and t >= lastAt and t - lastAt < 0.043 then return false end
        last, lastAt = what, t
        if type(what) == "number" then
            if PlaySound then pcall(PlaySound, what, "Master") end
        elseif PlaySoundFile then
            if not what:find("[\\/]") then what = MEDIA .. what .. ".ogg" end
            pcall(PlaySoundFile, what, "Master")
        end
        return true
    end
    return o
end
function Games.ShareOn() return not (FojjiCoreDB and FojjiCoreDB.gamesShare == false) end
function Games.CanShare() return Games.ShareOn() and not (IsInRaid and IsInRaid()) end

function Games.Name(n)
    if type(n) ~= "string" then return n end
    n = n:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%-[^%s]*$", "")
    return (n:gsub("^%s+", ""):gsub("%s+$", ""))
end
function Games.Fuller(a, b)
    if FDJ.CrossRealm then
        local function keep(n)
            if type(n) ~= "string" then return n end
            return FDJ.RealmName((n:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")))
        end
        a, b = keep(a), keep(b)
    else
        a, b = Games.Name(a), Games.Name(b)
    end
    if not a or a == "" then return b end
    if not b or b == "" then return a end
    return #b > #a and b or a
end
local keyCache, keyCount = {}, 0
function Games.Key(n)
    if type(n) ~= "string" or FDJ.Secret(n) then return nil end
    local k = keyCache[n]
    if k then return k end
    if FDJ.CrossRealm then
        local clean = n:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")
        k = (FDJ.RealmName(clean) or ""):lower()
    else
        k = Games.Name(n):gsub("%s+", " "):lower()
    end
    if k == "" then return nil end
    if keyCount > 400 then keyCache, keyCount = {}, 0 end
    keyCache[n], keyCount = k, keyCount + 1
    return k
end
local function firstOf(k) return k and k:match("^(%S+)") end
Games.First = firstOf
function Games.Same(a, b)
    local ka, kb = Games.Key(a), Games.Key(b)
    if not ka or not kb then return false end
    if ka == kb then return true end
    if FDJ.CrossRealm then
        local na, ra = ka:match("^([^%-]+)%-?(.*)$")
        local nb, rb = kb:match("^([^%-]+)%-?(.*)$")
        return na ~= nil and na == nb and (ra == "" or rb == "")
    end
    return (not ka:find(" ", 1, true) or not kb:find(" ", 1, true)) and firstOf(ka) == firstOf(kb)
end
function Games.Find(tbl, n)
    local k = Games.Key(n)
    if not k or not tbl then return nil, k end
    if tbl[k] ~= nil then return tbl[k], k end
    local f, hit, hitKey = firstOf(k), nil, nil
    if k:find(" ", 1, true) then
        if tbl[f] ~= nil then return tbl[f], f end
        return nil, k
    end
    for key, e in pairs(tbl) do
        if firstOf(key) == f then
            if hit then return nil, k end
            hit, hitKey = e, key
        end
    end
    return hit, hitKey or k
end
function Games.Slot(tbl, n)
    local k = Games.Key(n)
    if not k then return nil end
    if tbl[k] ~= nil then return k end
    local f = firstOf(k)
    if k:find(" ", 1, true) then
        if tbl[f] ~= nil then tbl[k], tbl[f] = tbl[f], nil end
        return k
    end
    local _, key = Games.Find(tbl, n)
    return key or k
end
function Games.Rekey(tbl, newer)
    if type(tbl) ~= "table" then return end
    local out = {}
    for k, e in pairs(tbl) do
        if type(e) == "table" and type(k) == "string" and not e.full then e.full = k end
        local nk = type(k) == "string" and Games.Key(type(e) == "table" and e.full or k) or k
        local was = out[nk]
        if not was or (newer and type(e) == "table" and newer(e, was)) then out[nk] = e end
    end
    for k in pairs(tbl) do tbl[k] = nil end
    for k, e in pairs(out) do tbl[k] = e end
end
function Games.Roster()
    local r = { full = {}, firsts = {} }
    if not (IsInGuild and IsInGuild() and GetGuildRosterInfo) then return r end
    for i = 1, (tonumber(GetNumGuildMembers and GetNumGuildMembers()) or 0) do
        local k = Games.Key((GetGuildRosterInfo(i)))
        if k then
            r.full[k] = true
            local f = firstOf(k)
            r.firsts[f] = (r.firsts[f] or 0) + 1
        end
    end
    return r
end
function Games.InRoster(r, n)
    local k = Games.Key(n)
    if not k then return false end
    if r.full[k] then return true end
    if not k:find(" ", 1, true) then return (r.firsts[k] or 0) >= 1 end
    return false
end

function Games.UnitFullName(unit)
    if FDJ.CrossRealm and UnitFullName then
        local n, r = UnitFullName(unit)
        if type(n) == "string" and not (FDJ.Secret and (FDJ.Secret(n) or FDJ.Secret(r))) then return FDJ.RealmName(n, r or "") end
    end
    return GetUnitName and GetUnitName(unit, true) or UnitName(unit)
end
function Games.Wire(n)
    if not n then return n end
    if FDJ.CrossRealm then return FDJ.RealmName(n:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), nil, true) end
    return Games.Name(n)
end

local UNITS = { "player", "target", "mouseover", "focus" }
for i = 1, 4 do UNITS[#UNITS + 1] = "party" .. i end
for i = 1, 40 do UNITS[#UNITS + 1] = "raid" .. i end
local hexCache, hexAt, rosterAt = {}, 0, -60
local function keyOf(n) return Games.Key(n) end
local function known()
    FojjiCoreDB.gameClasses = FojjiCoreDB.gameClasses or {}
    return FojjiCoreDB.gameClasses
end
function Games.LearnClass(name, class)
    local k = keyOf(name)
    if k and type(class) == "string" and not FDJ.Secret(class) and class ~= "" then known()[k] = class end
end
local function scanRoster()
    if GetTime() - rosterAt < 30 or not (IsInGuild and IsInGuild() and GetGuildRosterInfo) then return end
    rosterAt = GetTime()
    for i = 1, (GetNumGuildMembers and tonumber((GetNumGuildMembers())) or 0) do
        local n, _, _, _, _, _, _, _, _, _, class = GetGuildRosterInfo(i)
        if n then Games.LearnClass(n, class) end
    end
end
-- Lifts a colour that is too dark to read on our dark plates (the Classic shaman blue, say).
-- Returns r, g, b; colours already bright enough come back unchanged.
function Games.Readable(r, g, b, min)
    min = min or 0.50
    local lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    if lum >= min or lum >= 1 then return r, g, b end
    local t = (min - lum) / (1 - lum)
    return r + (1 - r) * t, g + (1 - g) * t, b + (1 - b) * t
end
-- Games.ClassHex(name) is the class colour as "rrggbb"; Games.ClassHex(name, true) is the same
-- colour made readable on a dark background. Use the second form for any name on a game board.
local readCache = {}
function Games.ClassHex(name, readable)
    if not name then return "ffffff" end
    local now = GetTime()
    if now - hexAt > 5 then wipe(hexCache) wipe(readCache) hexAt = now end
    local cache = readable and readCache or hexCache
    local hit = cache[name]
    if hit then return hit end
    local class = Games.Find(known(), name)
    if not class and Games.Fighting() then return "ffffff" end
    if not class then
        local k = keyOf(name)
        for _, unit in ipairs(UNITS) do
            local player = UnitExists(unit) and UnitIsPlayer and UnitIsPlayer(unit)
            if not FDJ.Secret(player) and player and Games.Same(GetUnitName(unit, true), k) then
                local _, c = UnitClass(unit)
                Games.LearnClass(name, c)
                class = Games.Find(known(), name)
                break
            end
        end
        if not class then
            scanRoster()
            class = Games.Find(known(), name)
        end
    end
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local hex = "ffffff"
    if type(c) == "table" and c.r then
        local r, g, b = c.r, c.g, c.b
        if readable then r, g, b = Games.Readable(r, g, b) end
        hex = ("%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
    end
    cache[name] = hex
    return hex
end

-- ---------------------------------------------------------------- days and dice
-- The same realm day for everyone, so daily puzzles match across players.
function Games.RealmNow()
    local now = (GetServerTime and GetServerTime()) or time()
    if GetGameTime then
        local h, m = GetGameTime()
        if type(h) == "number" and type(m) == "number" then
            local off = math.floor(((h * 3600 + m * 60) - (now % 86400)) / 900 + 0.5) * 900
            if off > 50400 then off = off - 86400 elseif off < -50400 then off = off + 86400 end
            return now + off
        end
    end
    return now
end
local EPOCH = 1792368000
-- Games.Today() is the day number (0, 1, 2 ...), Games.NextIn() the time to the next day as
-- "h:mm:ss" plus the seconds left, Games.Rng(seed) a repeatable dice: r() gives 0..1, r(a, b) a whole number a..b.
function Games.Today() return math.max(0, math.floor((Games.RealmNow() - EPOCH) / 86400)) end
-- the number players see: day 1 is WoW Forever's launch (4 November 2026), whatever epoch a game counts from
local LAUNCH = 1793750400
function Games.Number(day, epoch)
    return math.max(1, math.floor(((epoch or EPOCH) + (day or 0) * 86400 - LAUNCH) / 86400) + 1)
end
function Games.NextIn()
    local left = math.max(0, EPOCH + (Games.Today() + 1) * 86400 - Games.RealmNow())
    return ("%d:%02d:%02d"):format(math.floor(left / 3600), math.floor(left / 60) % 60, left % 60), left
end
function Games.Rng(seed)
    local s = math.floor(tonumber(seed) or 0) % 2147483646 + 1
    return function(a, b)
        s = s * 16807 % 2147483647
        local r = (s - 1) / 2147483646
        if a then return a + math.floor(r * (b - a + 1)) end
        return r
    end
end

function Games.Fighting()
    local locked = InCombatLockdown and InCombatLockdown()
    if FDJ.Secret(locked) or locked then return true end
    local fighting = UnitAffectingCombat and UnitAffectingCombat("player")
    return FDJ.Secret(fighting) or fighting or false
end
local afterCombat, combatDone = {}, CreateFrame("Frame")
combatDone:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local list = afterCombat
    afterCombat = {}
    for fn in pairs(list) do pcall(fn) end
end)
function Games.AfterCombat(fn)
    afterCombat[fn] = true
    combatDone:RegisterEvent("PLAYER_REGEN_ENABLED")
end

-- ---------------------------------------------------------------- settings shared by every game
function Games.CombatHideOn() return not (FojjiCoreDB and FojjiCoreDB.chessCombatHide == false) end
function Games.FlightOn() return not (FojjiCoreDB and FojjiCoreDB.chessFlight == false) end
function Games.CombatPauseOn() return not (FojjiCoreDB and FojjiCoreDB.gamesCombatPause == false) end

-- Game windows close when a fight starts (if "Hide games in combat" is on). The event is only
-- listened for while at least one watched window is on screen.
local watch, watched = CreateFrame("Frame"), {}
Games.onRewatch = {}
function Games.OtherGameBusy(except)
    for f in pairs(watched) do
        if f.gameKey and f.gameKey ~= except and (f:IsShown() or (f.gamesFought and Games.Fighting())) then return true end
    end
    if Games.Party and Games.Party.Active and Games.Party.Active() then return true end
    for id, entry in pairs(Games.registry) do
        if id ~= except then
            if entry.isOpen then
                local ok, open = pcall(entry.isOpen)
                if ok and open then return true end
            end
            if (entry.category == "party" or id == "chess") and entry.status then
                local ok, status = pcall(entry.status)
                if ok and status and (status.badge == "turn" or status.badge == "live") then return true end
            end
        end
    end
    return false
end

function Games.Rewatch()
    local any = false
    for f in pairs(watched) do if f:IsShown() then any = true break end end
    if any and Games.CombatHideOn() then watch:RegisterEvent("PLAYER_REGEN_DISABLED") else watch:UnregisterEvent("PLAYER_REGEN_DISABLED") end
    for _, fn in ipairs(Games.onRewatch) do pcall(fn) end
end
watch:SetScript("OnEvent", function()
    local closed
    for f in pairs(watched) do if f:IsShown() then f.gamesFought = true f:Hide() closed = true end end
    if closed then FDJ.Print("Game closed for the fight. Type |cffffd100/fc resume|r to go back to it.") end
end)

function Games.Watch(frame)
    if not frame or frame.gamesWatched then return end
    frame.gamesWatched = true
    watched[frame] = true
    frame:HookScript("OnShow", function(self) self.gamesFought = nil Games.Rewatch() end)
    frame:HookScript("OnHide", function(self)
        self.gamesHidAt = GetTime()
        if self.gameKey then Games.lastClosed = self end
        Games.Rewatch()
    end)
    Games.Rewatch()
end

-- The game closes every Escape-closable window the moment you lose control of your character:
-- taking a flight path, or being feared or stunned. Game windows caught by that come straight
-- back. One rare event, and nothing happens unless a game window was shut in that same instant.
local control = CreateFrame("Frame")
control:RegisterEvent("PLAYER_CONTROL_LOST")
control:SetScript("OnEvent", function()
    local at = GetTime()
    C_Timer.After(0, function()
        if Games.CombatHideOn() and InCombatLockdown and InCombatLockdown() then return end
        for f in pairs(watched) do
            if not f:IsShown() and f.gamesHidAt and math.abs(f.gamesHidAt - at) < 0.3 then f:Show() end
        end
    end)
end)
Games._control = control

-- A loading screen (a portal, a hearthstone, a dungeon door) shuts the game windows too. They come back
-- once you're in the world again, and group games don't count it as leaving (Games.InTransit).
local transit = CreateFrame("Frame")
local transitAt
transit:RegisterEvent("PLAYER_LEAVING_WORLD")
transit:RegisterEvent("LOADING_SCREEN_ENABLED")
transit:RegisterEvent("LOADING_SCREEN_DISABLED")
transit:RegisterEvent("PLAYER_ENTERING_WORLD")
transit:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LEAVING_WORLD" or event == "LOADING_SCREEN_ENABLED" then
        transitAt = transitAt or GetTime()
        return
    end
    local began = transitAt
    if not began then return end
    C_Timer.After(1, function()
        if transitAt ~= began then return end
        for f in pairs(watched) do
            if not f:IsShown() and f.gamesHidAt and f.gamesHidAt >= began - 0.5 then f:Show() end
        end
        transitAt = nil
    end)
end)
function Games.InTransit() return transitAt ~= nil end
-- for a window whose closing leaves a group game: waits a moment, so a loading screen
-- (which shuts it first and says so after) isn't taken for leaving
function Games.LeaveOnHide(f, leave)
    f.leavesGroupOnClose = true
    f:HookScript("OnHide", function()
        C_Timer.After(0.3, function()
            if f:IsShown() or Games.InTransit() then return end
            leave()
        end)
    end)
end
Games._transit = transit

-- ---------------------------------------------------------------- the list of games
-- Games.Register{ key = "wyrm", name = "Wyrm", category = "arcade" | "party" (shown as Multiplayer) | "classic" | "daily",
--     order = 20, desc = "One short line.", players = "1" | "2" | "2-6" | "1-6",
--     icon = "Interface\\Icons\\...", draw = function(tile, size) end, cover = "cover-wyrm",
--     open = function(arg) end, isOpen = function() end, slash = { "wyrm", "snake" },
--     status = function() return { stat = "Best 12,400", badge = "turn" | "new" | "done" | "live", badgeText = "Your turn" } end }
-- Only key, name and open are needed. status() is only called while the games menu or the Games settings
-- page is on screen, and once at login for a daily game whose reminder is on (see Games.Remind).
-- A module may register several entries (a daily twin, say). Registering a key again replaces it.
Games.Categories = {
    { key = "arcade", name = "Arcade", color = { 1.00, 0.58, 0.22 }, blurb = "Quick games of skill." },
    { key = "party", name = "Multiplayer", color = { 0.94, 0.32, 0.48 }, blurb = "Play with your group or guild." },
    { key = "classic", name = "Classic", color = { 0.90, 0.76, 0.42 }, blurb = "Board, card and puzzle games. No rush." },
    { key = "daily", name = "Daily", color = { 0.30, 0.84, 0.91 }, blurb = "A fresh challenge every day, the same for everyone." },
}
local catIndex = {}
for i, c in ipairs(Games.Categories) do catIndex[c.key] = i end
function Games.Category(key) return Games.Categories[catIndex[key] or 3] end

local registry, slashWords, sorted = {}, {}, nil
Games.registry = registry
Games.list = Games.list or {}

-- What we know about the games that still add themselves to Games.list the old way.
local LEGACY = {
    ["Chess"] = { key = "chess", category = "classic", order = 10, players = "1-2", slash = { "chess" },
        desc = "Play a friend, your guild, or the computer." },
    ["Deathroll"] = { key = "deathroll", category = "party", order = 10, players = "2-40", slash = { "deathroll", "dr", "gamble" },
        desc = "Take turns rolling lower. Whoever rolls a 1 loses." },
    ["Daily Word"] = { key = "word", category = "daily", order = 10, players = "1", slash = { "word", "wordle", "daily" },
        desc = "A new five-letter word every day." },
    ["Darkmoon Solitaire"] = { key = "solitaire", category = "classic", order = 20, players = "1", slash = { "solitaire", "sol", "cards" },
        desc = "Classic patience on the Faire's felt table." },
    ["Krillion"] = { key = "krillion", category = "daily", order = 20, players = "1", slash = { "krillion", "dive", "trivia" },
        desc = "Answer seven Warcraft questions. Rarer answers take you deeper.", cardDesc = "Seven questions. Rarer answers take you deeper." },
    ["High Low"] = { key = "hilo", category = "party", order = 11, players = "2-40", slash = { "hilo", "higher", "hl", "highlow" },
        desc = "Everyone rolls. Lowest pays highest the difference." },
    ["Goblin Minefield"] = { key = "mines", category = "classic", order = 30, players = "1", slash = { "mines", "minesweeper", "ms" },
        desc = "Clear the field without hitting a mine." },
    ["Starfall"] = { key = "starfall", category = "arcade", order = 20, players = "1", slash = { "starfall", "pegs", "peg" },
        desc = "Aim the falling star and light every orange peg." },
    ["Siegebreaker"] = { key = "siege", category = "arcade", order = 30, players = "1", slash = { "siege", "siegebreaker", "bricks", "breakout" },
        desc = "Break the walls with your paddle and ball." },
    ["Jewelcrafter"] = { key = "jewel", category = "arcade", order = 10, players = "1", slash = { "jewel", "jc", "gems" },
        desc = "Swap gems, set off chains and chase three stars." },
}

local function addWords(e)
    for _, w in ipairs(e.slash or {}) do
        w = tostring(w):lower()
        if not slashWords[w] or slashWords[w] == e.key or not registry[slashWords[w]] then slashWords[w] = e.key end
    end
end
function Games.Register(def)
    if type(def) ~= "table" or type(def.key) ~= "string" or type(def.open) ~= "function" then return nil end
    local was = registry[def.key]
    if was then for w, k in pairs(slashWords) do if k == def.key then slashWords[w] = nil end end end
    def.name = def.name or def.key
    def.category = catIndex[def.category] and def.category or "classic"
    def.order = tonumber(def.order) or 100
    def.players = def.players or "1"
    def.draw = def.draw or def.drawTile
    def.seq = was and was.seq or (Games.seq or 0) + 1
    Games.seq = math.max(Games.seq or 0, def.seq)
    registry[def.key] = def
    addWords(def)
    sorted = nil
    return def
end

-- entries added to Games.list the old way show up too, until their own files register properly
local adopted = 0
local function adopt()
    local list = Games.list
    if adopted == #list then return end
    adopted = #list
    local named = {}
    for _, e in pairs(registry) do if not e.legacy then named[e.name] = true end end
    for _, g in ipairs(list) do
        if type(g) == "table" and g.name and g.open and not g.adopted and not named[g.name] then
            g.adopted = true
            local hint = LEGACY[g.name] or {}
            local key = hint.key or g.name:lower():gsub("[^%w]", "")
            if not registry[key] then
                Games.Register({ key = key, name = g.name, category = hint.category, order = hint.order, desc = hint.desc,
                    players = hint.players, icon = g.icon, draw = g.draw, open = g.open, slash = hint.slash, legacy = true })
            end
        end
    end
end

function Games.Get(key)
    adopt()
    return key and registry[key] or nil
end
-- Games.Each() is every game, Games.Each("arcade") one category: a sorted array (don't change it).
local byCat = {}
function Games.Each(category)
    adopt()
    if not sorted then
        sorted = {}
        for _, e in pairs(registry) do sorted[#sorted + 1] = e end
        table.sort(sorted, function(a, b)
            local ca, cb = catIndex[a.category], catIndex[b.category]
            if ca ~= cb then return ca < cb end
            if a.order ~= b.order then return a.order < b.order end
            if a.name ~= b.name then return a.name < b.name end
            return a.seq < b.seq
        end)
        wipe(byCat)
    end
    if not category then return sorted end
    local list = byCat[category]
    if not list then
        list = {}
        for _, e in ipairs(sorted) do if e.category == category then list[#list + 1] = e end end
        byCat[category] = list
    end
    return list
end
-- Opens a game by key. arg is passed to its open(arg) (the rest of a slash command, say).
function Games.Open(key, arg)
    local e = Games.Get(key)
    if not e then return false end
    e.open(arg)
    return true
end
-- "My hub card changed" (a turn arrived, today's puzzle is done). Free when the games menu is closed.
Games.onNotify = {}
function Games.Notify(key)
    for _, fn in ipairs(Games.onNotify) do pcall(fn, key) end
end
function Games.HubStore()
    FojjiCoreDB.gamesHub = FojjiCoreDB.gamesHub or {}
    local h = FojjiCoreDB.gamesHub
    h.recent = h.recent or {}
    h.fav = h.fav or {}
    h.plays = h.plays or {}
    return h
end
-- Notes that a game was just played: it moves to the front of "Jump back in".
function Games.Played(key)
    if not (key and registry[key] and FojjiCoreDB) then return end
    local h = Games.HubStore()
    for i = #h.recent, 1, -1 do if h.recent[i] == key then table.remove(h.recent, i) end end
    table.insert(h.recent, 1, key)
    while #h.recent > 6 do table.remove(h.recent) end
    h.plays[key] = (h.plays[key] or 0) + 1
    Games.Notify(key)
end
-- Favourites, for anything outside the games menu that wants to show or change them (the settings
-- page). Games.onFav hears every change: fn(key, from), where from says who made it.
Games.onFav = {}
function Games.IsFav(key)
    return (key ~= nil and FojjiCoreDB ~= nil and Games.HubStore().fav[key] == true) or false
end
function Games.FavChanged(key, from)
    for _, fn in ipairs(Games.onFav) do pcall(fn, key, from) end
end
function Games.SetFav(key, on, from)
    if not (key and FojjiCoreDB) then return end
    Games.HubStore().fav[key] = on and true or nil
    Games.FavChanged(key, from)
end

-- ---------------------------------------------------------------- daily reminders
-- One optional chat line at login for the daily games you haven't played yet. Every game registered
-- with category = "daily" gets one, off until it's switched on in the Games settings. A game says
-- today's is done through its status() (badge = "done"). One check a few seconds after login; nothing
-- runs after that, and no status() is asked for unless a reminder is on.
--   Games.Remind.On(key) / .Set(key, on)     one game's reminder
--   Games.Remind.AllOn() / .SetAll(on)       every daily game at once
--   Games.Remind.Due()                       the games to remind about right now
local Remind = {}
Games.Remind = Remind
-- Daily Word and Krillion had their own settings before this; they keep them
local REMIND_OLD = { word = "wordRemind", krillion = "krillionRemind" }
function Remind.On(key)
    local db = FojjiCoreDB
    if not (db and key) then return false end
    local old = REMIND_OLD[key]
    if old then return db[old] == true end
    return type(db.gamesRemind) == "table" and db.gamesRemind[key] == true
end
function Remind.Set(key, on)
    local db = FojjiCoreDB
    if not (db and key) then return end
    local old = REMIND_OLD[key]
    if old then
        db[old] = on and true or false
        return
    end
    if type(db.gamesRemind) ~= "table" then db.gamesRemind = {} end
    db.gamesRemind[key] = on and true or nil
end
function Remind.AllOn()
    local list = Games.Each("daily")
    for _, e in ipairs(list) do if not Remind.On(e.key) then return false end end
    return #list > 0
end
function Remind.SetAll(on)
    for _, e in ipairs(Games.Each("daily")) do Remind.Set(e.key, on) end
end
function Remind.Any()
    for _, e in ipairs(Games.Each("daily")) do if Remind.On(e.key) then return true end end
    return false
end
local function askYes(fn)
    if not fn then return false end
    local ok, got = pcall(fn)
    return ok and got
end
function Remind.Done(e)
    local st = askYes(e and e.status)
    return type(st) == "table" and st.badge == "done"
end
function Remind.Due()
    local out = {}
    for _, e in ipairs(Games.Each("daily")) do
        if Remind.On(e.key) and not Remind.Done(e) and not askYes(e.isOpen) then out[#out + 1] = e end
    end
    return out
end
function Remind.Text(list)
    if #list == 1 then
        local e = list[1]
        local word = e.slash and e.slash[1]
        if not word then return Addon.Tr("Today's %s is ready."):format(e.name) end
        return Addon.Tr("Today's %s is ready. Type |cffffd100/fc %s|r to play."):format(e.name, word)
    end
    -- up to three are named; more than that is just a count
    if #list > 3 then return Addon.Tr("%d dailies are ready today. Type |cffffd100/fc games|r to play."):format(#list) end
    local names = {}
    for i, e in ipairs(list) do names[i] = e.name end
    return Addon.Tr("Today's dailies are ready: %s. Type |cffffd100/fc games|r to play."):format(table.concat(names, ", "))
end
function Remind.Check()
    local list = Remind.Due()
    if #list == 0 then return false end
    FDJ.Print(Remind.Text(list))
    return true
end
local remindAt = CreateFrame("Frame")
remindAt:RegisterEvent("PLAYER_ENTERING_WORLD")
remindAt:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    self:SetScript("OnEvent", nil)
    if not (FojjiCoreDB and Remind.Any()) then return end
    C_Timer.After(7, function() Remind.Check() end)
end)
Remind._frame = remindAt

function Games.HasSlash(word)
    if type(word) ~= "string" then return false end
    word = word:lower()
    if word == "games" or word == "names" or word == "join" or word == "challenges" or word == "resume" then return true end
    adopt()
    return slashWords[word] ~= nil
end

-- Every game window goes through here once: Games.Window(f) or Games.Window(f, "wyrm").
-- It remembers where the window was dragged to, closes it in combat (if that setting is on),
-- and with a key counts each showing as a play for the games menu.
Games.onOpen = {}
local gameFits = {}
local screen = CreateFrame("Frame")
screen:RegisterEvent("UI_SCALE_CHANGED")
screen:RegisterEvent("DISPLAY_SIZE_CHANGED")
screen:SetScript("OnEvent", function(self)
    if self.pending then return end
    self.pending = true
    C_Timer.After(0, function()
        self.pending = nil
        for win, fit in pairs(gameFits) do
            if win:IsShown() then fit() end
        end
    end)
end)
function Games.Window(f, key)
    local name = f and f.GetName and f:GetName()
    if not name or f.gamesWindow then return end
    f.gamesWindow = true
    f.gameKey = key
    local original = f.GetScale and f:GetScale() or 1
    local function fit()
        if not (UIParent and UIParent.GetWidth and f.SetScale and f.GetScale) then return end
        local w, h = f:GetWidth() or 0, f:GetHeight() or 0
        local x, y = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
        if w < 1 or h < 1 or x < 300 or y < 300 then return end
        local roof = f.nativeRoof or 0
        local scale = math.min(original, (x - 16) / w, (y - 16) / (h + 2 * roof))
        if math.abs((f:GetScale() or 1) - scale) > .00001 then f:SetScale(scale) end
        local left, top = f:GetLeft(), f:GetTop()
        if not left or not top then return end
        local sw, sh = x / scale, y / scale
        if left < 0 or top > sh - roof or top < h or left + w > sw then
            local cx = math.max(4, math.min(sw - w - 4, left))
            local cy = math.max(h + 4, math.min(sh - roof - 4, top))
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx, cy)
        end
    end
    gameFits[f] = fit
    if f.SetClampedToScreen then
        f:SetClampedToScreen(true)
        if f.SetClampRectInsets then f:SetClampRectInsets(0, 0, f.nativeRoof or 0, 0) end
    end
    f:HookScript("OnSizeChanged", fit)
    f:HookScript("OnShow", function()
        fit()
        if f.gameKey then Games.Played(f.gameKey) end
        for _, fn in ipairs(Games.onOpen) do pcall(fn) end
    end)
    local function saved()
        FojjiCoreDB.gameWindows = FojjiCoreDB.gameWindows or {}
        return FojjiCoreDB.gameWindows
    end
    local p = saved()[name]
    if p and p[1] then
        f:ClearAllPoints()
        f:SetPoint(p[1], UIParent, p[2] or p[1], p[3] or 0, p[4] or 0)
    end
    local moved = f.OnMoved
    f.OnMoved = function(self)
        if moved then moved(self) end
        local a, _, b, x, y = self:GetPoint(1)
        if a then saved()[name] = { a, b, x, y } end
    end
    Games.Watch(f)
end

function Games.Near(name)
    if not name then return false end
    if name == FDJ.PlayerName() then return true end
    if UnitInParty and UnitInParty(name) then return true end
    if UnitInRaid and UnitInRaid(name) then return true end
    return false
end

local RESUME_WITHIN = 60 * 60
-- /fc resume: opens every game you have running. That's two-player games still going (after a
-- reload or disconnect too), games that say they're in progress, and game windows the fight closed.
-- With none of those, the last game window you closed opens again where you left it.
function Games.Resume()
    if Games.CombatHideOn() and Games.Fighting() then
        FDJ.Print("You're in a fight: your games come back when it's over.")
        Games.AfterCombat(Games.Resume)
        return
    end
    local opened = 0
    if Games.Duel and Games.Duel.Resume then opened = Games.Duel.Resume() or 0 end
    adopt()
    for key, e in pairs(registry) do
        local open = e.isOpen and select(2, pcall(e.isOpen))
        if not open and e.status and e.open then
            local ok, st = pcall(e.status)
            if ok and type(st) == "table" and (st.badge == "live" or st.badge == "turn") and pcall(e.open) then opened = opened + 1 end
        end
    end
    for f in pairs(watched) do
        if f.gamesFought and not f:IsShown() then f:Show() opened = opened + 1 end
        f.gamesFought = nil
    end
    if opened > 0 then return end
    local f = Games.lastClosed
    if f and not f:IsShown() and f.gamesHidAt and GetTime() - f.gamesHidAt < RESUME_WITHIN then
        f:Show()
        return
    end
    FDJ.Print("No game to resume.")
end

function Games.PrintChallenge(text)
    local hint = Addon.Tr("Type %s and choose %s."):format("|cffffd100/fc challenges|r", Addon.Tr("Accept"))
    FDJ.Print(text .. " " .. hint, true)
end

local function showChallenges()
    if Games.Fighting() then
        Games.AfterCombat(showChallenges)
        FDJ.Print(Addon.Tr("Pending game challenges will open after combat."), true)
        return
    end
    local shown = Games.Duel and Games.Duel.ShowAsks(true)
    if Games.Deathroll and Games.Deathroll.ShowAsks(true) then shown = true end
    if Games.Chess and Games.Chess.ShowChallenge(true) then shown = true end
    if not shown then FDJ.Print(Addon.Tr("No pending game challenges."), true) end
end

-- /fc <word> [rest]. Returns true when the word belonged to a game.
function Games.Slash(cmd, rest)
    cmd = (cmd or ""):lower()
    local arg = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    if cmd == "games" then
        -- the small card; "/fc games all" opens the full menu
        if not Games.Hub then return false end
        if arg == "all" or arg == "menu" then Games.Hub.Toggle() else Games.Hub.ShowCard() end
        return true
    end
    if cmd == "chess" and Games.Chess and (arg == "bot" or arg == "computer" or arg == "ai" or arg == "practice") then
        local P = FojjiCoreDB and FojjiCoreDB.chess or {}
        Games.Chess.PlayComputer(P.botMins or 0, P.colour or "r", P.botInc or 0, P.boss)
        return true
    end
    if (cmd == "deathroll" or cmd == "dr" or cmd == "gamble") and Games.Deathroll and Games.Deathroll.Command and Games.Deathroll.Command(arg) then
        return true
    end
    if (cmd == "deathroll" or cmd == "dr") and Games.Deathroll and arg == "debug" then
        Games.Deathroll.debug = not Games.Deathroll.debug
        FDJ.Print("Deathroll debug " .. (Games.Deathroll.debug and "on: rolls are echoed in chat." or "off."))
        return true
    end
    if cmd == "resume" then
        Games.Resume()
        return true
    end
    if cmd == "challenges" then
        showChallenges()
        return true
    end
    if cmd == "join" and Games.Party then
        Games.Party.JoinLatest(arg)
        return true
    end
    if cmd == "names" then
        local function show(label, ...)
            local parts = {}
            for i = 1, select("#", ...) do parts[#parts + 1] = "[" .. tostring((select(i, ...))) .. "]" end
            FDJ.Print(label .. ": " .. table.concat(parts, " "))
        end
        show("UnitName", UnitName("player"))
        show("UnitFullName", UnitFullName and UnitFullName("player"))
        show("GetUnitName", GetUnitName and GetUnitName("player", true))
        show("Games uses", FDJ.PlayerName())
        if UnitExists("target") and UnitIsPlayer("target") then
            show("Target UnitName", UnitName("target"))
            show("Target UnitFullName", UnitFullName and UnitFullName("target"))
            show("Target GetUnitName", GetUnitName and GetUnitName("target", true))
        end
        if IsInGuild and IsInGuild() and GetGuildRosterInfo then
            local me = UnitName("player")
            for i = 1, (tonumber((GetNumGuildMembers())) or 0) do
                local n = GetGuildRosterInfo(i)
                if type(n) == "string" and n:find(me, 1, true) == 1 then show("Guild roster", n) end
            end
        end
        show("Last addon message from", FDJ.Comm and FDJ.Comm.lastSender)
        return true
    end
    adopt()
    local key = slashWords[cmd]
    if key and registry[key] then
        local raw = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
        registry[key].open(raw ~= "" and raw or nil, cmd)
        return true
    end
    return false
end

local function classHexOf(classFile)
    local set = type(CUSTOM_CLASS_COLORS) == "table" and CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = classFile and type(set) == "table" and set[classFile]
    if type(c) ~= "table" or not c.r then return "e6e8eb" end
    return ("%02x%02x%02x"):format(math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end
local function shown(full, hex)
    local name = Games.Name(full) or "?"
    local realm = FDJ.CrossRealm and type(full) == "string" and full:match("%-(.+)$")
    return "|cff" .. (hex or "e6e8eb") .. name .. "|r" .. (realm and ("  |cff8a8f98" .. realm .. "|r") or "")
end
local function fromUnit(list, seen, unit)
    if not (UnitExists(unit) and UnitIsPlayer(unit)) or UnitIsUnit(unit, "player") then return end
    local full = Games.UnitFullName(unit)
    local k = full and Games.Key(full)
    if not k or seen[k] then return end
    seen[k] = true
    local _, classFile = UnitClass(unit)
    list[#list + 1] = { name = full, hex = classHexOf(classFile), class = classFile, off = UnitIsConnected and not UnitIsConnected(unit) }
end
local SOURCES = {}
SOURCES.party = function()
    local list, seen = {}, {}
    for i = 1, 4 do fromUnit(list, seen, "party" .. i) end
    return list
end
SOURCES.raid = function()
    local list, seen = {}, {}
    if not (IsInRaid and IsInRaid()) then return list end
    local groups = {}
    for i = 1, 40 do
        local unit = "raid" .. i
        if UnitExists(unit) then
            local _, _, sub = GetRaidRosterInfo(i)
            sub = tonumber(sub) or 1
            groups[sub] = groups[sub] or {}
            fromUnit(groups[sub], seen, unit)
        end
    end
    for g = 1, 8 do
        if groups[g] and #groups[g] > 0 then
            list[#list + 1] = { title = "Group " .. g }
            for _, p in ipairs(groups[g]) do list[#list + 1] = p end
        end
    end
    return list
end
SOURCES.guild = function()
    local list = {}
    if not (IsInGuild and IsInGuild() and GetGuildRosterInfo) then return list end
    local mine = Games.Key(FDJ.PlayerName and FDJ.PlayerName() or UnitName("player"))
    for i = 1, (tonumber(GetNumGuildMembers and GetNumGuildMembers()) or 0) do
        local name, _, _, _, _, _, _, _, online, _, classFile = GetGuildRosterInfo(i)
        if type(name) == "string" and online and not (FDJ.Secret and FDJ.Secret(name)) then
            local full = FDJ.CrossRealm and FDJ.RealmName(name) or Games.Name(name)
            local sortKey = Games.Key(full)
            if sortKey and sortKey ~= mine then list[#list + 1] = { name = full, hex = classHexOf(classFile), class = classFile, sortKey = sortKey } end
        end
    end
    table.sort(list, function(a, b) return a.sortKey < b.sortKey end)
    return list
end

local function targetEntry()
    if not (UnitExists("target") and UnitIsPlayer("target")) then return end
    local list = {}
    fromUnit(list, {}, "target")
    return list[1]
end
function Games.PeopleMenu(anchor, onPick, picked, recent)
    local Kit = FDJ.Kit
    local items, seen = {}, {}
    local function add(p)
        if p.title or seen[p.name] then return end
        seen[p.name] = true
        local n = p.name
        local it = { text = shown(n, p.hex) .. (p.off and "  |cff6b6f76offline|r" or "") }
        if picked then
            it.keep, it.checked = true, picked(n) and true or false
            it.onClick = function() onPick(n) it.checked = picked(n) and true or false end
        else
            it.onClick = function() onPick(n) end
        end
        items[#items + 1] = it
    end
    local function group(title, people)
        local at = #items + 1
        for _, p in ipairs(people) do add(p) end
        if #items >= at then table.insert(items, at, { text = title, title = true }) end
    end
    local raid = IsInRaid and IsInRaid()
    local near, guild = raid and SOURCES.raid() or SOURCES.party(), SOURCES.guild()
    local target = targetEntry()
    if target then group("Target", { target }) end
    local online, before = {}, {}
    for _, list in ipairs({ near, guild }) do
        for _, p in ipairs(list) do if not p.title and not p.off then online[Games.Key(p.name) or p.name] = p end end
    end
    for _, n in ipairs(recent and recent() or {}) do
        local p = online[Games.Key(n) or n]
        if p and #before < 5 then before[#before + 1] = p end
    end
    group("Recent", before)
    group(raid and "Raid" or "Party", near)
    group("Guild", guild)
    if #items == 0 then items[1] = { text = "Nobody in your party or guild is online", disabled = true } end
    Kit.Menu(anchor, items, math.max(200, math.floor((anchor:GetWidth() or 0) + 0.5)))
end

function Games.NamePicker(box, onPick, picked, recent, controls)
    local Kit = controls or FDJ.Kit
    local size = math.min(26, math.floor(box:GetHeight() + 0.5) - 4)
    local b = Kit.IconButton(box, "fc:icon-chevron-down", size, nil, function()
        box:ClearFocus()
        Games.PeopleMenu(box, onPick, picked, recent)
    end)
    b:SetPoint("RIGHT", -3, 0)
    local left = box:GetTextInsets()
    box:SetTextInsets(left or 8, size + 6, 0, 0)
    box.hint:SetPoint("RIGHT", -(size + 6), 0)
    box.drop = b
    return b
end

function Games.NameBox(parent, width, height, hint, onSend, onPick, recent)
    local box = FDJ.Kit.Input(parent, width, height, hint or "Player name", nil, onSend)
    box:SetMaxLetters(64)
    Games.NamePicker(box, function(n)
        box:SetText(n or "")
        box:SetCursorPosition(0)
        if onPick then onPick(n) end
    end, nil, recent)
    return box
end

function Games.People()
    local list, seen = {}, {}
    local mine = Games.Key(FDJ.PlayerName and FDJ.PlayerName() or UnitName("player"))
    local function add(p)
        local k = not p.title and not p.off and Games.Key(p.name)
        if not k or k == mine or seen[k] then return end
        seen[k] = true
        list[#list + 1] = p
    end
    local target = targetEntry()
    if target then add(target) end
    for _, p in ipairs(IsInRaid and IsInRaid() and SOURCES.raid() or SOURCES.party()) do add(p) end
    for _, p in ipairs(SOURCES.guild()) do add(p) end
    return list
end

function Games.InviteRow(parent, L, width, label, controls)
    local Kit = controls or FDJ.Kit
    local row = CreateFrame("Frame", nil, parent)
    local box
    local function names()
        local out = {}
        for n in (box:GetText() or ""):gmatch("[^,]+") do
            n = n:gsub("^%s+", ""):gsub("%s+$", "")
            if n ~= "" then out[#out + 1] = n end
        end
        return out
    end
    local function has(n)
        for _, v in ipairs(names()) do if Games.Same(v, n) then return true end end
        return false
    end
    local function toggle(n)
        local out, gone = {}, false
        for _, v in ipairs(names()) do
            if Games.Same(v, n) then gone = true else out[#out + 1] = v end
        end
        if not gone then out[#out + 1] = n end
        box:SetText(table.concat(out, ", "))
        box:SetCursorPosition(0)
    end
    local function send()
        if FDJ.ChatLocked() then
            FDJ.Print("WoW has paused invites. Try again when chat is available.")
            return
        end
        local pending = {}
        for _, n in ipairs(names()) do
            if L:Invite(n) then pending[#pending + 1] = Games.Name(n) or n end
        end
        if #pending > 0 then
            FDJ.Print(("Inviting %s to %s."):format(table.concat(pending, ", "), label or L.label))
            box:SetText("")
        end
        box:ClearFocus()
    end
    local tight = width < 300
    local h = controls and controls.height or tight and 26 or 28
    local go = Kit.Button(row, "Invite", 84, h, send, L.kind ~= "SKP" and "primary" or nil)
    go:SetPoint("BOTTOMRIGHT")
    local ask
    if L.AskGuild then
        ask = Kit.Button(row, "Ask guild", 106, h, function()
            box:ClearFocus()
            L:AskGuild()
        end)
        ask:RegisterForClicks("LeftButtonUp")
        ask:SetPoint("RIGHT", go, "LEFT", -6, 0)
    end
    box = Kit.Input(row, tight and width or width - 90, h, "Player names", nil, send)
    box:SetMaxLetters(0)
    box:SetPoint("TOPLEFT")
    Games.NamePicker(box, toggle, has, nil, controls)
    row:SetSize(width, tight and 2 * h + 5 or h)
    local function fit()
        local offered = ask and Games.Party.CanAskGuild(L.kind)
        if ask then ask:SetShown(offered) end
        local invite = math.max(84, math.ceil(go.label:GetStringWidth()) + 14)
        if tight then
            if offered then
                for size = 13, 10, -1 do
                    Kit.SetFont(ask.label, size)
                    Kit.SetFont(go.label, size)
                    invite = math.ceil(go.label:GetStringWidth()) + 12
                    if invite + ask.label:GetStringWidth() + 18 <= width then break end
                end
                invite = math.max(invite, math.min(math.floor((width - 6) / 2), width - math.ceil(ask.label:GetStringWidth()) - 18))
                ask:SetWidth(width - invite - 6)
            end
            go:SetWidth(offered and invite or width)
        else
            go:SetWidth(invite)
            local guild = offered and math.max(106, math.ceil(ask.label:GetStringWidth()) + 16) or 0
            if ask then ask:SetWidth(math.max(1, guild)) end
            box:SetWidth(width - invite - 6 - (offered and guild + 6 or 0))
        end
    end
    row:SetScript("OnShow", fit)
    fit()
    row.box, row.go, row.ask = box, go, ask
    return row
end

-- A themed look for a game window: painted backdrop, tinted header with an accent rule,
-- and optional drifting particles. Particles only move while the window is on screen.
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local THEMES = {
    krillion = { path = MEDIA .. "dive-sea", accent = { 0.30, 0.86, 0.95 }, head = { 0.02, 0.09, 0.12 }, fx = "bubbles" },
    hilo = { bg = "games-bg-hilo", accent = { 1.00, 0.74, 0.32 }, head = { 0.10, 0.03, 0.08 }, fx = "motes" },
    word = { bg = "games-bg-word", accent = { 0.62, 0.58, 1.00 }, head = { 0.04, 0.04, 0.09 } },
    mines = { bg = "games-bg-mines", accent = { 1.00, 0.55, 0.22 }, head = { 0.10, 0.04, 0.02 } },
    deathroll = { bg = "games-bg-deathroll", accent = { 1.00, 0.36, 0.20 }, head = { 0.12, 0.02, 0.02 }, fx = "embers" },
    jewel = { bg = "games-bg-jewel", accent = { 0.70, 0.45, 1.00 }, head = { 0.06, 0.03, 0.10 }, fx = "motes" },
    starfall = { path = "Interface\\AddOns\\FojjiCore_Games\\media\\sf-bg", accent = { 0.50, 0.65, 1.00 }, head = { 0.03, 0.04, 0.12 }, fx = "motes" },
    siege = { path = "Interface\\AddOns\\FojjiCore_Games\\media\\sb-bg", accent = { 1.00, 0.55, 0.20 }, head = { 0.12, 0.05, 0.03 }, fx = "embers" },
    -- The newer games start with a soft colour wash. To use a painting instead, set
    -- Games.Themes.<key>.path = Games.Media .. "xx-bg" (or .bg for a file in the core UI folder) before Games.Dress.
    sudoku = { accent = { 0.49, 0.77, 1.00 }, head = { 0.04, 0.06, 0.11 } },
    wyrm = { accent = { 1.00, 0.48, 0.26 }, head = { 0.03, 0.09, 0.09 }, fx = "embers" },
    runestack = { accent = { 0.56, 0.72, 1.00 }, head = { 0.05, 0.05, 0.10 }, fx = "motes" },
    tables = { accent = { 1.00, 0.81, 0.39 }, head = { 0.09, 0.05, 0.03 } },
    broadside = { accent = { 0.36, 0.74, 0.95 }, head = { 0.02, 0.07, 0.12 }, fx = "bubbles" },
    gryphon = { accent = { 0.55, 0.82, 1.00 }, head = { 0.04, 0.08, 0.13 } },
    runner = { accent = { 0.56, 0.78, 1.00 }, head = { 0.05, 0.08, 0.14 }, fx = "motes" },
    hub = { accent = { 0.40, 0.70, 1.00 }, head = { 0.06, 0.07, 0.10 } },
}
Games.Themes = THEMES

-- Drifting particles, moved by the game client's own animations: no per-frame code at all.
-- Each speck is one texture with one animation group (rise, sway, fade in, fade out). When a speck
-- reaches the top its group ends, it is given a new place at the bottom and played again: one small
-- call every ten seconds or more per speck. Everything stops the moment the window is hidden.
local function particles(f, kind, accent)
    local layer = CreateFrame("Frame", nil, f)
    layer:SetPoint("TOPLEFT", 1, -39)
    layer:SetPoint("BOTTOMRIGHT", -1, 1)
    layer:SetFrameLevel(f:GetFrameLevel() + 1)
    if layer.SetClipsChildren then layer:SetClipsChildren(true) end
    local list, COUNT = {}, kind == "bubbles" and 12 or 10
    local function size()
        local w, h = layer:GetWidth() or 0, layer:GetHeight() or 0
        if w < 2 then w = math.max(2, (f:GetWidth() or 400) - 2) end
        if h < 2 then h = math.max(2, (f:GetHeight() or 440) - 40) end
        return w, h
    end
    local function launch(p, anywhere)
        local w, h = size()
        local x = math.random() * w
        local y = anywhere and math.random() * h * 0.85 or -10
        local s = kind == "bubbles" and (4 + math.random() * 9) or (3 + math.random() * 5)
        local speed = kind == "bubbles" and (14 + math.random() * 22) or kind == "embers" and (18 + math.random() * 26) or (5 + math.random() * 9)
        local alpha = kind == "bubbles" and (0.18 + math.random() * 0.25) or (0.25 + math.random() * 0.4)
        local rise = h + 12 - y
        local total = rise / speed
        local tIn, tOut = math.min(total * 0.25, 40 / speed), math.min(total * 0.35, 60 / speed)
        local tMid = math.max(0.05, total - tIn - tOut)
        local sway = (math.random() < 0.5 and -1 or 1) * (4 + math.random() * 8)
        p.t:SetSize(s, s)
        p.t:ClearAllPoints()
        p.t:SetPoint("CENTER", layer, "BOTTOMLEFT", x, y)
        p.t:SetAlpha(0)
        p.fadeIn:SetToAlpha(alpha)
        p.fadeIn:SetDuration(tIn)
        p.up1:SetOffset(sway * 0.5, speed * tIn)
        p.up1:SetDuration(tIn)
        p.up2:SetOffset(-sway, speed * tMid)
        p.up2:SetDuration(tMid)
        p.hold:SetFromAlpha(alpha)
        p.hold:SetToAlpha(alpha)
        p.hold:SetDuration(tMid)
        p.fadeOut:SetFromAlpha(alpha)
        p.fadeOut:SetDuration(tOut)
        p.up3:SetOffset(sway * 0.5, speed * tOut)
        p.up3:SetDuration(tOut)
        p.group:Play()
    end
    for i = 1, COUNT do
        local t = layer:CreateTexture(nil, "BACKGROUND", nil, 5)
        if kind == "bubbles" then
            t:SetTexture(f.dressed == "krillion" and MEDIA .. "dive-bubble" or UI .. "fx-bubble")
            t:SetVertexColor(0.75, 0.95, 1)
        else
            t:SetTexture(UI .. "glow-soft")
            t:SetBlendMode("ADD")
            t:SetVertexColor(accent[1], accent[2], accent[3])
        end
        t:SetAlpha(0)
        local p = { t = t }
        local g = t:CreateAnimationGroup()
        p.group = g
        p.fadeIn = g:CreateAnimation("Alpha")
        p.fadeIn:SetOrder(1)
        p.fadeIn:SetFromAlpha(0)
        p.up1 = g:CreateAnimation("Translation")
        p.up1:SetOrder(1)
        p.up2 = g:CreateAnimation("Translation")
        p.up2:SetOrder(2)
        p.hold = g:CreateAnimation("Alpha")
        p.hold:SetOrder(2)
        p.fadeOut = g:CreateAnimation("Alpha")
        p.fadeOut:SetOrder(3)
        p.fadeOut:SetToAlpha(0)
        p.up3 = g:CreateAnimation("Translation")
        p.up3:SetOrder(3)
        g:SetScript("OnFinished", function()
            if layer.running and layer:IsVisible() then launch(p) end
        end)
        list[i] = p
    end
    local function start()
        if layer.running or not Games.Motion() then return end
        layer.running = true
        for _, p in ipairs(list) do launch(p, true) end
    end
    local function stop()
        layer.running = false
        for _, p in ipairs(list) do
            if p.group:IsPlaying() then p.group:Stop() end
            p.t:SetAlpha(0)
        end
    end
    layer:SetScript("OnShow", start)
    layer:SetScript("OnHide", stop)
    layer._list, layer._start, layer._stop = list, start, stop
    if layer:IsVisible() then start() end
    return layer
end

-- Games.Dress(f, "wyrm") gives a window its game's look. Under the Classic look the title bar is the
-- game client's own, so only the backdrop and the accent rule are added there.
function Games.Dress(f, key)
    local th = THEMES[key]
    if not (f and th) or f.dressed then return end
    f.dressed = key
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    bg:SetPoint("TOPLEFT", 1, -39)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    if th.path or th.bg then
        bg:SetTexture(th.path or (UI .. th.bg))
        -- keep the painting's proportions: crop the long side
        local w, h = f:GetWidth(), f:GetHeight() - 40
        if w > 0 and h > 0 then
            if h > w then local c = (1 - w / h) / 2 bg:SetTexCoord(c, 1 - c, 0, 1)
            else local c = (1 - h / w) / 2 bg:SetTexCoord(0, 1, c, 1 - c) end
        end
    else
        -- no painting: a quiet wash from the theme colour down to near black
        local a, hd = th.accent, th.head
        bg:SetColorTexture(1, 1, 1, 1)
        if bg.SetGradient and CreateColor then
            pcall(bg.SetGradient, bg, "VERTICAL", CreateColor(hd[1] * 0.45, hd[2] * 0.45, hd[3] * 0.45, 1),
                CreateColor(hd[1] + a[1] * 0.10, hd[2] + a[2] * 0.10, hd[3] + a[3] * 0.10, 1))
        else
            bg:SetColorTexture(hd[1], hd[2], hd[3], 1)
        end
    end
    f.backdrop = bg
    if f.head then
        local classic = f.nativeChrome ~= nil
        if not classic then
            local tint = f.head:CreateTexture(nil, "BACKGROUND", nil, 3)
            tint:SetAllPoints()
            tint:SetColorTexture(th.head[1], th.head[2], th.head[3], 0.9)
        end
        local rule = f.head:CreateTexture(nil, "ARTWORK", nil, 2)
        rule:SetPoint("BOTTOMLEFT", 0, 0)
        rule:SetPoint("BOTTOMRIGHT", 0, 0)
        rule:SetHeight(2)
        rule:SetColorTexture(th.accent[1], th.accent[2], th.accent[3], 0.85)
        if rule.SetGradient and CreateColor then
            rule:SetColorTexture(1, 1, 1, 1)
            rule:SetGradient("HORIZONTAL", CreateColor(th.accent[1], th.accent[2], th.accent[3], 0.05), CreateColor(th.accent[1], th.accent[2], th.accent[3], 0.95))
        end
        if not classic then
            local glow = f.head:CreateTexture(nil, "ARTWORK", nil, 1)
            glow:SetTexture(UI .. "glow-soft")
            glow:SetBlendMode("ADD")
            glow:SetVertexColor(th.accent[1], th.accent[2], th.accent[3], 0.35)
            glow:SetPoint("LEFT", -30, 0)
            glow:SetSize(220, 70)
            if f.title and f.title.SetTone then f.title:SetTone({ th.accent[1] * 0.35 + 0.65, th.accent[2] * 0.35 + 0.65, th.accent[3] * 0.35 + 0.65 }) end
        end
    end
    if th.fx then
        f.fx = particles(f, th.fx, th.accent)
        Games.WatchMotion(f.fx)
    end
    return th
end

-- Game whispers are taken from the guild and the group, and also from your friends and anyone you've
-- played a two-player game or rated chess with, so the Recent list can challenge them.
local function isFriend(n)
    if not (C_FriendList and C_FriendList.GetFriendInfo) then return false end
    local ok, info = pcall(C_FriendList.GetFriendInfo, n)
    return ok and not FDJ.Secret(info) and info ~= nil
end
local function playedChess(n)
    local t = FojjiCoreDB and FojjiCoreDB.chessRatings
    local board = t and t.board
    if not board then return false end
    local k = Games.Key(n)
    if k and board[k] then return true end
    for _, e in pairs(board) do
        if type(e) == "table" and e.full and Games.Same(e.full, n) then return true end
    end
    return false
end
function FDJ.TrustAlso(sender, who)
    for _, n in ipairs({ sender, who }) do
        if type(n) == "string" and n ~= "" then
            if isFriend(n) or isFriend(Games.Name(n)) then return true end
            if Games.Duel and Games.Duel.Knows and Games.Duel.Knows(n) then return true end
            if playedChess(n) then return true end
        end
    end
    return false
end
