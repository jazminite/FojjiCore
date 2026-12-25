local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local L = FDJ.L
local Gear = FDJ.Gear

local Advisor = {}
Gear.Advisor = Advisor

local tierSlots = { "head", "shoulder", "chest", "hands", "legs", "feet" }
local craftSlots = { "legs", "hands", "shoulder", "feet" }
local tierByItem, craftedTier, raidGear, unverified = {}, {}, {}, {}
local tierSlotsById = {}
Gear.TierSlotById = tierSlotsById
Gear.TierByItem, Gear.RaidGear = tierByItem, raidGear
Gear.TierSlots = {}
for _, slot in ipairs(tierSlots) do Gear.TierSlots[slot] = true end
for _, tier in ipairs(FDJ.RaidTier) do
    for i, id in ipairs(tier[3]) do
        tierByItem[id], tierSlotsById[id], raidGear[id] = tier, tierSlots[i], true
    end
    for i, id in ipairs(tier.crafted) do
        tierByItem[id], tierSlotsById[id], craftedTier[id] = tier, craftSlots[i], true
    end
end
for _, raid in ipairs(FDJ.Raids) do
    for _, boss in ipairs(raid.lootRows or raid.bosses) do
        for _, id in ipairs(boss.loot) do
            raidGear[id] = true
            if boss.unverified then unverified[id] = true end
        end
    end
end

local function staff(id) return id == 266151 or id == 266152 or id == 266153 end
function Gear.AllowedForClass(id, c)
    if FDJ.EquipmentClassFits(id, c) == false then return false end
    local tier = tierByItem[id]
    return not tier or tier.class == c
end

-- Each token family is listed in Warden, Sentinel, Harbinger order.
local tokens = {
    head     = { 279031, 279032, 279033, "The Eyes of the Spire", "Upper Blackrock Spire" },
    shoulder = { 279028, 279029, 279030, "The Weight of the World", "Stratholme" },
    chest    = { 279024, 279025, 279026, "Heart of Flesh, Heart of Stone", "The Shaper's Terrace" },
    hands    = { 279034, 279035, 279036, "Blood Pact", "Dire Maul West" },
    legs     = { 279037, 279038, 279039, "A Kingly Tribute", "Dire Maul North" },
    feet     = { 279040, 279041, 279042, "The Path of Frost", "Scholomance" },
}
Gear.TierTokens = {}
for _, t in pairs(tokens) do
    for i = 1, 3 do Gear.TierTokens[t[i]] = true end
end
local family = {
    DRUID = 1, MAGE = 1, HUNTER = 1,
    PRIEST = 2, PALADIN = 2, ROGUE = 2,
    WARLOCK = 3, WARRIOR = 3, SHAMAN = 3,
}
local profession = {
    MAGE = "Tailoring", PRIEST = "Tailoring", WARLOCK = "Tailoring",
    PALADIN = "Blacksmithing", WARRIOR = "Blacksmithing",
}
function Gear.TierToken(id)
    local tier = tierByItem[id]
    if tier and not craftedTier[id] then return tokens[tierSlotsById[id]][family[tier.class]] end
end

function Gear.TierSource(id)
    local tier = tierByItem[id]
    if not tier then return end
    if craftedTier[id] then return "Crafted tier", nil, profession[tier.class] or "Leatherworking" end
    local t = tokens[tierSlotsById[id]]
    local token = t[family[tier.class]]
    local boss = Gear.Source(token)
    return "Tier 1 token", boss and boss.dungeon, Gear.ItemNames[token], boss and boss.n, t[4], t[5]
end

