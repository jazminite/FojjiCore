local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local ACCOUNT_DEFAULTS = {
    schema = 2,
    routes = {},
    pins = {},
    spots = {},
    wishes = {},
    chars = {},
    clears = {},
    options = {
        enabled = true,
        dock = false,
        dockOpen = false,
        dockFollow = false,
        tooltips = true,
        alerts = true,
        partySync = true,
        clearShare = true,
        worldPin = true,
        worldBeam = true,
        skyborne = true,
        skyOlder = true,
        skyMinimap = false,
        bloodHeroes = false,
        pinArrow = true,
        wpArrow = true,
        minimapPin = true,
        minimapNodes = false,
        mapClick = true,
        instanceMap = true,
        entrances = true,
        mapButton = true,
        routesButton = false,
        pocket = true,
        pocketWhen = "dungeon",
        pocketAnchor = true,
        pocketDir = "up",
        spellRanks = true,
        spellToast = true,
        spellBars = true,
        talentReminder = true,
        levRaid = false,
        dungeonLockouts = true,
        levPartyOnly = false,
        levShow = "group",
        goldWhen = "never",
        goldKeep = false,
        goldVendor = false,
        goldAH = false,
        levSort = "high",
        campCap = true,
        levGuildMax = 10,
        levGuildAround = false,
        autoTrack = true,
        beforeLeaving = true,
        otherFaction = false,
        hideDone = false,
        autoDungeon = false,
        questItemCard = true,
        ferryTimes = true,
        ferryShare = true,
        brush = 2,
        journalKey = "SHIFT-J",
    },
    window = {},
}

local CHARACTER_DEFAULTS = {
    run = { instance = 0, last = 0, kills = {} },
    wishes = {},
    lastDungeon = nil,
}

local function fill(target, defaults)
    for k, v in pairs(defaults) do
        if target[k] == nil then
            target[k] = FDJ.Copy(v)
        elseif type(v) == "table" and type(target[k]) == "table" and next(v) ~= nil then
            fill(target[k], v)
        end
    end
    return target
end

local function fullName()
    local whole = Addon.FullName and Addon.FullName("player")
    if whole then return whole end
    local first, second = UnitFullName("player")
    first = first or UnitName("player")
    if not first or (issecretvalue and (issecretvalue(first) or issecretvalue(second))) then return UnitName("player") end
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(second) == "string" and second ~= "" and second ~= realm then return first .. " " .. second end
    return first
end
FDJ.FullName = fullName

local function legacyKey()
    local realm = GetRealmName and GetRealmName() or ""
    return (UnitName("player") or "?") .. "-" .. realm
end

local function charKey()
    local guid = UnitGUID and UnitGUID("player")
    local id = guid and not (issecretvalue and issecretvalue(guid)) and guid:match("([^%-]+)$")
    if not id then return legacyKey() end
    return legacyKey() .. "-" .. id
end

