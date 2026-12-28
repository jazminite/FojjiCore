local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.Codex and Addon.Codex.In) then return end
local FDJ = Addon.DJ
local Codex = Addon.Codex
local In, ui = Codex.In, Codex.UI
local Loot = In.Loot
local Tr = Addon.Tr
local Find = {}
Codex.Find = Find

local PLACES = 6

function Find.Clean(text)
    if type(text) ~= "string" then return "" end
    if not text:find("[^%w ]") then return (text:lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")) end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("\226\128\153", ""):gsub("['`]", "")
    text = text:lower()
    text = text:gsub("\208([\144-\175])", function(c)
        local b = c:byte()
        if b < 160 then return "\208" .. string.char(b + 32) end
        return "\209" .. string.char(b - 32)
    end):gsub("\208\129", "\208\181"):gsub("\209\145", "\208\181")
    text = text:gsub("\195([\128-\150\152-\158])", function(c) return "\195" .. string.char(c:byte() + 32) end)
    return (text:gsub("[%-%.,:;!%?%(%)/\"]", " "):gsub("\194\183", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end
local clean = Find.Clean

local SKIP = { of = true, the = true, ["and"] = true, from = true, ["in"] = true, at = true, with = true, ["for"] = true, to = true, a = true, by = true }
local ALIAS = { honoured = "honored", honour = "honor", armour = "armor", grey = "gray", defence = "defense" }
for british, american in pairs({ honoured = "honored", honour = "honor", armour = "armor", defence = "defense" }) do ALIAS[american] = british end
local SLOT_WORDS = {
    INVTYPE_HEAD = "head helm helmet hat", INVTYPE_NECK = "neck necklace amulet", INVTYPE_SHOULDER = "shoulder shoulders", INVTYPE_CLOAK = "back cloak cape",
    INVTYPE_CHEST = "chest robe", INVTYPE_ROBE = "chest robe", INVTYPE_WRIST = "wrist bracers", INVTYPE_HAND = "hands gloves", INVTYPE_WAIST = "waist belt",
    INVTYPE_LEGS = "legs leggings pants", INVTYPE_FEET = "feet boots", INVTYPE_FINGER = "ring finger", INVTYPE_TRINKET = "trinket",
    INVTYPE_WEAPON = "weapon one hand 1h", INVTYPE_WEAPONMAINHAND = "weapon main hand one hand 1h", INVTYPE_WEAPONOFFHAND = "weapon off hand offhand 1h",
    INVTYPE_2HWEAPON = "weapon two hand 2h", INVTYPE_SHIELD = "shield off hand offhand", INVTYPE_HOLDABLE = "off hand offhand held",
    INVTYPE_RANGED = "ranged weapon", INVTYPE_RANGEDRIGHT = "ranged weapon", INVTYPE_THROWN = "thrown ranged weapon", INVTYPE_RELIC = "relic", INVTYPE_TABARD = "tabard",
}
local WEAPON_WORDS = { [0] = "axe", "axe", "bow", "gun", "mace", "mace", "polearm spear", "sword", "sword", [10] = "staff", [13] = "fist", [15] = "dagger", [16] = "thrown", [18] = "crossbow", [19] = "wand" }
local ARMOUR_WORDS = { "cloth", "leather", "mail", "plate", [6] = "shield", [7] = "libram relic", [8] = "idol relic", [9] = "totem relic" }
local CLASS_WORDS = { [9] = "recipe pattern plans formula schematic", [12] = "quest item" }
local CAT_WORDS = { dungeons = "dungeon", fraids = "raid", rep = "reputation faction vendor", pvp = "pvp honor vendor", vendors = "vendor", world = "world boss", sets = "set" }

local nameHay, kindHay, draftText, draftHay = {}, {}, {}, {}
local function nameOf(id)
    local hit = nameHay[id]
    if hit then return hit end
    local text, loaded = In.searchName(id)
    if not text then return nil end
    if draftText[id] == text then
        if loaded then nameHay[id] = draftHay[id] end
        return draftHay[id]
    end
    local hay = " " .. clean(text)
    local known = Codex.Names and Codex.Names[id]
    if known and known:lower() ~= text then
        local other = clean(known)
        if other ~= hay:sub(2) then hay = hay .. "  " .. other end
    end
    draftText[id], draftHay[id] = text, hay
    if loaded then nameHay[id] = hay end
    return hay
end
local function kindOf(id)
    local hit = kindHay[id]
    if hit then return hit end
    local _, _, sub, loc, _, class, family = In.instant(id)
    loc = Loot.Slot(id) or loc
    local parts = { "", SLOT_WORDS[loc] or "" }
    if class == 2 then parts[#parts + 1] = WEAPON_WORDS[family] or ""
    elseif class == 4 and loc ~= "INVTYPE_CLOAK" then parts[#parts + 1] = ARMOUR_WORDS[family] or "" end
    parts[#parts + 1] = CLASS_WORDS[class] or ""
    if class == 15 and family == 5 then parts[#parts + 1] = "mount" end
    if Loot.tokens[id] then parts[#parts + 1] = "tier token" end
    local from = FDJ.LootSources[id] and FDJ.LootSources[id][1].boss
    if from and from.under then parts[#parts + 1] = clean(from.n) .. " quest reward" end
    parts[#parts + 1] = clean(type(sub) == "string" and sub or "")
    local label = loc and loc ~= "" and _G[loc]
    if type(label) == "string" then parts[#parts + 1] = clean(label) end
    hit = " " .. table.concat(parts, " ")
    kindHay[id] = hit
    return hit
end
local listHay, secHay = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local function hayOfList(list, cat)
    local hit = listHay[list]
    if hit then return hit end
    local parts = { clean(list.name), CAT_WORDS[cat] or "" }
    local d = list.dungeon or list.encounter
    if d then
        parts[#parts + 1] = clean(d.name)
        parts[#parts + 1] = clean(d.short)
        parts[#parts + 1] = clean(d.zone)
        if d.key == "brd" then parts[#parts + 1] = "brd" end
    end
    parts[#parts + 1] = clean(list.faction)
    for _, npc in ipairs(list.vendors or {}) do
        local n = Codex.Npcs and Codex.Npcs[npc]
        if n then parts[#parts + 1] = clean(n[1]) parts[#parts + 1] = clean(In.areaName(n[3])) end
    end
    hit = " " .. table.concat(parts, " ")
    listHay[list] = hit
    return hit
end
local function hayOfSec(sec, list, cat)
    local hit = secHay[sec]
    if hit then return hit end
    local parts = { hayOfList(list, cat), clean(sec.title) }
    if sec.trash then parts[#parts + 1] = "trash" end
    if sec.rank then parts[#parts + 1] = clean(sec.span) end
    local set = sec.set
    if set then
        for _, file in ipairs(set[2] and set[2] > 0 and In.classesFromMask(set[2]) or {}) do parts[#parts + 1] = clean(In.className(file)) end
    end
    hit = table.concat(parts, " ")
    secHay[sec] = hit
    return hit
end

local warm
function Find.Warm()
    if warm then return end
    warm = CreateFrame("Frame")
    local at = 1
    warm:SetScript("OnUpdate", function(self)
        if InCombatLockdown() then return end
        local list = Codex.Index()
        for i = at, math.min(#list, at + 199) do
            nameOf(list[i].id)
            kindOf(list[i].id)
        end
        at = at + 200
        if at > #list or not (ui.page and ui.page:IsVisible()) then
            self:SetScript("OnUpdate", nil)
            self:Hide()
        end
    end)
end

local function has(hay, word, loose)
    if not hay then return false end
    if hay:find(" " .. word, 1, true) then return 2 end
    return loose and #word >= 3 and hay:find(word, 1, true) and 1 or false
end
local function any(hay, forms, loose)
    if not hay then return false end
    local best = false
    for _, w in ipairs(forms) do
        local s = has(hay, w, loose)
        if s == 2 then return 2 end
        best = best or s
    end
    return best
end

local function distance(a, b, limit)
    local la, lb = #a, #b
    if math.abs(la - lb) > limit then return limit + 1 end
    local before, prev, row = nil, {}, nil
    for j = 0, lb do prev[j] = j end
    for i = 1, la do
        row = { [0] = i }
        local low = i
        local ca = a:byte(i)
        for j = 1, lb do
            local cb = b:byte(j)
            local v = math.min(prev[j] + 1, row[j - 1] + 1, prev[j - 1] + (ca == cb and 0 or 1))
            if before and j > 1 and ca == b:byte(j - 1) and a:byte(i - 1) == cb then v = math.min(v, before[j - 2] + 1) end
            row[j] = v
            if v < low then low = v end
        end
        if low > limit then return limit + 1 end
        before, prev = prev, row
    end
    return prev[lb]
end
Find.Distance = distance

local vocab
local function vocabulary()
    if vocab then return vocab end
    vocab = {}
    local seen = {}
    local function add(hay)
        for w in hay:gmatch("%S+") do
            if #w >= 3 and not seen[w] then seen[w] = true vocab[#vocab + 1] = w end
        end
    end
    local secs = {}
    for _, h in ipairs(Codex.Index()) do
        add(nameOf(h.id) or "")
        add(kindOf(h.id))
        if not secs[h.sec] then secs[h.sec] = true add(hayOfSec(h.sec, h.list, h.cat)) end
    end
    return vocab
end
function Find.Forget()
    vocab = nil
    listHay, secHay = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
end
function Find.Nearest(word)
    local n = #word
    if n < 4 then return nil end
    local limit = n >= 6 and 2 or 1
    local best, out = limit + 1, {}
    for _, w in ipairs(vocabulary()) do
        local d = distance(word, w, math.min(limit, best))
        if d > best and #w > n then d = distance(word, w:sub(1, n), math.min(limit, best)) + 0.5 end
        if d <= limit and (w:byte(1) == word:byte(1) or d <= 1) then
            if d < best then best, out = d, {} end
            if d == best and #out < 5 then out[#out + 1] = w end
        end
    end
    return #out > 0 and out or nil
end

local function formsOf(word)
    local forms = { word }
    if ALIAS[word] then forms[#forms + 1] = ALIAS[word] end
    return forms
end
function Find.Words(text)
    local out = {}
    for w in clean(text):gmatch("%S+") do if not SKIP[w] and (#w > 1 or w:byte() > 127) then out[#out + 1] = w end end
    return out
end
local function known(forms)
    local last
    for _, h in ipairs(Codex.Index()) do
        if any(nameOf(h.id), forms, true) or any(kindOf(h.id), forms) then return true end
        if h.sec ~= last then
            last = h.sec
            if any(hayOfSec(h.sec, h.list, h.cat), forms) then return true end
        end
    end
    return false
end

local RANK = { dungeons = 1, fraids = 1, world = 1, rep = 2, pvp = 2, vendors = 2, sets = 4 }
local function scan(text, forms)
    local best, order = {}, {}
    local last, where = nil, {}
    local phrase = clean(text)
    for at, h in ipairs(Codex.Index()) do
        if h.sec ~= last then
            last = h.sec
            local hay = hayOfSec(h.sec, h.list, h.cat)
            for i, f in ipairs(forms) do where[i] = any(hay, f) end
        end
        local name = nameOf(h.id)
        if not name then In.feed(h.id) end
        local score, named = 0, true
        for i, f in ipairs(forms) do
            local n = any(name, f, true)
            if n then score = score + (n == 2 and 12 or 8)
            else
                named = false
                if any(kindOf(h.id), f) then score = score + 4
                elseif where[i] then score = score + 2
                else score = nil break end
            end
        end
        if score then
            if named then
                score = score + 100
                if name:sub(2) == phrase then score = score + 100
                elseif name:sub(2, #phrase + 1) == phrase then score = score + 40
                elseif name:find(phrase, 1, true) then score = score + 20 end
            end
            local rank = RANK[h.cat] or 3
            local b = best[h.id]
            if not b then
                b = { id = h.id, hit = h, score = score, rank = rank, at = at }
                best[h.id] = b
                order[#order + 1] = b
            else
                if score > b.score then b.score = score end
                if rank < b.rank then b.hit, b.rank = h, rank end
            end
        end
    end
    table.sort(order, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.at < b.at
    end)
    return order
end

local CAT_NAME = { dungeons = "Dungeon", fraids = "Raid", rep = "Reputation", pvp = "PvP", vendors = "Vendor", world = "World boss", sets = "Item set" }
local function placeMeta(list, cat, sec)
    local dot = FDJ.Paint("dim", "  ·  ")
    local n
    if sec then
        n = #(sec.items or {})
        local kind = sec.set and Tr("Item set") or sec.level and list.name or (list.world and Tr("World boss")) or list.name
        return kind .. dot .. Codex.View.Count(n)
    end
    if list.dungeon and list.range then return Tr("Dungeon") .. dot .. Tr("Levels %d to %d"):format(list.range[1], list.range[2]) end
    if list.encounter then return Tr("Raid") .. dot .. (#list.encounter.bosses == 1 and Tr("1 boss") or Tr("%d bosses"):format(#list.encounter.bosses)) end
    return Tr(CAT_NAME[cat] or "")
end
local function places(text, forms)
    local out, seen, secs = {}, {}, {}
    local phrase = clean(text)
    local function add(title, own, list, cat, sec, si)
        local score = 0
        for _, f in ipairs(forms) do
            if any(own, f) then score = score + 10 elseif any(sec and hayOfSec(sec, list, cat) or hayOfList(list, cat), f) then score = score + 1 else return end
        end
        if score < 10 and not (not sec and list.vendors) then return end
        if own:sub(2) == phrase then score = score + 100 elseif own:sub(2, #phrase + 1) == phrase then score = score + 30 end
        out[#out + 1] = { title = title, list = list, cat = cat, sec = sec, score = score, at = #out, meta = placeMeta(list, cat, sec),
            onClick = function() Codex.GoTo({ list = list, cat = cat, si = si or 0, sec = sec }) end }
    end
    for _, h in ipairs(Codex.Index()) do
        local list, cat = h.list, h.cat
        if not seen[list] then
            seen[list] = true
            if not list.world and not list.sets then
                local d = list.dungeon
                add(list.name, " " .. clean(list.name) .. " " .. clean(d and d.short) .. (d and d.key == "brd" and " brd" or ""), list, cat)
            end
        end
        if not secs[h.sec] and h.sec.title and not h.sec.trash and (not list.vendors or h.sec.level or h.sec.rank) then
            secs[h.sec] = true
            local own = " " .. clean(h.sec.title)
            local mine = false
            for _, f in ipairs(forms) do if any(own, f) then mine = true break end end
            if mine and own:sub(2) ~= clean(list.name) then add(h.sec.title, own, list, cat, h.sec, h.si) end
        end
    end
    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.at < b.at
    end)
    while #out > PLACES do out[#out] = nil end
    return out
end

function Find.Resolve(hit)
    if hit.go then return hit end
    local all = Codex.SourcesOf(hit.id)
    local src, best
    if hit.cat ~= "sets" then
        for _, s in ipairs(all) do if s.sec == hit.sec then src = s break end end
        if not src then for _, s in ipairs(all) do if s.list == hit.list then src = s break end end end
    else
        best = In.bestSource(hit.id)
        src = best or all[1]
    end
    hit.src, hit.more = src, math.max(0, #all - 1)
    if best then hit.list, hit.cat, hit.sec, hit.si = best.list, best.cat, best.sec, best.si end
    hit.go = { list = hit.list, cat = hit.cat, si = hit.si, sec = hit.sec, id = hit.id }
    return hit
end
local function light(h) return { id = h.id, list = h.list, cat = h.cat, sec = h.sec, si = h.si, from = h.from } end

local function wishes(keep)
    local groups, byList, hits = {}, {}, {}
    local first = {}
    for at, h in ipairs(Codex.Index()) do
        if FDJ.char and FDJ.char.wishes and FDJ.char.wishes[h.id] then
            local b = first[h.id]
            local rank = RANK[h.cat] or 3
            if not b then first[h.id] = { id = h.id, hit = h, rank = rank, at = at } elseif rank < b.rank then b.hit, b.rank, b.at = h, rank, at end
        end
    end
    local rest = {}
    for id in pairs(FDJ.char and FDJ.char.wishes or {}) do
        if type(id) == "number" and not first[id] then rest[#rest + 1] = id end
    end
    table.sort(rest)
    local order = {}
    for _, b in pairs(first) do order[#order + 1] = b end
    table.sort(order, function(a, b) return a.at < b.at end)
    local function put(key, list, cat, title, hit)
        local g = byList[key]
        if not g then
            g = { sec = { title = title, items = { hit.id } }, list = list, cat = cat, hits = {} }
            if list and list.key then g.onClick = function() Codex.GoTo({ list = list, cat = cat, si = 0 }) end end
            byList[key] = g
            groups[#groups + 1] = g
        end
        g.hits[#g.hits + 1] = hit
        hits[#hits + 1] = hit
    end
    for _, b in ipairs(order) do
        local h = Find.Resolve(light(b.hit))
        if keep(h) then
            h.place = h.list.name
            put(h.list, h.list, h.cat, h.list.name, h)
        end
    end
    for _, id in ipairs(rest) do
        local all = Codex.SourcesOf(id)
        local s = all[1]
        local h = { id = id, sec = {}, src = s, more = math.max(0, #all - 1) }
        if keep(h) then put("other", nil, "wish", Tr("Other sources"), h) end
    end
    local big, loose = {}, {}
    for i, g in ipairs(groups) do
        g.at = i
        if #g.hits > 1 or g.cat == "wish" then big[#big + 1] = g else loose[#loose + 1] = g.hits[1] end
    end
    table.sort(big, function(a, b)
        if (a.cat == "wish") ~= (b.cat == "wish") then return b.cat == "wish" end
        if #a.hits ~= #b.hits then return #a.hits > #b.hits end
        return a.at < b.at
    end)
    if #loose > 0 then
        for _, h in ipairs(loose) do h.place = nil end
        big[#big + 1] = { sec = { title = Tr("One item each") }, hits = loose, loose = true }
    end
    return { hits = hits, groups = big, places = {} }
end

function Find.Run(query, keep)
    if query == "" then return wishes(keep) end
    local words = Find.Words(query)
    local forms = {}
    for i, w in ipairs(words) do forms[i] = formsOf(w) end
    local found = { hits = {}, groups = {}, places = {}, words = words }
    if #words == 0 then return found end
    local order = scan(query, forms)
    local spots = places(query, forms)
    if #order == 0 and #spots == 0 then
        local changed = false
        for i, f in ipairs(forms) do
            if not known(f) then
                local near = Find.Nearest(words[i])
                if near then forms[i], changed = near, true end
            end
        end
        if changed then
            local said, lit = {}, {}
            for i, f in ipairs(forms) do
                said[i] = f[1]
                for _, w in ipairs(f) do lit[#lit + 1] = w end
            end
            said = table.concat(said, " ")
            order, spots = scan(said, forms), places(said, forms)
            if #order > 0 or #spots > 0 then found.instead = said end
            found.words = lit
        end
        if #order == 0 and #spots == 0 and #forms > 1 then
            for _, f in ipairs(forms) do
                for i, p in ipairs(places(f[1], { f })) do if i <= 2 and #spots < PLACES then spots[#spots + 1] = p end end
            end
        end
    end
    for _, b in ipairs(order) do
        if keep(b.hit) then found.hits[#found.hits + 1] = light(b.hit) end
    end
    found.places = spots
    found.groups[1] = { hits = found.hits }
    return found
end
