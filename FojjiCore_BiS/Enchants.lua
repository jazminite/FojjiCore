local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ
local L = FDJ.L
local Gear = FDJ.Gear
if not (Gear and Gear.Measure) then return end
local Measure = Gear.Measure

local Ench = {}
Gear.Enchants = Ench

L.ENCH_TAB_ITEMS = "Items"
L.ENCH_TAB_ENCHANTS = "Enchants"
L.ENCH_NONE = "No enchant"
L.ENCH_NO_OPTIONS = "No compatible enchants"
L.ENCH_NEEDS_ITEM = "No item planned for this slot"
L.ENCH_BEST = "Best"
L.ENCH_GUIDE = "Guide pick"
L.ENCH_SIM = "WoWSims set"
L.ENCH_ROW = "Enchants"
L.ENCH_TIP = "Enchant: %s"
L.ENCH_FORMULA = "Get the formula"
L.ENCH_CAST = "Enchanting"
L.ENCH_CAST_SKILL = "Enchanting (%d)"
L.ENCH_CAST_SUB = "Cast by an enchanter"
L.ENCH_TRAINER = "Taught by %s trainers"
L.ENCH_FILLED = "Enchants added: %d"
L.ENCH_FILLED_NONE = "No enchants added."
L.ENCH_ALL_STATS = "+%d All Stats"
L.ENCH_ALL_RES = "+%d All Resistances"
L.ENCH_HEALTH = "Health"
L.ENCH_MANA = "Mana"
L.ENCH_WDMG = "Weapon Damage"
L.ENCH_NOT_SCORED = "Not counted in the score"
L.ENCH_POINTS = "%s points"
L.ENCH_LATER = "Not in phase 1"
L.ENCH_DROP_TRASH = "Drops from trash"
L.ENCH_DROP_BOSSES = "Drops from all bosses"
L.ENCH_SIDE_A = "Alliance"
L.ENCH_SIDE_H = "Horde"

local CLASSES = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true, SHAMAN = true, MAGE = true,
    WARLOCK = true, DRUID = true }
-- weapon enchants by the kind of item they go on, and which plan slots those can sit in
local KIND_SLOTS = {
    weapon = { "mainhand", "offhand" },
    twohand = { "mainhand" },
    shield = { "offhand" },
    held = { "offhand" },
}
local KIND_LOC = {
    weapon = { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true },
    twohand = { INVTYPE_2HWEAPON = true },
    shield = { INVTYPE_SHIELD = true },
    held = { INVTYPE_HOLDABLE = true },
}
-- scopes go on bows, guns and crossbows
local SCOPE_KIND = { [2] = true, [3] = true, [18] = true }
local EXTRA_LABEL = { HEALTH = "ENCH_HEALTH", MANA = "ENCH_MANA", WDMG = "ENCH_WDMG" }
local ATTRS = { "STR", "AGI", "STA", "INT", "SPI" }
local RESISTS = { "FIRE", "NATURE", "FROST", "SHADOW", "ARCANE" }

local ROWS, BY_SPELL, BY_EFFECT, BY_SLOT = {}, {}, {}, {}

