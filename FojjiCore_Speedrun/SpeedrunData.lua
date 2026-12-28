local Addon = FojjiCoreNS
if not Addon then return end
local D = {}
Addon.SRData = D

local ICON_ROOT = "Interface\\AddOns\\FojjiCore\\textures\\Speedrun\\boss\\"
local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_Map_01"
D.instanceIcons = {
    [389] = "389",
    [43] = "43",
    [36] = "36",
    [33] = "33",
    [34] = "34",
    [48] = "48",
    [90] = "90",
    [47] = "47",
    [129] = "129",
    [70] = "70",
    [209] = "209",
    [109] = "109",
    [349] = "349",
    [230] = "230",
    [289] = "289",
    [189] = "189",
    [229] = "229",
    [329] = "329",
    [429] = "429",
    [3065] = "3065",
    [2999] = "2999",
    [2998] = "2998",
    [2959] = "2959",
    [409] = "409",
    [249] = "249",
    [469] = "469",
    [509] = "509",
    [531] = "531",
    [533] = "533",
    [532] = "532",
    [565] = "565",
    [544] = "544",
    [548] = "548",
    [550] = "550",
    [534] = "534",
    [564] = "564",
    [568] = "568",
    [580] = "580",
    [543] = "543",
    [542] = "542",
    [540] = "540",
    [557] = "557",
    [558] = "558",
    [556] = "556",
    [555] = "555",
    [547] = "547",
    [546] = "546",
    [545] = "545",
    [560] = "560",
    [269] = "269",
    [552] = "552",
    [553] = "553",
    [554] = "554",
    [585] = "585",
}

