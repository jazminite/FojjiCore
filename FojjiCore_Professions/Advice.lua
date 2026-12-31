local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever) then return end
local D = Addon.ProfessionData
local AH, R, PG = Addon.Auctions, Addon.Recipes, Addon.ProfGuide
if not (D and D.recipes and AH and R and PG) then return end

-- What to do with an item you hold: keep it, auction it, disenchant it, vendor it, or check its
-- price first. A.For works one item out from prices and saved recipes alone; it draws nothing.
local A = {}
Addon.ProfAdvice = A
local bags, held, questHeld
local scanBags

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end

local DEFAULTS = { merchant = false, margin = 20, floor = 500, keepRoute = true, keepKnown = true, disenchant = true }
local function db()
    FojjiCoreDB = FojjiCoreDB or {}
    local d = FojjiCoreDB.profAdvice
    if type(d) ~= "table" then
        d = {}
        FojjiCoreDB.profAdvice = d
    end
    return d
end
local listeners = {}
function A.OnChange(fn) listeners[#listeners + 1] = fn end
function A.Changed() for _, fn in ipairs(listeners) do pcall(fn) end end
function A.Default(key) return DEFAULTS[key] end
function A.Get(key)
    local v = db()[key]
    if v == nil then return DEFAULTS[key] end
    return v
end
function A.Set(key, value)
    if value == DEFAULTS[key] then value = nil end
    db()[key] = value
    A.Changed()
end
function A.Never(id)
    local n = db().never
    return n ~= nil and n[id] == true
end
function A.SetNever(id, on)
    local d = db()
    d.never = d.never or {}
    d.never[id] = on and true or nil
    A.Changed()
end
function A.NeverList()
    local out = {}
    for id in pairs(db().never or {}) do out[#out + 1] = id end
    table.sort(out)
    return out
end

A.VERDICTS = { "VENDOR", "AUCTION", "DISENCHANT", "CHECK", "KEEP" }
A.LABEL = { KEEP = "Keep", AUCTION = "Auction", DISENCHANT = "Disenchant", VENDOR = "Vendor", CHECK = "Check first" }
A.COLOR = { KEEP = "|cff6fb7ff", AUCTION = "|cffffd27a", DISENCHANT = "|cffc69bff", VENDOR = "|cffc9ccd2", CHECK = "|cffff9640" }
A.RGB = { KEEP = { 0.44, 0.72, 1 }, AUCTION = { 1, 0.82, 0.48 }, DISENCHANT = { 0.78, 0.61, 1 }, VENDOR = { 0.79, 0.8, 0.82 }, CHECK = { 1, 0.59, 0.25 } }

local CUT = 0.95
local STALE = 3 * 86400
local FRESH = 86400
-- soulbound gear this far below your level is taken to be outgrown
local OUTGROWN = 10
local BIND_PICKUP, BIND_QUEST = 1, 4
local WEAPON, ARMOR, RECIPE, QUEST, KEY, MISC = 2, 4, 9, 12, 13, 15
-- things you carry to use: only ever worth a word when the auction house pays well for them
local USE_CLASS = { [0] = true, [1] = true, [5] = true, [6] = true, [11] = true, [15] = true }
local NO_DE_SLOT = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_AMMO = true }

-- tools a profession needs in your bags, and which professions use them
local TOOLS = {
    [5956] = { "blacksmithing", "engineering" },
    [2901] = { "mining" },
    [7005] = { "skinning" },
    [6219] = { "engineering" },
    [10498] = { "engineering" },
    [6218] = { "enchanting" }, [6339] = { "enchanting" }, [11130] = { "enchanting" }, [11145] = { "enchanting" }, [16207] = { "enchanting" },
    [9149] = { "alchemy" },
    [15846] = { "leatherworking" },
}
local FISHING_POLE = 20

local function plain(copper) return AH.Money(copper, true) end

-- what the game says of an item, remembered until the bags change or more item data arrives
local infoCache = {}
local function itemInfo(itemID, link)
    local key = link or itemID
    local hit = infoCache[key]
    if hit then return hit end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not get then return nil end
    local ok, name, _, quality, _, req, _, _, _, slot, _, sell, classID, subID, bind = pcall(get, link or itemID)
    if not ok or type(name) ~= "string" or secret(name) or type(quality) ~= "number" then
        PG.RequestItem(itemID)
        return nil
    end
    if type(sell) ~= "number" or secret(sell) or sell <= 0 then sell = nil end
    hit = { id = itemID, name = name, quality = quality, req = type(req) == "number" and req or 0, slot = slot,
        sell = sell, class = classID, sub = subID, bind = bind }
    infoCache[key] = hit
    return hit
end
A.ItemInfo = itemInfo

-- the random enchantment a link carries ("of the Bear"), nil when it has none
local function suffixOf(link)
    if type(link) ~= "string" or secret(link) then return nil end
    local s = tonumber(link:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d+)"))
    if s and s ~= 0 then return s end
    return nil
end
A.Suffix = suffixOf

-- every material any recipe in the list takes, and the recipe each recipe item teaches
local usesAny, teaches
local function static()
    if usesAny then return end
    usesAny, teaches = {}, {}
    for slug, list in pairs(D.recipes) do
        for _, rec in ipairs(list) do
            local rg = rec.rg or {}
            for i = 1, #rg, 2 do usesAny[rg[i]] = true end
            if rec.b and not teaches[rec.b] then teaches[rec.b] = { rec = rec, slug = slug } end
        end
    end
end
function A.IsMaterial(id) static() return usesAny[id] == true end
function A.Teaches(id) static() return teaches[id] end

local COLOR_WORD = { [0] = "orange", [1] = "yellow", [2] = "green", [3] = "grey", orange = "orange", yellow = "yellow", green = "green", grey = "grey" }
local recIndex = {}
local function recFor(slug, name, spell)
    local ix = recIndex[slug]
    if not ix then
        ix = { n = {}, s = {} }
        for _, rec in ipairs(D.recipes[slug] or {}) do
            if rec.n then ix.n[rec.n] = rec end
            if rec.s then ix.s[rec.s] = rec end
        end
        recIndex[slug] = ix
    end
    return (spell and ix.s[spell]) or (name and ix.n[name]) or nil
end

-- Your characters and what they know, and from that: the materials their recipes take (those that
-- still give skill, and every recipe that could turn a material into something worth more)
-- That part only changes with recipes and skills (base); what hangs on the bags, plans and
-- equipment sets is laid over it each time those change.
local ctx, base
local function baseContext()
    if base then return base end
    static()
    local c = { chars = {}, mats = {} }
    for _, ch in ipairs(R.Chars()) do
        local entry = { name = ch.name, class = ch.class, me = ch.me, profs = {} }
        for profName, e in pairs(R.StoreOf(ch.key)) do
            local p = type(e) == "table" and PG.ForName(profName)
            if p and type(e.list) == "table" then
                local rank = e.rank
                if ch.me then rank = PG.Skill(p.slug) or rank end
                local known = {}
                for _, r in ipairs(e.list) do
                    if r.name then known[r.name] = true end
                    if r.spell then known[r.spell] = true end
                    local rec = recFor(p.slug, r.name, r.spell)
                    if rec and rec.n then known[rec.n] = true end
                    local color = rec and type(rank) == "number" and PG.Color(rec, rank) or COLOR_WORD[r.color or ""]
                    local levels = color ~= nil and color ~= "grey" and color ~= "red"
                    for _, rg in ipairs(r.reagents or {}) do
                        local id, qty = rg[1], rg[2] or 1
                        local m = c.mats[id]
                        if not m then
                            m = { n = 0, who = {}, names = {}, crafts = {} }
                            c.mats[id] = m
                        end
                        if levels then
                            m.n = m.n + 1
                            if not m.who[ch.name] then
                                m.who[ch.name] = true
                                if ch.me then m.me = true else m.names[#m.names + 1] = ch.name end
                            end
                        end
                        m.crafts[#m.crafts + 1] = { r = r, qty = qty, who = ch.name, me = ch.me }
                    end
                end
                entry.profs[p.slug] = { rank = rank, known = known, name = p.name }
            end
        end
        c.chars[#c.chars + 1] = entry
        if ch.me then c.me = entry end
    end
    -- who can disenchant: you, or another character of yours to send it to
    c.enchantMe = PG.Skill("enchanting") ~= nil
    for _, ch in ipairs(c.chars) do
        if not ch.me and ch.profs.enchanting and not c.enchantAlt then c.enchantAlt = ch.name end
    end
    base = c
    return c
end
local function context()
    if ctx then return ctx end
    local b = baseContext()
    local c = { chars = b.chars, mats = b.mats, me = b.me, enchantMe = b.enchantMe, enchantAlt = b.enchantAlt, quest = {} }
    -- hand-ins: the bundles of a Waylaid Crate you hold, what a Craftsman's Writ asks for, and what
    -- an Artisan or specialisation quest you haven't done wants brought
    local function want(id, n, what)
        local q = c.quest[id]
        if not q or n > q.n then c.quest[id] = { n = n, what = what } end
    end
    -- from the bags as scanned and the bank as last seen, not asked of the game item by item
    if not bags then scanBags() end
    local bank = PG.BankCounts and PG.BankCounts() or {}
    local function holds(id)
        local h = held[id]
        return (h and h.count or 0) + (tonumber(bank[id]) or 0)
    end
    for _, crate in ipairs(D.crates or {}) do
        if holds(crate.id) > 0 then
            for _, b in ipairs(crate.bundles or {}) do want(b[1], b[2], Addon.Tr("%s crate"):format(crate.name)) end
        end
    end
    for _, w in ipairs(D.writs or {}) do
        if w.writ and w.item and holds(w.writ) > 0 then want(w.item, 1, "A Craftsman's Writ you hold") end
    end
    local done = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    local function finished(q)
        if not (done and q) then return false end
        local ok, v = pcall(done, q)
        return ok and not secret(v) and v == true
    end
    for slug, ranks in pairs(D.rankQuests or {}) do
        local skill, max = PG.Skill(slug)
        for rank, quest in pairs(ranks) do
            if skill and type(max) == "number" and max < rank and quest[4] and not finished(quest[1]) then
                for _, it in ipairs(quest[4]) do want(it[1], it[2], quest[2]) end
            end
        end
    end
    local SP = Addon.ProfSpecs
    if SP and SP.State and SP.Steps then
        for _, prof in ipairs(D.specs or {}) do
            if PG.Skill(prof.slug) then
                for _, path in ipairs(prof.paths or {}) do
                    if SP.State(prof, path) == "open" then
                        for _, st in ipairs(SP.Steps(path, SP.Side())) do
                            if not finished(st.q) then
                                for _, it in ipairs(st.bring or {}) do want(it[1], it[2], st.name) end
                            end
                        end
                    end
                end
            end
        end
    end
    -- gear you mean to wear: every pick in this character's BiS Manager plans, and every piece of
    -- an equipment set
    c.plan, c.sets = {}, {}
    local Gear = Addon.DJ and Addon.DJ.Gear
    if Gear and Gear.Lists and (not Gear.Enabled or Gear.Enabled()) then
        local ok, all = pcall(Gear.Lists)
        for _, l in ipairs(ok and type(all) == "table" and all or {}) do
            for _, ids in pairs(type(l.picks) == "table" and l.picks or {}) do
                for _, id in pairs(type(ids) == "table" and ids or {}) do
                    if type(id) == "number" and not c.plan[id] then c.plan[id] = type(l.name) == "string" and l.name or "" end
                end
            end
        end
    end
    local ES = C_EquipmentSet
    if ES and ES.GetEquipmentSetIDs and ES.GetItemIDs then
        local ok, ids = pcall(ES.GetEquipmentSetIDs)
        for _, setID in ipairs(ok and type(ids) == "table" and ids or {}) do
            local okN, name = pcall(ES.GetEquipmentSetInfo, setID)
            local okI, list = pcall(ES.GetItemIDs, setID)
            for _, id in pairs(okI and type(list) == "table" and list or {}) do
                if type(id) == "number" and id > 0 and not c.sets[id] then c.sets[id] = okN and type(name) == "string" and not secret(name) and name or "" end
            end
        end
    end
    ctx = c
    return c
end
A.Context = context

-- What your levelling routes still need: each crafting profession you have, from your skill to the
-- top (or to where the Levelling tab's route ends). Routes take a moment to work out, so they are
-- only built when asked for (A.Warm), kept until skills, recipes or prices change, and built again
-- at most every few seconds however often those change.
local route, routeDirty, routeAt, retry = nil, true, 0, false
local function charMemory()
    local all = FojjiCoreDB and FojjiCoreDB.profLast
    local key = R.CharKey and R.CharKey()
    return type(all) == "table" and key and type(all[key]) == "table" and all[key] or {}
end
local function buildRoute()
    local out = {}
    local mem = charMemory()
    local guide = not (FojjiCoreDB and FojjiCoreDB.profRoute == "cost")
    for _, slug in ipairs(PG.Mine()) do
        local p = PG.Prof(slug)
        local skill = PG.Skill(slug)
        if p and not PG.NO_ROUTE[slug] and type(skill) == "number" then
            local to = PG.Cap(slug)
            if mem.levelFor == slug and type(mem.levelTo) == "number" then to = math.min(to, mem.levelTo) end
            if skill < to then
                local ok, r = pcall(PG.Route, slug, math.max(1, skill), to, { plans = true, guide = guide })
                if ok and type(r) == "table" then
                    for _, it in ipairs(r.shopping or {}) do
                        local cur = out[it.id]
                        if not cur or it.n > cur.n then out[it.id] = { n = it.n, prof = p.name, to = to } end
                    end
                end
            end
        end
    end
    return out
end
function A.Warm()
    if route and not routeDirty then return route end
    local now = GetTime()
    if route and now - routeAt < 5 then
        -- built a moment ago: what there is will do, and it is brought up to date shortly
        if not retry and C_Timer and C_Timer.After then
            retry = true
            C_Timer.After(5.2, function()
                retry = false
                if routeDirty then
                    A.Warm()
                    A.Changed()
                end
            end)
        end
        return route
    end
    route, routeDirty, routeAt = buildRoute(), false, now
    return route
end
function A.Route() return route end

local function invalidate(routeToo)
    ctx = nil
    if routeToo then
        base = nil
        routeDirty = true
    end
end
A.Invalidate = invalidate

local function usedText(m)
    local who
    if m.me and #m.names == 0 then who = Addon.Tr("you")
    elseif not m.me and #m.names == 1 then who = m.names[1]
    elseif not m.me and #m.names == 2 then who = Addon.Tr("%s and %s"):format(m.names[1], m.names[2])
    else who = Addon.Tr("your characters") end
    if m.n == 1 then return Addon.Tr("Used in a recipe that can still give %s a skill point."):format(who) end
    return Addon.Tr("%d recipes can still give %s skill points."):format(m.n, who)
end

-- How many of these to keep, and why. elsewhere: how many more you hold that are kept first.
local function keepFor(it, count, elsewhere, bound, c)
    local best, why, short = 0, nil, nil
    local function take(n, w, s)
        n = math.min(count, n)
        if n > best then best, why, short = n, w, s end
    end
    local id = it.id
    local plan, set = c.plan[id], c.sets[id]
    if plan then take(count, plan ~= "" and Addon.Tr("In your BiS plan %s."):format(plan) or "In one of your BiS plans.", "BiS plan") end
    if set then take(count, set ~= "" and Addon.Tr("In your equipment set %s."):format(set) or "In one of your equipment sets.", "equipment set") end
    local t = FojjiCoreDB and FojjiCoreDB.profTrack and FojjiCoreDB.profTrack[id]
    if type(t) == "table" and (tonumber(t.n) or 0) > 0 then
        take(t.n - elsewhere, Addon.Tr("Tracked: you have %d of %d."):format(count + elsewhere, t.n), "tracked")
    end
    if A.Get("keepRoute") and route and route[id] then
        local r = route[id]
        take(r.n - elsewhere, Addon.Tr("Your %s route to %d needs %d."):format(Addon.Tr(r.prof), r.to, r.n), Addon.Tr("%s route"):format(Addon.Tr(r.prof)))
    end
    if A.Get("keepKnown") then
        local m = c.mats[id]
        if m and m.n > 0 then take(count, usedText(m), "known recipes") end
    end
    local q = c.quest[id]
    if q then take(q.n - elsewhere, Addon.Tr("%s needs %d."):format(q.what, q.n), q.what) end
    local tool = TOOLS[id]
    if tool then
        for _, slug in ipairs(tool) do
            if PG.Skill(slug) then
                take(1, Addon.Tr("A tool for %s."):format(PG.Prof(slug).name), "tool")
                break
            end
        end
    elseif it.class == WEAPON and it.sub == FISHING_POLE and PG.Skill("fishing") then
        take(1, "Your fishing pole.", "tool")
    end
    -- a recipe one of your characters could still learn (a soulbound one only helps this character)
    local teach = teaches[id]
    if teach then
        local now, later, laterAt
        for _, ch in ipairs(c.chars) do
            local p = ch.profs[teach.slug]
            if p and (ch.me or not bound) and not (p.known[teach.rec.n] or (teach.rec.s and p.known[teach.rec.s])) then
                local need = teach.rec.k and teach.rec.k[1] or 1
                if type(p.rank) == "number" and p.rank >= need then now = now or ch
                elseif not later then later, laterAt = ch, need end
            end
        end
        local prof = PG.Prof(teach.slug)
        if now then take(1, now.me and "You can learn this now." or Addon.Tr("%s can learn this now."):format(now.name), now.me and "you can learn it" or Addon.Tr("%s can learn it"):format(now.name))
        elseif later then
            take(1, Addon.Tr("%s can learn this at %s %d."):format(later.me and Addon.Tr("You") or later.name, Addon.Tr(prof and prof.name or "skill"), laterAt),
                later.me and Addon.Tr("you can learn it later") or Addon.Tr("%s can learn it later"):format(later.name))
        end
    end
    return best, why, short
end

function A.HasPrices()
    if AH.UseTSM and AH.UseTSM() then return true end
    if AH.AuctionatorLatest and AH.AuctionatorLatest() then return true end
    if (AH.LastScan() or 0) > 0 then return true end
    return _G.Auctionator ~= nil and Auctionator.API ~= nil
end

-- Worth more made into something: the best recipe your characters know that takes this material,
-- when what it sells for (less its other materials) beats selling the material as it is
local function craftHint(id, rawEach, c)
    local m = c.mats[id]
    if not m then return nil end
    local best
    for _, cr in ipairs(m.crafts) do
        local r = cr.r
        if r.item and r.item ~= id and not r.unresolved then
            local sells = R.Sells(r)
            local cost, missing = R.Cost(r)
            local own = AH.Value(id)
            if sells and missing == 0 and own then
                local through = (sells - (cost - own * cr.qty)) / cr.qty
                local gain = through - rawEach
                if gain >= 1 and through > rawEach * 1.05 and (not best or gain > best.gain) then
                    best = { name = r.name, item = r.item, gain = gain, who = cr.who, me = cr.me }
                end
            end
        end
    end
    return best
end

-- The best way to sell n of an item you don't need. nil when there is nothing sensible to say.
local function sellFor(it, link, n, bound, c)
    local id, q = it.id, it.quality
    local res = { sure = true, notes = {}, count = n }
    local vendor = it.sell and it.sell * n or nil
    res.vendor = vendor
    local gear = (it.class == WEAPON or it.class == ARMOR) and it.slot ~= nil and it.slot ~= "" and not NO_DE_SLOT[it.slot]
    local use = USE_CLASS[it.class or -1] and not (it.class == MISC and it.sub == 0)
    local soul = bound == true or it.bind == BIND_PICKUP
    local de, deWho
    if A.Get("disenchant") and gear and (q == 2 or q == 3) then
        local can = c.enchantMe or (not soul and c.enchantAlt ~= nil)
        local v = can and AH.DisenchantValue(id, link)
        if v then
            de = v * CUT * n
            res.disenchant = de
            if not c.enchantMe then deWho = c.enchantAlt end
            -- the table goes by the level needed to wear it; gear with none may give something else
            if it.req <= 0 then
                res.sure = false
                res.notes[#res.notes + 1] = "Disenchant value not confirmed: this has no level requirement."
            end
        end
    end
    local ageNote
    local function verdict(v, value, why)
        res.verdict, res.value, res.why = v, value, why
        if v == "DISENCHANT" and deWho then res.notes[#res.notes + 1] = Addon.Tr("Send it to %s to disenchant."):format(deWho) end
        if ageNote and v ~= "CHECK" then res.notes[#res.notes + 1] = ageNote end
        return res
    end
    if soul then
        -- soulbound gear may be something you still wear: only gear well below your level is
        -- taken to be done with
        if gear and q >= 2 then
            local level = UnitLevel and tonumber(UnitLevel("player")) or 0
            if not (it.req > 0 and level - it.req >= OUTGROWN) then
                res.sure = false
                return verdict("CHECK", nil, "Soulbound gear you may still want.")
            end
            local below = Addon.Tr("Soulbound, and %d levels below you."):format(level - it.req)
            if de and de > (vendor or 0) then return verdict("DISENCHANT", de, below) end
            if vendor then return verdict("VENDOR", vendor, below) end
            return nil
        end
        if vendor and not use then return verdict("VENDOR", vendor, "Soulbound.") end
        return nil
    end
    local p, _, seen, src = AH.Price(id)
    if not p then
        res.sure = false
        if use then return nil end
        if not A.HasPrices() then
            if q >= 1 then return verdict("CHECK", nil, "No auction prices yet.") end
            return nil
        end
        -- anything uncommon or better may be worth far more than a vendor pays
        if q >= 2 then return verdict("CHECK", nil, "Never seen on the auction house.") end
        if usesAny[id] then return verdict("CHECK", nil, "No auction price, and recipes use it.") end
        if vendor then
            res.sure = true
            return verdict("VENDOR", vendor, "No auction price.")
        end
        return nil
    end
    local unit = p
    local avg, days = AH.Average(id)
    if avg and (days or 0) >= 2 and avg < unit then unit = avg end
    local auction = unit * CUT * n
    res.auction = auction
    local age = (src ~= "tsm" and type(seen) == "number" and seen > 0) and (time() - seen) or 0
    if age > FRESH then
        res.sure = false
        ageNote = Addon.Tr("Its auction price was last seen %s."):format(AH.Ago(seen))
    end
    if suffixOf(link) then
        res.sure = false
        res.notes[#res.notes + 1] = "The price is for any version of this item."
    end
    local base = vendor or 0
    local gain = auction - base
    local pays = auction >= base * (1 + (tonumber(A.Get("margin")) or 0) / 100) and gain >= (tonumber(A.Get("floor")) or 0) and auction > 0
    if de and de >= auction and de > base then
        return verdict("DISENCHANT", de, "The dust sells for more than the item.")
    end
    if pays then
        if age > STALE then
            res.sure = false
            return verdict("CHECK", nil, Addon.Tr("Last seen on the auction house %s."):format(AH.Ago(seen)))
        end
        if avg and (days or 0) >= 2 and p > avg * 2 then res.notes[#res.notes + 1] = "Today's price is well above the 7-day average." end
        local e = src == nil and AH.Store().items[id]
        if e and e.n == 0 and not e.atLeast then res.notes[#res.notes + 1] = "None listed now. The price is the last one seen." end
        return verdict("AUCTION", auction, vendor and Addon.Tr("Pays %s more than a vendor."):format(plain(gain)) or "A vendor won't buy it.")
    end
    if de and de > base then return verdict("DISENCHANT", de, "The dust sells for more than a vendor pays.") end
    if vendor and not use then
        if gain > 0 then return verdict("VENDOR", vendor, Addon.Tr("The auction house pays only %s more."):format(plain(gain))) end
        return verdict("VENDOR", vendor, "A vendor pays more than the auction house.")
    end
    return nil
end

-- itemID, its link (for the random enchantment), how many, whether they are soulbound, and how many
-- more you hold elsewhere (default: what bags and bank hold beyond these).
-- Returns nil, or { verdict, count, keep, sell, why, short, value, vendor, auction, disenchant, craft, notes, sure, rest }
-- rest: the advice for what is left over when only some are kept.
function A.For(itemID, link, count, bound, elsewhere)
    if type(itemID) ~= "number" then return nil end
    if not bags then scanBags() end
    count = math.max(1, tonumber(count) or 1)
    local it = itemInfo(itemID, link)
    if not it then return nil end
    if A.Never(itemID) then return nil end
    if it.class == QUEST or it.class == KEY or it.bind == BIND_QUEST then return nil end
    -- the bags also say when something is for a quest or starts one
    if questHeld and questHeld[itemID] then return nil end
    local c = context()
    if it.quality == 0 then
        if not it.sell then return nil end
        return { id = itemID, verdict = "VENDOR", count = count, sell = count, keep = 0, value = it.sell * count, vendor = it.sell * count,
            why = "Junk.", notes = {}, sure = true, junk = true }
    end
    if elsewhere == nil then
        local have = PG.Have(itemID) or 0
        elsewhere = math.max(0, have - count)
    end
    local keep, why, short = keepFor(it, count, elsewhere, bound, c)
    local left = count - keep
    local rest = left > 0 and sellFor(it, link, left, bound, c) or nil
    if rest and rest.verdict ~= "DISENCHANT" and rest.verdict ~= "KEEP" then
        local each = math.max(it.sell or 0, (rest.auction or 0) / left)
        rest.craft = craftHint(itemID, each, c)
    end
    if keep > 0 then
        local out = { id = itemID, verdict = "KEEP", count = count, keep = keep, sell = left, why = why, short = short, notes = {}, sure = true }
        out.vendor = it.sell and it.sell * count or nil
        if rest then
            rest.id, rest.keep, rest.sell, rest.surplus = itemID, 0, left, true
            out.rest = rest
        end
        return out
    end
    if not rest then return nil end
    rest.id, rest.keep, rest.sell = itemID, 0, left
    return rest
end

-- one short line: the verdict and what it brings. bare: leave the money out (a line above has it)
function A.Short(adv, bare)
    if not adv then return nil end
    local v = adv.verdict
    local text = A.COLOR[v] .. A.LABEL[v] .. "|r"
    if v == "KEEP" then
        if adv.rest then
            text = text .. " " .. adv.keep .. ", " .. A.COLOR[adv.rest.verdict] .. A.LABEL[adv.rest.verdict]:lower() .. "|r " .. adv.sell
        end
        if adv.short then text = text .. "  |cff8a8f98" .. adv.short .. "|r" end
    elseif adv.value and not bare then
        text = text .. "  " .. AH.Money(adv.value)
    end
    return text
end

-- what is in your bags: one entry for each item (each version of an item, soulbound apart from not)
scanBags = function()
    local C = C_Container
    local list, byKey, index = {}, {}, {}
    questHeld = {}
    if C and C.GetContainerNumSlots and C.GetContainerItemInfo then
        for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
            local ok, n = pcall(C.GetContainerNumSlots, bag)
            for slot = 1, (ok and tonumber(n) or 0) do
                local ok2, info = pcall(C.GetContainerItemInfo, bag, slot)
                local id = ok2 and type(info) == "table" and info.itemID
                if type(id) == "number" and not secret(id) then
                    if C.GetContainerItemQuestInfo then
                        local okQ, qi = pcall(C.GetContainerItemQuestInfo, bag, slot)
                        if okQ and type(qi) == "table" and (qi.isQuestItem or qi.questID) then questHeld[id] = true end
                    end
                    local link = info.hyperlink
                    if type(link) ~= "string" or secret(link) then link = nil end
                    local isBound = info.isBound == true
                    local stack = tonumber(info.stackCount) or 1
                    local key = id .. ":" .. (suffixOf(link) or 0) .. (isBound and ":b" or "")
                    local e = byKey[key]
                    if not e then
                        e = { id = id, link = link, count = 0, bound = isBound, slots = {}, noValue = info.hasNoValue == true }
                        byKey[key] = e
                        list[#list + 1] = e
                    end
                    e.count = e.count + stack
                    e.slots[#e.slots + 1] = { bag, slot, stack }
                    local h = index[id]
                    if not h then
                        h = { count = 0, bound = true }
                        index[id] = h
                    end
                    h.count = h.count + stack
                    if not isBound then h.bound = false end
                    h.link = h.link or link
                end
            end
        end
    end
    bags, held = list, index
end
function A.Bags()
    if not bags then scanBags() end
    return bags
end
function A.Held(id)
    if not held then scanBags() end
    return held[id]
end

-- Everything you hold with advice on it, one row for each thing to do: a stack you only need part
-- of gives a Keep row and a row for the rest. withBank adds this character's bank as last seen.
function A.List(withBank)
    -- plans and equipment sets may have changed since the last look
    ctx = nil
    A.Warm()
    local rows = {}
    local function add(e, adv, where)
        if not adv then return end
        local it = itemInfo(e.id, e.link)
        local base = { id = e.id, link = e.link, name = it and it.name or PG.ItemName(e.id), quality = it and it.quality or 1,
            class = it and it.class, slot = it and it.slot, bound = e.bound, where = where, slots = e.slots }
        local function row(a, n)
            local r = {}
            for k, v in pairs(base) do r[k] = v end
            r.advice, r.count, r.verdict, r.value = a, n, a.verdict, a.value
            rows[#rows + 1] = r
            return r
        end
        if adv.verdict == "KEEP" then
            row(adv, adv.keep)
            if adv.rest then row(adv.rest, adv.sell).part = true end
        else
            row(adv, adv.count)
        end
    end
    local banked = PG.BankCounts and PG.BankCounts() or {}
    local bank = withBank and banked or nil
    for _, e in ipairs(A.Bags()) do
        -- bank stock is kept first, so what the bags hold beyond the need can go
        local inBank = tonumber(banked[e.id]) or 0
        local elsewhere = inBank
        if not withBank then elsewhere = math.max(0, (held[e.id] and held[e.id].count or 0) + inBank - e.count) end
        add(e, A.For(e.id, e.link, e.count, e.bound, elsewhere), "bags")
    end
    if bank then
        for id, n in pairs(bank) do
            if type(id) == "number" and type(n) == "number" and n > 0 then
                add({ id = id, count = n }, A.For(id, nil, n, nil, 0), "bank")
            end
        end
    end
    return rows
end

-- whole stacks a vendor should have: { rows = { row... }, total, count }. Greys are left to the
-- auto-sell when that is on.
function A.VendorList()
    local out = { rows = {}, total = 0, count = 0 }
    local autoGrey = Addon.Vendor and Addon.Vendor.SellOn and Addon.Vendor.SellOn()
    for _, r in ipairs(A.List(false)) do
        local a = r.advice
        if r.verdict == "VENDOR" and not r.part and r.slots and a.value and a.value > 0 and not (a.junk and autoGrey) then
            out.rows[#out.rows + 1] = r
            out.total = out.total + a.value
            out.count = out.count + 1
        end
    end
    table.sort(out.rows, function(x, y)
        if x.value ~= y.value then return x.value > y.value end
        return x.name < y.name
    end)
    return out
end

-- which of your other characters know a recipe item's recipe, or could learn it
function A.RecipeWho(itemID)
    local teach = A.Teaches(itemID)
    if not teach then return nil end
    local c = context()
    local knows, can, later = {}, {}, {}
    local need = teach.rec.k and teach.rec.k[1] or 1
    for _, ch in ipairs(c.chars) do
        local p = ch.profs[teach.slug]
        if p and not ch.me then
            local name = R.ClassText(ch.name, ch.class)
            if p.known[teach.rec.n] or (teach.rec.s and p.known[teach.rec.s]) then knows[#knows + 1] = name
            elseif type(p.rank) == "number" and p.rank >= need then can[#can + 1] = name
            else later[#later + 1] = name end
        end
    end
    if #knows + #can + #later == 0 then return nil end
    return { knows = knows, can = can, later = later, need = need, rec = teach.rec, slug = teach.slug }
end

local events = CreateFrame("Frame")
events:RegisterEvent("BAG_UPDATE_DELAYED")
pcall(events.RegisterEvent, events, "SKILL_LINES_CHANGED")
pcall(events.RegisterEvent, events, "QUEST_TURNED_IN")
pcall(events.RegisterEvent, events, "EQUIPMENT_SETS_CHANGED")
pcall(events.RegisterEvent, events, "PLAYER_LOGIN")
local soon
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        -- routes are only worked out ahead of time when the tooltip line wants them
        if C_Timer and C_Timer.After then
            C_Timer.After(8, function()
                local TT = Addon.Tooltips
                if TT and TT.IsOn("sellAdvice") and not (InCombatLockdown and InCombatLockdown()) then A.Warm() end
            end)
        end
        return
    end
    bags, held = nil, nil
    wipe(infoCache)
    invalidate(event ~= "BAG_UPDATE_DELAYED")
    if soon then return end
    soon = true
    C_Timer.After(0.3, function()
        soon = nil
        A.Changed()
    end)
end)
R.OnChange(function() invalidate(true) A.Changed() end)
if PG.OnItemInfo then PG.OnItemInfo(function() wipe(infoCache) end) end
AH.OnChange(function()
    if AH.Scanning() then return end
    invalidate(true)
    A.Changed()
end)

if Addon.Tooltips then
    local TT = Addon.Tooltips
    local function names(list)
        if #list <= 3 then return table.concat(list, ", ") end
        return Addon.Tr("%s and %d more"):format(list[1] .. ", " .. list[2], #list - 2)
    end
    -- one line, and only on things in your bags; the money is left out when the line above has it
    TT.Register({ key = "sellAdvice", group = "Items", order = 13, kind = "item", default = false,
        label = "Sell or keep advice",
        add = function(tooltip, item)
            local h = A.Held(item.id)
            if not h then return end
            if not route and not (InCombatLockdown and InCombatLockdown()) then A.Warm() end
            local adv = A.For(item.id, item.link or h.link, h.count, h.bound)
            if not adv then return end
            local bare = (adv.verdict == "AUCTION" and TT.IsOn("ahPrice") and h.count == 1)
                or (adv.verdict == "DISENCHANT" and TT.IsOn("deValue") and h.count == 1)
            local text = A.Short(adv, bare)
            if h.count > 1 and adv.verdict ~= "KEEP" and adv.value and not bare then text = text .. "  |cff8a8f98" .. Addon.Tr("for %d"):format(h.count) .. "|r" end
            return TT.Line(tooltip, "Advice", text)
        end })
    TT.Register({ key = "recipeWho", group = "Items", order = 41, kind = "item", default = true,
        label = "Recipes your characters know",
        add = function(tooltip, item)
            local w = A.RecipeWho(item.id)
            if not w then return end
            local bits = {}
            if #w.knows > 0 then bits[#bits + 1] = "|cff8a8f98" .. Addon.Tr("Known by") .. "|r " .. names(w.knows) end
            if #w.can > 0 then bits[#bits + 1] = "|cff66dd77" .. Addon.Tr("Can learn:") .. "|r " .. names(w.can) end
            if #w.later > 0 then bits[#bits + 1] = ("|cffffd27a%s|r "):format(Addon.Tr("At %d:"):format(w.need)) .. names(w.later) end
            return TT.Line(tooltip, "Your characters", table.concat(bits, "   "))
        end })
end