local function parse(r)
    local row = { effect = r[1], spell = r[2], name = r[3], stats = {}, slots = {}, src = {} }
    for token in r[4]:gmatch("%a+") do
        if KIND_SLOTS[token] then
            row.kind = token
            for _, key in ipairs(KIND_SLOTS[token]) do row.slots[key] = true end
        else
            row.slots[token] = true
        end
    end
    for id, v in (r[5] or ""):gmatch("([%u_%d]+)=(%-?[%d%.]+)") do row.stats[id] = tonumber(v) end
    -- attack power on gear is ranged attack power too: only what is on top of it stays as ranged
    if row.stats.AP and row.stats.RAP then
        local extra = row.stats.RAP - row.stats.AP
        row.stats.RAP = extra > 0 and extra or nil
    end
    if r[6] and r[6] ~= "" then row.text = r[6] end
    for part in (r[7] or ""):gmatch("[^;]+") do
        local f = {}
        for piece in part:gmatch("[^:]+") do f[#f + 1] = piece end
        local side = (f[#f] == "A" or f[#f] == "H") and table.remove(f) or nil
        row.src[#row.src + 1] = { kind = f[1], a = f[2], b = f[3], side = side }
    end
    if r[8] and r[8] > 0 then row.item = r[8] end
    for flag in (r[9] or ""):gmatch("%S+") do
        if flag == "p2" then row.later = true elseif CLASSES[flag] then row.class = flag end
    end
    row.formula = row.name:find("^Enchant ") ~= nil
    return row
end

for _, r in ipairs(Gear.EnchantRows or {}) do
    local row = parse(r)
    ROWS[#ROWS + 1] = row
    for slot in pairs(row.slots) do
        local matches = BY_SLOT[slot] or {}
        BY_SLOT[slot] = matches
        matches[#matches + 1] = row
    end
    if not BY_SPELL[row.spell] then BY_SPELL[row.spell] = row end
    BY_EFFECT[row.effect] = BY_EFFECT[row.effect] or {}
    table.insert(BY_EFFECT[row.effect], row)
end
Gear.EnchantRows = nil
Ench.ROWS = ROWS

function Ench.BySpell(spell) return spell and BY_SPELL[spell] or nil end

-- by enchantment ID, the one that goes on this slot
function Ench.ByEffect(effect, group)
    local rows = effect and BY_EFFECT[effect]
    if not rows then return nil end
    for _, row in ipairs(rows) do
        if not group or row.slots[group.key] then return row end
    end
    return nil
end

local function myClass()
    local _, c = UnitClass("player")
    return c
end

local function instant(itemID)
    if not itemID then return nil end
    local _, _, _, loc, _, classID, subID = C_Item.GetItemInfoInstant(itemID)
    return loc, classID, subID
end

-- whether the enchant can go on this slot, for this class, on this item (when one is given)
function Ench.Fits(row, group, itemID, class)
    if not (row and group and row.slots[group.key]) then return false end
    if row.class and class and row.class ~= class then return false end
    local loc, classID, subID = instant(itemID)
    if not loc then return true end
    if row.kind then return KIND_LOC[row.kind][loc] == true end
    if group.key == "ranged" then return classID == 2 and SCOPE_KIND[subID] == true end
    return true
end

-- The board only needs to know whether a slot can take an enchant.
-- Build the full list only while choosing one.
local function matching(group, index, charKey, itemID, out)
    local rows = group and BY_SLOT[group.key]
    if not rows then return false end
    local class = Gear.ClassOf(charKey) or myClass()
    local phase = Gear.PhaseOf and Gear.PhaseOf(charKey) or 1
    if itemID == nil and Gear.SlotPick then itemID = Gear.SlotPick(group, index or 1, charKey) end
    for _, row in ipairs(rows) do
        if (not row.later or phase >= 2) and Ench.Fits(row, group, itemID, class) then
            if not out then return true end
            out[#out + 1] = row
        end
    end
    return false
end

function Ench.For(group, index, charKey, itemID)
    local out = {}
    matching(group, index, charKey, itemID, out)
    return out
end

function Ench.Any(group, index, charKey, itemID)
    if index then return matching(group, index, charKey, itemID) end
    return group ~= nil and BY_SLOT[group.key] ~= nil
end

-- a weapon's swing speed, from its tooltip
local speeds = {}
local FALLBACK_SPEED = { INVTYPE_2HWEAPON = 3.4, INVTYPE_RANGED = 2.8, INVTYPE_RANGEDRIGHT = 2.8 }
local function speed(itemID)
    local hit = speeds[itemID]
    if hit then return hit end
    if C_TooltipInfo and C_TooltipInfo.GetItemByID then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
        if ok and type(data) == "table" and data.lines then
            local label = SPEED or "Speed"
            for _, line in ipairs(data.lines) do
                local text = line.rightText
                if type(text) == "string" and not (FDJ.Secret and FDJ.Secret(text)) and text:find(label, 1, true) then
                    local n = text:match("(%d+[%.,]%d+)")
                    n = n and tonumber((n:gsub(",", ".")))
                    if n and n > 0 then
                        speeds[itemID] = n
                        return n
                    end
                end
            end
        end
    end
    -- not read yet: a typical speed for the kind of weapon, until the tooltip is there
    return FALLBACK_SPEED[instant(itemID) or ""] or 2.4
end
Ench.Speed = speed

-- the enchant's stats as the planner counts them; flat weapon damage becomes weapon DPS
function Ench.Stats(row, itemID)
    local out = {}
    if not row then return out end
    for k, v in pairs(row.stats) do
        if k == "WDMG" then
            if itemID then out.DPS = (out.DPS or 0) + v / speed(itemID) end
        else
            out[k] = v
        end
    end
    return out
end

-- points for the spec's weights; slot says which weapon the DPS counts for
function Ench.Value(row, weights, itemID, slot, class)
    if not row then return 0 end
    weights = weights or Measure.StatValues()
    local total = 0
    for k, v in pairs(Ench.Stats(row, itemID)) do
        if k == "DPS" then
            local stat = slot and Measure.DpsStat(slot, class or Measure.WeightClass(weights)) or "DPS"
            total = total + (stat and weights[stat] or 0) * v
        else
            total = total + (weights[k] or 0) * v
        end
    end
    return total
end

function Ench.Scored(row)
    return row ~= nil and next(row.stats) ~= nil
end

local function amount(v, pct)
    local n = (v == math.floor(v)) and ("%d"):format(v) or ("%.1f"):format(v)
    return "+" .. n .. (pct and "%" or "")
end

-- what it does, in a few words: "+15 Agility", "+4 All Stats", or the effect's own name
local texts = {}
function Ench.Text(row)
    if not row then return "" end
    if texts[row] then return texts[row] end
    local parts, used = {}, {}
    local s = row.stats
    local function same(ids)
        local v = s[ids[1]]
        if not v then return nil end
        for _, id in ipairs(ids) do if s[id] ~= v then return nil end end
        return v
    end
    local all = same(ATTRS)
    if all then
        parts[#parts + 1] = L.ENCH_ALL_STATS:format(all)
        for _, id in ipairs(ATTRS) do used[id] = true end
    end
    local res = same(RESISTS)
    for _, st in ipairs(Measure.LIST) do
        if st.id == "FIRE" and res then
            parts[#parts + 1] = L.ENCH_ALL_RES:format(res)
            for _, id in ipairs(RESISTS) do used[id] = true end
        end
        local v = s[st.id]
        if st.id == "SP" and v and s.HEAL then
            for _, heal in ipairs(Measure.LIST) do
                if heal.id == "HEAL" then parts[#parts + 1] = amount(v + s.HEAL) .. " " .. Addon.Tr(heal.label) end
            end
            used.HEAL = true
        end
        if v and not used[st.id] then parts[#parts + 1] = amount(v, st.pct) .. " " .. Addon.Tr(st.label) end
    end
    for _, id in ipairs({ "HEALTH", "MANA", "WDMG" }) do
        if s[id] then parts[#parts + 1] = amount(s[id]) .. " " .. L[EXTRA_LABEL[id]] end
    end
    local text = #parts > 0 and table.concat(parts, ", ") or (row.text or row.name)
    texts[row] = text
    return text
end

-- the name as the game has it, else the listed one
function Ench.Name(row)
    if not row then return "" end
    if row.item then
        local name = C_Item.GetItemInfo(row.item)
        if name then return name end
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(row.item) end
        return row.name
    end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(row.spell)
    return (type(name) == "string" and name ~= "") and name or row.name
end

-- without "Enchant Gloves - ": the part that tells them apart
function Ench.ShortName(row)
    local name = Ench.Name(row)
    return (name:gsub("^Enchant .- %- ", ""):gsub("^Enchant: ", ""))
end

function Ench.Icon(row)
    if not row then return 134400 end
    if row.item then return C_Item.GetItemIconByID(row.item) or 134400 end
    local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(row.spell)
    return tex or 134400
end

-- the profession recipe behind an enchant, when the Professions data has it
local recipes
local function recipeFor(spell, item)
    if recipes == nil then
        local D = Addon.ProfessionData
        if D and D.recipes and D.profs then
            recipes = { spell = {}, item = {}, names = {} }
            for _, p in ipairs(D.profs) do recipes.names[p.slug] = p.name end
            for slug, list in pairs(D.recipes) do
                for _, rec in ipairs(list) do
                    if slug == "enchanting" and rec.s and not rec.i then recipes.spell[rec.s] = { rec = rec, slug = slug } end
                    if rec.i and not recipes.item[rec.i] then recipes.item[rec.i] = { rec = rec, slug = slug } end
                end
            end
        end
    end
    if not recipes then return nil end
    local hit = recipes.spell[spell] or (item and recipes.item[item]) or nil
    if not hit then return nil end
    return hit.rec, recipes.names[hit.slug] or hit.slug
end

local function sideOf()
    local side = UnitFactionGroup and UnitFactionGroup("player")
    return side == "Alliance" and "A" or (side == "Horde" and "H") or nil
end

local function dropTitle(name)
    if name == "Trash" then return L.ENCH_DROP_TRASH end
    if name == "All bosses" then return L.ENCH_DROP_BOSSES end
    return L.PLAN_SRC_DROPS_FROM:format(name or "?")
end

-- one listed source as a title and a detail line
local function step(src, rep)
    if src.kind == "vendor" then
        local detail = src.b or ""
        if rep then detail = detail .. (detail ~= "" and "  ·  " or "") .. rep.a .. ", " .. (rep.b or "") end
        return { L.PLAN_SRC_vendor:format(src.a or "?"), detail }
    elseif src.kind == "rep" then
        return { L.PLAN_SRC_rep:format(src.a or "?"), src.b or "" }
    elseif src.kind == "gift" then
        return { src.a, src.b or "" }
    elseif src.kind == "quest" then
        local side = src.side == "A" and L.ENCH_SIDE_A or (src.side == "H" and L.ENCH_SIDE_H) or ""
        return { L.PLAN_SRC_quest:format(src.a or "?"), src.b or side }
    elseif src.kind == "drop" then
        return { dropTitle(src.a), src.b or "" }
    elseif src.kind == "world" then
        return { L.PLAN_SRC_WORLD, L.PLAN_SRC_WORLD_SUB }
    end
    return nil
end

-- where a recipe is learned, from the Professions data: "Taught by Enchanting trainers", a vendor...
local function learned(rec, prof)
    if rec.m == "a" then return Addon.Tr("Known when you learn the profession"), "" end
    if rec.m == "t" then return L.ENCH_TRAINER:format(prof), "" end
    local src = rec.src and rec.src[1]
    if not src then return nil end
    if src[1] == "vendor" then return L.PLAN_SRC_vendor:format(src[3] or "?"), src[4] or "" end
    if src[1] == "drop" then return L.PLAN_SRC_DROPS_FROM:format(src[3] or "?"), src[4] or "" end
    if src[1] == "quest" then return L.PLAN_SRC_quest:format(src[3] or "?"), "" end
    if src[1] == "world" then return L.PLAN_SRC_WORLD, L.PLAN_SRC_WORLD_SUB end
    return nil
end

local routes, recipeLocations = {}, {}
local recipeData = Addon.ProfessionData and Addon.ProfessionData.recipes
local function checkRecipes()
    local data = Addon.ProfessionData and Addon.ProfessionData.recipes
    if data ~= recipeData then
        routes, recipeLocations, recipes, recipeData = {}, {}, nil, data
    end
end

function Gear.RecipeLocation(item)
    if not item then return end
    checkRecipes()
    local cached = recipeLocations[item]
    if cached ~= nil then return cached or nil end
    local rec, prof = recipeFor(nil, item)
    if not rec then return end
    local location = Gear.RaidRecipeDrop and Gear.RaidRecipeDrop(rec.b)
    if not location then
        if rec.m == "t" or rec.m == "a" then
            location = learned(rec, prof)
        elseif rec.src and not (Addon.ProfGuide and Addon.ProfGuide.Sources) then
            return
        elseif rec.src then
            local lines, _, sources = Addon.ProfGuide.Sources(rec)
            local drops, zones = {}, {}
            local name, zone = sources[1] and sources[1].name, sources[1] and sources[1].zone
            for i, source in ipairs(sources) do
                if source.kind == "world" then lines[i] = L.PLAN_SRC_WORLD end
                if source.kind == "vendor" and #sources > 1 and source.name then
                    lines[i] = source.name .. (source.zone and " (" .. source.zone .. ")" or "")
                end
                if source.kind == "drop" and source.name then
                    if source.name ~= name or not source.zone then name = nil end
                    if source.zone ~= zone then zone = nil end
                    zones[#zones + 1] = source.zone
                    drops[#drops + 1] = source.name
                end
            end
            if #drops > 1 and #drops == #lines then
                if name then
                    location = L.PLAN_SRC_DROPS_FROM:format(name .. " (" .. table.concat(zones, ", ") .. ")")
                elseif zone then
                    location = L.PLAN_SRC_DROPS_FROM:format(table.concat(drops, ", ") .. " (" .. zone .. ")")
                else
                    for i, source in ipairs(sources) do
                        if source.zone then drops[i] = source.name .. " (" .. source.zone .. ")" end
                    end
                    location = L.PLAN_SRC_DROPS_FROM:format(table.concat(drops, ", "))
                end
            elseif #lines > 0 then
                location = table.concat(lines, "\n")
            end
        end
    end
    if not location and rec.b and Addon.ProfessionData and Addon.ProfessionData.items then
        local book = Addon.ProfessionData.items[rec.b]
        if book and book[1] then location = book[1] .. "  ·  " .. L.PLAN_SRC_SHORT_unknown end
    end
    recipeLocations[item] = location or false
    return location
end

-- Where an enchant comes from, as steps of { title, detail }. Only what the data says: an
-- enchant with nothing listed says its source is not confirmed.
function Ench.Route(row)
    if not row then return {} end
    checkRecipes()
    if routes[row] then return routes[row] end
    row.unknown = nil
    local steps = {}
    local mine = sideOf()
    local rec, prof = recipeFor(row.spell, row.item)
    local rep, listed = nil, {}
    local sided = false
    for _, src in ipairs(row.src) do
        if src.side and src.side == mine then sided = true end
    end
    for _, src in ipairs(row.src) do
        -- the Zul'Gurub head and leg enchants are quest rewards there: the quest is the source
        local skip = (src.kind == "drop" and src.a == "Enchants")
            or (src.side and mine and src.side ~= mine and (sided or src.kind == "vendor"))
        if src.kind == "rep" then rep = src
        elseif not skip then listed[#listed + 1] = src end
    end
    local function add(list, src)
        local st = step(src, src.kind == "vendor" and rep or nil)
        if st then
            list[#list + 1] = st
            if src.kind == "vendor" then rep = nil end
        end
    end
    if row.formula then
        -- an enchanting formula: where the formula is learned, then an enchanter casts it
        local where = {}
        for _, src in ipairs(listed) do
            if src.kind ~= "craft" then add(where, src) end
        end
        if rep then where[#where + 1] = step(rep) end
        -- nothing listed: the Professions data may know (trainer-taught formulas, mostly)
        if #where == 0 and rec then
            local title, detail = learned(rec, prof or L.ENCH_CAST)
            if title then where[1] = { title, detail } end
        end
        if #where == 0 then
            where[1] = { L.PLAN_SRC_SHORT_unknown, "" }
            row.unknown = true
        end
        local lines, seen, trash = {}, {}, nil
        for _, pair in ipairs(where) do
            local title, detail = pair[1], pair[2]
            local text = title
            if title ~= L.PLAN_SRC_WORLD and detail ~= "" then text = text .. "  ·  " .. detail end
            if not seen[text] then
                if title == L.ENCH_DROP_TRASH and trash then
                    lines[trash] = lines[trash] .. " / " .. detail
                else
                    lines[#lines + 1] = text
                    if title == L.ENCH_DROP_TRASH then trash = #lines end
                end
                seen[text] = true
            end
        end
        local heading = rec and (rec.m == "a" or rec.m == "t") and Addon.Tr("How to learn it") or L.ENCH_FORMULA
        steps[1] = { heading, table.concat(lines, "\n") }
        local skill = rec and rec.k and rec.k[1]
        steps[2] = { skill and L.ENCH_CAST_SKILL:format(skill) or L.ENCH_CAST, L.ENCH_CAST_SUB }
    else
        for _, src in ipairs(listed) do
            if src.kind == "craft" then
                local where = Gear.RecipeLocation(row.item)
                if where then steps[#steps + 1] = { L.PLAN_SRC_RECIPE, where } end
                local skill = rec and rec.k and rec.k[1]
                local what = (prof or src.a or "?") .. (skill and (" (" .. skill .. ")") or "")
                steps[#steps + 1] = { L.PLAN_SRC_CRAFT:format(Addon.TrText(what)), "" }
            else
                add(steps, src)
            end
        end
        if rep then steps[#steps + 1] = step(rep) end
        if #steps == 0 then
            steps[1] = { L.PLAN_SRC_SHORT_unknown, "" }
            row.unknown = true
        end
    end
    routes[row] = steps
    return steps
end

-- whether the data says where it comes from
function Ench.Known(row)
    Ench.Route(row)
    return not row.unknown
end

-- the source in one short line
function Ench.SourceText(row)
    local steps = Ench.Route(row)
    if row.formula then
        return steps[2][1] .. "  ·  " .. steps[1][2]:match("^[^\n]+")
    end
    local first = steps[1]
    if first and first[1] == L.PLAN_SRC_RECIPE then return first[2]:match("^[^\n]+") end
    return first and first[1] or ""
end

local function activeList(charKey)
    local all, at = Gear.Lists(charKey)
    return all and all[at]
end

-- the picks of the Wowhead Forever class guides, per class and spec
function Ench.GuidePick(group, charKey)
    local class, spec = Gear.ClassOf(charKey) or myClass(), Gear.SpecOf(charKey)
    local key = tostring(class) .. ":" .. tostring(spec)
    local picks = Gear.EnchantGuide and Gear.EnchantGuide[key]
    local plan = activeList(charKey)
    local raid = plan and plan.raidTemplate and Gear.RaidEnchantGuide and Gear.RaidEnchantGuide[key]
    local pick = group and ((raid and raid[group.key]) or (picks and picks[group.key]))
    if not pick and group and group.key == "offhand" then
        pick = (raid and raid.mainhand) or (picks and picks.mainhand)
    end
    if type(pick) ~= "table" then pick = { pick } end
    return pick
end
local function isGuidePick(row, picks)
    for _, spell in ipairs(picks or {}) do
        if spell == row.spell then return true end
    end
    return false
end
Ench.IsGuidePick = function(row, group, charKey) return isGuidePick(row, Ench.GuidePick(group, charKey)) end

-- A raid set can use a different enchant on its chosen item.
function Ench.SimPick(group, charKey, item)
    local class, spec = Gear.ClassOf(charKey) or myClass(), Gear.SpecOf(charKey)
    local key = tostring(class) .. ":" .. tostring(spec)
    local set = Gear.SimsSets and Gear.SimsSets[key]
    local raid = Gear.SimsRaidSets and Gear.SimsRaidSets[key]
    local ids = raid and group and raid.items[group.key]
    local plan = activeList(charKey)
    local variant = plan and Gear.SimVariant(key, plan.raidTemplate, plan.simVariant)
    if variant then
        set = variant
    elseif ids and item and (not plan or plan.raidTemplate ~= false) and (ids[1] == item or Gear.FactionTwin[ids[1]] == item) then
        set = raid
    end
    local effect = set and set.enchants and group and set.enchants[group.key]
    local rows = effect and BY_EFFECT[effect]
    for _, row in ipairs(rows or {}) do
        if row.slots[group.key] and Ench.Known(row) then return row, variant end
    end
    for _, row in ipairs(rows or {}) do
        if row.slots[group.key] then return row, variant end
    end
    return nil
end

local function slotKey(group, index)
    return group.key .. ((index or 1) > 1 and tostring(index) or "")
end

function Ench.PlannedSpell(group, index, charKey)
    local l = activeList(charKey)
    return l and l.enchants and l.enchants[slotKey(group, index)] or nil
end

-- the enchant planned for a slot: only with an item there that it can go on
function Ench.Planned(group, index, charKey)
    local row = BY_SPELL[Ench.PlannedSpell(group, index, charKey) or 0]
    if not row then return nil end
    local item = Gear.SlotPick(group, index or 1, charKey)
    if not item or not Ench.Fits(row, group, item, Gear.ClassOf(charKey)) then return nil end
    return row
end

function Ench.Set(group, index, spell, charKey, quiet)
    local l = activeList(charKey)
    if not l then return end
    if spell then
        local row = BY_SPELL[spell]
        if not (row and row.slots[group.key]) then return end
    end
    l.enchants = l.enchants or {}
    l.enchants[slotKey(group, index)] = spell or nil
    if not quiet then
        if (not charKey or charKey == FDJ.charKey) and Gear.MarkAuto then Gear.MarkAuto(false) end
        FDJ:Emit("FDJ_WISHES")
    end
end

-- the enchant on what you wear now, read from the item's link
function Ench.Worn(slot, unit)
    local link = GetInventoryItemLink and GetInventoryItemLink(unit or "player", slot)
    if type(link) ~= "string" or (FDJ.Secret and FDJ.Secret(link)) then return nil end
    local effect = tonumber(link:match("item:%d+:(%d+)"))
    local rows = effect and BY_EFFECT[effect]
    if not rows then return nil end
    for _, g in ipairs(Gear.GROUPS) do
        for _, s in ipairs(g.slots) do
            if s == slot then
                for _, row in ipairs(rows) do
                    if row.slots[g.key] then return row end
                end
            end
        end
    end
    return rows[1]
end

-- Every option for a slot with its points, the best first. Enchants whose effect has no stats
-- to count (procs and the like) can't be measured by the weights: there the Wowhead guide's
-- pick for the spec is taken as the best (the first one listed that fits the item), or with no
-- guide pick, the enchant from the matching WoWSims set.
function Ench.Ranked(group, index, charKey, weights)
    index = index or 1
    local item = Gear.SlotPick(group, index, charKey)
    local class = Gear.ClassOf(charKey) or myClass()
    weights = weights or Measure.StatValues(class, Gear.SpecOf(charKey))
    local slot = group.slots[index] or group.slots[1]
    local picks = Ench.GuidePick(group, charKey)
    local simPick, variant = Ench.SimPick(group, charKey, item)
    local list = {}
    for i, row in ipairs(Ench.For(group, index, charKey, item)) do
        list[#list + 1] = { row = row, value = Ench.Value(row, weights, item, slot, class), guide = isGuidePick(row, picks),
            sim = simPick ~= nil and row.effect == simPick.effect, at = i }
    end
    table.sort(list, function(a, b)
        if a.value ~= b.value then return a.value > b.value end
        if a.guide ~= b.guide then return a.guide end
        if a.sim ~= b.sim then return a.sim end
        return a.at < b.at
    end)
    -- the best: never one whose source is not confirmed, unless a guide picks it
    local best
    local bySpell = {}
    for _, e in ipairs(list) do bySpell[e.row.spell] = e end
    if variant and simPick then best = bySpell[simPick.spell] end
    for _, spell in ipairs(picks or {}) do
        if best then break end
        local e = bySpell[spell]
        if e then
            if not Ench.Scored(e.row) then best = e end
            break
        end
    end
    if not best and (not picks or #picks == 0) then
        for _, e in ipairs(list) do
            if e.sim and not Ench.Scored(e.row) then best = e break end
        end
    end
    if not best then
        for _, e in ipairs(list) do
            if e.value <= 0 and not e.guide then break end
            if e.guide or Ench.Known(e.row) then best = e break end
        end
    end
    if best then best.best = true end
    return list, best
end

function Ench.Best(group, index, charKey, weights)
    local _, best = Ench.Ranked(group, index, charKey, weights)
    return best and best.row or nil
end

-- the best enchant on every slot that has an item (and, unless replace, no enchant yet)
function Ench.FillBest(charKey, replace, quiet)
    local n = 0
    for _, g in ipairs(Gear.GROUPS) do
        if not g.optional then
            for i = 1, #g.slots do
                if Gear.SlotPick(g, i, charKey) and (replace or not Ench.Planned(g, i, charKey)) then
                    local row = Ench.Best(g, i, charKey)
                    if row then
                        Ench.Set(g, i, row.spell, charKey, true)
                        n = n + 1
                    end
                end
            end
        end
    end
    if (not charKey or charKey == FDJ.charKey) and Gear.MarkAuto then Gear.MarkAuto(false) end
    if not quiet then FDJ:Emit("FDJ_WISHES") end
    return n
end

-- a plan's enchants in its export text: "enchants=head:15402,legs:15402"
function Ench.ToText(l)
    local parts = {}
    for _, g in ipairs(Gear.GROUPS) do
        for i = 1, #g.slots do
            local spell = l.enchants and l.enchants[slotKey(g, i)]
            if spell and BY_SPELL[spell] then parts[#parts + 1] = slotKey(g, i) .. ":" .. spell end
        end
    end
    return #parts > 0 and ("enchants=" .. table.concat(parts, ",")) or nil
end

function Ench.FromText(body, l)
    local text = body and body:match("enchants=([%w:,]+)")
    if not (text and l) then return 0 end
    local n = 0
    for key, spell in text:gmatch("(%a+%d?):(%d+)") do
        spell = tonumber(spell)
        if BY_SPELL[spell] then
            l.enchants = l.enchants or {}
            l.enchants[key] = spell
            n = n + 1
        end
    end
    return n
end

function Ench.Copy(map)
    if type(map) ~= "table" then return nil end
    local out = {}
    for k, v in pairs(map) do out[k] = v end
    return out
end

-- the game's own tooltip for it, then where it comes from
function Ench.Tip(owner, row, anchor)
    if not row then return end
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    local shown = false
    if row.item and C_Item.GetItemInfo(row.item) then
        shown = pcall(GameTooltip.SetItemByID, GameTooltip, row.item)
    elseif not row.item and GameTooltip.SetSpellByID then
        local known = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(row.spell)
        if known then shown = pcall(GameTooltip.SetSpellByID, GameTooltip, row.spell) end
    end
    if not shown or GameTooltip:NumLines() == 0 then
        GameTooltip:SetText(Addon.TrText(Ench.Name(row)), 1, 1, 1)
        GameTooltip:AddLine(Addon.TrText(Ench.Text(row)), 0.1, 1, 0.1, true)
    end
    GameTooltip:AddLine(" ")
    for _, st in ipairs(Ench.Route(row)) do
        GameTooltip:AddLine(Addon.TrText(st[1]), 1, 0.82, 0, true)
        if st[2] and st[2] ~= "" then GameTooltip:AddLine(Addon.TrText(st[2]), 0.8, 0.8, 0.8, true) end
    end
    if row.later then GameTooltip:AddLine(L.ENCH_LATER, 0.6, 0.6, 0.6, true) end
    if not Ench.Scored(row) then GameTooltip:AddLine(L.ENCH_NOT_SCORED, 0.6, 0.6, 0.6, true) end
    GameTooltip:Show()
end
