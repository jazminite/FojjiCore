local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local D = Addon.ProfessionData
if not D then return end

local IF, OG, UC, TAN, STV, AZ, BAD, FER, SG, AH, WS = 1455, 1454, 1458, 1446, 1434, 1447, 1418, 1444, 1427, 1417, 1452
local function npc(id, name, map, x, y, zone) return { id, name, map, x, y, zone } end
local GRUMNUS = npc(5164, "Grumnus Steelshaper", IF, 50.2, 42.8, "Ironforge")
local OKOTHOS = npc(11177, "Okothos Ironrager", OG, 79.8, 23.8, "Orgrimmar")
local IRONUS = npc(11146, "Ironus Coldsteel", IF, 50.4, 43, "Ironforge")
local BORGOSH = npc(11178, "Borgosh Corebender", OG, 79.6, 23.6, "Orgrimmar")
local SPRING = npc(5174, "Springspindle Fizzlegear", IF, 68.4, 44, "Ironforge")
local GRAHAM = npc(4586, "Graham Van Talen", UC, 75.6, 73.2, "Undercity")
local TINK = npc(7944, "Tinkmaster Overspark", IF, 69.8, 50.2, "Ironforge")
local OGLE = npc(7406, "Oglethorpe Obnoticus", STV, 28.2, 76.2, "Stranglethorn Vale")
local NIXX = npc(8126, "Nixx Sprocketspring", TAN, 52.4, 27.2, "Tanaris")

D.specs = {
    { slug = "blacksmithing", name = "Blacksmithing", paths = {
        { spell = 9788, name = "Armorsmith", group = "smith", level = 40, steps = {
            { q = 5283, side = "A", name = "The Art of the Armorsmith", npc = GRUMNUS, bring = { { 7937, 4 }, { 7936, 2 }, { 7935, 1 } } },
            { q = 5301, side = "H", name = "The Art of the Armorsmith", npc = OKOTHOS, bring = { { 7937, 4 }, { 7936, 2 }, { 7935, 1 } } },
        } },
        { spell = 9787, name = "Weaponsmith", group = "smith", level = 40, steps = {
            { q = 5284, side = "A", name = "The Way of the Weaponsmith", npc = IRONUS, bring = { { 3853, 4 }, { 3855, 4 }, { 7941, 2 }, { 7945, 2 } } },
            { q = 5302, side = "H", name = "The Way of the Weaponsmith", npc = BORGOSH, bring = { { 3853, 4 }, { 3855, 4 }, { 7941, 2 }, { 7945, 2 } } },
        } },
        { spell = 17039, name = "Master Swordsmith", group = "master", needs = 9787, level = 50, steps = {
            { q = 5307, name = "Corruption", npc = npc(11193, "Seril Scourgebane", WS, 61.2, 37.2, "Winterspring"), bring = { { 13350, 1 } } },
        } },
        { spell = 17041, name = "Master Axesmith", group = "master", needs = 9787, level = 50, steps = {
            { q = 5306, name = "Snakestone of the Shadow Huntress", npc = npc(11192, "Kilram", WS, 61.2, 37, "Winterspring"), bring = { { 13352, 1 } } },
        } },
        { spell = 17040, name = "Master Hammersmith", group = "master", needs = 9787, level = 50, steps = {
            { q = 5305, name = "Sweet Serenity", npc = npc(11191, "Lilith the Lithe", WS, 61.2, 37.2, "Winterspring"), bring = { { 13351, 1 } } },
        } },
    } },
    { slug = "engineering", name = "Engineering", paths = {
        { spell = 20219, name = "Gnomish Engineer", group = "eng", level = 30, steps = {
            { q = 3632, side = "A", name = "Gnome Engineering", npc = SPRING },
            { q = 3640, side = "A", name = "The Pledge of Secrecy", npc = TINK },
            { q = 3641, side = "A", name = "Show Your Work", npc = TINK, bring = { { 10559, 6 }, { 4407, 1 }, { 4392, 2 } } },
            { q = 3635, side = "H", name = "Gnome Engineering", npc = GRAHAM },
            { q = 3642, side = "H", name = "The Pledge of Secrecy", npc = OGLE },
            { q = 3643, side = "H", name = "Show Your Work", npc = OGLE, bring = { { 10559, 6 }, { 4407, 1 }, { 4392, 2 } } },
        } },
        { spell = 20222, name = "Goblin Engineer", group = "eng", level = 30, steps = {
            { q = 4181, side = "A", name = "Goblin Engineering", npc = SPRING },
            { q = 3526, side = "H", name = "Goblin Engineering", npc = GRAHAM },
            { q = 3638, name = "The Pledge of Secrecy", npc = NIXX },
            { q = 3639, name = "Show Your Work", npc = NIXX, bring = { { 4394, 20 }, { 10507, 20 }, { 4384, 5 } } },
        } },
    } },
    { slug = "leatherworking", name = "Leatherworking", paths = {
        { spell = 10656, name = "Dragonscale Leatherworking", group = "lw", level = 40, steps = {
            { q = 5141, side = "A", name = "Dragonscale Leatherworking", npc = npc(7866, "Peter Galen", AZ, 37.4, 65.4, "Azshara"), bring = { { 8203, 2 }, { 8204, 2 }, { 8165, 10 } } },
            { q = 5145, side = "H", name = "Dragonscale Leatherworking", npc = npc(7867, "Thorkaf Dragoneye", BAD, 62.6, 57.4, "Badlands"), bring = { { 8203, 2 }, { 8204, 2 }, { 8165, 10 } } },
        } },
        { spell = 10658, name = "Elemental Leatherworking", group = "lw", level = 40, steps = {
            { q = 5144, side = "A", name = "Elemental Leatherworking", npc = npc(7868, "Sarah Tanner", SG, 63.6, 75.8, "Searing Gorge"), bring = { { 7077, 2 }, { 7079, 2 }, { 7075, 2 }, { 7081, 2 } } },
            { q = 5146, side = "H", name = "Elemental Leatherworking", npc = npc(7869, "Brumn Winterhoof", AH, 28.2, 45, "Arathi Highlands"), bring = { { 7077, 2 }, { 7079, 2 }, { 7075, 2 }, { 7081, 2 } } },
        } },
        { spell = 10660, name = "Tribal Leatherworking", group = "lw", level = 40, steps = {
            { q = 5143, side = "A", name = "Tribal Leatherworking", npc = npc(7870, "Caryssia Moonhunter", FER, 89.4, 46.4, "Feralas"), bring = { { 8211, 1 }, { 8214, 1 } } },
            { q = 5148, side = "H", name = "Tribal Leatherworking", npc = npc(7871, "Se'Jib", STV, 36.6, 34.2, "Stranglethorn Vale"), bring = { { 8211, 1 }, { 8214, 1 } } },
        } },
    } },
}

D.specUnlocks = {
    [20219] = { 12759, 12895, 12899, 12903, 12905, 12906, 12907, 15633, 23096, 23129, 23489 },
    [20222] = { 8895, 12715, 12716, 12717, 12718, 12754, 12755, 12758, 12760, 12908, 15628, 23078, 23486 },
}
