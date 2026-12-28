local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
if not Games then return end

local Brawl = {}
Games.Brawl = Brawl

local floor = math.floor
local TPS = 40
Brawl.TPS = TPS
Brawl.Order = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

local JOBS = {
    { key = "quick", name = "Quick hit", color = { .93, .93, .96 } },
    { key = "heavy", name = "Heavy hit", color = { 1, .52, .16 } },
    { key = "stop", name = "Stopper", color = { .34, .74, 1 } },
    { key = "trick", name = "Class trick", color = { .44, .90, .50 } },
    { key = "finish", name = "Finisher", color = { 1, .82, .26 } },
}
Brawl.Jobs = JOBS

local CLASSES = {
    WARRIOR = {
        name = "Warrior", power = "rage", hp = 1250, near = true, fx = "steel",
        { id = 1715, name = "Hamstring", icon = "Ability_ShockWave", kind = "melee", wind = .20, rest = .30, cd = 2.2, cost = 6, reach = 151, lunge = 55, dmg = 81, slow = 2.5 },
        { id = 12294, name = "Mortal Strike", icon = "Ability_Warrior_SavageBlow", kind = "melee", wind = .45, rest = .40, cd = 5, cost = 16, reach = 158, lunge = 78, dmg = 194, brk = true },
        { id = 100, name = "Charge", icon = "Ability_Warrior_Charge", kind = "dash", wind = 0, rest = .35, cd = 8, cost = 0, reach = 425, dmg = 50, stun = .6, stop = true, gain = 20 },
        { id = 2565, name = "Shield Block", icon = "Ability_Defend", kind = "parry", wind = 0, rest = .20, cd = 7.5, cost = 8, last = .58 },
        { id = 5308, name = "Execute", icon = "INV_Sword_48", kind = "melee", wind = .75, rest = .40, cd = 1, cost = 0, reach = 160, lunge = 150, dmg = 194, missing = 20, brk = true },
    },
    PALADIN = {
        name = "Paladin", power = "mana", hp = 1340, near = true, fx = "holy",
        { id = 20271, name = "Judgement", icon = "Spell_Holy_RighteousFury", kind = "shot", speed = 500, height = 237, wind = 0, rest = .40, cd = 2.4, cost = 8, reach = 800, dmg = 78 },
        { id = 26573, name = "Consecration", icon = "Spell_Holy_InnerFire", kind = "area", wind = .5, rest = .35, cd = 6, cost = 20, reach = 195, dmg = 120, brk = true, zone = { last = 3, every = .5, dmg = 13 } },
        { id = 853, name = "Hammer of Justice", icon = "Spell_Holy_SealOfMight", kind = "shot", speed = 470, height = 237, wind = 0, rest = .30, cd = 8.5, cost = 10, reach = 800, dmg = 39, stun = .8, stop = true },
        { id = 19750, name = "Flash of Light", icon = "Spell_Holy_FlashHeal", kind = "heal", wind = .70, rest = .20, cd = 9.5, cost = 22, heal = 92 },
        { id = 24275, name = "Hammer of Wrath", icon = "Ability_ThunderClap", kind = "shot", speed = 550, height = 54, wind = .75, rest = .55, cd = 1, cost = 0, reach = 800, dmg = 304 },
    },
    HUNTER = {
        name = "Hunter", power = "mana", hp = 1200, fx = "nature",
        { id = 3044, name = "Arcane Shot", icon = "Ability_ImpalingBolt", kind = "shot", speed = 530, height = 237, wind = 0, rest = .40, cd = 2.2, cost = 8, reach = 800, dmg = 65 },
        { id = 2643, name = "Multi-Shot", icon = "Ability_UpgradeMoonGlaive", kind = "shot", speed = 445, height = 54, wind = 0, rest = .55, cd = 5.2, cost = 20, reach = 800, dmg = 155, fan = 3 },
        { id = 5116, name = "Concussive Shot", icon = "Spell_Frost_Stun", kind = "shot", speed = 550, height = 237, wind = 0, rest = .30, cd = 8.5, cost = 10, reach = 800, dmg = 36, slow = 1.1, stop = true },
        { id = 781, name = "Disengage", icon = "Ability_Rogue_Feint", kind = "leap", wind = 0, rest = .20, cd = 8.5, cost = 10, far = 210 },
        { id = 19434, name = "Aimed Shot", icon = "INV_Spear_07", kind = "shot", speed = 550, height = 54, wind = .75, rest = .55, cd = 1, cost = 0, reach = 800, dmg = 308 },
    },
    ROGUE = {
        name = "Rogue", power = "energy", hp = 1130, near = true, fx = "steel",
        { id = 1757, name = "Sinister Strike", icon = "Spell_Shadow_RitualOfSacrifice", kind = "melee", wind = .20, rest = .30, cd = 2, cost = 22, reach = 165, lunge = 50, dmg = 84 },
        { id = 1776, name = "Gouge", icon = "Ability_Gouge", kind = "melee", wind = .45, rest = .40, cd = 5.1, cost = 25, reach = 150, lunge = 80, dmg = 126, stun = 1.2, brk = true },
        { id = 1766, name = "Kick", icon = "Ability_Kick", kind = "melee", wind = .15, rest = .30, cd = 8, cost = 15, reach = 170, lunge = 70, dmg = 55, stop = true },
        { id = 1856, name = "Vanish", icon = "Ability_Vanish", kind = "veil", wind = 0, rest = .20, cd = 8.5, cost = 20, last = 1.85 },
        { id = 6760, name = "Eviscerate", icon = "Ability_Rogue_Eviscerate", kind = "melee", wind = .75, rest = .40, cd = 1, cost = 0, reach = 156, lunge = 140, dmg = 296, brk = true },
    },
    PRIEST = {
        name = "Priest", power = "mana", hp = 1130, fx = "holy",
        { id = 591, name = "Smite", icon = "Spell_Holy_HolySmite", kind = "shot", speed = 500, height = 237, wind = 0, rest = .40, cd = 2.3, cost = 8, reach = 800, dmg = 61 },
        { id = 8092, name = "Mind Blast", icon = "Spell_Shadow_UnholyFrenzy", kind = "shot", speed = 440, height = 54, wind = 0, rest = .55, cd = 5, cost = 20, reach = 800, dmg = 163, fx = "shadow" },
        { id = 8122, name = "Psychic Scream", icon = "Spell_Shadow_PsychicScream", kind = "burst", wind = 0, rest = .30, cd = 9, cost = 12, reach = 195, dmg = 20, shove = 165, stop = true, fx = "shadow" },
        { id = 17, name = "Power Word: Shield", icon = "Spell_Holy_PowerWordShield", kind = "ward", wind = 0, rest = .35, cd = 9.5, cost = 20, ward = 94, last = 6 },
        { id = 14914, name = "Holy Fire", icon = "Spell_Holy_SearingLight", kind = "shot", speed = 550, height = 54, wind = .75, rest = .55, cd = 1, cost = 0, reach = 800, dmg = 249, dot = { n = 4, every = .75, dmg = 16 } },
    },
    SHAMAN = {
        name = "Shaman", power = "mana", hp = 1190, fx = "storm",
        { id = 8056, name = "Frost Shock", icon = "Spell_Frost_FrostShock", kind = "shot", speed = 500, height = 237, wind = 0, rest = .40, cd = 2.4, cost = 8, reach = 800, dmg = 61, slow = 1.1, fx = "frost" },
        { id = 529, name = "Lightning Bolt", icon = "Spell_Nature_Lightning", kind = "shot", speed = 465, height = 54, wind = 0, rest = .55, cd = 5, cost = 20, reach = 800, dmg = 175 },
        { id = 8042, name = "Earth Shock", icon = "Spell_Nature_EarthShock", kind = "ray", wind = 0, rest = .30, cd = 8.5, cost = 10, reach = 275, dmg = 46, stop = true, fx = "nature" },
        { id = 6363, name = "Searing Totem", icon = "Spell_Fire_SearingTotem", kind = "totem", height = 237, wind = 0, rest = .35, cd = 13.5, cost = 20, fx = "fire", zone = { last = 5, every = 1.25, dmg = 14 } },
        { id = 421, name = "Chain Lightning", icon = "Spell_Nature_ChainLightning", kind = "shot", speed = 550, height = 54, wind = .75, rest = .55, cd = 1, cost = 0, reach = 800, dmg = 303 },
    },
    MAGE = {
        name = "Mage", power = "mana", hp = 1070, fx = "frost",
        { id = 2136, name = "Fire Blast", icon = "Spell_Fire_Fireball", kind = "shot", speed = 500, height = 237, wind = 0, rest = .40, cd = 2.3, cost = 8, reach = 800, dmg = 73, fx = "fire" },
        { id = 116, name = "Frostbolt", icon = "Spell_Frost_FrostBolt02", kind = "shot", speed = 410, height = 54, wind = 0, rest = .55, cd = 4.8, cost = 20, reach = 800, dmg = 178, slow = 1.25 },
        { id = 2139, name = "Counterspell", icon = "Spell_Frost_IceShock", kind = "ray", wind = 0, rest = .30, cd = 11, cost = 12, reach = 460, dmg = 20, stop = true, counter = .4, fx = "arcane" },
        { id = 1953, name = "Blink", icon = "Spell_Arcane_Blink", kind = "blink", wind = 0, rest = .20, cd = 9, cost = 12, far = 320, fx = "arcane" },
        { id = 11366, name = "Pyroblast", icon = "Spell_Fire_Fireball02", kind = "shot", speed = 550, height = 54, wind = .75, rest = .55, cd = 1, cost = 0, reach = 800, dmg = 267, fx = "fire", dot = { n = 4, every = .75, dmg = 15 } },
    },
    WARLOCK = {
        name = "Warlock", power = "mana", hp = 1150, fx = "shadow",
        { id = 172, name = "Corruption", icon = "Spell_Shadow_AbominationExplosion", kind = "shot", speed = 500, height = 237, wind = 0, rest = .40, cd = 2.9, cost = 9, reach = 800, dmg = 22, dot = { n = 5, every = .8, dmg = 15 } },
        { id = 695, name = "Shadow Bolt", icon = "Spell_Shadow_ShadowBolt", kind = "shot", speed = 430, height = 54, wind = 0, rest = .55, cd = 5, cost = 20, reach = 800, dmg = 178 },
        { id = 6789, name = "Death Coil", icon = "Spell_Shadow_DeathCoil", kind = "shot", speed = 475, height = 237, wind = 0, rest = .30, cd = 10, cost = 12, reach = 800, dmg = 42, leech = 25, shove = 100, stop = true },
        { id = 689, name = "Drain Life", icon = "Spell_Shadow_LifeDrain02", kind = "ray", wind = .55, rest = .30, cd = 7.5, cost = 18, reach = 330, dmg = 80, leech = 45 },
        { id = 6353, name = "Soul Fire", icon = "Spell_Fire_Fireball02", kind = "shot", speed = 550, height = 54, wind = .75, rest = .55, cd = 1, cost = 0, reach = 800, dmg = 296, fx = "fire" },
    },
    DRUID = {
        name = "Druid", power = "mana", hp = 1190, near = true, fx = "nature",
        { id = 8921, name = "Moonfire", icon = "Spell_Nature_StarFall", kind = "shot", speed = 500, height = 237, wind = 0, rest = .40, cd = 2.5, cost = 8, reach = 800, dmg = 42, dot = { n = 3, every = .8, dmg = 10 }, fx = "arcane" },
        { id = 6808, name = "Maul", icon = "Ability_Druid_Maul", kind = "melee", wind = .425, rest = .40, cd = 4.8, cost = 20, reach = 158, lunge = 105, dmg = 170, brk = true },
        { id = 5211, name = "Bash", icon = "Ability_Druid_Bash", kind = "melee", wind = .15, rest = .30, cd = 8, cost = 10, reach = 152, lunge = 60, dmg = 46, stun = .75, stop = true },
        { id = 774, name = "Rejuvenation", icon = "Spell_Nature_Rejuvenation", kind = "mend", wind = 0, rest = .35, cd = 11.5, cost = 20, mend = { n = 6, every = 1, heal = 24 } },
        { id = 2912, name = "Starfire", icon = "Spell_Arcane_StarFire", kind = "shot", speed = 550, height = 54, wind = .75, rest = .55, cd = 1, cost = 0, reach = 800, dmg = 283, fx = "arcane" },
    },
}
Brawl.Classes = CLASSES

