local _, Addon = ...

-- shown once, a short while after logging in on a new version
Addon.WhatsNew = {
    ["4.1.44"] = {
        "After the last boss, check for unfinished quests and hand-ins.",
        "Re-enter a dungeon after a reset to see your entries for the last hour.",
        "Find 15 farming routes with videos in Guides > Gold.",
    },
    ["4.1.43"] = {
        "Gear scores now wait for equipment to load when you hover over a player.",
        "BiS Manager has 20 new WoWSims templates across eight specs.",
        "Ready checks show who declined, who is offline and who hasn’t answered.",
        "In Raid Note, use Insert to add stops and markers from a saved raid route.",
    },
    ["4.1.42"] = {
        "Play several rounds of Group Deathroll or High Low without inviting everyone again.",
        "Set a round limit or leave Rounds blank to keep playing.",
        "Open the leaderboard to see who owes whom and how much.",
        "Deathroll keeps the new animations and brings back the original table.",
    },
    ["4.1.41"] = {
        "Type /fc poker to play Texas Hold'em with up to five friends or practise against bots",
        "Gold buy-ins are optional. If everyone agrees, each loser trades the winner their buy-in.",
        "Ask guild sends a chat invitation with a command to join. No pop-up.",
        "Hover over a player in a ready check to see their food, flasks and elixirs",
    },
    ["4.1.40"] = {
        "Ready checks show who hasn’t replied and who needs food, buffs or repairs",
        "Type /fc challenges to answer game challenges, even if you closed the popup",
        "Icebound has three shorter stages and one brake per stage. Your streak carries over.",
        "Search dungeon maps by name, zone or abbreviation",
        "BiS Manager shows which bosses drop your tier tokens",
        "Compatible raid packs can now show shorter timer names and countdowns above warnings",
    },
    ["4.1.39"] = {
        "The Barrow Deeps timer now stops when you defeat Umbrinoth",
    },
    ["4.1.38"] = {
        "This update resets speedrun records and the guild dungeon leaderboard once. Your settings and boss order are preserved.",
        "Set target pull and kill times for Barrow Deeps and Mount Hyjal in Speedrun Timer > Comparison",
        "Find all 22 bosses on the Barrow Deeps and Mount Hyjal maps",
        "Choose Full scan for live auctions or Import prices for Auctionator’s saved prices",
        "Preview the Might of Stormwind and Onyxia countdowns with /fc worldbuffs",
    },
    ["4.1.37"] = {
        "When the Onyxia announcement starts, a bar counts down to Rallying Cry of the Dragonslayer",
        "The Dungeon Journal now shows just the current pre-quest and where to pick it up",
    },
    ["4.1.36"] = {
        "Duck high shots, jump over low shots and throw jabs in Class Brawl",
        "Practise against the computer without affecting your record",
        "Game challenges now appear in chat during combat",
        "The speedrun timer keeps running when you die and run back",
        "Find updated gear and enchants in BiS Manager > Templates",
        "Codex and the Dungeon Journal sort boss armor from helm to boots",
    },
    ["4.1.35"] = {
        "Track Onyxia attunement, dungeon keys and secrets in Guides",
        "See boss abilities and loot together in the Dungeon Journal",
        "Filter My Recipes by profit or materials you already have",
        "Run guild scans from Professions > Guild",
        "Check each character’s crafting cooldowns in Trackers > Characters",
        "Class Brawl now has cooldowns for each move",
    },
    ["4.1.34"] = {
        "Class Brawl: fight a friend or the computer with your class",
        "Raid Note shows your raid leader's note, with timers and phases",
        "World markers, timers and ready check on the raid button",
        "See the characters and cooldowns of your second WoW account",
        "War Table, Light and Shadow and Four Totems are now one game",
        "Search everything at once in the redesigned Codex",
    },
    ["4.1.33"] = {
        "Spectators can place side bets on a Deathroll",
        "Switch between items and abilities in the Dungeon Journal Overview",
        "Boss loot no longer lists random low-chance recipes",
    },
    ["4.1.32"] = {
        "Deathroll has a new arena with both characters face to face",
        "Play Group Deathroll or High Low with 2–40 players",
        "Dungeon Journal has a new Overview of each boss and their loot",
        "Fixed auto-spend missing talent points on level-up",
        "Share your game results to guild chat from the title bar",
    },
    ["4.1.31"] = {
        "Updated dungeon and raid loot and raid drop rates",
        "Filter dungeon gear by boss or wing in BiS Manager",
        "Six new Phase 1 sets and updated Hunter and Warrior weights",
        "Auto-spend on level-up now works with extra talent points",
        "Use the tick to dismiss a completed speedrun",
    },
    ["4.1.30"] = {
        "Explore Mount Hyjal and Barrow Deeps on seven new maps",
        "Draw and share raid routes across floors",
        "Follow the floor markers in Barrow Deeps",
        "The classic version of Goblin Minefield is back",
    },
    ["4.1.29"] = {
        "Use /fc alts to check rested XP, gold and profession cooldowns",
        "Browse past loot by raid and date in Raid Management",
        "Imported raid setups now open in the Groups editor",
        "Choose cooldown alerts for each recipe and character",
        "The talent planner shows the correct points in each tree",
    },
    ["4.1.28"] = {
        "Try two new daily puzzles, Icebound and Starglass",
        "Play Ember Pool against a friend or the computer",
        "Skill Check adds three challenges and targeted practice",
        "Updated dungeon and raid loot, boss abilities and recipe sources",
    },
    ["4.1.27"] = {
        "Import and review settings for a single raid pack",
        "Raid Packs now shows raid icons and versions on one line",
        "TTS Sound now controls FojjiCore voice alerts",
        "See your time difference beside the Speedrun Timer clock",
    },
    ["4.1.26"] = {
        "Browse Codex loot in Compact, Icons or List view",
        "Updated boss drops in Barrow Deeps and Mount Hyjal",
        "The Speedrun Timer now appears in Forever raids",
        "Track your pace with a colour-coded clock",
    },
    ["4.1.25"] = {
        "Turn auto-spend on or off beside the talent Planner",
        "Professions shows materials, sale proceeds and profit",
        "Updated raid loot and Tier 1 sources in BiS Manager",
        "Spectate Deathrolls and share results in guild chat",
    },
    ["4.1.24"] = {
        "On Forever, voice alerts briefly turn on Dialogue if it's off",
        "Your Dialogue volume stays the same, even at zero",
    },
    ["4.1.23"] = {
        "Resetting talents at a trainer leaves your points unspent",
        "Active plans now spend one point when you level up",
        "BiS Manager uses less memory when browsing gear",
        "Professions keeps known recipes while the list loads",
    },
    ["4.1.22"] = {
        "Pin favourite pages or hide the sidebar for more room",
        "Professions shows costs, missing materials and profit for a batch",
        "Click the totals in BiS Manager to jump to matching gear slots",
        "Party games now confirm invites when both players have updated",
    },
    ["4.1.21"] = {
        "Templates are now grouped by Pre-Raid BiS and Phase 1 BiS",
        "+30 Spell Power is now available for Phase 1 weapons",
        "Dust to Dust now appears as the source for four enchant formulas",
    },
    ["4.1.20"] = {
        "BiS Manager now has Tier 1 templates for every class",
        "Updated raid gear, enchants and WoWSims stat weights",
        "Barrow Deeps now includes Umbrinoth and his abilities",
        "The journal shows how to get Taldramir, the legendary staff",
    },
    ["4.1.19"] = {
        "Sharper borders and softer text shadows across FojjiCore",
        "Dropdowns have clearer headings and selection ticks",
        "Profession levelling costs now separate materials, training and recipes",
        "Codex searches reuse item names and boss loot updates less often",
    },
    ["4.1.18"] = {
        "Codex and the Dungeon Journal now show 28 more Mount Hyjal drops",
        "BiS Manager has Phase 1 raid plans for selected specs and guide enchants for all 28 specs",
        "Leylines and Convergences has a larger map and a zone picker grouped by continent",
        "Raid packs can now offer Raid Leader and Raid Assist in their load settings",
    },
    ["4.1.17"] = {
        "Exploration has a separate Settings tab for pins and arrows, leaving more room for routes",
        "Opening another route now stops drawing. Deleting a route keeps your other waypoints",
        "Codex shows a dash when a drop chance is unknown",
        "Longer game names and descriptions now wrap in smaller windows",
    },
    ["4.1.16"] = {
        "Raid Packs: a Show who it targets switch on abilities that name the player a boss is casting on",
        "Raid Packs: the eye button shows that name line too",
        "Raid Packs: the raid pack icons all share one square frame",
    },
    ["4.1.15"] = {
        "A smaller download: the addon is about 25 MB lighter",
        "Raid Packs: a Text, no countdown choice for pre-warnings, for packs that offer it",
    },
    ["4.1.14"] = {
        "Position maps: save plans per boss, resize and recolour anything, world markers, smoother lines",
        "Position maps: each tool has its own options, and text is far easier to add and edit",
        "Raid Packs: TTS Sound moved to Pack settings, and Aura sounds have their own switch and volume",
        "Professions: the Sell button at merchants no longer covers the Buyback tab, and is off by default",
    },
    ["4.1.13"] = {
        "Raid Packs: aura sounds set to TTS now pick from a list of recorded voice lines, so they always play in a fight",
        "Raid Packs: Preview on an aura sound plays exactly what the fight will play",
    },
    ["4.1.12"] = {
        "Raid Packs: timed sounds, so an ability can play several voice lines or sounds, such as a 3, 2, 1 countdown",
        "Raid Packs: a Duration setting for how long an ability's display stays",
        "Raid Packs: Custom icon for the Text look and the Boss timer",
    },
    ["4.1.11"] = {
        "Raid Packs: an Opacity slider for an ability's display, pre-warning and timer. It shows with the newest raid packs",
    },
    ["4.1.10"] = {
        "Raid Packs: the demo plays outside the raid again",
        "Raid Packs: an ability can be limited to Feral Bear or Feral Cat",
        "Raids: more loot for Elder Minderel and Council of Thorns, and fresher drop chances",
    },
    ["4.1.9"] = {
        "Raid Tools: Position maps are open, with room pictures for Mount Hyjal, Barrow Deeps and Onyxia",
        "Position maps: class icon pins you drag from the player list, new icons and a marker picker",
        "Position maps: shared plans arrive far quicker, and work without the raid packs",
        "Codex: raids and dungeons open on All bosses, and raids show every boss's loot as icons",
    },
    ["4.1.8"] = {
        "Dungeon Journal: new maps for Ruins of Lordaeron and Hall of Thanes, drawn by Santiago Reyes",
        "Raid Packs: the eye button shows pre-warnings and alerts at their real length, on repeat",
        "Raid Packs: Pack default shows the pack's real text colour, on the swatch and in the preview",
        "Raid Packs: pre-warnings have their own text and circle colours, apart from the Display tab",
    },
    ["4.1.7"] = {
        "Raids: far more loot for Barrow Deeps and Mount Hyjal, with drop chances and trash drops",
        "Alchemy recipes use the new, lower herb costs",
        "Raid Packs opens on Hyjal Summit with All bosses selected",
        "Raid Packs: the eye button shows a cast bar at its real cast time, and cast bars can have their own colour",
    },
    ["4.1.6"] = {
        "Main buttons are solid in your accent colour, with text that stays easy to read",
        "Vendors: the Sell button shows the price apart and sits under the vendor window",
        "BiS Manager: healing enchants show their whole healing figure, such as +24 Healing",
        "Sparkle on quest loot is off unless you switch it on",
    },
    ["4.1.5"] = {
        "Raids: Onyxia's Lair, Barrow Deeps and Mount Hyjal are marked on the world map",
        "Codex: Raids and Raid tier sets show the WoW Forever raids only",
        "Codex: raid tier pieces say which boss drops their token",
        "Aura Sounds: each debuff plays a sound or a spoken word, and the Say line is gone",
        "Type \"Debuff\" and the voice says it properly",
    },
    ["4.1.4"] = {
        "Barrow Deeps: five bosses now have loot, abilities and portraits",
        "Codex: the 18 new six-piece raid sets are under Item sets, Raid tier sets",
        "Raid loot lists epics first",
        "Raid leaders get a prompt in Onyxia's Lair to ask the raid for Drakefire Amulets",
    },
    ["4.1.3"] = {
        "Dungeon Journal and Codex: loot, abilities and portraits for Mount Hyjal and Onyxia's Lair",
        "Aura Sounds: a debuff with a sound can also have a spoken line, on the Say line under it",
    },
    ["4.1.2"] = {
        "Raid Packs: the window opens much faster with a large pack",
        "Aura Sounds: a debuff with several spell IDs is one row, for packs that group them",
    },
    ["4.1.1"] = {
        "Dungeon Journal: new Raids tab with Onyxia's Lair, Barrow Deeps and Mount Hyjal",
        "Codex: Raids now has Forever Raids and Legacy Raids",
        "Professions: the shopping list export only asks for what you still need",
        "Professions: Crystal Infused Bandage is gone from First Aid",
    },
    ["4.1.0"] = {
        "Raids: the Dungeon Journal's sharing is silent while you are in a raid group",
        "Sharing now needs 4.1.0 or newer on both sides",
        "Edit Positions: gridlines while you edit class or raid anchors",
        "Aura Scale: Edit class positions lets you drag your class anchors",
        "Raid Packs: Edit Positions has a Limit control",
        "Raid Packs: abilities can show on a Large bar, Bar or Small bar",
    },
    ["4.0.96"] = {
        "Edit Positions: gridlines while you edit class or raid anchors",
    },
    ["4.0.95"] = {
        "Aura Scale: Edit class positions lets you drag your class anchors",
        "Raid Packs: Edit Positions has a Limit control",
        "Raid Packs: abilities can show on a Large bar, Bar or Small bar",
    },
    ["4.0.94"] = {
        "Raid Packs: new page for Fojji's raid packs (needs ForeverAuras and a Fojji raid pack)",
        "Raid Packs: choose what shows and sounds for each boss ability, with a live preview",
        "Raid Packs: Edit Positions to place every kind of display",
        "Raid Data: new Roster page",
        "Codex: Tier 0.5 summoned bosses with their drop chances",
        "Speedrun: boss order fixed in Drowned City, Zul'Farrak and Maraudon",
        "Speedrun: the timer stays off in the new raids",
        "Levelling: Campfires and Gold per hour no longer show at level 60 unless you turn them on",
        "Levelling: Campfires set to While levelling and Gold per hour set to Never for everyone, once",
        "Sharper icons, and the window can't be made too small for a page",
    },
    ["4.0.93"] = {
        "Dungeon Journal: removed a Krol'dok quest that isn't in the game",
    },
    ["4.0.92"] = {
        "Dungeon Journal: Krol'dok Stronghold map shows all bosses",
        "Speedrun: every dungeon boss has a picture",
        "Speedrun: Krol'dok kills of Ashka and Mugg count properly",
        "Speedrun: long boss names no longer cut off",
        "Talents: talent tooltips show straight away",
    },
    ["4.0.91"] = {
        "Speedrun: timer no longer resets after wipes",
        "Speedrun: best times and guild leaderboard cleared for a fresh start",
        "Speedrun: resets follow the dungeon properly, tracker shows 12 bosses",
        "Less memory and less lag after fights",
        "Codex: lots of new and updated vendor data",
        "Map: pins sit under party members",
        "Skill Check: harder Count and five new games",
        "Four Totems: 60 second turns",
        "Krillion: more questions and readable answers",
        "Spell Ranks: trainer levels and costs corrected",
        "Spell Ranks: spells like Cone of Cold show as trainable again",
        "Dungeon Journal: quest levels match QuestieDB",
        "BiS Manager: drop alert now works for plan items",
        "Professions: old cooldowns from dropped professions cleared",
        "Saved data and the map use less memory and time",
    },
    ["4.0.90"] = {
        "Professions: Dedicated Study shown with your cooldowns",
        "Professions: cooldowns show the materials you're missing",
        "Professions: cooldown reminders fixed on login",
        "Professions: uses less memory",
    },
    ["4.0.89"] = {
        "Tweaks: new Graphics page",
        "Tweaks: settings pages look better",
        "Professions: new Bags tab with sell or keep advice",
        "Professions: sell button at merchants",
        "Professions: book and quest rank-ups shown in the guide",
        "Professions: levelling and recipe screens improved",
        "BiS Manager: enchants added",
        "BiS Manager: stat weights and loot updated",
        "BiS Manager: Templates button moved to the right",
        "Menus look better everywhere",
        "Professions: faster and tidier",
        "Talent templates: tooltips no longer flicker",
        "Professions: cooldown reminders on every login",
    },
    ["4.0.88"] = {
        "Gold per hour: uses less when folded",
        "Dungeon Journal: party quest sharing uses less",
        "Spell Ranks: Sniper Shot shows as a talent",
    },
    ["4.0.87"] = {
        "BiS Manager: pre-raid lists updated",
    },
    ["4.0.86"] = {
        "Dungeon Journal: Krol'dok Stronghold quest chains added",
        "Dungeon Journal: repeatable quests added",
        "Professions: learnt recipes still show where they come from",
    },
    ["4.0.85"] = {
        "Draw Aggro game improved",
        "Professions: better trainer info",
        "Stormwind Run: better ramps",
    },
    ["4.0.84"] = {
        "Tooltips: green and blue weapons and armor show what they're worth disenchanted, from the auction prices of the dust, essence and shards",
        "Search: clicking a result takes you to the setting and lights it up",
    },
    ["4.0.83"] = {
        "Professions: trainers for every profession now match Forever, rank by rank",
        "Professions: Expert First Aid, Cooking and Fishing show the book and who sells it; Artisan shows who gives the quest",
        "Professions: Expert Enchanting points to Kitta Firewind, Vanessa Sellers, Melanie Sable and Hgarth",
        "Professions: Pattern: Runecloth Cuffs shows where to get it",
        "BiS Manager and Codex: Rogues can use one-handed axes",
    },
    ["4.0.82"] = {
        "Tweaks: item comparison is back to the game's own setting, so the Equipped tooltips show again. To hide them until you hold Shift, choose Hold Shift under Tweaks > Tooltips > Item Comparison",
        "Exploration: Blood of Heroes spawns on the world map (off by default, turn on under Routes & Pins)",
        "Professions: recipes that can't be learnt on Forever are gone from the lists",
    },
    ["4.0.81"] = {
        "Draw Aggro: the drawing comes through much faster in big groups",
    },
    ["4.0.80"] = {
        "Professions: each rank shows the trainers who really teach it, like Darnassus for Expert Alchemy and Feralas for Artisan",
        "Professions: the step tells you when to buy the recipe, and when to train the next rank",
        "Professions: the Auctionator export leaves out vials, threads and other trade vendor goods",
        "Games: invite players by name to Skill Check, Draw Aggro, Higher or Lower and Party Dive",
        "Games: a loading screen no longer ends a group game, and challenges from Recent now arrive",
        "Stormwind Run: cleaner wagons and ramps, and the odd murloc, kobold or chicken in the street",
    },
    ["4.0.78"] = {
        "Settings search: find any setting from the box in the sidebar",
        "Games: Stormwind Run, a new runner in Arcade",
        "Guild: see who holds soulbound materials like Skin of Shadow and Blood of Heroes",
        "Professions: Cooldowns tab redesigned, with alerts for each cooldown",
        "Tweaks: a notice when you loot something worth selling, and a Naked button in the dressing room",
    },
    ["4.0.77"] = {
        "Guides: a new page with a Tier 0.5 guide, step by step, plus the Cozy Sleeping Bag and Library Books",
        "Professions: levelling guides updated to the latest Forever guides, with the right trainer for every recipe",
        "Professions: the window opens where you left it, and has an opacity slider",
        "BiS Manager: vendor items show what they cost, Undermine Reals included",
        "Tweaks: a Naked button in the dressing room",
    },
    ["4.0.76"] = {
        "BiS Manager: pre-raid lists for every spec, from Wowhead's new Forever guides",
        "BiS Manager: Alliance and Horde each get their own side's reputation pieces",
    },
    ["4.0.75"] = {
        "Professions: a new Scan button on the auction house, top right under the FojjiCore button",
        "Professions: hover an enchant to see what it does",
        "Games: share your Skill Check result to guild",
        "The FojjiCore button no longer covers a profession window's own tabs",
    },
    ["4.0.74"] = {
        "Battlegrounds: enemy health is read only from your own target and nameplates, so it stays right",
        "Battlegrounds: the enemy team snaps back beside the map when dropped near it",
        "Dungeon Journal: Pusillin and the Dire Maul library books in the right places",
    },
    ["4.0.73"] = {
        "Dungeon Journal: Stratholme is now two dungeons, Living and Undead, each with its own bosses and quests",
        "Dungeon Journal: the leaderboard shows every player, and runs you joined part way no longer count",
        "Dungeon Journal: filter the wishlist by BiS set",
        "Sharper text: windows are now pixel-perfect, a size up from before",
    },
    ["4.0.72"] = {
        "Professions: new Cooldowns tab for Mooncloth, transmutes and the Salt Shaker across all your characters, with alerts",
        "Professions: new Specialisations tab, and recipe levels and trainers rechecked against Wowhead",
        "Professions: recipes to buy on the Levelling page, a recipe finder in My Recipes, and fairer auction prices",
        "BiS Manager: pre-raid lists updated from Wowhead's Forever guides",
    },
    ["4.0.71"] = {
        "Speedrun Timer: coming back into a dungeon no longer restarts the run",
        "Leaderboard: a fresh start, so every time on it is a real full run",
        "Dungeon Journal: pre-quests for Destruction in Deadmines, and loot fixes for the Forever dungeons",
    },
    ["4.0.69"] = {
        "Speedrun Timer: dungeon runs end when the last boss dies, so skipped bosses no longer stop the clock",
        "Leaderboard: a run counts once the dungeon's last boss is down",
        "Ruins of Lordaeron: map numbers and timer follow the run order, ending on Rath'mael",
    },
    ["4.0.68"] = {
        "Boats & Zeppelins: drawn ships and zeppelins on the map and minimap",
        "Gold per hour: an Earlier days section with each day's gold, time and rate",
        "Professions: with TradeSkillMaster loaded, prices use its market value",
        "Codex: tier 0.5 upgrade quests, Undermine Trader prices, and names that show straight away",
        "Krillion: hundreds more accepted answers, nicknames and Forever content",
        "Leaderboard: only complete runs count",
        "Daily games: puzzle numbers count from WoW Forever's launch",
        "Dungeon Journal: Blackrock Spire quests under the right wing",
    },
    ["4.0.67"] = {
        "Leaderboard: your guild's fastest dungeon clears, in the Dungeon Journal on each dungeon's Leaderboard tab, or from the Speedrun Timer page",
        "Speedrun Timer: routes for The Drowned City, Krol'dok Stronghold and The Shaper's Terrace",
        "Profiles: a dropdown on the Profiles page, each character keeps its own, and imports are added as new profiles",
        "Boats & Zeppelins: docks on the map and minimap with a countdown, right-click to mark a ship",
        "Dungeon Journal: quests and bosses colour-coded by level, with a run summary on the Bosses tab",
        "New: /fc versions opens a guild version check",
        "Tweaks: item comparison tooltips only show while you hold Shift",
        "Characters sharing a first name are no longer mixed up",
    },}

-- the box for this version (or the one given); false when there's nothing to show
function Addon.ShowNews(version)
    version = version or FojjiCore_Version
    local lines = type(version) == "string" and Addon.WhatsNew[version]
    local K = Addon.UIKit
    if not lines or not (K and K.NewsBox) then return false end
    K.NewsBox(version, lines)
    return true
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    local version = FojjiCore_Version
    if type(version) ~= "string" or type(FojjiCoreDB) ~= "table" then return end
    local seen = FojjiCoreDB.newsSeen
    FojjiCoreDB.newsSeen = version
    -- a fresh install has nothing to catch up on
    if not seen or seen == version then return end
    if not Addon.WhatsNew[version] then return end
    local function show()
        if InCombatLockdown and InCombatLockdown() then C_Timer.After(5, show) return end
        Addon.ShowNews(version)
    end
    C_Timer.After(8, show)
end)