function Gear.SpecialRoute(id)
    local tier = tierByItem[id]
    if tier then
        local _, d, what, boss, quest, zone = Gear.TierSource(id)
        if craftedTier[id] then
            local cost = tierSlotsById[id] == "legs" and "8" or "6"
            return { steps = {
                { what .. " 300", tier[1] },
                { "Crafted tier limit", "One piece, or two with the Rousing Seed Pod" },
                { "Aisarra Nightmeadow  ·  Mount Hyjal", cost .. " Malleable Essence of Nature or 1 Seal of Armorcrafting" },
            } }
        end
        return { dungeon = d, steps = {
            { what, d and (FDJ.DungeonTitle(d) .. "  ·  " .. boss) or "Boss unconfirmed" },
            { "Loren Ravenlock", "Mount Hyjal" },
            { quest, zone },
        } }
    end
    if id == 276786 then
        return { dungeon = FDJ.RaidByKey.raid_barrow, steps = {
            { "Sonya's Darkened Glaive", "Sonya Darkhallow  ·  Barrow Deeps" },
            { "Maerion Thaelemaches  ·  Mount Hyjal", "Equip the glaive to start The Darkened Glaive." },
            { "Lorekeeper Lydros  ·  Dire Maul", "Visit the library, then return to Maerion." },
            { "Umbrinoth  ·  Barrow Deeps", "Resurrect Sonya. Keep the glaive equipped and kill Umbrinoth's minions before defeating him." },
        } }
    end
    if id == 266152 or id == 266153 then
        local steps = {
            { "Twisted Bough of the World Tree", "Nythus the Dreambound  ·  Mount Hyjal" },
            { "Saturated Power", "Equip the staff and visit Noruu by the inn in Mount Hyjal." },
            { "Moonglade", "Bring the seed to Elaren Stargrove. Speak to Zavirax south of the dens." },
            { "Undying Leaves", "Collect 25 Undying Leaves from Mount Hyjal bosses." },
            { "Necessary Preparations", "Bring six crafted ritual vessels to Elaren Stargrove." },
            { "Bough of the World Tree", "Later quest steps unconfirmed." },
        }
        if id == 266153 then steps[#steps + 1] = { "Final upgrade (unconfirmed)", "Taldramir, the Whispering Wood" } end
        return { dungeon = FDJ.RaidByKey.raid_hyjal, steps = steps }
    end
end

local ARMOR_TIER = { cloth = 1, leather = 2, mail = 3, plate = 4 }
local CLASS_ARMOR = {
    MAGE = { 1 }, PRIEST = { 1 }, WARLOCK = { 1 },
    ROGUE = { 2 }, DRUID = { 2 },
    HUNTER = { 2, 40, 3 }, SHAMAN = { 2, 40, 3 },
    WARRIOR = { 3, 40, 4 }, PALADIN = { 3, 40, 4 },
}
local KIND_ID = {
    axe = 0, greataxe = 1, bow = 2, gun = 3, mace = 4, maul = 5, polearm = 6, sword = 7, greatsword = 8,
    staff = 10, fist = 13, dagger = 15, thrown = 16, crossbow = 18, wand = 19,
}
local WIELDS = {
    WARRIOR = "axe greataxe mace maul sword greatsword polearm staff fist dagger bow gun crossbow thrown",
    PALADIN = "axe greataxe mace maul sword greatsword polearm",
    HUNTER = "axe greataxe sword greatsword polearm staff fist dagger bow gun crossbow",
    ROGUE = "axe mace sword fist dagger bow gun crossbow thrown",
    PRIEST = "mace staff dagger wand",
    SHAMAN = "axe greataxe mace maul staff fist dagger",
    MAGE = "sword staff dagger wand",
    WARLOCK = "sword staff dagger wand",
    DRUID = "mace maul staff fist dagger",
}
local OFFHAND_ARMOR = { WARRIOR = { 6 }, PALADIN = { 6, 7 }, SHAMAN = { 6, 9 }, DRUID = { 8 } }

local OFFHAND_FROM = Gear.DUAL_WIELD

local canWield = {}
for c, kinds in pairs(WIELDS) do
    local set = {}
    for kind in kinds:gmatch("%a+") do set[KIND_ID[kind]] = true end
    canWield[c] = set
end

local function class()
    local _, c = UnitClass("player")
    return c
end

local function maxArmor(c, level)
    local rule = CLASS_ARMOR[c] or { 1 }
    if rule[2] and level >= rule[2] then return rule[3] end
    return rule[1]
end

function Advisor.CanWear(itemID, c, level)
    c = c or class()
    level = level or FDJ.Level()
    if not Gear.AllowedForClass(itemID, c) then return false end
    if tierByItem[itemID] or staff(itemID) then return true end
    local _, _, _, loc, _, classID, subID = C_Item.GetItemInfoInstant(itemID)
    if not loc or loc == "" then return false end
    if classID == 2 then
        if loc == "INVTYPE_WEAPONOFFHAND" and not (OFFHAND_FROM[c] and level >= OFFHAND_FROM[c]) then return false end
        return canWield[c] and canWield[c][subID] or false
    end
    if classID == 4 then
        if loc == "INVTYPE_CLOAK" or loc == "INVTYPE_NECK" or loc == "INVTYPE_FINGER" or loc == "INVTYPE_TRINKET" or loc == "INVTYPE_HOLDABLE" then
            return true
        end
        if subID == 0 then return true end
        if subID >= 6 then
            for _, s in ipairs(OFFHAND_ARMOR[c] or {}) do if s == subID then return true end end
            return false
        end
        return subID <= maxArmor(c, level)
    end
    return false
end

local BODY_ARMOR = {
    INVTYPE_HEAD = true, INVTYPE_SHOULDER = true, INVTYPE_CHEST = true, INVTYPE_ROBE = true, INVTYPE_WRIST = true,
    INVTYPE_HAND = true, INVTYPE_WAIST = true, INVTYPE_LEGS = true, INVTYPE_FEET = true,
}
local MAIN_STATS = { STR = true, AGI = true, INT = true, SPI = true, AP = true, SP = true, HEAL = true }

local blocked = {}
local LEVEL_LINE = ITEM_MIN_LEVEL and ("^" .. ITEM_MIN_LEVEL:gsub("%%d", "%%d+") .. "$")
local function redLine(itemID)
    if blocked[itemID] ~= nil then return blocked[itemID] end
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return false end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if not ok or type(data) ~= "table" or not data.lines then return false end
    local red = false
    for i, line in ipairs(data.lines) do
        local c = line.leftColor
        local text = line.leftText
        if i > 1 and c and text and c.r and c.r > 0.9 and c.g < 0.2 and c.b < 0.2 then
            if not (LEVEL_LINE and text:match(LEVEL_LINE)) then red = true break end
        end
        c = line.rightColor
        text = line.rightText
        if c and text and c.r and c.r > 0.9 and c.g < 0.2 and c.b < 0.2 then red = true break end
    end
    blocked[itemID] = red
    return red
end
Advisor.Blocked = redLine

local library = {}
for _, guide in ipairs(FDJ.Guides or {}) do
    if guide.key == "books" then
        for _, tier in ipairs(guide.tiers or {}) do
            for _, id in ipairs(tier.items) do library[id] = tier end
        end
    end
end

local function reachable(itemID, req)
    local at = tierByItem[itemID] and math.max(60, req or 0) or (req or 0)
    if library[itemID] then at = math.max(at, library[itemID].level) end
    local boss = Gear.Source(itemID)
    local low
    for _, src in ipairs(FDJ.LootSources[itemID] or {}) do
        local d = src.boss and src.boss.dungeon
        if d and d.range and (not low or d.range[1] < low) then low = d.range[1] end
    end
    if low then at = math.max(at, low) end
    if not boss then
        local q = Gear.QuestFor(itemID)
        if q then at = math.max(at, q.req or q.lv or 0) end
    end
    return at
end
Advisor.Reachable = reachable

-- what a point of weapon DPS is worth in this slot: the main weapon in full, the off hand and a
-- hunter's melee weapon by their own weights (weights from before those existed count the off
-- hand at half for classes that live off weapon damage)
local SLOT_OF = { mainhand = 16, offhand = 17, ranged = 18 }
local function dpsWorth(groupKey, c, weights)
    local slot = SLOT_OF[groupKey]
    if not slot then return weights.DPS or 0 end
    local stat = Gear.Measure.DpsStat(slot, c)
    if not stat then return 0 end
    if stat == "DPS_OFF" and weights.DPS_OFF == nil then
        local main = c == "HUNTER" and (weights.DPS_MELEE or 0) or (weights.DPS or 0)
        return main >= 5 and (main * 0.5) or 0
    end
    return weights[stat] or 0
end
Advisor.DpsWorth = dpsWorth

function Advisor.Rate(itemID, weights, c, level, groupKey)
    local name, link, _, ilvl, req = C_Item.GetItemInfo(itemID)
    if not name then return nil end
    c = c or class()
    level = level or FDJ.Level()
    weights = weights or Gear.Measure.StatValues(c)
    local item = Gear.Measure.Item(itemID)
    if not item then return nil end
    local worth = Gear.Measure.Value(item.stats, weights)
    if worth <= 0 and not item.stats.DPS then return false end
    local score = (ilvl or 0) * 0.05 + worth
    if item.stats.DPS then
        score = score - item.stats.DPS * (weights.DPS or 0) + item.stats.DPS * dpsWorth(groupKey, c, weights)
    end
    local _, _, _, _, _, wClass, wSub = C_Item.GetItemInfoInstant(itemID)
    if groupKey == "ranged" and wClass == 2 and wSub == 19 and item.stats.DPS and not weights.DPS then
        score = score + item.stats.DPS * 2
    end
    local useful, wrong = 0, 0
    for k in pairs(item.stats) do
        if MAIN_STATS[k] then
            if (weights[k] or 0) > 0.2 then useful = useful + 1 else wrong = wrong + 1 end
        end
    end
    if c == class() and level <= FDJ.Level() and redLine(itemID) then return false end
    if wrong > 0 and useful == 0 then return false end
    local _, _, _, loc, _, classID, subID = C_Item.GetItemInfoInstant(itemID)
    if classID == 4 and BODY_ARMOR[loc] and subID and subID >= 1 and subID <= 4 then
        local best = maxArmor(c, math.max(level, req or 0))
        score = score - (best - subID) * math.max(4, score * 0.25)
    end
    return score, ilvl or 0, reachable(itemID, req)
