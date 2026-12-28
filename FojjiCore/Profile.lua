local _, Addon = ...

-- Profiles: named sets of your FojjiCore settings. Each character uses one of them.
-- A profile can also be one line of text, to keep or to give to a friend.
-- Only settings go in. Game saves and scores, price scans, guild data, logs, window positions
-- and aura settings stay with you.
local P = {}
Addon.Profile = P

-- a unit's whole name. On WoW Forever UnitName gives the first name and the surname apart
-- ("Fojji", "Meow"); elsewhere the second value is a realm, and only for players from another one
function Addon.FullName(unit)
    if not UnitName then return nil end
    local first, second = UnitName(unit or "player")
    if issecretvalue and (issecretvalue(first) or issecretvalue(second)) then return nil end
    if type(first) ~= "string" or first == "" then return nil end
    if type(second) == "string" and second ~= "" then
        local realm = GetRealmName and GetRealmName()
        local norm = GetNormalizedRealmName and GetNormalizedRealmName()
        local flat = second:gsub("%s", "")
        local isRealm = (type(realm) == "string" and realm ~= "" and flat == realm:gsub("%s", ""))
            or (type(norm) == "string" and norm ~= "" and flat == norm)
        if not isRealm then return first .. " " .. second end
    end
    return first
end

local HEAD = "FCP1:"

-- the settings tables taken whole, and the ones only partly
-- aura settings (packs, layout, fonts, scale, voices) are left out: they're set up per person
local WHOLE = { qol = true, tooltips = true, keys = true }
local SKIP = { profileUndo = true, profileLive = true, dbVersion = true, optionsRevision = true, lastTab = true, lookAsk = true, lookAsked = true,
    auraScale = true, scaleTarget = true, fontName = true, fontTarget = true, combatFontPath = true, disableTTS = true,
    chessBeaten = true, profLast = true, qolTab = true, popWin = true, _rev = true, newsSeen = true }
local function skipScalar(k)
    return SKIP[k] or k:find("Pos$") or k:find("Done$") or k:find("Backup$") or k:find("^anchor") or k:find("^tts")
end

-- inside the whole tables: what the game was set to before we changed it, saved chat and positions
-- belong to this computer, not to a profile
local function isState(k)
    return type(k) == "string" and (k == "chatHistory" or k:find("Was$") or k:find("Pos$") or k:find("Restore$")) and true or false
end

local function settingsOf(t)
    local out = {}
    for k, v in pairs(t) do if not isState(k) then out[k] = v end end
    return out
end

local function copy(v, depth)
    if type(v) ~= "table" then return v end
    if (depth or 0) > 30 then return nil end
    local out = {}
    for k, x in pairs(v) do
        local tk = type(k)
        if (tk == "string" or tk == "number") and type(x) ~= "function" and type(x) ~= "userdata" then
            out[k] = copy(x, (depth or 0) + 1)
        end
    end
    return out
end

local function gather()
    local db = FojjiCoreDB or {}
    local out = {}
    for k, v in pairs(db) do
        local t = type(v)
        if type(k) == "string" then
            if (t == "boolean" or t == "number" or t == "string") and not skipScalar(k) then
                out[k] = v
            elseif t == "table" and WHOLE[k] then
                out[k] = copy(settingsOf(v))
            end
        end
    end
    -- Dungeon Journal, Group XP, gold per hour and BiS settings, not your routes, pins or characters
    local dj = db.dungeonJournal
    if type(dj) == "table" then
        local part = {}
        for k, v in pairs(dj) do
            if type(k) == "string" and (k == "options" or k:find("Options$")) and type(v) == "table" then part[k] = copy(v) end
        end
        if next(part) then out.dungeonJournal = part end
    end
    -- Battlegrounds: the switches, not the match history or what it has learnt
    local bg = db.battlegrounds
    if type(bg) == "table" then
        local part = {}
        for k, v in pairs(bg) do
            local t = type(v)
            if type(k) == "string" and (t == "boolean" or t == "number" or t == "string") then part[k] = v end
        end
        if next(part) then out.battlegrounds = part end
    end
    -- which settings revision these were saved under, so an older profile is brought up to date
    if type(db.optionsRevision) == "number" then out._rev = db.optionsRevision end
    return out
end

