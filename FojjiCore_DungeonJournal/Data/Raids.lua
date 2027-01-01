local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

-- Tier 1 in Codex order. Raid pieces are head, shoulders, chest, hands, legs and feet.
-- Crafted pieces are legs, hands, shoulders and feet. They have separate item IDs.
FDJ.RaidTier = {
    { "Battlegear of Glory", 1, {280904,280903,280902,280899,280901,280900}, class = "WARRIOR", role = "Arms / Fury", crafted = {273944,273945,273946,273947} },
    { "Battleplate of Glory", 1, {280910,280909,280908,280905,280907,280906}, class = "WARRIOR", role = "Protection", crafted = {273948,273949,273950,273951} },
    { "Justice Armor", 2, {280936,280935,280934,280931,280933,280932}, class = "PALADIN", role = "Holy", crafted = {273912,273913,273914,273915} },
    { "Justice Battlegear", 2, {280930,280929,280928,280925,280927,280926}, class = "PALADIN", role = "Retribution", crafted = {273908,273909,273910,273911} },
    { "Justice Battleplate", 2, {280937,280942,280941,280938,280940,280939}, class = "PALADIN", role = "Protection", crafted = {273916,273917,273918,273919} },
    { "Wildstalker Armor", 4, {280898,280897,280896,280893,280895,280894}, class = "HUNTER", role = "All specs", crafted = {273900,273901,273902,273903} },
    { "Grimstitch Armor", 8, {280877,280876,280879,280875,280872,280878}, class = "ROGUE", role = "All specs", crafted = {273928,273929,273930,273931} },
    { "Raiments of Conviction", 16, {280924,280923,280919,280920,280922,280921}, class = "PRIEST", role = "Shadow", crafted = {273920,273921,273922,273923} },
    { "Vestments of Conviction", 16, {280918,280917,280912,280913,280915,280914}, class = "PRIEST", role = "Holy / Disc", crafted = {273924,273925,273926,273927} },
    { "The Spiritcaller", 64, {280951,280944,280950,280949,280947,280945}, class = "SHAMAN", role = "Restoration", crafted = {273936,273937,273938,273939} },
    { "The Spiritcaller's Rage", 64, {280957,280956,280955,280952,280954,280953}, class = "SHAMAN", role = "Enhancement", crafted = {273932,273933,273934,273935} },
    { "The Spiritcaller's Storm", 64, {280963,280962,280961,280958,280960,280959}, class = "SHAMAN", role = "Elemental", crafted = {276538,276539,276540,276541} },
    { "Manaflare Regalia", 128, {280455,280454,280450,280451,280453,280452}, class = "MAGE", role = "All specs", crafted = {273904,273905,273906,273907} },
    { "Demonheart Raiment", 256, {280887,280882,280883,280888,280886,280889}, class = "WARLOCK", role = "All specs", crafted = {273940,273941,273942,273943} },
    { "Grovekeeper Eclipse", 1024, {280998,280999,281000,281003,281001,281002}, class = "DRUID", role = "Balance", crafted = {273884,273885,273886,273887} },
    { "Grovekeeper Ferocity", 1024, {280992,280993,280994,280997,280995,280996}, class = "DRUID", role = "Feral Cat", crafted = {273888,273889,273890,273891} },
    { "Grovekeeper Rage", 1024, {280986,280987,280988,280991,280989,280990}, class = "DRUID", role = "Feral Bear", crafted = {273896,273897,273898,273899} },
    { "Grovekeeper Raiment", 1024, {280977,280976,280974,280965,280971,280967}, class = "DRUID", role = "Restoration", crafted = {273892,273893,273894,273895} },
}
FDJ.CraftedTier = {}
for _, tier in ipairs(FDJ.RaidTier) do FDJ.CraftedTier[tier[1]] = { tier[1], tier[2], tier.crafted } end

