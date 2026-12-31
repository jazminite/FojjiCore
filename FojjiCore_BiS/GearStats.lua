local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local L = FDJ.L
local Gear = FDJ.Gear

local Measure = {}
Gear.Measure = Measure

Measure.LIST = {
    { id = "STR", label = "Strength", group = "attr" },
    { id = "AGI", label = "Agility", group = "attr" },
    { id = "STA", label = "Stamina", group = "attr" },
    { id = "INT", label = "Intellect", group = "attr" },
    { id = "SPI", label = "Spirit", group = "attr" },
    { id = "AP", label = "Attack Power", group = "off" },
    { id = "RAP", label = "Ranged Attack Power", group = "off" },
    { id = "SP", label = "Spell Damage", group = "off" },
    -- damage for one school only ("Increases damage done by Fire spells..."): only counts for specs that cast it
    { id = "SP_ARCANE", label = "Arcane Spell Damage", group = "off" },
    { id = "SP_FIRE", label = "Fire Spell Damage", group = "off" },
    { id = "SP_FROST", label = "Frost Spell Damage", group = "off" },
    { id = "SP_SHADOW", label = "Shadow Spell Damage", group = "off" },
    { id = "SP_NATURE", label = "Nature Spell Damage", group = "off" },
    { id = "SP_HOLY", label = "Holy Spell Damage", group = "off" },
    { id = "HEAL", label = "Healing", group = "off" },
    { id = "DPS", label = "Weapon DPS", group = "off", pct = false },
    -- the off-hand weapon, and a hunter's melee weapon, count for less than the main weapon
    { id = "DPS_OFF", label = "Off Hand Weapon DPS", group = "off", pct = false },
    { id = "DPS_MELEE", label = "Melee Weapon DPS", group = "off", pct = false },
    { id = "FAP", label = "Feral Attack Power", group = "off" },
    { id = "HIT", label = "Hit", group = "off", pct = true },
    { id = "CRIT", label = "Crit", group = "off", pct = true },
    { id = "HASTE", label = "Haste", group = "off", pct = true },
    -- faster melee and ranged attacks only (some enchants): worth what haste is, to specs that hit things
    { id = "ATKSPEED", label = "Attack Speed", group = "off", pct = true },
    { id = "EXPERTISE", label = "Expertise", group = "off", pct = true },
    { id = "ARP", label = "Armor Penetration", group = "off" },
    { id = "MP5", label = "Mana per 5", group = "off" },
    { id = "SPELLPEN", label = "Spell Penetration", group = "off" },
    { id = "ARMOR", label = "Armor", group = "def" },
    { id = "DEF", label = "Defense", group = "def" },
    { id = "DODGE", label = "Dodge", group = "def", pct = true },
    { id = "PARRY", label = "Parry", group = "def", pct = true },
    { id = "BLOCK", label = "Block", group = "def", pct = true },
    { id = "BLOCKVAL", label = "Block Value", group = "def" },
    { id = "FIRE", label = "Fire Resistance", group = "res" },
    { id = "NATURE", label = "Nature Resistance", group = "res" },
    { id = "FROST", label = "Frost Resistance", group = "res" },
    { id = "SHADOW", label = "Shadow Resistance", group = "res" },
    { id = "ARCANE", label = "Arcane Resistance", group = "res" },
}
Measure.BY_ID = {}
for _, s in ipairs(Measure.LIST) do Measure.BY_ID[s.id] = s end

local STAT_FIELDS = {
    { "RESISTANCE0", "ARMOR" }, { "RESISTANCE2", "FIRE" }, { "RESISTANCE3", "NATURE" }, { "RESISTANCE4", "FROST" },
    { "RESISTANCE5", "SHADOW" }, { "RESISTANCE6", "ARCANE" },
    { "BLOCK_VALUE", "BLOCKVAL" }, { "RANGED_ATTACK_POWER", "RAP" }, { "FERAL_ATTACK_POWER", "FAP" }, { "ATTACK_POWER", "AP" },
    { "STRENGTH", "STR" }, { "AGILITY", "AGI" }, { "STAMINA", "STA" }, { "INTELLECT", "INT" }, { "SPIRIT", "SPI" },
    { "HEALTH", false }, { "SPELL_HEALING", "HEAL" }, { "HEAL", "HEAL" }, { "SPELL_DAMAGE", "SP" }, { "SPELL_POWER", "SP" },
    -- Level 60 rating fallback when a tooltip has no readable percentage. A tooltip overrides it below.
    { "CRIT_RATING", "CRIT", 14 }, { "HIT_RATING", "HIT", 10 }, { "HASTE_RATING", "HASTE", 10 },
    { "DODGE_RATING", "DODGE", 12 }, { "PARRY_RATING", "PARRY", 15 }, { "BLOCK_RATING", "BLOCK", 5 },
    { "SPELL_PENETRATION", "SPELLPEN" }, { "SPELL_PIERCING", "SPELLPEN" },
    { "CRIT", false }, { "HIT", false }, { "HASTE", false }, { "DEFENSE", "DEF" }, { "DODGE", false },
    { "PARRY", false }, { "BLOCK", false }, { "MANA_REGENERATION", "MP5" }, { "POWER_REGEN0", "MP5" },
    { "ARMOR_PENETRATION", "ARP" }, { "EXPERTISE_RATING", "EXPERTISE", 10 },
    { "DAMAGE_PER_SECOND", "DPS" },
}

local EQUIP = {
    -- on Forever hit and crit are one stat each, for spells and weapons alike
    { "critical strike with spells by ([%d%.]+)%%", "CRIT" },
    { "critical strike.-by ([%d%.]+)%%", "CRIT" },
    { "hit with spells by ([%d%.]+)%%", "HIT" },
    { "chance to hit by ([%d%.]+)%%", "HIT" },
    { "haste by ([%d%.]+)%%", "HASTE" },
    { "expertise by ([%d%.]+)%%", "EXPERTISE" },
    { "ignore (%d+) of your opponent's armor", "ARP" },
    { "armor penetration by (%d+)$", "ARP" },
    { "armor penetration by (%d+)%.$", "ARP" },
    { "attack speed by ([%d%.]+)%%", "ATKSPEED" },
    { "damage and healing done by magical spells and effects by up to (%d+)", "SP" },
    { "healing done by spells and effects by up to (%d+)", "HEAL" },
    { "attack power by (%d+) in cat", "FAP" },
    { "ranged attack power by (%d+)", "RAP" },
    { "%+(%d+) ranged attack power", "RAP" },
    { "%+(%d+) attack power", "AP" },
    { "attack power by (%d+)", "AP" },
    { "(%d+) mana per 5 sec", "MP5" },
    { "magical resistances of your spell targets by (%d+)", "SPELLPEN" },
    { "spell piercing by (%d+)", "SPELLPEN" },
    { "spell penetration by (%d+)", "SPELLPEN" },
    { "defense %+(%d+)", "DEF" },
    { "defense skill by (%d+)", "DEF" },
    { "dodge an attack by ([%d%.]+)%%", "DODGE" },
    { "parry an attack by ([%d%.]+)%%", "PARRY" },
    { "block attacks with a shield by ([%d%.]+)%%", "BLOCK" },
    { "block value of your shield by (%d+)", "BLOCKVAL" },
}

local EQUIP_PREFIX = ITEM_SPELL_TRIGGER_ONEQUIP or "Equip:"
local SCHOOLS = { arcane = "SP_ARCANE", fire = "SP_FIRE", frost = "SP_FROST", shadow = "SP_SHADOW", nature = "SP_NATURE", holy = "SP_HOLY" }

local cache = {}

