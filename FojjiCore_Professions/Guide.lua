local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever) then return end
local D = Addon.ProfessionData
if not (D and D.recipes) then return end

local PG = {}
Addon.ProfGuide = PG
local AH, R = Addon.Auctions, Addon.Recipes
PG.NPC_SPOTS = D.npcSpots or {}
PG.NPC_BY_NAME = D.npcByName or {}

local bySlug, byName = {}, {}
for _, p in ipairs(D.profs) do bySlug[p.slug] = p; byName[p.name:lower()] = p end
function PG.Prof(slug) return bySlug[slug] end
function PG.Profs() return D.profs end
local sorted, browse = {}, {}
function PG.Recipes(slug)
    if sorted[slug] then return sorted[slug] end
    local list = {}
    for i, rec in ipairs(D.recipes[slug] or {}) do list[i] = rec end
    table.sort(list, function(a, b)
        local la, lb = a.k and a.k[1] or 999, b.k and b.k[1] or 999
        if la ~= lb then return la < lb end
        return (a.n or "") < (b.n or "")
    end)
    sorted[slug] = list
    return list
end
-- Recipes the game added after our list was made: read from your own profession window, so they
-- still show in Browse (with no skill levels, as those aren't known). Not used for levelling routes.
local saved
function PG.Extra(slug)
    local p = bySlug[slug]
    local got = p and saved and saved(p)
    local out = {}
    if not (got and got.list) then return out end
    local have, blank = {}, {}
    for _, rec in ipairs(D.recipes[slug] or {}) do
        if rec.n then have[rec.n] = true end
        if rec.s then have[rec.s] = true end
        -- ours, but with its materials not known yet
        if rec.rg and #rec.rg == 0 then
            if rec.n then blank[rec.n] = rec end
            if rec.s then blank[rec.s] = rec end
        end
    end
    for _, e in ipairs(got.list) do
        -- the materials of a recipe we know only by name come from the profession window
        local fill = blank[e.name] or (e.spell and blank[e.spell])
        if fill and not e.unresolved and type(e.reagents) == "table" and #e.reagents > 0 then
            for _, r in ipairs(e.reagents) do fill.rg[#fill.rg + 1] = r[1] fill.rg[#fill.rg + 1] = r[2] end
            if e.item and not fill.i then fill.i = e.item end
            blank[e.name] = nil
            if e.spell then blank[e.spell] = nil end
        end
        if type(e.name) == "string" and not have[e.name] and not (e.spell and have[e.spell]) then
            local rg = {}
            for _, r in ipairs(e.reagents or {}) do rg[#rg + 1] = r[1] rg[#rg + 1] = r[2] end
            out[#out + 1] = { s = e.spell, n = e.name, i = e.item, c = e.made and math.max(1, math.floor(e.made + 0.5)) or 1, rg = rg, extra = true, unresolved = e.unresolved }
            have[e.name] = true
        end
    end
    table.sort(out, function(a, b) return a.n < b.n end)
    return out
end
-- Include recipes learned from the profession window even when browsing a different trade.
local makers
function PG.MakersOf(itemID)
    if not makers then
        makers = {}
        local function add(slug, list)
            for _, rec in ipairs(list) do
                if rec.i then
                    rec.slug = rec.slug or slug
                    makers[rec.i] = makers[rec.i] or {}
                    table.insert(makers[rec.i], rec)
                end
            end
        end
        for slug, list in pairs(D.recipes) do
            if browse[slug] then
                add(slug, browse[slug])
            else
                -- Extra also fills missing material lists from this character's saved recipes.
                local extra = PG.Extra(slug)
                add(slug, list)
                add(slug, extra)
            end
        end
    end
    return makers[itemID] or {}
end

function PG.BrowseRecipes(slug)
    if browse[slug] then return browse[slug] end
    local list = {}
    for i, rec in ipairs(PG.Recipes(slug)) do list[i] = rec end
    for _, rec in ipairs(PG.Extra(slug)) do list[#list + 1] = rec end
    browse[slug] = list
    return list
end
if R and R.OnChange then R.OnChange(function() wipe(browse) makers = nil end) end
PG.GATHERING = { herbalism = true, skinning = true, fishing = true }
PG.NO_ROUTE = { herbalism = true, mining = true, skinning = true, fishing = true }

-- Only listen for items this module is waiting for. Unrelated item events are
-- common during an auction scan and must not invalidate every profession view.
local asked, itemListeners = {}, {}
local itemWatch, expiry, due
function PG.OnItemInfo(fn) itemListeners[#itemListeners + 1] = fn end
local function stopIfReady()
    if next(asked) then return end
    itemWatch:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    if expiry then expiry:Cancel() expiry = nil end
end
local function expireItems()
    expiry = nil
    local now = GetTime()
    for id, deadline in pairs(asked) do
        if deadline <= now then asked[id] = nil end
    end
    if next(asked) then expiry = C_Timer.NewTimer(15, expireItems) else stopIfReady() end
end
local function itemsReady()
    due = nil
    for _, fn in ipairs(itemListeners) do pcall(fn) end
end
local function itemReceived(_, _, id, success)
    if type(id) ~= "number" or (issecretvalue and issecretvalue(id)) or not asked[id] then return end
    asked[id] = nil
    stopIfReady()
    if due or (issecretvalue and issecretvalue(success)) or success == false then return end
    due = true
    C_Timer.After(0.3, itemsReady)
end
function PG.RequestItem(id)
    if not (C_Item and C_Item.RequestLoadItemDataByID) then return end
    if type(id) ~= "number" or (issecretvalue and issecretvalue(id)) or id <= 0 or asked[id] then return end
    if not itemWatch then
        itemWatch = CreateFrame("Frame")
        itemWatch:SetScript("OnEvent", itemReceived)
    end
    if not expiry then
        itemWatch:RegisterEvent("GET_ITEM_INFO_RECEIVED")
        -- Some requests never get an answer. Allow a later lookup to retry.
        expiry = C_Timer.NewTimer(15, expireItems)
    end
    asked[id] = GetTime() + 15
    local ok, result = pcall(C_Item.RequestLoadItemDataByID, id)
    if not ok or (issecretvalue and issecretvalue(result)) or result == false then
        asked[id] = nil
        stopIfReady()
    end
end
function PG.ItemName(id)
    if not id then return "?" end
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
    if type(name) == "string" and name ~= "" then return name end
    local d = D.items and D.items[id]
    if d and d[1] then return d[1] end
    PG.RequestItem(id)
    return "item " .. id
end
function PG.ItemQuality(id)
    local d = D.items and D.items[id]
    return d and d[2] or 1
end
local PROF_ICON = { alchemy = 136240, blacksmithing = 136241, enchanting = 136244, engineering = 136243, herbalism = 136246,
    leatherworking = 133611, mining = 136248, skinning = 134366, tailoring = 136249, cooking = 133971, ["first-aid"] = 135966, fishing = 136245 }
PG.PROF_ICON = PROF_ICON
function PG.ItemIcon(id, slug)
    local icon
    if id then
        local ok, v = pcall(function() return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id)) end)
        icon = ok and v or nil
    end
    if (not icon or icon == 134400) and slug then return PROF_ICON[slug] or 134400 end
    return icon or 134400
end
function PG.ItemText(id)
    local q = PG.ItemQuality(id)
    local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    local hex = c and c.hex or "|cffffffff"
    return hex .. PG.ItemName(id) .. "|r"
end

-- materials every trade supplies vendor sells. They cost what the vendor asks (four times what
-- a vendor pays for them), unless the auction house happens to be cheaper.
local VENDOR_SOLD = {
    [2320] = true, [2321] = true, [4291] = true, [8343] = true, [14341] = true, -- threads
    [2324] = true, [2325] = true, [2604] = true, [2605] = true, [4340] = true, [4341] = true,
    [4342] = true, [6260] = true, [6261] = true, [10290] = true, -- bleach and dyes
    [4289] = true, [2880] = true, [3466] = true, -- salt, flux
    [3371] = true, [3372] = true, [8925] = true, [18256] = true, -- vials
    [4470] = true, [11291] = true, [6217] = true, -- simple wood, star wood, copper rod
    [4399] = true, [4400] = true, -- wooden and heavy stock
    [2678] = true, [2692] = true, [3713] = true, [159] = true, [1179] = true, -- spices, water, milk
}
PG.VENDOR_SOLD = VENDOR_SOLD
function PG.Price(id)
    local v, kind
    if AH then v, kind = AH.Value(id) end
    if VENDOR_SOLD[id] then
        local d = D.items and D.items[id]
        local learned = FojjiCoreDB and FojjiCoreDB.vendorPrices and FojjiCoreDB.vendorPrices[id]
        local shop = learned or (d and d[3] and d[3] > 0 and d[3] * 4) or nil
        if shop and (not v or shop <= v) then return shop, "vendor" end
    end
    if v then return v, kind end
    local d = D.items and D.items[id]
    if d and d[3] and d[3] > 0 then return d[3] * 4, "guess" end
    return nil
end

function PG.CraftCost(rec)
    local total, missing, guessed = 0, 0, false
    local rg = rec.rg or {}
    for i = 1, #rg, 2 do
        local v, kind = PG.Price(rg[i])
        if v then total = total + v * rg[i + 1] else missing = missing + 1 end
        if kind == "guess" then guessed = true end
    end
    -- some of its materials couldn't be read, or aren't known yet: the cost isn't known
    if rec.unresolved or #rg == 0 then missing = missing + 1 end
    return total, missing, guessed
end

-- the better of the auction house (after the 5% cut) and a vendor; the second value says which
function PG.Sells(rec, useBuyout)
    if not (AH and rec.i) then return nil end
    if AH.BestSale then return AH.BestSale(rec.i, rec.c or 1, useBuyout) end
    local p = AH.Price(rec.i)
    return p and p * (rec.c or 1) * 0.95, p and "ah" or nil
end

function PG.Color(rec, skill)
    local k = rec.k
    if not (k and skill) then return nil end
    if k[4] and skill >= k[4] then return "grey" end
    if k[3] and skill >= k[3] then return "green" end
    if k[2] and skill >= k[2] then return "yellow" end
    if k[1] and skill >= k[1] then return "orange" end
    return "red"
end
function PG.Chance(rec, skill)
    local k = rec.k
    if not k or not k[1] or skill < k[1] then return 0 end
    if not k[4] then return 0 end
    local yellow, grey = k[2] or k[1], k[4]
    if skill >= grey then return 0 end
    if skill < yellow then return 1 end
    if grey <= yellow then return 1 end
    return (grey - skill) / (grey - yellow)
end
PG.COLORS = { orange = "|cffff8040", yellow = "|cffffff00", green = "|cff40bf40", grey = "|cff808080", red = "|cffff3030" }
-- the colour steps as they really play out. Some recipes are learnt already yellow or green (the
-- game's data puts their yellow or green point below the learn level), so a step under the learn
-- level is folded into it: the learn level shows in the colour it actually starts at.
function PG.Bands(rec)
    local k = rec.k or {}
    local out = {}
    if not k[1] then return out end
    local names = { "orange", "yellow", "green", "grey" }
    out[1] = { name = "learn", color = PG.Color(rec, k[1]) or "orange", value = k[1] }
    for i = 2, 4 do
        if k[i] and k[i] > k[1] then out[#out + 1] = { name = names[i], color = names[i], value = k[i] } end
    end
    return out
end
function PG.Levels(rec)
    local out = {}
    for _, b in ipairs(PG.Bands(rec)) do out[#out + 1] = PG.COLORS[b.color] .. b.value .. "|r" end
    return table.concat(out, " ")
end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local bySkillLine = {}
for _, p in ipairs(D.profs) do if p.id then bySkillLine[p.id] = p end end

-- the game's own name and skill for a profession, found by its skill line ID, so it works on
-- every client language. Names learned this way are also matched by PG.ForName.
local localName = {}
local function fromGame(p)
    if not (p and p.id and GetProfessions and GetProfessionInfo) then return nil end
    local slots = { GetProfessions() }
    for i = 1, select("#", GetProfessions()) do
        local idx = slots[i]
        if idx then
            local name, _, rank, max, _, _, line = GetProfessionInfo(idx)
            if line == p.id and type(name) == "string" and not secret(name) then
                localName[p.slug] = name
                byName[name:lower()] = p
                return name, (not secret(rank)) and rank or nil, (not secret(max)) and max or nil
            end
        end
    end
    return nil
end

-- the saved recipes for a profession, under the English or the game's own name
saved = function(p)
    if not (p and R) then return nil end
    local got = R.Get(p.name)
    if got then return got end
    local loc = localName[p.slug] or fromGame(p)
    return loc and R.Get(loc) or nil
end

function PG.ForName(name)
    if not name then return nil end
    local p = byName[name:lower()]
    if p then return p end
    -- a name in the client's language we haven't seen yet: look the character's professions up once
    for _, q in ipairs(D.profs) do if not localName[q.slug] then fromGame(q) end end
    return byName[name:lower()]
end

-- A live recipe can have different quantities after a hotfix. Update only
-- exact matches with a complete set of ingredients from our own book.
local function readQuantities(prof)
    local p = prof and PG.ForName(prof)
    local got = p and R.Get(prof)
    if not (got and got.list) then return end
    local bySpell, byName = {}, {}
    for _, entry in ipairs(got.list) do
        if not entry.unresolved and entry.reagents and #entry.reagents > 0 then
            if entry.spell then bySpell[entry.spell] = entry
            elseif entry.name and entry.item then byName[entry.name] = entry end
        end
    end
    local changed
    for _, rec in ipairs(D.recipes[p.slug] or {}) do
        local entry = bySpell[rec.s] or byName[rec.n]
        local rg = rec.rg
        if entry and rg and #rg == #entry.reagents * 2 and (entry.spell or rec.i == entry.item) then
            local amounts, match = {}, true
            for _, row in ipairs(entry.reagents) do
                if not row[1] or amounts[row[1]] or type(row[2]) ~= "number" or row[2] < 1 then match = false break end
                amounts[row[1]] = row[2]
            end
            for j = 1, #rg, 2 do if not amounts[rg[j]] then match = false break end end
            if match then
                for j = 1, #rg, 2 do
                    local n = amounts[rg[j]]
                    if rg[j + 1] ~= n then rg[j + 1], changed = n, true end
                end
            end
        end
    end
    if changed and Addon.GuildMats then Addon.GuildMats.QuantitiesChanged() end
end
if R and R.OnChange then R.OnChange(readQuantities) end

-- the set is the same until the saved recipes change, so it is built once and handed out again
local spellNames, knownCache = {}, {}
if R and R.OnChange then R.OnChange(function() wipe(knownCache) end) end
function PG.Known(slug)
    local p = bySlug[slug]
    local hit = knownCache[slug]
    if hit then return hit, true end
    local set = {}
    local got = saved(p)
    -- by name, and by spell too, so a recipe whose name reads differently in the game still counts
    local bySpell = spellNames[slug]
    if not bySpell then
        bySpell = {}
        for _, rec in ipairs(D.recipes[slug] or {}) do if rec.s and rec.n then bySpell[rec.s] = rec.n end end
        spellNames[slug] = bySpell
    end
    for _, rec in ipairs(got and got.list or {}) do
        if rec.name then set[rec.name] = true end
        if rec.spell and bySpell[rec.spell] then set[bySpell[rec.spell]] = true end
    end
    if got then knownCache[slug] = set end
    return set, got ~= nil
end

function PG.Skill(slug)
    local p = bySlug[slug]
    if not p then return nil end
    local got = saved(p)
    local rank, max = got and got.rank, got and got.max
    local name, r, m = fromGame(p)
    if name and type(r) == "number" then return r, m end
    if GetNumSkillLines and GetSkillLineInfo then
        local n = GetNumSkillLines()
        local want = localName[p.slug] or p.name
        for i = 1, type(n) == "number" and n or 0 do
            local nm, header, _, rr, _, _, mm = GetSkillLineInfo(i)
            if not header and (nm == p.name or nm == want) then rank, max = rr, mm break end
        end
    end
    return rank, max
end

PG.CAP = 300
function PG.Cap(slug)
    local _, max = PG.Skill(slug)
    return math.max(PG.CAP, type(max) == "number" and max or 0)
end

function PG.Mine()
    local out = {}
    for _, p in ipairs(D.profs) do if PG.Skill(p.slug) then out[#out + 1] = p.slug end end
    return out
end

local function faction()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Horde" and "H" or "A"
end
PG.Faction = faction

-- which side a vendor serves, where the source data leaves it open (faction towns and capitals);
-- vendors not listed here serve both sides
local VENDOR_SIDE = {
    ["Alexandra Bolero"] = "alliance",
    ["Amy Davenport"] = "alliance",
    ["Androd Fadran"] = "alliance",
    ["Bombus Finespindle"] = "alliance",
    ["Catherine Leland"] = "alliance",
    ["Clyde Ranthal"] = "alliance",
    ["Corporal Bluth"] = "alliance",
    ["Dalria"] = "alliance",
    ["Darian Singh"] = "alliance",
    ["Drac Roughcut"] = "alliance",
    ["Drake Lindgren"] = "alliance",
    ["Elynna"] = "alliance",
    ["Fyldan"] = "alliance",
    ["Mythrin'dir"] = "alliance",
    ["Saenorion"] = "alliance",
    ["Vaean"] = "alliance",
    ["Emrul Riknussun"] = "alliance",
    ["Gearcutter Cogspinner"] = "alliance",
    ["Tansy Puddlefizz"] = "alliance",
    ["Tilli Thistlefuzz"] = "alliance",
    ["Outfitter Eric"] = "alliance",
    ["Wulmort Jinglepocket"] = "alliance",
    ["Erika Tate"] = "alliance",
    ["Jessara Cordell"] = "alliance",
    ["Jillian Tanner"] = "alliance",
    ["Kaita Deepforge"] = "alliance",
    ["Kendor Kabonka"] = "alliance",
    ["Khole Jinglepocket"] = "alliance",
    ["Fradd Swiftgear"] = "alliance",
    ["Wenna Silkbeard"] = "alliance",
    ["Gina MacGregor"] = "alliance",
    ["Gloria Femmel"] = "alliance",
    ["Gretta Ganter"] = "alliance",
    ["Hammon Karwn"] = "alliance",
    ["Jannos Ironwill"] = "alliance",
    ["Narj Deepslice"] = "alliance",
    ["Harlown Darkweave"] = "alliance",
    ["Heldan Galesong"] = "alliance",
    ["Laird"] = "alliance",
    ["Mavralyn"] = "alliance",
    ["Valdaron"] = "alliance",
    ["Helenia Olden"] = "alliance",
    ["Janet Hommers"] = "alliance",
    ["Jennabink Powerseam"] = "alliance",
    ["Stuart Fleming"] = "alliance",
    ["Khara Deepwater"] = "alliance",
    ["Lardan"] = "alliance",
    ["Ulthaan"] = "alliance",
    ["Danielle Zipstitch"] = "alliance",
    ["Sheri Zipstitch"] = "alliance",
    ["Lohgan Eva"] = "alliance",
    ["Lindea Rabonne"] = "alliance",
    ["Micha Yance"] = "alliance",
    ["Nessa Shadowsong"] = "alliance",
    ["Nyoma"] = "alliance",
    ["Pratt McGrubben"] = "alliance",
    ["Rann Flamespinner"] = "alliance",
    ["Tharynn Bouden"] = "alliance",
    ["Vivianna"] = "alliance",
    ["Harggan"] = "alliance",
    ["Nioma"] = "alliance",
    ["Truk Wildbeard"] = "alliance",
    ["Leonard Porter"] = "alliance",
    ["Malygen"] = "alliance",
    ["Namdo Bizzfizzle"] = "alliance",
    ["Kriggon Talsone"] = "alliance",
    ["Werg Thickblade"] = "horde",
    ["Abigail Shiel"] = "horde",
    ["Martine Tramblay"] = "horde",
    ["Constance Brisboise"] = "horde",
    ["Andrew Hilbert"] = "horde",
    ["Killian Sanatha"] = "horde",
    ["Lilly"] = "horde",
    ["Daniel Bartlett"] = "horde",
    ["Joseph Moore"] = "horde",
    ["Lizbeth Cromwell"] = "horde",
    ["Millie Gregorian"] = "horde",
    ["Nardstrum Copperpinch"] = "horde",
    ["Ronald Burch"] = "horde",
    ["Thaddeus Webb"] = "horde",
    ["Borya"] = "horde",
    ["Kithas"] = "horde",
    ["Shankys"] = "horde",
    ["Sovik"] = "horde",
    ["Sumi"] = "horde",
    ["Tamar"] = "horde",
    ["Xen'to"] = "horde",
    ["Penney Copperpinch"] = "horde",
    ["Mahu"] = "horde",
    ["Naal Mistrunner"] = "horde",
    ["Nata Dawnstrider"] = "horde",
    ["Sewa Mistrunner"] = "horde",
    ["Seersa Copperpinch"] = "horde",
    ["Harn Longcast"] = "horde",
    ["Wunna Darkmane"] = "horde",
    ["Grimtak"] = "horde",
    ["Zansoa"] = "horde",
    ["Zargh"] = "horde",
    ["Wrahk"] = "horde",
    ["Tari'qa"] = "horde",
    ["Tarban Hearthgrain"] = "horde",
    ["Jun'ha"] = "horde",
    ["Keena"] = "horde",
    ["Tunkk"] = "horde",
    ["Banalash"] = "horde",
    ["Gharash"] = "horde",
    ["Balai Lok'Wein"] = "horde",
    ["Deneb Walker"] = "alliance",
    ["Shandrina"] = "alliance",
    ["Ghok'kah"] = "horde",
    ["Ogg'marr"] = "horde",
    ["Jandia"] = "horde",
    ["Jangdor Swiftstrider"] = "horde",
    ["Sheendra Tallgrass"] = "horde",
    ["Kulwia"] = "horde",
    ["Uthok"] = "horde",
    ["Nerrist"] = "horde",
    ["Vharr"] = "horde",
    ["Wik'Tar"] = "horde",
    ["Yonada"] = "horde",
    ["Muuran"] = "horde",
    ["Wulan"] = "horde",
    ["Kireena"] = "horde",
    ["Mallen Swain"] = "horde",
    ["Derak Nightfall"] = "horde",
    ["Christoph Jeffcoat"] = "horde",
    ["Otho Moji'ko"] = "horde",
    ["Jazzrik"] = "horde",
}
PG.VENDOR_SIDE = VENDOR_SIDE

-- the zone a map spot really sits in: some spots are stored on a neighbouring zone's map (a Crossroads
-- vendor on the Durotar map, Auberdine on the Felwood map), so the stored zone name can be wrong
local trueZone = {}
function PG.TrueZone(map, x, y)
    if not (map and x and y and C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos
        and C_Map.GetMapInfoAtPosition and C_Map.GetMapInfo and CreateVector2D) then return nil end
    local key = map .. ":" .. x .. ":" .. y
    local hit = trueZone[key]
    if hit ~= nil then return hit or nil end
    trueZone[key] = false
    local ok, cont, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
    if not (ok and cont and world) then return nil end
    local info, guard = C_Map.GetMapInfo(map), 0
    while info and info.mapType and info.mapType > 2 and info.parentMapID and info.parentMapID > 0 and guard < 6 do
        info = C_Map.GetMapInfo(info.parentMapID)
        guard = guard + 1
    end
    if not (info and info.mapType == 2) then return nil end
    local okP, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, world, info.mapID)
    if not (okP and pos) then return nil end
    local cx, cy = pos.x, pos.y
    if pos.GetXY then cx, cy = pos:GetXY() end
    local okI, at = pcall(C_Map.GetMapInfoAtPosition, info.mapID, cx, cy)
    if okI and at and at.mapType == 3 and type(at.name) == "string" then
        trueZone[key] = at.name
        return at.name
    end
    return nil
end

local SRC_WORD = { drop = "Drops from", vendor = "Sold by", quest = "Quest", object = "Found in", fishing = "Fished up in", pickpocket = "Pickpocketed from" }
local WORLD_CUT = 1
local function sourceSide(s)
    local side = s[7]
    if s[1] == "vendor" and (not side or side == "both") then return VENDOR_SIDE[s[3]] or side end
    return side
end
function PG.Sources(rec)
    local out, seen, who, kinds = {}, {}, {}, {}
    if not rec.src then return out, who, kinds end
    local mine = faction() == "H" and "horde" or "alliance"
    local strong, weak, world = 0, 0, false
    for i, s in ipairs(rec.src) do
        if s[1] == "world" then world = true
        elseif s[1] == "drop" then
            local p = rec.odds and rec.odds[i] or s[5]
            if p and p < WORLD_CUT then weak = weak + 1 else strong = strong + 1 end
        end
    end
    local folded = world and (weak >= 3 or strong == 0)
    for i, s in ipairs(rec.src) do
        local kind, _, name, zone, chance, price, side, extra, cost, rep = s[1], s[2], s[3], s[4], rec.odds and rec.odds[i] or s[5], s[6], sourceSide(s), s[8], s[9], s[10]
        local skip = folded and kind == "drop" and chance and chance < WORLD_CUT
        local npc0 = s[2] or (name and PG.NPC_BY_NAME[name])
        local spot0 = npc0 and PG.NPC_SPOTS[npc0]
        if spot0 then zone = PG.TrueZone(spot0[1], spot0[2], spot0[3]) or zone end
        local key = (kind or "") .. (name or "") .. (zone or "")
        if not skip and not seen[key] and (not side or side == "both" or side == mine) then
            seen[key] = true
            local line
            if kind == "world" then
                line = "World drop" .. (extra and strong > 0 and (" |cff8a8f98(" .. extra .. " creatures, including:)|r") or "")
            else
                line = Addon.Tr(SRC_WORD[kind] or kind or "?") .. " " .. (name or "?")
                if zone then line = line .. " |cff8a8f98(" .. zone .. ")|r" end
                if chance then line = line .. ("  |cff8a8f98%s%%|r"):format(chance >= 10 and ("%.0f"):format(chance) or ("%.2g"):format(chance)) end
                if price and AH then line = line .. "  " .. AH.Money(price) end
                if kind == "vendor" and extra == 1 then line = line .. "  |cff8a8f98" .. Addon.Tr("limited stock") .. "|r" end
                if cost then line = line .. "  |cffe6c86e" .. cost .. "|r" end
                if rep then line = line .. " |cff8a8f98" .. Addon.Tr("at %s"):format(Addon.Tr(rep:match("^%a+") or rep)) .. "|r" end
            end
            out[#out + 1] = line
            kinds[#out] = { kind = kind, name = name, zone = zone, price = price, chance = chance, limited = (kind == "vendor" and extra == 1) or nil, cost = cost, rep = rep }
            local npc = s[2] or (name and PG.NPC_BY_NAME[name])
            local spot = npc and PG.NPC_SPOTS[npc]
            who[#out] = spot and { map = spot[1], x = spot[2], y = spot[3], name = name, zone = zone } or false
        end
    end
    return out, who, kinds
end

-- what getting a recipe costs and where: the trainer's fee, or the cheapest vendor of your side,
-- else the auction house. Returns the price (or nil), the source picked, and PG.Sources' lists.
function PG.PlanPrice(rec, priceOnly)
    if rec.m == "t" then return rec.cost, nil, {}, {}, {} end
    if priceOnly then
        local mine = faction() == "H" and "horde" or "alliance"
        local price
        for _, s in ipairs(rec.src or {}) do
            if s[1] == "vendor" and s[6] and (not price or s[6] < price) then
                local side = sourceSide(s)
                if not side or side == "both" or side == mine then price = s[6] end
            end
        end
        return price or (rec.b and AH and AH.Price(rec.b))
    end
    local lines, who, kinds = PG.Sources(rec)
    kinds = kinds or {}
    local pick, price, first
    for i = 1, #(lines or {}) do
        local k = kinds[i]
        if k then
            first = first or i
            if k.kind == "vendor" and k.price and (not price or k.price < price) then pick, price = i, k.price end
        end
    end
    local fromAH
    if not price and rec.b and AH then
        price = AH.Price(rec.b)
        fromAH = price ~= nil
    end
    return price, pick or first, lines or {}, who or {}, kinds, fromAH
end

local RECIPE_WORD = { Schematic = true, Plans = true, Pattern = true, Formula = true, Recipe = true, Manual = true, Design = true }
local SRC_SHORT = { drop = "Drop", vendor = "Vendor", quest = "Quest", object = "Object", fishing = "Fishing", pickpocket = "Pickpocket", world = "World drop" }
-- one recipe to get, ready to show: its name without the "Plans:" kind of prefix, where it comes
-- from in a few words, the price, the map spot of that source, and every source in full
function PG.PlanLine(rec)
    local nm = rec.n
    if rec.b then
        local bn = PG.ItemName(rec.b)
        if bn and not bn:find("^item %d") then nm = bn:gsub("^(%a+): ", function(w) return RECIPE_WORD[w] and "" or nil end) end
    end
    local price, pick, lines, who, kinds, fromAH = PG.PlanPrice(rec)
    local sub, kind
    if rec.m == "t" then sub, kind = "Trainer", "trainer"
    elseif fromAH then sub, kind = "Auction house", "ah"
    else
        local k = pick and kinds[pick]
        if k then
            kind = k.kind
            sub = (SRC_SHORT[k.kind] or k.kind or "?") .. ((k.kind ~= "world" and k.zone) and (" · " .. k.zone) or "")
        elseif lines[1] and lines[1]:find("^World drop") then
            sub, kind = SRC_SHORT.world, "world"
        end
    end
    -- the picked source in a few words, without its price (shown beside it) or stock notes
    local short
    local k = pick and kinds[pick]
    if k and k.kind ~= "world" then
        short = (SRC_WORD[k.kind] or k.kind or "?") .. " " .. (k.name or "?") .. (k.zone and (" |cff8a8f98(" .. k.zone .. ")|r") or "")
        if k.chance then short = short .. ("  |cff8a8f98%s%%|r"):format(k.chance >= 10 and ("%.0f"):format(k.chance) or ("%.2g"):format(k.chance)) end
        if k.rep then short = short .. " |cff8a8f98" .. Addon.Tr("at %s"):format(Addon.Tr(k.rep:match("^%a+") or k.rep)) .. "|r" end
    end
    return { name = nm, sub = sub, kind = kind, price = price, fromAH = fromAH, spot = pick and who[pick] or nil, lines = lines, short = short }
end

-- one word for where a recipe comes from, for a list column: the easiest source of your side
local SOURCE_RANK = { vendor = 1, quest = 2, object = 3, drop = 4, pickpocket = 5, fishing = 6, world = 7 }
function PG.SourceWord(rec)
    if rec.m == "t" then return "Trainer", "trainer" end
    if rec.m == "a" then return Addon.TrAs("Start", "place"), "start" end
    local mine = faction() == "H" and "horde" or "alliance"
    local best
    for _, s in ipairs(rec.src or {}) do
        local side = sourceSide(s)
        if (not side or side == "both" or side == mine) and SOURCE_RANK[s[1]] and (not best or SOURCE_RANK[s[1]] < SOURCE_RANK[best]) then best = s[1] end
    end
    if best then return SRC_SHORT[best] or best, best end
    if rec.b and AH and AH.Price(rec.b) then return "Auction", "ah" end
    return "Recipe", "recipe"
end

-- can this character get the recipe at all: a trainer, a source of its side, or the auction house
function PG.Gettable(rec)
    if rec.m == "t" or rec.m == "a" then return true end
    if PG.PlanEase(rec) then return true end
    return rec.b and AH and AH.Price(rec.b) ~= nil or false
end

function PG.LearnText(rec)
    if rec.extra then return "Read from your profession window." end
    if rec.m == "a" then return "Known when you learn the profession" end
    if rec.m == "t" then return "Trainer" .. (rec.cost and rec.cost > 0 and AH and ("  " .. AH.Money(rec.cost)) or "") end
    if rec.m == "b" then
        if not rec.b and rec.src and rec.src[1] and rec.src[1][1] == "quest" then return "Quest reward" end
        local t = Addon.Tr("Learnt from %s"):format(rec.b and PG.ItemText(rec.b) or Addon.Tr("a recipe"))
        if rec.rp then
            local STAND = { [4] = "Friendly", [5] = "Honored", [6] = "Revered", [7] = "Exalted" }
            -- the newer call first: the older one is gone from the 12.x client
            local fname
            if C_Reputation and C_Reputation.GetFactionDataByID then
                local ok, d = pcall(C_Reputation.GetFactionDataByID, rec.rp[1])
                fname = ok and type(d) == "table" and d.name or nil
            end
            if type(fname) ~= "string" and GetFactionInfoByID then fname = GetFactionInfoByID(rec.rp[1]) end
            if issecretvalue and issecretvalue(fname) then fname = nil end
            local stand = Addon.Tr(STAND[rec.rp[2]] or "rep")
            t = t .. "  |cff8a8f98(" .. (type(fname) == "string" and Addon.Tr("%s with %s"):format(stand, fname) or stand) .. ")|r"
        end
        return t
    end
    return "Unknown"
end

local BRACKETS = { 75, 150, 225, 300 }
PG.BRACKETS = BRACKETS
PG.BRACKET_NAME = { [75] = "Apprentice", [150] = "Journeyman", [225] = "Expert", [300] = "Artisan" }
function PG.Bracket(skill)
    for _, b in ipairs(BRACKETS) do if (skill or 0) < b then return b end end
    return 300
end

local function worldPos(map, x, y)
    if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D and map and x and y) then return nil end
    local ok, inst, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not (ok and inst and pos) then return nil end
    local px, py = pos.x, pos.y
    if pos.GetXY then px, py = pos:GetXY() end
    return inst, px, py
end

local function playerPos()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local map = C_Map.GetBestMapForUnit("player")
    local p = map and C_Map.GetPlayerMapPosition(map, "player")
    if not p then return nil end
    local x, y = p.x, p.y
    if p.GetXY then x, y = p:GetXY() end
    return worldPos(map, x, y)
end

local ZONE_POS = {
    ["Teldrassil"] = { "K", 43, 10 }, ["Darnassus"] = { "K", 40, 12 }, ["Darkshore"] = { "K", 47, 23 }, ["Moonglade"] = { "K", 53, 15 },
    ["Winterspring"] = { "K", 62, 20 }, ["Felwood"] = { "K", 50, 28 }, ["Ashenvale"] = { "K", 48, 37 }, ["Azshara"] = { "K", 64, 32 },
    ["Stonetalon Mountains"] = { "K", 37, 43 }, ["The Barrens"] = { "K", 55, 52 }, ["Durotar"] = { "K", 63, 45 }, ["Orgrimmar"] = { "K", 62, 39 },
    ["Desolace"] = { "K", 33, 55 }, ["Mulgore"] = { "K", 47, 62 }, ["Thunder Bluff"] = { "K", 45, 59 }, ["Feralas"] = { "K", 33, 70 },
    ["Dustwallow Marsh"] = { "K", 62, 65 }, ["Thousand Needles"] = { "K", 52, 73 }, ["Tanaris"] = { "K", 62, 84 }, ["Un'Goro Crater"] = { "K", 47, 82 },
    ["Silithus"] = { "K", 33, 82 }, ["Kalimdor"] = { "K", 50, 50 },
    ["Tirisfal Glades"] = { "E", 40, 22 }, ["Undercity"] = { "E", 42, 25 }, ["Silverpine Forest"] = { "E", 37, 32 }, ["Western Plaguelands"] = { "E", 47, 22 },
    ["Eastern Plaguelands"] = { "E", 56, 20 }, ["Hillsbrad Foothills"] = { "E", 43, 38 }, ["Alterac Mountains"] = { "E", 45, 32 }, ["Arathi Highlands"] = { "E", 53, 36 },
    ["The Hinterlands"] = { "E", 58, 30 }, ["Wetlands"] = { "E", 50, 47 }, ["Dun Morogh"] = { "E", 43, 57 }, ["Ironforge"] = { "E", 45, 55 },
    ["Loch Modan"] = { "E", 54, 55 }, ["Badlands"] = { "E", 55, 63 }, ["Searing Gorge"] = { "E", 46, 64 }, ["Burning Steppes"] = { "E", 48, 69 },
    ["Redridge Mountains"] = { "E", 55, 73 }, ["Elwynn Forest"] = { "E", 46, 75 }, ["Stormwind City"] = { "E", 42, 72 }, ["Westfall"] = { "E", 40, 80 },
    ["Duskwood"] = { "E", 46, 81 }, ["Swamp of Sorrows"] = { "E", 57, 79 }, ["Blasted Lands"] = { "E", 58, 86 }, ["Stranglethorn Vale"] = { "E", 45, 90 },
    ["Deadwind Pass"] = { "E", 51, 82 },
}
PG.ZONE_POS = ZONE_POS

function PG.MyZone()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetMapInfo) then return nil end
    local info = C_Map.GetMapInfo(C_Map.GetBestMapForUnit("player") or 0)
    local guard = 0
    while info and guard < 6 do
        if info.name and ZONE_POS[info.name] then return info.name end
        info = info.parentMapID and info.parentMapID > 0 and C_Map.GetMapInfo(info.parentMapID) or nil
        guard = guard + 1
    end
    return nil
end

local CROSSINGS = {
    { { 50, 47 }, { 47, 23 }, "A" },
    { { 50, 47 }, { 62, 65 }, "A" },
    { { 45, 93 }, { 60, 50 }, "B" },
    { { 40, 22 }, { 62, 39 }, "H" },
    { { 43, 88 }, { 62, 39 }, "H" },
}
local function dist(a, b) return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end

local function zoneDistance(a, b, side)
    local pa, pb = ZONE_POS[a], ZONE_POS[b]
    if not (pa and pb) then return nil end
    local A, B = { pa[2], pa[3] }, { pb[2], pb[3] }
    if pa[1] == pb[1] then return dist(A, B) end
    local best
    for _, c in ipairs(CROSSINGS) do
        if c[3] == "B" or c[3] == side then
            local fromPort, toPort = pa[1] == "E" and c[1] or c[2], pa[1] == "E" and c[2] or c[1]
            local d = dist(A, fromPort) + 15 + dist(toPort, B)
            if not best or d < best then best = d end
        end
    end
    return best
end

-- rough travel distance from where you are to a zone, nil when either end is unknown
function PG.ZoneDist(zone)
    local here = PG.MyZone()
    return here and zone and zoneDistance(here, zone, faction()) or nil
end

PG.CRAFT_RANKS = { alchemy = true, blacksmithing = true, enchanting = true, engineering = true, leatherworking = true, tailoring = true }
-- which trainers teach a recipe, from what each trainer teaches (D.teaches: npc -> "spell,spell,...")
local taughtBy
function PG.TaughtBy(spell)
    if not taughtBy then
        taughtBy = {}
        for npc, list in pairs(D.teaches or {}) do
            for id in tostring(list):gmatch("%d+") do
                id = tonumber(id)
                taughtBy[id] = taughtBy[id] or {}
                taughtBy[id][npc] = true
            end
        end
    end
    return spell and taughtBy[spell]
end

-- What a profession trainer really offers, read from its window when you talk to it: npc -> { spell = true }.
-- A trainer seen in game is only listed for the recipes it showed.
-- The first version's lists left out recipes you already knew, so they only count for recipes you don't.
local function seenTrainers()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profTrainerSeen2 = FojjiCoreDB.profTrainerSeen2 or {}
    return FojjiCoreDB.profTrainerSeen2
end
local function seenOld() return FojjiCoreDB and FojjiCoreDB.profTrainerSeen or {} end
-- whether you know a recipe, by its spell
local function knowsSpell(slug, spell)
    if IsPlayerSpell then
        local ok, r = pcall(IsPlayerSpell, spell)
        if ok and r then return true end
    end
    local known = PG.Known and PG.Known(slug)
    if not known then return false end
    for _, rec in ipairs(D.recipes[slug] or {}) do
        if rec.s == spell then return known[rec.n] and true or false end
    end
    return false
end
-- what a trainer seen in game says about a recipe: true (teaches it), false (doesn't), nil (not known)
local function seenSays(npc, spell, slug, unknown)
    local full = seenTrainers()[npc]
    if full then return full[spell] and true or false end
    local part = seenOld()[npc]
    if part then
        if part[spell] then return true end
        if unknown then return false end
    end
    return nil
end
PG.SeenTrainers = seenTrainers
function PG.ReadTrainer(npc)
    if not (npc and GetNumTrainerServices and GetTrainerServiceInfo and C_TooltipInfo and C_TooltipInfo.GetTrainerService) then return end
    local saved = {}
    if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
        for _, kind in ipairs({ "available", "unavailable", "used" }) do
            saved[kind] = GetTrainerServiceTypeFilter(kind) and true or false
            if not saved[kind] then pcall(SetTrainerServiceTypeFilter, kind, true) end
        end
    end
    local got, n = {}, 0
    for i = 1, GetNumTrainerServices() or 0 do
        local _, _, kind = GetTrainerServiceInfo(i)
        if kind ~= "header" then
            local ok, data = pcall(C_TooltipInfo.GetTrainerService, i)
            local id = ok and type(data) == "table" and tonumber(data.id)
            if id then got[id] = true n = n + 1 end
        end
    end
    -- the list only counts when the learnt ones showed too; otherwise a known recipe would look untaught
    local complete = true
    if GetTrainerServiceTypeFilter then
        for _, kind in ipairs({ "available", "unavailable", "used" }) do
            if not GetTrainerServiceTypeFilter(kind) then complete = false end
        end
    end
    for kind, value in pairs(saved) do if not value then pcall(SetTrainerServiceTypeFilter, kind, false) end end
    if n > 0 and complete then seenTrainers()[npc] = got end
    return n
end
do
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("TRAINER_SHOW")
    ev:SetScript("OnEvent", function()
        if not (IsTradeskillTrainer and IsTradeskillTrainer()) then return end
        local guid = UnitGUID and UnitGUID("npc")
        local npc = type(guid) == "string" and tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
        if not npc then return end
        C_Timer.After(0.3, function() pcall(PG.ReadTrainer, npc) end)
    end)
end

-- the skill a crafting trainer wants before they'll teach you: a Master Tailor (up to 300) turns you away
-- below 200, as the trainers below them do 75 lower
local RANK_MIN = { [150] = 50, [225] = 125, [300] = 200, [375] = 275 }
function PG.RankMin(max) return max and RANK_MIN[max] or nil end

-- The trainers the guides name for a recipe (D.guideTrainers): set of npcs, and the skill each wants
-- before teaching you (50 for the first trainers you move on to, 125 from 140, 200 from 200).
local PART_MIN = { [0] = 0, [75] = 50, [150] = 125, [225] = 200 }
local function partMin(a) return PART_MIN[a] or (a >= 200 and 200 or (a >= 140 and 125 or 50)) end
-- the parts a profession's recipes are taught in, from who teaches each rank (D.rankTrainers). Crafting
-- trainers teach the recipes of their own rank; secondary trainers teach every recipe up to 225, and the
-- Artisan quest givers the ones past it. Gathering trainers teach every rank, so they need no parts.
local rankParts = {}
local function partsFor(slug)
    if rankParts[slug] ~= nil then return rankParts[slug] or nil end
    local r = D.rankTrainers and D.rankTrainers[slug]
    local parts
    if r and PG.CRAFT_RANKS[slug] then
        parts = {}
        local lo = 0
        for _, b in ipairs(BRACKETS) do
            if r[b] then parts[#parts + 1] = { lo, b, r[b] } end
            lo = b
        end
    elseif r and D.rankBooks and D.rankBooks[slug] then
        parts = { { 0, 225, r[150] or r[75] or {} } }
        if r[300] then parts[2] = { 225, 300, r[300] } end
    end
    parts = parts or (D.guideTrainers and D.guideTrainers[slug])
    rankParts[slug] = parts or false
    return parts
end
local guideWho = {}
function PG.GuideTrainers(slug, spell)
    if not spell then return nil end
    local key = slug .. ":" .. spell
    if guideWho[key] ~= nil then return guideWho[key] or nil, guideWho[key .. "m"] end
    local parts = partsFor(slug)
    local found, mins = false, {}
    if parts then
        -- where the recipe sits: its guide step, else its own level
        local at
        for _, g in ipairs(D.guides and D.guides[slug] or {}) do
            for _, m in ipairs(g[3]) do if m[1] == spell and not at then at = g[1] end end
            for _, m in ipairs(g[4] or {}) do if m[1] == spell and not at then at = g[1] end end
        end
        if not at then
            for _, rec in ipairs(D.recipes[slug] or {}) do
                if rec.s == spell and rec.k then at = rec.k[1] break end
            end
        end
        -- each trainer's skill need: the first part they're named in
        local need = {}
        for _, part in ipairs(parts) do
            for _, npc in ipairs(part[3]) do if not need[npc] then need[npc] = partMin(part[1]) end end
        end
        local only = D.guideTrainerOnly and D.guideTrainerOnly[spell]
        if only then
            found = {}
            for _, npc in ipairs(only) do found[npc] = true mins[npc] = need[npc] end
        elseif at then
            for _, part in ipairs(parts) do
                if at >= part[1] and at < part[2] then
                    found = {}
                    for _, npc in ipairs(part[3]) do found[npc] = true mins[npc] = partMin(part[1]) end
                end
            end
        end
    end
    guideWho[key] = found
    guideWho[key .. "m"] = mins
    return found or nil, mins
end

-- The skill you can first learn a trainer recipe at: its own level, or later when only higher-rank
-- trainers teach it (Black Mageweave Shoulders is a 190 recipe, but only Master Tailors teach it,
-- and they want 200). Recipes with no trainer list keep their own level.
local trainerById, learnAt = nil, {}
-- A trainer can offer more than one rank. A rank's own minimum still applies
-- when learning that rank, but their earlier recipes are available sooner.
local function recipeMinimum(slug, npc, max)
    local ranks = D.rankTrainers and D.rankTrainers[slug]
    if ranks and PG.CRAFT_RANKS[slug] then
        for _, b in ipairs(BRACKETS) do
            if b >= max then break end
            for _, id in ipairs(ranks[b] or {}) do
                if npc == id then return RANK_MIN[b] or 0 end
            end
        end
    end
    return RANK_MIN[max] or 0
end
function PG.LearnAt(slug, rec)
    local base = rec and rec.k and rec.k[1] or 1
    if not (rec and rec.m == "t" and rec.s and PG.CRAFT_RANKS[slug]) then return base end
    local key = slug .. ":" .. rec.s
    if learnAt[key] then return learnAt[key] end
    if not trainerById then
        trainerById = {}
        for _, t in ipairs(D.trainers or {}) do trainerById[t[1]] = t end
    end
    local side = faction()
    local who, gMin = PG.TaughtBy(rec.s), nil
    if not who then who, gMin = PG.GuideTrainers(slug, rec.s) end
    local best
    for npc in pairs(who or {}) do
        local t = trainerById[npc]
        local lacks = D.trainerLacks and D.trainerLacks[npc]
        local max = t and t[4] and t[4][slug]
        if max and (t[3] == "B" or t[3] == side) and not (lacks and lacks[rec.s]) then
            local m = (gMin and gMin[npc]) or recipeMinimum(slug, npc, max)
            if not best or m < best then best = m end
        end
    end
    local v = math.max(base, best or 0)
    learnAt[key] = v
    return v
end

-- the trainers for a rank, or with a recipe's spell, the ones known to teach that recipe (D.teaches,
-- from each trainer's list on Wowhead's Forever pages)
function PG.Trainers(slug, need, spell, noGuide)
    local side = faction()
    local here = PG.MyZone()
    local out = {}
    -- a rank learnt from a book: the vendors who sell it (Expert First Aid)
    local book = not spell and need and D.rankBooks and D.rankBooks[slug] and D.rankBooks[slug][need]
    if book then
        local names = {}
        for name, id in pairs(D.npcByName or {}) do names[id] = name end
        for _, id in ipairs(book[3]) do
            local name = names[id]
            local s = D.npcSpots and D.npcSpots[id]
            local vs = name and VENDOR_SIDE[name]
            if name and (not vs or vs == (side == "A" and "alliance" or "horde")) then
                local e = { id = id, name = name, max = need, book = book[1], bookName = book[2], map = s and s[1], x = s and s[2], y = s and s[3] }
                e.zone = s and (PG.TrueZone(s[1], s[2], s[3]) or (C_Map and C_Map.GetMapInfo and (C_Map.GetMapInfo(s[1]) or {}).name)) or nil
                if here and e.zone then e.dist = zoneDistance(here, e.zone, side) end
                out[#out + 1] = e
            end
        end
        return out
    end
    local gMin
    local only = PG.TaughtBy(spell)
    if spell and not only then
        -- no list of who teaches it: the trainers of the part of the guide it sits in
        local g, m = PG.GuideTrainers(slug, spell)
        if g then only, gMin = g, m end
    elseif not spell and need and not noGuide and D.rankTrainers and D.rankTrainers[slug] and D.rankTrainers[slug][need] then
        -- a rank's trainers: the ones known to teach that rank on Forever
        only, gMin = {}, {}
        for _, npc in ipairs(D.rankTrainers[slug][need]) do only[npc] = true gMin[npc] = PG.RankMin(need) or 0 end
    elseif not spell and need and not noGuide then
        -- a rank's trainers: the ones the guides name for that rank (Expert Alchemy is taught in
        -- Darnassus, Artisan in Feralas), when the guides name any
        local parts = D.guideTrainers and D.guideTrainers[slug]
        for _, part in ipairs(parts or {}) do
            if part[2] <= need and part[2] > need - 75 then
                only, gMin = {}, {}
                for _, npc in ipairs(part[3]) do only[npc] = true gMin[npc] = PG.RankMin(need) or 0 end
            end
        end
    end
    -- Only extrapolate from another trainer of the same rank when the recipe's
    -- own list is unknown. An observation applies to that particular NPC.
    local rankHas, says
    local listed = spell and PG.TaughtBy(spell)
    if spell then
        rankHas, says = {}, {}
        local unknown = not knowsSpell(slug, spell)
        for _, t in ipairs(D.trainers or {}) do
            local max = t[4] and t[4][slug]
            if max then
                local v = seenSays(t[1], spell, slug, unknown)
                local lacks = D.trainerLacks and D.trainerLacks[t[1]]
                if v == nil and lacks and lacks[spell] then v = false end
                says[t[1]] = v
                if v == true then rankHas[max] = true
                elseif v == false and rankHas[max] == nil then rankHas[max] = false end
            end
        end
    end
    for _, t in ipairs(D.trainers or {}) do
        local max = t[4] and t[4][slug]
        local v = says and says[t[1]]
        if v == false then max = nil
        elseif not listed and max and v == nil and rankHas and rankHas[max] == false then max = nil end
        if max and (v == true or only and only[t[1]] or (not only and max >= (need or 0))) and (t[3] == "B" or t[3] == side) then
            local detail = D.trainerDetails and D.trainerDetails[t[1]]
            local zone = (slug == "enchanting" and t[8]) or PG.TrueZone(t[5], t[6], t[7]) or t[8]
            local min = (D.trainerMin and D.trainerMin[t[1]]) or (gMin and gMin[t[1]]) or (spell and recipeMinimum(slug, t[1], max)) or PG.RankMin(max)
            local e = { id = t[1], name = t[2], max = max, min = min, map = t[5], x = t[6], y = t[7],
                zone = (detail and detail.zone) or zone, note = detail and detail.note, pin = detail and detail.pin }
            if here and zone then e.dist = zoneDistance(here, zone, side) end
            out[#out + 1] = e
        end
    end
    -- crafting ranks list the trainers of exactly that rank (the Expert card shows Expert trainers, not
    -- Artisans); Apprentice has no trainers of its own, so the Journeyman trainers who teach it stand in.
    -- Gathering and secondary trainers teach every rank up to theirs, so they're listed wherever they can teach.
    -- none of the trainers we know teach it: fall back to the rank's trainers rather than none
    if spell and not listed and #out == 0 then return PG.Trainers(slug, need) end
    if not spell and only and not noGuide and #out == 0 then return PG.Trainers(slug, need, nil, true) end
    if need and not only and #out > 0 and PG.CRAFT_RANKS[slug] then
        local lowest
        for _, e in ipairs(out) do if not lowest or e.max < lowest then lowest = e.max end end
        local kept = {}
        for _, e in ipairs(out) do if e.max == lowest then kept[#kept + 1] = e end end
        out = kept
    end
    local skill = spell and PG.CRAFT_RANKS[slug] and (PG.Skill(slug) or 0)
    table.sort(out, function(a, b)
        if skill then
            local aReady, bReady = (a.min or 0) <= skill, (b.min or 0) <= skill
            if aReady ~= bReady then return aReady end
            if not aReady and a.min ~= b.min then return a.min < b.min end
            if (a.pin ~= nil) ~= (b.pin ~= nil) then return not a.pin end
        end
        if (a.dist ~= nil) ~= (b.dist ~= nil) then return a.dist ~= nil end
        if a.dist and b.dist and a.dist ~= b.dist then return a.dist < b.dist end
        if (a.map ~= nil) ~= (b.map ~= nil) then return a.map ~= nil end
        if (a.zone or "") ~= (b.zone or "") then return (a.zone or "") < (b.zone or "") end
        return a.name < b.name
    end)
    return out
end

-- a spot the game's map pin accepts: some maps (cities on some clients) refuse pins, so the spot
-- moves onto the zone around it
function PG.Pinnable(map, x, y)
    if not (C_Map and C_Map.CanSetUserWaypointOnMap) then return map, x, y end
    local ok, can = pcall(C_Map.CanSetUserWaypointOnMap, map)
    if ok and can then return map, x, y end
    if not (C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D and C_Map.GetMapInfo) then return nil end
    local okW, cont, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not (okW and cont and world) then return nil end
    local info = C_Map.GetMapInfo(map)
    local p, guard = info and info.parentMapID, 0
    while p and p > 0 and guard < 6 do
        guard = guard + 1
        local okC, canP = pcall(C_Map.CanSetUserWaypointOnMap, p)
        if okC and canP then
            local okP, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, world, p)
            if okP and pos then
                local px, py = pos:GetXY()
                if px and px > 0 and px < 1 and py > 0 and py < 1 then return p, px, py end
            end
        end
        local up = C_Map.GetMapInfo(p)
        p = up and up.parentMapID
    end
    return nil
end

function PG.Pin(t)
    if not (t and t.map and t.x) then return false end
    local map, x, y = PG.Pinnable(t.map, t.x / 100, t.y / 100)
    if not map then
        Addon.Print(Addon.Tr("Map pins can't be set on %s here."):format(t.zone or Addon.Tr("that map")))
        return false
    end
    t = { map = map, x = x * 100, y = y * 100, name = t.pin or t.name, zone = t.zone }
    local DJ = Addon.DJ
    if DJ and DJ.Pins and DJ.Pins.WaypointAt then
        local ok, done = pcall(DJ.Pins.WaypointAt, t.map, x, y, t.name, true)
        if ok and done then
            Addon.Print(Addon.Tr("Map pin set: %s, %s (%.1f, %.1f)"):format(t.name, t.zone or "?", t.x, t.y))
            return true
        end
    end
    local allowed = not (C_Map and C_Map.CanSetUserWaypointOnMap) or C_Map.CanSetUserWaypointOnMap(t.map)
    if allowed and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(t.map, x, y))
        if ok then
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true) end
            Addon.Print(Addon.Tr("Map pin set: %s, %s (%.1f, %.1f)"):format(t.name, t.zone or "?", t.x, t.y))
            return true
        end
    end
    Addon.Print("Map pins can't be set on that map here.")
    return false
end

function PG.PlanEase(rec)
    local best
    local mine = faction() == "H" and "horde" or "alliance"
    for i, s in ipairs(rec.src or {}) do
        local kind, chance, side = s[1], rec.odds and rec.odds[i] or s[5], sourceSide(s)
        if not side or side == "both" or side == mine then
            local e
            if kind == "vendor" then e = (s[9] or s[10] or rec.rp) and 1.4 or 1.15
            elseif kind == "quest" then e = 1.3
            elseif kind == "object" or kind == "fishing" or kind == "pickpocket" then e = 2
            elseif kind == "drop" then e = (chance and chance >= 5) and 1.6 or (chance and chance >= 1) and 2.5 or 4
            elseif kind == "world" then e = 4 end
            if e and (not best or e < best) then best = e end
        end
    end
    return best
end

local COOLDOWN = { [18560] = true, [17187] = true, [11479] = true, [11480] = true, [25146] = true, [1317279] = true }
for id = 17559, 17566 do COOLDOWN[id] = true end
function PG.Cooldown(rec)
    return COOLDOWN[rec.s] == true
end

-- What can give a skill point right now, cheapest point first: the recipes you know, and trainer
-- recipes you could learn at this skill. A point costs the materials less what a vendor pays for
-- the craft (the one sale that is certain), over the chance of a point. Also how many of your
-- recipes sit in each colour.
function PG.BestNow(slug, skill)
    local out, counts = {}, { orange = 0, yellow = 0, green = 0, grey = 0 }
    if type(skill) ~= "number" then return out, counts, false end
    local known, haveList = PG.Known(slug)
    for _, rec in ipairs(PG.Recipes(slug)) do
        local isKnown = known[rec.n] == true
        local color = PG.Color(rec, skill)
        if isKnown and color and counts[color] then counts[color] = counts[color] + 1 end
        local chance = PG.Chance(rec, skill)
        if chance > 0 and rec.rg and #rec.rg > 0 and not PG.Cooldown(rec) then
            local can = isKnown or (not haveList and rec.m == "a") or (rec.m == "t" and PG.LearnAt(slug, rec) <= skill)
            if can then
                local cost, missing, guessed = PG.CraftCost(rec)
                local each = rec.i and AH and AH.VendorSell(rec.i)
                local sells = each and each * (rec.c or 1) or 0
                out[#out + 1] = { rec = rec, chance = chance, cost = cost, sells = sells, missing = missing, guessed = guessed, known = isKnown, color = color,
                    per = missing == 0 and (cost - sells) / chance or nil }
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.per ~= nil) ~= (b.per ~= nil) then return a.per ~= nil end
        if a.per and b.per and a.per ~= b.per then return a.per < b.per end
        if a.known ~= b.known then return a.known end
        return (a.rec.n or "") < (b.rec.n or "")
    end)
    return out, counts, haveList
end

function PG.Route(slug, from, to, opts)
    opts = opts or {}
    local list = PG.Recipes(slug)
    local known = PG.Known(slug)
    local makes = {}
    for _, rec in ipairs(list) do
        if rec.i and rec.rg and #rec.rg > 0 and (rec.m ~= "b" or known[rec.n]) and not PG.Cooldown(rec) then
            local c, miss = PG.CraftCost(rec)
            local each = miss == 0 and c / (rec.c or 1) or nil
            local selfUse = false
            for i = 1, #rec.rg, 2 do if rec.rg[i] == rec.i then selfUse = true end end
            -- something this profession can make: crafted unless buying it is clearly cheaper.
            -- When its materials have no price yet, it still counts as craftable.
            local old = makes[rec.i]
            if not selfUse and (not old or (each and (not old.each or each < old.each))) then
                makes[rec.i] = { rec = rec, each = each }
            end
        end
    end
    -- materials the levelling guide says to make yourself (bolts of cloth for Tailoring, cured
    -- hides for Leatherworking): when following the guide, those are always crafted
    local guideMakes = {}
    if opts.guide and D.guideCrafts and D.guideCrafts[slug] then
        for _, id in ipairs(D.guideCrafts[slug]) do guideMakes[id] = true end
    end
    local function unit(id)
        local v, kind = PG.Price(id)
        local mk = makes[id]
        -- following a guide: craft what the guide says to craft and buy the rest, as it does.
        -- Cheapest route: craft whenever that's cheaper (a guessed price never beats crafting).
        local craft
        if opts.guide then craft = guideMakes[id] or not v
        else craft = not v or kind == "guess" or not mk or not mk.each or mk.each < v end
        if mk and craft then
            local each = mk.each or v
            return each, "make", each
        end
        if not v then return nil end
        local w = v
        if kind == "guess" then w = v * (((PG.ItemQuality(id) or 1) >= 3) and 6 or 2.5) end
        return v, kind, w
    end
    local function costOf(rec)
        local total, weigh, missing, guessed = 0, 0, 0, false
        for i = 1, #rec.rg, 2 do
            local v, kind, w = unit(rec.rg[i])
            if v then
                total = total + v * rec.rg[i + 1]
                weigh = weigh + w * rec.rg[i + 1]
            else missing = missing + 1 end
            if kind == "guess" then guessed = true end
        end
        return total, missing, guessed, weigh
    end
    local usable = {}
    for _, rec in ipairs(list) do
        local ok = rec.k and rec.k[1] and (rec.rg and #rec.rg > 0) and not PG.Cooldown(rec)
        if ok and rec.m == "b" and not opts.plans and not known[rec.n] then ok = false end
        local extra = 1
        if ok and rec.m == "b" and not known[rec.n] then
            extra = PG.PlanEase(rec)
            if not extra then ok = false end
        end
        if ok then
            local cost, missing, guessed, weigh = costOf(rec)
            -- a trainer recipe can only be used from when a trainer will teach it to you
            local from = (rec.m == "t" and not known[rec.n]) and PG.LearnAt(slug, rec) or rec.k[1]
            -- a recipe you'd have to buy first: its price counts, shared over the skill it can give
            local plan = 0
            if rec.m == "b" and not known[rec.n] and not (rec.b and PG.Have(rec.b) > 0) then
                local price = PG.PlanPrice(rec, true)
                if price then
                    local span = math.max(5, ((rec.k[4] or rec.k[1]) - rec.k[1]))
                    plan = price / span
                end
            end
            usable[#usable + 1] = { rec = rec, cost = cost, weigh = weigh, missing = missing, guessed = guessed, extra = extra, plan = plan, from = from }
        end
    end
    local steps, gaps = {}, {}
    local function cheapest(s, to)
    local cur
    while s < to do
        local best, bestScore
        for _, u in ipairs(usable) do
            local ch = s >= (u.from or 0) and PG.Chance(u.rec, s) or 0
            if ch > 0 then
                local score = (u.weigh / ch) * u.extra + (u.plan or 0) + (u.missing > 0 and 1e9 or 0)
                if not bestScore or score < bestScore then best, bestScore = u, score end
            end
        end
        if not best then
            local nxt
            for _, u in ipairs(usable) do
                local l = math.max(u.rec.k[1], u.from or 0)
                if l > s and (not nxt or l < nxt) then nxt = l end
            end
            nxt = (nxt and nxt < to) and nxt or to
            gaps[#gaps + 1] = { from = s, to = nxt }
            cur = nil
            s = nxt
        else
            local crafts = 1 / PG.Chance(best.rec, s)
            if cur and cur.u == best then
                cur.to = s + 1
                cur.crafts = cur.crafts + crafts
            else
                cur = { u = best, rec = best.rec, from = s, to = s + 1, crafts = crafts }
                steps[#steps + 1] = cur
            end
            s = s + 1
        end
    end
    end
    local bySpell = {}
    for _, u in ipairs(usable) do if u.rec.s then bySpell[u.rec.s] = u end end
    local function unitFor(rec)
        local u = bySpell[rec.s]
        if u then return u end
        local cost, missing, guessed, weigh = costOf(rec)
        return { rec = rec, cost = cost, weigh = weigh, missing = missing, guessed = guessed, extra = 1 }
    end
    local guide = opts.guide and D.guides and D.guides[slug]
    local covered = 0
    if guide then
        local recBySpell = {}
        for _, rec in ipairs(list) do if rec.s then recBySpell[rec.s] = rec end end
        local s = from
        for _, g in ipairs(guide) do
            local a, b = g[1], g[2]
            if b > s and a < to then
                if a > s then cheapest(s, a) s = a end
                local lo, hi = math.max(a, s), math.min(b, to)
                -- the guide's recipe can't be learnt yet at the start of its step: the cheapest
                -- recipes you can learn fill in until a trainer will teach it
                local ready = lo
                for _, m in ipairs(g[3]) do
                    local rec = recBySpell[m[1]]
                    if rec and rec.m == "t" and not known[rec.n] then ready = math.max(ready, PG.LearnAt(slug, rec)) end
                end
                if ready > lo then
                    local stop = math.min(ready, hi)
                    local first = #steps + 1
                    cheapest(lo, stop)
                    for i = first, #steps do steps[i].waitFor = recBySpell[g[3][1][1]] end
                    s, lo = stop, stop
                end
                local share = (hi - lo) / math.max(1, b - a)
                local alts = {}
                for _, o in ipairs(g[4] or {}) do
                    local rec = recBySpell[o[1]]
                    if rec and rec.k and rec.k[4] and rec.k[4] >= hi and (known[rec.n] and rec.k[1] or PG.LearnAt(slug, rec)) <= lo then
                        local expected = 0
                        for skill = lo, hi - 1 do expected = expected + 1 / PG.Chance(rec, skill) end
                        alts[#alts + 1] = { rec = rec, n = math.max(1, math.ceil(o[2] * share - 0.01), math.ceil(expected - 0.05)) }
                    end
                end
                for _, m in ipairs(g[3]) do
                    local rec = recBySpell[m[1]]
                    if rec and lo < hi then
                        steps[#steps + 1] = { u = unitFor(rec), rec = rec, from = lo, to = hi, crafts = math.max(1, math.ceil(m[2] * share - 0.01)), guide = true, alts = alts }
                    end
                end
                s = hi
                covered = math.max(covered, hi)
            end
        end
        if s < to then cheapest(s, to) end
    else
        cheapest(from, to)
    end
    local training, unknown, guessed = 0, 0, false
    local shop, plans, seenRec, firstUse, order = {}, {}, {}, {}, 0
    local trainList, firstFrom = {}, {}
    -- Count materials in route order. A later craft cannot supply an earlier
    -- step. Keep the excess from multi-item crafts for the next requirement.
    local stock, source, made, batches, checking = {}, {}, {}, {}, {}
    local function canMake(id, skill)
        if made[id] ~= nil then return made[id] end
        -- Break reversible recipes by buying one side of the conversion.
        if checking[id] then made[id] = false return false end
        local _, kind = unit(id)
        local mk = kind == "make" and makes[id].rec
        if not mk or (not known[mk.n] and PG.LearnAt(slug, mk) > skill) then
            made[id] = false
            return false
        end
        checking[id] = true
        for j = 1, #mk.rg, 2 do canMake(mk.rg[j], skill) end
        checking[id] = nil
        if made[id] == false then return false end
        made[id] = mk
        return mk
    end
    local function requireMaterial(id, n, skill, row)
        local used = math.min(stock[id] or 0, n)
        if used > 0 then
            if row then row.used, row.step = used, source[id] end
            stock[id] = stock[id] - used
            n = n - used
            if n == 0 then return end
        end
        shop[id] = (shop[id] or 0) + n
        if not firstUse[id] then
            order = order + 1
            firstUse[id], firstFrom[id] = order, skill
        end
        local mk = canMake(id, skill)
        if not mk then return end
        local have = PG.Have and PG.Have(id) or 0
        local count = math.ceil(math.max(0, shop[id] - have) / (mk.c or 1))
        local extra = count - (batches[id] or 0)
        if extra <= 0 then return end
        batches[id] = count
        for j = 1, #mk.rg, 2 do
            requireMaterial(mk.rg[j], mk.rg[j + 1] * extra, skill)
        end
    end
    for step, st in ipairs(steps) do
        st.n = math.ceil(st.crafts - 0.05)
        st.cost = math.floor(st.u.cost * st.n + 0.5)
        if st.u.missing > 0 then unknown = unknown + 1 end
        if st.u.guessed then guessed = true end
        local rg = st.rec.rg
        st.mats = {}
        for i = 1, #rg, 2 do
            local row = { id = rg[i], n = rg[i + 1] * st.n }
            st.mats[#st.mats + 1] = row
            requireMaterial(row.id, row.n, st.from, row)
        end
        local id = st.rec.i
        if id then
            source[id] = (stock[id] or 0) == 0 and step or nil
            stock[id] = (stock[id] or 0) + st.n * (st.rec.c or 1)
        end
        if not seenRec[st.rec] then
            seenRec[st.rec] = true
            if st.rec.m == "t" and not known[st.rec.n] then
                training = training + (st.rec.cost or 0)
                trainList[#trainList + 1] = st.rec
            end
            if st.rec.m == "b" and not known[st.rec.n] then plans[#plans + 1] = st.rec end
        end
    end
    local shopping = {}
    local bought = 0
    for id, n in pairs(shop) do
        local v, kind = unit(id)
        if kind == "make" and not made[id] then v, kind = PG.Price(id) end
        shopping[#shopping + 1] = { id = id, n = n, each = v, kind = kind, first = firstUse[id], from = firstFrom[id], made = made[id] or nil, crafts = batches[id] }
        if v and not made[id] then bought = bought + v * n end
    end
    -- the total is what the shopping list buys: things made along the way (and used later) aren't
    -- bought twice
    local total = math.floor(bought + 0.5)
    table.sort(shopping, function(a, b) return (a.first or 999) < (b.first or 999) end)
    return {
        steps = steps, gaps = gaps, shopping = shopping, plans = plans, trainList = trainList,
        total = total, training = training, unknown = unknown, guessed = guessed,
        guided = guide and covered or nil,
    }
end

local function trackDB()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profTrack = FojjiCoreDB.profTrack or {}
    return FojjiCoreDB.profTrack
end
function PG.Tracked(id) return id and trackDB()[id] ~= nil end
function PG.SetTracked(id, need, slug)
    if not id then return end
    if need then trackDB()[id] = { n = need, slug = slug } else trackDB()[id] = nil end
end
function PG.RefreshTracked(id, need, slug)
    local t = id and trackDB()[id]
    if t then t.n, t.slug = need, slug or t.slug end
end
-- what's in this character's bank, remembered from the last time the bank was open, so the shopping
-- list counts it even when you're nowhere near a bank (other characters' banks are left out)
local function bankDB()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profBank = FojjiCoreDB.profBank or {}
    -- names aren't unique on Forever, so the same key as the rest of Professions
    local key = (Addon.Recipes and Addon.Recipes.CharKey and Addon.Recipes.CharKey()) or ((UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?"))
    FojjiCoreDB.profBank[key] = FojjiCoreDB.profBank[key] or {}
    return FojjiCoreDB.profBank, key
end
local function bankBags()
    local out = { BANK_CONTAINER or -1 }
    -- The equipped reagent bag, when present, already counts as carried stock.
    local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
    for i = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do out[#out + 1] = i end
    if REAGENTBANK_CONTAINER then out[#out + 1] = REAGENTBANK_CONTAINER end
    local E = Enum and Enum.BagIndex
    if E then
        for i = 1, 6 do
            local tab = E["CharacterBankTab_" .. i]
            if tab then out[#out + 1] = tab end
        end
    end
    return out
end
local bankOpen = false
-- counts asked of the game once and kept until the bags or the bank change
local haveCache = {}
local function scanBank()
    local C = C_Container
    if not (bankOpen and C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return end
    local seen, counted = {}, {}
    for _, bag in ipairs(bankBags()) do
        if not seen[bag] then
            seen[bag] = true
            local ok, n = pcall(C.GetContainerNumSlots, bag)
            for slot = 1, (ok and tonumber(n) or 0) do
                local ok2, info = pcall(C.GetContainerItemInfo, bag, slot)
                if ok2 and type(info) == "table" and not secret(info.itemID) and info.itemID and not secret(info.stackCount) then
                    counted[info.itemID] = (counted[info.itemID] or 0) + (info.stackCount or 1)
                end
            end
        end
    end
    local all, key = bankDB()
    all[key] = counted
    wipe(haveCache)
end
do
    local f = CreateFrame("Frame")
    local pending
    local function flush()
        pending = nil
        scanBank()
    end
    for _, e in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED", "PLAYERREAGENTBANKSLOTS_CHANGED" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, e)
        wipe(haveCache)
        if e == "BAG_UPDATE" then return end
        if e == "BANKFRAME_OPENED" then bankOpen = true
        elseif e == "BANKFRAME_CLOSED" then bankOpen = false return end
        if bankOpen and not pending then
            pending = true
            C_Timer.After(0.2, flush)
        end
    end)
end
local function haveCount(id)
    if not id then return 0 end
    local hit = haveCache[id]
    if hit then return hit end
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not get then return 0 end
    local ok, live = pcall(get, id, true)
    local ok2, bags = pcall(get, id, false)
    live = ok and not secret(live) and tonumber(live) or 0
    bags = ok2 and not secret(bags) and tonumber(bags) or 0
    local all, key = bankDB()
    local banked = all[key][id] or 0
    hit = math.max(live, bags + banked)
    haveCache[id] = hit
    return hit
end
PG.Have = haveCount
-- this character's bank as last seen: item -> how many
function PG.BankCounts()
    local all, key = bankDB()
    return all[key]
end
if Addon.Tooltips then
    Addon.Tooltips.Register({ key = "profTrack", group = "Items", order = 40, kind = "item", default = true,
        label = "Tracked shopping list items",
        tip = "Items you starred on a profession's shopping list say how many you have and how many you need.",
        add = function(tooltip, item)
            local t = trackDB()[item.id]
            if not t then return end
            local p = t.slug and PG.Prof(t.slug)
            local have, need = haveCount(item.id), t.n or 0
            local col = have >= need and "|cff66dd77" or "|cffffd27a"
            return Addon.Tooltips.Line(tooltip, Addon.Tr("Shopping list") .. (p and p.name and (" (" .. p.name .. ")") or ""),
                col .. have .. "|r / " .. need)
        end })
end

-- Saved map pins for trainers and vendors keep the spot they were placed at. When a spot in the
-- data has been corrected since, move those pins once so they don't keep pointing at the old place.
local SPOTS_VERSION = 1
local fixPins = CreateFrame("Frame")
fixPins:RegisterEvent("PLAYER_LOGIN")
fixPins:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    C_Timer.After(3, function()
        local db = FojjiCoreDB
        local WP = Addon.DJ and Addon.DJ.WP
        if not (db and WP and WP.List and WP.Move) or (tonumber(db.profSpotsFixed) or 0) >= SPOTS_VERSION then return end
        db.profSpotsFixed = SPOTS_VERSION
        local spots = {}
        for _, t in ipairs(D.trainers or {}) do
            if t[5] and t[6] then spots[t[2]] = { t[5], t[6], t[7] } end
        end
        for name, id in pairs(D.npcByName or {}) do
            local s = D.npcSpots and D.npcSpots[id]
            if s and not spots[name] then spots[name] = s end
        end
        local moved = 0
        for _, wp in ipairs(WP.List()) do
            local s = type(wp.title) == "string" and spots[wp.title]
            if s and wp.m == s[1] then
                local dx, dy = wp.x * 100 - s[2], wp.y * 100 - s[3]
                if dx * dx + dy * dy > 9 then
                    pcall(WP.Move, wp, s[1], s[2] / 100, s[3] / 100)
                    moved = moved + 1
                end
            end
        end
        if moved > 0 then Addon.Print(Addon.Tr(moved == 1 and "Moved %d saved map pin to corrected trainer and vendor spots." or "Moved %d saved map pins to corrected trainer and vendor spots."):format(moved)) end
    end)
end)
