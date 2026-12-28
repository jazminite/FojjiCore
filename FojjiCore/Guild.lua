local _, Addon = ...
if not Addon.IsForever then return end

-- Guild professions: everyone with FojjiCore tells the guild which professions they have and how
-- far along they are, and hands over a profession's recipes when somebody opens it.
--
-- Everything goes over the guild addon channel through FojjiCore.Messages, as four small topics:
--   GPH  1;<id>;<digest>                          "this is what I last shared" (no longer sent; still read from older versions)
--   GPS  1;<id>;F|P;<digest>;<old digest>;<recs>  professions: Full set, or Part (just this character)
--   GPQ  1;S;<id>,<id>...                         send your full set
--        1;R;<id>;<character>;<prof>;<have>;<sig> send that profession's recipes (unless I have <have>)
--        1;X;<prof>;<sig>;<id>.<have>[.<character>],...   the same, of several people at once (a guild scan)
--   GPR  1;<id>;<character>;<prof>;<hash>;<extra>;B<sig>|L;<data>   one profession's recipes
-- A record is <name>:<profs>:<age>. The name is empty for the sender, profs is 8 characters per
-- profession (code, skill, max skill, recipe hash) and age is how many hours old the reading is.
-- One more 8 character entry, code "C", carries the character's class.
--   GPM  1;<id>;F;<recs>                          soulbound materials held (see further down)
--
-- Nothing here grows with the size of the guild. A set is only sent when
-- somebody lacks it, the asking is shared between everyone listening (one asks, all hear the
-- answer) and the whole guild together asks for at most ASK_PER_MIN sets a minute. Nobody can
-- ask "everyone" for anything.
local G = { version = 1 }
Addon.Guild = G

local PROFS = {
    { code = "a", id = 171, name = "Alchemy", people = "alchemists", icon = 136240 },
    { code = "b", id = 164, name = "Blacksmithing", people = "blacksmiths", icon = 136241 },
    { code = "e", id = 333, name = "Enchanting", people = "enchanters", icon = 136244 },
    { code = "g", id = 202, name = "Engineering", people = "engineers", icon = 136243 },
    { code = "h", id = 182, name = "Herbalism", people = "herbalists", icon = 136246, gather = true },
    { code = "l", id = 165, name = "Leatherworking", people = "leatherworkers", icon = 133611 },
    { code = "m", id = 186, name = "Mining", people = "miners", icon = 136248 },
    { code = "s", id = 393, name = "Skinning", people = "skinners", icon = 134366, gather = true },
    { code = "t", id = 197, name = "Tailoring", people = "tailors", icon = 136249 },
    { code = "c", id = 185, name = "Cooking", people = "cooks", icon = 133971 },
    { code = "f", id = 129, name = "First Aid", people = "first aiders", icon = 135966 },
    { code = "i", id = 356, name = "Fishing", people = "anglers", icon = 136245, gather = true },
}
-- class tokens by the game's class number
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }
local classIndex = {}
for i, c in ipairs(CLASSES) do classIndex[c] = i end
local byCode, byID, byName = {}, {}, {}
for i, p in ipairs(PROFS) do
    p.order = i
    byCode[p.code], byID[p.id], byName[p.name:lower()] = p, p, p
end
G.PROFS, G.ByCode = PROFS, byCode

local VERSION = "1"
local MAX_ALTS = 12            -- other characters sent along with your own
local MAX_PROFS = 9            -- entries read from one record (professions, and the class)
local MAX_MEMBERS = 1500       -- characters kept per realm
local MAX_RECIPE_DATA = 1000   -- longest recipe list accepted, in characters
local ALT_DAYS = 180           -- a character of yours not played for this long is no longer sent
local GONE_DAYS = 14           -- how long someone who left the guild is kept (hidden) before being forgotten
local OLD_GUILD_DAYS = 60      -- a guild none of your characters has been in for this long is dropped
local HELLO_MIN, HELLO_SPREAD = 15, 30      -- the hello after login goes out somewhere in this window
local BEAT_MIN, BEAT_SPREAD = 40 * 60, 20 * 60  -- and again every 40-60 min, so people already online learn about you
local FULL_GAP = 60            -- seconds between two full sets from me
local PART_GAP = 120           -- seconds between two skill updates from me
local ASK_PER_MIN = 60         -- sets the whole guild asks for in a minute, counted from what is heard
local ASK_BITE = 8             -- sets I ask for in one go while others are asking too
local ASK_WANTED = 500         -- sets I can be waiting to ask for
local RECIPE_ASKS = 6          -- recipe lists I ask for in a minute
local RECIPE_QUEUE = 5         -- recipe lists waiting to be asked for after a search
local SHARE_GAP = 60           -- seconds between two "sharing on/off" announcements from me
local ASK_GAP = 60             -- seconds before the same person is asked for their set again
local RECIPE_GAP = 30          -- seconds before the same profession is asked for again
local RECIPE_REPLY_GAP = 20    -- seconds before I send the same profession again
local SCAN_GAP = 1800          -- seconds between two guild scans of one profession, mine or anyone's
local SCAN_TARGETS = 20        -- people asked in one guild scan
local MATS_GAP = 300           -- seconds between two "what I hold" messages from me
local MAX_MAT_KINDS = 24       -- materials read from one character
local MAT_DAYS = 45            -- a count not heard again for this long is forgotten
local RATE_WINDOW, RATE_MAX = 10, 40

local ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local VALUE = {}
for i = 1, 64 do VALUE[ALPHABET:sub(i, i)] = i - 1 end

local function enc(n, width)
    n = math.floor(tonumber(n) or 0)
    if n < 0 then n = 0 end
    local out = ""
    for _ = 1, width do
        local d = n % 64
        out = ALPHABET:sub(d + 1, d + 1) .. out
        n = (n - d) / 64
    end
    return out
end
local function dec(s)
    if type(s) ~= "string" or s == "" then return nil end
    local n = 0
    for i = 1, #s do
        local v = VALUE[s:sub(i, i)]
        if not v then return nil end
        n = n * 64 + v
    end
    return n
end
local function hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 1073741824 end
    return h
end
G.Enc, G.Dec, G.Hash, G.ALPHABET, G.VALUE = enc, dec, hash, ALPHABET, VALUE

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local function now() return (GetServerTime and GetServerTime()) or time() end
local function clock() return GetTime() end
-- guild sharing runs anywhere except in a raid: the messages are small and spread out, so the open
-- world, a dungeon and even a fight are fine, but a raid is left alone
local function calm()
    if IsInRaid and IsInRaid() then return false end
    if IsInInstance then
        local inside, kind = IsInInstance()
        if inside == true and kind == "raid" then return false end
    end
    return true
end
G.Calm = calm
local quiet = calm
G.Quiet = quiet

-- text from someone else: no colour codes, links, textures or control characters, and not too long
local function clean(s, max)
    if type(s) ~= "string" or secret(s) then return nil end
    if #s > 200 then return nil end
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|[HTAK][^|]*|[htak]", ""):gsub("|[rnhtakRN]", ""):gsub("|", ""):gsub("%c", "")
    s = s:gsub("^%s+", ""):gsub("%s+$", "")
    if s == "" or #s > (max or 48) or s:find("[;,:~]") then return nil end
    return s
end
G.Clean = clean