-- ---------------------------------------------------------------- text form
local function write(v, buf)
    local t = type(v)
    if t == "string" then
        buf[#buf + 1] = "S" .. #v .. ":" .. v
    elseif t == "number" then
        buf[#buf + 1] = "N" .. string.format("%.17g", v) .. ";"
    elseif t == "boolean" then
        buf[#buf + 1] = v and "B1" or "B0"
    elseif t == "table" then
        buf[#buf + 1] = "T"
        for k, x in pairs(v) do
            local tk, tx = type(k), type(x)
            local finite = function(n) return type(n) ~= "number" or (n == n and n ~= math.huge and n ~= -math.huge) end
            if (tk == "string" or tk == "number") and (tx == "string" or tx == "number" or tx == "boolean" or tx == "table")
                and finite(k) and finite(x) then
                write(k, buf)
                write(x, buf)
            end
        end
        buf[#buf + 1] = "t"
    end
end

local function read(s, i, depth)
    if depth > 40 then return nil end
    local c = s:sub(i, i)
    if c == "S" then
        local len, at = s:match("^(%d+):()", i + 1)
        len = tonumber(len)
        if not len or at + len - 1 > #s then return nil end
        return s:sub(at, at + len - 1), at + len
    elseif c == "N" then
        local num, at = s:match("^([^;]+);()", i + 1)
        num = tonumber(num)
        if not num then return nil end
        return num, at
    elseif c == "B" then
        local b = s:sub(i + 1, i + 1)
        if b ~= "0" and b ~= "1" then return nil end
        return b == "1", i + 2
    elseif c == "T" then
        local out = {}
        i = i + 1
        while true do
            if i > #s then return nil end
            if s:sub(i, i) == "t" then return out, i + 1 end
            local k, x
            k, i = read(s, i, depth + 1)
            if k == nil or type(k) == "table" or type(k) == "boolean" then return nil end
            x, i = read(s, i, depth + 1)
            if x == nil then return nil end
            out[k] = x
        end
    end
    return nil
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64I = {}
for i = 1, 64 do B64I[B64:byte(i)] = i - 1 end

local function encode(s)
    local out = {}
    for i = 1, #s, 3 do
        local a, b, c = s:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1 = math.floor(n / 262144) % 64
        local c2 = math.floor(n / 4096) % 64
        local c3 = math.floor(n / 64) % 64
        local c4 = n % 64
        out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1)
            .. (b and B64:sub(c3 + 1, c3 + 1) or "=") .. (c and B64:sub(c4 + 1, c4 + 1) or "=")
    end
    return table.concat(out)
end

local function decode(s)
    s = s:gsub("[^%w%+/=]", "")
    if #s % 4 ~= 0 then return nil end
    local out = {}
    for i = 1, #s, 4 do
        local q = { s:byte(i, i + 3) }
        local v, pad = 0, 0
        for j = 1, 4 do
            local x = B64I[q[j]]
            if q[j] == 61 then x, pad = 0, pad + 1 elseif x == nil then return nil end
            v = v * 64 + x
        end
        local a, b, c = math.floor(v / 65536) % 256, math.floor(v / 256) % 256, v % 256
        if pad == 0 then out[#out + 1] = string.char(a, b, c)
        elseif pad == 1 then out[#out + 1] = string.char(a, b)
        else out[#out + 1] = string.char(a) end
    end
    return table.concat(out)
end

local function pack(data)
    local buf = {}
    write(data, buf)
    return HEAD .. encode(table.concat(buf))
end

local function unpackText(text)
    if type(text) ~= "string" then return nil, "That isn't a FojjiCore profile." end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text:sub(1, #HEAD) ~= HEAD then return nil, "That isn't a FojjiCore profile." end
    local raw = decode(text:sub(#HEAD + 1))
    if not raw then return nil, "That profile is damaged. Copy it again, all of it." end
    local ok, data, at = pcall(read, raw, 1, 0)
    if not ok or type(data) ~= "table" or at ~= #raw + 1 or type(data.db) ~= "table" then
        return nil, "That profile is damaged. Copy it again, all of it."
    end
    return data
end
P.Pack, P.Unpack = pack, unpackText

-- ---------------------------------------------------------------- named profiles
-- FojjiCoreDB.profiles[name] holds each profile's settings, FojjiCoreDB.profileLive names the one
-- the settings in use belong to, and FojjiCoreDB.profileChars["Name-Realm"] is each character's choice.
local SAY = "|cff66b3ffFojjiCore|r: "
local DEFAULT = "Default"

local function whoAmI()
    return Addon.FullName("player")
end

local function charKey()
    local realm = GetRealmName and GetRealmName()
    return (whoAmI() or "?") .. "-" .. (type(realm) == "string" and realm or "")
end

local function empty(t) for k in pairs(t) do t[k] = nil end end
local function isOptions(k, v) return type(k) == "string" and (k == "options" or k:find("Options$")) and type(v) == "table" end
local function isScalar(v) local t = type(v) return t == "boolean" or t == "number" or t == "string" end

-- take every profile setting out. Tables are emptied, not dropped, so whoever holds one keeps it
local function clear()
    local db = FojjiCoreDB
    for k, v in pairs(db) do
        if type(k) == "string" then
            if isScalar(v) then
                if not skipScalar(k) then db[k] = nil end
            elseif type(v) == "table" and WHOLE[k] then
                for kk in pairs(settingsOf(v)) do v[kk] = nil end
            end
        end
    end
    if type(db.dungeonJournal) == "table" then
        for k, v in pairs(db.dungeonJournal) do if isOptions(k, v) then empty(v) end end
    end
    if type(db.battlegrounds) == "table" then
        local bg = db.battlegrounds
        for k, v in pairs(bg) do if type(k) == "string" and isScalar(v) then bg[k] = nil end end
    end
end

local function fill(into, k, from)
    if type(into[k]) ~= "table" then into[k] = {} end
    local t = into[k]
    empty(t)
    for a, b in pairs(copy(from)) do t[a] = b end
end

local function apply(snap)
    FojjiCoreDB = FojjiCoreDB or {}
    local db = FojjiCoreDB
    -- saved under an older revision: the settings window's updates run again on the next load
    if type(snap._rev) == "number" and type(db.optionsRevision) == "number" and snap._rev < db.optionsRevision then
        db.optionsRevision = snap._rev
    end
    for k, v in pairs(snap) do
        if type(k) ~= "string" then
        elseif k == "dungeonJournal" then
            if type(v) == "table" then
                if type(db[k]) ~= "table" then db[k] = {} end
                for kk, vv in pairs(v) do if isOptions(kk, vv) then fill(db[k], kk, vv) end end
            end
        elseif k == "battlegrounds" then
            if type(v) == "table" then
                if type(db[k]) ~= "table" then db[k] = {} end
                for kk, vv in pairs(v) do if type(kk) == "string" and isScalar(vv) then db[k][kk] = vv end end
            end
        elseif WHOLE[k] then
            if type(v) == "table" then
                if type(db[k]) ~= "table" then db[k] = {} end
                for kk, vv in pairs(copy(settingsOf(v))) do db[k][kk] = vv end
            end
        elseif isScalar(v) and not skipScalar(k) then
            db[k] = v
        end
    end
end

local function reload()
    if C_UI and C_UI.Reload then C_UI.Reload() else ReloadUI() end
end

local function changed() if P.Changed then P.Changed() end end

-- sets the tables up; the first time, your settings as they are become "Default"
local function store()
    FojjiCoreDB = FojjiCoreDB or {}
    local db = FojjiCoreDB
    if type(db.profiles) ~= "table" or next(db.profiles) == nil then
        db.profiles = { [DEFAULT] = gather() }
        db.profileLive = DEFAULT
    end
    if type(db.profileChars) ~= "table" then db.profileChars = {} end
    if type(db.profileLive) ~= "string" or type(db.profiles[db.profileLive]) ~= "table" then
        db.profileLive = db.profiles[DEFAULT] and DEFAULT or next(db.profiles)
    end
    return db
end

-- the stored name that matches, whatever the capitals
local function find(name)
    if type(name) ~= "string" then return nil end
    local db = store()
    if db.profiles[name] then return name end
    local lower = name:lower()
    for k in pairs(db.profiles) do
        if type(k) == "string" and k:lower() == lower then return k end
    end
    return nil
end

local function tidy(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("[%c|]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or #name > 40 then return nil end
    return name
end

local function save()
    local db = store()
    db.profiles[db.profileLive] = gather()
end

-- makes a profile the one in use, there and then
local function activate(name)
    local db = store()
    name = find(name)
    if not name then return false end
    if name ~= db.profileLive then
        save()
        clear()
        apply(db.profiles[name])
        db.profileLive = name
    end
    if whoAmI() then db.profileChars[charKey()] = name end
    return true
end

function P.Active() return store().profileLive end
function P.Exists(name) return find(name) ~= nil end
function P.Save() save() end
P.Activate = activate

function P.List()
    local out = {}
    for k in pairs(store().profiles) do if type(k) == "string" then out[#out + 1] = k end end
    table.sort(out, function(a, b) return a:lower() < b:lower() end)
    return out
end

-- a name nobody has yet: "Imported", "Imported 2", ...
function P.FreeName(base)
    base = tidy(base) or "Profile"
    if not find(base) then return base end
    local n = 2
    while find(base .. " " .. n) do n = n + 1 end
    return base .. " " .. n
end

local function fresh(name)
    name = tidy(name)
    if not name then print(SAY .. Addon.Tr("that name won't do.")) return nil end
    if find(name) then print(SAY .. Addon.Tr("there's already a profile called %s."):format(find(name))) return nil end
    return name
end

-- a new profile starts from the settings you have now, and becomes yours
function P.New(name)
    name = fresh(name)
    if not name then return false end
    local db = store()
    save()
    db.profiles[name] = gather()
    db.profileLive = name
    if whoAmI() then db.profileChars[charKey()] = name end
    changed()
    return true
end

function P.Rename(old, new)
    old = find(old)
    if not old then return false end
    local name = tidy(new)
    if name and find(name) == old then
        if name == old then return true end
    else
        name = fresh(new)
        if not name then return false end
    end
    local db = store()
    db.profiles[name], db.profiles[old] = db.profiles[old], nil
    if db.profileLive == old then db.profileLive = name end
    for who, uses in pairs(db.profileChars) do if uses == old then db.profileChars[who] = name end end
    changed()
    return true
end

function P.Delete(name)
    name = find(name)
    local db = store()
    if not name or name == db.profileLive then return false end
    db.profiles[name] = nil
    for who, uses in pairs(db.profileChars) do if uses == name then db.profileChars[who] = nil end end
    changed()
    return true
end

function P.Switch(name)
    name = find(name)
    if not name then return false end
    if name == store().profileLive then return true end
    print(SAY .. Addon.Tr("switching to profile %s. Reloading to finish."):format(name))
    C_Timer.After(1, function() activate(name) reload() end)
    return true
end

-- another profile's settings over the one in use
function P.CopyFrom(name)
    name = find(name)
    local db = store()
    if not name or name == db.profileLive then return false end
    print(SAY .. Addon.Tr("copying profile %s. Reloading to finish."):format(name))
    C_Timer.After(1, function()
        if type(db.profiles[name]) ~= "table" then return end
        clear()
        apply(db.profiles[name])
        reload()
    end)
    return true
end

-- ---------------------------------------------------------------- export and import
function P.Export()
    return pack({ v = 1, version = FojjiCore_Version, from = whoAmI(), db = gather() })
end

-- the name an import would get: who it's from, or "Imported"
function P.ImportName(text)
    local data = unpackText(text)
    if not data then return nil end
    return P.FreeName(tidy(data.from) or "Imported")
end

-- adds the text as a new profile. Returns false and says why when it isn't one
function P.Import(text, name)
    local data, why = unpackText(text)
    if not data then
        print(SAY .. why)
        return false
    end
    if name == nil then name = P.FreeName(tidy(data.from) or "Imported") end
    name = fresh(name)
    if not name then return false end
    store().profiles[name] = data.db
    print(SAY .. Addon.Tr("profile %s added."):format(name))
    changed()
    return true, name
end

-- the boxes
function P.ShowExport()
    local K = Addon.UIKit
    if not (K and K.CopyBox) then return end
    K.CopyBox(Addon.Tr("Export %s"):format(P.Active()), P.Export(), nil, true)
end
function P.ShowImport()
    local K = Addon.UIKit
    if not (K and K.PasteBox and K.NameBox) then return end
    K.PasteBox("Import profile", nil, "Import", function(text)
        local name = P.ImportName(text)
        if not name then P.Import(text) return false end
        K.NameBox("Name the profile", name, "Import", function(typed) return P.Import(text, typed) end)
        return false
    end)
end

-- /fc profile [name], /fc export, /fc import
function P.Slash(word, rest)
    rest = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local low = rest:lower()
    if word == "export" or (word == "profile" and low == "export") then P.ShowExport() return true end
    if word == "import" or (word == "profile" and low == "import") then P.ShowImport() return true end
    if word ~= "profile" then return false end
    if rest == "" then
        print(SAY .. Addon.Tr("profile %s. You have: %s."):format(P.Active(), table.concat(P.List(), ", ")))
    elseif not P.Switch(rest) then
        print(SAY .. Addon.Tr("there's no profile called %s."):format(rest))
    end
    return true
end

-- at login this character's profile goes in before anything reads the settings;
-- on the way out the settings in use are written back to their profile
local watch = CreateFrame("Frame")
watch:RegisterEvent("ADDON_LOADED")
watch:RegisterEvent("PLAYER_LOGOUT")
watch:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_LOGOUT" then
        if type(FojjiCoreDB) == "table" and type(FojjiCoreDB.profiles) == "table" then save() end
        return
    end
    if name ~= "FojjiCore" then return end
    self:UnregisterEvent("ADDON_LOADED")
    local db = store()
    db.profileUndo = nil
    -- profiles saved before state was kept out of them
    for _, snap in pairs(db.profiles) do
        if type(snap) == "table" then
            for k in pairs(WHOLE) do
                local t = snap[k]
                if type(t) == "table" then for kk in pairs(t) do if isState(kk) then t[kk] = nil end end end
            end
        end
    end
    -- without the character's name there's no telling whose this is, so keep what's in use
    if not whoAmI() then return end
    -- characters were first filed under their first name alone
    local first = UnitName and UnitName("player")
    local realm = GetRealmName and GetRealmName()
    local old = type(first) == "string" and (first .. "-" .. (type(realm) == "string" and realm or "")) or nil
    local want = db.profileChars[charKey()] or (old and db.profileChars[old]) or DEFAULT
    if not find(want) then want = db.profileLive end
    activate(want)
end)
