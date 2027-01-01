local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local function chain(from, own, rest)
    local out = {}
    for _, list in ipairs({ from, own, rest }) do for _, step in ipairs(list) do out[#out + 1] = step end end
    return out
end

local bagRest = {
    { q = 79192, t = "Stepping Stones", zone = "Stonetalon Mountains", x = 40.6, y = 52.4,
        note = "Abandoned camp north-east of Sun Rock Retreat. Click the Pocket Litter on the crate to hand in and take Scramble. Lighting the fire gives the optional Rekindle." },
    { q = 79980, t = "Scramble", zone = "Stonetalon Mountains", x = 39.6, y = 49.8, note = "Walk up the hill to the Mound of Dirt and jump on it. This finishes Scramble and starts Wet Job." },
    { q = 79974, t = "Wet Job", zone = "Loch Modan", x = 49.4, y = 12.9, note = "On the dam, use the carved heads as stepping stones to reach the ledge with the Eagle Figurine. This starts Eagle's Fist." },
    { q = 79975, t = "Eagle's Fist", zone = "Hillsbrad Foothills", x = 87.3, y = 49.6,
        note = "Thoradin's Wall. Climb up using the cart and hand in at the Messenger Bag on the wall." },
    { q = 79976, t = "This Must Be The Place", zone = "Arathi Highlands", x = 22.5, y = 24.2,
        note = "Take the last quest from the Messenger Bag. Open the Hastily Rolled-Up Satchel just below it for your Cozy Sleeping Bag." },
}

local dawnStart = {
    { t = "Night Watchman's Torch", named = true, q = 98372, alt = { 99267 }, item = 280612, zone = "Duskwood", x = 17.0, y = 54.8,
        note = "Find a slain Night Watch guard, here or at 20.9, 34.4; 23.7, 33.4; 21.8, 72.6; 30.0, 67.4; 47.8, 59.4; 45.9, 78.3; 66.1, 34.0. Take his quest and hand it in on the spot. The torch burns for five minutes and goes out in a fight." },
    { t = "Ancient Heirloom", named = true, q = 92460, item = 264908, zone = "Zephras Isle", x = 41.7, y = 23.4,
        note = "A ring on the top floor of this house in Thendal Village. Skyborne get it from Coming of Age. Some people and things in this chain only show themselves while you wear it." },
    { t = "The Ancient Hilt", q = 93161, zone = "Zephras Isle", x = 58.1, y = 24.1,
        note = "Ruins of Ban'aethal. Light the torch at the back of the ruins to see the hilt. The world boss Altairus lies next to it: go while he sleeps. Take the hilt to Ealaane Nimbuswalker near Valanaar (65.9, 74.4)." },
    { t = "Eluvi'ana", q = 97029, npc = "Ealaane Nimbuswalker", zone = "Zephras Isle", x = 65.9, y = 74.4, need = { { 264501 } },
        note = "The blade she wants glows blue at one of five places: 48.9, 72.7; 47.6, 71.9; 50.4, 44.3; 66.3, 43.2; 59.9, 82.2. Keep the sword she gives you." },
}
local dawnRest = {
    { t = "Highborne Spirit", zone = "Ashenvale", x = 15.7, y = 19.3, note = "Zoram Strand. He only appears while you wear the ring. Talk to him with the globe in your bags." },
    { t = "Narassin's Tome", item = 282404, zone = "Darkshore", x = 56.4, y = 26.5, note = "Tower of Althalaxx. Kill Athrikus Narassin at the top, take his key and open the strongbox behind him." },
    { t = "The spirit reads the tome", zone = "Ashenvale", x = 15.7, y = 19.3, note = "Bring it to the Highborne Spirit. He sends you to Shen'dralas." },
    { t = "Mordent Evenshade", zone = "Shen'dralas", x = 35.0, y = 46.5, note = "Bring the tome, the hilt, the sword and the globe. Talk to him before you look for the next three things: the tears do not drop earlier." },
    { t = "Star of Elune", item = 282548, par = 1, zone = "Feralas", x = 58.5, y = 71.6,
        note = "Ruins of Isildien, four players who all wear the ring. Use the four switches together: 58.5, 71.0 (upstairs); 57.3, 71.7; 59.7, 72.0; 61.1, 73.6. Then open the vault. Everyone needs a star." },
    { t = "Abyssal Mote", item = 282547, par = 1, zone = "Azshara", x = 66.0, y = 54.1,
        note = "A chest under water in the Bay of Storms. It opens for you after The Name of the Beast, the end of the Azshara chain that starts with Petty Squabbles (Alliance) or Fall From Grace (Horde). Bring water breathing." },
    { t = "Tears of Anguish", collect = true, par = 1, need = { { 282431, 20 } }, zone = "Winterspring", x = 53.6, y = 43.2, note = "The Highborne ghosts at Lake Kel'Theril drop them." },
    { t = "Mordent again", zone = "Shen'dralas", x = 35.0, y = 46.5, note = "Talk to him with the star, the mote and the tears. He sends you to Mount Hyjal." },
    { t = "Cleansed Water Globe", item = 282699, zone = "Mount Hyjal", x = 72.7, y = 37.2, note = "Shrine of Coalescence. Use the globe from your bags with the star, the mote and the tears on you." },
    { t = "Elven Legends", q = { Alliance = 7482, Horde = 7481 }, npc = { Alliance = "Scholar Runethorn", Horde = "Sage Korolusk" }, zone = "Feralas", x = { Alliance = 31.6, Horde = 74.4 }, y = { Alliance = 43.5, Horde = 44.0 },
        note = "It leads to the library of Dire Maul and back. Lydros only helps you afterwards. Someone in the group needs the Crescent Key." },
    { t = "Libram of Binding", q = 98685, npc = "Lorekeeper Lydros", zone = "Dire Maul", need = { { 282712 }, { 18335 }, { 14344, 2 }, { 12363 } },
        note = "In the library. Everything he asks for can be bought. Use the Arcanum of Binding he gives you on the Ancient Hilt in your bags; it works once." },
    { t = "Scrawled Note", item = 283387, npc = "Prince Tortheldrin", zone = "Dire Maul", note = "At the end of Dire Maul West. Talk to him for the riddle about the last step." },
    { t = "Eluvi'tor", item = 284042, zone = "Zephras Isle", x = 58.1, y = 24.1,
        note = "Place the hilt before pulling Altairus. Have the tank aim his breath at it while the raid stays clear. Two players then channel into the hilt, one with Eluvi'ana and the other with Quel'Serrar or Quel'Shalla." },
}

local echoes = "The last hall of the Scarlet Monastery Library. Use the echoes in this order: Swamp Echo on the warrior, Arathi Echo on the mage, Theramore Echo on the paladin, Graveyard Echo on the priest. After a mistake the dungeon has to be reset."

FDJ.GuideTabs = {
    keys = {
        { title = "Raids", keys = { { "raid_onyxia", "Onyxia's Lair" } } },
        { title = "Dungeons", keys = { { "ubrs", "Upper Blackrock Spire" }, { "scholomance", "Scholomance" }, { "dm_west", "Dire Maul" }, { "sm_armory", "Scarlet Monastery" }, { "dalaran", "City of Dalaran" } } },
        { title = "Shortcuts", keys = { { "brd", "Blackrock Depths" }, { "strat_undead", "Stratholme" }, { "kroldok", "Krol'dok Stronghold" }, { "gnomeregan", "Gnomeregan" }, { "zulfarrak", "Zul'Farrak" }, { "maraudon", "Maraudon" } } },
    },
    secrets = {
        { title = "Weapons", guides = {
            {
                chain = true, key = "dawnwaker", name = "Dawn Waker", item = 284042, level = 60, fact = "Raid for the last step",
                note = "Keep Eluvi'ana. For the final ritual, bring someone with Quel'Serrar or Quel'Shalla. You’ll get Eluvi'tor and the Shen'dorei Wisp pet.",
                sides = {
                    Alliance = chain(dawnStart, {
                        { t = "Mathystral Amulet", zone = "Darkshore", x = 59.0, y = 22.6, need = { { 279276, 20 } },
                            note = "The naga at the Ruins of Mathystra drop the fragments. Combine them, use the amulet at the Fathom Stone at the bottom of the stairs and kill Baron Marinous, a level 21 elite." },
                        { t = "Baron Marinous", q = 98028, npc = "Onu", zone = "Darkshore", x = 43.6, y = 76.4, note = "Grove of the Ancients. Hand in the globe that Marinous dropped." },
                        { t = "Befouled Water Globe", item = 282337, npc = "Onu", zone = "Darkshore", x = 43.6, y = 76.4, note = "Talk to him again and ask for the globe back." },
                    }, dawnRest),
                    Horde = chain(dawnStart, {
                        { t = "Baron Aquanis", named = true, zone = "Ashenvale", x = 14.3, y = 14.0,
                            note = "Kill him at the Fathom Stone in Blackfathom Deeps. He only comes when someone in the group is on Amongst the Ruins, from Je'neu Sancrea in Zoram'gar Outpost." },
                        { t = "Baron Aquanis", q = 6922, npc = "Je'neu Sancrea", zone = "Ashenvale", x = 11.6, y = 34.2, note = "Zoram'gar Outpost. Hand in the globe that Aquanis dropped." },
                        { t = "Befouled Water Globe", item = 282337, npc = "Je'neu Sancrea", zone = "Ashenvale", x = 11.6, y = 34.2, note = "Talk to him again and ask for the globe back." },
                    }, dawnRest),
                },
            },
            {
                chain = true, key = "quelshalla", name = "Quel'Shalla", item = 276786, level = 60, have = { 97273 },
                note = "The Darkened Glaive rewards Quel'Shalla. You can start it before Dawn Waker.",
                steps = {
                    { t = "Sonya's Darkened Glaive", item = 269027, zone = "Mount Hyjal", x = 68.9, y = 62.5, stop = "barrow",
                        note = "Enter Barrow Deeps. One raider needs the Brooch of the Wardens to open the prison. Kill Sonya Darkhallow in the Shadow Expanse and loot the glaive if it drops." },
                    { t = "Show Maerion the glaive", zone = "Mount Hyjal", x = 63.3, y = 25.9, stop = "maerion", npc = "Maerion Thaelemaches",
                        note = "Equip the glaive before speaking to Maerion. Ask him about the blade." },
                    { t = "Have Lydros inspect the blade", q = 97269, named = true, zone = "Feralas", x = 62.9, y = 24.9,
                        note = "Enter Dire Maul North and find Lorekeeper Lydros in the library. Let him examine the glaive and take his next quest before you leave." },
                    { t = "Return to Maerion", q = 96769, named = true, zone = "Mount Hyjal", x = 63.3, y = 25.9, stop = "maerion", npc = "Maerion Thaelemaches",
                        note = "Tell Maerion what Lydros discovered." },
                    { t = "Learn how to restore the blade", q = 97272, named = true, zone = "Mount Hyjal", x = 63.3, y = 25.9, stop = "maerion", npc = "Maerion Thaelemaches",
                        note = "Finish the conversation. Before you leave, accept the quest to defeat Umbrinoth." },
                    { t = "Empower the glaive", q = 97273, named = true, zone = "Mount Hyjal", x = 68.9, y = 62.5, stop = "barrow",
                        note = "Kill Sonya in Barrow Deeps. Resurrect her and speak to her to open the way. Keep the glaive equipped and charge it on the summoned demons before killing Umbrinoth." },
                },
            },
        } },
        { title = "Bags", guides = {
            {
                chain = true, key = "hyjalsatchel", name = "Hyjal Postal Satchel", item = 260307, level = 56,
                note = "18-slot bag. The Hyjal Postal Clasp increases running and swimming speed by 5%.", extras = { 260308 }, also = "You also get",
                steps = {
                    { q = 93197, t = "Mending Communications", npc = "Sebelia", zone = "Mount Hyjal", x = 70.8, y = 51.4,
                        note = "In the inn at the Summit of Eternity. Take her parcel to Innkeeper Vizzie in Everlook (61.3, 38.9). The first way into Hyjal leads south from Everlook through Darkwhisper Gorge." },
                    { q = 93406, t = "Unfrozen Deliveries", zone = "Winterspring", x = 66.9, y = 43.7, need = { { 258323, 4 } },
                        note = "Ice Thistle Yetis carry the lost mail, here and in the hills north of Everlook (58.0, 33.2). Bring it to Vizzie." },
                    { q = 93269, t = "Top of the Post", npc = "Sebelia", zone = "Mount Hyjal", x = 70.8, y = 51.4, note = "Bring her the parcel from Vizzie." },
                },
            },
            {
                chain = true, key = "redbag", name = "Red Bag", item = 226697, level = 55, note = "Unique 16-slot bag. Reduces your effective stealth level by 2 while equipped.",
                steps = {
                    { quest = "Beach Bot", alt = { 84135 }, t = "Beach Bot", zone = "Tanaris", x = 59.2, y = 91.5, note = "Click the half-buried mech on the south coast twice to get the swimming accelerant." },
                    { quest = "Mechanical Romance", alt = { 84137 }, t = "Mechanical Romance", zone = "Tanaris", x = 59.2, y = 91.5,
                        note = "Click the mech again and drink the accelerant. Swim due south through the fatigue zone to Sebastian Jurgens on an unmarked island." },
                    { quest = "Frosty Favors", alt = { 84138 }, t = "Frosty Favors", npc = "Nami", zone = "Winterspring", x = 61.2, y = 37.0, note = "Speak to Nami in Everlook." },
                    { quest = "Red Bag Blues", alt = { 84146 }, t = "Red Bag Blues", item = 226697, zone = "Burning Steppes", x = 53.0, y = 24.8, note = "Start the climb at 59, 29. Pick up the Red Bag at the camp." },
                    { quest = "Poacher's Den", alt = { 84211 }, t = "Poacher's Den", optional = true, zone = "Burning Steppes", x = 53.0, y = 24.8, note = "Kill the bootleggers and smugglers at the camp, pick up the two parts and bring them to Nami." },
                    { quest = "Bookin' it Back", alt = { 84212 }, t = "Bookin' it Back", optional = true, zone = "Tanaris", note = "Take the book to Sebastian on his island." },
                    { q = 84213, t = "Rift Away", optional = true, note = "His teleporter sends you to Westfall (Alliance) or Tirisfal Glades (Horde)." },
                    { t = "Harvest Golem V000-A", optional = true, note = "Bring a healer for this three-phase fight. Sebastian summons the elite golem. Loot the Mech Arm for Sun Shades and a toy." },
                },
            },
        } },
        { title = "Camp", guides = {
            {
                chain = true, key = "sleepingbag", name = "Cozy Sleeping Bag", item = 211527, level = 14, have = { 79976 }, note = "A hidden quest chain across both continents, started from a note in a burned cart. No dungeon needed.",
                extras = { 2459, 3388, 1652, 4471, 5432, 20709 },
                sides = {
                    Alliance = chain({
                        { t = "...and that note you found", zone = "Westfall", x = 37.4, y = 50.7, note = "Alexston Farmstead. Click the charred remains in the cart wreckage to start the chain." },
                        { t = "The burned tower", alt = { 79008 }, zone = "The Barrens", x = 46.4, y = 73.9, note = "Hand in the note south of Camp Taurajo. If Stepping Stones is missing, check the Nailed Plank beside the remains." },
                    }, {}, bagRest),
                    Horde = chain({
                        { t = "The burned tower", zone = "The Barrens", x = 46.4, y = 73.9, note = "South of Camp Taurajo. Start the chain here." },
                        { t = "...and that note you found", alt = { 79007 }, zone = "Westfall", x = 37.4, y = 50.7, note = "Hand in the note at Alexston Farmstead. If Stepping Stones is missing, check the Nailed Plank beside the remains." },
                    }, {}, bagRest),
                },
            },
            {
                chain = true, key = "scarletbanner", name = "Scarlet Banner", item = 278030, note = "A banner for your campfire, with no effect on your stats. The four echoes lie in graves; you need all of them before you go to the Library.",
                steps = {
                    { t = "Arathi Echo", item = 215427, par = 1, zone = "Arathi Highlands", x = 62.2, y = 54.5, note = "The grave behind the barn at Go'shek Farm." },
                    { t = "Theramore Echo", item = 215428, par = 1, zone = "Dustwallow Marsh", x = 63.7, y = 42.4, note = "The cemetery across the bridge from Theramore." },
                    { t = "Swamp Echo", item = 215425, par = 1, zone = "Swamp of Sorrows", x = 16.8, y = 53.8, note = "The grave by the tree at Splinterspear Junction." },
                    { t = "Graveyard Echo", item = 215426, par = 1, zone = "Tirisfal Glades", x = 84.8, y = 30.8, note = "Scarlet Monastery, Graveyard: a grave beside the mausoleum." },
                    { t = "Scarlet Banner", item = 278030, zone = "Tirisfal Glades", x = 84.8, y = 30.8, note = echoes },
                },
            },
        } },
        { title = "Toys and pets", guides = {
            {
                chain = true, key = "alcaztoy", name = "Alcaz Operative Insignia", item = 279471, level = 48, note = "A toy that disguises you as one of the Defias from Alcaz Island for ten minutes.",
                steps = {
                    { q = 96335, t = "The Man in the Iron Chains", npc = "Mason Connery", zone = "Dustwallow Marsh", x = 75.5, y = 13.7, need = { { 274029 } },
                        note = "Leave The Questioner alive. Defeat Blazeroar, take Mason's quest, then go back and kill The Questioner for the key. If Mason has left his cell, hand it in at the prison entrance." },
                    { q = 96337, t = "More Valuable Than Gold", zone = "Westfall", x = 43.4, y = 67.8, note = "The inn in Moonbrook, upstairs: click the loose floorboard in the middle room for the Document Box. Do not sell the box." },
                    { q = { Alliance = 96377, Horde = 96376 }, alt = { 96379 }, t = "State Secrets", npc = { Alliance = "Renzik \"The Shiv\"", Horde = "Nazgrel" }, zone = { Alliance = "Stormwind City", Horde = "Orgrimmar" },
                        x = { Alliance = 78.4, Horde = 32.3 }, y = { Alliance = 71.0, Horde = 35.8 }, note = "Or Rix Xizzix in Booty Bay. You get one Fractured Insignia." },
                    { t = "Fractured Insignia", collect = true, need = { { 279450, 6 } }, note = "Combine six into the toy. The rest come from your other characters or the auction house." },
                },
            },
            {
                chain = true, key = "secretpets", name = "Secret Pets", face = 11026, note = "Pets you get with an emote or a trick.",
                sides = {
                    Alliance = {
                        { t = "Musical Gustjumper", par = 1, zone = "Zephras Isle", x = 51.5, y = 72.3, note = "On the fallen log above the waterfall north-west of Valanaar, target a frog on the rock and /sing. Then click the frog that jumps onto the log." },
                        { t = "Prairie Chicken", par = 1, zone = "Westfall", x = 56.0, y = 31.2, note = "Buy Special Chicken Feed from Farmer Saldean. Target a chicken on his farm and /chicken until it has a quest for you, /cheer it, hand over the feed and pick up the egg." },
                        { t = "Baby Crocolisk", par = 1, zone = "Stormwind City", x = 71.1, y = 48.8, note = "The Sewer Beast swims through the canals of Stormwind. It is level 50: bring a group." },
                    },
                    Horde = {
                        { t = "Musical Gustjumper", par = 1, zone = "Zephras Isle", x = 51.5, y = 72.3, note = "On the fallen log above the waterfall north-west of Valanaar, target a frog on the rock and /sing. Then click the frog that jumps onto the log." },
                        { t = "Excitable Slime", par = 1, zone = "Undercity", x = 55.4, y = 64.1, note = "Buy Nutritious Slime Sludge from Boyle. Stand on dry ground by the canal near the Apothecarium, target the slime and /dance until it has a quest for you. Hand in one sludge." },
                    },
                },
            },
        } },
        { title = "Boss", guides = {
            {
                chain = true, key = "lyn", name = "Lyn the Ignored", face = 273053, level = 28, note = "A hidden boss in the City of Dalaran.", extras = { 273053, 273054, 273055 }, also = "Drops",
                steps = {
                    { t = "Black Tome", item = 276561, zone = "Silverpine Forest", x = 44.9, y = 67.6, note = "Shadowfang Keep. It lies on the table behind Archmage Arugal." },
                    { t = "Tome of Dalaran", item = 275989, zone = "Silverpine Forest", x = 63.4, y = 64.3, note = "Ambermill. Use the Black Tome at the leyline focus next to Archmage Ataeric." },
                    { t = "Lyn the Ignored", named = true, zone = "Alterac Mountains", x = 8.5, y = 59.3, note = "City of Dalaran. In the Underbelly behind Atrexis, use the tome on the rune in the small room over the water." },
                },
            },
        } },
    },
}

FDJ.Guides = {}
for _, group in ipairs(FDJ.GuideTabs.secrets) do
    for _, g in ipairs(group.guides) do FDJ.Guides[#FDJ.Guides + 1] = g end
end

FDJ.GoldFarms = {
    { class = "DRUID", title = "Gahz'rilla", zone = "Zul'Farrak", dungeon = "zulfarrak", level = 60, rate = "68", basis = "Estimate", icon = "Spell_Nature_StarFall",
      prep = "Balance. Bring the Mallet of Zul'Farrak.",
      route = { "Work through the bosses to the pool. Leave enough mana for the last fight.", "Ring the gong, kill Gahz'rilla and sell the boss drops to a vendor." },
      note = "28g 33s in 25 minutes, including 23g 60s from vendors. The run used a shortcut.",
      by = "Bulwark", date = "2026-12-29", video = "4SjrMPdpe7c", at = 17 },
    { class = "HUNTER", title = "Gordok Tribute", zone = "Dire Maul North", dungeon = "dm_north", level = 60, rate = "55–90", basis = "Reported", icon = "Ability_Hunter_FeignDeath",
      prep = "Crescent Key, Engineering 200, Large Seaforium Charge, Iron Grenade and a Lesser Invisibility Potion.",
      route = { "Keep the guards alive for the tribute. Pick up the Courtyard Key and blast the inner door.", "Feign Death past Kromcrush. Put your pet on Cho'Rush, kill King Gordok and collect the tribute." },
      note = "Allow for explosives, potions and failed runs. The chest varies.",
      by = "Arwoht", date = "2026-12-08", video = "sletPgcaZv0", at = 86, source = "Razmosis", sourceDate = "2026-11-28", proof = "eEYCQNCeqB8" },
    { class = "HUNTER", title = "Azshara satyrs", zone = "Azshara", level = 60, rate = "45–60", basis = "Estimate", icon = "Ability_Hunter_BeastCall",
      prep = "Skinning and a pet that can hold threat.",
      route = { "Send your pet into the satyr camps. Loot the Felcloth and Runecloth.", "Skin nearby beasts while the satyrs respawn. Sell the cloth and leather at auction." },
      note = "Busy camps cut into your earnings. Demonic Runes bind on pickup.", items = { 14256, 14047, 4304 },
      by = "Azeroth Autopsy", date = "2026-12-10", video = "7gAGzVc_cug", at = 7 },
    { class = "MAGE", title = "Whip Lashers", zone = "Dire Maul East", dungeon = "dm_east", level = 60, rate = "54–78", basis = "Estimate", icon = "Spell_Nature_StrangleVines",
      prep = "Frost with area damage and Herbalism.",
      route = { "Drop into the Conservatory. Pull one pack of Whip Lashers at a time and avoid the elites.", "Pick Dreamfoil and Gromsblood between packs. Sell the herbs at auction and vendor the rest." },
      note = "Includes herb sales on a US PvP realm. Check your prices before counting on the upper end.", items = { 13463, 8846 },
      by = "Broog", date = "2026-12-09", video = "XoTo042jifU", at = 105, source = "Azeroth Autopsy", sourceDate = "2026-12-29", proof = "oni_V8D-EZg" },
    { class = "MAGE", title = "Fire elementals", zone = "Un'Goro Crater", level = 60, rate = "27–41", basis = "Estimate", icon = "Spell_Fire_Fire",
      prep = "Frost. The elementals are immune to Fire.",
      route = { "Circle Fire Plume Ridge and kill fire elementals with Frost spells.", "Loot Elemental Fire for the auction house. Move around the ridge as the packs respawn." },
      note = "The estimate assumes 6 to 9 Elemental Fire an hour at 3g 40s each.", items = { 7068, 7077, 7078 },
      by = "Boophie", date = "2026-12-13", video = "FXHAbbIipGw", source = "Azeroth Autopsy", sourceDate = "2026-12-29", proof = "oni_V8D-EZg" },
    { class = "PALADIN", title = "Zul'Farrak bosses", zone = "Zul'Farrak", dungeon = "zulfarrak", level = 60, rate = "56", basis = "Timed run", icon = "Spell_Holy_HolyProtection",
      prep = "Protection. Bring the Mallet of Zul'Farrak.",
      route = { "Clear the bosses on the way to the pool. Gather packs you can hold in Consecration.", "Kill Velratha, ring the gong and finish with Gahz'rilla. Sell the boss loot to a vendor." },
      note = "The timed hour included a shortcut to Chief Ukorz. Allow longer on the ordinary route.",
      by = "CaptnCanes", date = "2026-12-12", video = "j-CpKRMp-Sk" },
    { class = "PALADIN", title = "Herod", zone = "Scarlet Monastery Armory", dungeon = "sm_armory", level = 60, rate = "50–60", basis = "Estimate", icon = "Spell_Holy_SealOfMight",
      prep = "Protection. Death Grips or a Steel Weapon Chain help against disarms.",
      route = { "Gather the Armory packs in stages. Use Consecration once they are together.", "Kill Herod, loot the room and sell the drops before your bags fill up." },
      note = "11g 17s in just over ten minutes. Five similar runs would pay about 56g.",
      by = "Whiter", date = "2026-12-21", video = "tHe9fX4SBOc", at = 51 },
    { class = "PRIEST", title = "Dire Maul tomes", zone = "Dire Maul East", dungeon = "dm_east", level = 60, rate = "70–90", basis = "Reported", icon = "Spell_Shadow_Possession",
      prep = "Shadow with Mind Vision.",
      route = { "Scout for books with Mind Vision. Kill Pimgib before Lethtendris.", "Kite Hydrospawn around a pillar by the pool. Break line of sight when Zevrim casts Sacrifice." },
      note = "Rare books drive the higher figures. Runs without them can be closer to 60g an hour.",
      by = "TempOH", date = "2026-12-08", sourceDate = "2026-12-24", video = "aCdunKp3fp8", source = "Forever Stacks", url = "https://foreverstacks.com/classes/priest/" },
    { class = "ROGUE", title = "Black Vault", zone = "Blackrock Depths", dungeon = "brd", level = 60, rate = "60", basis = "Reported", icon = "INV_Misc_Key_13",
      prep = "Pick Pocket and a build that can kill Warder Stilgiss.",
      route = { "Stealth towards the Black Vault. Pick pockets on the way and save your escape cooldowns.", "Fight Warder Stilgiss at the vault. Neither Sap nor Blind works on him." },
      note = "The route includes combat. Pickpocketing alone earns less.",
      by = "mulltiy", date = "2026-12-24", video = "D7t5iQ_j93c" },
    { class = "SHAMAN", title = "Black dragonkin", zone = "Burning Steppes", level = 60, rate = "45", basis = "Reported", icon = "INV_Misc_MonsterScales_07",
      prep = "Enhancement with Skinning.",
      route = { "Start near Morgan's Vigil at 89, 57. Pull one elite dragonkin at a time.", "Alternate between the two camps and skin the drakes and broodlings. Auction the scales and leather." },
      note = "Black Dragonscale prices and competition make the biggest difference.", items = { 15416, 8170 },
      by = "NickTew", date = "2026-12-02", video = "8FO9MYPx4vg", at = 133 },
    { class = "SHAMAN", title = "Toxic Horrors", zone = "Felwood", level = 60, rate = "40–70", basis = "Reported", icon = "Spell_Nature_Acid_01",
      prep = "A ranged pull helps separate the elementals.",
      route = { "Start at the lake in Irontree Woods at 49, 24. Follow the shore and kill Toxic Horrors.", "Sell Essence of Water at auction. Change farms if other players are clearing the lake." },
      note = "The upper end depends on drops and a quiet lake.", items = { 7080 },
      by = "NickTew", date = "2026-12-02", video = "8FO9MYPx4vg", at = 323 },
    { class = "WARLOCK", title = "Princess runs", zone = "Maraudon", dungeon = "maraudon", level = 60, rate = "40–54", basis = "Estimate", icon = "Spell_Shadow_CurseOfSargeras",
      prep = "Scepter of Celebras and Minor Speed on boots.",
      route = { "Take the portal to the falls and kill Tinkerer Gizlock.", "Keep moving as your curses wear down Princess Theradras. Finish with Rotgrip and vendor the drops." },
      note = "Most of the gold comes from selling boss loot to a vendor.",
      by = "Azeroth Autopsy", date = "2026-12-29", video = "UfNoqBaBhFo" },
    { class = "WARLOCK", title = "Jadefire satyrs", zone = "Felwood", level = 60, rate = "21–31", basis = "Estimate", icon = "Spell_Shadow_Requiem",
      prep = "Siphon Life, Life Tap and Herbalism 300.",
      route = { "Keep Siphon Life on several satyrs and use Life Tap between pulls.", "Pick Gromsblood as you move between camps. Auction it with the Felcloth and Runecloth." },
      note = "Includes herbs and cloth at US PvP prices. Keep Demonic Runes for yourself.", items = { 14256, 14047, 8846 },
      by = "Azeroth Autopsy", date = "2026-12-29", video = "UfNoqBaBhFo" },
    { class = "WARRIOR", title = "Maraudon bosses", zone = "Maraudon", dungeon = "maraudon", level = 60, rate = "60", basis = "Reported", icon = "Ability_Warrior_ShieldWall",
      prep = "Protection with the Scepter of Celebras.",
      route = { "Take the shortcut to the falls. Kill Tinkerer Gizlock, then Landslide.", "Head to Princess Theradras and finish with Rotgrip. Sell the boss drops to a vendor." },
      note = "Allow time to get out, repair and empty your bags.",
      by = "GNOAT", date = "2026-12-02", video = "2MgbkS3BX70", at = 127 },
    { title = "Hyjal turtles", zone = "Mount Hyjal", level = 58, rate = "40–65", basis = "Estimate", icon = "INV_Misc_LeatherScrap_02",
      prep = "Skinning 290 or higher.",
      route = { "Circle the lake in the Cradle of Tranquility at 34, 43.", "Kill and skin the turtles. Sell Fel Leather, Fel Hide and Rugged Leather at auction." },
      note = "The sample came to 55g an hour. Fel Leather and Fel Hide prices vary by realm.", items = { 248825, 248824, 8170 },
      by = "Boophie", date = "2026-12-29", video = "ak0G9ZTVYEA", at = 18 },
}
