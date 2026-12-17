local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games

-- Draw Aggro, part one: the words.
--
-- Two sets, each with three shelves: easy, medium and hard. An artist is offered one word from each
-- shelf. Every word is plain letters with spaces, hyphens or apostrophes, and short enough to guess.
-- The lists are plain text until a game first asks for them (SKT.WordList).
local SKT = Games.Sketch or {}
Games.Sketch = SKT

local RAW = {
    warcraft = {
        -- easy: things everyone knows on sight
        "Murloc,Hearthstone,Thrall,Tauren,Gnome,Orc,Night Elf,Goblin,Dwarf,Troll,Undead,Gryphon,Zeppelin,Totem,"
        .. "Mana Potion,Health Potion,Gold Coin,Mailbox,Fishing Rod,Treasure Chest,Dark Portal,Lich King,Frostmourne,"
        .. "Kodo,Raptor,Wolf Rider,Fireball,Frostbolt,Ice Block,Polymorph,Paladin,Mage,Hunter,Druid,Rogue,Priest,Shaman,"
        .. "Warlock,Warrior,Horde,Alliance,Stormwind,Orgrimmar,Ironforge,Auction House,Flight Master,Innkeeper,"
        .. "Quest Giver,Spirit Healer,Graveyard,Dungeon,Raid Boss,Loot,Bear Form,Cat Form,Moonkin,Ghost Wolf,Imp,"
        .. "Voidwalker,Felhound,Infernal,Water Elemental,Whelp,Onyxia,Ragnaros,Illidan,Deathwing,Hogger,Kobold,Gnoll,"
        .. "Ogre,Naga,Harpy,Centaur,Yeti,Worgen,Pandaren,Draenei,Blood Elf,Wisp,Treant,Ghoul,Abomination,Banshee,"
        .. "Divine Shield,Stealth,Bandage,Mining Pick,Tabard,Fishing Bobber,Mechanostrider,Nightsaber,Wind Rider,"
        .. "Hippogryph,Deeprun Tram,Tank,Healer,Level Up,Mana Bar,Minimap,Sylvanas,Jaina,Arthas,Murky,Portal,"
        .. "Battle Pet,Guild Bank,Epic Mount,Dragon Whelp,Peon,Footman,Grunt,Tavern,War Drum,Siege Tank,Catapult,"
        .. "Spellbook,Rune,Elekk,Talbuk,Hawkstrider,Felguard,Sheep Bomb,Target Dummy",
        -- medium: places, spells and people
        "Death Knight,Demon Hunter,Monk,Thunder Bluff,Darnassus,Undercity,Dalaran,Booty Bay,Gadgetzan,Goldshire,"
        .. "Westfall,Elwynn Forest,Duskwood,The Barrens,Durotar,Teldrassil,Stranglethorn,Tanaris,Un'Goro Crater,"
        .. "Winterspring,Outland,Northrend,Icecrown,Molten Core,Karazhan,Black Temple,Deadmines,Wailing Caverns,"
        .. "Scholomance,Stratholme,Gnomeregan,Naxxramas,Zul'Gurub,Ulduar,Blackrock Mountain,Warsong Gulch,Arathi Basin,"
        .. "Alterac Valley,Darkmoon Faire,Brewfest,Winter Veil,Hallow's End,Ashbringer,Thunderfury,Doomhammer,Soulstone,"
        .. "Healthstone,Mana Gem,Lockpicking,Herbalism,Skinning,Blacksmithing,Engineering,Alchemy,Tailoring,Enchanting,"
        .. "Jewelcrafting,Inscription,First Aid,Arcane Missiles,Pyroblast,Blizzard,Moonfire,Shadow Bolt,Chain Lightning,"
        .. "Holy Light,Frost Nova,Blink,Counterspell,Summoning Stone,Meeting Stone,Moonwell,Feign Death,Freezing Trap,"
        .. "Hunter's Mark,Aimed Shot,Backstab,Vanish,Sap,Whirlwind,Charge,Taunt,Shield Wall,Lay on Hands,Consecration,"
        .. "Bloodlust,Windfury,Hex,Rain of Fire,Hellfire,Fear,Mind Control,Levitate,Resurrection,Shadowform,Starfall,"
        .. "Hurricane,Entangling Roots,Innervate,Battle Shout,Slow Fall,Water Walking,Corpse Run,Repair Bill,Ready Check,"
        .. "Talent Tree,Action Bar,World Map,Flying Mount,Skeletal Horse,Basilisk,Crocolisk,Silithid,Thunder Lizard,"
        .. "Zhevra,Plainstrider,Wind Serpent,Sporebat,Clefthoof,Mana Wyrm,Furbolg,Sea Giant,Lich,Necromancer,Gargoyle,"
        .. "Golem,Hydra,Drake,Defias Bandit,Scarlet Crusade,Kirin Tor,Argent Dawn,Uther,Tyrande,Malfurion,Cairne,"
        .. "Vol'jin,Garrosh,Varian,Anduin,Gul'dan,Kil'jaeden,Archimonde,Sargeras,Alexstrasza,Ysera,Nozdormu,Malygos,"
        .. "Chromie,Khadgar,Medivh,Kael'thas,Lady Vashj,Kel'Thuzad,Nefarian,C'Thun,VanCleef,Leeroy Jenkins,Rexxar,"
        .. "Grom Hellscream,Tirion Fordring,Bolvar,Magni,Gallywix,Mankrik,Chen Stormstout,Maiev,Velen,Tree of Life,"
        .. "Travel Form,Soul Shard,Lightwell,Mage Table,Eye of Kilrogg,Mind Vision,Spirit Wolf,Fel Reaver,Doom Guard,"
        .. "Mountain Giant,Faerie Dragon,Frost Wyrm,Bone Dragon,Crypt Fiend,Spore Walker,Ancient of War,Glaive Thrower,"
        .. "Goblin Shredder,Gnomish Army Knife,Rocket Boots,Parachute Cloak,Jumper Cables,Arcanite Bar,Linen Cloth,"
        .. "Copper Ore,Peacebloom,Black Lotus,Deviate Fish,Rumsey Rum,Noggenfogger",
        -- hard: habits, sayings and things that take some thought
        "Need Before Greed,Ninja Looter,Line of Sight,Kiting,Global Cooldown,Barrens Chat,Raid Wipe,Enrage Timer,"
        .. "Rested Experience,Dungeon Finder,Transmog,World First,Server Lag,Loot Council,Ganking,Spawn Camping,Twink,"
        .. "Buff,Debuff,Cleave,Out of Mana,Fall Damage,Standing in Fire,Soft Reserve,Bubble Hearth,Death Grip,Time Warp,"
        .. "Caverns of Time,Emerald Dream,Twisting Nether,Well of Eternity,World Tree,Sunwell,The Scourge,Burning Legion,"
        .. "Old God,Titan,Cenarion Circle,Fishing Contest,Mankrik's Wife,Aggro,Threat Meter,Damage Meter,Crowd Control,"
        .. "Interrupt,Dispel,Spell Reflection,Last Stand,Bladestorm,Avenging Wrath,Battle Res,Heroism,Mana Tide Totem,"
        .. "Lifebloom,Wild Growth,Shadowmeld,Stoneform,War Stomp,Berserking,Cannibalise,Escape Artist,Speedrun,Hardcore,"
        .. "World Buff,Rare Spawn,World Boss,Reputation Grind,Daily Quest,Escort Quest,Flight Path,Body Pull,Face Pull,"
        .. "Stack Up,Spread Out,Tank and Spank,Loot Roll,Legendary Drop,Bind on Pickup,Soulbound,Gear Check,Raid Lockout,"
        .. "Server First,Login Queue,Disconnect,Keybind,Macro,Addon,Mage Portal,Layer Hopping,Arena Team,Honourable Kill,"
        .. "Capture the Flag,Guild Master,Raid Leader,Main Tank,Off Tank,Pick Up Group,Rage Quit,Ghost Run,Hearth Home,"
        .. "Loot Lockout,Bag Space,Vendor Trash,Grey Item,Epic Loot,Double Jump,Pet Aggro,Chain Pull,Wall Jump,"
        .. "Summon Please,Free Action,Dragonflight,Bronze Dragon,Dream Portal,Faction Change,Server Transfer",
    },
    general = {
        "Cat,Dog,Fish,Bird,Horse,Cow,Pig,Sheep,Duck,Chicken,Rabbit,Mouse,Frog,Snake,Spider,Bee,Butterfly,Snail,Turtle,"
        .. "Elephant,Giraffe,Lion,Tiger,Bear,Monkey,Penguin,Owl,Shark,Whale,Octopus,Crab,Sun,Moon,Star,Cloud,Rain,"
        .. "Snowman,Rainbow,Lightning,Tree,Flower,Leaf,Mushroom,Mountain,Volcano,Island,River,House,Door,Window,Chair,"
        .. "Table,Bed,Lamp,Clock,Key,Book,Pencil,Scissors,Umbrella,Hat,Shoe,Sock,Glasses,Shirt,Trousers,Glove,Ring,Crown,"
        .. "Ball,Balloon,Kite,Drum,Guitar,Bell,Car,Bus,Train,Boat,Aeroplane,Bicycle,Rocket,Apple,Banana,Grapes,"
        .. "Strawberry,Carrot,Pizza,Cake,Ice Cream,Egg,Bread,Cheese,Burger,Chips,Biscuit,Sweets,Lollipop,Cup,Bottle,"
        .. "Spoon,Fork,Knife,Eye,Nose,Ear,Mouth,Hand,Foot,Heart,Tooth,Bone,Skull,Ghost,Robot,Fire,Candle,Torch,Ladder,"
        .. "Hammer,Saw,Nail,Bucket,Box,Bag,Flag,Tent,Bridge,Castle,Anchor,Wheel,Sword,Shield,Bow,Arrow,Snowflake,Pumpkin,"
        .. "Cactus,Axe,Helmet,Boots,Wolf,Dragon,Bat,Rat,Ant,Worm,Nest,Web,Cage,Fence,Gate,Well,Road,Stairs,Chimney,"
        .. "Sofa,Bath,Toilet,Sink,Mirror,Comb,Brush,Soap,Towel,Pillow,Blanket,Button,Zip,Belt,Tie,Dress,Skirt,Coat,"
        .. "Watch,Phone,Lock,Map,Coin,Gift,Trophy,Medal,Whistle,Dice,Puzzle,Doll,Swing,Slide,Pond,Lake,Hill,Cave,Wave",
        "Lighthouse,Windmill,Scarecrow,Treasure Map,Pirate Ship,Submarine,Helicopter,Tractor,Fire Engine,Ambulance,"
        .. "Skateboard,Roller Coaster,Ferris Wheel,Trampoline,Seesaw,Sandcastle,Campsite,Igloo,Pyramid,Eiffel Tower,"
        .. "Big Ben,Statue,Fountain,Waterfall,Desert,Jungle,Beach,Iceberg,Tornado,Earthquake,Fireworks,Bonfire,Barbecue,"
        .. "Picnic,Sandwich,Spaghetti,Pancakes,Doughnut,Popcorn,Hot Dog,Sushi,Taco,Teapot,Kettle,Toaster,Fridge,"
        .. "Microwave,Washing Machine,Vacuum Cleaner,Lawnmower,Wheelbarrow,Watering Can,Paintbrush,Easel,Camera,"
        .. "Telescope,Microscope,Magnifying Glass,Compass,Hourglass,Calendar,Envelope,Postbox,Newspaper,Television,"
        .. "Keyboard,Headphones,Microphone,Trumpet,Violin,Piano,Saxophone,Bagpipes,Parachute,Hot Air Balloon,Spaceship,"
        .. "Astronaut,Alien,Mermaid,Unicorn,Wizard,Witch,Vampire,Mummy,Zombie,Knight,King,Queen,Princess,Pirate,Ninja,"
        .. "Cowboy,Clown,Chef,Doctor,Dentist,Firefighter,Police Officer,Farmer,Fisherman,Painter,Juggler,Magician,"
        .. "Snorkel,Surfboard,Lifeguard,Goalkeeper,Football,Tennis Racket,Cricket Bat,Rugby Ball,Golf Club,Bowling,"
        .. "Dartboard,Chessboard,Playing Cards,Jigsaw,Yo-Yo,Teddy Bear,Rocking Horse,Kangaroo,Koala,Panda,Zebra,Hippo,"
        .. "Rhino,Crocodile,Flamingo,Peacock,Parrot,Hedgehog,Squirrel,Badger,Fox,Deer,Moose,Camel,Llama,Sloth,Jellyfish,"
        .. "Seahorse,Starfish,Lobster,Dolphin,Walrus,Caterpillar,Ladybird,Dragonfly,Scorpion,Dinosaur,Sunflower,"
        .. "Palm Tree,Christmas Tree,Snow Globe,Birthday Cake,Wedding Ring,Necklace,Moustache,Beard,Ponytail,Sunglasses,"
        .. "Scarf,Wellies,Dressing Gown,Pyjamas,Backpack,Suitcase,Passport,Traffic Light,Roundabout,Zebra Crossing,"
        .. "Lamp Post,Phone Box,Bus Stop,Train Station,Tunnel,Skyscraper,Greenhouse,Treehouse,Dog Kennel,Bird Cage,"
        .. "Fish Tank,Aquarium,Museum,Library,Cinema,Circus,Funfair,Playground,Swimming Pool,Ice Rink,Ski Lift,Sledge,"
        .. "Canoe,Sailing Boat,Lifeboat,Hovercraft,Caravan,Motorbike,Scooter,Unicycle,Wheelchair,Pushchair,Trolley,"
        .. "Shopping Basket,Cash Machine,Vending Machine,Jukebox,Record Player,Torchlight,Lava Lamp,Chandelier,"
        .. "Candlestick,Fireplace,Rocking Chair,Bunk Bed,Hammock,Deckchair,Sun Lounger,Paddling Pool,Garden Gnome,"
        .. "Bird Bath,Letterbox,Doorbell,Keyhole,Padlock,Handcuffs,Binoculars,Stethoscope,Thermometer,Plaster,Crutches,"
        .. "Toothbrush,Hairdryer,Lipstick,Perfume,Nail Varnish,Cufflinks,Bow Tie,Top Hat,Flip-Flops,High Heels",
        "Sneeze,Yawn,Snore,Hiccup,Wink,Tiptoe,Juggling,Sleepwalking,Daydream,Nightmare,Homework,Hide and Seek,"
        .. "Tug of War,Leapfrog,Hopscotch,Arm Wrestle,High Five,Thumbs Up,Handshake,Applause,Queue,Traffic Jam,Rush Hour,"
        .. "Bedtime,Breakfast,Tea Break,Lunch Box,Sunburn,Brain Freeze,Goosebumps,Headache,Toothache,Broken Heart,"
        .. "Stage Fright,Cold Feet,Jet Lag,Gravity,Echo,Shadow,Reflection,Silence,Invisible,Time Travel,Black Hole,"
        .. "Solar System,Northern Lights,Eclipse,Low Tide,Heatwave,Thunderstorm,Avalanche,Quicksand,Mirage,Fossil,"
        .. "Recycling,Electricity,Magnet,Password,Selfie,Photobomb,Karaoke,Puppet Show,Magic Trick,Card Trick,Tightrope,"
        .. "Bungee Jump,Skydiving,Scuba Diving,Rock Climbing,Marathon,Photo Finish,Own Goal,Hat-Trick,Offside,"
        .. "Penalty Shootout,Checkmate,Poker Face,Jackpot,Piggy Bank,Pocket Money,Treasure Hunt,Sleepover,Pillow Fight,"
        .. "Food Fight,Snowball Fight,Road Trip,Lost Luggage,Speed Limit,Flat Tyre,Shortcut,Dead End,Crossroads,"
        .. "Haunted House,Ghost Story,Fairy Tale,Happy Ending,Cliffhanger,Plot Twist,Spoiler,Lullaby,Lie-In,Spring Clean,"
        .. "Washing Up,Babysitter,Fortune Teller,Lumberjack,Beekeeper,Night Shift,Teamwork,Brainstorm,Deadline,Loophole,"
        .. "Bookworm,Couch Potato,Early Bird,Night Owl,Copycat,Scapegoat,Black Sheep,Cold Shoulder,Piece of Cake,"
        .. "Rain Check,Sweet Tooth,Green Fingers,Butterfingers,Stowaway,Castaway,Hitchhiker,Sleepyhead,Chatterbox,"
        .. "Daredevil,Show-Off,Know-It-All,Good Luck,Bad Hair Day,Growing Pains,Second Wind,Tunnel Vision,Blind Spot,"
        .. "Wild Goose Chase,Red Herring,Paper Round,Car Boot Sale,Pub Quiz,Bank Holiday,Fancy Dress,Lucky Dip,"
        .. "Pass the Parcel,Musical Chairs,Blind Date,Double Take,Slow Motion,Fast Forward,Rewind,Volume,Autumn,"
        .. "Midnight,Sunrise,Yesterday,Century,Hibernation,Migration,Camouflage,Evolution,Photosynthesis,Pollution,"
        .. "Drought,Flood,Rust,Dust,Fog,Draught,Static Shock,Sonic Boom,Shooting Star,Meteor Shower,Zero Gravity",
    },
}

SKT.Sets = { { key = "warcraft", name = "Warcraft" }, { key = "general", name = "Everyday" }, { key = "both", name = "Both" } }
SKT.Tiers = { "Easy", "Medium", "Hard" }

local lists = {}
-- every word on one shelf of one set: SKT.WordList("warcraft", 2); "both" is the two sets together
function SKT.WordList(set, tier)
    local id = tostring(set) .. tier
    local list = lists[id]
    if list then return list end
    list = {}
    if set == "both" then
        for _, w in ipairs(SKT.WordList("warcraft", tier)) do list[#list + 1] = w end
        for _, w in ipairs(SKT.WordList("general", tier)) do list[#list + 1] = w end
    else
        local raw = RAW[set] or RAW.general
        for w in (raw[tier] or ""):gmatch("[^,]+") do list[#list + 1] = w end
    end
    lists[id] = list
    return list
end