-- Odds are observed Forever drop percentages. False or omitted means unknown.
FDJ.Raids = {
    { key = "raid_onyxia", mapInstance = 249, name = "Onyxia's Lair", size = 40, icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", info = {
        Onyxia = { face = 8570, loot = {279032,279031,279033,18422,18423,278549,228166,17067,278552,17064,228165,278551,18205,228162,278550,278548,18813,278553,17078,17075,17068,279047,17682,18705,17413,18600,22393,17683,17414,22891,22890,21106,15410,21108,11938,17966,17965,17964,17969,17963,17962}, odds = {61.1,58.4,58.3,38.7,38.7,10.4,10.3,10,10,10,9.8,9.5,9.4,9.2,9.2,9.2,8.8,8.3,8.3,4.7,4.3,3.1,23.1,23,20.8,12.4,11.2,10.7,10.3,1.5,1,0.9,0.7,false,false,74.7,4,3.3,3.1,2.9,2.4}, tip = "Stand beside Onyxia, clear of her tail. Move sideways out of Deep Breath and run clear of Blast Nova.", spells = {17086,18435,18392,18500,15847,19633,19983,22686,1297589,22191,26662,20279,1297517,1298428,1298437} },
    }, bosses = { "Onyxia" }, quests = {7496,7491}, rewards = { { title = "Head of Onyxia", items = {18406,18403,18404}, boss = "Onyxia" } } },
    { key = "raid_barrow", mapInstance = 3052,
        floors = { { 910071, "Barrow Deeps" }, { 910072, "Vor'danaar Prison" }, { 910073, "The Shadow Expanse" } },
        links = {
            { f = 1, to = 2, at = { 65.1, 48.1 } }, -- Gate behind Chillhowl
            { f = 2, to = 3, at = { 18.0, 56.0 } }, -- Approximate, pending an in-game check
            { f = 2, to = 1, at = { 70, 43 } },
            { f = 3, to = 2, at = { 42, 92 } },
        },
        name = "Barrow Deeps", size = 10, picture = "raid-barrow", icon = "Interface\\Icons\\Spell_Shadow_Twilight", bosses = { "Chillhowl", "Elder Tangleclaw", "Khalith the Dreadspinner", "Well of Sorrow",
        "Amethrax", "Del'lynar Songwood", "Ravus and Darlissa", "Sonya Darkhallow", "Umbrinoth" }, info = {
        ["Chillhowl"] = { f = 1, at = { 62, 47 }, face = 141938, loot = {278611,278615,278555,278666,278657,278616,278656,18204,278607,279493,277172}, odds = {12.5,12.4,12.3,11.9,11.6,11.5,11.1,5.5,5.5,2.8,91.1}, tip = "Run into the wind during Frigid Squall, then get clear of Furious Smash.", spells = {1302609,1302623,1302766,1302882,1302987,1304936,1305338,1311628} },
        ["Elder Tangleclaw"] = { f = 1, at = { 77, 77 }, face = 145087, loot = {278668,278669,278963,278961,278960,278962,278958,278947,278959,279497,277175}, odds = {13.5,13.1,12.3,12.1,11.9,11.1,10.5,6.3,5.3,2.7,90.6}, tip = "Break the Crushing Waters bubble to free the trapped player. Spread out for Chain Lightning.", spells = {1298801,1299004,1302131,1302496,1301177,1298920,1298962,1299020} },
        ["Khalith the Dreadspinner"] = { f = 1, at = { 60, 11 }, face = 144154, loot = {278939,278664,278942,278660,278934,278938,278659,278936,278935,279496,277174}, odds = {12,11.7,11.5,11.1,11,11,10.9,10.5,6.7,2.6,90.4}, tip = "Kite Khalith if you get Fixate. Cleanse Ruinous Blight.", spells = {1308194,1308207,1311115,1292327,1292328} },
        ["Well of Sorrow"] = { f = 1, at = { 43, 29 }, face = 144287, loot = {278661,278930,278933,278929,278928,278931,278927,278932,278667,279495,277178}, odds = {13.3,12.3,12.1,12,11.9,11.5,10.5,6,5.6,2.6,79.2}, tip = "Spread 8 yards apart for Power Overwhelming. Use the green pools left by Corrupted Tears to clear stacks.", spells = {1293400,1293569,1293599,1293604,1311134,1311670} },
        ["Amethrax"] = { f = 1, at = { 76, 48 }, face = 144670, loot = {278614,278920,278918,278658,278662,278919,278663,278914,278921,279494,277179}, odds = {12.7,12.5,12.4,12.4,12.2,11.4,11.3,6,5.2,2.7,90.6}, tip = "Keep your back to a wall for Crystal Breaker. Move away from Unstable Amethyst.", spells = {1304518,1305127,1305867,1322304,1306262,1303673} },
        ["Del'lynar Songwood"] = { f = 2, at = { 38, 27 }, face = 142070, icon = "Interface\\Icons\\Spell_Mage_ArcaneOrb", loot = {278937,278975,278941,278671,278940,278945,279499,278665,278943,278971}, tip = "Take turns in groups of three to soak Arcane Orb before it reaches the tank. Move out with Runic Tempest.", spells = {1295651,1295764,1298674,1297898,1297871,1297904,1297966,1297971,1296873,1295636} },
        ["Ravus and Darlissa"] = { f = 2, at = { 40, 83 }, face = 105317, icon = "Interface\\Icons\\Ability_Warlock_RandomizeSuccubusIncubus", loot = {279036,279035,279034,278966,278556,278965,278964,278916,278670,278967,278969,278968,279498}, odds = {36.2,32.8,31,14.2,12.6,12.4,12.1,12,9.8,9.8,9.2,5.4,2.6}, tip = "Bring charmed players down to half health before they reach either boss.", spells = {1292375,1292369,1292374,1293030,1293031,1292353,1293180,1292397} },
        ["Sonya Darkhallow"] = { f = 3, at = { 50, 59 }, face = 142071, icon = "Interface\\Icons\\Ability_Rogue_FanOfKnives", loot = {279037,279038,279039,278957,278977,278981,269027,279503,278944,278976,278978,278979,278980}, tip = "Dodge Shadow Barrage after Sonya blinks. If marked, kite the beam away from the raid.", spells = {1292395,1292989,1293251,1305053,1292753,1292396,1308908,1292836} },
        ["Umbrinoth"] = { f = 3, at = { 49, 22 }, secret = true, icon = "Interface\\Icons\\Spell_Fire_FelRainOfFire", loot = {278988,278946,278913,278985,278951,278924,278608,278925,278970,278678,278613,278655,278917,278922,278923,278926,278956,278973,278986,278990,280573,278915,278989,278948,278685,278972,278974}, tip = "Move away from the raid with Mark of Doom. Wait until the player is clear before removing the curse.", spells = {1295984,1296016,1295704,1295767,1295719,1295687,1295903,1296468,1296469,1295983,1295809} },
    }, quests = {97267,97273}, uncertain = {278987}, rewards = { { title = "The Darkened Glaive", items = {276786}, face = 276786 } }, trash = {278991,278992,279511,279512,279295,279298,279301,279303,279304,279305,279309,279310,279311,279313,279314,279316,279319,279321,279322,279307,18259,18291,275985,279297,279318,279296,279300,279302,279306,279308,279312,279315,279317,279320,12717,273050,279299,17414,17683,18600,22393} },
    { key = "raid_hyjal", mapInstance = 2981,
        floors = { { 910081, "Hyjal Summit" }, { 910082, "The Undergrove" }, { 910083, "Emerald Antechamber" }, { 910084, "Dreambound Pinnacle" } },
        links = {
            { f = 1, to = 2, at = { 55, 20 } },
            { f = 1, to = 3, at = { 40, 48 } },
            { f = 3, to = 4, at = { 50, 63 } },
            { f = 3, to = 1, at = { 86, 60 } },
        },
        name = "Mount Hyjal", aka = "Hyjal Summit", size = 20, picture = "raid-hyjal", icon = "Interface\\Icons\\Spell_Nature_Tranquility", bosses = { "Bandalar", "Ancient of Decay", "Time-Lost Battalion", "Sylvestris Dusksong", "Old Gloomlurker",
        "Gharalis the Abyssal", "Kathris the Haunted", "Anara Chillwind", "Elder Minderel", "Tracker Stillwind",
        "Council of Thorns", "Nythus the Dreambound", "The Wild King" }, info = {
        ["Bandalar"] = { f = 1, at = { 40, 51 }, face = 136071, loot = {278509,278202,278208,278214,278207,278206,278213,278203,278204,278215,278513,278210,278212,278209,278519,278205,18202,278211,278496}, odds = {13,12.7,12.1,12,12,12,12,12,11.9,11.2,11,10.9,10.6,10.5,10.4,6.7,6.4,6.3,2.7}, tip = "Face Wild Slash away from the raid. Dispel Entangling Roots and dodge Heaven's Wrath.", spells = {1250494,1250316,1250381,1250387,1330887} },
        ["Ancient of Decay"] = { f = 1, at = { 60, 50 }, face = 137771, loot = {278216,278237,278236,279485,279486,278251,278240,278511,278217,278271,278247,278253,278238,278250,278270,279484,278239,278248,278497,272403}, odds = {12.3,12.2,12.1,12.1,12,11.5,11.2,11.2,11.1,11.1,10.9,10.8,10.8,10.8,10.8,9.6,6.3,5.6,2.7,false}, tip = "Stay clear of Rotting Breath and move away from spores before they explode.", spells = {1258277,1258572,1258747,1258974,1315458,1258753} },
        ["Time-Lost Battalion"] = { f = 1, at = { 76, 50 }, face = 136165, loot = {278218,278520,278260,278254,278256,278266,278255,279489,278539,278267,278263,278258,278264,278526,278269,278257,278268,278259,278498}, odds = {12.2,12.2,12,11.9,11.9,11.5,11.4,11.2,11.2,11.1,10.9,10.6,10.3,10.2,10.1,10.1,5.9,5.6,2.6}, tip = "Dispel Fel Kindling. Remove Prismatic Aegis from Astraea as soon as it appears.", spells = {1290729,1290793,1291019,1294592,1313148,1291080,1291107,1313152,1291143,1291146,1291148,1289449,1313153,1291383,1294208,1294189,1294122,1294092} },
        ["Sylvestris Dusksong"] = { f = 1, at = { 89, 50 }, face = 140306, loot = {278278,278280,278272,278275,278546,278219,278295,278294,278547,278220,278277,278274,278537,278296,278298,278273,18203,278297,278499}, odds = {13.9,13.8,13.7,12.2,12.1,12.1,12,11.4,11.3,11.2,10.9,10.7,10.1,9.7,9.4,6.7,6.1,5.6,3.1}, tip = "Remove the Ruination curse and move out of Rain of Arrows.", spells = {1272941,1272771,1272758,1272606,1272794,1272973,1272962,1272982,1307007} },
        ["Old Gloomlurker"] = { f = 1, at = { 50, 26 }, face = 140148, loot = {278425,278421,278514,278420,278419,278413,278510,278227,278418,278426,278226,278424,278508,278417,278416,278422,278414,278503}, odds = {14.1,13.4,13.1,12.8,12.3,12.2,12.1,12,11.9,11.9,11.5,11.5,11.3,10.9,10.7,6.8,5.8,3}, tip = "Mournful Blow resets threat. Have the other tank taunt and keep the Horrors out of the fog.", spells = {1315307,1271848,1306438,1289927,1271867} },
        ["Gharalis the Abyssal"] = { f = 2, at = { 41, 40 }, face = 138177, loot = {278431,280206,278432,278442,279491,278435,278545,278438,279492,278434,278430,278428,278439,278228,278440,278433,278436,278504}, odds = {15,14.6,14.4,13.8,13.3,12.7,12.5,12.1,11.9,11.7,10.6,10.2,9.7,8.1,7.6,7,4.9,3.6}, tip = "Spread out with Reeking Miasma and stay clear of Rotting Spit.", spells = {1263726,1263086,1298627,1263129,1287664,1263738,1287735} },
        ["Kathris the Haunted"] = { f = 2, at = { 79, 75 }, face = 136184, loot = {279028,279030,279029,278453,278474,278449,278445,278450,278229,278463,278505}, odds = {55,54.6,54.1,15.6,15.5,15.2,14.9,13.8,12.4,6.2,3.1}, tip = "Take turns interrupting Shriek. Kill Fragmented Souls as soon as they appear.", spells = {1269404,1269546,1269554,1269555,1270187,1270498,1286301,1289433,1289434,1289435,1294620,1269872,1270427} },
        ["Anara Chillwind"] = { f = 1, at = { 33, 70 }, face = 136065, loot = {278304,278524,278299,278306,278302,278311,278303,278310,278221,278300,278538,278309,278305,278307,279487,278308,278301,278540,278500}, odds = {13.9,13.3,12.6,11.9,11.9,11.7,11.6,11.6,11.3,11.3,11.3,11.1,11.1,10.2,9.8,6,5.7,5.6,2.6}, tip = "Take Lunar Mark and Umbral Mark away from the raid before a dispel leaves a pool.", spells = {1270650,1270651,1270830,1271008,1271047,1271100,1271351,1271352,1271632,1286114,1288388,1293989,1294928,1271414,1294914} },
        ["Elder Minderel"] = { f = 1, at = { 26, 93 }, face = 138023, loot = {278312,278321,278542,278318,278480,278316,278317,278544,278223,278315,278222,278320,278313,278319,278322,278541,278323,278314,278501}, odds = {13.8,13.3,12.8,12.6,11.9,11.9,11.4,11.4,11.4,10.6,10.3,10.2,10.1,10.1,9.8,9.6,5.9,5.5,3.3}, tip = "The first heal on Ala'ro starts the fight. Heal him to full to break Minderel's shield. Dodge the cyclones both ways.", spells = {1286043,1288447,1288548,1288558,1288559,1288560,1288561,1289916,1289941,1293889,1307848,1331079,1307882,1306794,1300821,1288471,1331089} },
        ["Tracker Stillwind"] = { f = 1, at = { 17, 88 }, face = 136167, loot = {279042,279040,279041,278389,278410,278412,278390,278451,278224,278393,278502,16665}, odds = {54.4,52.6,52.4,16.5,15.3,14.8,14,13.9,11.8,6,2.1,70.6}, tip = "Swap tanks on Pierce Armor. Keep clear of the ice left by Freezing Trap.", spells = {1285990,1287976,1288847,1288908,1288961,1289375,1294269,1294270,1294273,1294274,1289053,1288850,1294353,1294444,1288972,1289125} },
        ["Council of Thorns"] = { f = 3, at = { 67, 63 }, face = 136168, loot = {279488,278455,278454,278409,278522,278458,278411,278456,278457,278447,278460,278443,279490,278392,278407,278446,278459,278506}, odds = {18.3,16.5,15.2,14.4,13.3,12.5,11.6,11,11,10.5,10.4,10.2,10.2,10.2,9.9,6.8,5.2,2.8}, tip = "Step out of Hurricane. Cleanse Mass Insect Swarm and dispel Moonfire.", spells = {1289127,1289132,1289135,1289139,1289128,1281765,1289129,1280471,1280468,1280472,1289133,1335345,1289136,1289137,1289140,1289141,1289142,1289143,1289144,1289145,1289238,1280669,1280564,1280634,1289131,1289126} },
        ["Nythus the Dreambound"] = { f = 3, at = { 59, 63 }, face = 137726, loot = {278476,278461,278395,278473,278448,278444,278405,278394,278464,278475,278429,278441,278408,278507,278452,266151}, odds = {20,18,18,15,15,14,13,12,12,12,11,11,11,3,3,1.1}, tip = "Swap tanks after each Breath of Decay. Free players caught in Crushing Brambles.", spells = {1270257,1296416,1315237,1270643,1270648,1271091,1271000,1334278} },
        ["The Wild King"] = { f = 4, at = { 51, 52 }, face = 136172, loot = {279024,279026,279025,291869,278487,279482,278478,280213,278481,280210,278427,280207,280208,278477,280205,280211,278486,280209,278495,280212,278488,280603}, odds = {58,52.8,48.2,47.4,46.4,17.4,16.6,15.5,15.1,13.5,13.3,13.3,12.8,12.2,12,11.2,10.4,10.1,5.6,4.3,3.3,0.6}, tip = "Kill the wild spirits before they explode. Dodge Savage Slam and swap tanks on Dire Laceration.", spells = {1270178,1268774,1268826,1268815,1269603,1269585,1269045,1269904,1269868,1269047,1269624,1269150,1269048,1327369,1269508} },
    }, quests = {93314,99600,99602}, every = {266436}, rewards = { { title = "Taldramir quest chain", items = {266152,266153}, face = 266153 }, { title = "The Wild King Must Die", items = {294110}, boss = "The Wild King" } }, trash = {279513,279514,279515,279516,279517,279518,279519,279300,279302,279315,279317,18259,279295,279296,279297,279301,279304,279305,279306,279308,279312,279313,279316,279318,279319,279320,279322,279298,279303,279307,279309,279310,279311,279314,279321,279299,17414,17683,18600,22393} },
}