local function ticks(sec) return sec and floor(sec * TPS + .5) or 0 end
local function units(px) return px and floor(px * 10 + .5) or 0 end

local function bake(m, slot, cls)
    m.tCounter = ticks(m.counter)
    m.slot, m.fx = slot, m.fx or cls.fx
    m.tWind, m.tRest, m.tCd = ticks(m.wind), ticks(m.rest), ticks(m.cd)
    m.uCost, m.uGain = floor(m.cost * 10 + .5), floor((m.gain or 0) * 10 + .5)
    m.uReach, m.uLunge = units(m.reach), units(m.lunge)
    m.uSpeed = floor((m.speed or 0) * 10 / TPS + .5)
    m.uFar, m.uShove = units(m.far), units(m.shove)
    m.tStun, m.tSlow, m.tLast = ticks(m.stun), ticks(m.slow), ticks(m.last)
    m.dmg, m.heal, m.leech, m.ward = m.dmg or 0, m.heal or 0, m.leech or 0, m.ward or 0
    m.missing = m.missing or 0
    if m.dot then m.dot.t = ticks(m.dot.every) end
    if m.mend then m.mend.t = ticks(m.mend.every) end
    if m.zone then m.zone.tLast, m.zone.t = ticks(m.zone.last), ticks(m.zone.every) end