local function claimLegacy(db, key, class)
    local old = legacyKey()
    if old == key then return end
    local legacy = db.chars[old]
    if type(legacy) ~= "table" or type(db.chars[key]) == "table" then return end
    if legacy.class and class and legacy.class ~= class then return end
    local mine = {}
    local specs, anyClass = {}, {}
    for c, list in pairs(FojjiCore and FojjiCore.SpecMarkers or {}) do
        for _, m in ipairs(list) do
            anyClass[m[1]] = true
            if c == class then specs[m[1]] = true end
        end
    end
    if type(legacy.bisLists) == "table" then
        local keep, take = {}, {}
        for _, l in ipairs(legacy.bisLists) do
            if (l.spec and specs[l.spec]) or not (l.spec and anyClass[l.spec]) or not next(specs) then
                take[#take + 1] = l
            else
                keep[#keep + 1] = l
            end
        end
        legacy.bisLists = keep
        legacy.bisActive, legacy.bisSpec, legacy.bisBySpec = nil, nil, nil
        if #take > 0 then mine.bisLists = take end
    end
    if not legacy.claimed then
        for k, v in pairs(legacy) do
            if k ~= "bisLists" and k ~= "bisActive" and k ~= "bisSpec" and k ~= "bisBySpec" and k ~= "class" and k ~= "bis" then
                mine[k] = v
            end
        end
        if not mine.bisLists and type(legacy.bis) == "table" and legacy.class == class then mine.bis = legacy.bis end
        for k in pairs(mine) do if k ~= "bisLists" then legacy[k] = nil end end
        if mine.bis then legacy.bis = nil end
        legacy.claimed = true
    end
    if not legacy.bisLists or #legacy.bisLists == 0 then
        db.chars[old] = nil
    end
    db.chars[key] = mine
end

-- The realm's name is part of a character's key, and WoW Forever has changed what it calls its
-- realms. A character saved under another realm name, with the same name, id and class, is this
-- one: its data moves to the key it has now (the one used last, when there are several).
local function claimRenamed(db, key, class)
    if type(db.chars[key]) == "table" then return end
    local name = UnitName("player")
    local guid = UnitGUID and UnitGUID("player")
    if issecretvalue and (issecretvalue(name) or issecretvalue(guid)) then return end
    local id = type(guid) == "string" and guid:match("([^%-]+)$")
    if type(name) ~= "string" or name == "" or not id then return end
    local head, tail = name .. "-", "-" .. id
    local found, foundKey
    for k, c in pairs(db.chars) do
        if type(k) == "string" and type(c) == "table" and k ~= key and #k >= #head + #tail
            and k:sub(1, #head) == head and k:sub(-#tail) == tail
            and not (c.class and class and c.class ~= class) then
            if not found or (tonumber(c.seen) or 0) > (tonumber(found.seen) or 0) then found, foundKey = c, k end
        end
    end
    if found then
        db.chars[foundKey] = nil
        db.chars[key] = found
    end
end
FDJ.ClaimRenamed = claimRenamed

-- Characters other than the one you're on, saved twice by a realm rename: where a character has an
-- entry under the realm's name now and another under an older name (same name, id and class), the
-- older one goes. Before it does, the plans, wishlist and guide progress it holds that the current
-- entry has none of are carried over. A character saved once is never touched; one with no entry
-- under the name now is left for claimRenamed at its next login.
local CARRY = { "bisLists", "talentPlans" }
local BIS_WITH = { "bisActive", "bisSpec", "bisBySpec", "bisPhase", "bisMigrated" }
function FDJ.FoldRenamed(db, mine)
    local realm = GetRealmName and GetRealmName()
    if type(realm) ~= "string" or (issecretvalue and issecretvalue(realm)) or type(db.chars) ~= "table" then return 0 end
    local groups = {}
    for k, c in pairs(db.chars) do
        local name, r, tail
        if type(k) == "string" then name, r, tail = k:match("^([^%-]+)%-(.*)%-(%x+)$") end
        if name and type(c) == "table" then
            local id = name .. "#" .. tail
            groups[id] = groups[id] or {}
            table.insert(groups[id], { key = k, c = c, now = r == realm })
        end
    end
    local removed = 0
    for _, list in pairs(groups) do
        local keep
        for _, e in ipairs(list) do if e.now then keep = e end end
        if keep and #list > 1 then
            local to = keep.c
            for _, e in ipairs(list) do
                local from = e.c
                if e ~= keep and e.key ~= mine and not (from.class and to.class and from.class ~= to.class) then
                    for _, f in ipairs(CARRY) do
                        if (to[f] == nil or (type(to[f]) == "table" and next(to[f]) == nil)) and type(from[f]) == "table" and next(from[f]) ~= nil then
                            to[f] = from[f]
                            if f == "bisLists" then for _, g in ipairs(BIS_WITH) do to[g] = from[g] end end
                        end
                    end
                    if type(from.wishes) == "table" and next(from.wishes) ~= nil and (type(to.wishes) ~= "table" or next(to.wishes) == nil) then to.wishes = from.wishes end
                    if type(from.guides) == "table" then
                        to.guides = type(to.guides) == "table" and to.guides or {}
                        for g, done in pairs(from.guides) do if to.guides[g] == nil then to.guides[g] = done end end
                    end
                    db.chars[e.key] = nil
                    removed = removed + 1
                end
            end
        end
    end
    return removed
end

function FDJ:LoadStore()
    if self.db then return end
    if type(FojjiCoreDB) ~= "table" then FojjiCoreDB = {} end
    if type(FojjiCoreDB.dungeonJournal) ~= "table" then FojjiCoreDB.dungeonJournal = {} end
    self.db = fill(FojjiCoreDB.dungeonJournal, ACCOUNT_DEFAULTS)
    local key = charKey()
    local _, myClass = UnitClass("player")
    pcall(claimLegacy, self.db, key, myClass)
    pcall(claimRenamed, self.db, key, myClass)
    if type(self.db.chars[key]) ~= "table" then self.db.chars[key] = {} end
    self.char = fill(self.db.chars[key], CHARACTER_DEFAULTS)
    self.char.seen = time()
    if FDJ.ApplyLearnedInstances then FDJ.ApplyLearnedInstances() end
    self.charKey = key
    local _, class = UnitClass("player")
    self.char.class = class or self.char.class
    self.char.name = fullName() or self.char.name
    self.opt = self.db.options
    -- tracking the dungeon's quests inside it is on for everyone once
    if not self.db.autoTrackOn then
        self.opt.autoTrack = true
        self.db.autoTrackOn = true
    end
    if not self.db.levShowGroup then
        if self.opt.levShow == "always" then self.opt.levShow = "group" end
        self.db.levShowGroup = true
    end
    if not self.db.dockDefaultOff then
        self.opt.dock, self.opt.dockOpen, self.opt.dockFollow = false, false, false
        self.opt.routesButton = false
        self.db.dockDefaultOff = true
    end
    -- the minimap herb and ore finder is opt-in now; switch it off once for everyone
    if not self.db.nodesDefaultOff then
        self.opt.minimapNodes = false
        self.db.nodesDefaultOff = true
    end
    -- the run recap was removed; drop what it had saved
    self.db.recaps, self.db.recapOff = nil, nil
    if not self.db.wishesMoved then
        for itemID, stamp in pairs(self.db.wishes or {}) do self.char.wishes[itemID] = stamp end
        self.db.wishes = {}
        self.db.wishesMoved = true
    end
    if not self.db.stratSplit then
        pcall(FDJ.SplitStratholme, self.db)
        self.db.stratSplit = true
    end
end

-- Stratholme became two wings: Living (map 317) and Undead (map 318)
local STRAT = { [1] = "strat_live", [2] = "strat_undead" }
local STRAT_MAP = { [317] = "strat_live", [318] = "strat_undead" }
function FDJ.SplitStratholme(db)
    local e = db.entrances and db.entrances.stratholme
    if type(e) == "table" then
        db.entrances.stratholme = nil
        if e.mine and type(e.list) == "table" then
            for _, p in ipairs(e.list) do
                local key = STRAT[p.f]
                if key then
                    local to = db.entrances[key]
                    if not (to and to.mine) then to = { mine = true, list = {} } db.entrances[key] = to end
                    to.list[#to.list + 1] = { f = 1, x = p.x, y = p.y }
                end
            end
        elseif e.f and STRAT[e.f] and not db.entrances[STRAT[e.f]] then
            db.entrances[STRAT[e.f]] = { f = 1, x = e.x, y = e.y }
        end
    end
    local links = db.links and db.links.stratholme
    if type(links) == "table" then
        db.links.stratholme = nil
        for _, l in ipairs(links) do
            local key = l.f == l.to and STRAT[l.f]
            if key then
                db.links[key] = db.links[key] or {}
                local c = FDJ.Copy and FDJ.Copy(l) or l
                c.f, c.to = 1, 1
                table.insert(db.links[key], c)
            end
        end
    end
    for _, r in pairs(db.routes or {}) do
        if type(r) == "table" and r.key == "stratholme" then
            local key = "strat_live"
            for _, list in ipairs({ r.points or {}, r.strokes or {}, r.marks or {} }) do
                for _, p in ipairs(list) do if STRAT_MAP[p.m] == "strat_undead" then key = "strat_undead" end end
            end
            r.key = key
        end
    end
    for _, c in pairs(db.chars or {}) do
        if type(c) == "table" and c.lastDungeon == "stratholme" then c.lastDungeon = "strat_live" end
    end
    if db.instanceIDs then db.instanceIDs.stratholme = nil end
end

local OFF_VALUES = { pocketWhen = "never" }

function FDJ:Option(key)
    if self.off and key ~= "enabled" then return OFF_VALUES[key] or false end
    return self.opt and self.opt[key]
end

function FDJ:SetOption(key, value)
    self.opt[key] = value
    self:Emit("FDJ_OPTION", key, value)
end

function FDJ:BuildBackup()
    -- routes go in their compact sharing form, which is about half the size of the saved one
    local routes = {}
    for id, route in pairs(self.db.routes or {}) do
        local ok, data = pcall(FDJ.Routes.ToData, route)
        if ok and data then data.made = route.made routes[id] = data end
    end
    return FDJ.Codec.Pack("backup", {
        bv = 2,
        routes = routes,
        spots = self.db.spots,
        wishes = self.char.wishes,
        options = self.db.options,
        stamp = time(),
    })
end

function FDJ.ShowBackup()
    local text = FDJ:BuildBackup()
    if not text then FDJ.Print(FDJ.L.EXPORT_LARGE) return end
    FDJ.Kit.TextWindow(FDJ.L.BACKUP, text, nil, FDJ.L.BACKUP_HINT)
end

-- every record is checked and rebuilt before anything is saved, so a bad backup changes nothing
local function num(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end
local function cleanSpot(v, how)
    if type(v) ~= "table" or not (num(v.m) and num(v.x) and num(v.y)) then return nil end
    if v.x < 0 or v.x > 1 or v.y < 0 or v.y > 1 then return nil end
    return { m = v.m, x = v.x, y = v.y, how = type(v.how) == "string" and v.how or how, t = num(v.t) and v.t or time() }
end
local function cleanRoute(id, v, compact)
    if type(id) ~= "string" or type(v) ~= "table" then return nil end
    local data = v
    if not compact then
        -- an older backup kept the saved form: rebuild it through the same checks as a shared route
        local ok, d = pcall(FDJ.Routes.ToData, FDJ.Routes.Normalize(FDJ.Copy(v)))
        if not ok or type(d) ~= "table" then return nil end
        data = d
    end
    local ok, route = pcall(FDJ.Routes.FromData, data)
    if not ok or type(route) ~= "table" then return nil end
    route.id = id
    local made = v.made
    if num(made) then route.made = made end
    return route
end

function FDJ:RestoreBackup(text)
    local data, err = FDJ.Codec.Unpack(text, "backup")
    if not data then return false, err end
    if type(data) ~= "table" then return false, "format" end
    local routes, spots, wishes, options = {}, {}, {}, {}
    if type(data.routes) == "table" then
        for id, v in pairs(data.routes) do
            local route = cleanRoute(id, v, data.bv == 2)
            if route then routes[id] = route end
        end
    end
    if type(data.spots) == "table" then
        for qid, v in pairs(data.spots) do
            local spot = num(qid) and cleanSpot(v, "pin")
            if spot then spots[qid] = spot end
        end
    end
    if type(data.pins) == "table" then
        for qid, v in pairs(data.pins) do
            local spot = num(qid) and FDJ.QuestBook[qid] and cleanSpot(v, "pin")
            if spot then spot.how = "pin" spots[qid] = spot end
        end
    end
    if type(data.wishes) == "table" then
        for itemID, v in pairs(data.wishes) do
            if num(itemID) and itemID > 0 and (num(v) or v == true) then wishes[itemID] = num(v) and v or time() end
        end
    end
    if type(data.options) == "table" then
        for k, v in pairs(data.options) do
            if ACCOUNT_DEFAULTS.options[k] ~= nil and type(v) == type(ACCOUNT_DEFAULTS.options[k]) and type(v) ~= "table" then options[k] = v end
        end
    end
    -- all checked: now save
    local count = 0
    for id, route in pairs(routes) do
        if self.db.routes[id] == nil then count = count + 1 end
        self.db.routes[id] = route
    end
    for qid, spot in pairs(spots) do
        if self.db.spots[qid] == nil then count = count + 1 end
        self.db.spots[qid] = spot
    end
    for itemID, t in pairs(wishes) do
        if self.char.wishes[itemID] == nil then count = count + 1 end
        self.char.wishes[itemID] = t
    end
    for k, v in pairs(options) do self.opt[k] = v end
    self:Emit("FDJ_ROUTES")
    self:Emit("FDJ_PINS")
    self:Emit("FDJ_SPOTS")
    self:Emit("FDJ_WISHES")
    return true, count
end

FDJ:On("PLAYER_LOGIN", function()
    if FDJ.char and FDJ.FullName then FDJ.char.name = FDJ.FullName() or FDJ.char.name end
    -- once, a little after login and out of combat
    local function fold(tries)
        if InCombatLockdown and InCombatLockdown() then
            if tries < 30 then C_Timer.After(10, function() fold(tries + 1) end) end
            return
        end
        if FDJ.db then pcall(FDJ.FoldRenamed, FDJ.db, FDJ.charKey) end
    end
    C_Timer.After(12, function() fold(0) end)
end)