FDJ.TierTokens = {}
for first, loc in pairs({ [279024] = "INVTYPE_CHEST", [279028] = "INVTYPE_SHOULDER", [279031] = "INVTYPE_HEAD",
    [279034] = "INVTYPE_HAND", [279037] = "INVTYPE_LEGS", [279040] = "INVTYPE_FEET" }) do
    for i, classes in ipairs({ { "DRUID", "MAGE", "HUNTER" }, { "PRIEST", "PALADIN", "ROGUE" }, { "WARLOCK", "WARRIOR", "SHAMAN" } }) do
        FDJ.TierTokens[first + i - 1] = { loc = loc, classes = classes }
    end
end

FDJ.RaidByKey = {}
for index, d in ipairs(FDJ.Raids) do
    d.index = #FDJ.Dungeons + index
    FDJ.RaidByKey[d.key] = d
    d.raid, d.zone, d.range, d.floors, d.quests = true, "", { 60, 60 }, d.floors or {}, d.quests or {}
    for i, name in ipairs(d.bosses) do
        local e = d.info and d.info[name] or {}
        local loot = e.loot or {}
        for _, id in ipairs(d.every or {}) do loot[#loot + 1] = id end
        d.bosses[i] = { n = name, index = i, dungeon = d, f = e.f or 1, at = e.at, loot = loot, odds = e.odds, tip = e.tip, spells = e.spells, face = e.face, icon = e.icon, secret = e.secret }
    end
    for _, reward in ipairs(d.rewards or {}) do
        local owner
        for _, boss in ipairs(d.bosses) do if boss.n == reward.boss then owner = boss end end
        if owner then
            owner.given = owner.given or {}
            for _, id in ipairs(reward.items) do
                owner.loot[#owner.loot + 1] = id
                owner.given[id] = reward.title
            end
        end
        reward.row = { n = reward.title, reward = true, trash = true, dungeon = d, f = 1, under = owner,
            icon = reward.face and C_Item.GetItemIconByID(reward.face) or "Interface\\Icons\\INV_Misc_Book_09", loot = reward.items }
    end
    if d.unverified then
        d.pendingLoot = { n = "Source unverified", unverified = true, trash = true, dungeon = d, f = 1,
            icon = "Interface\\Icons\\INV_Misc_QuestionMark", loot = d.unverified }
    end
    if d.uncertain then
        d.unknownBoss = { n = "Boss unconfirmed", uncertain = true, trash = true, dungeon = d, f = 1, icon = "Interface\\Icons\\INV_Misc_QuestionMark", loot = d.uncertain }
    end
    if d.trash and #d.trash > 0 then
        d.trashBoss = { n = "Trash drops", trash = true, dungeon = d, f = 1, icon = FDJ.TRASH_ICON, loot = d.trash }
    end
end
