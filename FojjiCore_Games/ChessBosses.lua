local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end

-- Bot settings adapted from Chess Craft (MIT licence). Ratings are tuning targets.
local ICONS = "Interface\\AddOns\\FojjiCore\\textures\\Speedrun\\boss\\"

-- pips (1 to 5) and flavour are only shown on the setup page: how hard this opponent is, and one
-- plain line about how it plays. They don't change how it plays; params does that.
Addon.Games.ChessDifficulty = { "Very easy", "Easy", "Medium", "Hard", "Very hard" }
Addon.Games.ChessBosses = {
    {
        id = "patchwerk", name = "Patchwerk", where = "Naxxramas", icon = ICONS .. "n1118",
        target = 400, pips = 1, flavour = "Chases captures and often leaves pieces loose.",
        intro = "Little pieces! Patchwerk squish them all, one by one, until nobody left.",
        params = { maxDepth = 1, quiesce = false, multiRoot = true, noise = 470, blunder = 0.5, blunderMargin = 100000, cpuMs = 150, book = 0, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Squish!", "Patchwerk keep this one." },
            lostPiece = { "Hey! That was Patchwerk's!", "No fair, give back!" },
            check = { "Hiding king? Patchwerk find it." },
            win = { "Patchwerk win! Patchwerk best at little game." },
            lose = { "Patchwerk... tired now. Play again later." },
            draw = { "Nobody squished. Boring." },
        },
    },
    {
        id = "gruul", name = "Gruul the Dragonkiller", short = "Gruul", where = "Gruul's Lair", icon = ICONS .. "gruul",
        target = 550, pips = 1, flavour = "Likes to attack. Watch for an undefended piece.",
        intro = "You come to Gruul's board? Gruul break the board. Then you.",
        params = { maxDepth = 1, quiesce = false, multiRoot = true, noise = 385, blunder = 0.42, blunderMargin = 1000, cpuMs = 165, book = 0, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Smash.", "Gruul take." },
            lostPiece = { "Grrr. Small trick.", "Gruul not like that." },
            check = { "King run now." },
            win = { "Gruul the Chesskiller." },
            lose = { "Gruul... fall." },
            draw = { "No one crushed. Gruul still hungry." },
        },
    },
    {
        id = "thaddius", name = "Thaddius", where = "Naxxramas", icon = ICONS .. "n1120",
        target = 675, pips = 1, flavour = "Finds simple captures but overlooks threats.",
        intro = "Positive, negative, it is all the same to me. Your pieces will conduct beautifully.",
        params = { maxDepth = 1, quiesce = true, multiRoot = true, noise = 390, blunder = 0.41, blunderMargin = 990, cpuMs = 180, book = 2, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Grounded.", "A short circuit." },
            lostPiece = { "A spark of luck.", "The charge shifts..." },
            check = { "Feel the current, king." },
            win = { "Shocking, isn't it?" },
            lose = { "The circuit... breaks..." },
            draw = { "Neutral. How dull." },
        },
    },
    {
        id = "magtheridon", name = "Magtheridon", where = "Magtheridon's Lair", icon = ICONS .. "magtheridon",
        target = 800, pips = 2, flavour = "Checks exchanges but can lose track of a piece.",
        intro = "Chained for an age, and you bring me a board game. Very well. Make your move, mortal.",
        params = { maxDepth = 1, quiesce = true, multiRoot = true, noise = 322, blunder = 0.36, blunderMargin = 810, cpuMs = 205, book = 2, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Another chain broken.", "Mine." },
            lostPiece = { "You will pay for that.", "A minor annoyance." },
            check = { "Kneel." },
            win = { "Not even the chains could hold me. Nor could you." },
            lose = { "This... is not over..." },
            draw = { "A stalemate. Like my imprisonment." },
        },
    },
    {
        id = "vashj", name = "Lady Vashj", where = "Serpentshrine Cavern", icon = ICONS .. "vashj",
        target = 900, pips = 2, flavour = "Takes free pieces. Watch for a chance to fork.",
        intro = "Patience, landwalker. The tide does not hurry, and still it takes everything.",
        params = { maxDepth = 1, quiesce = true, multiRoot = true, noise = 268, blunder = 0.31, blunderMargin = 730, cpuMs = 215, book = 3, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Swept away.", "The deep claims it." },
            lostPiece = { "A ripple, nothing more.", "Clever. For now." },
            check = { "The water rises." },
            win = { "Drowned, as all things are in the end." },
            lose = { "The tide... turns..." },
            draw = { "Calm waters. Disappointing." },
        },
    },
    {
        id = "kaelthas", name = "Kael'thas Sunstrider", short = "Kael'thas", where = "Tempest Keep", icon = ICONS .. "kaelthas",
        target = 1000, pips = 2, flavour = "Knows the opening but can miss a double attack.",
        intro = "I have studied with the greatest minds in this world and beyond. Let us see what you have studied.",
        params = { maxDepth = 1, quiesce = true, multiRoot = true, noise = 204, blunder = 0.25, blunderMargin = 550, cpuMs = 240, book = 4, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Elegant, wasn't it?", "Consumed by the flame." },
            lostPiece = { "A calculated sacrifice.", "Interesting." },
            check = { "Your king burns." },
            win = { "Brilliance is rarely appreciated." },
            lose = { "This is... merely a setback." },
            draw = { "A draw. I expected less of you." },
        },
    },
    {
        id = "zuljin", name = "Zul'jin", where = "Zul'Aman", icon = ICONS .. "zuljin",
        target = 1100, pips = 3, flavour = "Looks for your reply before committing.",
        intro = "One arm, one eye, and still more than enough for you. Come, play the warlord's game.",
        params = { maxDepth = 2, quiesce = true, multiRoot = true, noise = 192, blunder = 0.235, blunderMargin = 505, cpuMs = 300, book = 5, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Dat one mine now.", "Too slow, mon." },
            lostPiece = { "Lucky. Don't get used to it.", "Ya pay for dat." },
            check = { "Ya king be runnin' now." },
            win = { "Da Amani never kneel." },
            lose = { "Dis... not da end of da Amani..." },
            draw = { "Nobody fall today. Next time." },
        },
    },
    {
        id = "malchezaar", name = "Prince Malchezaar", short = "Malchezaar", where = "Karazhan", icon = ICONS .. "malchezar",
        target = 1200, pips = 3, flavour = "Spots short combinations. Can misjudge a trade.",
        intro = "Medivh's tower has a fine board, and I have all the time in the Nether. Shall we?",
        params = { maxDepth = 2, quiesce = true, multiRoot = true, noise = 142, blunder = 0.16, blunderMargin = 374, cpuMs = 350, book = 6, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "How delightful.", "Into the Nether with it." },
            lostPiece = { "A trifle.", "You amuse me." },
            check = { "The axes circle your king." },
            win = { "Did you truly expect otherwise?" },
            lose = { "The tower... rejects me..." },
            draw = { "An even game. How dreadfully dull." },
        },
    },
    {
        id = "illidan", name = "Illidan Stormrage", short = "Illidan", where = "Black Temple", icon = ICONS .. "illidan",
        target = 1350, pips = 3, flavour = "Looks for tactics and protects loose pieces.",
        intro = "I have waited ten thousand years for a worthy opponent. You will have to do.",
        params = { maxDepth = 2, quiesce = true, multiRoot = true, noise = 116, blunder = 0.14, blunderMargin = 320, cpuMs = 400, book = 7, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Too slow.", "I see everything." },
            lostPiece = { "You think that matters?", "A sting. Nothing more." },
            check = { "Nowhere to hide." },
            win = { "You were never prepared." },
            lose = { "So... this is how it ends." },
            draw = { "Neither of us falls today." },
        },
    },
    {
        id = "kelthuzad", name = "Kel'Thuzad", where = "Naxxramas", icon = ICONS .. "n1114",
        target = 1500, pips = 4, flavour = "Sees forcing lines but can misplay quiet moves.",
        intro = "Every piece you lose will rise again on my side of the board. Begin.",
        params = { maxDepth = 2, quiesce = true, multiRoot = true, noise = 84, blunder = 0.1, blunderMargin = 260, cpuMs = 480, book = 8, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Another for the Scourge.", "Rise, and serve." },
            lostPiece = { "It will serve me again soon enough.", "A temporary loss." },
            check = { "The cold reaches your king." },
            win = { "Your end was written long ago." },
            lose = { "Impossible... The master will hear of this." },
            draw = { "Death can wait. It always does." },
        },
    },
    {
        id = "archimonde", name = "Archimonde", where = "Hyjal Summit", icon = ICONS .. "archimonde",
        target = 1700, pips = 4, flavour = "Punishes most tactical mistakes.",
        intro = "I have burned a thousand worlds. One small board will not take long.",
        params = { maxDepth = 3, quiesce = true, multiRoot = true, noise = 54, blunder = 0.07, blunderMargin = 205, cpuMs = 620, book = 10, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Ash.", "Nothing endures." },
            lostPiece = { "Insignificant.", "It changes nothing." },
            check = { "The Legion is at your gates." },
            win = { "As it was always going to end." },
            lose = { "No... the Legion... cannot fall..." },
            draw = { "A pause. The Legion is patient." },
        },
    },
    {
        id = "kiljaeden", name = "Kil'jaeden", where = "Sunwell Plateau", icon = ICONS .. "kiljaedan",
        target = 1950, pips = 5, flavour = "Looks several moves ahead. Rarely misses a tactic.",
        intro = "I planned this game before your world had a name. Every move you make, I have already answered.",
        params = { maxDepth = 3, quiesce = true, multiRoot = true, noise = 27, blunder = 0.04, blunderMargin = 156, cpuMs = 850, book = 12, slice = 3, delay = { 0.55, 1.15 } },
        quips = {
            capture = { "Foreseen.", "Exactly as planned." },
            lostPiece = { "A sacrifice I chose.", "Let it go. It served its purpose." },
            check = { "Your king's fate was sealed moves ago." },
            win = { "The Deceiver is never outplayed." },
            lose = { "This... was not foreseen..." },
            draw = { "A draw. Merely delaying the inevitable." },
        },
    },
}