local function equipLines(itemID)
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return {} end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if not ok or type(data) ~= "table" or not data.lines then return {} end
    local out = {}
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if type(text) == "string" and not FDJ.Secret(text) and text:sub(1, #EQUIP_PREFIX) == EQUIP_PREFIX then
            out[#out + 1] = strtrim(text:sub(#EQUIP_PREFIX + 1))
        end
    end
    return out
end

function Measure.Item(itemID, own)
    if not itemID then return nil end
    local hit = cache[own or itemID]
    if hit then return hit end
    local name, link = C_Item.GetItemInfo(itemID)
    if not name then
        C_Item.RequestLoadItemDataByID(itemID)
        return nil
    end
    local get = (C_Item and C_Item.GetItemStats) or GetItemStats
    local ok, raw = pcall(get, own or link or ("item:" .. itemID))
    if own and not (ok and type(raw) == "table" and next(raw)) then return Measure.Item(itemID) end
    local stats, effects = {}, {}
    for key, value in pairs(ok and type(raw) == "table" and raw or {}) do
        -- spell damage for one school is its own stat, not general spell damage
        local school
        if FDJ.Secret(value) then value, ok = nil, false end
        if type(value) == "number" and key:find("SPELL", 1, true) and not key:find("RESIST", 1, true) then
            for word, id in pairs(SCHOOLS) do if key:find(word:upper(), 1, true) then school = id break end end
        end
        if school then
            stats[school] = (stats[school] or 0) + value
        elseif type(value) == "number" then
            for _, k in ipairs(STAT_FIELDS) do
                if key:find(k[1], 1, true) then
                    if k[2] then stats[k[2]] = (stats[k[2]] or 0) + (k[3] and value / k[3] or value) end
                    break
                end
            end
        end
    end
    local fromGame = {}
    for k in pairs(stats) do fromGame[k] = true end
    local lines = equipLines(itemID)
    local schoolLine, vsSpell, generalSP, vsAP = false, false, 0, 0
    for _, text in ipairs(lines) do
        local lower, matched = text:lower(), false
        local word, n = lower:match("damage done by (%a+) spells and effects by up to (%d+)")
        if word and SCHOOLS[word] then
            local id = SCHOOLS[word]
            if not fromGame[id] then stats[id] = (stats[id] or 0) + (tonumber(n) or 0) end
            matched, schoolLine = true, true
        end
        -- a bonus against one kind of enemy is kept apart: it only counts if you choose that kind
        if not matched then
            local kind, num = lower:match("damage done to (%a+) by magical spells and effects by up to (%d+)")
            if not kind then kind, num = lower:match("damage done to (%a+) by up to (%d+)") end
            local stat = "SP_VS_"
            if not kind then
                num, kind = lower:match("attack power by (%d+) when fighting (%a+)")
                if not kind then num, kind = lower:match("%+(%d+) attack power when fighting (%a+)") end
                stat = "AP_VS_"
            end
            if kind then
                if kind ~= "undead" and kind ~= "dragonkin" then kind = kind:gsub("s$", "") end
                local id = stat .. kind:upper()
                stats[id] = (stats[id] or 0) + (tonumber(num) or 0)
                matched = true
                if stat == "AP_VS_" then vsAP = vsAP + (tonumber(num) or 0) else vsSpell = true end
            end
        end
        if not matched and lower:find("damage and healing done by magical spells", 1, true) then
            generalSP = generalSP + (tonumber(lower:match("up to (%d+)")) or 0)
        end
        for _, rule in ipairs(EQUIP) do
            if matched then break end
            local n = lower:match(rule[1])
            if n then
                matched = true
                local id, v = rule[2], tonumber(n) or 0
                if id == "ATKSPEED" and fromGame.HASTE then
                    stats.HASTE, fromGame.HASTE = nil, nil
                end
                if Measure.BY_ID[id].pct then
                    if fromGame[id] then
                        stats[id] = 0
                        fromGame[id] = nil
                    end
                    stats[id] = (stats[id] or 0) + v
                elseif not fromGame[id] then
                    stats[id] = (stats[id] or 0) + v
                end
                break
            end
        end
        if not matched then effects[#effects + 1] = text end
    end
    -- the game can report one school's spell damage as general spell damage: with only school lines
    -- on the item, that number isn't general spell damage
    -- the game also adds one school's spell damage, or a bonus against one kind of enemy, into its
    -- spell damage number: then the general "damage and healing" lines are the real figure
    if (schoolLine or vsSpell) and fromGame.SP then stats.SP = generalSP > 0 and generalSP or nil end
    if vsAP > 0 and fromGame.AP and (stats.AP or 0) >= vsAP then
        stats.AP = stats.AP - vsAP
        if stats.AP <= 0 then stats.AP = nil end
    end
    local _, _, _, loc = C_Item.GetItemInfoInstant(itemID)
    hit = { stats = stats, effects = effects, loc = loc }
    -- only keep it once the game has the whole item (its "Equip:" lines can arrive a moment later,
    -- and an item read too early would miss its spell damage and the like for good)
    local whole = #lines > 0 or not (C_Item.IsItemDataCachedByID) or C_Item.IsItemDataCachedByID(itemID)
    if whole and ok then cache[own or itemID] = hit end
    return hit
end

function Measure.WornItem(slot)
    local link = GetInventoryItemLink("player", slot)
    if type(link) ~= "string" or FDJ.Secret(link) then return Measure.Item(GetInventoryItemID("player", slot)) end
    local text = link:match("item:[%d:%-]+")
    local parts = text and { strsplit(":", text) } or {}
    local id = tonumber(parts[2])
    if (tonumber(parts[8]) or 0) == 0 and (tonumber(parts[14]) or 0) == 0 then return Measure.Item(id) end
    for i = 3, 7 do parts[i] = "" end
    return Measure.Item(id, table.concat(parts, ":"))
end

local D = {
    melee = { STR = 1, AGI = 0.6, STA = 0.15, AP = 0.5, ARMOR = 0.005, DPS = 7, HIT = 12, CRIT = 11, HASTE = 7 },
    agility = { AGI = 1, STR = 0.5, STA = 0.15, AP = 0.5, ARMOR = 0.005, DPS = 7, HIT = 12, CRIT = 11, HASTE = 7 },
    feral = { STR = 1, AGI = 1.1, STA = 0.2, AP = 0.5, FAP = 0.5, ARMOR = 0.01, HIT = 12, CRIT = 11 },
    ranged = { AGI = 1, INT = 0.15, STA = 0.1, RAP = 0.45, AP = 0.45, ARMOR = 0.005, DPS = 7, HIT = 11, CRIT = 11, HASTE = 6 },
    caster = { SP = 1, INT = 0.25, SPI = 0.1, STA = 0.1, MP5 = 0.5, HIT = 10, CRIT = 8, HASTE = 6 },
    healer = { HEAL = 1, SP = 1, INT = 0.6, SPI = 0.5, STA = 0.1, MP5 = 1.6, CRIT = 5, HASTE = 4 },
    tank = { STA = 1, STR = 0.5, AGI = 0.7, ARMOR = 0.05, DEF = 1.5, DODGE = 12, PARRY = 10, BLOCK = 6, BLOCKVAL = 0.4, HIT = 6, CRIT = 3, AP = 0.15, DPS = 2 },
}
local SPEC_ROLE = {
    WARRIOR = { arms = "melee", fury = "melee", protection = "tank" },
    PALADIN = { holy = "healer", protection = "tank", retribution = "melee" },
    HUNTER = { beastmastery = "ranged", marksmanship = "ranged", survival = "ranged" },
    ROGUE = { assassination = "agility", combat = "agility", subtlety = "agility" },
    PRIEST = { discipline = "healer", holy = "healer", shadow = "caster" },
    SHAMAN = { elemental = "caster", enhancement = "melee", restoration = "healer" },
    MAGE = { arcane = "caster", fire = "caster", frost = "caster" },
    WARLOCK = { affliction = "caster", demonology = "caster", destruction = "caster" },
    DRUID = { balance = "caster", feralcombat = "feral", feralcat = "feral", feralbear = "bear", restoration = "healer" },
}

function Measure.Role(class, spec)
    local map = SPEC_ROLE[class] or {}
    return map[spec or ""] or (class == "HUNTER" and "ranged") or (class == "ROGUE" and "agility")
        or ((class == "WARRIOR" or class == "PALADIN") and "melee") or "caster"
end

-- WoWSims Forever 1.0.154. Rating weights are per percentage point.
-- Specs without an EP preset retain the class or role defaults.
local SPEC = {
    WARRIOR = {
        -- BiS, dual wield.
        fury = { STR = 2.2, AGI = 1.49, AP = 1, HIT = 24.1, CRIT = 27.72, HASTE = 21.1, DPS = 10.52, DPS_OFF = 4.2, ARP = 0.44,
            EXPERTISE = 26.2 },
        arms = { STR = 2.2, AGI = 1.92, AP = 1, HIT = 48.8, CRIT = 35.56, HASTE = 13.2, DPS = 17.24, DPS_OFF = 0, ARP = 0.5,
            EXPERTISE = 17.8 },
        -- BiS, balanced.
        protection = { STA = 1.15, STR = 0.63, AGI = 0.66, AP = 0.27, HIT = 6.8, CRIT = 6.86, HASTE = 2.8, DEF = 0.5,
            BLOCKVAL = 0.95, DODGE = 2.4, PARRY = 3.3, ARMOR = 0.08, DPS = 1.32, EXPERTISE = 7.9, ARP = 0.12 },
    },
    ROGUE = {
        -- "Assassination", "Combat Sinister" (the sim's default) and "Subtlety"
        assassination = { STA = 0.01, AGI = 2.06, STR = 1.1, AP = 1, HIT = 28, CRIT = 28.28, HASTE = 19.3, SPELLPEN = 0.65,
            DPS = 8.44, DPS_OFF = 4.16, EXPERTISE = 27.7, ARP = 0.4 },
        combat = { STA = 0.01, AGI = 1.96, STR = 1.1, AP = 1, HIT = 24.2, CRIT = 23.8, HASTE = 17.2, SPELLPEN = 0.19,
            DPS = 10.57, DPS_OFF = 2.93, EXPERTISE = 25.5, ARP = 0.41 },
        subtlety = { STA = 0.01, AGI = 1.93, STR = 1.1, AP = 1, HIT = 21.2, CRIT = 22.82, HASTE = 14.3, SPELLPEN = 0.16,
            DPS = 10.47, DPS_OFF = 2.27, EXPERTISE = 24.2, ARP = 0.33 },
    },
    HUNTER = {
        -- attack power on gear is ranged attack power too, so its value here is the sim's two added up
        -- Fold average hit into DPS at each measured preset's weapon speed, as in the sim's export.
        -- Turret uses Bloodseeker (3.3). Weave uses Deep Jungle Rifle (3.1) and Arcanite Reaper (3.8).
        beastmastery = { AGI = 1, INT = 0.81, AP = 0.34, RAP = 0.34, HIT = 13.2, CRIT = 12.18, HASTE = 8.4, MP5 = 0.66,
            DPS = 3.323, SPI = 0.21, ARP = 0.12 },
        marksmanship = { AGI = 1, INT = 0.81, AP = 0.34, RAP = 0.34, HIT = 13.2, CRIT = 12.18, HASTE = 8.4, MP5 = 0.66,
            DPS = 3.323, SPI = 0.21, ARP = 0.12 },
        -- "Weave" (the sim's default, and its first Survival build): DPS is the ranged weapon
        survival = { AGI = 1, STR = 0.22, INT = 0.44, AP = 0.39, RAP = 0.19, HIT = 14.3, CRIT = 11.62, HASTE = 5.2, MP5 = 0.1,
            DPS = 1.86, DPS_MELEE = 2.318, SPI = 0.03, ARP = 0.14, EXPERTISE = 6.4 },
    },
    SHAMAN = {
        -- "Pre-BiS"; hit is its value below the 8% cap
        enhancement = { STR = 2.2, AGI = 1.54, INT = 2.21, AP = 1, HIT = 77, CRIT = 40.74, HASTE = 25.2, SP = 1.38,
            SP_NATURE = 0.69, SP_FIRE = 0.69, SPELLPEN = 3.09, DPS = 14.44, SPI = 0.28, EXPERTISE = 50.2, ARP = 0.39 },
        -- "Default"; hit is its value below the 17% cap
        elemental = { INT = 0.19, SPI = 0.02, SP = 1, SP_NATURE = 0.69, SP_FIRE = 0.31, SPELLPEN = 1.81, HIT = 11.8,
            CRIT = 8.54, HASTE = 12.3, MP5 = 0.04 },
    },
    PALADIN = {
        -- "Unsealed Wrath" (the sim's default build); hit is its value 2% under the 8% cap
        retribution = { STR = 2.4, AGI = 1.79, INT = 1.11, SP = 1.46, SP_HOLY = 1.46, SPELLPEN = 0.17, AP = 1, HIT = 67.26,
            CRIT = 34.41, HASTE = 20.67, MP5 = 0.03, DPS = 14.25, ARP = 0.25, EXPERTISE = 53.41 },
    },
    DRUID = {
        -- "Pre-BiS"
        balance = { INT = 0.23, SPI = 0.02, SP = 1, SP_ARCANE = 0.62, SP_NATURE = 0.38, HIT = 11.5, CRIT = 10.08, HASTE = 10,
            MP5 = 0.08 },
        -- Separate Cat and Bear presets. The mixed Feral option follows Cat.
        feralcombat = { STR = 0.6, AGI = 0.68, INT = 0.05, SPI = 0.02, AP = 0.24, FAP = 0.24, HIT = 5.75, CRIT = 7.42,
            HASTE = 2.07, MP5 = 0.07, DPS = 2.17, ARP = 0.08, EXPERTISE = 5.5 },
        feralcat = { STR = 0.6, AGI = 0.68, INT = 0.05, SPI = 0.02, AP = 0.24, FAP = 0.24, HIT = 5.75, CRIT = 7.42,
            HASTE = 2.07, MP5 = 0.07, DPS = 2.17, ARP = 0.08, EXPERTISE = 5.5 },
        feralbear = { STA = 1.11, STR = 0.46, AGI = 0.44, AP = 0.21, FAP = 0.21, HIT = 7.33, CRIT = 4.83, HASTE = 1.49,
            DEF = 1.87, ARMOR = 0.2, DPS = 2.92, ARP = 0.07, EXPERTISE = 21.49, DODGE = 2.67 },
    },
    PRIEST = {
        -- "Shadow"; haste loses a little damage on the sim's build
        shadow = { INT = 0.26, SP = 1, SP_SHADOW = 1, SPELLPEN = 2.49, HIT = 12, CRIT = 13.86, HASTE = -0.9, MP5 = 0.01 },
        -- "Holy Raid Healing" and "Disc Raid Healing"; spell damage and healing gear heals in full
        holy = { HEAL = 1, SP = 1, CRIT = 3.22, HASTE = 4.8, INT = 0.3, SPI = 0.25, MP5 = 0.6 },
        discipline = { HEAL = 1, SP = 1, CRIT = 6.72, HASTE = 1, INT = 0.2, SPI = 0.1, MP5 = 0.19 },
    },
    -- no published weights: the other casters' numbers, with each spec's own school
    MAGE = {
        arcane = { INT = 0.25, SPI = 0.02, SP = 1, SP_ARCANE = 1, HIT = 12, CRIT = 11, HASTE = 8, MP5 = 0.1 },
        fire = { INT = 0.25, SPI = 0.02, SP = 1, SP_FIRE = 1, HIT = 12, CRIT = 11, HASTE = 8, MP5 = 0.1 },
        frost = { INT = 0.25, SPI = 0.02, SP = 1, SP_FROST = 1, HIT = 12, CRIT = 11, HASTE = 8, MP5 = 0.1 },
    },
    WARLOCK = {
        affliction = { INT = 0.2, SPI = 0.02, SP = 1, SP_SHADOW = 1, HIT = 12, CRIT = 9, HASTE = 8, MP5 = 0.05 },
        demonology = { INT = 0.2, SPI = 0.02, SP = 1, SP_SHADOW = 1, HIT = 12, CRIT = 10, HASTE = 8, MP5 = 0.05 },
        destruction = { INT = 0.2, SPI = 0.02, SP = 1, SP_SHADOW = 1, SP_FIRE = 0.5, HIT = 12, CRIT = 11, HASTE = 8, MP5 = 0.05 },
    },
}

-- the stats the Gear Score panel lists for each kind of spec, in this order: the main stat and
-- stamina first, then what matters for the role (tanks see their armor and avoidance)
local SHOW = {
    caster = { "INT", "STA", "SP", "SCHOOL", "HIT", "CRIT", "HASTE", "SPI", "MP5" },
    healer = { "INT", "STA", "HEAL", "CRIT", "HASTE", "SPI", "MP5" },
    melee = { "STR", "STA", "AGI", "AP", "HIT", "CRIT", "HASTE", "DPS" },
    agility = { "AGI", "STA", "STR", "AP", "HIT", "CRIT", "HASTE", "DPS" },
    feral = { "AGI", "STA", "STR", "AP", "FAP", "HIT", "CRIT", "HASTE" },
    bear = { "STA", "AGI", "STR", "ARMOR", "DEF", "DODGE", "AP", "FAP", "HIT", "CRIT" },
    ranged = { "AGI", "STA", "INT", "RAP", "AP", "HIT", "CRIT", "HASTE", "DPS" },
    tank = { "STA", "STR", "AGI", "ARMOR", "DEF", "DODGE", "PARRY", "BLOCK", "BLOCKVAL", "HIT" },
}
function Measure.ShowStats(class, spec, weights)
    local role = Measure.Role(class, spec)
    if class == "PALADIN" and spec == "protection" then role = "tank" end
    local list = SHOW[role] or SHOW.caster
    local out = {}
    for _, id in ipairs(list) do
        if id == "SCHOOL" then
            -- the spell schools this spec casts
            for _, s in ipairs(Measure.LIST) do
                if s.id:find("^SP_") and not s.id:find("_VS_") and (weights and (weights[s.id] or 0) > 0) then out[#out + 1] = s.id end
            end
        else
            out[#out + 1] = id
        end
    end
    return out
end

function Measure.Defaults(class, spec)
    local out = {}
    local own = SPEC[class or ""] and SPEC[class][spec or ""]
    for k, v in pairs(own or D[Measure.Role(class, spec)] or D.caster) do out[k] = v end
    return out
end

local function saved()
    if not FDJ.db then return {} end
    FDJ.db.bisWeights = FDJ.db.bisWeights or {}
    return FDJ.db.bisWeights
end

local function myClass()
    local _, c = UnitClass("player")
    return c
end

-- how much one school's spell damage is worth next to general spell damage, for the specs that cast it
local SCHOOL_SHARE = {
    MAGE = { arcane = { SP_ARCANE = 1 }, fire = { SP_FIRE = 1 }, frost = { SP_FROST = 1 } },
    WARLOCK = { affliction = { SP_SHADOW = 1 }, demonology = { SP_SHADOW = 1 }, destruction = { SP_SHADOW = 1, SP_FIRE = 0.5 } },
    PRIEST = { shadow = { SP_SHADOW = 1 } },
    DRUID = { balance = { SP_ARCANE = 0.62, SP_NATURE = 0.38 } },
    SHAMAN = { elemental = { SP_NATURE = 0.69, SP_FIRE = 0.31 }, enhancement = { SP_NATURE = 0.5, SP_FIRE = 0.5 } },
}
local function withSchools(w, class, spec)
    -- on Forever hit and crit are one stat each, for spells and weapons alike; weights saved
    -- before had separate spell hit and spell crit, which now count as hit and crit
    if w.SPELLCRIT or w.SPELLHIT then
        local copy = {}
        for k, v in pairs(w) do copy[k] = v end
        copy.CRIT = math.max(copy.CRIT or 0, copy.SPELLCRIT or 0)
        copy.HIT = math.max(copy.HIT or 0, copy.SPELLHIT or 0)
        copy.SPELLCRIT, copy.SPELLHIT = nil, nil
        w = copy
    end
    local share = SCHOOL_SHARE[class or ""] and SCHOOL_SHARE[class][spec or ""]
    -- the enemy kind picked in the settings: bonuses against it count like the normal stat
    local vs = Gear.Options and Gear.Options().vsType
    if vs then
        local extra = {}
        if w.SP then extra["SP_VS_" .. vs] = w.SP end
        if w.AP then extra["AP_VS_" .. vs] = w.AP end
        local copy = {}
        for k, v in pairs(w) do copy[k] = v end
        for k, v in pairs(extra) do if copy[k] == nil then copy[k] = v end end
        w = copy
    end
    if not share or not w.SP then return w end
    local out
    for id, f in pairs(share) do
        if w[id] == nil then
            out = out or {}
            out[id] = w.SP * f
        end
    end
    if not out then return w end
    for k, v in pairs(w) do if out[k] == nil then out[k] = v end end
    return out
end

-- Hit stops helping at the cap (WoWSims Forever: 17% for spells, 8% for melee). Your current hit
-- comes from the game (gear and talents); once you're at the cap hit is worth nothing, and close to
-- it, less. Only for your own character, since the game can't tell us another one's hit.
local SPELL_CAP, MELEE_CAP = 17, 8
local function num(v) return type(v) == "number" and not (issecretvalue and issecretvalue(v)) and v or 0 end
local function currentHit(spell)
    local rating = spell and CR_HIT_SPELL or CR_HIT_MELEE
    local fromRating = (GetCombatRatingBonus and rating) and num(GetCombatRatingBonus(rating)) or 0
    local other = spell and (GetSpellHitModifier and num(GetSpellHitModifier()) or 0) or (GetHitModifier and num(GetHitModifier()) or 0)
    return fromRating + other
end
-- "Hit cap first": below the cap, 1% hit is worth twice the best other rating stat (crit, haste,
-- dodge...), so hit wins over everything until you reach it. WoWSims Forever has no raid buffs or
-- debuffs that give hit, so only gear and talents count toward it.
local RATING_STATS = { "CRIT", "HASTE", "DODGE", "PARRY", "EXPERTISE" }
local function withHitCap(w, class)
    if class ~= myClass() then return w end
    local caster = (w.SP or w.HEAL) and not w.AP
    local room = (caster and SPELL_CAP or MELEE_CAP) - currentHit(caster)
    local first = Gear.Options and Gear.Options().hitFirst and w.HIT and room > 0
    if room >= 2 and not first then return w end
    local copy = {}
    for k, v in pairs(w) do copy[k] = v end
    if copy.HIT then
        if first then
            local best = 0
            for _, k in ipairs(RATING_STATS) do best = math.max(best, copy[k] or 0) end
            copy.HIT = math.max(copy.HIT, best * 2)
        end
        if room < 2 then copy.HIT = copy.HIT * math.max(0, room) / 2 end
    end
    return copy
end
Measure.HitCap = function(caster) return caster and SPELL_CAP or MELEE_CAP end
Measure.CurrentHit = currentHit

-- the values as set (for the Weights window and exports), without the school split or hit cap
function Measure.RawStatValues(class, spec)
    class = class or myClass()
    spec = spec or Gear.SpecOf()
    local mine = saved()[class .. ":" .. tostring(spec)] or (spec == "feralcat" and saved()[class .. ":feralcombat"]) or nil
    if type(mine) == "table" and next(mine) then return mine, true end
    return Measure.Defaults(class, spec), false
end

-- which class a set of weights is for (a hunter's weapons are valued differently)
local weightClass = setmetatable({}, { __mode = "k" })
function Measure.WeightClass(weights) return weights and weightClass[weights] or myClass() end

function Measure.StatValues(class, spec)
    class = class or myClass()
    spec = spec or Gear.SpecOf()
    local mine = saved()[class .. ":" .. tostring(spec)] or (spec == "feralcat" and saved()[class .. ":feralcombat"]) or nil
    local custom = type(mine) == "table" and next(mine) ~= nil
    local w = withHitCap(withSchools(custom and mine or Measure.Defaults(class, spec), class, spec), class)
    if w.ATKSPEED == nil and w.HASTE and (w.AP or w.RAP or w.FAP) then
        local copy = {}
        for k, v in pairs(w) do copy[k] = v end
        copy.ATKSPEED = w.HASTE
        w = copy
    end
    weightClass[w] = class
    return w, custom
end

function Measure.SetStatValue(id, value, class, spec)
    class = class or myClass()
    spec = spec or Gear.SpecOf()
    local key = class .. ":" .. tostring(spec)
    local w = saved()[key]
    if not w then
        w = Measure.Defaults(class, spec)
        saved()[key] = w
    end
    -- Zero can override a derived weight, e.g. Fire damage inherited from Spell Damage.
    local derived = id == "ATKSPEED" or id == "DPS_OFF" or id:find("^SP_")
    w[id] = (value and (value ~= 0 or derived)) and value or nil
    FDJ:Emit("FDJ_GEAR_WEIGHTS")
end

function Measure.ResetStatValues(class, spec)
    saved()[(class or myClass()) .. ":" .. tostring(spec or Gear.SpecOf())] = nil
    FDJ:Emit("FDJ_GEAR_WEIGHTS")
end

local WEIGHT_KEYS = {
    strength = "STR", agility = "AGI", stamina = "STA", intellect = "INT", spirit = "SPI",
    ap = "AP", attackpower = "AP", rap = "RAP", rangedattackpower = "RAP",
    spelldamage = "SP", spellpower = "SP", healing = "HEAL", bonushealing = "HEAL",
    dps = "DPS", meleedps = "DPS", rangeddps = "DPS", weapondps = "DPS",
    hitrating = "HIT", hit = "HIT", meleehit = "HIT", spellhit = "HIT", hitpercent = "HIT",
    critrating = "CRIT", crit = "CRIT", meleecrit = "CRIT", spellcrit = "CRIT", critpercent = "CRIT",
    hasterating = "HASTE", haste = "HASTE", spellhaste = "HASTE",
    mp5 = "MP5", manaregen = "MP5", armor = "ARMOR", defenserating = "DEF", defense = "DEF",
    dodgerating = "DODGE", dodge = "DODGE", parryrating = "PARRY", parry = "PARRY",
    blockrating = "BLOCK", block = "BLOCK", blockvalue = "BLOCKVAL",
    fireresist = "FIRE", natureresist = "NATURE", frostresist = "FROST", shadowresist = "SHADOW", arcaneresist = "ARCANE",
}
WEIGHT_KEYS.offhanddps = "DPS_OFF"
WEIGHT_KEYS.expertiserating = "EXPERTISE"
WEIGHT_KEYS.armorpenetration = "ARP"
WEIGHT_KEYS.feralap = "FAP"
WEIGHT_KEYS.spellpenetration = "SPELLPEN"
WEIGHT_KEYS.spellpiercing = "SPELLPEN"
for _, s in ipairs(Measure.LIST) do
    WEIGHT_KEYS[s.id:lower()] = s.id
    -- (ids are looked up with everything but letters taken out, like every other key)
    WEIGHT_KEYS[(s.id:lower():gsub("[^%a]", ""))] = s.id
    WEIGHT_KEYS[s.label:lower():gsub("[^%a]", "")] = s.id
end

local WEIGHT_OUT = {
    STR = "Strength", AGI = "Agility", STA = "Stamina", INT = "Intellect", SPI = "Spirit", AP = "Ap", RAP = "Rap",
    SP = "SpellDamage", HEAL = "Healing", DPS = "MeleeDps", HIT = "HitRating", CRIT = "CritRating", HASTE = "HasteRating", MP5 = "Mp5",
    SPELLHIT = "SpellHit", SPELLCRIT = "SpellCrit", FAP = "FeralAp", DPS_OFF = "OffHandDps", SPELLPEN = "SpellPenetration",
    SP_ARCANE = "ArcaneSpellDamage", SP_FIRE = "FireSpellDamage", SP_FROST = "FrostSpellDamage",
    SP_HOLY = "HolySpellDamage", SP_NATURE = "NatureSpellDamage", SP_SHADOW = "ShadowSpellDamage",
    ARP = "ArmorPenetration", EXPERTISE = "ExpertiseRating",
    ARMOR = "Armor", DEF = "DefenseRating", DODGE = "DodgeRating", PARRY = "ParryRating", BLOCK = "BlockRating", BLOCKVAL = "BlockValue",
    FIRE = "FireResist", NATURE = "NatureResist", FROST = "FrostResist", SHADOW = "ShadowResist", ARCANE = "ArcaneResist",
}

function Measure.FromText(text, class, spec)
    text = text or ""
    class = class or myClass()
    local body = text:match("%b()")
    body = body and body:sub(2, -2) or text
    local pawn = body:lower():find("^%s*pawn%s*:")
    local got, n, melee = {}, 0, nil
    for key, value in body:gmatch("([%a][%w%s_]-)%s*[=:]%s*\"?(%-?[%d%.]+)\"?") do
        local k = key:lower():gsub("[^%a]", "")
        local id = WEIGHT_KEYS[k]
        local v = tonumber(value)
        if k == "meleedps" then
            melee = v and math.abs(v) < math.huge and v or nil
            if class == "HUNTER" then id = "DPS_MELEE" end
        elseif k == "rangeddps" and class ~= "HUNTER" then
            id = nil
        end
        if id and v and math.abs(v) < math.huge then
            got[id] = v
            n = n + 1
        end
    end
    if n == 0 then
        FDJ.Print(L.BIS_WEIGHTS_BAD)
        return false
    end
    -- Pawn adds OffHandDps to MeleeDps. Older FojjiCore strings use Dps and an absolute off-hand value.
    if pawn and melee then
        if got.DPS_OFF then got.DPS_OFF = got.DPS_OFF + melee
        elseif body:find("WoWSims", 1, true) then got.DPS_OFF = 0 end
    end
    saved()[class .. ":" .. tostring(spec or Gear.SpecOf())] = got
    FDJ:Emit("FDJ_GEAR_WEIGHTS")
    FDJ.Print(L.BIS_WEIGHTS_IMPORTED:format(n))
    return true
end

function Measure.ToText(class, spec)
    class = class or myClass()
    spec = spec or Gear.SpecOf()
    local w = Measure.RawStatValues(class, spec)
    local parts = {}
    for _, s in ipairs(Measure.LIST) do
        local key, value = WEIGHT_OUT[s.id] or s.id, w[s.id]
        if value then
            if class == "HUNTER" and s.id == "DPS" then key = "RangedDps"
            elseif class == "HUNTER" and s.id == "DPS_MELEE" then key = "MeleeDps"
            elseif s.id == "DPS_OFF" then
                value = value - (w[class == "HUNTER" and "DPS_MELEE" or "DPS"] or 0)
            end
            parts[#parts + 1] = ("%s=%s"):format(key, tostring(value))
        end
    end
    local c = class:sub(1, 1) .. class:sub(2):lower()
    local specName = spec
    for _, sp in ipairs(Gear.Specs()) do if sp.key == spec then specName = sp.name end end
    specName = tostring(specName):gsub("%s", "")
    return ('( Pawn: v1: "FojjiCore %s": Class=%s, Spec=%s, %s )'):format(specName, c, specName, table.concat(parts, ", "))
end

local SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18, 19 }
Measure.SLOTS = SLOTS

-- which weight a weapon's DPS counts under, by the slot it is worn in: the main weapon is "DPS"
-- (a hunter's is the ranged one), the off hand "DPS_OFF", a hunter's melee weapon "DPS_MELEE"
local MELEE_LOC = { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true }
local RANGED_LOC = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
function Measure.DpsStat(slot, class)
    if class == "HUNTER" then
        return slot == 18 and "DPS" or (slot == 16 and "DPS_MELEE") or (slot == 17 and "DPS_OFF") or nil
    end
    return slot == 16 and "DPS" or (slot == 17 and "DPS_OFF") or nil
end
local function dpsStatForLoc(loc, class)
    if RANGED_LOC[loc] then return Measure.DpsStat(18, class) end
    if MELEE_LOC[loc] then return Measure.DpsStat(16, class) end
    if loc == "INVTYPE_WEAPONOFFHAND" then return Measure.DpsStat(17, class) end
    return nil
end

-- enchants: { [slot] = enchant } adds each one's stats to the slot's item
function Measure.Sum(set, class, enchants, worn)
    local total, effects, missing = {}, {}, 0
    local mh = set[16] and Measure.Item(set[16])
    local isTwoHander = mh and mh.loc == "INVTYPE_2HWEAPON"
    class = class or select(2, UnitClass("player"))
    local Ench = Gear.Enchants
    for _, slot in ipairs(SLOTS) do
        local id = set[slot]
        if id and not (slot == 17 and isTwoHander) then
            local item = worn and worn[slot] == id and Measure.WornItem(slot) or Measure.Item(id)
            if item then
                local dps = Measure.DpsStat(slot, class)
                for k, v in pairs(item.stats) do
                    if k ~= "DPS" then
                        total[k] = (total[k] or 0) + v
                    elseif dps then
                        total[dps] = (total[dps] or 0) + v
                    end
                end
                for _, e in ipairs(item.effects) do effects[#effects + 1] = e end
                local row = enchants and enchants[slot]
                if row and Ench then
                    for k, v in pairs(Ench.Stats(row, id)) do
                        if k ~= "DPS" then
                            total[k] = (total[k] or 0) + v
                        elseif dps then
                            total[dps] = (total[dps] or 0) + v
                        end
                    end
                    if row.text then effects[#effects + 1] = row.text end
                end
            else
                missing = missing + 1
            end
        end
    end
    return total, effects, missing
end

function Measure.Value(total, weights)
    local s = 0
    for k, v in pairs(total) do s = s + (weights[k] or 0) * v end
    return s
end

-- an item's worth on its own: its weapon DPS counts as the slot it normally goes in would
function Measure.ItemValue(itemID, weights, item)
    item = item or Measure.Item(itemID)
    if not item then return nil end
    weights = weights or Measure.StatValues()
    local value = Measure.Value(item.stats, weights)
    local dps = item.stats.DPS
    if dps then
        local as = dpsStatForLoc(item.loc, Measure.WeightClass(weights))
        value = value - dps * (weights.DPS or 0) + dps * (as and weights[as] or 0)
    end
    return value
end

function Measure.Worn(unit)
    local set = {}
    for _, slot in ipairs(SLOTS) do
        local id = GetInventoryItemID(unit or "player", slot)
        if id then set[slot] = id end
    end
    return set
end

-- the planned set, and the enchant on each of its slots: the one planned, or for a slot that
-- keeps what you wear (nothing planned, or the planned item is the one equipped) the one on it now
function Measure.PlannedSet(charKey, keepWorn)
    local set, enchants = {}, {}
    local Ench = Gear.Enchants
    for _, g in ipairs(Gear.GROUPS) do
        for i, slot in ipairs(g.slots) do
            local id = Gear.SlotPick and Gear.SlotPick(g, i, charKey) or Gear.ItemsIn(g, charKey)[i]
            local worn = keepWorn and GetInventoryItemID("player", slot) or nil
            local row = id and Ench and Ench.Planned(g, i, charKey) or nil
            if not row and Ench and worn and (not id or id == worn) then row = Ench.Worn(slot) end
            if not id then id = worn end
            set[slot] = id
            enchants[slot] = row
        end
    end
    return set, enchants
end

function Measure.WornEnchants(unit)
    local out = {}
    local Ench = Gear.Enchants
    if not Ench then return out end
    for _, slot in ipairs(SLOTS) do out[slot] = Ench.Worn(slot, unit) end
    return out
end

function Measure.GearScore(set, weights, class, enchants)
    local total, _, missing = Measure.Sum(set, class, enchants)
    return math.floor(Measure.Value(total, weights) + 0.5), missing
end

local scores = {}
local lastAsk = 0

-- The tooltip's gear score is the familiar GearScore number: item level and
-- quality per slot, weighted by slot. It's the same scale for every class and
-- spec, so a tank's armour or a big two-hander no longer inflates it.
local SLOT_MOD = {
    INVTYPE_HEAD = 1, INVTYPE_CHEST = 1, INVTYPE_ROBE = 1, INVTYPE_LEGS = 1,
    INVTYPE_SHOULDER = 0.75, INVTYPE_WAIST = 0.75, INVTYPE_FEET = 0.75, INVTYPE_HAND = 0.75,
    INVTYPE_NECK = 0.5625, INVTYPE_WRIST = 0.5625, INVTYPE_FINGER = 0.5625, INVTYPE_CLOAK = 0.5625, INVTYPE_TRINKET = 0.5625,
    INVTYPE_2HWEAPON = 2, INVTYPE_WEAPON = 1, INVTYPE_WEAPONMAINHAND = 1, INVTYPE_WEAPONOFFHAND = 1,
    INVTYPE_SHIELD = 1, INVTYPE_HOLDABLE = 1,
    INVTYPE_RANGED = 0.3164, INVTYPE_RANGEDRIGHT = 0.3164, INVTYPE_THROWN = 0.3164, INVTYPE_RELIC = 0.3164,
}
local HUNTER_WEAPON = { INVTYPE_2HWEAPON = true, INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local HUNTER_RANGED = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true }
local LOW = { [4] = { 26, 1.2 }, [3] = { 0.75, 1.8 }, [2] = { 8, 2 } }
local SKIP = { [4] = true, [19] = true } -- shirt and tabard

local function itemScore(id, class)
    local _, _, rarity, ilvl, _, _, _, _, loc = C_Item.GetItemInfo(id)
    if not rarity or not ilvl or not loc or loc == "" then return nil end
    local mod = SLOT_MOD[loc or ""]
    if not mod then return 0, ilvl end
    local scale = 1.8618
    if rarity == 5 then scale, rarity = scale * 1.3, 4
    elseif rarity <= 1 then scale, rarity = scale * 0.005, 2
    elseif rarity > 5 then rarity = 3 end
    if class == "HUNTER" then
        if HUNTER_WEAPON[loc] then mod = mod * 0.3164 elseif HUNTER_RANGED[loc] then mod = mod * 5.3224 end
    end
    local f = LOW[rarity]
    local score = math.floor(((ilvl - f[1]) / f[2]) * mod * scale)
    return math.max(0, score), ilvl
end

function Measure.TooltipScore(set, class)
    local total, sum, n, missing = 0, 0, 0, 0
    local twoHander = false
    -- a two-hander in the main hand: whatever is in the off hand can't be worn with it
    local mainLoc = set[16] and select(4, C_Item.GetItemInfoInstant(set[16]))
    local skipOff = mainLoc == "INVTYPE_2HWEAPON"
    for _, slot in ipairs(SLOTS) do
        local id = set[slot]
        if slot == 17 and skipOff then id = nil end
        if id and not SKIP[slot] then
            local score, ilvl = itemScore(id, class)
            if score then
                total = total + score
                sum, n = sum + ilvl, n + 1
                if slot == 16 then
                    local _, _, _, _, _, _, _, _, loc = C_Item.GetItemInfo(id)
                    twoHander = loc == "INVTYPE_2HWEAPON"
                end
            else
                C_Item.RequestLoadItemDataByID(id)
                missing = missing + 1
            end
        end
    end
    -- a two-hander fills both hands, so it counts twice in the average item level
    if twoHander and (skipOff or not set[17]) then
        local _, _, _, ilvl = C_Item.GetItemInfo(set[16])
        if ilvl then sum, n = sum + ilvl, n + 1 end
    end
    return total, n > 0 and math.floor(sum / n + 0.5) or nil, missing, n
end

local function slotItem(unit, slot)
    local id = GetInventoryItemID(unit, slot)
    if FDJ.Secret(id) then return nil, true end
    if id and id > 0 then return id end
    local link = GetInventoryItemLink(unit, slot)
    if FDJ.Secret(link) then return nil, true end
    if link then
        id = tonumber(link:match("item:(%d+)"))
        if id and id > 0 then return id end
        return nil, true
    end
    local icon = GetInventoryItemTexture and GetInventoryItemTexture(unit, slot)
    if FDJ.Secret(icon) or icon and icon ~= 0 then return nil, true end
    local quality = GetInventoryItemQuality and GetInventoryItemQuality(unit, slot)
    return nil, FDJ.Secret(quality) or quality ~= nil
end

local function readGear(unit, previous)
    local _, class = UnitClass(unit)
    local set, blocked, same = {}, false, previous ~= nil
    for _, slot in ipairs(SLOTS) do
        local skipOff = slot == 17 and set[16] and select(4, C_Item.GetItemInfoInstant(set[16])) == "INVTYPE_2HWEAPON"
        if not SKIP[slot] and not skipOff then
            local id, waiting = slotItem(unit, slot)
            set[slot] = id
            if waiting then blocked = true end
            if same and previous.set[slot] ~= id then same = false end
        end
    end
    return { set = set, class = class, blocked = blocked, stable = same and previous.stable + 1 or 0 }
end

local function lineText(data, ilvl)
    local text = L.BIS_GS_LINE:format(FDJ.Paint("amber", tostring(data.score)))
    if ilvl and data.ilvl then text = text .. FDJ.Paint("dim", "  ·  ") .. L.BIS_ILVL_LINE:format(data.ilvl) end
    return text
end
-- another addon (EllesmereUI and the like) already showing an item level line on unit tooltips:
-- then the gear score line leaves its own item level out, so it never shows twice
local ILVL_PREFIX = (type(ITEM_LEVEL) == "string" and ITEM_LEVEL:match("^(.-)%s*%%d")) or "Item Level"
local ILVL_PLAIN = "Item Level"
local ellesmere
local function ellesmereLoaded()
    if ellesmere ~= nil then return ellesmere end
    ellesmere = false
    local count = (C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetNumAddOns()) or (GetNumAddOns and GetNumAddOns()) or 0
    for i = 1, count do
        local name = (C_AddOns and C_AddOns.GetAddOnInfo and C_AddOns.GetAddOnInfo(i)) or (GetAddOnInfo and GetAddOnInfo(i))
        local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(i)) or (IsAddOnLoaded and IsAddOnLoaded(i))
        if type(name) == "string" and name:lower():find("^ellesmere") and loaded then ellesmere = true break end
    end
    return ellesmere
end
-- the gear score line already on this tooltip, if there is one
local GS_PREFIX = (L.BIS_GS_LINE:match("^(.-)%%s") or L.BIS_GS_LINE)
local function existingLine(tooltip)
    local name = tooltip:GetName()
    if not name then return nil end
    for i = 1, tooltip:NumLines() or 0 do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if type(t) == "string" and not FDJ.Secret(t) and t:find(GS_PREFIX, 1, true) == 1 then return fs end
    end
end
local function otherItemLevel(tooltip)
    local name = tooltip:GetName()
    if not name then return false end
    for i = 1, tooltip:NumLines() or 0 do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if type(t) == "string" and not FDJ.Secret(t) and t:find(GS_PREFIX, 1, true) ~= 1 then
            t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            if t:find(ILVL_PREFIX, 1, true) == 1 or t:find(ILVL_PLAIN, 1, true) == 1 then return true end
        end
    end
    return false
end
-- keep the gear score line last: when another addon adds a line after ours, everything below
-- ours moves up one and ours goes to the bottom (texts and colours are moved, the line count stays)
local function keepLast(tooltip)
    if InCombatLockdown() or not tooltip.fcGS then return end
    local name = tooltip:GetName()
    local n = tooltip:NumLines() or 0
    if not name or n < 2 then return end
    local at
    for i = 1, n do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if type(t) == "string" and not FDJ.Secret(t) and t:find(GS_PREFIX, 1, true) == 1 then at = i break end
    end
    if not at or at == n then return end
    local L0, R0 = _G[name .. "TextLeft" .. at], _G[name .. "TextRight" .. at]
    local ours, r, g, b = L0:GetText(), L0:GetTextColor()
    for i = at, n - 1 do
        local L1, R1 = _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i]
        local L2, R2 = _G[name .. "TextLeft" .. (i + 1)], _G[name .. "TextRight" .. (i + 1)]
        if not (L1 and L2) then return end
        local lt = L2:GetText()
        if type(lt) == "string" and FDJ.Secret(lt) then return end
        L1:SetText(lt) L1:SetTextColor(L2:GetTextColor())
        if R1 and R2 then
            local rt = R2:GetText()
            if type(rt) == "string" and FDJ.Secret(rt) then return end
            R1:SetText(rt) R1:SetTextColor(R2:GetTextColor())
            R1:SetShown(R2:IsShown())
        end
    end
    local Ln, Rn = _G[name .. "TextLeft" .. n], _G[name .. "TextRight" .. n]
    Ln:SetText(ours) Ln:SetTextColor(r, g, b)
    if Rn then Rn:SetText("") Rn:Hide() end
end
local lastHooked = {}
local function hookLast(tooltip)
    if lastHooked[tooltip] or not hooksecurefunc then return end
    lastHooked[tooltip] = true
    -- other addons call Show after adding their lines, so check then
    hooksecurefunc(tooltip, "Show", function(self) pcall(keepLast, self) end)
    if tooltip.HookScript then
        tooltip:HookScript("OnTooltipCleared", function(self) self.fcGS, self.fcGSUnit = nil, nil end)
    end
end

-- one gear score line per tooltip: a fresh score replaces the old one instead of adding a second
local function addLine(tooltip, data)
    if not data or not data.score then return end
    tooltip.fcGS = data
    -- in combat unit tooltips carry protected text, so they're never read: just add the line
    -- (no inspects happen in combat either, so nothing arrives to replace it)
    if not InCombatLockdown() then
        local own = not otherItemLevel(tooltip)
        local fs = existingLine(tooltip)
        if fs then fs:SetText(lineText(data, own)) keepLast(tooltip) return end
        tooltip:AddLine(Addon.TrText(lineText(data, own)), 0.85, 0.87, 0.9)
        -- another addon may add its item level line just after ours: look again a moment later
        if own and C_Timer then
            C_Timer.After(0, function()
                if tooltip.fcGS ~= data or InCombatLockdown() or not tooltip:IsShown() or not otherItemLevel(tooltip) then return end
                local line = existingLine(tooltip)
                if line then line:SetText(lineText(data, false)) keepLast(tooltip) tooltip:Show() end
            end)
        end
        return
    end
    tooltip:AddLine(Addon.TrText(lineText(data, not ellesmereLoaded())), 0.85, 0.87, 0.9)
end

-- Prefer a unit token that stays valid after the mouse moves away (target,
-- focus, group), so the inspect answer can still be read; mouseover last.
local function unitToken(guid)
    local function same(u)
        if not UnitExists(u) then return false end
        local g = UnitGUID(u)
        return not FDJ.Secret(g) and g and g == guid
    end
    for _, u in ipairs({ "target", "focus", "player" }) do
        if same(u) then return u end
    end
    if IsInGroup() then
        local prefix = IsInRaid() and "raid" or "party"
        for i = 1, (IsInRaid() and 40 or 4) do
            if same(prefix .. i) then return prefix .. i end
        end
    end
    if same("mouseover") then return "mouseover" end
end

-- raid and party frames (EllesmereUI's, for one) can show players on a tooltip of their own
-- rather than GameTooltip, so the score goes on whichever tooltip is showing the player
local liveTip = GameTooltip
local function tooltipUnit(tooltip, data)
    if not (tooltip and tooltip.GetUnit) then return nil end
    local _, unit = tooltip:GetUnit()
    if type(unit) == "string" and not FDJ.Secret(unit) and UnitExists(unit) then return unit end
    local guid = data and data.guid
    if FDJ.Secret(guid) then return nil end
    if type(guid) == "string" then return unitToken(guid) end
    return UnitExists("mouseover") and "mouseover" or nil
end

local pendingGear = {}
local delays = { 0.12, 0.28, 0.6, 1, 2 }

local function refreshScore(guid, unit, attempt, previous)
    local gear = readGear(unit, previous)
    local score, ilvl, missing, slots = Measure.TooltipScore(gear.set, gear.class)
    local me = UnitIsUnit(unit, "player")
    local complete = slots == 17 or me and not gear.blocked
    local settled = false
    if not complete and not gear.blocked and not delays[attempt] and gear.stable >= 2 then
        local level = UnitLevel(unit)
        if not FDJ.Secret(level) and level and level > 0 then
            settled = slots >= math.min(15, math.ceil(level / 4)) and (level < 60 or gear.set[16] ~= nil)
        end
    end
    pendingGear[guid] = nil
    if missing > 0 or not ilvl or not (complete or settled) then
        local delay = delays[attempt]
        if not delay then return end
        pendingGear[guid] = gear
        C_Timer.After(delay, function()
            if pendingGear[guid] ~= gear then return end
            pendingGear[guid] = nil
            if InCombatLockdown() or not (Gear.Enabled() and Gear.Options().gearScore) then return end
            local current = UnitGUID(unit)
            local token = not FDJ.Secret(current) and current == guid and unit or unitToken(guid)
            if token then refreshScore(guid, token, attempt + 1, gear) end
        end)
        return
    end
    local known = scores[guid]
    if not complete and known and known.slots > slots and GetTime() < known.expires then
        known.stale = nil
        return
    end
    scores[guid] = { score = score, ilvl = ilvl, slots = slots, expires = GetTime() + (complete and 60 or 10) }
    if me and attempt == 1 then return end
    -- in combat the tooltip can't be read, so a late answer would add a second line; it shows next hover
    if InCombatLockdown() then return end
    local tip = liveTip
    local tipUnit = tip and tip.fcGSUnit == guid and tip:IsShown() and tooltipUnit(tip)
    local tipGuid = tipUnit and UnitGUID(tipUnit)
    if not FDJ.Secret(tipGuid) and tipGuid and tipGuid == guid and scores[guid].score then
        addLine(tip, scores[guid])
        tip:Show()
    end
end

local lastExternal, sending, retry
local function pauseHover()
    lastExternal = GetTime()
    if retry then retry:Cancel() retry = nil end
end

local watching = NotifyInspect and hooksecurefunc and pcall(hooksecurefunc, "NotifyInspect", function()
    if not sending then pauseHover() end
end)
if InspectUnit and hooksecurefunc then pcall(hooksecurefunc, "InspectUnit", pauseHover) end

local function inspectBusy()
    if not watching or sending or InCombatLockdown() then return true end
    if InspectFrame and InspectFrame:IsShown() then return true end
    local pending = InspectFrame and (FDJ.Secret(InspectFrame.unit) or InspectFrame.unit)
    if pending and not lastExternal then lastExternal = GetTime() end
    if lastExternal and GetTime() - lastExternal < (pending and 30 or 10) then return true end
    local spells = _G.PlayerSpellsFrame
    if spells and spells.IsInspecting then
        local ok, open = pcall(spells.IsInspecting, spells)
        if not ok or FDJ.Secret(open) or open then return true end
    end
    return false
end

local function canAsk(unit)
    if not (CanInspect and CanInspect(unit)) then return false end
    if CheckInteractDistance then
        local ok, near = pcall(CheckInteractDistance, unit, 1)
        if ok and not near then return false end
    end
    return GetTime() - lastAsk > 1.5
end

local unitTooltip
function unitTooltip(tooltip, data)
    if not (Gear.Enabled() and Gear.Options().gearScore) then return end
    if not tooltip or tooltip == ItemRefTooltip or (tooltip.IsForbidden and tooltip:IsForbidden()) then return end
    local unit = tooltipUnit(tooltip, data)
    if not unit or not UnitIsPlayer(unit) or not UnitIsFriend("player", unit) then return end
    local guid = UnitGUID(unit)
    if FDJ.Secret(guid) or not guid then return end
    if data and (FDJ.Secret(data.guid) or data.guid and data.guid ~= guid) then return end
    hookLast(tooltip)
    tooltip.fcGSUnit = guid
    if UnitIsUnit(unit, "player") and not pendingGear[guid] and (not scores[guid] or scores[guid].stale) then
        refreshScore(guid, "player", 1)
    end
    liveTip = tooltip
    local known = scores[guid]
    if known then addLine(tooltip, known) end
    -- out of combat, hovering someone (in the world or on a unit frame) re-checks their gear once
    -- the score is more than a few seconds old, so a gear change shows up the next time you hover
    -- gear changes mark scores stale (UNIT_INVENTORY_CHANGED), so a minute between re-checks is plenty
    if (not known or known.stale or GetTime() > known.expires) and not UnitIsUnit(unit, "player") then
        if pendingGear[guid] or inspectBusy() then return end
        local asking = unitToken(guid) or unit
        if canAsk(asking) then
            lastAsk = GetTime()
            sending = true
            pcall(NotifyInspect, asking)
            sending = false
        elseif not retry and GetTime() - lastAsk <= 1.5 then
            retry = C_Timer.NewTimer(1.6, function()
                retry = nil
                local tip = liveTip
                if inspectBusy() or not tip or tip.fcGSUnit ~= guid or not tip:IsShown() then return end
                local u = tooltipUnit(tip)
                local g = u and UnitGUID(u)
                local d = scores[guid]
                if not FDJ.Secret(g) and g and g == guid and (not d or d.stale or GetTime() > d.expires) then
                    pcall(unitTooltip, tip)
                end
            end)
        end
    end
end

local function onUnitTooltip(tooltip, data)
    pcall(unitTooltip, tooltip, data)
end

FDJ:On("PLAYER_EQUIPMENT_CHANGED", function()
    local me = UnitGUID("player")
    if me and scores[me] then scores[me].stale = true end
end)
FDJ:On("FDJ_GEAR_WEIGHTS", function()
    local me = UnitGUID("player")
    if me and scores[me] then scores[me].stale = true end
end)
-- someone in your group (or your target) changed gear: re-check them next time they're hovered
FDJ:On("UNIT_INVENTORY_CHANGED", function(unit)
    if not unit or unit == "player" or not UnitExists(unit) then return end
    local g = UnitGUID(unit)
    if not FDJ.Secret(g) and g and scores[g] then scores[g].stale = true end
end)
-- keep scores across zones (players' gear rarely changes); just drop old ones
FDJ:On("ZONE_CHANGED_NEW_AREA", function()
    local me, now = UnitGUID("player"), GetTime()
    for guid, d in pairs(scores) do
        if guid ~= me and now - d.expires > 1800 then scores[guid] = nil end
    end
end)

FDJ:On("INSPECT_READY", function(guid)
    if FDJ.Secret(guid) or not guid then return end
    -- also take the answer when you inspect someone yourself, so their score is fresh
    if not (Gear.Enabled() and Gear.Options().gearScore) then return end
    if InCombatLockdown() then return end
    local unit = unitToken(guid)
    if unit then refreshScore(guid, unit, 1) end
end)

FDJ:On("PLAYER_LOGIN", function()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, onUnitTooltip)
    else
        GameTooltip:HookScript("OnTooltipSetUnit", onUnitTooltip)
    end
end)