end
function Brawl.Bake()
    for i, key in ipairs(Brawl.Order) do
        local c = CLASSES[key]
        c.key, c.index = key, i
        CLASSES[i] = c
        for s = 1, 5 do bake(c[s], s, c) end
        c[8] = { id = 0, name = "Jab", kind = "melee", wind = 0, rest = .15, cd = .40, cost = 0, reach = 136, dmg = 18, airDmg = 38, fx = "steel" }
        bake(c[8], 8, c)
    end
end
Brawl.Bake()

function Brawl.RulesCode()
    local h = 14
    local function add(v) h = (h * 31 + floor((tonumber(v) or 0) * 100 + .5) + 1) % 2147483629 end
    for i = 1, 9 do
        local c = CLASSES[i]
        add(c.hp) add(c[8].rest) add(c[8].cd) add(c[8].dmg) add(c[8].airDmg) add(c[8].reach)
        for s = 1, 5 do
            local m = c[s]
            add(m.id) add(m.counter) add(m.height) add(m.wind) add(m.rest) add(m.cd) add(m.cost) add(m.gain) add(m.reach) add(m.lunge) add(m.dmg) add(m.speed)
            add(m.stun) add(m.slow) add(m.last) add(m.far) add(m.shove) add(m.heal) add(m.leech) add(m.ward) add(m.missing)
            add(m.brk and 1) add(m.stop and 1)
            local d = m.dot or m.mend or m.zone
            add(d and (d.n or d.last)) add(d and d.every) add(d and (d.dmg or d.heal))
        end
    end
    return h
end

local names, icons = {}, {}
local function secret(v) return issecretvalue ~= nil and issecretvalue(v) or false end
function Brawl.MoveName(m)
    local n = names[m.id]
    if n then return n end
    local ok, got = pcall(function()
        if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(m.id) end
        return GetSpellInfo and (GetSpellInfo(m.id))
    end)
    if ok and not secret(got) and type(got) == "string" and got ~= "" then
        names[m.id] = got
        return got
    end
    return m.name
end
function Brawl.MoveIcon(m)
    local t = icons[m.id]
    if t then return t end
    local ok, got = pcall(function()
        if C_Spell and C_Spell.GetSpellTexture then return (C_Spell.GetSpellTexture(m.id)) end
        return GetSpellTexture and (GetSpellTexture(m.id))
    end)
    if ok and not secret(got) and (type(got) == "number" or type(got) == "string" and got ~= "") then
        icons[m.id] = got
        return got
    end
    return "Interface\\Icons\\" .. m.icon
end
function Brawl.ClassName(key)
    local set = LOCALIZED_CLASS_NAMES_MALE
    local n = type(set) == "table" and set[key]
    return type(n) == "string" and n ~= "" and n or CLASSES[key] and CLASSES[key].name or "?"
end