end

local pending, failed, outstanding = {}, {}, 0
local function settled(id)
    if pending[id] then
        pending[id] = nil
        outstanding = outstanding - 1
    end
end
-- The last batch can lose replies after the board has closed. Retire the
-- requests without a catalogue rescan, and still allow late successes.
local expireRequests
expireRequests = FDJ.BackgroundScan("bisExpiry", 10, 3, function()
    local now = GetTime()
    for id, at in pairs(pending) do
        if now - at > 8 then
            settled(id)
            failed[id] = true
        end
    end
    if outstanding > 0 then expireRequests() end
end)
local function want(itemID)
    if C_Item.GetItemInfo(itemID) then return true end
    if failed[itemID] then return nil end
    local asked = pending[itemID]
    if not asked then
        pending[itemID] = GetTime()
        outstanding = outstanding + 1
        if outstanding == 1 then expireRequests() end
        C_Item.RequestLoadItemDataByID(itemID)
        return false
    end
    if GetTime() - asked > 8 then
        settled(itemID)
        failed[itemID] = true
        return nil
    end
    return false
end

-- A recipe can drop in more than one raid. Follow the journal's current sources.
function Gear.RaidRecipeDrop(book)
    local sources = book and FDJ.LootSources[book]
    if not sources then return end
    local names = {}
    for _, src in ipairs(sources) do
        local boss = src.boss
        local d = boss and boss.dungeon
        if d and d.raid and not (boss.reward or boss.uncertain or boss.unverified) then
            names[#names + 1] = FDJ.DungeonTitle(d) .. "  ·  " .. boss.n
        end
    end
    if #names > 0 then return table.concat(names, " / ") end
end

-- gear you can craft (from the Professions data): offered too, with the profession and skill it needs
local crafted
function Gear.Crafted()
    if crafted then return crafted end
    crafted = {}
    local D = Addon.ProfessionData
    if not (D and D.recipes and D.profs) then return crafted end
    local names = {}
    for _, p in ipairs(D.profs) do names[p.slug] = p.name end
    for slug, list in pairs(D.recipes) do
        for _, rec in ipairs(list) do
            local id = rec.i
            if id and not crafted[id] then
                local _, _, _, loc = C_Item.GetItemInfoInstant(id)
                if loc and loc ~= "" and loc ~= "INVTYPE_NON_EQUIP_IGNORE" and loc ~= "INVTYPE_BAG" then
                    local skill = rec.k and rec.k[1]
                    crafted[id] = true
                    Gear.ItemSource = Gear.ItemSource or {}
                    local raid = Gear.RaidRecipeDrop(rec.b)
                    local had = Gear.ItemSource[id]
                    if raid and had and had[1] == "craft" then
                        had[3] = raid
                    elseif not had then
                        -- where the recipe comes from, when the data says
                        local where = ""
                        local src = rec.src and rec.src[1]
                        if raid then
                            where = raid
                        elseif rec.m == "t" then
                            where = "Taught by " .. (names[slug] or slug) .. " trainers"
                        elseif src and src[1] == "vendor" then
                            where = "Sold by " .. (src[3] or "a vendor") .. (src[4] and (", " .. src[4]) or "")
                        elseif src and src[1] == "drop" then
                            where = "Drops from " .. (src[3] or "a mob") .. (src[4] and (", " .. src[4]) or "")
                        elseif src and src[1] == "quest" then
                            where = "Quest: " .. (src[3] or "?")
                        elseif src and src[1] == "world" then
                            where = "World drop"
                        end
                        Gear.ItemSource[id] = { "craft", (names[slug] or slug) .. (skill and (" (" .. skill .. ")") or ""), where }
                    end
                end
            end
        end
    end
    return crafted
end

-- What a vendor item costs (Gear.VendorCost: item = { copper, { currency, amount, ... }, { item, count, ... } }),
-- as text: "120 Tarnished Undermine Real", or with compact set, the amounts and icons only.
local CURRENCY_NAMES = { [3469] = "Tarnished Undermine Real", [1792] = "Honor Points" }
local function icon(file) return file and ("|T" .. file .. ":0|t") or "" end
function Gear.CostText(itemID, compact)
    local c = Gear.VendorCost and Gear.VendorCost[itemID]
    if not c then return nil end
    local parts = {}
    local copper = c[1] or 0
    if copper > 0 then
        local AH = Addon.Auctions
        parts[#parts + 1] = (AH and AH.Money and AH.Money(copper)) or (GetCoinTextureString and GetCoinTextureString(copper)) or tostring(copper)
    end
    local cur = c[2] or {}
    for i = 1, #cur, 2 do
        local id, amt = cur[i], cur[i + 1]
        local info
        if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
            local ok, r = pcall(C_CurrencyInfo.GetCurrencyInfo, id)
            if ok and type(r) == "table" then info = r end
        end
        local name = info and info.name or CURRENCY_NAMES[id] or ("Currency " .. id)
        local ic = info and info.iconFileID
        parts[#parts + 1] = compact and (amt .. " " .. icon(ic)) or (amt .. " " .. (ic and (icon(ic) .. " ") or "") .. name)
    end
    local items = c[3] or {}
    for i = 1, #items, 2 do
        local id, n = items[i], items[i + 1]
        local ic = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
        local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (Gear.ItemNames and Gear.ItemNames[id])
        if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        parts[#parts + 1] = compact and (n .. " " .. icon(ic)) or (n .. " " .. (ic and (icon(ic) .. " ") or "") .. (name or ("item " .. id)))
    end
    if #parts == 0 then return nil end
    return table.concat(parts, compact and "  " or ", ")
end

-- gear sold by quartermasters, PvP officers, reputation vendors and Pix Xizzix: offered when one of
-- its vendors serves your faction, with who sells it and where
local vendored
local upgrades = {}
local PVP_TITLES = { "Supply Officer", "Armor Quartermaster", "Weapons Quartermaster", "Accessories Quartermaster" }
local rewards = { pvp = {}, rep = {} }
local bgRep = { stormpike = true, frostwolf = true, silverwing = true, warsong = true, arathor = true,
    defilers = true, theramore = true, darkspear = true }
local function flattenCost(parts)
    if not parts then return end
    local out = {}
    for _, pair in ipairs(parts) do
        out[#out + 1] = pair[1]
        out[#out + 1] = pair[2]
    end
    return out
end

-- The Codex tracks rewards even when an individual quartermaster isn't known.
-- Keep its faction and rank requirements separate from the vendor's faction.
local function indexRewards(side)
    local codex, opposite = Addon.Codex, {}
    Gear.ItemSource = Gear.ItemSource or {}
    Gear.ItemNames = Gear.ItemNames or {}
    Gear.VendorCost = Gear.VendorCost or {}
    local onForever = Gear.SodRangeOnForever or {}
    Gear.SodRangeOnForever = onForever
    local function add(kind, list, row)
        local entry = type(row) == "table" and row or nil
        local id = entry and entry[1] or row
        if side and list.side and list.side ~= side then opposite[id] = true return end
        -- Avoid requesting hundreds of known missing items during the first slot lookup.
        if codex.Gone and codex.Gone[id] and not (C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(id)) then return end
        local group = Gear.SlotFor(id)
        if not group or group.flavour then return end
        -- Older season IDs are also present in the raw vendor lists.
        -- Only let them through the planner's season filter on client confirmation.
        if id >= 200000 and id < 250000 and not onForever[id] then
            if not (C_Item.DoesItemExistByID and C_Item.DoesItemExistByID(id))
                and not (C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(id)) then return end
            onForever[id] = true
        end
        rewards[kind][id] = true
        if bgRep[list.key] then rewards.pvp[id] = true end
        vendored[id] = true
        if codex.Names and codex.Names[id] and not Gear.ItemNames[id] then Gear.ItemNames[id] = codex.Names[id] end
        local source = Gear.ItemSource[id]
        if not source or source[1] == "world" then
            local name, detail = list.name, ""
            if kind == "rep" and entry and (entry[2] or 0) > 0 and codex.StandingLabel then
                name = name .. ", " .. codex.StandingLabel(entry[2] + 1)
            elseif kind == "pvp" then
                detail = codex.Ranks and codex.Ranks[id] or ""
            end
            Gear.ItemSource[id] = { kind, name, detail }
        end
        if entry and not Gear.VendorCost[id] and ((entry[4] or 0) > 0 or entry[5] or entry[6]) then
            Gear.VendorCost[id] = { entry[4], flattenCost(entry[5]), flattenCost(entry[6]) }
        end
    end
    for _, cat in ipairs(codex and codex.Data or {}) do
        if rewards[cat.key] then
            for _, list in ipairs(cat.lists) do
                for _, row in ipairs(list.items) do add(cat.key, list, row) end
            end
        end
    end
    -- An epic Premier piece costs the matching blue item and a seal. The rank
    -- unlocks the seal. Keep these out of automatic levelling suggestions.
    for _, row in ipairs(FDJ.PremierUpgrades[side] or {}) do
        local id, base, seal, rank = row[1], row[2], row[3], row[4]
        upgrades[id], vendored[id], rewards.pvp[id] = true, true, true
        vendored[base], rewards.pvp[base] = true, true
        Gear.ItemSource[base] = Gear.ItemSource[base] or { "pvp", "Honour rewards", side == "Alliance" and "Stormwind" or "Orgrimmar" }
        Gear.ItemSource[id] = { "pvp", "Rank " .. rank .. " upgrade", Gear.ItemNames[seal] }
        Gear.VendorCost[id] = Gear.VendorCost[id] or { 0, nil, { base, 1, seal, 1 } }
    end
    -- The Codex module is optional. Keep the signet progression in standalone plans.
    if not (codex and codex.Data) then
        local ranks = { "Friendly", "Honoured", "Revered", "Exalted" }
        local signets = { 275968, 275969, 275970, 275971, 275972, 275973, 275974, 275975,
            275976, 275977, 275979, 275980, 275981, 275982, 275983, 275984 }
        for i, id in ipairs(signets) do
            vendored[id], rewards.rep[id] = true, true
            Gear.ItemSource[id] = { "rep", "The Watchers, " .. ranks[math.ceil(i / 4)], "" }
        end
    end
    return opposite
end

function Gear.Vendored()
    if vendored then return vendored end
    vendored = {}
    local side = UnitFactionGroup and UnitFactionGroup("player")
    local opposite = indexRewards(side)
    local mine = side == "Alliance" and "A" or (side == "Horde" and "H") or nil
    local V, items = Gear.Vendors or {}, Gear.VendorItems or {}
    local function zone(id)
        local ok, n = pcall(function() return C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id) end)
        return ok and type(n) == "string" and n or nil
    end
    for id, list in pairs(items) do
        local pick
        for _, npc in ipairs(list) do
            local v = V[npc]
            if v and (not mine or (v[4] or "AH"):find(mine, 1, true)) then pick = v break end
        end
        if pick and (not opposite[id] or vendored[id]) then
            vendored[id] = true
            local src = Gear.ItemSource[id]
            if not src then
                local title, where = pick[2] or "", zone(pick[3])
                local pvp = false
                for _, t in ipairs(PVP_TITLES) do if title:find(t, 1, true) then pvp = true end end
                local name = pick[1] .. (pick[1] == "Pix Xizzix" and " (Undermine)" or "")
                local detail = (title ~= "" and title or "") .. (where and ((title ~= "" and ", " or "") .. where) or "")
                Gear.ItemSource[id] = { pvp and "pvp" or "vendor", name, detail }
            elseif rewards.rep[id] or rewards.pvp[id] then
                if src[3] == "" then
                    local where = zone(pick[3])
                    src[3] = pick[1] .. (where and (", " .. where) or "")
                end
            end
            local kind = Gear.ItemSource[id][1]
            if rewards[kind] then rewards[kind][id] = true end
        end
    end
    return vendored
end

function Gear.RewardFits(id, kind)
    if kind == "dungeon" then
        for _, src in ipairs(FDJ.LootSources[id] or {}) do
            if src.boss and src.boss.dungeon and not src.boss.dungeon.raid then return true end
        end
        return false
    end
    Gear.Vendored()
    if kind then return rewards[kind][id] end
    return rewards.rep[id] or rewards.pvp[id]
end

-- dungeon loot the Journal has on no boss (trash drops, summoned bosses, the tribute chest):
-- offered too, with the dungeon it comes from
local extras
function Gear.Extras()
    if extras then return extras end
    extras = {}
    Gear.ItemSource = Gear.ItemSource or {}
    for id, tier in pairs(library) do
        extras[id] = true
        Gear.ItemSource[id] = { "quest", tier.name, tier.books .. " library books  ·  Level " .. tier.level }
    end
    for _, row in ipairs(Gear.DungeonExtras or {}) do
        for _, id in ipairs(row[4]) do
            if not (FDJ.LootSources and FDJ.LootSources[id]) then
                extras[id] = true
                local had = Gear.ItemSource[id]
                if not had or had[1] == "world" then Gear.ItemSource[id] = { row[1], row[2], row[3] } end
            end
        end
    end
    return extras
end

-- BoE world drops: only when nothing else gives the item (so a dungeon drop keeps its boss)
local worlded
function Gear.WorldDropped()
    if worlded then return worlded end
    worlded = {}
    Gear.ItemSource = Gear.ItemSource or {}
    local quests = Gear.QuestRewards and Gear.QuestRewards() or {}
    local function zone(id)
        local ok, n = pcall(function() return id and C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id) end)
        return ok and type(n) == "string" and n or nil
    end
    for id, f in pairs(Gear.FishingCatches or {}) do
        if not Gear.ItemSource[id] then Gear.ItemSource[id] = { "fishing", f[1], f[2] } end
        worlded[id] = true
    end
    for id, by in pairs(Gear.WorldDrops or {}) do
        local had = Gear.ItemSource[id]
        if had and had[1] == "world" then
            worlded[id] = true
        elseif not (FDJ.LootSources and FDJ.LootSources[id]) and not quests[id] and not had
            and not (Gear.Tier05 and Gear.Tier05[id]) then
            worlded[id] = true
            local where = ""
            if type(by) == "table" and by[1] then
                local z = zone(by[2])
                where = L.PLAN_SRC_DROPS_FROM:format(by[1]) .. (z and (", " .. z) or "")
            end
            Gear.ItemSource[id] = { "world", L.PLAN_SRC_SHORT_world .. " (BoE)", where }
        end
    end
    return worlded
end

-- Opening a plan needs every slot. Classify each item once for this class and
-- level, keeping source order within each slot and a small set of recent pools.
local pools, recent = {}, {}
function Advisor.Pool(group, c, level)
    local cacheKey = tostring(c) .. ":" .. tostring(level)
    if pools[cacheKey] then return pools[cacheKey][group.key] end
    local bySlot, offhand = {}
    for _, g in ipairs(Gear.GROUPS) do
        bySlot[g.key] = {}
        if g.key == "offhand" then offhand = g end
    end
    local seen = {}
    local side = UnitFactionGroup("player")
    local function consider(itemID, trusted)
        if seen[itemID] or (Gear.ItemSide[itemID] and Gear.ItemSide[itemID] ~= side) then return end
        -- Season of Discovery items (numbered 200000-249999) that aren't on Forever
        if not trusted and itemID >= 200000 and itemID < 250000 and not (Gear.SodRangeOnForever and Gear.SodRangeOnForever[itemID]) then return end
        seen[itemID] = true
        local slot = Gear.SlotFor(itemID)
        if not slot or not Advisor.CanWear(itemID, c, level) then return end
        local list = bySlot[slot.key]
        list[#list + 1] = itemID
        -- Only one-handed weapons can also belong to a second slot.
        if slot.key == "mainhand" and Gear.Fits(itemID, offhand, c, level) then
            bySlot.offhand[#bySlot.offhand + 1] = itemID
        end
    end
    for itemID in pairs(FDJ.LootSources) do consider(itemID, true) end
    for itemID in pairs(Gear.QuestRewards()) do consider(itemID) end
    -- Tier 0.5: Forever's own pieces in place of the original set
    local fresh = Gear.Tier05Forever or {}
    local haveFresh = next(fresh) ~= nil
    for itemID, owner in pairs(Gear.Tier05 or {}) do
        if owner == c and (fresh[itemID] or not haveFresh) then consider(itemID, fresh[itemID]) end
    end
    for id, tier in pairs(tierByItem) do
        if tier.class == c then consider(id, true) end
    end
    for itemID in pairs(Gear.Crafted()) do consider(itemID) end
    for itemID in pairs(Gear.Vendored()) do consider(itemID) end
    for itemID in pairs(Gear.Extras()) do consider(itemID) end
    for itemID in pairs(Gear.WorldDropped()) do consider(itemID) end
    -- Quest, event and world rewards outside the dungeon quest book. Include
    -- every curated slot for this class, even before a template is applied.
    if level >= 60 then
        local function include(list)
            for _, ids in pairs(list or {}) do
                for _, id in ipairs(ids) do
                    if Gear.ItemSide[id] and Gear.ItemSide[id] ~= side then id = Gear.FactionTwin[id] end
                    if id then consider(id) end
                end
            end
        end
        for spec, key in pairs(Gear.PreRaidRole[c] or {}) do
            if spec ~= "any" then
                local sim = c .. ":" .. spec
                include(Gear.PreRaidBiS[key])
                include(Gear.RaidBiS[key])
                include(Gear.SimsSets[sim] and Gear.SimsSets[sim].items)
                include(Gear.SimsRaidSets[sim] and Gear.SimsRaidSets[sim].items)
            end
        end
        for id in pairs(Gear.AdditionalDrops) do consider(id) end
    end
    if #recent >= 12 then pools[table.remove(recent, 1)] = nil end
    recent[#recent + 1] = cacheKey
    pools[cacheKey] = bySlot
    return bySlot[group.key]
end

-- Planning for a rank or reputation is useful before the character has it.
-- The manual picker includes unearned rewards, without relaxing auto-pick rules.
function Advisor.RewardOptions(group, c, level, any, kind, seen)
    -- Only the manual picker should include usable gear with no stat score
    -- (on-use trinkets, random suffixes and items with a proc).
    local showUnranked = seen and not kind
    local questItems = showUnranked and Gear.QuestRewards()
    local function include(id)
        if seen and seen[id] then return false end
        if Gear.RewardFits(id, kind) then return true end
        return showUnranked and not raidGear[id] and not tierByItem[id]
            and (FDJ.LootSources[id] or Gear.ItemSource[id] or questItems[id])
    end
    local out, waiting = {}, 0
    local fit = c == class() and Addon.Codex and Addon.Codex.ClassFits
    for _, id in ipairs(Advisor.Pool(group, c, level)) do
        if include(id) then
            local ready = want(id)
            if ready then
                local req = select(5, C_Item.GetItemInfo(id))
                if (any or reachable(id, req) <= level) and (not fit or fit(id)) then
                    out[#out + 1] = id
                end
            elseif ready == false then
                waiting = waiting + 1
            end
        end
    end
    table.sort(out)
    return out, waiting
end

-- The manual picker includes proc items and off-spec gear even when the scoring
-- rules have no value for them. Automatic suggestions still use the ranked pool.
local raidChoices = {}
function Advisor.RaidOptions(group, c, level, tierOnly)
    if level < 60 then return {} end
    local key = c .. ":" .. group.key .. (tierOnly and ":tier" or "")
    if raidChoices[key] then return raidChoices[key] end
    local out = {}
    for _, id in ipairs(Advisor.Pool(group, c, 60)) do
        if tierByItem[id] or (not tierOnly and raidGear[id]) then out[#out + 1] = id end
    end
    table.sort(out)
    raidChoices[key] = out
    return out
end

-- Keep up to four complete sets of slot rankings. Changing the target
-- level repeatedly should not retain every list until the next gear event.
local ranked, rankKeys, stale = {}, {}, false
local RANK_LIMIT = 4 * #Gear.GROUPS
function Advisor.ForgetRanked() stale = true end

function Advisor.Contenders(group, opts)
    opts = opts or {}
    if stale then wipe(ranked); wipe(rankKeys); stale = false end
    local c, level = opts.class or class(), opts.level or FDJ.Level()
    local reach = opts.reach or 0
    local weights = opts.weights or Gear.Measure.StatValues(c, opts.spec)
    local sig = {}
    for k, v in pairs(weights) do sig[#sig + 1] = tostring(k) .. "=" .. tostring(v) end
    table.sort(sig)
    local key = table.concat({ group.key, c, level, reach, opts.any and 1 or 0, table.concat(sig) }, "|")
    local hit = ranked[key]
    if hit then return hit[1], 0, hit[2] end
    local list, waiting, nextLevel = Advisor.RankSlot(group, c, level, reach, weights, opts.any)
    if waiting == 0 then
        if #rankKeys >= RANK_LIMIT then ranked[table.remove(rankKeys, 1)] = nil end
        rankKeys[#rankKeys + 1] = key
        ranked[key] = { list, nextLevel }
    end
    return list, waiting, nextLevel
end

function Advisor.RankSlot(group, c, level, reach, weights, any)
    local opts = { any = any }
    local list, ahead, waiting = {}, {}, 0
    for _, itemID in ipairs(Advisor.Pool(group, c, level)) do
        local ready = want(itemID)
        if ready then
            local score, ilvl, req = Advisor.Rate(itemID, weights, c, level, group.key)
            if score then
                local e = { id = itemID, score = score, ilvl = ilvl, req = req }
                if opts.any or req <= level + reach then
                    list[#list + 1] = e
                else
                    ahead[#ahead + 1] = e
                end
            end
        elseif ready == false then
            waiting = waiting + 1
        end
    end
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.id < b.id
    end)
    local nextLevel
    if #list == 0 and not opts.any then
        for _, e in ipairs(ahead) do
            if not nextLevel or e.req < nextLevel then nextLevel = e.req end
        end
    end
    return list, waiting, nextLevel
end

function Advisor.Loading()
    -- Explicit status checks also reconcile requests with no arrival event.
    local now = GetTime()
    for id, at in pairs(pending) do
        if C_Item.GetItemInfo(id) then
            settled(id)
        elseif now - at > 8 then
            settled(id)
            failed[id] = true
        end
    end
    return outstanding
end

local FOREVER_ITEM = 200000
local FOREVER_EDGE = 1.05
local FOREVER_MIN_REQ, FOREVER_MIN_ILVL = 55, 58

local otherSide
local function otherFactionOnly(itemID)
    if not otherSide then
        otherSide = {}
        local side = UnitFactionGroup("player")
        for _, q in pairs(FDJ.QuestBook or {}) do
            if q.side and q.side ~= side then
                for _, id in ipairs(q.gives or {}) do otherSide[id] = true end
            end
        end
    end
    if Gear.OtherSideOnly and Gear.OtherSideOnly(itemID) then return true end
    return otherSide[itemID] and not (Gear.QuestFor and Gear.QuestFor(itemID))
end

-- a guide's pick whose spell damage is only for schools this spec doesn't cast (Fire and Frost
-- damage for an Arcane mage) is left out of its suggestions
local function offSchool(id, weights)
    if not ((weights.SP or 0) > 0) then return false end
    local item = Gear.Measure.Item(id)
    if not (item and item.stats) or (item.stats.SP or 0) > 0 then return false end
    local has, useful = false, false
    for k in pairs(item.stats) do
        if k:find("^SP_") and not k:find("_VS_", 1, true) then
            has = true
            if (weights[k] or 0) > 0 then useful = true end
        end
    end
    return has and not useful
end
Advisor.OffSchool = offSchool

function Advisor.Curated(group, opts)
    opts = opts or {}
    local c, level = opts.class or class(), opts.level or FDJ.Level()
    local spec = opts.spec or (Gear.SpecOf and Gear.SpecOf())
    local lists = Gear.PreRaidFor and Gear.PreRaidFor(c, spec)
    local ids = lists and lists[group.key]
    if not ids then return nil, 0 end
    local weights = opts.weights or Gear.Measure.StatValues(c, spec)
    local out, waiting = {}, 0
    for _, id in ipairs(ids) do
        if C_Item.GetItemInfoInstant(id) and Gear.Fits(id, group, c, level) and Advisor.CanWear(id, c, level)
            and not otherFactionOnly(id) then
            local ready
            if opts.instant then
                if C_Item.GetItemInfo(id) then
                    ready = true
                elseif want(id) == nil then
                    ready = nil
                else
                    ready = "later"
                end
            else
                ready = want(id)
            end
            local req = ready and select(5, C_Item.GetItemInfo(id))
            if ready and level >= 60 and req and req > 0 and req < 40 then
                ready = nil
            end
            if ready == "later" then
                out[#out + 1] = { id = id, score = 0, curated = true }
            elseif ready and not offSchool(id, weights) then
                local score = Advisor.Rate(id, weights, c, level, group.key)
                out[#out + 1] = { id = id, score = score or 0, curated = true }
            elseif ready == false then
                waiting = waiting + 1
            end
        end
    end
    return out, waiting
end

local function blend(curated, contenders)
    local out, seen = {}, {}
    local top = curated[1]
    local fresh
    for _, e in ipairs(contenders) do
        local _, _, _, ilvl, req = C_Item.GetItemInfo(e.id)
        local endgame = (tonumber(req) or 0) >= FOREVER_MIN_REQ or (tonumber(ilvl) or 0) >= FOREVER_MIN_ILVL
        if e.id >= FOREVER_ITEM and endgame and (not fresh or e.score > fresh.score) then fresh = e end
    end
    if fresh and top and top.score > 0 and fresh.score > top.score * FOREVER_EDGE then
        out[1], seen[fresh.id] = fresh, true
    end
    for _, e in ipairs(curated) do
        if not seen[e.id] then out[#out + 1], seen[e.id] = e, true end
    end
    for _, e in ipairs(contenders) do
        local _, _, _, ilvl, req = C_Item.GetItemInfo(e.id)
        local endgame = (tonumber(req) or 0) >= 45 or (tonumber(ilvl) or 0) >= 50
        if not seen[e.id] and endgame then out[#out + 1], seen[e.id] = e, true end
    end
    return out
end

Advisor.PRESETS = {
    { key = "lv20", level = 20 },
    { key = "lv30", level = 30 },
    { key = "lv40", level = 40 },
    { key = "lv50", level = 50 },
    { key = "preraid", level = 60 },
    { key = "phase1", level = 60, raid = true },
}

function Advisor.PresetName(p)
    if p.key == "preraid" then return L.BIS_PRESET_PRERAID end
    if p.key == "phase1" then return L.BIS_PRESET_PHASE1 end
    return L.BIS_PRESET_LEVEL:format(p.level)
end

function Advisor.HasRaidLoot()
    if FDJ.Raids and #FDJ.Raids > 0 then return true end
    for _, d in ipairs(FDJ.Dungeons or {}) do
        if d.raid then return true end
    end
    return false
end

function Advisor.Assemble(replace, done, opts)
    opts = opts or {}
    local level = opts.level or FDJ.Level()
    local tries = 0
    local results, listed = {}, {}
    local todo = {}
    for _, g in ipairs(Gear.GROUPS) do
        if not g.optional then todo[#todo + 1] = g end
    end
    local cacheKey
    do
        local c, spec = class(), Gear.SpecOf and Gear.SpecOf() or "any"
        local w = Gear.Measure.StatValues(c, spec)
        local parts = {}
        for k, v in pairs(w) do parts[#parts + 1] = k .. "=" .. v end
        table.sort(parts)
        cacheKey = table.concat({ c, spec, level, UnitFactionGroup("player") or "", FojjiCore_Version or "",
            opts.raid and "raid" or "", "tier1.2", table.concat(parts, ",") }, "|")
    end
    local function cacheStore()
        if not FDJ.db then return end
        FDJ.db.templateCache = FDJ.db.templateCache or {}
        -- what an older version worked out is never read again (the version is part of the key), and
        -- the rest is only kept to save working it out twice: both are let go rather than left to pile up
        local cache, tag, held = FDJ.db.templateCache, "|" .. tostring(FojjiCore_Version or "") .. "|", 0
        for k in pairs(cache) do
            if type(k) ~= "string" or (tag ~= "||" and not k:find(tag, 1, true)) then cache[k] = nil else held = held + 1 end
        end
        if held >= 80 then wipe(cache) end
        local saved = {}
        for g, list in pairs(results) do
            local ids = {}
            for i = 1, math.min(#list, 6) do ids[i] = list[i].id end
            saved[g.key] = ids
        end
        FDJ.db.templateCache[cacheKey] = saved
    end
    local function finish()
        if not opts.fromCache then cacheStore() end
        if opts.list then
            Gear.NewList(Gear.UnusedName(opts.list), false)
            replace = true
        end
        local mhGroup, ohGroup
        for g in pairs(results) do
            if g.key == "mainhand" then mhGroup = g elseif g.key == "offhand" then ohGroup = g end
        end
        local tank = Gear.Measure.Role and Gear.Measure.Role(class(), Gear.SpecOf and Gear.SpecOf()) == "tank"
        if tank and (class() == "WARRIOR" or class() == "PALADIN") and mhGroup and ohGroup and not listed[mhGroup] then
            local one, shield = {}, {}
            for _, e in ipairs(results[mhGroup]) do
                local _, _, _, loc = C_Item.GetItemInfoInstant(e.id)
                if loc ~= "INVTYPE_2HWEAPON" then one[#one + 1] = e end
            end
            for _, e in ipairs(results[ohGroup]) do
                local _, _, _, loc = C_Item.GetItemInfoInstant(e.id)
                if loc == "INVTYPE_SHIELD" then shield[#shield + 1] = e end
            end
            results[mhGroup], results[ohGroup] = one, shield
        elseif mhGroup and ohGroup and listed[mhGroup] then
        elseif mhGroup and ohGroup then
            local best2H, best1H
            for _, e in ipairs(results[mhGroup]) do
                local _, _, _, loc = C_Item.GetItemInfoInstant(e.id)
                if loc == "INVTYPE_2HWEAPON" then best2H = best2H or e else best1H = best1H or e end
                if best2H and best1H then break end
            end
            local oh = results[ohGroup][1]
            local pair = (best1H and best1H.score or 0) + (oh and oh.score or 0)
            if best2H and best2H.score >= pair then
                results[mhGroup] = { best2H }
                results[ohGroup] = {}
            elseif best1H then
                results[mhGroup] = { best1H }
            end
        end
        local weights = Gear.Measure.StatValues(class(), Gear.SpecOf and Gear.SpecOf())
        for g, list in pairs(results) do
            if listed[g] then
                local best, seen = {}, {}
                for _, e in ipairs(list) do
                    if not seen[e.id] then seen[e.id] = true; best[#best + 1] = e end
                end
                results[g] = best
            else
                local merged, seen = {}, {}
                for _, e in ipairs(list) do merged[#merged + 1] = e end
                for _, slot in ipairs(g.slots) do
                    local worn = GetInventoryItemID("player", slot)
                    if worn then
                        local score = Advisor.Rate(worn, weights, class(), level, g.key)
                        if score then merged[#merged + 1] = { id = worn, score = score } end
                    end
                end
                table.sort(merged, function(a, b) return a.score > b.score end)
                local best = {}
                for _, e in ipairs(merged) do
                    if not seen[e.id] then
                        seen[e.id] = true
                        best[#best + 1] = e
                    end
                end
                results[g] = best
            end
        end
        if mhGroup and ohGroup and results[mhGroup] and results[mhGroup][1] then
            local _, _, _, loc = C_Item.GetItemInfoInstant(results[mhGroup][1].id)
            if loc == "INVTYPE_2HWEAPON" then results[ohGroup] = {} end
        end
        local s = Gear.ActivePicks()
        local filled = 0
        for g, list in pairs(results) do
            if replace or not s[g.key] or #s[g.key] == 0 then
                local picks = {}
                for i = 1, math.min(#list, Gear.SlotCount(g)) do picks[i] = list[i].id end
                s[g.key] = picks
                local all, at = Gear.Lists()
                if all[at] and all[at].slotPos then all[at].slotPos[g.key] = nil end
                if #picks > 0 then filled = filled + 1 end
            end
        end
        if Gear.MarkAuto then Gear.MarkAuto(opts.auto) end
        if not opts.quiet then FDJ.Print(L.BIS_SUGGESTED:format(filled, level)) end
        FDJ:Emit("FDJ_WISHES")
        if done then done(true, 0) end
    end
    local fixed = level >= 60 and not opts.raid and Gear.PreRaidPicksFor
        and Gear.PreRaidPicksFor(class(), Gear.SpecOf and Gear.SpecOf())
    if fixed then
        for _, g in ipairs(todo) do
            local list = {}
            for _, id in ipairs(fixed[g.key] or {}) do
                local use = id
                if otherFactionOnly(id) then use = Gear.FactionTwin[id] end
                if use then
                    want(use)
                    list[#list + 1] = { id = use, score = 0 }
                end
            end
            results[g] = list
            listed[g] = true
        end
        opts.fromCache = true
        finish()
        return
    end
    local cached = FDJ.db and FDJ.db.templateCache and FDJ.db.templateCache[cacheKey]
    if cached then
        for _, g in ipairs(todo) do
            local list = {}
            for i, id in ipairs(cached[g.key] or {}) do list[i] = { id = id, score = 0 } end
            results[g] = list
            listed[g] = true
        end
        opts.fromCache = true
        finish()
        return
    end
    local function pass()
        local waitingGroups, waiting, i = {}, 0, 0
        local function step()
            if opts.quiet and InCombatLockdown() then
                C_Timer.After(1, step)
                return
            end
            i = i + 1
            local g = todo[i]
            if not g then
                tries = tries + 1
                if #waitingGroups > 0 and tries < 20 then
                    if done then done(false, waiting) end
                    todo = waitingGroups
                    C_Timer.After(0.5, pass)
                    return
                end
                if #waitingGroups > 0 then opts.fromCache = true end
                finish()
                return
            end
            local list, w = Advisor.Contenders(g, { level = level })
            -- Crafted tier has a per-character equip limit. Leave those choices to the picker.
            local available = {}
            for _, e in ipairs(list) do
                if not unverified[e.id] and not upgrades[e.id] and not craftedTier[e.id] and (opts.raid or not raidGear[e.id]) then available[#available + 1] = e end
            end
            list = available
            if level >= 60 and not opts.raid then
                local curated, cw = Advisor.Curated(g, { level = level })
                if curated and #curated > 0 then
                    list = blend(curated, list)
                    listed[g] = true
                end
                w = w + (cw or 0)
            end
            results[g] = list
            if w > 0 then
                waitingGroups[#waitingGroups + 1] = g
                waiting = waiting + w
            end
            C_Timer.After(0, step)
        end
        step()
    end
    pass()
end

-- ask the game for every item the planner might offer, a few at a time, so opening a slot finds
-- them ready instead of filling in (and re-sorting) a moment later
local warmed = {}
function Advisor.Warm(c, level, board)
    c, level = c or class(), level or FDJ.Level()
    local key = tostring(c) .. ":" .. tostring(level)
    if board then board.bisWarmKey = key end
    if InCombatLockdown() or warmed[key] == true then return end
    -- A page and a popout may both be looking at the same class.
    if warmed[key] then
        warmed[key][board or true] = true
        return
    end
    local watchers = { [board or true] = true }
    warmed[key] = watchers
    local slot, at = 1, 1
    local function batch()
        local visible
        for owner in pairs(watchers) do
            if owner == true or (owner.bisWarmKey == key and owner:IsVisible()) then
                visible = true
                break
            end
        end
        if not visible or InCombatLockdown() then warmed[key] = nil return end
        local left = 60
        while left > 0 and Gear.GROUPS[slot] do
            local ids = Advisor.Pool(Gear.GROUPS[slot], c, level)
            local stop = math.min(#ids, at + left - 1)
            for i = at, stop do want(ids[i]) end
            left = left - (stop - at + 1)
            at = stop + 1
            if at > #ids then slot, at = slot + 1, 1 end
        end
        if not Gear.GROUPS[slot] then warmed[key] = true return end
        C_Timer.After(0.05, batch)
    end
    batch()
end

local arrived = {}
local function notifyItems()
    local keys = arrived
    arrived = {}
    FDJ:Emit("FDJ_GEAR_ITEMS", keys)
end
FDJ:On("GET_ITEM_INFO_RECEIVED", function(itemID, success)
    if issecretvalue and (issecretvalue(itemID) or issecretvalue(success)) then return end
    -- Late successes are useful. Repeated negative responses for a known
    -- missing item must not keep invalidating all ranked lists.
    if not pending[itemID] and not (success and failed[itemID]) then return end
    settled(itemID)
    if success and C_Item.GetItemInfo(itemID) then failed[itemID] = nil else failed[itemID] = true end
    stale = true
    local g = Gear.SlotFor(itemID)
    if g then arrived[g.key] = true end
    if g and g.key == "mainhand" then arrived.offhand = true end
    -- Never query every pending item on each individual reply.
    FDJ.Debounce("bisitems", outstanding > 20 and 1.2 or 0.3, notifyItems)
end)
FDJ:On("SKILL_LINES_CHANGED", function() wipe(blocked); stale = true end)
FDJ:On("PLAYER_LEVEL_UP", function() wipe(blocked); stale = true end)
FDJ:On("FDJ_GEAR_WEIGHTS", function() stale = true end)
FDJ:On("PLAYER_EQUIPMENT_CHANGED", function() stale = true end)

-- A check of the pre-raid lists: for every class and spec at level 60, the items the planner rates
-- higher than the best one on that slot's list but that the list doesn't have. done(text) gets one
-- line per find, or an empty string when the lists hold up.
local SPEC_CLASS = {}
for c, map in pairs(Gear.PreRaidRole or {}) do
    for spec, key in pairs(map) do
        if spec ~= "any" and not SPEC_CLASS[key] then SPEC_CLASS[key] = { c, spec } end
    end
end
function Advisor.Audit(done)
    local jobs = {}
    local keys = {}
    for key in pairs(SPEC_CLASS) do keys[#keys + 1] = key end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local lists = Gear.PreRaid and Gear.PreRaid[key]
        if lists then
            for _, g in ipairs(Gear.GROUPS) do
                if not g.optional and lists[g.key] and #lists[g.key] > 0 then jobs[#jobs + 1] = { key = key, g = g } end
            end
        end
    end
    local lines, i, rounds = {}, 0, 0
    local again = {}
    local function nameOf(id) return C_Item.GetItemInfo(id) or (Gear.ItemNames and Gear.ItemNames[id]) or ("item " .. id) end
    local function step()
        i = i + 1
        local job = jobs[i]
        if not job then
            if #again > 0 and rounds < 20 then
                rounds = rounds + 1
                jobs, again, i = again, {}, 0
                C_Timer.After(1, step)
                return
            end
            done(table.concat(lines, "\n"), #again)
            return
        end
        local c, spec = SPEC_CLASS[job.key][1], SPEC_CLASS[job.key][2]
        local weights = Gear.Measure.StatValues(c, spec)
        local listed, best, waiting = {}, nil, 0
        for _, id in ipairs(Gear.PreRaid[job.key][job.g.key]) do
            listed[id] = true
            local ready = want(id)
            if ready then
                local s = Advisor.Rate(id, weights, c, 60, job.g.key)
                if s and (not best or s > best) then best = s end
            elseif ready == false then
                waiting = waiting + 1
            end
        end
        local list, w = Advisor.Contenders(job.g, { class = c, level = 60, weights = weights })
        if waiting + (w or 0) > 0 then
            again[#again + 1] = job
        elseif best then
            local found = 0
            for _, e in ipairs(list) do
                if e.score <= best or found >= 3 then break end
                if not listed[e.id] and not otherFactionOnly(e.id) then
                    found = found + 1
                    lines[#lines + 1] = ("%s %s: %s (%d) %.1f, list best %.1f"):format(job.key, job.g.key, nameOf(e.id), e.id, e.score, best)
                end
            end
        end
        C_Timer.After(0, step)
    end
    step()
end
