local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

Addon.ReadyData = {
    flasks = {
        [13513] = "Flask of Chromatic Resistance", [13511] = "Flask of Distilled Wisdom", [274273] = "Flask of Natural Accuracy", [274274] = "Flask of Natural Aggression",
        [274275] = "Flask of Natural Precision", [274276] = "Flask of Natural Swiftness", [13506] = "Flask of Petrification", [13512] = "Flask of Supreme Power",
        [13510] = "Flask of the Titans",
    },
    elixirs = {
        [9155] = "Arcane Elixir", [250332] = "Cleric's Elixir", [8949] = "Elixir of Agility", [13453] = "Elixir of Brute Force",
        [250328] = "Elixir of Cunning", [8951] = "Elixir of Defense", [250350] = "Elixir of Ferocity", [6373] = "Elixir of Fire Power",
        [250334] = "Elixir of Fortitude", [17708] = "Elixir of Frost Power", [9187] = "Elixir of Greater Agility", [13445] = "Elixir of Greater Defense",
        [250335] = "Elixir of Greater Fortitude", [9179] = "Elixir of Greater Intellect", [250347] = "Elixir of Greater Spirit", [9206] = "Elixir of Greater Strength",
        [21546] = "Elixir of Holy Power", [250354] = "Elixir of Intellect", [3390] = "Elixir of Lesser Agility", [3389] = "Elixir of Lesser Defense",
        [3825] = "Elixir of Lesser Fortitude", [250353] = "Elixir of Lesser Intellect", [250345] = "Elixir of Lesser Spirit", [2457] = "Elixir of Minor Agility",
        [5997] = "Elixir of Minor Defense", [247755] = "Elixir of Minor Force", [2458] = "Elixir of Minor Fortitude", [250344] = "Elixir of Minor Spirit",
        [2454] = "Elixir of Minor Strength", [250343] = "Elixir of Nature Power", [3391] = "Elixir of Ogre Strength", [250338] = "Elixir of Sages",
        [9264] = "Elixir of Shadow Power", [250346] = "Elixir of Spirit", [250349] = "Elixir of Strength", [250336] = "Elixir of Wicked Regeneration",
        [3383] = "Elixir of Wisdom", [250351] = "Elixir of the Grizzly", [13452] = "Elixir of the Mongoose", [250337] = "Elixir of the Owl",
        [250329] = "Elixir of the Phalanx", [13447] = "Elixir of the Sages", [250348] = "Elixir of the Whale", [13454] = "Greater Arcane Elixir",
        [250333] = "Greater Cleric's Elixir", [250341] = "Greater Mageblood Elixir", [250342] = "Lesser Arcane Elixir", [250331] = "Lesser Cleric's Elixir",
        [250340] = "Lesser Mageblood Elixir", [3388] = "Lesser Troll's Blood Elixir", [20007] = "Mageblood Elixir", [20004] = "Major Troll's Blood Elixir",
        [247754] = "Minor Arcane Elixir", [250330] = "Minor Cleric's Elixir", [250339] = "Minor Mageblood Elixir", [3382] = "Minor Troll's Blood Elixir",
        [3826] = "Troll's Blood Elixir",
    },
    food = { icon = 136000, spells = { 24870 } },
    buffs = {
        { key = "stamina", name = "Fortitude", class = "PRIEST", spells = { 1243, 21562 } },
        { key = "intellect", name = "Intellect", class = "MAGE", mana = true, spells = { 1459, 23028 } },
        { key = "wild", name = "Mark of the Wild", class = "DRUID", spells = { 1126, 21849 } },
        { key = "spirit", name = "Spirit", class = "PRIEST", mana = true, talent = true, spells = { 14752, 27681 } },
        { key = "blessing", class = "PALADIN", name = "Blessing",
            spells = { 20217, 19740, 19742, 1038, 19977, 20911, 25898, 25782, 25894, 25895, 25890, 25899 } },
    },
    noMana = { WARRIOR = true, ROGUE = true },
}