-- portraits for timer rows the Dungeon Journal has no face for: a journal boss to borrow from,
-- or a creature display ID (from Wowhead's NPC pages)
D.faceAs = {
    ["the lost dwarves"] = "Baelog",
    ["ring of law"] = "Gorosh the Dervish", ["the vault"] = "Watchman Doomgrip", ["the seven"] = "Chest of The Seven",
    ["zul'lor"] = "Balcony Minibosses", ["gasher"] = "Balcony Minibosses", ["loro"] = "Balcony Minibosses",
    ["zolo"] = "Balcony Minibosses", ["mijan"] = "Balcony Minibosses", ["hukku"] = "Balcony Minibosses",
}
D.faces = {
    ["hurley blackbreath"] = 8658, ["ribbly screwspigot"] = 8667, ["plugger spazzring"] = 8652,
    ["kormok"] = 16020, ["lord valthalak"] = 14308, ["lord hel'nurath"] = 14556,
}

function D.FaceFor(id, name)
    if type(name) ~= "string" then return nil end
    local portrait = Addon.BossPortrait
    local face = portrait and portrait(id, name)
    if face then return face end
    local key = name:lower()
    local as = D.faceAs[key]
    return (as and portrait and portrait(nil, as)) or D.faces[key]
end

D.raids = {}
D.order = {}

function D.Norm(text)
    if type(text) ~= "string" then return "" end
    return (text:lower():gsub("[^%w]", ""))
end

-- Encounter spell art for the secret boss and clients without Journal portraits.
-- Key by encounter ID so personal routes keep the correct artwork.
local barrowIcons = {
    [3491] = "Interface\\Icons\\Spell_Frost_IceClaw",
    [3486] = "Interface\\Icons\\Spell_Nature_ChainLightning",
    [3489] = "Interface\\Icons\\INV_Misc_Web_01",
    [3483] = "Interface\\Icons\\Shaman_PvP_RipplingWaters",
    [3484] = "Interface\\Icons\\INV_Jewelcrafting_Nightseye_02",
    [3487] = "Interface\\Icons\\Spell_Mage_ArcaneOrb",
    [3485] = "Interface\\Icons\\Ability_Warlock_RandomizeSuccubusIncubus",
    [3490] = "Interface\\Icons\\Ability_Rogue_FanOfKnives",
    [3488] = "Interface\\Icons\\Spell_Fire_FelRainOfFire",
}

function D.IconPath(boss, route)
    if boss and boss.icon then return ICON_ROOT .. boss.icon end
    local key = route and D.PhysicalKey(route.key)
    if key == 3052 then
        return (boss and barrowIcons[boss.id]) or "Interface\\Icons\\Spell_Shadow_Twilight"
    end
    if key == 2981 then return "Interface\\Icons\\Spell_Nature_Tranquility" end
    local icon = D.instanceIcons[key]
    return icon and ("Interface\\AddOns\\FojjiCore\\textures\\Speedrun\\instance\\" .. icon) or FALLBACK_ICON
end

local function Raid(instanceID, name, short, expansion, bosses, extra)
    local raid = {
        key = instanceID, name = name, short = short, expansion = expansion,
        bosses = {}, final = bosses[#bosses] and bosses[#bosses][1] or nil,
    }
    for _, spec in ipairs(bosses) do
        raid.bosses[#raid.bosses + 1] = {
            id = spec[1], name = spec[2], icon = spec[3],
            optional = spec.optional, alias = spec.alias, encounter = spec.encounter,
        }
        if spec.final then raid.final = spec[1] end
    end
    if extra then for k, v in pairs(extra) do raid[k] = v end end
    D.raids[instanceID] = raid
    D.order[#D.order + 1] = instanceID
end

Raid(409, "Molten Core", "MC", "Classic", {
    { 663, "Lucifron" }, { 664, "Magmadar" }, { 665, "Gehennas" }, { 666, "Garr" },
    { 667, "Shazzrah" }, { 668, "Baron Geddon" }, { 669, "Sulfuron Harbinger" },
    { 670, "Golemagg the Incinerator" }, { 671, "Majordomo Executus" }, { 672, "Ragnaros" },
})
Raid(249, "Onyxia's Lair", "ONY", "Classic", {
    { 1084, "Onyxia" },
})
Raid(469, "Blackwing Lair", "BWL", "Classic", {
    { 610, "Razorgore the Untamed" }, { 611, "Vaelastrasz the Corrupt" },
    { 612, "Broodlord Lashlayer" }, { 613, "Firemaw" }, { 614, "Ebonroc" },
    { 615, "Flamegor" }, { 616, "Chromaggus" }, { 617, "Nefarian" },
})
Raid(509, "Ruins of Ahn'Qiraj", "AQ20", "Classic", {
    { 718, "Kurinnaxx" }, { 719, "General Rajaxx" }, { 720, "Moam" },
    { 721, "Buru the Gorger" }, { 722, "Ayamiss the Hunter" }, { 723, "Ossirian the Unscarred" },
})
Raid(531, "Temple of Ahn'Qiraj", "AQ40", "Classic", {
    { 709, "The Prophet Skeram" }, { 710, "Bug Trio", nil, alias = { "Silithid Royalty" } },
    { 711, "Battleguard Sartura" }, { 712, "Fankriss the Unyielding" }, { 713, "Viscidus" },
    { 714, "Princess Huhuran" }, { 715, "The Twin Emperors" }, { 716, "Ouro" }, { 717, "C'Thun" },
})
Raid(533, "Naxxramas", "NAXX", "Classic", {
    { 1107, "Anub'Rekhan", "n1107" }, { 1110, "Grand Widow Faerlina", "n1110" },
    { 1116, "Maexxna", "n1116" },
    { 1113, "Instructor Razuvious", "n1113" }, { 1109, "Gothik the Harvester", "n1109" },
    { 1121, "The Four Horsemen", "n1121" },
    { 1117, "Noth the Plaguebringer", "n1117" }, { 1112, "Heigan the Unclean", "n1112" },
    { 1115, "Loatheb", "n1115" },
    { 1118, "Patchwerk", "n1118" }, { 1111, "Grobbulus", "n1111" }, { 1108, "Gluth", "n1108" },
    { 1120, "Thaddius", "n1120" },
    { 1119, "Sapphiron", "n1119" }, { 1114, "Kel'Thuzad", "n1114" },
})

Raid(532, "Karazhan", "KARA", "TBC", {
    { 652, "Attumen the Huntsman" }, { 653, "Moroes" }, { 654, "Maiden of Virtue" },
    { 655, "Opera Hall", "opera", alias = { "Opera Event", "The Big Bad Wolf", "Romulo and Julianne", "The Crone" } },
    { 656, "The Curator" }, { 657, "Terestian Illhoof" }, { 658, "Shade of Aran" },
    { 659, "Netherspite" }, { 660, "Chess Event", nil, alias = { "Echo of Medivh" } },
    { 661, "Prince Malchezaar", "malchezar", final = true },
    { 662, "Nightbane", nil, optional = true },
})
Raid(565, "Gruul's Lair", "GRUUL", "TBC", {
    { 649, "High King Maulgar" }, { 650, "Gruul the Dragonkiller", "gruul" },
})
Raid(544, "Magtheridon's Lair", "MAG", "TBC", {
    { 651, "Magtheridon", "magtheridon" },
})
Raid(548, "Serpentshrine Cavern", "SSC", "TBC", {
    { 623, "Hydross the Unstable", "hydross" }, { 624, "The Lurker Below", "lurker" },
    { 625, "Leotheras the Blind", "leotheras" }, { 626, "Fathom-Lord Karathress", "karathress" },
    { 627, "Morogrim Tidewalker", "tidewalker" }, { 628, "Lady Vashj", "vashj" },
})
Raid(550, "Tempest Keep", "TK", "TBC", {
    { 730, "Al'ar", "alar" }, { 731, "Void Reaver", "voidreaver" },
    { 732, "High Astromancer Solarian", "solarian" }, { 733, "Kael'thas Sunstrider", "kaelthas" },
})
Raid(534, "Hyjal Summit", "HYJAL", "TBC", {
    { 618, "Rage Winterchill", "ragewinterchill" }, { 619, "Anetheron", "anetheron" },
    { 620, "Kaz'rogal", "kazrogal" }, { 621, "Azgalor", "azgalor" },
    { 622, "Archimonde", "archimonde" },
})
Raid(564, "Black Temple", "BT", "TBC", {
    { 601, "High Warlord Naj'entus", "najentus" }, { 602, "Supremus", "supremus" },
    { 603, "Shade of Akama", "akama" }, { 604, "Teron Gorefiend", "teron" },
    { 605, "Gurtogg Bloodboil", "gurtogg" }, { 606, "Reliquary of Souls", "reliquary" },
    { 607, "Mother Shahraz", "shahraz" },
    { 608, "The Illidari Council", "council", alias = { "Illidari Council" } },
    { 609, "Illidan Stormrage", "illidan" },
})
Raid(568, "Zul'Aman", "ZA", "TBC", {
    { 1189, "Nalorakk", "nalorakk" }, { 1190, "Akil'zon", "akilzon" },
    { 1191, "Jan'alai", "janalai" }, { 1192, "Halazzi" },
    { 1193, "Hex Lord Malacrass", "malacrass" }, { 1194, "Zul'jin", "zuljin" },
})
Raid(580, "Sunwell Plateau", "SWP", "TBC", {
    { 724, "Kalecgos", "kalecgos" }, { 725, "Brutallus", "brutallus" },
    { 726, "Felmyst", "felmyst" }, { 727, "The Eredar Twins", "twins", alias = { "Eredar Twins" } },
    { 728, "M'uru", "muru" }, { 729, "Kil'jaeden", "kiljaedan" },
})

local function Dungeon(instanceID, name, short, bosses, expectedBosses)
    Raid(instanceID, name, short, "Dungeon", bosses or {}, {
        dynamic = bosses == nil, expectedBosses = expectedBosses,
    })
end
Dungeon(389, "Ragefire Chasm", "RFC", {
    { Addon.ForeverClient and 2732 or -38901, "Oggleflint" },
    { -38902, "Taragaman the Hungerer" },
    { -38903, "Jergosh the Invoker" },
    { -38904, "Bazzalan", final = true },
}, 4)
D.wings = {}
D.RARE = {}
for name in ("Deviate Faerie Dragon|Miner Johnson|Deathsworn Captain|Bruegal Ironknuckle|Dark Iron Ambassador|Earthcaller Halmgar|Blind Hunter|Ragglesnout|Sandarr Dunereaver|Zerillis|Dustwraith|Meshlok the Harvester|Pyromancer Loregrain|Panzor the Invincible|Azshir the Sleepless|Fallen Champion|Ironspine|Burning Felguard|Spirestone Butcher|Spirestone Battle Lord|Spirestone Lord Magus|Bannok Grimaxe|Crystal Fang|Ghok Bashguud|Jed Runewatcher|Tsu'zee|Hearthsinger Forresten|Skul|Stonespine|Lordaeron Captain|Lyn the Ignored|Gill|Umbra|Zin'aka|\"Pyromancer\" Braxton|Kroog|King Op|Moontouched Wanderer|Gortek the Apprentice|Tunnelweb Matriarch|Mopes|Sabella No-Eyes"):gmatch("[^|]+") do D.RARE[name] = true end
-- dungeons whose run ends on this boss, even if some bosses were skipped
D.endBoss = { [289] = "Darkmaster Gandling", [-32901] = "Balnazzar", [-32902] = "Baron Rivendare", [109] = "Shade of Eranikus" }
local function NamedDungeon(key, name, short, names, optional, parent)
    local bosses = {}
    for boss in names:gmatch("[^|]+") do
        bosses[#bosses + 1] = { -(math.abs(key) * 100 + #bosses + 1), boss }
    end
    local expected = #bosses
    for boss in (optional or ""):gmatch("[^|]+") do
        bosses[#bosses + 1] = { -(math.abs(key) * 100 + #bosses + 1), boss, optional = true }
    end
    Dungeon(key, name, short, bosses, expected)
    -- the run ends on the dungeon's last boss (the last main boss listed, or the one named in D.endBoss)
    local raid = D.raids[key]
    local endName = D.endBoss and D.endBoss[key]
    for _, b in ipairs(raid.bosses) do
        if (endName and b.name == endName) or (not endName and not b.optional) then raid.final = b.id end
    end
    raid.endEarly = endName ~= nil
    raid.instanceID = parent or key
    if parent then
        D.wings[parent] = D.wings[parent] or {}
        table.insert(D.wings[parent], key)
    end
end
Dungeon(189, "Scarlet Monastery", "SM")
Dungeon(229, "Blackrock Spire", "BRS")
Dungeon(329, "Stratholme", "Strat")
Dungeon(429, "Dire Maul", "DM")
NamedDungeon(43, "Wailing Caverns", "WC",
    "Lady Anacondra|Lord Cobrahn|Kresh|Lord Pythas|Skum|Lord Serpentis|Verdan the Everliving|Mutanus the Devourer", "Deviate Faerie Dragon", nil)
NamedDungeon(36, "The Deadmines", "VC",
    "Rhahk'Zor|Sneed|Gilnid|Captain Greenskin|Mr. Smite|Cookie|Edwin VanCleef", "Miner Johnson", nil)
NamedDungeon(33, "Shadowfang Keep", "SFK",
    "Rethilgore|Razorclaw the Butcher|Baron Silverlaine|Commander Springvale|Odo the Blindwatcher|Fenrus the Devourer|Wolf Master Nandos|Archmage Arugal", "Deathsworn Captain", nil)
NamedDungeon(34, "The Stockade", "Stock",
    "Targorr the Dread|Kam Deepfury|Hamhock|Dextren Ward|Bazil Thredd", "Bruegal Ironknuckle", nil)
NamedDungeon(48, "Blackfathom Deeps", "BFD",
    "Ghamoo-ra|Lady Sarevess|Gelihast|Lorgus Jett|Old Serra'kis|Twilight Lord Kelris|Aku'mai", "Baron Aquanis", nil)
NamedDungeon(90, "Gnomeregan", "Gnomer",
    "Grubbis|Viscous Fallout|Electrocutioner 6000|Crowd Pummeler 9-60|Mekgineer Thermaplugg", "Dark Iron Ambassador", nil)
NamedDungeon(47, "Razorfen Kraul", "RFK",
    "Roogug|Aggem Thorncurse|Death Speaker Jargba|Overlord Ramtusk|Agathelos the Raging|Charlga Razorflank", "Earthcaller Halmgar|Blind Hunter", nil)
NamedDungeon(129, "Razorfen Downs", "RFD",
    "Tuten'kash|Plaguemaw the Rotting|Mordresh Fire Eye|Glutton|Amnennar the Coldbringer", "Ragglesnout", nil)
NamedDungeon(70, "Uldaman", "Uldaman",
    "Revelosh|The Lost Dwarves|Ironaya|Obsidian Sentinel|Ancient Stone Keeper|Galgann Firehammer|Grimlok|Archaedas", "", nil)
NamedDungeon(209, "Zul'Farrak", "ZF",
    "Hydromancer Velratha|Gahz'rilla|Antu'sul|Theka the Martyr|Witch Doctor Zum'rah|Nekrum Gutchewer|Shadowpriest Sezz'ziz|Chief Ukorz Sandscalp", "Sandarr Dunereaver|Zerillis|Dustwraith|Sergeant Bly|Sandfury Executioner|Ruuzlu", nil)
local function Reorder(key, want)
    local list, byName, out = D.raids[key].bosses, {}, {}
    for _, b in ipairs(list) do byName[b.name] = b end
    for _, name in ipairs(want) do
        if byName[name] then out[#out + 1] = byName[name]; byName[name] = nil end
    end
    for _, b in ipairs(list) do
        if byName[b.name] then out[#out + 1] = b end
    end
    D.raids[key].bosses = out
end
Reorder(209, { "Theka the Martyr", "Witch Doctor Zum'rah", "Nekrum Gutchewer", "Shadowpriest Sezz'ziz", "Antu'sul", "Hydromancer Velratha", "Gahz'rilla",
    "Chief Ukorz Sandscalp" })
NamedDungeon(109, "The Temple of Atal'Hakkar", "ST",
    "Avatar of Hakkar|Jammal'an the Prophet|Dreamscythe|Weaver|Morphaz|Hazzas|Shade of Eranikus|Atal'alarion", "Zul'Lor|Gasher|Loro|Zolo|Mijan|Hukku|Ogom the Wretched", nil)
NamedDungeon(349, "Maraudon (full clear)", "Mara",
    "Noxxion|Razorlash|Tinkerer Gizlock|Lord Vyletongue|Celebras the Cursed|Landslide|Rotgrip|Princess Theradras", "Meshlok the Harvester", nil)
Reorder(349, { "Noxxion", "Lord Vyletongue", "Tinkerer Gizlock", "Razorlash", "Celebras the Cursed", "Landslide", "Rotgrip", "Princess Theradras" })
NamedDungeon(230, "Blackrock Depths (full clear)", "BRD",
    "High Interrogator Gerstahn|Lord Roccor|Houndmaster Grebmar|Ring of Law|Pyromancer Loregrain|Lord Incendius|Warder Stilgiss|Fineous Darkvire|Bael'Gar|General Angerforge|Golem Lord Argelmach|Hurley Blackbreath|Phalanx|Ribbly Screwspigot|Plugger Spazzring|The Vault|Ambassador Flamelash|The Seven|Magmus|Princess Moira Bronzebeard|Emperor Dagran Thaurissan", "Panzor the Invincible", nil)
for _, b in ipairs(D.raids[230].bosses) do
    if b.name == "Pyromancer Loregrain" then b.optional = true end
end
D.raids[230].expectedBosses = D.raids[230].expectedBosses - 1
NamedDungeon(289, "Scholomance", "Scholo",
    "Kirtonos the Herald|Jandice Barov|Rattlegore|Marduk Blackpool|Vectus|Ras Frostwhisper|Instructor Malicia|Doctor Theolen Krastinov|Lorekeeper Polkelt|The Ravenian|Lord Alexei Barov|Lady Illucia Barov|Darkmaster Gandling", "Kormok|Death Knight Darkreaver", nil)
NamedDungeon(-18901, "Scarlet Monastery: Graveyard", "SM GY",
    "Interrogator Vishas|Bloodmage Thalnos", "Azshir the Sleepless|Fallen Champion|Ironspine", 189)
NamedDungeon(-18902, "Scarlet Monastery: Library", "SM Lib",
    "Houndmaster Loksey|Arcanist Doan", "", 189)
NamedDungeon(-18903, "Scarlet Monastery: Armory", "SM Arm",
    "Herod", "", 189)
NamedDungeon(-18904, "Scarlet Monastery: Cathedral", "SM Cath",
    "High Inquisitor Fairbanks|High Inquisitor Whitemane", "", 189)
NamedDungeon(-22901, "Lower Blackrock Spire", "LBRS",
    "Highlord Omokk|Shadow Hunter Vosh'gajin|War Master Voone|Mother Smolderweb|Urok Doomhowl|Quartermaster Zigris|Halycon|Gizrul the Slavener|Overlord Wyrmthalak", "Burning Felguard|Spirestone Battle Lord|Spirestone Lord Magus|Bannok Grimaxe|Crystal Fang|Ghok Bashguud|Spirestone Butcher", 229)
NamedDungeon(-22902, "Upper Blackrock Spire", "UBRS",
    "Pyroguard Emberseer|Warchief Rend Blackhand|The Beast|General Drakkisath", "Lord Valthalak|Jed Runewatcher|Solakar Flamewreath|Goraluk Anvilcrack", 229)
NamedDungeon(-42901, "Dire Maul: East", "DM E",
    "Hydrospawn|Zevrim Thornhoof|Lethtendris|Pusillin|Alzzin the Wildshaper", "", 429)
NamedDungeon(-42902, "Dire Maul: West", "DM W",
    "Tendris Warpwood|Illyanna Ravenoak|Magister Kalendris|Immol'thar|Prince Tortheldrin", "Lord Hel'nurath|Tsu'zee", 429)
NamedDungeon(-42903, "Dire Maul: North", "DM N",
    "Guard Mol'dar|Stomper Kreeg|Guard Fengus|Guard Slip'kik|Captain Kromcrush|Cho'Rush the Observer|King Gordok", "", 429)
NamedDungeon(-32901, "Stratholme: Living", "Strat Live",
    "Timmy the Cruel|Malor the Zealous|Cannon Master Willey|Archivist Galford|Balnazzar", "Hearthsinger Forresten|Crimson Hammersmith|Postmaster Malown|Skul|Ezra Grimm", 329)
NamedDungeon(-32902, "Stratholme: Undead", "Strat UD",
    "Baroness Anastari|Nerub'enkan|Maleki the Pallid|Magistrate Barthilas|Ramstein the Gorger|Baron Rivendare", "Black Guard Swordsmith|Stonespine", 329)
if Addon.ForeverClient then
NamedDungeon(3065, "The Hall of Thanes", "HoT",
    "Faldrim Anvilmar|Magmatus|Plunder|Durgen Dirgehammer", "", nil)
NamedDungeon(2999, "Ruins of Lordaeron", "RoL",
    "Witherfang|The Baron|Viktor the Vile|The Abandoned|Bjork|Rath'mael", "Lordaeron Captain", nil)
NamedDungeon(2998, "Excavation Site: Wetlands", "Excavation",
    "Saltspine|Shadetooth|Highland Horror|Relic Guardian", "", nil)
NamedDungeon(2959, "City of Dalaran", "Dalaran",
    "Atrexis the Grave Knight|Arcane Anomaly|Arcanic Enigma|Unstable Sentinel|Mana Devourer|Fel Ancient|Shade of the Archmage", "Lyn the Ignored", nil)
NamedDungeon(2970, "The Drowned City", "Drowned",
    "Zul'Alai|Var'Taka|Primeval Elemental|Deathless Marrow|Captain Dreadrise|Min'loth the Serpent", "Gill|Umbra|Zin'aka|\"Pyromancer\" Braxton", nil)
do
    local list = D.raids[2970].bosses
    list[4], list[5] = list[5], list[4]
end
NamedDungeon(3039, "Krol'dok Stronghold", "Krol'dok",
    "Slavecrusher Grox|Twilight Commander Zarmok|War Handler Ashka|Nar'gurk|Bossman Toof|Tunk|Overlord Mugg", "Kroog|Zalfan Moonshadow", nil)
NamedDungeon(3001, "The Shaper's Terrace", "Shaper",
    "Titanosaur|Izha'Rel and Tor'Rel|Thunderhoof|Venomridge|Direhorn Matriarch|Snowtalon|Bolt|Vitrix|Nanaya", "Cinder|King Op", nil)
-- dungeons whose instance ID isn't known yet: picked up by the name the game shows inside
D.byName = {}
NamedDungeon(2994, "Alcaz Prison", "Alcaz",
    "Overseer Wrex|The Questioner|Tidemistress Ca'zass|Katerina the Cleaner|Blazeroar", "", nil)
NamedDungeon(2974, "Blackmaw Hold", "Blackmaw",
    "Impaan the Imprisoner|Bonesnout the Unbroken|Withermaw|Elder Shaman Bloodmane|Blackmaw Behemoth|Unbound Spirit|Varrox Bleakhoof", "Moontouched Wanderer", nil)
-- older clients reported Alcaz by name before its ID was known
D.byName["alcaz prison"] = 2994

end

if Addon.ForeverClient or Addon.IsForever then
    -- Keep the split keys already used by Hyjal best times and custom orders.
    local hyjal = {
        { -298101, "Bandalar", encounter = 3337, alias = { "Bandalar, Summit Guardian" } },
        { -298102, "Ancient of Decay", encounter = 3344 },
        { -298103, "Time-Lost Battalion", encounter = 3339 },
        { -298104, "Sylvestris Dusksong", encounter = 3340, alias = { "Sylvestris and Stormwraith" } },
        { -298105, "Old Gloomlurker", encounter = 3338 },
        { -298106, "Gharalis the Abyssal", encounter = 3345 },
        { -298107, "Kathris the Haunted", encounter = 3346, alias = { "The Haunted" } },
        { -298108, "Anara Chillwind", encounter = 3341, alias = { "Priestess of the Eclipse" } },
        { -298109, "Elder Minderel", encounter = 3342, alias = { "Restoring the Polar God", "The Restoration of Ala'ro" } },
        { -298110, "Tracker Stillwind", encounter = 3343, alias = { "Wild Hunt Tracker" } },
        { -298111, "Council of Thorns", encounter = 3347 },
        { -298112, "Nythus the Dreambound", encounter = 3348 },
        { -298113, "The Wild King", encounter = 3349 },
    }
    Raid(2981, "Mount Hyjal", "MH", "Forever", hyjal, { expectedBosses = #hyjal })
    -- The finish stays on Umbrinoth even when the player rearranges the boss list.
    Raid(3052, "Barrow Deeps", "BD", "Forever", {
        { 3491, "Chillhowl" }, { 3486, "Elder Tangleclaw" },
        { 3489, "Khalith the Dreadspinner" }, { 3483, "Well of Sorrow" },
        { 3484, "Amethrax" }, { 3487, "Del'lynar Songwood" },
        { 3485, "Ravus and Darlissa" }, { 3490, "Sonya Darkhallow" },
        { 3488, "Umbrinoth", final = true },
    }, { endEarly = true })

    D.byName = D.byName or {}
    D.byName["mount hyjal"], D.byName["hyjal summit"] = 2981, 2981
    D.byName["the barrow deeps"], D.byName["barrow deeps"] = 3052, 3052
    D.byName["onyxia's lair"] = 249
    -- Group the Forever raids after Naxxramas in the route picker.
    table.remove(D.order)
    table.remove(D.order)
    for i, key in ipairs(D.order) do
        if key == 533 then
            table.insert(D.order, i + 1, 2981)
            table.insert(D.order, i + 2, 3052)
            break
        end
    end
end

local function Alias(key, bossName, aliases)
    for _, boss in ipairs(D.raids[key].bosses) do
        if boss.name == bossName then boss.alias = aliases; return end
    end
end
Alias(48, "Gelihast", { "Geilhast" })
if D.raids[2970] then Alias(2970, "Deathless Marrow", { "Deathless Guardians" }) end
Alias(289, "Kirtonos the Herald", { "Kirtonos" })
Alias(289, "Ras Frostwhisper", { "Ras Frostwhisperer" })
if Addon.ForeverClient then
Alias(3065, "Magmatus", { "Infurnus" })
Alias(3065, "Durgen Dirgehammer", { "Dirgen Dirgehammer" })
Alias(2999, "The Baron", { "The Butcher" })
Alias(2959, "Arcanic Enigma", { "Mana Elemental" })
Alias(3039, "War Handler Ashka", { "Handler Ashka" })
Alias(3039, "Overlord Mugg", { "Overseer Mugg" })
end
Alias(-18904, "High Inquisitor Whitemane", { "Scarlet Commander Mograine", "Mograine and Whitemane" })
D.heroic = {}
if not Addon.ForeverClient then
    local function TBC(key, name, short, bosses, optional)
        local heroic = -100000 - key
        local heroicBosses = bosses
        if key == 540 then
            heroicBosses = bosses .. "|Blood Guard Porung"
            optional = optional .. "|Blood Guard Porung"
        end
        NamedDungeon(key, name .. " (Normal)", short, bosses, optional)
        local heroicOptional = key == 540 and "Shattered Hand Executioner" or optional
        NamedDungeon(heroic, name .. " (Heroic)", short .. " H", heroicBosses, heroicOptional)
        D.raids[key].difficulty = 1
        D.raids[heroic].difficulty = 2
        D.raids[heroic].instanceID = key
        D.heroic[key] = heroic
        if key == 543 then
            local aliases = { "Vazruden", "Nazan", "Nazan & Vazruden", "Vazruden & Nazan", "Nazan and Vazruden" }
            Alias(key, "Vazruden and Nazan", aliases)
            Alias(heroic, "Vazruden and Nazan", aliases)
        end
    end
    TBC(543, "Hellfire Ramparts", "Ramps", "Watchkeeper Gargolmar|Omor the Unscarred|Vazruden and Nazan", "")
    TBC(542, "The Blood Furnace", "BF", "The Maker|Broggok|Keli'dan the Breaker", "")
    TBC(540, "The Shattered Halls", "SH", "Grand Warlock Nethekurse|Warbringer O'mrogg|Warchief Kargath Bladefist", "Shattered Hand Executioner")
    TBC(557, "Mana-Tombs", "MT", "Pandemonius|Tavarok|Nexus-Prince Shaffar", "Yor")
    TBC(558, "Auchenai Crypts", "AC", "Shirrak the Dead Watcher|Exarch Maladaar", "Avatar of the Martyred")
    TBC(556, "Sethekk Halls", "Sethekk", "Darkweaver Syth|Talon King Ikiss", "Anzu")
    TBC(555, "Shadow Labyrinth", "SL", "Ambassador Hellmaw|Blackheart the Inciter|Grandmaster Vorpil|Murmur", "First Fragment Guardian")
    TBC(547, "The Slave Pens", "SP", "Mennu the Betrayer|Rokmar the Crackler|Quagmirran", "Ahune")
    TBC(546, "The Underbog", "UB", "Hungarfen|Ghaz'an|Swamplord Musel'ek|The Black Stalker", "")
    TBC(545, "The Steamvault", "SV", "Hydromancer Thespia|Mekgineer Steamrigger|Warlord Kalithresh", "")
    TBC(560, "Old Hillsbrad Foothills", "OHF", "Lieutenant Drake|Captain Skarloc|Epoch Hunter", "Don Carlos")
    TBC(269, "The Black Morass", "BM", "Chrono Lord Deja|Temporus|Aeonus", "")
    TBC(552, "The Arcatraz", "Arc", "Zereketh the Unbound|Dalliah the Doomsayer|Wrath-Scryer Soccothrates|Harbinger Skyriss", "Third Fragment Guardian")
    TBC(553, "The Botanica", "Bot", "Commander Sarannis|High Botanist Freywinn|Thorngrin the Tender|Laj|Warp Splinter", "")
    TBC(554, "The Mechanar", "Mech", "Mechano-Lord Capacitus|Nethermancer Sepethrea|Pathaleon the Calculator", "Gatewatcher Gyro-Kill|Gatewatcher Iron-Hand")
    TBC(585, "Magisters' Terrace", "MgT", "Selin Fireheart|Vexallus|Priestess Delrissa|Kael'thas Sunstrider", "")
end
function D.DifficultyKey(key, difficulty)
    return difficulty == 2 and D.heroic[key] or key
end
function D.Difficulty(key)
    local route = D.raids[key]
    return route and route.difficulty
end

function D.InMode(key)
    local raid = D.raids[key]
    if not raid then return false end
    if Addon.ForeverClient and raid.expansion == "TBC" then return false end
    return true
end

function D.PhysicalKey(key)
    local src = D.raids[key]
    return src and src.instanceID or key
end
D.excludedNames, D.excludedIDs = {}, {}
local excluded = {
    [43] = "Deviate Faerie Dragon",
    [36] = "Miner Johnson",
    [33] = "Deathsworn Captain",
    [34] = "Bruegal Ironknuckle",
    [90] = "Dark Iron Ambassador",
    [47] = "Earthcaller Halmgar|Blind Hunter",
    [129] = "Ragglesnout",
    [209] = "Sandarr Dunereaver|Zerillis|Dustwraith",
    [349] = "Meshlok the Harvester",
    [230] = "Panzor the Invincible",
    [189] = "Azshir the Sleepless|Fallen Champion|Ironspine",
    [229] = "Burning Felguard|Spirestone Battle Lord|Spirestone Lord Magus|Bannok Grimaxe|Crystal Fang|Ghok Bashguud|Spirestone Butcher|Jed Runewatcher",
    [429] = "Tsu'zee",
    [329] = "Hearthsinger Forresten|Skul|Stonespine",
    [2999] = "Lordaeron Captain",
    [2998] = "Highland Horror",
}
for key, names in pairs(excluded) do
    D.excludedNames[key] = {}
    for name in names:gmatch("[^|]+") do D.excludedNames[key][D.Norm(name)] = true end
end
function D.IsExcluded(key, id, name)
    local names = D.excludedNames[D.PhysicalKey(key)]
    return (D.excludedIDs[key] and D.excludedIDs[key][id]) or (names and names[D.Norm(name)]) or false
end
-- a dungeon run ends when its last boss dies, however many of the others were skipped
for _, src in pairs(D.raids) do
    if src.expansion == "Dungeon" and not src.dynamic and src.final then src.endEarly = true end
end
for key, src in pairs(D.raids) do
    local kept = {}
    D.excludedIDs[key] = {}
    for _, boss in ipairs(src.bosses) do
        if D.IsExcluded(key, boss.id, boss.name) then
            D.excludedIDs[key][boss.id] = true
            if not boss.optional and src.expectedBosses then src.expectedBosses = src.expectedBosses - 1 end
        else kept[#kept + 1] = boss end
    end
    src.bosses = kept
end

-- Which wing a boss belongs to. The name decides; a boss met before under a
-- wing (seen) is only the fallback, for bosses not in the lists.
function D.WingForEncounter(instanceID, id, name, seen)
    local norm = D.Norm(name)
    for _, key in ipairs(D.wings[instanceID] or {}) do
        for _, boss in ipairs(D.raids[key].bosses) do
            if not boss.optional and D.Norm(boss.name) == norm then return key end
            for _, alias in ipairs(boss.alias or {}) do
                if D.Norm(alias) == norm then return key end
            end
        end
    end
    for _, key in ipairs(D.wings[instanceID] or {}) do
        for _, item in ipairs(seen and seen[key] or {}) do
            if item.id == id then return key end
        end
    end
end

-- Drops bosses remembered under the wrong wing (a North boss saved to East
-- because the timer was still on East when it died).
function D.CleanSeen(seen)
    for parent, keys in pairs(D.wings) do
        for _, key in ipairs(keys) do
            local list = seen and seen[key]
            for i = list and #list or 0, 1, -1 do
                local home = D.WingForEncounter(parent, nil, list[i].name)
                if home and home ~= key then table.remove(list, i) end
            end
        end
    end
end

local function Index(route)
    route.byID, route.byName = {}, {}
    for _, boss in ipairs(route.bosses) do
        route.byID[boss.id] = boss
        if boss.encounter then route.byID[boss.encounter] = boss end
        route.byName[D.Norm(boss.name)] = boss
        for _, alias in ipairs(boss.alias or {}) do route.byName[D.Norm(alias)] = boss end
    end
end

function D.Initials(name)
    local out = {}
    for word in tostring(name or ""):gmatch("%a+") do
        if #out < 4 and #word > 2 then out[#out + 1] = word:sub(1, 1):upper() end
    end
    return #out > 0 and table.concat(out) or "RUN"
end

function D.OrderedBosses(src, order)
    if not order or #order == 0 then return src.bosses end
    local out, seen = {}, {}
    for _, id in ipairs(order) do
        for _, boss in ipairs(src.bosses) do
            if boss.id == id and not seen[id] then out[#out + 1] = boss; seen[id] = true end
        end
    end
    for _, boss in ipairs(src.bosses) do
        if not seen[boss.id] then out[#out + 1] = boss end
    end
    return out
end

function D.NewRoute(key, customName, seen, order)
    local src = D.raids[key]
    local route = { key = key, bosses = {}, excludedIDs = {} }
    for id in pairs(D.excludedIDs[key] or {}) do route.excludedIDs[id] = true end
    if src then
        route.name, route.short, route.dynamic = src.name, src.short, src.dynamic
        route.expectedBosses = src.expectedBosses
        route.instanceID = src.instanceID
        route.endEarly = src.endEarly
        if key == 70 and UnitFactionGroup and UnitFactionGroup("player") == "Alliance" then
            route.expectedBosses = 7
        end
        local ordered = (not src.dynamic) and D.OrderedBosses(src, order) or src.bosses
        for _, boss in ipairs(ordered) do
            route.bosses[#route.bosses + 1] = {
                id = boss.id, name = boss.name, icon = boss.icon, encounter = boss.encounter,
                optional = boss.optional or (key == 70 and boss.name == "The Lost Dwarves" and route.expectedBosses == 7), alias = boss.alias,
            }
        end

        -- a custom boss order ends on its last main boss; a dungeon with a set end boss always ends on it
        route.final = src.final
        if order and #order > 0 and not src.endEarly then
            for _, b in ipairs(route.bosses) do if not b.optional then route.final = b.id end end
        end
    else
        route.name = customName or "Custom run"
        route.short = D.Initials(route.name)
        route.dynamic, route.custom = true, true
    end
    Index(route)
    for _, item in ipairs(seen or {}) do
        if type(item) == "table" and type(item.id) == "number" and not D.FindBoss(route, item.id, item.name) then
            D.AddExtra(route, item.id, item.name)
        end
    end
    return route
end

function D.AddExtra(route, id, name)
    if D.IsExcluded(route.key, id, name) then route.excludedIDs[id] = true; return nil end
    local existing = D.FindBoss(route, id, name)
    if existing then return existing end
    local boss = { id = id, name = (type(name) == "string" and name ~= "") and name or ("Encounter " .. tostring(id)), extra = true }
    if D.PhysicalKey(route.key) == 329 and D.Norm(boss.name) == D.Norm("The Unforgiven") then
        boss.optional = true
    end
    route.bosses[#route.bosses + 1] = boss
    route.byID[id] = boss
    route.byName[D.Norm(boss.name)] = boss
    return boss
end

function D.FindBoss(route, id, name)
    if D.IsExcluded(route.key, id, name) then return nil end
    local boss = route.byID[id]
    if boss then return boss end
    local norm = D.Norm(name)
    if norm ~= "" then
        boss = route.byName[norm]
        if boss and type(id) == "number" then
            route.byID[id] = boss
        end
        return boss
    end
end
function D.NormalizeRecord(route, record)
    if type(record) ~= "table" then return end
    for _, field in ipairs({ "splits", "pulls", "attempts" }) do
        local values = record[field]
        if type(values) == "table" then
            for id in pairs(route.excludedIDs or {}) do values[id] = nil end
            for id, boss in pairs(route.byID) do
                if id ~= boss.id and values[id] ~= nil then
                    if values[boss.id] == nil then values[boss.id] = values[id] end
                    values[id] = nil
                end
            end
        end
    end
    for index, id in ipairs(record.order or {}) do
        if not D.IsExcluded(route.key, id) then
            local boss = route.byID[id]
            if boss then record.order[index] = boss.id end
        end
    end
end

-- Native loading screens, keyed by the instance rather than its wing or difficulty.
local screens = {
    -- Classic dungeons
    [389] = 131862, [43] = 131882, [36] = 131833, [33] = 131869, [34] = 131870,
    [48] = 131823, [90] = 131841, [47] = 131865, [129] = 131864, [70] = 131876,
    [209] = 131885, [109] = 131872, [349] = 131850, [230] = 131824, [289] = 131868,
    [189] = 131852, [229] = 131825, [329] = 131871, [429] = 131835,
    -- Classic and Burning Crusade raids
    [409] = 131851, [249] = 131863, [469] = 131827, [509] = 131818, [531] = 131819,
    [533] = 131854, [532] = 131849, [565] = 131842, [544] = 131846, [548] = 131832,
    [550] = 131875, [534] = 131847, [564] = 131826, [568] = 131884, [580] = 131873,
    -- Burning Crusade dungeon hubs
    [543] = 131845, [542] = 131845, [540] = 131845,
    [557] = 131821, [558] = 131821, [556] = 131821, [555] = 131821,
    [547] = 131832, [546] = 131832, [545] = 131832,
    [560] = 131830, [269] = 131830, [585] = 131874,
    [552] = 131875, [553] = 131875, [554] = 131875,
}

-- Keep the Forever covers available even if the Dungeon Journal is disabled.
local covers = Addon.ForeverClient and {
    [3065] = 7963781, [2999] = 7963782, [2998] = 7963777, [2959] = 7963775,
    [2970] = 7963741, [3039] = 7963780, [2994] = 7963734, [2974] = 7963784,
    [3001] = 7963783,
}

local raidJournal = { [2981] = "raid_hyjal", [249] = "raid_onyxia", [3052] = "raid_barrow" }
local function BackdropFor(id)
    if covers and covers[id] then return covers[id], 256 / 140 end
    if Addon.IsForever and raidJournal[id] then
        local dj = Addon.DJ
        local entry = dj and dj.RaidByKey and dj.RaidByKey[raidJournal[id]]
        local journal = dj and dj.Journal
        local hit = entry and journal and journal.RaidScreen and journal.RaidScreen(entry)
        -- Only use game files. The journal can also return a bundled image path.
        if hit and type(hit.id) == "number" and hit.id > 0 then
            return hit.id, hit.wide and 2 or 4 / 3
        end
        if id == 2981 then return screens[534], 4 / 3 end
    end
    return screens[id], 4 / 3
end

-- Width and height describe the art region. Its owner handles layout, fades and tint.
function D.PaintBackdrop(tex, route, width, height)
    if not tex then return false end
    local id = route and (route.instanceID or D.PhysicalKey(route.key))
    local file, aspect = BackdropFor(id)
    if not file or not width or not height or width <= 0 or height <= 0 then
        tex:Hide()
        return false
    end
    if tex.srFile ~= file then
        local ok, loaded = pcall(tex.SetTexture, tex, file, nil, nil, "TRILINEAR")
        tex.srFile, tex.srWidth = file, nil
        tex.srAccepted = ok and loaded ~= false
    end
    -- Recheck a pending file on the next paint without restarting the load.
    if not tex.srAccepted or (not tex.srWidth and tex.GetTextureFileID and tex:GetTextureFileID() ~= file) then
        tex:Hide()
        return false
    end
    if tex.srWidth ~= width or tex.srHeight ~= height then
        -- Preserve the original proportions, including on unusually narrow timers.
        local ratio = aspect * height / width
        local u = math.min(0.48, 0.42 / ratio)
        local v = u * ratio
        tex:SetTexCoord(0.5 - u, 0.5 + u, 0.5 - v, 0.5 + v)
        tex.srWidth, tex.srHeight = width, height
    end
    tex:Show()
    return true
end
