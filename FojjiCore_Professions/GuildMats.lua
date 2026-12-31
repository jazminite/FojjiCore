local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.Guild) then return end
local D = Addon.ProfessionData
if not (D and D.recipes and D.profs) then return end

-- Soulbound materials: the bind on pickup materials recipes ask for, which can't be bought or
-- traded, so the way to a craft is the guildmate who holds them. This works out which materials
-- those are, counts what the character you're on holds, and hands that to the guild sharing in
-- FojjiCore (Guild.lua), which keeps it per character and tells the guild.
local G = Addon.Guild
local GM = {}
Addon.GuildMats = GM

-- Whether an item binds on pickup is asked of the game. These are only for the moment before the
-- game has answered: materials known to bind on pickup, each one used by a recipe in the list.
local CERTAIN = {
    [12753] = true,     -- Skin of Shadow
    [12735] = true,     -- Frayed Abomination Stitching
    [12662] = true,     -- Demonic Rune
    [12938] = true,     -- Blood of Heroes
    [13180] = true,     -- Stratholme Holy Water
}
local BOP = (Enum and Enum.ItemBind and Enum.ItemBind.OnAcquire) or 1

-- Every material of every recipe is known by its number alone; which recipes take a material, and
-- how many, is only worked out for the few that are asked about (the ones that bind on pickup),
-- the first time each is.
local isMat, ids
local function index()
    if isMat then return isMat end
    isMat, ids = {}, {}
    for _, p in ipairs(D.profs) do
        local code
        for _, q in ipairs(G.PROFS) do
            if q.id == p.id then code = q.code end
        end
        local list = code and D.recipes[p.slug]
        if type(list) == "table" then
            for _, rec in ipairs(list) do
                local rg = type(rec.rg) == "table" and rec.rg or nil
                if rg and type(rec.s) == "number" and type(rec.n) == "string" then
                    for i = 1, #rg, 2 do
                        local id = rg[i]
                        if type(id) == "number" and not isMat[id] then
                            isMat[id] = true
                            ids[#ids + 1] = id
                        end
                    end
                end
            end
        end
    end
    table.sort(ids)
    return isMat
end
local function byOrder(a, b)
    local oa, ob = G.ByCode[a.code].order, G.ByCode[b.code].order
    if oa ~= ob then return oa < ob end
    local la, lb = a.rec.k and a.rec.k[1] or 999, b.rec.k and b.rec.k[1] or 999
    if la ~= lb then return la < lb end
    return a.rec.n < b.rec.n
end
local usesKnown = {}
local function usesOf(id)
    if not index()[id] then return nil end
    local u = usesKnown[id]
    if u then return u end
    u = {}
    local seen = {}
    for _, p in ipairs(D.profs) do
        local code
        for _, q in ipairs(G.PROFS) do
            if q.id == p.id then code = q.code end
        end
        local list = code and D.recipes[p.slug]
        if type(list) == "table" then
            for _, rec in ipairs(list) do
                local rg = type(rec.rg) == "table" and rec.rg or nil
                if rg and type(rec.s) == "number" and type(rec.n) == "string" then
                    for i = 1, #rg, 2 do
                        if rg[i] == id then
                            local tag = code .. rec.s
                            if not seen[tag] then
                                seen[tag] = true
                                u[#u + 1] = { code = code, rec = rec, count = tonumber(rg[i + 1]) or 1 }
                            end
                        end
                    end
                end
            end
        end
    end
    table.sort(u, byOrder)
    usesKnown[id] = u
    return u
end
function GM.Uses(id) return usesOf(id) end

local listeners = {}
function GM.OnChange(fn) listeners[#listeners + 1] = fn end
local gen, firing = 0, false
local scanSoon
local function notify()
    gen = gen + 1
    if firing then return end
    firing = true
    C_Timer.After(0.5, function()
        firing = false
        G.gen = (G.gen or 0) + 1
        for _, fn in ipairs(listeners) do pcall(fn) end
    end)
end

function GM.QuantitiesChanged()
    wipe(usesKnown)
    notify()
end

-- What the game said of each material, kept between sessions (and asked again after a patch or
-- a new recipe list).
local function known()
    local db = G.Settings()
    local build = ""
    if GetBuildInfo then
        local _, b = GetBuildInfo()
        build = tostring(b or "")
    end
    local tag = tostring(D.build or "") .. "/" .. build
    local c = db.bop
    if type(c) ~= "table" or c.tag ~= tag or type(c.y) ~= "table" or type(c.n) ~= "table" then
        c = { tag = tag, y = {}, n = {} }
        db.bop = c
    end
    return c
end
local asked = {}
-- true or false as the game has it; nil while it hasn't said
local function bindOf(id)
    local c = known()
    if c.y[id] then return true end
    if c.n[id] then return false end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if info then
        local r = { pcall(info, id) }
        if r[1] and r[2] ~= nil and type(r[15]) == "number" then
            if r[15] == BOP then
                c.y[id] = true
                return true
            end
            c.n[id] = true
            return false
        end
    end
    if not asked[id] and C_Item and C_Item.RequestLoadItemDataByID then
        asked[id] = true
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
    return nil
end
-- does this material bind on pickup? true, false, or nil when it isn't known
function GM.IsBoP(id)
    if not index()[id] then return false end
    local v = bindOf(id)
    if v == nil then return CERTAIN[id] or nil end
    return v
end

-- Every material is asked about once, a few at a time and never in a fight.
local cursor, resolving = 0, false
function GM.Resolving() return resolving end
function GM.Resolve()
    index()
    if resolving or cursor >= #ids then return end
    resolving = true
    local function step()
        if InCombatLockdown and InCombatLockdown() then
            C_Timer.After(3, step)
            return
        end
        local c = known()
        local n, found = 0, false
        while cursor < #ids and n < 20 do
            cursor = cursor + 1
            local id = ids[cursor]
            if not (c.y[id] or c.n[id]) then
                n = n + 1
                if bindOf(id) then found = true end
            end
        end
        if cursor < #ids then
            if found then notify() end
            C_Timer.After(0.3, step)
        else
            resolving = false
            notify()
            if scanSoon then scanSoon(2) end
        end
    end
    step()
end

-- the materials that bind on pickup, each { id, uses }; put together again when more is known
local mats, matsGen
function GM.Materials()
    if mats and matsGen == gen then return mats end
    index()
    mats, matsGen = {}, gen
    for _, id in ipairs(ids) do
        if GM.IsBoP(id) then mats[#mats + 1] = { id = id, uses = usesOf(id) } end
    end
    return mats
end

GM.Librams = {
    [12938] = "Libram of Rapidity",
    [12753] = "Libram of Focus",
    [12735] = "Libram of Protection",
}

local function hasBound(h, use)
    local rg = use.rec.rg
    for i = 1, #rg, 2 do
        if GM.IsBoP(rg[i]) and (tonumber(h.items[rg[i]]) or 0) < rg[i + 1] then return false end
    end
    return true
end

local held, heldGen, heldKinds, turnIns
function GM.Holders()
    local tag = tostring(G.gen) .. ":" .. gen
    if held and heldGen == tag then return held, heldKinds, turnIns end
    held, heldGen, heldKinds, turnIns = {}, tag, 0, {}
    for _, h in ipairs(G.Mats and G.Mats() or {}) do
        for id, n in pairs(h.items) do
            if type(id) == "number" and type(n) == "number" and n >= 1 and GM.IsBoP(id) then
                local uses
                for _, u in ipairs(usesOf(id) or {}) do
                    if n >= u.count and G.Knows(h.key, u.code, u.rec.s) and hasBound(h, u) then
                        uses = uses or {}
                        uses[#uses + 1] = u
                    end
                end
                if uses or GM.Librams[id] then
                    if not held[id] and not turnIns[id] then heldKinds = heldKinds + 1 end
                    local x = { h = h, n = n, uses = uses }
                    if uses then
                        held[id] = held[id] or {}
                        table.insert(held[id], x)
                    end
                    if GM.Librams[id] then
                        turnIns[id] = turnIns[id] or {}
                        table.insert(turnIns[id], x)
                    end
                end
            end
        end
    end
    return held, heldKinds, turnIns
end

-- ---------------------------------------------------------------------------------------------
-- what the character you're on holds: bags, and the bank as far as the game or the last visit says
-- ---------------------------------------------------------------------------------------------
local function countOf(id)
    local PG = Addon.ProfGuide
    if PG and PG.Have then
        local ok, n = pcall(PG.Have, id)
        if ok and type(n) == "number" then return n end
    end
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not get then return 0 end
    local ok, n = pcall(get, id, true)
    return ok and tonumber(n) or 0
end
local lastOwn, tries = nil, 0
local function same(a, b)
    if not (a and b) then return false end
    for id, n in pairs(a) do if b[id] ~= n then return false end end
    for id in pairs(b) do if a[id] == nil then return false end end
    return true
end
local function scan()
    index()
    local c = known()
    local own = {}
    for _, id in ipairs(ids) do
        -- (a material known not to bind on pickup isn't counted at all)
        if not c.n[id] then
            local n = countOf(id)
            if n > 0 and GM.IsBoP(id) then own[id] = n end
        end
    end
    if same(own, lastOwn) then return end
    if G.SetOwnMats and G.SetOwnMats(own) then
        lastOwn = own
        notify()
    elseif tries < 6 then
        -- (the character isn't on file yet, just after a first login)
        tries = tries + 1
        scanSoon(10)
    end
end
local pending, deferred = false, false
scanSoon = function(delay)
    if pending then return end
    pending = true
    C_Timer.After(delay or 3, function()
        pending = false
        if InCombatLockdown and InCombatLockdown() then deferred = true return end
        pcall(scan)
    end)
end

do
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
        "PLAYER_REGEN_ENABLED", "GET_ITEM_INFO_RECEIVED" }) do
        pcall(f.RegisterEvent, f, e)
    end
    local started = false
    f:SetScript("OnEvent", function(_, event, id)
        if event == "GET_ITEM_INFO_RECEIVED" then
            -- an answer for a material that was asked about
            if type(id) == "number" and asked[id] and isMat and isMat[id] then
                local v = bindOf(id)
                if v ~= nil then asked[id] = nil end
                if v then
                    notify()
                    scanSoon(3)
                end
            end
        elseif event == "PLAYER_REGEN_ENABLED" then
            if deferred then deferred = false scanSoon(2) end
        elseif event == "PLAYER_ENTERING_WORLD" then
            scanSoon(9)
            if not started then
                started = true
                C_Timer.After(25, GM.Resolve)
            end
        else
            scanSoon(3)
        end
    end)
end