-- a name in its class colour (white when the class isn't known)
function G.ClassText(name, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c and class and C_ClassColor and C_ClassColor.GetClassColor then
        local ok, got = pcall(C_ClassColor.GetClassColor, class)
        if ok then c = got end
    end
    if type(c) == "table" then
        if type(c.colorStr) == "string" and #c.colorStr == 8 then return "|c" .. c.colorStr .. name .. "|r" end
        if type(c.r) == "number" and type(c.g) == "number" and type(c.b) == "number" then
            return ("|cff%02x%02x%02x"):format(math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5)) .. name .. "|r"
        end
    end
    return "|cffffffff" .. name .. "|r"
end
local function myClass()
    if not UnitClass then return nil end
    local _, token = UnitClass("player")
    if type(token) ~= "string" or secret(token) or not classIndex[token] then return nil end
    return token
end

local function DB()
    FojjiCoreDB = FojjiCoreDB or {}
    local db = FojjiCoreDB.guildProf
    if type(db) ~= "table" then db = { v = 1 } FojjiCoreDB.guildProf = db end
    if type(db.mine) ~= "table" then db.mine = {} end
    if type(db.realms) ~= "table" then db.realms = {} end
    return db
end

G.Settings = DB
function G.SharingOn() return DB().share ~= false end
function G.AltsOn() return DB().alts ~= false end

-- who I am
local function realmKey()
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(r) ~= "string" or r == "" or secret(r) then r = GetRealmName and GetRealmName() end
    if type(r) ~= "string" or secret(r) then return "" end
    return (r:gsub("[%s%-]", ""))
end
local function playerName()
    local n = UnitName("player")
    if type(n) ~= "string" or secret(n) then return nil end
    return n
end
local function fullName(name)
    if type(name) ~= "string" then return nil end
    if name:find("-", 1, true) then return name end
    return name .. "-" .. realmKey()
end
local function shortName(key) return (key:match("^([^%-]+)")) or key end
G.Short = shortName
local function myKey()
    local n = (Addon.FullName and Addon.FullName("player")) or playerName()
    return n and fullName(n) or nil
end
G.MyKey = myKey
local function guidParts()
    local guid = UnitGUID and UnitGUID("player")
    if type(guid) ~= "string" or secret(guid) then return nil end
    local server, tail = guid:match("^[^%-]+%-([^%-]+)%-([^%-]+)$")
    if not tail then tail = guid:match("([^%-]+)$") end
    return tail, server
end
local function myID()
    local tail, server = guidParts()
    local id = tail and ((server or "") .. tail):gsub("%W", "")
    if not id or id == "" then
        local k = myKey()
        return k and enc(hash(k), 5) or nil
    end
    return id:sub(-16)
end
G.MyID = myID
-- the key FojjiCore: Professions files a character's recipes under
local function charKey()
    local n = playerName()
    if not n then return nil end
    local base = n .. "-" .. ((GetRealmName and GetRealmName()) or "")
    local tail = guidParts()
    return tail and (base .. "-" .. tail) or base
end
local function inGuild() return IsInGuild and IsInGuild() and true or false end
local function guildName()
    if not inGuild() or not GetGuildInfo then return nil end
    local g = GetGuildInfo("player")
    if type(g) ~= "string" or g == "" or secret(g) then return nil end
    return g
end
G.InGuild, G.GuildName = inGuild, guildName

local listeners = {}
function G.OnChange(fn) listeners[#listeners + 1] = fn end
local firing
-- G.gen moves on whenever what the guild shared, or who is online, may have changed
-- (G.dataGen only for the first of those)
G.gen, G.dataGen = 0, 0
local function changed()
    G.gen, G.dataGen = G.gen + 1, G.dataGen + 1
    if firing and clock() - firing < 5 then return end
    firing = clock()
    C_Timer.After(0.3, function()
        firing = nil
        for _, fn in ipairs(listeners) do pcall(fn) end
    end)
end

-- one pending timer per key; out of town or in combat the job waits until you're resting again
local waiting = {}
local function later(key, delay, fn, gate)
    gate = gate or calm
    delay = math.max(0, delay)
    local w = waiting[key]
    -- (a timer that never came back is given up on after a while)
    if w and clock() < w.due + 60 then return end
    w = { due = clock() + delay, gate = gate }
    waiting[key] = w
    local function run()
        if waiting[key] ~= w then return end
        if not gate() then w.parked = run return end
        waiting[key] = nil
        fn()
    end
    C_Timer.After(delay, run)
end

-- parked jobs go again, a little apart, once you're back in a town or inn
local function wake()
    for _, w in pairs(waiting) do
        if w.parked and (w.gate or calm)() then
            local run = w.parked
            w.parked = nil
            w.due = clock()
            C_Timer.After(1 + math.random() * 6, run)
        end
    end
end

local function send(topic, payload, queue, gate)
    local M = FojjiCore and FojjiCore.Messages
    if not (M and M.Send) or not inGuild() or not (gate or calm)() then return false end
    return M.Send(topic, payload, "GUILD", nil, queue and { queue = true } or nil)
end

-- ---------------------------------------------------------------------------------------------
-- my own professions
-- ---------------------------------------------------------------------------------------------
local function learnName(db, name, prof)
    if name:lower() ~= prof.name:lower() then
        db.names = db.names or {}
        db.names[name:lower()] = prof.code
    end
end
local function readSkills()
    local db = DB()
    local out, read = {}, false
    if GetProfessions and GetProfessionInfo then
        local slots = { GetProfessions() }
        for i = 1, select("#", GetProfessions()) do
            local idx = slots[i]
            if idx then
                local name, _, rank, max, _, _, line = GetProfessionInfo(idx)
                if type(name) == "string" and not secret(name) and type(rank) == "number" and not secret(rank) then
                    local prof = (type(line) == "number" and byID[line]) or byName[name:lower()]
                    if prof then
                        out[prof.code] = { r = rank, m = type(max) == "number" and max or rank, n = name }
                        learnName(db, name, prof)
                    end
                end
            end
        end
        read = true
    end
    if GetNumSkillLines and GetSkillLineInfo then
        local hidden = false
        for i = 1, GetNumSkillLines() or 0 do
            local name, header, expanded, rank, _, _, max = GetSkillLineInfo(i)
            if header and expanded == false then hidden = true end
            if type(name) == "string" and not header and not secret(name) and type(rank) == "number" and not secret(rank) then
                local lower = name:lower()
                local prof = byName[lower] or (db.names and byCode[db.names[lower]])
                if prof and not out[prof.code] then
                    out[prof.code] = { r = rank, m = type(max) == "number" and max or rank, n = name }
                end
                read = true
            end
        end
        -- a folded section of the skill list hides what's under it: don't take "nothing" as the answer
        if hidden and not next(out) then return nil end
    end
    if not read then return nil end
    return out
end

local function snapshot()
    local key = charKey()
    local skills = readSkills()
    if not (key and skills) then return false end
    local db = DB()
    local me = db.mine[key]
    if type(me) ~= "table" then me = {} db.mine[key] = me end
    me.n, me.realm, me.p, me.t = (Addon.FullName and Addon.FullName("player")) or playerName(), realmKey(), skills, now()
    me.c = myClass() or me.c
    if inGuild() then me.g = guildName() or me.g else me.g = nil end
    return true
end

local function recipeHash(key, code, localName)
    local GR = Addon.GuildRecipes
    local info = GR and GR.Own and GR.Own(key, code, localName)
    return info and info.hash or "000"
end

-- the characters I share: this one first, then my others in the same guild
local ownKeys = {}
local function buildSet()
    local db, key = DB(), charKey()
    local me = key and db.mine[key]
    local set = { recs = {}, wire = {}, digest = "0", alts = "" }
    if not (me and type(me.p) == "table") then return set end
    local t = now()
    local function add(ck, c, name)
        local parts, p = {}, {}
        for _, prof in ipairs(PROFS) do
            local e = c.p[prof.code]
            if type(e) == "table" and type(e.r) == "number" then
                local max = math.min(4095, math.max(0, math.floor(e.m or e.r)))
                local rank = math.min(max, math.max(0, math.floor(e.r)))
                local h = recipeHash(ck, prof.code, e.n)
                parts[#parts + 1] = prof.code .. enc(rank, 2) .. enc(max, 2) .. h
                p[prof.code] = { r = rank, m = max, h = h }
            end
        end
        local age = math.min(4095, math.max(0, math.floor((t - (c.t or t)) / 3600)))
        -- the class rides along as one more entry, which a version that doesn't know it skips
        if classIndex[c.c] and #parts < 8 then parts[#parts + 1] = "C" .. enc(classIndex[c.c], 2) .. "00000" end
        local body = (name or "") .. ":" .. table.concat(parts)
        set.recs[#set.recs + 1] = { name = name, p = p, age = age, ck = ck, body = body, c = c.c }
        set.wire[#set.wire + 1] = body .. ":" .. enc(age, 2)
    end
    add(key, me, nil)
    local g = me.g
    if g and G.AltsOn() then
        local alts = {}
        for ck, c in pairs(db.mine) do
            if ck ~= key and type(c) == "table" and type(c.p) == "table" and next(c.p) and c.g == g and c.realm == me.realm
                and clean(c.n) and c.n ~= me.n and t - (c.t or 0) < ALT_DAYS * 86400 then
                alts[#alts + 1] = { ck, c }
            end
        end
        table.sort(alts, function(a, b) return a[2].n < b[2].n end)
        local seen = {}
        for i = 1, #alts do
            local ck, c = alts[i][1], alts[i][2]
            if #set.recs > MAX_ALTS then break end
            if not seen[c.n] then seen[c.n] = true add(ck, c, c.n) end
        end
    end
    local bodies = {}
    for i, r in ipairs(set.recs) do bodies[i] = r.body end
    set.digest = enc(hash(table.concat(bodies, ",")), 5)
    set.alts = table.concat(bodies, ",", 2)
    return set
end

-- ---------------------------------------------------------------------------------------------
-- what the guild has shared
-- ---------------------------------------------------------------------------------------------
-- saved per realm, then per guild, then by the character's full name
local nowhere = {}
local function bucket()
    local guild = guildName()
    if not guild then return wipe(nowhere) end
    local db = DB()
    local r = realmKey()
    if type(db.realms[r]) ~= "table" then db.realms[r] = {} end
    local realm = db.realms[r]
    if type(realm[guild]) ~= "table" then realm[guild] = {} end
    return realm[guild]
end
local function count(b)
    local n = 0
    for _ in pairs(b) do n = n + 1 end
    return n
end

-- puts one character's professions in the store. main: whose other character this is (nil for the sender)
local function applyRecord(b, key, rec, main, id, t)
    local m = b[key]
    local at = t - (rec.age or 0) * 3600
    if main and type(m) == "table" then
        -- a character that has spoken for itself is only taken as someone's other character if it
        -- named them as one of its own
        if not m.main and not (type(m.kin) == "table" and m.kin[main]) then return false end
        if m.main and m.main ~= main and (m.t or 0) >= at then return false end
        m.main, m.gone = main, nil
        -- and what it said itself stands unless this is newer
        if (m.t or 0) > at then return true end
    end
    if type(m) ~= "table" then
        if count(b) >= MAX_MEMBERS then return false end
        m = {}
        b[key] = m
    end
    local old = type(m.p) == "table" and m.p or {}
    local p = {}
    for code, e in pairs(rec.p) do
        local o = old[code]
        p[code] = { r = e.r, m = e.m, h = e.h }
        if type(o) == "table" and o.k then p[code].k, p[code].kh, p[code].kx, p[code].kt = o.k, o.kh, o.kx, o.kt end
    end
    m.p, m.t, m.gone, m.main = p, at, nil, main
    m.c = rec.c or m.c
    if not main then m.id, m.seen = id, t end
    return true
end

-- a whole set from one sender; their other characters that are no longer in it are dropped
local function applySet(senderKey, id, recs, full, digest, old)
    if not guildName() then return end
    local b, t = bucket(), now()
    local listed, kin = {}, nil
    local realm = senderKey:match("%-(.+)$") or realmKey()
    for _, rec in ipairs(recs) do
        if rec.name then
            local key = rec.name .. "-" .. realm
            if key ~= senderKey then
                listed[key] = true
                kin = kin or {}
                kin[key] = true
                applyRecord(b, key, rec, senderKey, nil, t)
            end
        else
            applyRecord(b, senderKey, rec, nil, id, t)
        end
    end
    local m = b[senderKey]
    if full then
        for key, other in pairs(b) do
            if type(other) == "table" and other.main == senderKey and not listed[key] then
                -- one that has spoken for itself stays, just no longer as theirs
                if other.id then other.main = nil else b[key] = nil end
            end
        end
        if m then
            if #recs == 0 then b[senderKey] = nil else m.digest, m.kin = digest, kin end
        end
    elseif m then
        if m.digest and m.digest == old then m.digest = digest else m.digest = nil end
    end
    changed()
end

local function parseRecord(text, first)
    local name, profs, age = text:match("^([^:]*):([^:]*):([^:]*)$")
    if not name then return nil end
    if name == "" then
        if not first then return nil end
        name = nil
    else
        if first then return nil end
        name = clean(name)
        if not name or name:find("-", 1, true) then return nil end
    end
    if #profs % 8 ~= 0 or #profs > MAX_PROFS * 8 then return nil end
    local hours = dec(age)
    if not hours or #age ~= 2 then return nil end
    local p, class = {}, nil
    for i = 1, #profs, 8 do
        local code = profs:sub(i, i)
        local prof = byCode[code]
        local rank, max, h = dec(profs:sub(i + 1, i + 2)), dec(profs:sub(i + 3, i + 4)), profs:sub(i + 5, i + 7)
        if not (rank and max) or not dec(h) then return nil end
        if code == "C" then
            class = CLASSES[rank]
        elseif prof and max <= 1000 then
            p[prof.code] = { r = math.min(rank, max), m = max, h = h }
        end
    end
    return { name = name, p = p, age = hours, c = class }
end

-- the guild list: who is in it and who is online
local roster = { by = {}, n = 0, at = -100, dirty = true }
function G.Roster()
    if not roster.dirty and clock() - roster.at < 60 then return roster end
    if clock() - roster.at < 2 then return roster end
    roster.dirty, roster.at = false, clock()
    local by, n = {}, 0
    if inGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, GetNumGuildMembers() or 0 do
            local name, rank, _, level, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
            if type(name) == "string" and not secret(name) and name ~= "" then
                by[fullName(name)] = { online = online and true or false, class = type(class) == "string" and class or nil,
                    level = type(level) == "number" and level or nil, rank = type(rank) == "string" and rank or nil }
                n = n + 1
            end
        end
    end
    roster.by, roster.n = by, n
    return roster
end
function G.RosterChanged() roster.dirty, roster.at = true, -100 G.gen = G.gen + 1 end
-- is this character on (or, failing that, its owner)? Read from the guild list as last loaded.
function G.Online(key, mainKey)
    local me = myKey()
    if key == me then return true, false end
    local r = G.Roster()
    local row = r.by[key]
    if row and row.online then return true, false end
    if mainKey then
        local owner = r.by[mainKey]
        if mainKey == me or (owner and owner.online) then return false, true end
    end
    return false, false
end
function G.RequestRoster()
    if not inGuild() then return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
    elseif GuildRoster then pcall(GuildRoster) end
end

-- people who left the guild are hidden straight away and forgotten after a while
function G.Prune()
    local guild, t = guildName(), now()
    if not guild then return 0 end
    local db, realm = DB(), realmKey()
    -- a guild none of my characters has been in for a while is dropped whole
    db.visit = type(db.visit) == "table" and db.visit or {}
    db.visit[realm .. "/" .. guild] = t
    for r, guilds in pairs(db.realms) do
        if type(guilds) ~= "table" then db.realms[r] = nil else
            for g in pairs(guilds) do
                if t - (tonumber(db.visit[r .. "/" .. g]) or 0) > OLD_GUILD_DAYS * 86400 then
                    guilds[g] = nil
                    db.visit[r .. "/" .. g] = nil
                end
            end
        end
    end
    if type(db.mats) == "table" then
        for k, chars in pairs(db.mats) do
            if type(chars) ~= "table" or t - (tonumber(db.visit[k]) or 0) > OLD_GUILD_DAYS * 86400 then
                db.mats[k] = nil
            else
                for ck, e in pairs(chars) do
                    if type(e) ~= "table" or t - (tonumber(e.t) or 0) > MAT_DAYS * 86400 then chars[ck] = nil end
                end
            end
        end
    end
    local r = G.Roster()
    if r.n == 0 then return 0 end
    local b, me, removed = bucket(), myKey(), 0
    for key, m in pairs(b) do
        if type(m) ~= "table" or type(m.p) ~= "table" then
            b[key] = nil
        elseif key ~= me and m.main ~= me then
            if r.by[key] then
                m.gone = nil
            else
                m.gone = m.gone or t
                if t - m.gone > GONE_DAYS * 86400 then b[key] = nil removed = removed + 1 end
            end
        end
    end
    if removed > 0 then changed() end
    return removed
end

-- WoW Forever stopped giving addons the realm's name, so what was saved under the old name was left
-- behind when everything moved to the empty one. Once after login:
--   * my guild's list under the other name joins the one in use (the newer record of each character
--     wins), then the old list, its visit stamp and its materials go. This is only done when one of
--     the two realm names is empty: two named realms are two realms, and are left to G.Prune's own
--     60 days. Characters no longer in the guild are then forgotten by G.Prune as usual.
--   * one of my characters filed twice (same name and same end of its GUID, under two realm names)
--     keeps one record: this character's own, else the one under the realm's name now, else the
--     newest. A character filed once is never touched.
local function rekey(key, realm)
    local name = type(key) == "string" and key:match("^(.*)%-[^%-]*$")
    return name and name ~= "" and (name .. "-" .. realm) or nil
end
function G.TidyRealms()
    local db, cur, guild = DB(), realmKey(), guildName()
    local moved, dropped = 0, 0
    if guild then
        local others = {}
        for r, guilds in pairs(db.realms) do
            if r ~= cur and (r == "" or cur == "") and type(guilds) == "table" and type(guilds[guild]) == "table" then others[#others + 1] = r end
        end
        if #others > 0 then
            local b = bucket()
            local held = count(b)
            for _, r in ipairs(others) do
                for key, m in pairs(db.realms[r][guild]) do
                    local nk = rekey(key, cur)
                    if nk and type(m) == "table" and type(m.p) == "table" then
                        local have = b[nk]
                        local newer = type(have) ~= "table" or (tonumber(have.t) or 0) < (tonumber(m.t) or 0)
                        if newer and (type(have) == "table" or held < MAX_MEMBERS) then
                            if type(have) ~= "table" then held = held + 1 end
                            if m.main then m.main = rekey(m.main, cur) end
                            if type(m.kin) == "table" then
                                local kin = {}
                                for k, v in pairs(m.kin) do kin[rekey(k, cur) or k] = v end
                                m.kin = kin
                            end
                            b[nk] = m
                            moved = moved + 1
                        end
                    end
                end
                db.realms[r][guild] = nil
                if not next(db.realms[r]) then db.realms[r] = nil end
                if type(db.visit) == "table" then db.visit[r .. "/" .. guild] = nil end
                if type(db.mats) == "table" then
                    local from, to = r .. "/" .. guild, cur .. "/" .. guild
                    if type(db.mats[to]) ~= "table" then db.mats[to] = db.mats[from] end
                    db.mats[from] = nil
                end
                dropped = dropped + 1
            end
        end
    end
    -- my own characters filed twice
    local mine, groups = charKey(), {}
    local realmNow = (GetRealmName and GetRealmName()) or ""
    if type(realmNow) ~= "string" or secret(realmNow) then realmNow = nil end
    for ck, c in pairs(db.mine) do
        local name, realm, tail
        if type(ck) == "string" then name, realm, tail = ck:match("^([^%-]+)%-(.*)%-([^%-]+)$") end
        if name and type(c) == "table" then
            local id = name .. "#" .. tail
            groups[id] = groups[id] or {}
            table.insert(groups[id], { key = ck, t = tonumber(c.t) or 0, now = realm == realmNow })
        end
    end
    for _, list in pairs(groups) do
        if #list > 1 then
            local keep = list[1]
            for i = 2, #list do
                local e = list[i]
                local better = (e.key == mine) or (keep.key ~= mine and ((e.now and not keep.now) or (e.now == keep.now and e.t > keep.t)))
                if better then keep = e end
            end
            for _, e in ipairs(list) do
                if e ~= keep then db.mine[e.key] = nil end
            end
        end
    end
    if moved > 0 or dropped > 0 then changed() end
    return moved, dropped
end

-- everyone to show: in my guild now, with at least one profession
function G.Members()
    local out = {}
    local guild, me = guildName(), myKey()
    if not guild then return out end
    local b, r = bucket(), G.Roster()
    local known = r.n > 0
    for key, m in pairs(b) do
        if type(m) == "table" and type(m.p) == "table" and next(m.p) then
            local mine = key == me or m.main == me
            local row, owner = r.by[key], m.main and r.by[m.main]
            -- the class as the guild list has it is remembered, so the name keeps its colour when the list isn't loaded
            if row and row.class and classIndex[row.class] and m.c ~= row.class and not mine then m.c = row.class end
            if mine or row or (not known and not m.gone) then
                local online = key == me or (row and row.online) or false
                out[#out + 1] = { key = key, name = shortName(key), main = m.main and shortName(m.main) or nil, mainKey = m.main,
                    online = online, via = (not online and m.main and (m.main == me or (owner and owner.online))) and true or false,
                    class = m.c or (row and row.class) or nil, level = row and row.level, p = m.p, t = m.t, mine = mine, me = key == me }
            end
        end
    end
    return out
end
function G.Member(key) return bucket()[key] end

function G.Ago(t)
    local s = now() - (tonumber(t) or 0)
    if not t or s < 0 then return "" end
    if s < 90 then return Addon.Tr("just now") end
    if s < 3600 then return Addon.Tr("%d min ago"):format(math.floor(s / 60)) end
    if s < 86400 then local h = math.floor(s / 3600) return Addon.Tr(h == 1 and "%d hour ago" or "%d hours ago"):format(h) end
    local d = math.floor(s / 86400)
    return Addon.Tr(d == 1 and "%d day ago" or "%d days ago"):format(d)
end

-- ---------------------------------------------------------------------------------------------
-- sending
-- ---------------------------------------------------------------------------------------------
local announced, announcedAlts      -- the digest (and other characters) the guild last heard from me
local helloDue = false              -- a hello is owed (login, a new guild, sharing turned on) but hasn't gone out
local lastFull, lastPart = -1000, -1000

local function applyOwn(set)
    local key = myKey()
    if not key or not guildName() then return end
    wipe(ownKeys)
    local realm = key:match("%-(.+)$") or realmKey()
    for _, r in ipairs(set.recs) do ownKeys[r.name and (r.name .. "-" .. realm) or key] = r.ck end
    applySet(key, myID(), set.recs, true, set.digest)
end

local function sendHello()
    if not (G.SharingOn() and inGuild()) then return end
    local id = myID()
    if not id then return end
    snapshot()
    local set = buildSet()
    -- skills not readable yet: the hello goes out once they are. Nothing to share: say nothing.
    if #set.recs == 0 then return end
    helloDue = false
    if #set.recs == 1 and not next(set.recs[1].p) and not announced then return end
    announced, announcedAlts = set.digest, set.alts
end
G._hello = function() sendHello() end
local function owed(delay)
    helloDue = true
    later("hello", delay, sendHello)
end

local function sendFull()
    local id = myID()
    if not (id and inGuild()) then return end
    lastFull = clock()
    if not G.SharingOn() then
        announced, announcedAlts = nil, nil
        send("GPS", VERSION .. ";" .. id .. ";F;0;;")
        return
    end
    local set = buildSet()
    if #set.recs == 0 then return end
    announced, announcedAlts = set.digest, set.alts
    send("GPS", VERSION .. ";" .. id .. ";F;" .. set.digest .. ";;" .. table.concat(set.wire, ","))
end
local function scheduleFull()
    later("full", math.max(0.5 + math.random() * 3.5, lastFull + FULL_GAP - clock() + math.random() * 3), sendFull)
end

local function sendPart()
    if not (G.SharingOn() and inGuild() and announced) then return end
    local id = myID()
    local set = buildSet()
    if not id or #set.recs == 0 or set.digest == announced then return end
    if set.alts ~= announcedAlts then scheduleFull() return end
    lastPart = clock()
    local old = announced
    announced = set.digest
    send("GPS", VERSION .. ";" .. id .. ";P;" .. set.digest .. ";" .. old .. ";" .. set.wire[1])
end

-- my skills or recipes may have changed: read them again and tell the guild if they did
local function refresh()
    if not snapshot() then return end
    local set = buildSet()
    applyOwn(set)
    if not (G.SharingOn() and inGuild()) then return end
    if not announced then
        if helloDue or next(set.recs[1].p) then owed(5) end
        return
    end
    if set.digest == announced then return end
    if set.alts ~= announcedAlts then scheduleFull() return end
    later("part", math.max(20, lastPart + PART_GAP - clock()), sendPart)
end
function G.Changed() later("snap", 4, refresh) end

-- Sharing switched on or off: the guild is told once things settle, and not more than once a minute
local lastShare, told = -1000, nil
local function tellSharing()
    local on = G.SharingOn()
    if told == on then return end
    told, lastShare = on, clock()
    if on then owed(1) else sendFull() end
    if G._matsAgain then G._matsAgain(on) end
end
function G.SetSharing(on)
    if told == nil then told = G.SharingOn() end
    if on then DB().share = nil else DB().share = false end
    later("share", math.max(1, lastShare + SHARE_GAP - clock()), tellSharing)
    changed()
end
function G.SetAlts(on)
    if on then DB().alts = nil else DB().alts = false end
    local set = buildSet()
    applyOwn(set)
    if G.SharingOn() and announced then scheduleFull() end
    if G._matsAgain then G._matsAgain() end
end

-- Asking people for their full set. Everyone who lacks a set wants to ask, so each waits a random
-- while that grows with how many are online, and whoever goes first asks for all of theirs at once;
-- the rest hear it and drop those names. The guild as a whole keeps to ASK_PER_MIN names a minute,
-- counted from every question heard, so a hundred fresh installs fill in no faster than one.
local wanted, wantedN, asked = {}, 0, {}
local heardAsks, myAsks = {}, {}
local function askedLately()
    local t, n = clock(), 0
    for i = #heardAsks, 1, -1 do
        local a = heardAsks[i]
        if t - a[1] > 60 then table.remove(heardAsks, i) else n = n + a[2] end
    end
    return n
end
local function noteAsks(n)
    heardAsks[#heardAsks + 1] = { clock(), n }
end
local function onlineCount()
    if not GetNumGuildMembers then return 0 end
    local _, online = GetNumGuildMembers()
    return type(online) == "number" and online or 0
end
local function askDelay()
    return 2 + math.random() * math.max(6, math.min(180, onlineCount() * 0.5))
end
-- one timer for the asking, which can be pushed back when somebody else asks first
local wantAt, wantArmed, othersAsked, loggedIn = nil, false, -1000, -1000
local flushWanted
local function wantTick()
    wantArmed = false
    if not wantAt then return end
    local wait = wantAt - clock()
    if wait > 0.05 then
        wantArmed = true
        C_Timer.After(wait, wantTick)
        return
    end
    wantAt = nil
    flushWanted()
end
local function armWant(delay)
    wantAt = clock() + delay
    if not wantArmed or (wantArmed ~= true and clock() - wantArmed > 400) then
        wantArmed = clock()
        C_Timer.After(delay, wantTick)
    end
end
flushWanted = function()
    if not next(wanted) then wantedN = 0 return end
    -- in a raid: keep them for when I'm out
    if not calm() then armWant(30) return end
    -- the first minute after login is for listening: only then is the count of what the guild has asked for a true one
    if clock() - loggedIn < 60 then armWant(60 - (clock() - loggedIn) + askDelay()) return end
    local left = ASK_PER_MIN - askedLately()
    if left <= 0 then armWant(15 + math.random() * 30) return end
    local t = clock()
    local pool = {}
    for id, since in pairs(wanted) do
        if t - since > 600 then
            -- waited too long (they may be gone again): their next hello will bring it up
            wanted[id] = nil
            wantedN = wantedN - 1
        else
            pool[#pool + 1] = id
        end
    end
    -- a small bite while others are asking too, so that between us we keep to the guild's limit;
    -- a random one, so that two of us asking at the same moment rarely ask for the same people
    local bite = math.min(left, (t - othersAsked < 60) and ASK_BITE or 28)
    local ids, size = {}, 0
    for k = 1, math.min(bite, #pool) do
        local pick = math.random(k, #pool)
        pool[k], pool[pick] = pool[pick], pool[k]
        local id = pool[k]
        if size + #id + 1 > 200 then break end
        ids[#ids + 1] = id
        size = size + #id + 1
    end
    if #ids > 0 then
        local payload = VERSION .. ";S;" .. table.concat(ids, ",")
        -- only marked as asked once it really went out
        if send("GPQ", payload, true) then
            for _, id in ipairs(ids) do wanted[id] = nil wantedN = wantedN - 1 asked[id] = clock() end
            noteAsks(#ids)
            for k, at in pairs(myAsks) do if clock() - at > 300 then myAsks[k] = nil end end
            myAsks[payload] = clock()
        else
            armWant(30)
            return
        end
    end
    if next(wanted) then armWant(askDelay()) else wantedN = 0 end
end
local function want(id)
    if asked[id] and clock() - asked[id] < ASK_GAP then return end
    if not wanted[id] then
        if wantedN >= ASK_WANTED then return end
        wantedN = wantedN + 1
        wanted[id] = clock()
    end
    if not wantAt then armWant(askDelay()) end
end
-- for the first minute after login, assume others are asking too
function G.JustLoggedIn() othersAsked, loggedIn = clock(), clock() end
-- somebody else asked just now: wait my turn again
local function othersAsking()
    othersAsked = clock()
    if wantAt then wantAt = clock() + askDelay() end
end
local function unwant(id)
    if wanted[id] then wanted[id] = nil wantedN = wantedN - 1 end
    asked[id] = clock()
end

local recipeAsked, recipeQueue, recipeQueued = {}, {}, {}
local recipeSent, recipeHeard = {}, {}
local function recipeTarget(key, code)
    local b = bucket()
    local m = b[key]
    local p = m and type(m.p) == "table" and m.p[code]
    if not p or not p.h or p.h == "000" then return nil end
    local owner = m.main and b[m.main] or m
    if type(owner) ~= "table" or not owner.id then return nil end
    return owner.id, m.main and shortName(key) or "", p
end
local function askNow(key, code)
    local GR = Addon.GuildRecipes
    if not (GR and GR.Sig) then return false end
    local id, char, p = recipeTarget(key, code)
    if not id or id == myID() then return false end
    local tag = key .. ":" .. code
    if recipeAsked[tag] and clock() - recipeAsked[tag] < RECIPE_GAP then return false end
    -- somebody else just asked for the same list: the answer comes to all of us
    local heard = recipeHeard[id .. ":" .. char .. ":" .. code]
    if heard and clock() - heard < RECIPE_GAP then recipeAsked[tag] = heard return false end
    -- a few a minute, however fast the clicking
    local t = clock()
    for i = #recipeSent, 1, -1 do if t - recipeSent[i] > 60 then table.remove(recipeSent, i) end end
    if #recipeSent >= RECIPE_ASKS then return false, "wait" end
    recipeSent[#recipeSent + 1] = t
    recipeAsked[tag] = t
    -- what I hold only counts if I can still read it
    local have = (p.k and GR.Decode(code, p.k)) and p.kh or "0"
    return send("GPQ", table.concat({ VERSION, "R", id, char, code, have, GR.Sig(code) or "0" }, ";"), true)
end
-- ask for one profession's recipes now (somebody opened it)
function G.AskRecipes(key, code)
    if not calm() then return false, "town" end
    return askNow(key, code)
end
local function pumpRecipes()
    local item = table.remove(recipeQueue, 1)
    if not item then return end
    recipeQueued[item[1] .. ":" .. item[2]] = nil
    local p = select(3, recipeTarget(item[1], item[2]))
    if p and p.kh ~= p.h then askNow(item[1], item[2]) end
    if #recipeQueue > 0 then later("recipes", 3, pumpRecipes) end
end
-- ask, one at a time, for the recipes of a few people online with this profession whose recipes I don't have
function G.AskStale(code)
    local n = 0
    for _, e in ipairs(G.Members()) do
        local p = e.p[code]
        local tag = e.key .. ":" .. code
        if p and not e.mine and (e.online or e.via) and p.h and p.h ~= "000" and p.kh ~= p.h and not recipeQueued[tag]
            and not (recipeAsked[tag] and clock() - recipeAsked[tag] < RECIPE_GAP) and #recipeQueue < RECIPE_QUEUE then
            recipeQueued[tag] = true
            recipeQueue[#recipeQueue + 1] = { e.key, code }
            n = n + 1
        end
    end
    if n > 0 then later("recipes", 0.5, pumpRecipes) end
    return n
end
function G.Asking(key, code)
    local tag = key .. ":" .. code
    return recipeQueued[tag] or (recipeAsked[tag] and clock() - recipeAsked[tag] < 12) or false
end

-- A guild scan: one message asking up to SCAN_TARGETS people with a profession, whose recipes I
-- lack or hold an old copy of, to send them. Each answers once to the guild, so everyone listening
-- gets them. One scan of a profession per SCAN_GAP for the whole guild: mine or anyone's I heard.
local scans = {}
local function scanDB()
    local db = DB()
    if type(db.scan) ~= "table" then db.scan = {} end
    return db.scan
end
local function scanTargets(code)
    local list = {}
    for _, e in ipairs(G.Members()) do
        local p = e.p[code]
        if p and not e.mine and (e.online or e.via) and p.h and p.h ~= "000" and p.kh ~= p.h then
            local id, char = recipeTarget(e.key, code)
            if id and id ~= myID() then list[#list + 1] = { key = e.key, id = id, char = char, p = p, t = e.t or 0, online = e.online } end
        end
    end
    -- those known to run a version that answers scans first, then the ones seen most lately, and
    -- those on this very character before those reached through another
    local M = FojjiCore and FojjiCore.Messages
    for _, e in ipairs(list) do
        e.new = M and M.HasVersion and M.HasVersion(shortName(e.key), "4.0.58") and true or false
    end
    table.sort(list, function(a, b)
        if a.new ~= b.new then return a.new end
        if a.online ~= b.online then return a.online end
        if a.t ~= b.t then return a.t > b.t end
        return a.key < b.key
    end)
    for i = #list, SCAN_TARGETS + 1, -1 do list[i] = nil end
    return list
end
-- can this profession be scanned now? ok, or why not ("noaddon", "guild", "town", "mine", "heard", "none")
-- with the seconds still to wait, and how many people a scan would ask
local targetCount = {}
function G.ScanState(code)
    local GR = Addon.GuildRecipes
    if not (GR and GR.Sig and byCode[code]) then return false, "noaddon", 0, 0 end
    if not guildName() then return false, "guild", 0, 0 end
    local db, t = scanDB(), now()
    local mine, heard = tonumber(db["m" .. code]) or 0, tonumber(db["h" .. code]) or 0
    if t - mine < SCAN_GAP and mine <= t then return false, "mine", SCAN_GAP - (t - mine), 0 end
    if t - heard < SCAN_GAP and heard <= t then return false, "heard", SCAN_GAP - (t - heard), 0 end
    if not calm() then return false, "town", 0, 0 end
    -- who could be asked: worked out at most every two seconds per profession (the list repaints often)
    local c = targetCount[code]
    if not c or c.gen ~= G.gen or t - c.t > 2 then
        c = { gen = G.gen, t = t, n = #scanTargets(code) }
        targetCount[code] = c
    end
    if c.n == 0 then return false, "none", 0, 0 end
    return true, nil, 0, c.n
end
function G.Scan(code)
    local ok, why, wait = G.ScanState(code)
    if not ok then return false, why, wait end
    local GR = Addon.GuildRecipes
    local targets = scanTargets(code)
    local parts, keys = {}, {}
    for i, e in ipairs(targets) do
        local have = (e.p.k and GR.Decode(code, e.p.k)) and e.p.kh or "0"
        parts[i] = e.id .. "." .. have .. (e.char ~= "" and ("." .. e.char) or "")
        keys[i] = e.key
        recipeAsked[e.key .. ":" .. code] = clock()
    end
    if not send("GPQ", table.concat({ VERSION, "X", code, GR.Sig(code) or "0", table.concat(parts, ",") }, ";"), true) then return false, "town", 0 end
    scanDB()["m" .. code] = now()
    scans[code] = { at = now(), clock = clock(), keys = keys }
    changed()
    return true, nil, 0, #targets
end
-- Scans every profession that can be scanned now, a few seconds apart; how many will go out.
function G.ScanAll()
    local n = 0
    for _, prof in ipairs(PROFS) do
        if G.ScanState(prof.code) then
            local code = prof.code
            later("scanall:" .. code, n * 5, function() G.Scan(code) end)
            n = n + 1
        end
    end
    return n
end
-- The first login on a new version (from 4.0.59 on) scans the whole guild once, a few minutes in,
-- when the guild list and everyone's hellos have had time to come in. Scans of a profession anyone
-- in the guild made lately are skipped as usual, so many people updating at once don't add up.
local FIRST_FROM = { 4, 0, 59 }
local function versionParts(v)
    local a, b, c = tostring(v or ""):match("^(%d+)%.(%d+)%.(%d+)")
    return a and { tonumber(a), tonumber(b), tonumber(c) } or nil
end
local function atLeast(v, w)
    for i = 1, 3 do if v[i] ~= w[i] then return v[i] > w[i] end end
    return true
end
function G.FirstScan()
    local ver = FojjiCore_Version
    local parts = versionParts(ver)
    if not (parts and atLeast(parts, FIRST_FROM)) then return false end
    local db = DB()
    if db.scannedFor == ver then return false end
    C_Timer.After(150 + math.random() * 90, function()
        if db.scannedFor == ver or not guildName() or not calm() then return end
        db.scannedFor = ver
        G.ScanAll()
    end)
    return true
end

-- whether a full scan would ask anyone, and how many professions it covers
function G.ScanAllState()
    local n, people = 0, 0
    for _, prof in ipairs(PROFS) do
        local ok, _, _, k = G.ScanState(prof.code)
        if ok then n, people = n + 1, people + (k or 0) end
    end
    return n > 0, n, people
end

-- how the last scan of a profession from here is going: asked, answered, seconds since
function G.ScanProgress(code)
    local sc = scans[code]
    if not sc then return nil end
    local b, got = bucket(), 0
    for _, key in ipairs(sc.keys) do
        local m = b[key]
        local p = m and type(m.p) == "table" and m.p[code]
        if p and p.kt and p.kt >= sc.at then got = got + 1 end
    end
    return #sc.keys, got, clock() - sc.clock
end

-- the words for a Scan button's tooltip: a title, a line under it, and whether a click would scan
function G.ScanTip(code)
    local prof = byCode[code]
    if not prof then return "Scan guild", "", false end
    local ok, why, wait, n = G.ScanState(code)
    local mins = math.max(1, math.ceil((wait or 0) / 60))
    if ok then
        return Addon.Tr("Scan guild: %s"):format(prof.name), Addon.Translated and Addon.Tr("Asks %d players online for their recipes."):format(n) or "Asks " .. n .. " " .. (n == 1 and "player" or prof.people) .. " online for their recipes.", true
    elseif why == "mine" then
        return Addon.Tr("Scan guild: %s"):format(prof.name), "Again in " .. mins .. " min.", false
    elseif why == "heard" then
        return Addon.Tr("Scan guild: %s"):format(prof.name), "Scanned lately by a guildmate. Again in " .. mins .. " min.", false
    elseif why == "town" then
        return Addon.Tr("Scan guild: %s"):format(prof.name), "Can't scan in a raid.", false
    elseif why == "none" then
        return Addon.Tr("Scan guild: %s"):format(prof.name), "You already have everyone's recipes.", false
    elseif why == "guild" then
        return "Scan guild", "You're not in a guild.", false
    end
    return "Scan guild", "Turn on FojjiCore: Professions to see recipes.", false
end
-- how the newest scan from here is going, said long and short (nil when there was none in the last few minutes)
function G.ScanLine(code)
    -- every scan from here in the last few minutes, added up: "3 / 14 answered"
    local asked, got = 0, 0
    for _, prof in ipairs(PROFS) do
        if not code or prof.code == code then
            local a, g, age = G.ScanProgress(prof.code)
            if a and age < 180 then asked, got = asked + a, got + g end
        end
    end
    if asked == 0 then return nil end
    return got .. " / " .. asked .. " answered", got .. " / " .. asked
end

-- a character's recipes for one profession, and how good the answer is:
-- "ok", "stale" (they've learnt more since), "ask" (not fetched yet), "empty" (they have none to share),
-- "noaddon" (FojjiCore: Professions is off)
function G.Recipes(key, code)
    local GR = Addon.GuildRecipes
    if not (GR and GR.Decode) then return nil, "noaddon" end
    local m = bucket()[key]
    local p = m and type(m.p) == "table" and m.p[code]
    if not p then return nil, "none" end
    if ownKeys[key] then
        local mine = DB().mine[ownKeys[key]]
        local e = mine and mine.p and mine.p[code]
        local info = GR.Own(ownKeys[key], code, e and e.n)
        if not info then return nil, "empty" end
        return info.recs, "ok", info.extra
    end
    if not p.h or p.h == "000" then return nil, "empty" end
    if not p.k then return nil, "ask" end
    local list = GR.Decode(code, p.k)
    if not list then return nil, "ask" end
    return list, p.kh == p.h and "ok" or "stale", p.kx
end
-- can the character I'm on make it? nil when it doesn't have the profession or its window was never opened
function G.MyKnows(code, spell)
    local GR = Addon.GuildRecipes
    local key = charKey()
    local mine = key and DB().mine[key]
    local e = mine and type(mine.p) == "table" and mine.p[code]
    if not (GR and GR.Own and e) then return nil end
    local info = GR.Own(key, code, e.n)
    if not info then return nil end
    return info.set[spell] and true or false
end
-- can this character make it? true, false, or nil when their recipes haven't been fetched
function G.Knows(key, code, spell)
    local GR = Addon.GuildRecipes
    if not (GR and GR.Has) then return nil end
    local m = bucket()[key]
    local p = m and type(m.p) == "table" and m.p[code]
    if not p then return false end
    if ownKeys[key] then
        local mine = DB().mine[ownKeys[key]]
        local e = mine and mine.p and mine.p[code]
        local info = GR.Own(ownKeys[key], code, e and e.n)
        return info and info.set[spell] and true or false
    end
    if not p.h or p.h == "000" then return false end
    if not p.k or not GR.Decode(code, p.k) then return nil end
    return GR.Has(code, p.k, spell)
end

-- ---------------------------------------------------------------------------------------------
-- Soulbound materials: who holds the bind on pickup materials that recipes ask for. FojjiCore:
-- Professions works out what the character you're on holds; here it's kept for each of your
-- characters and told to the guild as a topic of its own, which a version that doesn't know it
-- never hears:
--   GPM  1;<id>;F;<recs>     every character I share, each as <name>:<items>:<age>
-- The name is empty for the sender, items is 6 characters per material (the item, how many) and
-- age is how many hours old the count is. It goes out with the same beat as the hello and when a
-- count changed (at most every MATS_GAP), and only from someone who holds something or has to
-- take back what they said before.
-- ---------------------------------------------------------------------------------------------
local function matStore(create)
    local guild = guildName()
    if not guild then return nil end
    local db = DB()
    if type(db.mats) ~= "table" then
        if not create then return nil end
        db.mats = {}
    end
    local key = realmKey() .. "/" .. guild
    if type(db.mats[key]) ~= "table" then
        if not create then return nil end
        db.mats[key] = {}
    end
    return db.mats[key]
end
local function matItems(held)
    local ids = {}
    for id, n in pairs(held) do
        if type(id) == "number" and id >= 1 and id < 16777216 and id == math.floor(id) and type(n) == "number" and n >= 1 then ids[#ids + 1] = id end
    end
    -- in a fixed order, so the same holdings always read the same
    table.sort(ids)
    local out = {}
    for i = 1, math.min(#ids, MAX_MAT_KINDS) do
        out[i] = enc(ids[i], 4) .. enc(math.min(4095, math.floor(held[ids[i]])), 2)
    end
    return table.concat(out)
end
local function parseMatItems(items)
    if type(items) ~= "string" or #items % 6 ~= 0 or #items > MAX_MAT_KINDS * 6 then return nil end
    local held = {}
    for i = 1, #items, 6 do
        local id, n = dec(items:sub(i, i + 3)), dec(items:sub(i + 4, i + 5))
        if not (id and n) then return nil end
        if id >= 1 and n >= 1 then held[id] = n end
    end
    return held
end
local function parseMatRecord(text, first)
    local name, items, age = text:match("^([^:]*):([^:]*):([^:]*)$")
    if not name then return nil end
    if name == "" then
        if not first then return nil end
        name = nil
    else
        if first then return nil end
        name = clean(name)
        if not name or name:find("-", 1, true) then return nil end
    end
    local held, hours = parseMatItems(items), dec(age)
    if not held or not hours or #age ~= 2 then return nil end
    return { name = name, items = held, age = hours }
end

-- the characters whose materials I share: this one first, then my others in the same guild
local function buildMats()
    local db, key = DB(), charKey()
    local me = key and db.mine[key]
    local set = { recs = {}, wire = {}, any = false, sig = "" }
    if type(me) ~= "table" then return set end
    local t = now()
    local bodies = {}
    local function add(c, name)
        local items = type(c.b) == "table" and matItems(c.b) or ""
        if name and items == "" then return end
        if items ~= "" then set.any = true end
        local age = math.min(4095, math.max(0, math.floor((t - (c.bt or t)) / 3600)))
        set.recs[#set.recs + 1] = { name = name, items = parseMatItems(items) or {}, age = age }
        set.wire[#set.wire + 1] = (name or "") .. ":" .. items .. ":" .. enc(age, 2)
        bodies[#bodies + 1] = (name or "") .. ":" .. items
    end
    add(me, nil)
    if me.g and G.AltsOn() then
        local alts = {}
        for ck, c in pairs(db.mine) do
            if ck ~= key and type(c) == "table" and type(c.b) == "table" and next(c.b) and c.g == me.g and c.realm == me.realm
                and clean(c.n) and not c.n:find("-", 1, true) and c.n ~= me.n and t - (c.bt or 0) < MAT_DAYS * 86400 and t - (c.t or 0) < ALT_DAYS * 86400 then
                alts[#alts + 1] = c
            end
        end
        table.sort(alts, function(a, b) return a.n < b.n end)
        local seen = {}
        for _, c in ipairs(alts) do
            if #set.recs > MAX_ALTS then break end
            if not seen[c.n] then seen[c.n] = true add(c, c.n) end
        end
    end
    -- (the ages are left out of this: an older count is not a different one)
    set.sig = table.concat(bodies, ",")
    return set
end

-- What one sender holds, over all their characters; whatever they said before is replaced.
-- own: these are my own characters.
local function applyMats(senderKey, id, recs, own)
    local store = matStore(true)
    if not store then return end
    local t = now()
    local realm = senderKey:match("%-(.+)$") or realmKey()
    local b = bucket()
    local owner = b[senderKey]
    local kin = type(owner) == "table" and type(owner.kin) == "table" and owner.kin or nil
    local n = 0
    for key, e in pairs(store) do
        if type(e) ~= "table" or key == senderKey or e.main == senderKey then store[key] = nil else n = n + 1 end
    end
    for _, rec in ipairs(recs) do
        local at = t - (rec.age or 0) * 3600
        if next(rec.items) and t - at < MAT_DAYS * 86400 then
            if not rec.name then
                if not store[senderKey] then n = n + 1 end
                if n <= MAX_MEMBERS then store[senderKey] = { i = rec.items, t = at, id = id } end
            else
                local key = rec.name .. "-" .. realm
                local cur, m = store[key], b[key]
                -- a character that has spoken for itself keeps its own word, unless it's known as
                -- one of theirs or this count is newer
                local theirs = own or (kin and kin[key]) or (type(m) == "table" and m.main == senderKey)
                if key ~= senderKey and (not cur or theirs or (cur.t or 0) < at) then
                    if not cur then n = n + 1 end
                    if cur or n <= MAX_MEMBERS then store[key] = { i = rec.items, t = at, main = senderKey } end
                end
            end
        end
    end
    changed()
end
local function clearMats(senderKey)
    local store = matStore(false)
    if not store then return end
    for key, e in pairs(store) do
        if type(e) ~= "table" or key == senderKey or e.main == senderKey then store[key] = nil end
    end
end
local function applyOwnMats(set)
    local key = myKey()
    if not key or not guildName() then return end
    applyMats(key, myID(), set.recs, true)
end

local matsTold, lastMats = nil, -1000   -- what the guild last heard from me this session, and when
local function sendMats()
    if not (G.SharingOn() and inGuild()) then return end
    local id = myID()
    if not id then return end
    local db = DB()
    local set = buildMats()
    -- nothing held and nothing to take back: say nothing
    if not set.any and not db.matsTold then matsTold = set.sig return end
    if #set.recs == 0 then return end
    if send("GPM", VERSION .. ";" .. id .. ";F;" .. table.concat(set.wire, ",")) then
        matsTold, lastMats = set.sig, clock()
        db.matsTold = set.any and now() or nil
    end
end
local function matsBeat()
    sendMats()
    if not G._noBeat then later("matsBeat", BEAT_MIN + math.random() * BEAT_SPREAD, matsBeat) end
end
-- sharing or "my other characters" was switched: my own list is put right and the guild told again
-- (switching sharing off already took everything back, with the professions)
G._matsAgain = function(on)
    if on == false then DB().matsTold = nil end
    applyOwnMats(buildMats())
    if G.SharingOn() and inGuild() then later("mats", math.max(5, lastMats + 60 - clock()), sendMats) end
end
-- What the character I'm on holds, as { [item] = how many }, from FojjiCore: Professions. Kept,
-- and the guild is told when it differs from what they last heard.
function G.SetOwnMats(held)
    local key = charKey()
    local db = DB()
    local me = key and db.mine[key]
    if type(me) ~= "table" or type(held) ~= "table" then return false end
    local b = {}
    for id, n in pairs(held) do
        if type(id) == "number" and type(n) == "number" and n >= 1 then b[id] = math.floor(n) end
    end
    me.b, me.bt = next(b) and b or nil, now()
    local set = buildMats()
    applyOwnMats(set)
    -- before the first beat of the session there is nothing to correct: the beat says it all
    if matsTold and set.sig ~= matsTold and G.SharingOn() and inGuild() then
        later("mats", math.max(20, lastMats + MATS_GAP - clock()), sendMats)
    end
    return true
end
-- everyone known to hold something: in my guild now, each with { [item] = how many }
function G.Mats()
    local out = {}
    local store = matStore(false)
    if not store then return out end
    local me, r, b = myKey(), G.Roster(), bucket()
    local known = r.n > 0
    for key, e in pairs(store) do
        if type(e) == "table" and type(e.i) == "table" and next(e.i) then
            local mine = key == me or e.main == me
            local row, owner = r.by[key], e.main and r.by[e.main]
            if mine or row or not known then
                local m = b[key]
                if row and row.class and classIndex[row.class] then e.c = row.class end
                local online = key == me or (row and row.online) or false
                out[#out + 1] = { key = key, name = shortName(key), main = e.main and shortName(e.main) or nil, mainKey = e.main,
                    online = online, via = (not online and e.main and (e.main == me or (owner and owner.online))) and true or false,
                    class = e.c or (type(m) == "table" and m.c) or (key == me and myClass()) or nil,
                    items = e.i, t = e.t, mine = mine, me = key == me }
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- receiving
-- ---------------------------------------------------------------------------------------------
local rate = {}
local function tooMany(sender)
    local t = clock()
    local r = rate[sender]
    if not r or t - r.t > RATE_WINDOW then
        if not r then for k, v in pairs(rate) do if t - v.t > 120 then rate[k] = nil end end end
        r = { t = t, n = 0 }
        rate[sender] = r
    end
    r.n = r.n + 1
    return r.n > RATE_MAX
end

local function validID(id) return type(id) == "string" and #id >= 1 and #id <= 16 and id:match("^%w+$") ~= nil end

local handlers = {}

handlers.GPH = function(fields, senderKey)
    local id, digest = fields[2], fields[3]
    if #fields ~= 3 or not validID(id) or not (digest and #digest == 5 and dec(digest)) then return end
    local m = bucket()[senderKey]
    if type(m) == "table" and m.digest == digest then
        -- nothing new, and they're on this character now
        if m.main then m.main = nil changed() end
        m.seen, m.id = now(), id
        return
    end
    want(id)
end

handlers.GPS = function(fields, senderKey)
    local id, kind, digest, old, body = fields[2], fields[3], fields[4], fields[5], fields[6]
    if #fields ~= 6 or not validID(id) or (kind ~= "F" and kind ~= "P") then return end
    if not (digest and #digest <= 5 and dec(digest)) then return end
    local recs = {}
    if body ~= "" then
        local n = 0
        for part in body:gmatch("[^,]+") do
            n = n + 1
            if n > MAX_ALTS + 1 then break end
            local rec = parseRecord(part, n == 1)
            if not rec then return end
            recs[#recs + 1] = rec
        end
    end
    if kind == "P" and #recs ~= 1 then return end
    unwant(id)
    applySet(senderKey, id, recs, kind == "F", digest, old)
    -- sharing switched off: what they held goes with their professions
    if kind == "F" and #recs == 0 then clearMats(senderKey) end
    -- a skill update for someone whose full set I don't have: ask for it
    if kind == "P" then
        local m = bucket()[senderKey]
        if m and not m.digest then asked[id] = nil want(id) end
    end
end

local replied = {}
local function answerRecipes(char, code, have, sig)
    local GR = Addon.GuildRecipes
    if not (GR and GR.Own) or not byCode[code] then return end
    local db = DB()
    local key = charKey()
    local me = key and db.mine[key]
    if not me then return end
    local ck, c = key, me
    if char ~= "" then
        ck, c = nil, nil
        if not G.AltsOn() or not me.g then return end
        for k, other in pairs(db.mine) do
            if k ~= key and type(other) == "table" and other.n == char and other.g == me.g and other.realm == me.realm then ck, c = k, other break end
        end
        if not ck then return end
    end
    local e = type(c.p) == "table" and c.p[code]
    if not e then return end
    local info = GR.Own(ck, code, e.n)
    if not info or info.hash == have then return end
    local tag = ck .. ":" .. code
    if replied[tag] and clock() - replied[tag] < RECIPE_REPLY_GAP then return end
    replied[tag] = clock()
    local form, data = "L", info.list
    if sig == GR.Sig(code) then form, data = "B" .. sig, info.bits end
    send("GPR", table.concat({ VERSION, myID(), char, code, info.hash, tostring(info.extra or 0), form, data }, ";"), true, quiet)
end

handlers.GPQ = function(fields, senderKey)
    local kind = fields[2]
    if kind == "S" and #fields == 3 then
        local mine = myID()
        local n = 0
        for id in fields[3]:gmatch("[^,]+") do
            n = n + 1
            if n > 40 then break end
            if id == mine then
                if G.SharingOn() then scheduleFull() end
            elseif validID(id) then
                -- somebody else already asked them: the answer comes to all of us
                unwant(id)
            end
        end
        -- (my own question comes back on the guild channel, and was counted when it was sent)
        local mineAt = myAsks[table.concat(fields, ";")]
        if mineAt and clock() - mineAt < 30 then
            myAsks[table.concat(fields, ";")] = nil
        else
            noteAsks(math.min(n, 40))
            othersAsking()
        end
    elseif kind == "R" and #fields == 7 then
        local id, char, code, have, sig = fields[3], fields[4], fields[5], fields[6], fields[7]
        if not validID(id) or not byCode[code] or #have > 3 or #sig > 6 or (char ~= "" and clean(char) ~= char) then return end
        if id == myID() then
            if G.SharingOn() then
                later("reply:" .. char .. ":" .. code, 0.3 + math.random() * 1.2, function() answerRecipes(char, code, have, sig) end, quiet)
            end
        else
            local t = clock()
            if not recipeHeard[id .. ":" .. char .. ":" .. code] then
                for k, at in pairs(recipeHeard) do if t - at > 120 then recipeHeard[k] = nil end end
            end
            recipeHeard[id .. ":" .. char .. ":" .. code] = t
        end
    elseif kind == "X" and #fields == 5 then
        -- a guild scan: several people asked at once
        local code, sig = fields[3], fields[4]
        if not byCode[code] or #sig > 6 or #fields[5] > 1200 then return end
        local mine, n, t = myID(), 0, clock()
        local echo = scans[code] and t - scans[code].clock < 30
        for entry in fields[5]:gmatch("[^,]+") do
            n = n + 1
            if n > SCAN_TARGETS + 5 then break end
            local id, have, char = entry:match("^(%w+)%.([%w%-_]+)%.?(.*)$")
            if id and validID(id) and #have <= 3 and (char == "" or clean(char) == char) then
                if id == mine then
                    -- answers are spread out, so a scan of twenty is a trickle and not a burst
                    if G.SharingOn() then
                        later("reply:" .. char .. ":" .. code, 1 + math.random() * 30, function() answerRecipes(char, code, have, sig) end, quiet)
                    end
                else
                    recipeHeard[id .. ":" .. char .. ":" .. code] = t
                end
            end
        end
        -- one scan of a profession per half hour for the whole guild: note this one (unless it is my own coming back)
        if not echo then scanDB()["h" .. code] = now() changed() end
    end
end

handlers.GPR = function(fields, senderKey)
    if #fields ~= 8 then return end
    local id, char, code, h, extra, form, data = fields[2], fields[3], fields[4], fields[5], fields[6], fields[7], fields[8]
    local GR = Addon.GuildRecipes
    if not (GR and GR.Sig) then return end
    if not validID(id) or not byCode[code] or #h ~= 3 or not dec(h) or h == "000" then return end
    if #data > MAX_RECIPE_DATA or data:find("[^%w%-_]") then return end
    if form ~= "L" and not (form:sub(1, 1) == "B" and form:sub(2) == GR.Sig(code)) then return end
    local key = senderKey
    if char ~= "" then
        local name = clean(char)
        if not name or name:find("-", 1, true) then return end
        key = name .. "-" .. (senderKey:match("%-(.+)$") or realmKey())
    end
    local m = bucket()[key]
    if type(m) ~= "table" or (char ~= "" and m.main ~= senderKey) or (char == "" and m.main) then return end
    local p = type(m.p) == "table" and m.p[code]
    if not p then return end
    p.k, p.kh, p.kt = form .. ":" .. data, h, now()
    p.kx = math.min(999, tonumber(extra) or 0)
    if p.kx == 0 then p.kx = nil end
    -- their summary may be older than these recipes: the next hello sorts the hash out
    changed()
end

handlers.GPM = function(fields, senderKey)
    local id, kind, body = fields[2], fields[3], fields[4]
    -- (anything after the fourth field, or another kind, belongs to a later version)
    if #fields < 4 or not validID(id) or kind ~= "F" or #body > 2400 then return end
    local recs, n = {}, 0
    for part in body:gmatch("[^,]+") do
        n = n + 1
        if n > MAX_ALTS + 1 then break end
        local rec = parseMatRecord(part, n == 1)
        if not rec then return end
        recs[#recs + 1] = rec
    end
    if #recs == 0 then return end
    applyMats(senderKey, id, recs)
end

local function process(topic, message, sender)
    local senderKey = clean(sender, 80)
    if not senderKey then return end
    senderKey = fullName(senderKey)
    if tooMany(senderKey) then return end
    if #message > 4200 then return end
    local fields = {}
    for part in (message .. ";"):gmatch("([^;]*);") do
        fields[#fields + 1] = part
        if #fields > 8 then return end
    end
    if fields[1] ~= VERSION then return end
    -- my own messages come back to me on the guild channel
    if topic ~= "GPQ" and fields[2] == myID() then return end
    if not guildName() then return end
    handlers[topic](fields, senderKey)
end
local function receive(topic)
    return function(message, _, channel, sender)
        if channel ~= "GUILD" then return end
        if type(message) ~= "string" or type(sender) ~= "string" or secret(message) or secret(sender) then return end
        -- read in a town or inn and out of combat; questions for recipes and their answers also
        -- out in the world (never in combat or an instance); anything else is let go
        if not ((topic == "GPQ" or topic == "GPR") and quiet() or calm()) then return end
        process(topic, message, sender)
    end
end
G._process = process

do
    local M = FojjiCore and FojjiCore.Messages
    if M and M.Listen then
        for topic in pairs(handlers) do M.Listen(G, topic, receive(topic), { guild = true }) end
    end
end

local lastGuild
local function guildChanged()
    local g = guildName()
    if g == lastGuild then return end
    lastGuild = g
    G.Changed()
    if g then
        announced, announcedAlts = nil, nil
        owed(HELLO_MIN + math.random() * HELLO_SPREAD)
        applyOwnMats(buildMats())
        later("mats", HELLO_MIN + 10 + math.random() * HELLO_SPREAD, sendMats)
    end
    changed()
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "SKILL_LINES_CHANGED", "CHAT_MSG_SKILL", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_UPDATE_RESTING", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        G.JustLoggedIn()
        C_Timer.After(6, function()
            lastGuild = guildName()
            if lastGuild then owed(HELLO_MIN - 6 + math.random() * HELLO_SPREAD) end
            refresh()
            applyOwnMats(buildMats())
            later("matsBeat", HELLO_MIN + 4 + math.random() * HELLO_SPREAD, matsBeat)
        end)
        -- the realm tidy runs once, out of combat, before the prune that follows it
        local function tidy(tries)
            if InCombatLockdown and InCombatLockdown() then
                if tries < 30 then C_Timer.After(10, function() tidy(tries + 1) end) end
                return
            end
            pcall(G.TidyRealms)
        end
        C_Timer.After(20, function() tidy(0) end)
        C_Timer.After(90, function() G.RequestRoster() later("prune", 10, G.Prune) end)
        G.FirstScan()
    elseif event == "SKILL_LINES_CHANGED" or event == "CHAT_MSG_SKILL" then
        G.Changed()
    elseif event == "PLAYER_GUILD_UPDATE" then
        roster.dirty = true
        G.gen = G.gen + 1
        later("guild", 3, guildChanged)
    elseif event == "GUILD_ROSTER_UPDATE" then
        roster.dirty = true
        G.gen = G.gen + 1
        if lastGuild == nil and inGuild() then later("guild", 3, guildChanged) end
        if G.watching then changed() end
    elseif event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_UPDATE_RESTING" or event == "PLAYER_ENTERING_WORLD" or event == "GROUP_ROSTER_UPDATE" then
        wake()
    end
end)
