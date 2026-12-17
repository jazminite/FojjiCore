local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end

-- Credit: the first eight strength settings are Chess Craft's bot levels (MIT licence); 9-12 give the full
local ICONS = "Interface\\AddOns\\FojjiCore\\textures\\Speedrun\\boss\\"

-- pips (1 to 5) and flavour are only shown on the setup page: how hard this opponent is, and one
-- plain line about how it plays. They don't change how it plays; params does that.
Addon.Games.ChessDifficulty = { "Very easy", "Easy", "Medium", "Hard", "Very hard" }
Addon.Games.ChessBosses = {
    {
        id = "patchwerk", name = "Patchwerk", where = "Naxxramas", icon = ICONS .. "n1118",
        pips = 1, flavour = "Moves almost at random. A gentle first game.",
        intro = "Little pieces! Patchwerk squish them all, one by one, until nobody left.",
        params = { maxDepth = 1, quiesce = false, multiRoot = true, noise = 320, blunder = 0.35, blunderMargin = 100000, cpuMs = 300, book = 0, delay = { 0.5, 1.0 } },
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
        pips = 1, flavour = "Grabs what he can reach.",
        intro = "You come to Gruul's board? Gruul break the board. Then you.",
        params = { maxDepth = 1, quiesce = true, multiRoot = true, noise = 230, blunder = 0.28, blunderMargin = 700, cpuMs = 400, book = 2, delay = { 0.5, 1.1 } },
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
        pips = 2, flavour = "Spots easy captures. Misses most threats.",
        intro = "Positive, negative, it is all the same to me. Your pieces will conduct beautifully.",
        params = { maxDepth = 1, quiesce = true, multiRoot = true, noise = 200, blunder = 0.24, blunderMargin = 600, cpuMs = 500, book = 4, delay = { 0.6, 1.3 } },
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
        pips = 2, flavour = "Thinks a move ahead. Still makes the odd big slip.",
        intro = "Chained for an age, and you bring me a board game. Very well. Make your move, mortal.",
        params = { maxDepth = 2, quiesce = true, multiRoot = true, noise = 150, blunder = 0.18, blunderMargin = 500, cpuMs = 600, book = 6, delay = { 0.7, 1.4 } },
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
        pips = 3, flavour = "Plays sensibly. Punishes loose pieces.",
        intro = "Patience, landwalker. The tide does not hurry, and still it takes everything.",
        params = { maxDepth = 2, quiesce = true, multiRoot = true, noise = 105, blunder = 0.12, blunderMargin = 330, cpuMs = 900, book = 8, delay = { 0.8, 1.5 } },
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
        pips = 3, flavour = "Knows his openings and sees short tricks coming.",
        intro = "I have studied with the greatest minds in this world and beyond. Let us see what you have studied.",
        params = { maxDepth = 3, quiesce = true, multiRoot = true, noise = 60, blunder = 0.07, blunderMargin = 220, cpuMs = 600, book = 10, delay = { 0.8, 1.6 } },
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
        pips = 4, flavour = "Rarely gives anything away. A solid club player.",
        intro = "One arm, one eye, and still more than enough for you. Come, play the warlord's game.",
        params = { maxDepth = 3, multiRoot = true, noise = 30, blunder = 0.04, blunderMargin = 160, cpuMs = 800, book = 14, delay = { 0.8, 1.6 } },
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
        pips = 4, flavour = "Plans several moves deep. No careless mistakes.",
        intro = "Medivh's tower has a fine board, and I have all the time in the Nether. Shall we?",
        params = { maxDepth = 5, cpuMs = 1400, book = 20, delay = { 0.6, 1.2 } },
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
        pips = 5, flavour = "Full strength. Thinks for a few seconds.",
        intro = "I have waited ten thousand years for a worthy opponent. You will have to do.",
        params = { maxDepth = 40, cpuMs = 3000, book = 24, delay = { 0.5, 1.0 }, slice = 8 },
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
        pips = 5, flavour = "Full strength. Takes his time.",
        intro = "Every piece you lose will rise again on my side of the board. Begin.",
        params = { maxDepth = 40, cpuMs = 4300, book = 28, delay = { 0.5, 1.0 }, slice = 9 },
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
        pips = 5, flavour = "Thinks longer and deeper than almost anyone.",
        intro = "I have burned a thousand worlds. One small board will not take long.",
        params = { maxDepth = 40, cpuMs = 5600, book = 34, delay = { 0.4, 0.8 }, slice = 10 },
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
        pips = 5, flavour = "The strongest opponent here. Bring your best game.",
        intro = "I planned this game before your world had a name. Every move you make, I have already answered.",
        params = { maxDepth = 40, cpuMs = 7000, book = 40, delay = { 0.4, 0.8 }, slice = 12 },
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
