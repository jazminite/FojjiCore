local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ and Addon.DJ.Kit) then return end
local FDJ = Addon.DJ
local Kit, C = FDJ.Kit, FDJ.Colors
local RGB = Kit.RGB

-- The Codex: every list of loot in one place, laid out like a loot table. Dungeons come from the
-- Dungeon Journal; reputation, honour and vendor lists say what each item costs and the standing or
-- rank it needs. Opening one of those vendors in game updates its list with what it really sells.
local Codex = {}
Addon.Codex = Codex

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local function mySide() return UnitFactionGroup and UnitFactionGroup("player") or nil end

-- What a vendor was seen selling is kept small: an item sold for money alone is just its price, and
-- one with other costs is a line "price^value`icon`name~...^item:value,...". Older saves hold a
-- table per item ({ id, nil, nil, price, currencies, items }); those are read as they are and
-- rewritten the first time the store is opened. Reading gives the table back.
local store
do
local NONE = {}
local function costPack(e)
    if type(e) ~= "table" then return e end
    local price = type(e[4]) == "number" and e[4] or 0
    local cur, items = e[5] or NONE, e[6] or NONE
    if #cur == 0 and #items == 0 then return price end
    local a, b = {}, {}
    for i, c in ipairs(cur) do
        local tex, name = c[3], c[4]
        if type(c[2]) ~= "number" or (type(tex) ~= "number" and type(tex) ~= "string") then return e end
        if name ~= nil and type(name) ~= "string" then return e end
        local texText = type(tex) == "number" and ("#" .. tex) or tex
        -- a name or path holding one of the marks stays as a table
        if (texText .. (name or "")):find("[%^~`]") then return e end
        a[i] = c[2] .. "`" .. texText .. "`" .. (name or "")
    end
    for i, c in ipairs(items) do
        if type(c[1]) ~= "number" or type(c[2]) ~= "number" then return e end
        b[i] = c[1] .. ":" .. c[2]
    end
    return price .. "^" .. table.concat(a, "~") .. "^" .. table.concat(b, ",")
end
local function costRead(id, v)
    if type(v) == "table" then return v end
    if type(v) == "number" then return { id, nil, nil, v, NONE, NONE } end
    if type(v) ~= "string" then return nil end
    local price, a, b = v:match("^([^%^]*)%^([^%^]*)%^([^%^]*)$")
    if not price then return nil end
    local cur, items = {}, {}
    for part in a:gmatch("[^~]+") do
        local value, tex, name = part:match("^([^`]*)`([^`]*)`(.*)$")
        if value then
            if tex:sub(1, 1) == "#" then tex = tonumber(tex:sub(2)) end
            cur[#cur + 1] = { 0, tonumber(value), tex, name ~= "" and name or nil }
        end
    end
    for cid, value in b:gmatch("(%d+):([%d%.%-]+)") do items[#items + 1] = { tonumber(cid), tonumber(value) } end
    return { id, nil, nil, tonumber(price) or 0, cur, items }
end
local tidied = false
function store()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.codex = FojjiCoreDB.codex or {}
    local s = FojjiCoreDB.codex
    s.seen = s.seen or {}
    if not tidied then
        tidied = true
        for _, rec in pairs(s.seen) do
            if type(rec) == "table" and type(rec.items) == "table" then
                for id, e in pairs(rec.items) do
                    if type(e) == "table" then rec.items[id] = costPack(e) end
                end
            end
        end
        -- a finished /fc codex scan is only kept for a week
        if type(s.scan) == "table" and (tonumber(s.scan.t) or 0) < time() - 7 * 86400 then s.scan = nil end
    end
    return s
end
Codex.CostPack, Codex.CostRead = costPack, costRead
end

---------------------------------------------------------------- the lists

-- a rare boss's name carries a small tag
function Codex.SecTitle(sec)
    if sec.sourceLabel then return sec.title .. "  |cffa9b4c8" .. sec.sourceLabel .. "|r" end
    return sec.rare and (sec.title .. "  |cffa9b4c8" .. Addon.Tr("Rare") .. "|r") or sec.title
end

-- dungeons come straight from the journal, a section per boss
local dungeonLists
local function buildDungeons()
    if dungeonLists then return dungeonLists end
    dungeonLists = {}
    local list = {}
    for _, d in ipairs(FDJ.Dungeons or {}) do list[#list + 1] = d end
    table.sort(list, function(a, b) return (a.range and a.range[1] or 0) < (b.range and b.range[1] or 0) end)
    local halves = {}
    for _, d in ipairs(list) do
        for _, half in ipairs(halves[d.key] or { { nil } }) do
            local sections, face = {}, nil
            for _, boss in ipairs(d.bosses or {}) do
                if boss.loot and #boss.loot > 0 and (not half[1] or boss.f == half[1]) then
                    local odds = {}
                    for i, id in ipairs(boss.loot) do odds[id] = boss.odds and boss.odds[i] end
                    sections[#sections + 1] = { title = boss.n, items = boss.loot, odds = odds, face = boss.face, lv = boss.lv,
                        rare = boss.rare, icon = boss.icon, boss = (boss.icon and not boss.face) or nil }
                    face = boss.face or face
                end
            end
            for _, x in ipairs(not half[1] and d.extras or {}) do
                local odds = {}
                for i, id in ipairs(x.loot) do odds[id] = x.odds and x.odds[i] end
                sections[#sections + 1] = { title = x.n, items = x.loot, odds = odds, icon = x.icon, boss = true, summoned = x.summoned, sourceLabel = x.sourceLabel }
            end
            if d.trash and #d.trash > 0 then table.insert(sections, 1, { title = "Trash", items = d.trash, trash = true }) end
            if #sections > 0 then
                dungeonLists[#dungeonLists + 1] = { key = "dj_" .. d.key .. (half[2] and ("_" .. half[2]:lower()) or ""),
                    name = FDJ.DungeonTitle(d) .. (half[2] and (": " .. half[2]) or ""), range = d.range, sections = sections,
                    dungeon = d, face = half[2] and face or nil }
            end
        end
    end
    return dungeonLists
end

local function categories()
    local out = { { key = "dungeons", name = "Dungeons", lists = buildDungeons() } }
    if Codex.ForeverRaids and #Codex.ForeverRaids > 0 then out[#out + 1] = { key = "fraids", name = "Raids", lists = Codex.ForeverRaids } end
    for _, cat in ipairs(Codex.Data or {}) do
        if cat.key == "world" and not cat.merged then
            local secs = {}
            -- creature faces for the rail (display IDs not checked in game)
            local FACE = { wb_azuregos = 11460, wb_kazzak = 12449, wb_ysondre = 15364, wb_lethon = 15365, wb_emeriss = 15366, wb_taerar = 15363 }
            for _, l in ipairs(cat.lists) do secs[#secs + 1] = { title = l.name, items = l.items, odds = l.odds, face = FACE[l.key] } end
            cat.merged = { { key = "world_all", name = "World bosses", sections = secs, world = true } }
        end
        out[#out + 1] = cat.merged and { key = cat.key, name = cat.name, lists = cat.merged } or cat
    end
    return out
end

local allClasses = false
function Codex.AllClasses(on)
    allClasses = on and true or false
    if FojjiCoreDB and FojjiCoreDB.codex then FojjiCoreDB.codex.allClasses = allClasses end
    if Codex.ForgetIndex then Codex.ForgetIndex() end
    if Codex.Refresh then Codex.Refresh() end
end
local function myClassBit()
    local _, _, id = UnitClass("player")
    return type(id) == "number" and 2 ^ (id - 1) or 0
end
local function forMe(mask)
    if allClasses or not mask or mask == 0 then return true end
    local bit = myClassBit()
    return bit == 0 or math.floor(mask / bit) % 2 == 1
end

-- the data keeps Wowhead's standing (4 Friendly to 7 Exalted); the game counts one higher
local STANDING_TONE = { [4] = C.text, [5] = C.good, [6] = { 0.36, 0.62, 1 }, [7] = { 0.73, 0.52, 1 }, [8] = C.amber }
local STANDING_NAME = { [4] = "Neutral", [5] = "Friendly", [6] = "Honored", [7] = "Revered", [8] = "Exalted" }
local function standingLabel(level)
    local g = _G["FACTION_STANDING_LABEL" .. level]
    return type(g) == "string" and g ~= "" and not g:find("^FACTION") and g or STANDING_NAME[level] or ("Standing " .. level)
end
Codex.StandingLabel = standingLabel
local function needLevel(e) return e and (e[2] or 0) > 0 and e[2] + 1 or nil end

local bySlot
-- long lists with no standing to split by (honour gear) are split by kind of item instead
local SLOT_GROUP = {
    INVTYPE_NECK = 6, INVTYPE_FINGER = 6, INVTYPE_TRINKET = 7, INVTYPE_CLOAK = 5,
    INVTYPE_SHIELD = 8, INVTYPE_HOLDABLE = 8, INVTYPE_RELIC = 8, INVTYPE_TABARD = 9,
}
local ARMOUR_GROUP = { [1] = 1, [2] = 2, [3] = 3, [4] = 4 }
local GROUP_NAME = { [0] = "Weapons", "Cloth", "Leather", "Mail", "Plate", "Cloaks", "Necks and rings", "Trinkets",
    "Shields, off-hands and relics", "Tabards", "Everything else" }
local function groupOf(id)
    if not (C_Item and C_Item.GetItemInfoInstant) then return 10 end
    local _, _, _, loc, _, classID, subID = C_Item.GetItemInfoInstant(id)
    if SLOT_GROUP[loc] then return SLOT_GROUP[loc] end
    if classID == 2 then return 0 end
    if classID == 4 and ARMOUR_GROUP[subID] then return ARMOUR_GROUP[subID] end
    return 10
end
bySlot = function(items, info, live)
    local groups, order = {}, {}
    for _, id in ipairs(items) do
        local k = groupOf(id)
        local g = groups[k]
        if not g then
            g = { key = k, title = GROUP_NAME[k], items = {}, info = info, live = live }
            groups[k] = g
            order[#order + 1] = g
        end
        g.items[#g.items + 1] = id
    end
    table.sort(order, function(a, b) return a.key < b.key end)
    if #order == 1 then order[1].title = nil end
    return order
end

-- a list as sections of items: { title, items = {ids}, info = {[id] = {...}} }
local function sectionsOf(list)
    if list.sections then return list.sections end
    if list.sets then
        local out, named = {}, {}
        for _, set in ipairs(list.sets) do
            -- an older copy of a set this game remade is left out
            local any = false
            for _, id in ipairs(set[3]) do if not Codex.IsGone(id) then any = true break end end
            if any and not named[set[1]] and Codex.SetFits(set) then
                out[#out + 1] = { title = set[1], items = set[3], set = set, n = #out + 1 }
            end
            named[set[1]] = true
        end
        -- grouped by class, then by armour for sets anyone can wear
        for _, sec in ipairs(out) do sec.group = Codex.SetGroup and Codex.SetGroup(sec.set, list.key) or { 999, "" } end
        table.sort(out, function(a, b)
            if a.group[1] ~= b.group[1] then return a.group[1] < b.group[1] end
            return a.n < b.n
        end)
        return out
    end
    -- a vendor list: what we know of, then anything its vendors were seen selling in game
    local seen = store().seen
    local items, have, info = {}, {}, {}
    for _, e in ipairs(list.items or {}) do
        local id = type(e) == "table" and e[1] or e
        if not have[id] then have[id] = true items[#items + 1] = id end
        if type(e) == "table" then info[id] = e end
    end
    local live = {}
    for _, npc in ipairs(list.vendors or {}) do
        local s = seen[npc]
        if s and s.items then
            for id, cost in pairs(s.items) do
                if not have[id] then have[id] = true items[#items + 1] = id end
                local read, known = Codex.CostRead(id, cost), info[id]
                if type(read) == "table" and known and (known[2] or known[3]) and not (read[2] or read[3]) then
                    read = { read[1], known[2], known[3], read[4], read[5], read[6] }
                end
                live[id] = read
            end
        end
    end
    if list.odds then return { { items = items, info = info, live = live, odds = list.odds } } end
    if list.key == "pvp_a" or list.key == "pvp_h" then
        local honour = Codex.HonourSections(items, info, live)
        if honour then return honour end
    end
    -- group by what each item needs, lowest first, like the vendor's own tiers
    local groups, order = {}, {}
    for _, id in ipairs(items) do
        local e = info[id]
        local key, title
        if needLevel(e) then
            key, title = needLevel(e), standingLabel(needLevel(e))
        elseif e and (e[3] or 0) > 0 then
            key, title = 100 + e[3], Addon.Tr("Rank %d"):format(e[3])
        elseif e or live[id] then
            key, title = 0, "No requirement"
        else
            key, title = 1000, "Not priced yet"
        end
        local g = groups[key]
        if not g then
            g = { key = key, title = title, level = key < 100 and key > 0 and key or nil, unpriced = key == 1000, standing = true, items = {}, info = info, live = live }
            groups[key] = g
            order[#order + 1] = g
        end
        g.items[#g.items + 1] = id
    end
    table.sort(order, function(a, b) return a.key < b.key end)
    -- honour gear: by how it's bought and the rank it needs, each split by kind
    if #items > 30 and order[1].key == 0 and (#order == 1 or (#order == 2 and order[2].key == 1000)) then
        local honour = Codex.HonourSections and Codex.HonourSections(items, info, live)
        if honour then return honour end
    end
    if #order == 1 and #items > 30 then return bySlot(items, info, live) end
    if #order == 1 then order[1].title = nil end
    return order
end
Codex.SectionsOf = sectionsOf

---------------------------------------------------------------- what things cost and need

local function coins(c)
    if not c or c <= 0 then return nil end
    -- copper is left off once there's gold
    if c >= 10000 then c = c - c % 100 end
    return Addon.Money(c, 12)
end
local function iconText(tex, n)
    return (tex and ("|T" .. tex .. ":14:14:0:0|t ") or "") .. tostring(n)
end
local HONOUR = 1792
local function num(n)
    if BreakUpLargeNumbers then return BreakUpLargeNumbers(n) end
    return tostring(n)
end
-- a currency the game knows by name (Merchant's Favor): its icon and how much you have
local curCache = {}
local function currencyByName(name)
    local hit = curCache[name]
    if hit then return hit[1], hit[2] end
    local tex, qty = nil, nil
    local learnt = store().icons and store().icons[name]
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyListSize and C_CurrencyInfo.GetCurrencyListInfo then
        for i = 1, C_CurrencyInfo.GetCurrencyListSize() or 0 do
            local ok, d = pcall(C_CurrencyInfo.GetCurrencyListInfo, i)
            if ok and type(d) == "table" and d.name == name and not d.isHeader then
                tex, qty = d.iconFileID, d.quantity
                break
            end
        end
    end
    tex = tex or learnt
    curCache[name] = { tex, qty }
    return tex, qty
end
Codex.CurrencyByName = currencyByName
local SHORT = { ["Merchant's Favor"] = "Favor" }
local function currencyTexture(c)
    local tex = c[3]
    if not tex and c[1] and c[1] > 0 and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local info = C_CurrencyInfo.GetCurrencyInfo(c[1])
        tex = info and info.iconFileID
    end
    if not tex and c[4] then tex = currencyByName(c[4]) end
    return tex
end
local function currencyPart(c)
    if c[1] == HONOUR then return FDJ.Paint(C.amber, Addon.Tr("%s Honour"):format(num(c[2]))) end
    local tex = currencyTexture(c)
    if tex then return iconText(tex, num(c[2])) end
    return num(c[2]) .. (c[4] and (" " .. (SHORT[c[4]] or c[4])) or "")
end
-- e = { id, standing, rank, money, { {currency, amount, icon, name}... }, { {item, count}... } }
local function costText(e)
    if not e then return nil end
    local parts = {}
    local m = coins(e[4])
    if m then parts[#parts + 1] = m end
    for _, c in ipairs(e[5] or {}) do parts[#parts + 1] = currencyPart(c) end
    for _, it in ipairs(e[6] or {}) do
        local tex = C_Item.GetItemIconByID(it[1])
        parts[#parts + 1] = iconText(tex, num(it[2]))
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "   ")
end
Codex.CostText = costText
local function needText(e)
    if not e then return nil end
    local level = needLevel(e)
    if level then return FDJ.Paint(STANDING_TONE[level] or C.text, standingLabel(level)) end
    if e[3] and e[3] > 0 then return Addon.Tr("Rank %d"):format(e[3]) end
    return nil
end
-- PvP ranks by name, for "Requires Knight-Lieutenant" on an item
local RANKS
local function rankNamed(what)
    if not RANKS then
        RANKS = {}
        for i = 1, 20 do
            for sex = 0, 1 do
                local n = _G[("PVP_RANK_%d_%d"):format(i, sex)]
                if type(n) == "string" and n ~= "" then RANKS[n] = true end
            end
        end
    end
    return RANKS[what]
end
-- when the list doesn't say, the item itself does ("Requires Argent Dawn - Honored", "Requires Sergeant")
local needCache = {}
local function needFromItem(itemID)
    local hit = needCache[itemID]
    if hit ~= nil then return hit or nil end
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if not ok or type(data) ~= "table" or not data.lines or #data.lines < 2 then return Codex.Ranks and Codex.Ranks[itemID] or nil end
    local found = false
    local pat = type(ITEM_REQ_REPUTATION) == "string" and ("^" .. ITEM_REQ_REPUTATION:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$")
    local req = type(ITEM_REQ_SKILL) == "string" and ("^" .. ITEM_REQ_SKILL:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$")
    for i = 2, #data.lines do
        local line = data.lines[i]
        local text = line.leftText
        if type(text) == "string" and not secret(text) then
            local _, standing
            if pat then _, standing = text:match(pat) end
            if standing then found = standing break end
            -- a PvP rank, red when the game says you don't have it
            local what = req and text:match(req)
            if what and rankNamed(what) then
                local c = line.leftColor
                local red = c and type(c.r) == "number" and not secret(c.r) and c.r > 0.9 and c.g < 0.2
                found = FDJ.Paint(red and C.bad or C.text, what)
                break
            end
        end
    end
    -- the rank checked in game, when the tooltip isn't ready
    if not found and Codex.Ranks and Codex.Ranks[itemID] then return Codex.Ranks[itemID] end
    needCache[itemID] = found
    return found or nil
end

---------------------------------------------------------------- items arriving

-- Every item asks the server once, and again every couple of seconds while it hasn't come.
-- An item the server never sends after a few tries isn't in this game, so it's hidden.
local waiting, dead, existing = {}, {}, {}
local ui = {}
local nameQueue, queued = {}, {}
local pendingPaint
local function paintLoaded()
    if InCombatLockdown() then pendingPaint = true return end
    if IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
        FDJ.Debounce("codex-paint", 0.15, paintLoaded)
        return
    end
    pendingPaint = nil
    if ui.partial and not ui.whole and Codex.View and next(waiting) and ui.query == "" and ui.list and not ui.list.sets and not ui.slot then
        ui.partial = nil
        Codex.View.Redress()
        return
    end
    ui.partial, ui.whole = nil, nil
    ui.stamp = (ui.stamp or 0) + 1
    if Codex.Refresh then Codex.Refresh() end
end
local function repaintSoon()
    if InCombatLockdown() then pendingPaint = true return end
    FDJ.Debounce("codex-paint", 0.1, paintLoaded)
end
FDJ:On("PLAYER_REGEN_ENABLED", function()
    if pendingPaint then repaintSoon() end
end)
local function ask(itemID)
    if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID)
    elseif C_Item.GetItemInfo then C_Item.GetItemInfo(itemID) end
end
-- checked in game as missing (Checked.lua), unless the game has since added it
local function cachedInGame(id)
    if C_Item.IsItemDataCachedByID then return C_Item.IsItemDataCachedByID(id) end
    return C_Item.GetItemInfo(id) ~= nil
end
function Codex.IsGone(id)
    return Codex.Gone and Codex.Gone[id] and not cachedInGame(id) or false
end
local retry = CreateFrame("Frame")
retry:Hide()
local function whenLoaded(itemID)
    if waiting[itemID] or dead[itemID] then return end
    waiting[itemID] = 1
    retry:Show()
    ask(itemID)
end
local function arrived(itemID, ok)
    if not itemID then return end
    local wanted = waiting[itemID]
    if not wanted and not queued[itemID] and not (dead[itemID] and ok == true) then return end
    if ok == false then
        if wanted then dead[itemID] = true end
    else
        dead[itemID] = nil
        needCache[itemID] = nil
    end
    if queued[itemID] then queued[itemID] = false end
    if wanted then
        waiting[itemID] = nil
        if not next(waiting) then retry:Hide() end
    end
    if wanted or ok ~= false then
        ui.partial = ok ~= false
        repaintSoon()
    end
end
FDJ:On("GET_ITEM_INFO_RECEIVED", arrived)
FDJ:On("ITEM_DATA_LOAD_RESULT", arrived)
local since = 0
retry:SetScript("OnUpdate", function(self, dt)
    since = since + dt
    if since < 2 then return end
    since = 0
    if InCombatLockdown() then return end
    local again = false
    for id, attempts in pairs(waiting) do
        if C_Item.GetItemInfo(id) then
            waiting[id], needCache[id] = nil, nil
            again = true
        elseif attempts >= 6 then
            waiting[id], dead[id] = nil, true
            again = true
        else
            waiting[id] = attempts + 1
            ask(id)
        end
    end
    if not next(waiting) then self:Hide() end
    if again then repaintSoon() end
end)

local function exists(itemID)
    local hit = existing[itemID]
    if hit ~= nil then return hit end
    hit = true
    if C_Item.DoesItemExistByID then
        local ok, yes = pcall(C_Item.DoesItemExistByID, itemID)
        if ok and yes == false then hit = false end
    end
    existing[itemID] = hit
    return hit
end

---------------------------------------------------------------- learning vendors

local vendorOf
local function npcID(unit)
    local guid = UnitGUID(unit)
    if type(guid) ~= "string" or secret(guid) then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" then return nil end
    return tonumber(id)
end
function Codex.Here()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local m = C_Map.GetBestMapForUnit("player")
    local ok, p = pcall(C_Map.GetPlayerMapPosition, m, "player")
    if not (ok and m and p and p.GetXY) then return nil end
    local x, y = p:GetXY()
    if type(x) ~= "number" or type(y) ~= "number" or secret(x) or secret(y) or (x == 0 and y == 0) then return nil end
    return { m, math.floor(x * 1000 + 0.5) / 10, math.floor(y * 1000 + 0.5) / 10 }
end
function Codex.Learn()
    if not vendorOf then
        vendorOf = {}
        for _, cat in ipairs(Codex.Data or {}) do
            for _, list in ipairs(cat.lists) do
                for _, npc in ipairs(list.vendors or {}) do vendorOf[npc] = list end
            end
        end
    end
    local id = npcID("npc")
    if not (id and vendorOf[id] and GetMerchantNumItems and GetMerchantItemID) then return end
    local items = {}
    for i = 1, GetMerchantNumItems() or 0 do
        local itemID = GetMerchantItemID(i)
        if type(itemID) == "number" and not secret(itemID) then
            local _, _, price, _, _, _, extended = GetMerchantItemInfo(i)
            local e = { itemID, nil, nil, type(price) == "number" and price or 0, {}, {} }
            if extended and GetMerchantItemCostInfo and GetMerchantItemCostItem then
                for c = 1, (GetMerchantItemCostInfo(i) or 0) do
                    local tex, value, link, cname = GetMerchantItemCostItem(i, c)
                    local costID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
                    if costID then e[6][#e[6] + 1] = { costID, value }
                    elseif tex and value then
                        e[5][#e[5] + 1] = { 0, value, tex, type(cname) == "string" and cname or nil }
                        if type(cname) == "string" then
                            local st = store()
                            st.icons = st.icons or {}
                            st.icons[cname] = tex
                        end
                    end
                end
            end
            items[itemID] = Codex.CostPack(e)
        end
    end
    if next(items) then
        store().seen[id] = { t = time(), items = items, at = Codex.Here() }
        if Codex.ForgetIndex then Codex.ForgetIndex() end
        if Codex.Refresh then Codex.Refresh() end
    end
end
FDJ:On("MERCHANT_SHOW", function() C_Timer.After(0.3, function() pcall(Codex.Learn) end) end)
local function repChanged()
    ui.whole = true
    repaintSoon()
end
FDJ:On("UPDATE_FACTION", function() FDJ.Debounce("codex-rep", 0.5, repChanged) end)

---------------------------------------------------------------- sets: who wears them

local CLASS_FILE = { [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST", [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [11] = "DRUID" }
local CLASS_ORDER = { 1, 2, 3, 4, 5, 7, 8, 9, 11 }
-- the heaviest armour each class wears
local WEARS = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }
local ARMOUR_NAME = { "Cloth", "Leather", "Mail", "Plate" }
local SLOT_ORDER = FDJ.Shelf.SLOT_ORDER

local function instant(id)
    if C_Item and C_Item.GetItemInfoInstant then return C_Item.GetItemInfoInstant(id) end
end
local function classesFromMask(mask)
    local out = {}
    for _, i in ipairs(CLASS_ORDER) do
        if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then out[#out + 1] = CLASS_FILE[i] end
    end
    return out
end
local classByName
local function classFiles(text)
    if not classByName then
        classByName = {}
        for file, name in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do classByName[name] = file end
        for file, name in pairs(LOCALIZED_CLASS_NAMES_FEMALE or {}) do classByName[name] = file end
    end
    local out = {}
    for name in text:gmatch("[^,]+") do
        local f = classByName[name:match("^%s*(.-)%s*$")]
        if f then out[#out + 1] = f end
    end
    return out
end
-- what a set is: its armour (from the pieces), who can wear it and its bonuses (from the game's tooltip)
local setInfo, CLASSES_PAT = {}, nil
local function readSet(set)
    local hit = setInfo[set]
    if hit and (hit.done or hit.waiting) then return hit end
    hit = hit or {}
    setInfo[set] = hit
    if not hit.armour then
        local count = {}
        for _, id in ipairs(set[3]) do
            local _, _, _, _, _, classID, subID = instant(id)
            if classID == 4 and ARMOUR_NAME[subID] then count[subID] = (count[subID] or 0) + 1 end
        end
        local n = 0
        for k, v in pairs(count) do if v > n then hit.armour, n = k, v end end
    end
    if set[2] and set[2] > 0 then hit.classes = classesFromMask(set[2]) end
    local first = set[3][1]
    if not (first and C_TooltipInfo and C_TooltipInfo.GetItemByID) then return hit end
    if not C_Item.GetItemInfo(first) then whenLoaded(first) return hit end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, first)
    if not ok or type(data) ~= "table" or not data.lines then return hit end
    if not CLASSES_PAT and type(ITEM_CLASSES_ALLOWED) == "string" then
        CLASSES_PAT = "^" .. ITEM_CLASSES_ALLOWED:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    end
    hit.bonuses = {}
    for i = 2, #data.lines do
        local t = data.lines[i].leftText
        if type(t) == "string" and not secret(t) then
            local cls = CLASSES_PAT and t:match(CLASSES_PAT)
            if cls and not hit.classes then hit.classes = classFiles(cls) end
            if t:match("^%(%d+%)") then
                if t:match(":%s*$") then hit.partial = true else hit.bonuses[#hit.bonuses + 1] = t end
            end
        end
    end
    hit.tries = (hit.tries or 0) + 1
    hit.done = not hit.partial or hit.tries >= 6
    if hit.partial and not hit.done then
        hit.waiting = true
        C_Timer.After(1, function() hit.waiting = nil repaintSoon() end)
    end
    hit.partial = nil
    return hit
end
Codex.ReadSet = readSet
local Loot = {}
Codex.classFit = {}
function Codex.ClassFits(id)
    local _, me = UnitClass("player")
    if not me then return true end
    local allowed = FDJ.EquipmentClassFits(id, me)
    if allowed ~= nil then return allowed end
    local token = Loot.tokens and Loot.tokens[id]
    if token then
        for _, class in ipairs(token.classes) do if class == me then return true end end
        return false
    end
    local hit = Codex.classFit[id]
    if hit ~= nil then return hit end
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) or not C_Item.GetItemInfo(id) then return true end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
    if not ok or type(data) ~= "table" or not data.lines then return true end
    if not CLASSES_PAT and type(ITEM_CLASSES_ALLOWED) == "string" then
        CLASSES_PAT = "^" .. ITEM_CLASSES_ALLOWED:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    end
    local fits = true
    for i = 2, #data.lines do
        local t = data.lines[i].leftText
        if type(t) == "string" and not secret(t) then
            local cls = CLASSES_PAT and t:match(CLASSES_PAT)
            if cls then
                fits = false
                for _, f in ipairs(classFiles(cls)) do if f == me then fits = true end end
                break
            end
        end
    end
    Codex.classFit[id] = fits
    return fits
end
-- { order, name, class } of the class a set is for, or its armour when anyone can wear it
-- the raid and dungeon sets go by tier (and where they drop), the rest by class
local TIER = {}
for _, t in ipairs({
    { 1, "Tier 0", { "Battlegear of Valor", "Beaststalker Armor", "Dreadmist Raiment", "Lightforge Armor", "Magister's Regalia", "Shadowcraft Armor", "The Elements", "Vestments of the Devout", "Wildheart Raiment" } },
    { 2, "Tier 0.5", { "Battlegear of Heroism", "Beastmaster Armor", "Darkmantle Armor", "Deathmist Raiment", "Feralheart Raiment", "Sorcerer's Regalia", "Soulforge Armor", "The Five Thunders", "Vestments of the Virtuous" } },
    { 2.5, "Forever raids", { "Battlegear of Glory", "Battleplate of Glory", "Justice Armor", "Justice Battlegear", "Justice Battleplate", "Wildstalker Armor", "Grimstitch Armor", "Raiments of Conviction", "Vestments of Conviction", "The Spiritcaller", "The Spiritcaller's Rage", "The Spiritcaller's Storm", "Manaflare Regalia", "Demonheart Raiment", "Grovekeeper Eclipse", "Grovekeeper Ferocity", "Grovekeeper Rage", "Grovekeeper Raiment" } },
}) do
    for _, n in ipairs(t[3]) do TIER[n] = { t[1], t[2] } end
end
local BY_TIER = { sets_d = true, sets_r = true }
function Codex.SetGroup(set, listKey)
    local tier = BY_TIER[listKey] and TIER[set[1]]
    if tier then
        -- inside a tier, class order
        local info = readSet(set)
        local cls = info.classes and #info.classes == 1 and info.classes[1]
        local n = 9
        for i, c in ipairs(CLASS_ORDER) do if CLASS_FILE[c] == cls then n = i end end
        return { tier[1] * 10 + n / 100, tier[2], nil, "tier" }
    end
    -- other sets: grouped by the kind of place most pieces come from
    if listKey == "sets_o" and Codex.SourcesOf then
        local ORDER = { ["Raid sets"] = 1, ["Dungeon sets"] = 2, ["Crafted"] = 3, ["Quest rewards"] = 4, ["Vendors"] = 5, ["World bosses"] = 6, ["World drops"] = 7 }
        local count, best = {}, nil
        for _, id in ipairs(set[3] or {}) do
            local src = Codex.SourcesOf(id)[1]
            local k = src and src.kind
            if k and ORDER[k] then
                count[k] = (count[k] or 0) + 1
                if not best or count[k] > count[best] or (count[k] == count[best] and ORDER[k] < ORDER[best]) then best = k end
            end
        end
        if not best then return { 900, "Source not known yet" } end
        return { 800 + ORDER[best], best }
    end
    local info = readSet(set)
    if info.classes and #info.classes == 1 then
        for i, n in ipairs(CLASS_ORDER) do
            if CLASS_FILE[n] == info.classes[1] then
                local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[info.classes[1]]) or info.classes[1]
                return { i, name, info.classes[1] }
            end
        end
    end
    if info.classes and #info.classes > 1 then return { 50, "Several classes" } end
    if info.armour then return { 100 + info.armour, ARMOUR_NAME[info.armour] .. " for anyone" } end
    return { 200, "Other" }
end
-- "My class": sets made for your class, or with no class on them, for the armour you wear
function Codex.SetFits(set)
    if allClasses then return true end
    local _, me = UnitClass("player")
    local info = readSet(set)
    if info.classes and #info.classes > 0 then
        for _, f in ipairs(info.classes) do if f == me then return true end end
        return false
    end
    if info.armour and WEARS[me] then return info.armour == WEARS[me] end
    return true
end
local function pieceOrder(ids)
    local out = {}
    for i, id in ipairs(ids) do out[i] = id end
    local function rank(id)
        local _, _, _, loc, _, classID = instant(id)
        return SLOT_ORDER[loc] or (classID == 2 and 20) or 30
    end
    table.sort(out, function(a, b)
        local ra, rb = rank(a), rank(b)
        if ra ~= rb then return ra < rb end
        return a < b
    end)
    return out
end

-- "Usable by me": weapons and armour your class can use
local WEAPONS = {
    WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }, PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
    HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }, ROGUE = { 0, 2, 3, 4, 7, 13, 15, 16, 18 },
    PRIEST = { 4, 10, 15, 19 }, SHAMAN = { 0, 1, 4, 5, 10, 13, 15 }, MAGE = { 7, 10, 15, 19 },
    WARLOCK = { 7, 10, 15, 19 }, DRUID = { 4, 5, 10, 13, 15 },
}
local SHIELD = { WARRIOR = true, PALADIN = true, SHAMAN = true }
local RELIC = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
local weaponSet = {}
local function usableByMe(id)
    local _, me = UnitClass("player")
    if not WEARS[me] then return true end
    local _, _, _, loc, _, classID, subID = instant(id)
    if classID == 2 then
        if not weaponSet[me] then
            weaponSet[me] = {}
            for _, w in ipairs(WEAPONS[me]) do weaponSet[me][w] = true end
            weaponSet[me][20] = true
        end
        return weaponSet[me][subID] == true
    end
    if classID == 4 then
        if ARMOUR_NAME[subID] then return loc == "INVTYPE_CLOAK" or subID <= WEARS[me] end
        if subID == 6 then return SHIELD[me] == true end
        if RELIC[subID] then return RELIC[subID] == me end
    end
    return true
end
Codex.UsableByMe = usableByMe

---------------------------------------------------------------- the page

Codex.UI = ui
ui.query = ""

local TABS_H = 38
local Tr = Addon.Tr
-- one hover tint and one chosen tint for tabs, rail, picker and rows
ui.hover, ui.chosen = 0.04, 0.12

-- what you picked last time: section per list, filters, sorting
local function saved()
    local s = store()
    s.sec = s.sec or {}
    -- every list starts on Everything (an older version started PvP on Usable by me)
    if not s.usableReset then s.usable, s.usableReset = {}, true end
    s.usable = s.usable or {}
    s.sort = s.sort or {}
    return s
end

-- PvP ranks low to high, for sorting the Needs column (Alliance and Horde names)
local RANK_ORDER = {}
Codex.RankNames = {
    Alliance = { "Private", "Corporal", "Sergeant", "Master Sergeant", "Sergeant Major", "Knight", "Knight-Lieutenant",
        "Knight-Captain", "Knight-Champion", "Lieutenant Commander", "Commander", "Marshal", "Field Marshal", "Grand Marshal" },
    Horde = { "Scout", "Grunt", "Sergeant", "Senior Sergeant", "First Sergeant", "Stone Guard", "Blood Guard",
        "Legionnaire", "Centurion", "Champion", "Lieutenant General", "General", "Warlord", "High Warlord" },
}
for i, n in ipairs(Codex.RankNames.Alliance) do RANK_ORDER[n] = i end
for i, n in ipairs(Codex.RankNames.Horde) do RANK_ORDER[n] = RANK_ORDER[n] or i end
local function rankOrder(e, id)
    if e and e[3] and e[3] > 0 then return 10 + e[3] end
    local r = Codex.Ranks and Codex.Ranks[id]
    return r and RANK_ORDER[r] and (10 + RANK_ORDER[r]) or 0
end

-- your own rank, 1 to 14, only when the game tells us one
function Codex.MyRank()
    if type(UnitPVPRank) ~= "function" then return nil end
    local ok, r = pcall(UnitPVPRank, "player")
    if ok and type(r) == "number" and not secret(r) and r >= 5 and r <= 18 then return r - 4 end
    return nil
end
-- honour gear as the rail shows it: bought with honour and marks, then up the ranks, then the rest
local HONOUR_TIERS = { { 1, 6 }, { 7, 10 }, { 11, 13 }, { 14, 14 } }
function Codex.HonourSections(items, info, live)
    local side = mySide()
    local names = Codex.RankNames[side] or Codex.RankNames.Alliance
    local marks, other, tiers, gone = {}, {}, {}, {}
    for _, id in ipairs(items) do
        local e = live[id] or info[id]
        local rank = rankOrder(info[id], id) - 10
        local into
        if Codex.IsGone(id) then
            into = gone
        elseif rank > 0 then
            for i, t in ipairs(HONOUR_TIERS) do
                if rank >= t[1] and rank <= t[2] then
                    tiers[i] = tiers[i] or { lo = rank, hi = rank }
                    into = tiers[i]
                    into.lo, into.hi = math.min(into.lo, rank), math.max(into.hi, rank)
                    break
                end
            end
        elseif type(e) == "table" and type(e[5]) == "table" and e[5][1] then
            into = marks
        end
        into = into or other
        into[#into + 1] = id
    end
    local out = {}
    local function add(title, ids, more)
        if #ids == 0 then return end
        local sec = more or {}
        sec.title, sec.items, sec.info, sec.live = title, ids, info, live
        sec.sub = bySlot(ids, info, live)
        for _, g in ipairs(sec.sub) do g.full = g.title and (title .. "  ·  " .. g.title) or title end
        out[#out + 1] = sec
    end
    add("Bought with honour", marks)
    for i, t in ipairs(HONOUR_TIERS) do
        if tiers[i] then
            local lo, hi = tiers[i].lo, tiers[i].hi
            local badge = ("Interface\\Icons\\Achievement_PVP_%s_%02d"):format(side == "Horde" and "H" or "A", hi)
            if lo == hi then
                add(names[lo], tiers[i], { rank = { lo, hi }, icon = badge })
            else
                add(Addon.Tr("Ranks %d to %d"):format(lo, hi), tiers[i], { rank = { lo, hi }, icon = badge, span = Addon.Tr("%s to %s"):format(Addon.Tr(names[lo]), Addon.Tr(names[hi])) })
            end
        end
    end
    add("Other", other)
    -- no ranks here: not honour gear
    if not next(tiers) then return nil end
    return out
end

local function itemTip(owner, id, sources, bare)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    FDJ.ItemTip(id)
    if sources and #sources > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(Addon.TrText("Comes from"), 1, 0.72, 0.3)
        for i = 1, math.min(8, #sources) do GameTooltip:AddLine(Addon.TrText(sources[i]), 0.9, 0.9, 0.9) end
        if #sources > 8 then GameTooltip:AddLine(Addon.TrText(Addon.Tr("and %d more"):format(#sources - 8)), 0.6, 0.6, 0.65) end
    end
    if not bare and FDJ.WishHint and FDJ.char then GameTooltip:AddLine(Addon.TrText(FDJ.WishHint(id)), 1, 0.72, 0.3) end
    GameTooltip:Show()
end

local function setClassTexture(tex, file)
    local t = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[file]
    if not t then return false end
    tex:SetTexture("Interface\\WorldStateFrame\\Icons-Classes")
    tex:SetTexCoord(t[1], t[2], t[3], t[4])
    return true
end
local function classColour(file)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
    return c and { c.r, c.g, c.b } or C.white
end
local function className(file) return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file]) or file end

local function honourHave()
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local info = C_CurrencyInfo.GetCurrencyInfo(HONOUR)
        if info and type(info.quantity) == "number" and not secret(info.quantity) then return info.quantity end
    end
    if GetHonorCurrency then
        local ok, n = pcall(GetHonorCurrency)
        if ok and type(n) == "number" then return n end
    end
end
local function itemHave(id)
    local n = C_Item.GetItemCount and C_Item.GetItemCount(id, true) or (GetItemCount and GetItemCount(id, true))
    if type(n) == "number" and not secret(n) then return n end
end
local function owns(id)
    if FDJ.Runs and FDJ.Runs.Owns then
        local ok, yes = pcall(FDJ.Runs.Owns, id)
        if ok and yes then return true end
    end
    return (itemHave(id) or 0) > 0
end
local function purseText(list)
    if not (list and list.vendors) then return nil end
    local seenC, seenI, parts = {}, {}, {}
    for _, e in ipairs(list.items or {}) do
        if type(e) == "table" then
            for _, c in ipairs(e[5] or {}) do
                local key = c[4] or c[1]
                if key and not seenC[key] then
                    seenC[key] = true
                    if c[1] == HONOUR then
                        local n = honourHave()
                        if n then parts[#parts + 1] = FDJ.Paint(C.amber, num(n) .. " Honour") end
                    elseif c[4] then
                        local tex, qty = currencyByName(c[4])
                        if qty then parts[#parts + 1] = tex and iconText(tex, num(qty)) or (num(qty) .. " " .. (SHORT[c[4]] or c[4])) end
                    end
                end
            end
            for _, it in ipairs(e[6] or {}) do
                if not seenI[it[1]] and #parts < 6 then
                    seenI[it[1]] = true
                    local n = itemHave(it[1])
                    if n then parts[#parts + 1] = iconText(C_Item.GetItemIconByID(it[1]), num(n)) end
                end
            end
        end
    end
    if #parts == 0 then return nil end
    return FDJ.Paint(C.muted, Addon.Tr("You have")) .. "   " .. table.concat(parts, "   ")
end
local function priceBits(e)
    local out = {}
    if not e then return out end
    local c = e[4] or 0
    if c > 0 then
        if c >= 10000 then c = c - c % 100 end
        c = Addon.RoundCopper(c)
        for _, part in ipairs({ { "Gold", math.floor(c / 10000) }, { "Silver", math.floor(c / 100) % 100 }, { "Copper", c % 100 } }) do
            if part[2] > 0 then out[#out + 1] = { text = num(part[2]), coin = "Interface\\MoneyFrame\\UI-" .. part[1] .. "Icon" } end
        end
    end
    for _, cur in ipairs(e[5] or {}) do
        local tex = cur[1] ~= HONOUR and currencyTexture(cur)
        out[#out + 1] = { text = tex and num(cur[2]) or currencyPart(cur), icon = tex or nil }
    end
    for _, it in ipairs(e[6] or {}) do
        out[#out + 1] = { text = num(it[2]), icon = C_Item.GetItemIconByID(it[1]) or 134400, item = it[1] }
    end
    return out
end
-- false when you know you can't pay it yet
local function canPay(e)
    if not e then return true end
    if (e[4] or 0) > 0 and GetMoney and GetMoney() < e[4] then return false end
    for _, c in ipairs(e[5] or {}) do
        local have
        if c[1] == HONOUR then have = honourHave() elseif c[4] then local _, q = currencyByName(c[4]) have = q end
        if have and have < c[2] then return false end
    end
    for _, it in ipairs(e[6] or {}) do
        local have = itemHave(it[1])
        if have and have < it[2] then return false end
    end
    return true
end
-- a number to sort prices by: copper, then the first other cost
local function priceValue(e)
    if not e then return math.huge end
    local v = (e[4] or 0)
    local c = e[5] and e[5][1]
    if c then v = v + c[2] * 1e6 end
    local it = e[6] and e[6][1]
    if it then v = v + it[2] * 1e9 end
    return v
end

-- item names: the game's, or QuestieDB's until the game sends it
local function nameOf(id)
    if C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(id) then
        local known = Codex.Names and Codex.Names[id]
        if known then return known, false end
    end
    local n = C_Item.GetItemInfo(id)
    if n then return n, true end
    return Codex.Names and Codex.Names[id], false
end
-- lower-case names for search, kept once known so a search doesn't ask the game for thousands
local lowerName = {}
local function searchName(id)
    local n = lowerName[id]
    if n then return n, true end
    local known = Codex.Names and Codex.Names[id]
    local cached = not C_Item.IsItemDataCachedByID or C_Item.IsItemDataCachedByID(id)
    local got = cached and C_Item.GetItemInfo(id) or nil
    n = got or known
    if n then
        n = n:lower()
        if got then lowerName[id] = n end
    end
    return n, got ~= nil and got ~= false
end

Loot.VIEWS = { drops = { "compact", "icons", "list" }, vendor = { "compact", "list" }, found = { "compact", "list" } }
function Loot.Page(list)
    if not list then return "found" end
    return list.vendors and "vendor" or list.sets and "set" or "drops"
end
function Loot.Mode(list, which)
    local page = Loot.Page(list)
    if page == "set" then return "list" end
    local s = saved()
    local want = page == "drops" and s.lootView or s.views and s.views[page]
    for _, v in ipairs(Loot.VIEWS[page]) do if v == want then return v end end
    if page ~= "drops" then return "compact" end
    return s.compact == false and "list" or "compact"
end
function Loot.SetMode(key)
    local page, s = Loot.Page(ui.query == "" and ui.list or nil), saved()
    if page == "drops" then s.lootView = key return end
    s.views = s.views or {}
    s.views[page] = key
end

-- The client reports a token as a quest item. Use the slot it redeems for.
Loot.tokens = FDJ.TierTokens
function Loot.Count(n)
    return n == 1 and "1 item" or n .. " items"
end
function Loot.Slot(id)
    local token = Loot.tokens[id]
    if token then return token.loc end
    return select(4, instant(id))
end
function Loot.Kind(id, loc, kind, cid, family)
    local token = Loot.tokens[id]
    if token then
        local f = token.classes
        return className(f[1]) .. ", " .. className(f[2]) .. ", " .. className(f[3])
    end
    if cid == 12 then return "Quest item" end
    if cid == 9 then return kind ~= "" and kind or "Recipe" end
    if cid == 15 or (cid == 4 and family == 0) or kind == "Miscellaneous" then
        return (not loc or loc == "") and "Other" or nil
    end
    if kind and kind ~= "" then return kind end
end
function Loot.Details(id, loc, kind, cid, family)
    if Loot.tokens[id] then loc = Loot.tokens[id].loc end
    local slot = loc and loc ~= "" and _G[loc]
    if type(slot) ~= "string" or slot == "" then slot = nil end
    if Loot.tokens[id] then slot = slot and Addon.Tr("%s token"):format(slot) or "Tier token" end
    return slot, Loot.Kind(id, loc, kind, cid, family)
end

-- slot groups for the slot filter
local SLOT_FILTER = {
    { "head", "Head", { INVTYPE_HEAD = true } }, { "neck", "Neck", { INVTYPE_NECK = true } },
    { "shoulder", "Shoulder", { INVTYPE_SHOULDER = true } }, { "back", Addon.TrAs("Back", "slot"), { INVTYPE_CLOAK = true } },
    { "chest", "Chest", { INVTYPE_CHEST = true, INVTYPE_ROBE = true } }, { "wrist", "Wrist", { INVTYPE_WRIST = true } },
    { "hands", "Hands", { INVTYPE_HAND = true } }, { "waist", "Waist", { INVTYPE_WAIST = true } },
    { "legs", "Legs", { INVTYPE_LEGS = true } }, { "feet", "Feet", { INVTYPE_FEET = true } },
    { "ring", "Ring", { INVTYPE_FINGER = true } }, { "trinket", "Trinket", { INVTYPE_TRINKET = true } },
    { "weapon", "Weapon", { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true } },
    { "offhand", "Off-hand", { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_WEAPONOFFHAND = true } },
    { "ranged", "Ranged", { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true, INVTYPE_RELIC = true } },
}
local function slotFits(id)
    if not ui.slot then return true end
    local loc = Loot.Slot(id)
    for _, s in ipairs(SLOT_FILTER) do if s[1] == ui.slot then return s[3][loc] == true end end
    return true
end

-- how much better than what you wear, by item level (a rough guide)
local INV_SLOTS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 },
    INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 }, INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 },
    INVTYPE_FINGER = { 11, 12 }, INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 },
    INVTYPE_WEAPON = { 16, 17 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 },
}
local wornCache = {}
local function wornLevel(slot)
    local hit = wornCache[slot]
    if hit ~= nil then return hit or nil end
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    -- an empty slot counts as nothing worn; an item not loaded yet isn't guessed at
    if not link then wornCache[slot] = false return nil end
    local lvl = C_Item.GetDetailedItemLevelInfo and C_Item.GetDetailedItemLevelInfo(link)
    if type(lvl) ~= "number" then lvl = select(4, C_Item.GetItemInfo(link)) end
    if type(lvl) ~= "number" then return nil end
    wornCache[slot] = lvl
    return lvl
end
FDJ:On("PLAYER_EQUIPMENT_CHANGED", function()
    if next(wornCache) then wornCache = {} end
    if ui.page and ui.page:IsVisible() then repaintSoon() end
end)
local function upgrade(id, ilvl, minLevel, loc)
    if not INV_SLOTS[loc] or not usableByMe(id) or not Codex.ClassFits(id) then return nil end
    if type(minLevel) == "number" and UnitLevel and minLevel > UnitLevel("player") then return nil end
    local slots = loc and INV_SLOTS[loc]
    if not (slots and type(ilvl) == "number") then return nil end
    if loc == "INVTYPE_WEAPON" then
        local off = GetInventoryItemLink and GetInventoryItemLink("player", 17)
        local offLoc
        if off then offLoc = select(4, instant(off)) end
        slots = (offLoc == "INVTYPE_WEAPON" or offLoc == "INVTYPE_WEAPONOFFHAND") and slots or { 16 }
    end
    local worst
    for _, s in ipairs(slots) do
        local w = wornLevel(s)
        if w == nil then return nil end
        if not worst or w < worst then worst = w end
    end
    if worst and ilvl > worst then return ilvl - worst end
end

---------------------------------------------------------------- reputation

local FACTION_ID = { argent = 529, thorium = 59, cenarion = 609, timbermaw = 576, zandalar = 270, shendralar = 809,
    wintersaber = 589, stormpike = 730, frostwolf = 729, silverwing = 890, warsong = 889, arathor = 509, defilers = 510,
    magram = 93, gelkis = 92 }
-- { level, value, max } for the list's faction, if the game knows it
local function standingOf(list)
    local id = FACTION_ID[list.key]
    if id and C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, d = pcall(C_Reputation.GetFactionDataByID, id)
        if ok and type(d) == "table" and not secret(d.reaction) and d.reaction then
            return { level = d.reaction, value = (d.currentStanding or 0) - (d.currentReactionThreshold or 0),
                max = (d.nextReactionThreshold or 0) - (d.currentReactionThreshold or 0) }
        end
    end
    if id and GetFactionInfoByID then
        local ok, name, _, level, lo, hi, value = pcall(GetFactionInfoByID, id)
        if ok and name and type(level) == "number" then return { level = level, value = (value or 0) - (lo or 0), max = (hi or 0) - (lo or 0) } end
    end
    -- factions this game added keep their own IDs, so look for the name
    local count = C_Reputation and C_Reputation.GetNumFactions and C_Reputation.GetNumFactions() or (GetNumFactions and GetNumFactions()) or 0
    for i = 1, count do
        if C_Reputation and C_Reputation.GetFactionDataByIndex then
            local d = C_Reputation.GetFactionDataByIndex(i)
            if type(d) == "table" and d.name == (list.faction or list.name) and not secret(d.reaction) and d.reaction then
                return { level = d.reaction, value = (d.currentStanding or 0) - (d.currentReactionThreshold or 0),
                    max = (d.nextReactionThreshold or 0) - (d.currentReactionThreshold or 0) }
            end
        elseif GetFactionInfo then
            local name, _, level, lo, hi, value = GetFactionInfo(i)
            if name == (list.faction or list.name) and type(level) == "number" then return { level = level, value = (value or 0) - (lo or 0), max = (hi or 0) - (lo or 0) } end
        end
    end
end
Codex.StandingOf = standingOf

local function areaName(id)
    if not id or id == 0 then return nil end
    if C_Map and C_Map.GetAreaInfo then
        local ok, n = pcall(C_Map.GetAreaInfo, id)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
end
-- "Sold by Lokhtos Darkbargainer (Blackrock Depths)"
local function vendorLine(list)
    local npcs = Codex.Npcs or {}
    local parts, zones = {}, {}
    for _, id in ipairs(list.vendors or {}) do
        local n = npcs[id]
        if n then
            local z = areaName(n[3])
            parts[#parts + 1] = n[1] .. (z and (" (" .. z .. ")") or "")
            if z then zones[z] = true end
        end
    end
    if #parts == 0 then return nil end
    local z, many = next(zones), next(zones, (next(zones)))
    if #parts > 1 and z and not many then return Addon.Tr("Sold by %d vendors in %s"):format(#parts, z) end
    if #parts == 1 then return Addon.Tr("Sold by %s"):format(parts[1]) end
    return Addon.Tr(#parts > 2 and "Sold by %s and %d others" or "Sold by %s and 1 other"):format(parts[1], #parts - 1)
end

---------------------------------------------------------------- picking a list

ui.cat = "dungeons"
local function catOf(key)
    for _, c in ipairs(categories()) do if c.key == key then return c end end
end
local function visibleLists(cat)
    local out, me = {}, mySide()
    for _, l in ipairs(cat and cat.lists or {}) do
        if not l.side or l.side == me then out[#out + 1] = l end
    end
    return out
end
-- the dungeon you're in, or else one that suits your level
local function dungeonHere(lists)
    local here = FDJ.CurrentDungeon and FDJ.CurrentDungeon()
    if here then for _, l in ipairs(lists) do if l.dungeon == here then return l end end end
end
local function dungeonForMe(lists)
    local lvl = UnitLevel and UnitLevel("player") or 1
    for _, l in ipairs(lists) do
        if l.range and lvl >= l.range[1] and lvl <= l.range[2] then return l end
    end
    return lists[1]
end
-- like quest colours: grey when far below you, green below, amber for your level, red above
local function levelTone(range)
    local lvl = UnitLevel and UnitLevel("player") or 1
    if range[2] <= lvl - 5 then return C.dim end
    if range[2] < lvl then return C.good end
    if range[1] > lvl then return C.bad end
    return C.amber
end
local function rightOf(list)
    if list.range then return FDJ.Paint(levelTone(list.range), list.range[1] .. "-" .. list.range[2]) end
    if ui.cat == "rep" then
        local st = standingOf(list)
        if st then return FDJ.Paint(STANDING_TONE[st.level] or C.muted, standingLabel(st.level)) end
    end
end
local function wishedIn(items)
    local n = 0
    if not (FDJ.Runs and FDJ.Runs.IsWished) then return 0 end
    for _, id in ipairs(items or {}) do if FDJ.Runs.IsWished(id) then n = n + 1 end end
    return n
end

-- each list and section keeps its own scroll for the session
local scrolls = {}
local function viewKey()
    return (ui.list and ui.list.key or ui.cat) .. "|" .. tostring(ui.which or 0) .. "|" ..
        (Loot.Mode(ui.query == "" and ui.list or nil, ui.which) or "") .. (ui.wishOnly and "|wish" or "")
end
local function rememberScroll()
    if ui.table and ui.table.scroll.GetVerticalScroll then scrolls[viewKey()] = ui.table.scroll:GetVerticalScroll() end
end
local function scrollTop()
    ui.flashID, ui.flashUntil = nil, nil
    if ui.table then ui.table.scroll:To(0) end
    ui.restore = true
end
local function pick(list)
    if not list then return end
    rememberScroll()
    ui.list = list
    local s = store()
    s.last = s.last or {}
    s.last[ui.cat] = list.key
    scrollTop()
    Codex.Refresh()
end
local function openCategory(key)
    ui.back = nil
    ui.cat = key
    store().cat = key
    ui.slot = nil
    if key == "wish" then
        ui.list = nil
        scrollTop()
        Codex.Refresh()
        return
    end
    local lists = visibleLists(catOf(key))
    local want = store().last and store().last[key]
    local chosenList
    for _, l in ipairs(lists) do if l.key == want then chosenList = l end end
    if key == "dungeons" and not chosenList then chosenList = dungeonForMe(lists) end
    ui.list = chosenList or lists[1]
    scrollTop()
    Codex.Refresh()
end
Codex.OpenCategory = openCategory
local function step(by)
    local lists = visibleLists(catOf(ui.cat))
    for i, l in ipairs(lists) do
        if l == ui.list then
            pick(lists[(i - 1 + by) % #lists + 1])
            return
        end
    end
end
Codex.Step = step

---------------------------------------------------------------- search and the wishlist: every item, and where it comes from

local index
local function buildIndex()
    if index then return index end
    index = {}
    for _, cat in ipairs(categories()) do
        for _, list in ipairs(visibleLists(cat)) do
            for si, sec in ipairs(sectionsOf(list)) do
                local from = list.name
                if sec.title and not list.sets then from = from .. "  ·  " .. sec.title
                elseif list.sets then from = sec.title end
                for _, id in ipairs(sec.items or {}) do
                    index[#index + 1] = { id = id, list = list, cat = cat.key, si = si, sec = sec, from = from }
                end
            end
        end
    end
    return index
end
Codex.Index = buildIndex

---------------------------------------------------------------- where an item comes from

-- sets that are made, not found
local CRAFTED = {
    ["Green Dragon Mail"] = "Leatherworking", ["Blue Dragon Mail"] = "Leatherworking", ["Black Dragon Mail"] = "Leatherworking",
    ["Devilsaur Armor"] = "Leatherworking", ["Ironfeather Armor"] = "Leatherworking", ["Stormshroud Armor"] = "Leatherworking",
    ["Volcanic Armor"] = "Leatherworking", ["Blood Tiger Harness"] = "Leatherworking", ["Primal Batskin"] = "Leatherworking",
    ["Bloodvine Garb"] = "Tailoring", ["Stormcloth Regalia"] = "Tailoring",
    ["Bloodsoul Embrace"] = "Blacksmithing", ["The Darksoul"] = "Blacksmithing",
    ["Blessed Plate"] = "Blacksmithing", ["Imperial Plate"] = "Blacksmithing",
}
local craftedItem
local sourceIndex
-- every place an item comes from: { what, where, chance, list, section }
local function buildSources()
    if sourceIndex then return sourceIndex end
    craftedItem = {}
    local profession = {
        MAGE = "Tailoring", PRIEST = "Tailoring", WARLOCK = "Tailoring",
        PALADIN = "Blacksmithing", WARRIOR = "Blacksmithing",
        DRUID = "Leatherworking", HUNTER = "Leatherworking", ROGUE = "Leatherworking", SHAMAN = "Leatherworking",
    }
    for _, tier in ipairs(FDJ.RaidTier or {}) do
        for _, id in ipairs(tier.crafted or {}) do craftedItem[id] = profession[tier.class] end
    end
    for _, cat in ipairs(Codex.Data or {}) do
        if cat.key == "sets" then
            for _, list in ipairs(cat.lists) do
                for _, set in ipairs(list.sets or {}) do
                    if CRAFTED[set[1]] then for _, id in ipairs(set[3]) do craftedItem[id] = CRAFTED[set[1]] end end
                end
            end
        end
    end
    sourceIndex = {}
    local function add(id, s)
        local t = sourceIndex[id]
        if not t then t = {} sourceIndex[id] = t end
        t[#t + 1] = s
    end
    for _, cat in ipairs(categories()) do
        for _, list in ipairs(visibleLists(cat)) do
            if not list.sets then
                local where = list.vendors and nil or (list.world and "World boss") or list.name
                local shared, seen = list.encounter and list.encounter.every, {}
                for si, sec in ipairs(sectionsOf(list)) do
                    for _, id in ipairs(sec.items or {}) do
                        if shared and tContains(shared, id) then
                            if not seen[id] then
                                seen[id] = true
                                add(id, { what = "All bosses", where = where, list = list, cat = cat.key, si = si, sec = sec, rank = 1, kind = "Raid sets" })
                            end
                        elseif list.vendors then
                            add(id, { what = list.name, where = sec.title, list = list, cat = cat.key, si = si, sec = sec, rank = 3, kind = "Vendors" })
                        else
                            add(id, { what = sec.given and sec.given[id] or sec.trash and "Trash" or sec.title or list.name, where = where, chance = sec.odds and sec.odds[id],
                                list = list, cat = cat.key, si = si, sec = sec, rank = sec.trash and 2 or 1,
                                kind = list.raid and "Raid sets" or list.world and "World bosses" or "Dungeon sets" })
                        end
                    end
                end
            end
        end
    end
    -- dungeon quests that give it
    for qid, q in pairs(FDJ.QuestBook or {}) do
        for _, id in ipairs(q.gives or {}) do add(id, { what = "Quest: " .. (q.t or "?"), where = q.at, rank = 4, kind = "Quest rewards" }) end
    end
    for _, id in ipairs({ 10328, 10329, 10331, 10332, 10333 }) do
        if not sourceIndex[id] then add(id, { what = "Trash", where = "Scarlet Monastery", rank = 2, kind = "Dungeon sets" }) end
    end
    for id, mob in pairs({ [284100] = "Baron Bloodbane", [284101] = "Duke Ragereaver", [284102] = "Death Knight Soulbearer" }) do
        if not sourceIndex[id] then add(id, { what = mob, where = "Eastern Plaguelands", rank = 6, kind = "World drops" }) end
    end
    return sourceIndex
end
function Codex.ForgetSources() sourceIndex = nil end

local function zoneName(id)
    if not id or id == 0 then return nil end
    if C_Map and C_Map.GetAreaInfo then
        local ok, n = pcall(C_Map.GetAreaInfo, id)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
end
-- area IDs inside dungeons, so a drop there counts as a dungeon drop
Codex.DungeonAreas = { [2437] = true, [1581] = true, [718] = true, [209] = true, [719] = true, [717] = true, [721] = true,
    [491] = true, [796] = true, [722] = true, [1337] = true, [978] = true, [2100] = true, [1477] = true, [1584] = true,
    [1585] = true, [1583] = true, [2557] = true, [2057] = true, [2017] = true,
    [16544] = true, [16550] = true, [16554] = true, [16611] = true, [16620] = true, [16667] = true, [16732] = true, [16842] = true, [16919] = true }
-- all known sources, best first
local function sourcesOf(id)
    local out = {}
    for _, s in ipairs(buildSources()[id] or {}) do out[#out + 1] = s end
    table.sort(out, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        return (a.chance or 0) > (b.chance or 0)
    end)
    if #out == 0 and craftedItem and craftedItem[id] then out[1] = { what = "Crafted", where = craftedItem[id], rank = 5, kind = "Crafted" } end
    if #out == 0 and Codex.QSources and Codex.QSources[id] then
        -- dropped by mobs in more than one zone: a world drop
        local zones, drops = {}, 0
        for _, q in ipairs(Codex.QSources[id]) do
            if q[1] == "d" then drops = drops + 1 zones[q[3] or 0] = true end
        end
        local nz, inside, places = 0, 0, {}
        for z in pairs(zones) do
            nz = nz + 1
            if Codex.DungeonAreas[z] then inside = inside + 1 places[#places + 1] = zoneName(z) end
        end
        -- dropped by several kinds of mob: a random drop, from dungeons when that's all it's seen in
        local random = drops >= 2 and (nz >= 2 or inside > 0)
        local world = random
        if random and inside == nz then
            table.sort(places)
            out[#out + 1] = { what = "Dungeon drop", where = #places > 0 and table.concat(places, ", ") or nil, rank = 2, kind = "Dungeon sets" }
        elseif random then
            out[#out + 1] = { what = "World drop", rank = 6, kind = "World drops" }
        end
        for _, q in ipairs(Codex.QSources[id]) do
            if not (world and q[1] == "d") then
                local what = Addon.Tr(q[1] == "q" and "Quest: %s" or q[1] == "v" and "Sold by %s" or q[1] == "o" and "Found in %s" or "Dropped by %s"):format(q[2])
                local dungeon = q[1] ~= "q" and q[1] ~= "v" and Codex.DungeonAreas[q[3] or 0]
                local kind = q[1] == "q" and "Quest rewards" or q[1] == "v" and "Vendors" or dungeon and "Dungeon sets" or "World drops"
                out[#out + 1] = { what = what, where = zoneName(q[3]), rank = dungeon and 2 or 6, kind = kind }
            end
        end
    end
    if #out == 0 then out[1] = Codex.TierSource(id) end
    -- a piece with a twin elsewhere in the data comes from the same place
    if #out == 0 and Codex.Twin and Codex.Twin[id] and Codex.Twin[id] ~= id then return sourcesOf(Codex.Twin[id]) end
    return out
end
Codex.SourcesOf = sourcesOf
local function bestSource(id)
    for _, s in ipairs(sourcesOf(id)) do if s.list then return s end end
end
Codex.TierBoss = {
    INVTYPE_HEAD = { "Onyxia", "r_fony" },
    INVTYPE_SHOULDER = { "Kathris the Haunted", "r_hyjal" },
    INVTYPE_CHEST = { "The Wild King", "r_hyjal" },
    INVTYPE_ROBE = { "The Wild King", "r_hyjal" },
    INVTYPE_HAND = { "Ravus and Darlissa", "r_barrow" },
    INVTYPE_LEGS = { "Sonya Darkhallow", "r_barrow" },
    INVTYPE_FEET = { "Tracker Stillwind", "r_hyjal" },
}
function Codex.TierSource(id)
    if not Codex.TierPieces then
        Codex.TierPieces = {}
        -- RaidTier keeps a fixed slot order even before the item cache is warm.
        local slots = { "INVTYPE_HEAD", "INVTYPE_SHOULDER", "INVTYPE_CHEST", "INVTYPE_HAND", "INVTYPE_LEGS", "INVTYPE_FEET" }
        for _, set in ipairs(FDJ.RaidTier or {}) do
            for i, piece in ipairs(set[3]) do Codex.TierPieces[piece] = slots[i] end
        end
    end
    local slot = Codex.TierPieces[id]
    local at = slot and Codex.TierBoss[slot]
    if not at then return nil end
    local source = { what = Addon.Tr("Token from %s"):format(at[1]), rank = 1, kind = "Raid sets" }
    for _, list in ipairs(Codex.ForeverRaids or {}) do
        if list.key == at[2] then
            source.where = list.name
            for si, sec in ipairs(list.sections) do
                if sec.title == at[1] then source.list, source.cat, source.si, source.sec = list, "fraids", si, sec end
            end
        end
    end
    return source
end
local function sourceLine(s)
    local bits = { s.what }
    if s.where then bits[#bits + 1] = s.where end
    if s.chance then bits[#bits + 1] = FDJ.DropPercent(s.chance) .. "%" end
    return table.concat(bits, "  ·  ")
end
Codex.SourceLine = sourceLine
function Codex.ForgetIndex()
    index, sourceIndex = nil, nil
    ui.stamp = (ui.stamp or 0) + 1
    if Codex.Find then Codex.Find.Forget() end
end
-- names the game hasn't sent yet are asked for a few at a time while you search
local feeder = CreateFrame("Frame")
feeder:Hide()
local fed = 0
local function stopFeed()
    feeder:Hide()
    fed = 0
    if next(queued) then nameQueue, queued = {}, {} end
end
feeder:SetScript("OnUpdate", function(self, dt)
    fed = fed + dt
    if fed < 0.25 then return end
    fed = 0
    if ui.query == "" or not (ui.page and ui.page:IsVisible()) then
        stopFeed()
        return
    end
    if InCombatLockdown() then return end
    local changed = false
    for _ = 1, math.min(30, #nameQueue) do
        local id = table.remove(nameQueue)
        if queued[id] and not waiting[id] and not dead[id] then
            if C_Item.GetItemInfo(id) then
                queued[id] = false
                changed = true
            else
                ask(id)
            end
        end
    end
    if #nameQueue == 0 then self:Hide() end
    if changed then repaintSoon() end
end)
local function feed(id)
    if queued[id] ~= nil or waiting[id] or dead[id] then return end
    queued[id] = true
    nameQueue[#nameQueue + 1] = id
    if #nameQueue == 1 then feeder:Show() end
end

---------------------------------------------------------------- tabs along the top

local CAT_ICON = {
    dungeons = "Interface\\Icons\\INV_Misc_Key_03", rep = "Interface\\Icons\\INV_Misc_Note_02",
    pvp = "Interface\\Icons\\INV_BannerPVP_01", vendors = "Interface\\Icons\\INV_Misc_Coin_01",
    world = "Interface\\Icons\\INV_Misc_Head_Dragon_01", fraids = "Interface\\Icons\\INV_Hammer_Unique_Sulfuras", sets = "Interface\\Icons\\INV_Chest_Plate06",
    wish = "Interface\\Icons\\INV_Misc_Note_01",
}
local function catIcon(key)
    -- the red banner is the Horde's, the blue one the Alliance's
    if key == "pvp" and mySide() == "Alliance" then return "Interface\\Icons\\INV_BannerPVP_02" end
    return CAT_ICON[key] or "Interface\\Icons\\INV_Misc_Book_09"
end

local function buildTabs(parent)
    local bar = CreateFrame("Frame", nil, parent)
    local function tabWidth(b, compact)
        return (compact and 10 or 33) + math.ceil(b.label:GetStringWidth() or 60) + 10
    end
    bar:SetHeight(TABS_H)
    bar.buttons = {}
    local defs = {}
    for _, cat in ipairs(categories()) do defs[#defs + 1] = { cat.key, cat.name } end
    defs[#defs + 1] = { "wish", "Wishlist" }
    local prev
    for _, def in ipairs(defs) do
        local b = FDJ.NewFrame("Button", nil, bar)
        b:SetHeight(TABS_H)
        b.key = def[1]
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(18, 18)
        b.icon:SetPoint("LEFT", 8, 0)
        b.icon:SetTexture(catIcon(def[1]))
        Addon.UIKit.Crop(b.icon)
        b.label = Kit.Text(b, "normal", C.muted)
        b.label:SetPoint("LEFT", b.icon, "RIGHT", 7, 0)
        b.label:SetText(def[2])
        b:SetWidth(tabWidth(b, false))
        b.line = b:CreateTexture(nil, "OVERLAY")
        Addon.UIKit.PixelLine(b.line, false, 2)
        b.line:SetPoint("BOTTOMLEFT", 8, 0)
        b.line:SetPoint("BOTTOMRIGHT", -8, 0)
        function b:Paint()
            local on = ui.cat == self.key and ui.query == ""
            if self.key == "wish" then
                local n = 0
                for _ in pairs(FDJ.char and FDJ.char.wishes or {}) do n = n + 1 end
                self.label:SetText(n > 0 and ("Wishlist " .. FDJ.Paint(C.amber, n)) or "Wishlist")
                if not self.iconOnly then self:SetWidth(tabWidth(self, bar.compact)) end
            end
            self.line:SetColorTexture(RGB(C.accent))
            self.line:SetShown(on)
            self.label:SetTone((on or self.hot) and C.white or C.tab)
            self.icon:SetAlpha((on or self.hot) and 1 or 0.75)
        end
        b:SetScript("OnEnter", function(self)
            self.hot = true
            self:Paint()
            if self.iconOnly then Kit.Tip(self, self.label:GetText()) end
        end)
        b:SetScript("OnLeave", function(self)
            self.hot = false
            self:Paint()
            if self.iconOnly then Kit.HideTip() end
        end)
        b:SetScript("OnClick", function(self)
            if ui.query ~= "" then ui.query = "" bar.box:SetText("") end
            openCategory(self.key)
        end)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) else b:SetPoint("LEFT", 0, 0) end
        prev = b
        bar.buttons[#bar.buttons + 1] = b
    end
    Kit.Line(bar, "BOTTOM", C.borderDim, 0.9)
    bar.box = Kit.Input(bar, 190, 28, "Search", function()
        bar.wipe:SetShown((bar.box:GetText() or "") ~= "")
        FDJ.Debounce("codex-search", 0.2, function()
            local t = (bar.box:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
            t = #t >= 2 and t or ""
            if t == ui.query then return end
            ui.back = nil
            if t ~= "" and ui.query == "" then ui.slot = nil end
            ui.query = t
            scrollTop()
            Codex.Refresh()
        end)
    end, nil, "fc:icon-search")
    bar.box:SetPoint("RIGHT", 0, 0)
    bar.box:SetTextInsets(28, 26, 0, 0)
    bar.box:HookScript("OnEditFocusGained", function() Codex.Find.Warm() end)
    bar.box:HookScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    bar.wipe = Kit.IconButton(bar.box, "close-cross", 20, "Clear search", function() bar.box:SetText("") bar.box:ClearFocus() end)
    bar.wipe:SetPoint("RIGHT", -4, 0)
    bar.wipe:Hide()
    -- a narrow window: the search box gives way first, then the tabs lose their pictures
    function bar:Fit()
        local w = self:GetWidth() or 0
        if w <= 0 then return end
        local function total(compact)
            local n = 0
            for _, b in ipairs(self.buttons) do n = n + tabWidth(b, compact) + 2 end
            return n
        end
        local compact = w - total(false) - 12 < 150
        if compact ~= self.compact then
            self.compact = compact
            for _, b in ipairs(self.buttons) do
                b.icon:SetShown(not compact)
                b.label:ClearAllPoints()
                if compact then b.label:SetPoint("LEFT", 10, 0) else b.label:SetPoint("LEFT", b.icon, "RIGHT", 7, 0) end
            end
        end
        for _, b in ipairs(self.buttons) do b:SetWidth(tabWidth(b, compact)) end
        local boxWidth = math.max(150, math.min(320, w - total(compact) - 16))
        self.box:SetWidth(boxWidth)
        local long = Tr("Search items, bosses, slots, vendors")
        self.box.hint:SetText(Addon.UIKit.TextWidth(long, 12) + 40 <= boxWidth and long or Tr("Search"))
        if w < total(compact) + boxWidth + 12 then
            local room = w - boxWidth - 12
            local x = math.max(28, math.floor(room / #self.buttons) - 2)
            for _, b in ipairs(self.buttons) do
                b:SetWidth(x)
                b.label:Hide()
                b.icon:Show()
                b.icon:ClearAllPoints()
                b.icon:SetPoint("CENTER")
                b.iconOnly = true
            end
        else
            for _, b in ipairs(self.buttons) do
                if b.iconOnly then
                    b.iconOnly = nil
                    b.label:Show()
                    b.icon:SetShown(not compact)
                    b.icon:ClearAllPoints()
                    b.icon:SetPoint("LEFT", 8, 0)
                end
            end
        end
    end
    bar.compact = false
    return bar
end

local SR = "Interface\\AddOns\\FojjiCore\\textures\\Speedrun\\"
local SR_RAID = { r_fony = "249" }
local function raidIcon(list, name)
    local r = SR_RAID[list.key]
    if r then return SR .. "instance\\" .. r end
    -- WoW Forever's own raids have no speedrun picture yet: the raid itself gets a plain icon
    if not name then return list.icon end
end

local function wishText(n)
    return Addon.UIKit.Inline("gui-star", 12, C.amber[1], C.amber[2], C.amber[3]) .. " " .. FDJ.Paint(C.amber, n)
end

---------------------------------------------------------------- the banner: what you're looking at, and the picker

local BANNER_H = 50
local openFlyout, fly
-- A small set of raids fits in one menu. Share the Journal panorama and
-- show party size and boss count without opening each one.
function Loot.RaidSummary(d)
    local n = #d.bosses
    return (d.size and (d.size .. " players   ·   ") or "") .. (n == 1 and "1 boss" or n .. " bosses")
end
function Loot.Art(art, d, width, height)
    if not (d and width and width >= 10 and FDJ.Journal and FDJ.Journal.PaintWideArt) then return false end
    if FDJ.Journal.PaintWideArt(art, d, width, height) then return true end
    if d.key ~= "raid_onyxia" then return false end
    local span = math.min(0.5, 0.68 * height / width)
    art:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\RaidMaps\\OnyxiaSide", nil, nil, "TRILINEAR")
    art:SetTexCoord(0.13, 0.81, 0.355 - span / 2, 0.355 + span / 2)
    art:Show()
    return true
end
function Loot.SideWidth()
    return math.min(270, math.max(222, math.floor((ui.body:GetWidth() or 0) * 0.235)))
end
function Loot.RaidPicker(anchor, lists)
    if not fly.raids then
        fly.raids = Kit.Pool(function()
            local c = FDJ.NewFrame("Button", nil, fly)
            c.art = c:CreateTexture(nil, "BACKGROUND", nil, 0)
            c.art:SetAllPoints()
            c.shade = Kit.Gradient(c, "HORIZONTAL", C.content, 1, 0.23, "BACKGROUND", 1)
            c.shade:SetAllPoints()
            c.hot = Kit.Fill(c, C.white, 0, "BACKGROUND", 2)
            c.bar = Kit.Line(c, "LEFT", C.accent, 1, 0, 2)
            c.mark = Kit.Glyph(c, "fc:icon-check", 13, C.accent, "OVERLAY")
            c.mark:SetPoint("RIGHT", -8, 0)
            c.name = Kit.Text(c, 12, C.white)
            c.name:SetPoint("LEFT", 9, 7)
            c.note = Kit.Text(c, 10, C.muted)
            c.note:SetPoint("LEFT", 9, -8)
            c:SetScript("OnClick", function(self) fly:Hide() pick(self.list) end)
            c:SetScript("OnEnter", function(self) Kit.Paint(self.hot, C.white, 0.08) end)
            c:SetScript("OnLeave", function(self) Kit.Paint(self.hot, C.white, 0) end)
            return c
        end)
    end
    local w, height = math.max(170, anchor:GetWidth() - 8), 38
    for _, list in ipairs(lists) do
        local c = fly.raids:Get()
        c.list = list
        c.name:SetText(list.name)
        c.note:SetText(Loot.RaidSummary(list.encounter))
        w = math.max(w, math.ceil(Addon.UIKit.FullWidth(c.name)) + 36, math.ceil(Addon.UIKit.FullWidth(c.note)) + 36)
        c.bar:SetShown(list == ui.list)
        c.mark:SetShown(list == ui.list)
        c.name:SetTone(list == ui.list and C.white or C.text)
        Kit.Paint(c.hot, C.white, 0)
    end
    local y = 5
    for _, c in ipairs(fly.raids.used) do
        c:SetSize(w, height)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", 4, -y)
        if Loot.Art(c.art, c.list.encounter, w, height) then
            c.art:SetAlpha(c.list == ui.list and 0.62 or 0.4)
        else c.art:Hide() end
        y = y + height + 1
    end
    fly:SetSize(w + 8, y + 3)
    fly:ClearAllPoints()
    fly:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, 1)
    fly:Show()
end

local function buildBanner(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(BANNER_H)
    b:SetClipsChildren(true)
    b.plain = Kit.Fill(b, C.panel, 0.55, "BACKGROUND", 0)
    b.art = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.art:SetAllPoints()
    b.fade = Kit.Gradient(b, "HORIZONTAL", C.content, 1, 0.1, "BACKGROUND", 2)
    b.fade:SetPoint("TOPLEFT")
    b.fade:SetPoint("BOTTOMLEFT")
    b.fade:SetPoint("RIGHT", b, "CENTER", 80, 0)
    b.tint = Kit.Gradient(b, "HORIZONTAL", C.content, 0, 0.92, "BACKGROUND", 3)
    b.tint:SetPoint("TOPRIGHT")
    b.tint:SetPoint("BOTTOMRIGHT")
    b.tint:SetPoint("LEFT", b, "CENTER", -50, 0)
    Kit.Edge(b, C.borderDim)
    b.badge = b:CreateTexture(nil, "ARTWORK")
    b.badge:SetSize(24, 24)
    b.badge:SetPoint("LEFT", 12, 0)
    Addon.UIKit.Crop(b.badge)
    b.badgeEdge = CreateFrame("Frame", nil, b)
    b.badgeEdge:SetPoint("TOPLEFT", b.badge, "TOPLEFT", -1, 1)
    b.badgeEdge:SetPoint("BOTTOMRIGHT", b.badge, "BOTTOMRIGHT", 1, -1)
    Kit.Edge(b.badgeEdge, C.border)
    b.face = Kit.Portrait(b, 28)
    b.face:SetPoint("LEFT", 10, 0)
    b.face:Hide()
    b.back = Kit.Button(b, "Results", 100, 28, function()
        local target = ui.back
        if not target then return end
        ui.back = nil
        if target.list then
            ui.cat, ui.list, store().cat = target.cat, target.list, target.cat
        elseif target.wish then
            openCategory("wish")
        else
            ui.tabs.box:SetText(target.text)
            ui.query = target.query
        end
        ui.flashID, ui.flashUntil = nil, nil
        ui.slot = target.slot
        ui.restore = nil
        Codex.Refresh()
        ui.table.scroll:To(target.offset)
    end, "square", "fc:icon-chevron-left")
    b.back:SetPoint("LEFT", 10, 0)
    b.back:Hide()
    -- the name is the picker: a dropdown when there's more than one list
    b.pick = CreateFrame("Button", nil, b)
    b.pick:SetHeight(28)
    b.pick.bg = Kit.Fill(b.pick, C.button, 0, "BACKGROUND", 3)
    Kit.Edge(b.pick, C.border)
    b.title = Kit.Text(b.pick, 12, C.white)
    b.title:SetWordWrap(false)
    -- the arrow has its own square at the end
    b.pick.box = CreateFrame("Frame", nil, b.pick)
    b.pick.box:SetWidth(26)
    b.pick.box:SetPoint("TOPRIGHT", -1, -1)
    b.pick.box:SetPoint("BOTTOMRIGHT", -1, 1)
    b.pick.box.bg = Kit.Fill(b.pick.box, C.field, 1, "BACKGROUND", 4)
    b.pick.box.rule = Kit.Line(b.pick.box, "LEFT", C.border, 1)
    b.chev = Kit.Glyph(b.pick.box, "fc:icon-chevron-down", 12, C.text)
    b.chev:SetPoint("CENTER", 0, -1)
    b.pick.wasOpen = false
    function b.pick:Paint()
        local many = self.many
        local open = (many and fly ~= nil and fly:IsShown()) and true or false
        local hot = many and (self.hot or open)
        self.box:SetShown(many and true or false)
        self.bg:SetColorTexture(RGB(hot and C.buttonHover or C.button, many and 0.92 or 0))
        Kit.EdgeColor(self, open and C.accent or hot and C.muted or C.border, many and (open and 0.9 or hot and 0.6 or 1) or 0)
        self.box.bg:SetColorTexture(RGB(open and C.accent or C.field, open and 0.30 or 1))
        Kit.Paint(self.box.rule, open and C.accent or hot and C.muted or C.border, open and 0.9 or hot and 0.6 or 1)
        b.chev:SetVertexColor(RGB(hot and C.white or C.text))
        if open ~= self.wasOpen then
            self.wasOpen = open
            Kit.SetGlyph(b.chev, open and "fc:icon-chevron-up" or "fc:icon-chevron-down")
        end
    end
    b.pick:SetScript("OnEnter", function(self)
        self.hot = true
        self:Paint()
        if b.title:IsTruncated() then Kit.Tip(self, b.title:GetText()) end
    end)
    b.pick:SetScript("OnLeave", function(self) self.hot = false self:Paint() Kit.HideTip() end)
    b.pick:SetScript("OnClick", function(self) if self.many then Kit.HideTip() openFlyout(self) self:Paint() end end)
    b.pick:EnableMouseWheel(true)
    b.pick:SetScript("OnMouseWheel", function(self, delta) if self.many then step(delta > 0 and -1 or 1) end end)
    b.sub = Kit.Text(b, 12, C.text)
    b.sub:SetPoint("LEFT", b.pick, "RIGHT", 12, 0)
    b.sub:SetWordWrap(false)
    b.where = Kit.Button(b, "", nil, 28, function(self) Codex.VendorMenu(self) end, "square", "ui-wowpin")
    b.where:Hide()
    b.journal = Kit.IconButton(b, "icon-journal", 30, "Open in Dungeon Journal", function() Codex.OpenJournal() end, "square")
    b.journal:Hide()
    b:SetScript("OnHide", function() if Codex.CloseFlyout then Codex.CloseFlyout() end end)
    return b
end

-- the dungeon's last boss with a face, for its picture
local function lastFace(list)
    if list.face then return list.face end
    local d = list.dungeon
    if not d then return nil end
    for i = #(d.bosses or {}), 1, -1 do
        if d.bosses[i].face then return d.bosses[i].face end
    end
end

local function placeTitle(b, text, left, many)
    b.title:SetText(text or "")
    local all = b:GetWidth() or 0
    if all <= 0 then all = 600 end
    local right = 12
    local view = ui.table.view
    if view:IsShown() then
        view:Fit()
        view:ClearAllPoints()
        view:SetPoint("RIGHT", -10, 0)
        right = 10 + view:GetWidth() + 8
    end
    b.title:SetWidth(0)
    local w = math.ceil(b.title:GetStringWidth() or 0) + 2
    local pickW = many and w + 47 or w
    if many and ui.list and ui.list.raid then pickW = math.max(pickW, Loot.SideWidth() - 16) end
    if b.journal:IsShown() then
        b.journal:ClearAllPoints()
        b.journal:SetPoint("RIGHT", -right, 0)
        right = right + b.journal:GetWidth() + 8
    end
    local room = math.max(80, all - left - right - (many and 47 or 0))
    b.title:SetWidth(math.min(w, room))
    pickW = math.min(pickW, room + (many and 47 or 0))
    b.pick.many = many
    b.chev:SetShown(many)
    b.title:ClearAllPoints()
    b.title:SetPoint("LEFT", many and 10 or 0, 0)
    b.pick:SetWidth(pickW)
    b.pick:ClearAllPoints()
    b.pick:SetPoint("LEFT", left, 0)
    b.pick:Paint()
    local space = all - left - pickW - 12 - right
    if b.where:IsShown() then
        local wide = Addon.UIKit.TextWidth(b.where.text or "", 12) + 44
        b.where:SetShown(space >= 80)
        b.where:SetLabel(b.where.text)
        b.where:SetWidth(math.min(wide, math.max(80, space)))
        b.where:ClearAllPoints()
        b.where:SetPoint("LEFT", b.pick, "RIGHT", 10, 0)
        b.where.cut = wide > space
        b.sub:Hide()
    else
        b.sub:SetWidth(0)
        b.sub:SetShown(space >= (b.sub:GetStringWidth() or 0))
    end
end

-- a set's picture: its helm, or its first piece
local function setIcon(sec)
    local helm = sec.items[1]
    for _, id in ipairs(sec.items) do
        local _, _, _, loc = instant(id)
        if loc == "INVTYPE_HEAD" then helm = id break end
    end
    return helm and (C_Item.GetItemIconByID(helm) or select(5, instant(helm))) or nil
end
-- a list's own picture: the first set it shows, or the currency its vendors take
local function listIcon(list)
    if list.sets then
        local sec = sectionsOf(list)[1]
        return sec and setIcon(sec) or nil
    end
    if list.vendors then
        for _, e in ipairs(list.items or {}) do
            local c = type(e) == "table" and e[5] and e[5][1]
            if c and c[1] ~= HONOUR then
                local tex = c[3]
                if not tex and c[1] and c[1] > 0 and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
                    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, c[1])
                    tex = ok and type(info) == "table" and info.iconFileID or nil
                end
                if not tex and c[4] then tex = currencyByName(c[4]) end
                return tex
            end
        end
    end
end

-- the picture beside the name: the raid's own, a dungeon's last boss, the list's or the category's
local function paintBadge(b, list, art)
    b.face:Hide()
    local raid = list and list.raid and raidIcon(list)
    local face = list and not art and lastFace(list)
    if face then
        b.face:SetCreature(face)
        b.face:Show()
    elseif raid then
        b.badge:SetTexture(raid)
        b.badge:SetTexCoord(0, 1, 0, 1)
    else
        b.badge:SetTexture((list and listIcon(list)) or catIcon(list and ui.cat or (ui.query ~= "" and "dungeons" or "wish")))
        Addon.UIKit.Crop(b.badge)
    end
    local on = not art and not face
    b.badge:SetShown(on)
    b.badgeEdge:SetShown(on)
end

local function paintBanner(list)
    local b = ui.banner
    b.back:SetShown(ui.back ~= nil)
    if b.back:IsShown() then b.back:SetLabel(ui.back.list and "Item sets" or ui.back.wish and "Wishlist" or "Results") end
    b.where:Hide()
    b.journal:SetShown(Codex.JournalRow(list) ~= nil)
    local sub
    if list.dungeon then
        local d = list.dungeon
        sub = FDJ.Paint(levelTone(list.range), Tr("Levels %d to %d"):format(list.range[1], list.range[2])) .. (d.zone and (FDJ.Paint(C.dim, "   ·   ") .. d.zone) or "")
    elseif list.vendors then
        b.where.text = vendorLine(list)
        b.where:SetShown(b.where.text ~= nil)
    elseif list.sets then
        local n = #sectionsOf(list)
        local _, me = UnitClass("player")
        local cls = me and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[me] or "your class"
        sub = allClasses and Addon.Tr("%d sets across all classes"):format(n) or (n == 1 and Addon.Tr("1 set for %s"):format(cls) or Addon.Tr("%d sets for %s"):format(n, cls))
    elseif list.encounter then
        sub = Loot.RaidSummary(list.encounter)
    elseif list.world then
        sub = Tr("Dragons and demons out in the world")
    end
    b.sub:SetText(sub or "")
    local d = list.dungeon or list.encounter
    local art = Loot.Art(b.art, d, b:GetWidth(), b:GetHeight())
    if art then b.art:SetAlpha(0.78) else b.art:Hide() end
    paintBadge(b, list, art and true or false)
    local many = #visibleLists(catOf(ui.cat)) > 1
    if ui.back then b.badge:Hide() b.badgeEdge:Hide() b.face:Hide() end
    placeTitle(b, list.name, ui.back and 120 or (art and (many and 8 or 12) or 46), many)
    return list.vendors and standingOf(list) or nil
end

function Codex.JournalRow(list, sec)
    local d = list and (list.dungeon or list.encounter)
    if not (d and FDJ.Journal and FDJ.Journal.Open) then return nil end
    if sec then
        for _, row in ipairs(d.lootRows or d.bosses or {}) do
            if row.n == sec.title or (sec.trash and row == d.trashBoss) then return d, row end
        end
    end
    return d
end
function Codex.OpenJournal()
    local list = ui.list
    local d, row = Codex.JournalRow(list, list and (ui.which or 0) > 0 and sectionsOf(list)[ui.which] or nil)
    if d then FDJ.Journal.Open(d, "overview", row) end
end

local AREA_CITY = { [2918] = 1519, [2917] = 1637 }
local AREA_DUNGEON = { [1584] = "brd", [1585] = "brd", [2557] = "dm_west" }
function Codex.VendorSpot(npc)
    local n = Codex.Npcs and Codex.Npcs[npc]
    if not n then return nil end
    local seen = store().seen[npc]
    local at = seen and seen.at or (Addon.ProfessionData and Addon.ProfessionData.npcSpots and Addon.ProfessionData.npcSpots[npc])
    if type(at) == "table" and type(at[1]) == "number" and type(at[2]) == "number" and type(at[3]) == "number" then
        return { m = at[1], x = at[2] / 100, y = at[3] / 100, name = n[1] }
    end
    local area = AREA_CITY[n[3]] or n[3]
    local inside = FDJ.ByKey and FDJ.ByKey[AREA_DUNGEON[area or 0] or ""]
    if inside then return { d = inside, name = n[1] } end
    if Codex.DungeonAreas[area or 0] then
        local zone = areaName(area)
        for _, d in ipairs(FDJ.Dungeons or {}) do
            if zone and (d.name == zone or FDJ.DungeonTitle(d) == zone) then return { d = d, name = n[1] } end
        end
    end
    local m = FDJ.ZoneMap and FDJ.ZoneMap(areaName(area))
    return m and { m = m, name = n[1] } or nil
end
function Codex.ShowVendor(npc)
    local s = Codex.VendorSpot(npc)
    if not s then return end
    if s.d then
        if FDJ.Journal and FDJ.Journal.Open then FDJ.Journal.Open(s.d, "map") end
        return
    end
    if s.x and FDJ.Pins and FDJ.Pins.WaypointAt then FDJ.Pins.WaypointAt(s.m, s.x, s.y, s.name) end
    if FDJ.Pins and FDJ.Pins.OpenMap then FDJ.Pins.OpenMap(s.m) end
end
function Codex.VendorMenu(anchor)
    local list = ui.list
    local items, only = {}, nil
    for _, npc in ipairs(list and list.vendors or {}) do
        local n = Codex.Npcs and Codex.Npcs[npc]
        if n then
            local zone = areaName(AREA_CITY[n[3]] or n[3])
            only = npc
            items[#items + 1] = { text = n[1], tag = zone, disabled = Codex.VendorSpot(npc) == nil, onClick = function() Codex.ShowVendor(npc) end }
        end
    end
    if #items == 1 and not items[1].disabled then Codex.ShowVendor(only) return end
    if #items > 0 then Kit.Menu(anchor, items, 330) end
end

---------------------------------------------------------------- the picker: which dungeon, faction or vendor

local BANDS = { { 1, 30, "Levels 10 to 30" }, { 31, 50, "Levels 31 to 50" }, { 51, 99, "Levels 51 to 60" } }
-- the lists as columns: dungeons by level band, anything else in columns of 12
local function pickerColumns()
    local lists = visibleLists(catOf(ui.cat))
    local cols = {}
    if lists[1] and lists[1].range then
        local lvl = UnitLevel and UnitLevel("player") or 1
        for _, b in ipairs(BANDS) do
            local col = { title = b[3], lists = {}, mine = lvl >= b[1] and lvl <= b[2] }
            for _, l in ipairs(lists) do
                if l.range and l.range[1] >= b[1] and l.range[1] <= b[2] then col.lists[#col.lists + 1] = l end
            end
            if #col.lists > 0 then cols[#cols + 1] = col end
        end
    else
        local per = math.max(8, math.ceil(#lists / math.max(1, math.ceil(#lists / 12))))
        for i, l in ipairs(lists) do
            local c = math.floor((i - 1) / per) + 1
            cols[c] = cols[c] or { lists = {} }
            cols[c].lists[#cols[c].lists + 1] = l
        end
    end
    return cols
end

local FLY_COL, FLY_PAD = 216, 10
local function makeFlyCell(parent)
    local c = FDJ.NewFrame("Button", nil, parent)
    c.bg = Kit.Fill(c, C.white, 0, "BACKGROUND", 1)
    c.bar = c:CreateTexture(nil, "ARTWORK")
    c.bar:SetWidth(3)
    c.bar:SetPoint("TOPLEFT")
    c.bar:SetPoint("BOTTOMLEFT")
    c.bar:SetColorTexture(RGB(C.accent))
    c.face = Kit.Portrait(c, 18)
    c.face:SetPoint("LEFT", 8, 0)
    c.label = Kit.Text(c, 12, C.text)
    c.label:SetWordWrap(false)
    c.right = Kit.Text(c, "tiny", C.muted, "RIGHT")
    c.right:SetPoint("RIGHT", -8, 0)
    c:SetScript("OnEnter", function(self)
        if not self.on then self.bg:SetColorTexture(1, 1, 1, ui.hover) end
        self.label:SetTone(C.white)
        if self.label:IsTruncated() then Kit.Tip(self, self.label:GetText()) end
    end)
    c:SetScript("OnLeave", function(self)
        if not self.on then self.bg:SetColorTexture(1, 1, 1, 0) end
        self.label:SetTone(self.on and C.white or self.tone or C.text)
        Kit.HideTip()
    end)
    c:SetScript("OnClick", function(self)
        fly:Hide()
        pick(self.list)
    end)
    return c
end
local function buildFlyout()
    fly = CreateFrame("Frame", nil, UIParent)
    fly:SetFrameStrata("FULLSCREEN_DIALOG")
    fly:SetClampedToScreen(true)
    fly:EnableMouse(true)
    fly:Hide()
    -- a click anywhere else closes it
    fly.blocker = CreateFrame("Button", nil, UIParent)
    fly.blocker:SetFrameStrata("FULLSCREEN_DIALOG")
    fly.blocker:SetAllPoints(UIParent)
    fly.blocker:RegisterForClicks("AnyUp")
    fly.blocker:SetScript("OnClick", function() fly:Hide() end)
    fly.blocker:Hide()
    fly:SetFrameLevel(fly.blocker:GetFrameLevel() + 5)
    fly:SetScript("OnShow", function() fly.blocker:Show() end)
    fly:SetScript("OnHide", function()
        fly.blocker:Hide()
        if ui.banner and ui.banner.pick then ui.banner.pick:Paint() end
    end)
    Kit.Fill(fly, C.panel, 0.98, "BACKGROUND", 0)
    Kit.Edge(fly, C.border)
    local top = fly:CreateTexture(nil, "ARTWORK")
    Addon.UIKit.PixelLine(top, false, 2)
    top:SetPoint("TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", -1, -1)
    top:SetColorTexture(RGB(C.accent))
    fly:EnableKeyboard(true)
    fly:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            if not InCombatLockdown() then self:SetPropagateKeyboardInput(false) end
            self:Hide()
        elseif not InCombatLockdown() then
            self:SetPropagateKeyboardInput(true)
        end
    end)
    fly.cells = Kit.Pool(function() return makeFlyCell(fly) end)
    fly.heads = Kit.Pool(function()
        local h = CreateFrame("Frame", nil, fly)
        h:SetHeight(22)
        h.tint = Kit.Fill(h, C.accent, 0, "BACKGROUND", 1)
        h.text = Kit.Text(h, "tiny", C.muted)
        h.text:SetPoint("LEFT", 8, 0)
        h.mine = Kit.Text(h, "tiny", C.accent, "RIGHT")
        h.mine:SetPoint("RIGHT", -8, 0)
        h.rule = Kit.Line(h, "BOTTOM", C.borderDim, 0.9)
        return h
    end)
    fly.tints = Kit.Pool(function() return Kit.Fill(fly, C.accent, 0.05, "BACKGROUND", 1) end)
    fly.lines = Kit.Pool(function()
        local t = fly:CreateTexture(nil, "ARTWORK")
        Addon.UIKit.PixelLine(t, true)
        t:SetColorTexture(RGB(C.borderDim))
        return t
    end)
end
openFlyout = function(anchor)
    if not fly then buildFlyout() end
    if fly:IsShown() then fly:Hide() return end
    fly:SetScale(anchor:GetEffectiveScale() / UIParent:GetEffectiveScale())
    fly.cells:Reset()
    fly.heads:Reset()
    fly.tints:Reset()
    fly.lines:Reset()
    if fly.raids then fly.raids:Reset() end
    if ui.list and ui.list.raid and ui.list.encounter and FDJ.Journal and FDJ.Journal.PaintWideArt then
        local lists = visibleLists(catOf(ui.cat))
        local ready = #lists <= 6
        for _, l in ipairs(lists) do if not l.encounter then ready = false end end
        if ready then Loot.RaidPicker(anchor, lists) return end
    end
    local cols = pickerColumns()
    local dungeons = ui.cat == "dungeons"
    local cellH = dungeons and 27 or 28
    local function width(fs) return Addon.UIKit.FullWidth(fs) end
    -- fill every cell first, then size the columns to the longest name and range so nothing is cut
    local widest, widestRight, built = 0, 0, {}
    for ci, col in ipairs(cols) do
        built[ci] = {}
        for _, l in ipairs(col.lists) do
            local c = fly.cells:Get()
            c.list = l
            c.on = l == ui.list
            c.bar:SetShown(c.on)
            c.bg:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], c.on and ui.chosen or 0)
            c.face:SetShown(dungeons)
            if dungeons then c.face:SetCreature(lastFace(l), "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01") end
            c.label:SetText(l.name)
            c.tone = l.range and levelTone(l.range) == C.dim and C.muted or C.text
            c.label:SetTone(c.on and C.white or c.tone)
            c.face:SetAlpha(l.range and levelTone(l.range) == C.dim and 0.5 or 1)
            local wished = l.dungeon and FDJ.Runs and FDJ.Runs.WishCount and FDJ.Runs.WishCount(l.dungeon) or 0
            local right = rightOf(l)
            if wished > 0 then right = wishText(wished) .. (right and ("   " .. right) or "") end
            c.right:SetText(right or "")
            widest = math.max(widest, width(c.label))
            widestRight = math.max(widestRight, width(c.right))
            built[ci][#built[ci] + 1] = c
        end
    end
    local lead = dungeons and 32 or 10
    local colW = math.max(FLY_COL - 20, math.ceil(lead + widest + 14 + widestRight + 10))
    local tallest = 0
    for ci, col in ipairs(cols) do
        local x = FLY_PAD + (ci - 1) * (colW + 9)
        local y = FLY_PAD + 2
        if col.title then
            local h = fly.heads:Get()
            h:SetPoint("TOPLEFT", x, -y)
            h:SetWidth(colW)
            h.text:SetText(col.title:upper())
            h.text:SetTone(col.mine and C.accent or C.muted)
            h.mine:SetText(col.mine and "your level" or "")
            y = y + 26
        end
        for _, c in ipairs(built[ci]) do
            c:SetSize(colW, cellH)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", x, -y)
            c.right:SetWidth(math.ceil(widestRight) + 1)
            c.label:ClearAllPoints()
            c.label:SetPoint("LEFT", lead, 0)
            c.label:SetPoint("RIGHT", c.right, "LEFT", -8, 0)
            y = y + cellH
        end
        if col.mine then
            local t = fly.tints:Get()
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", fly, "TOPLEFT", x, -FLY_PAD)
            t:SetSize(colW, y - FLY_PAD)
            t:Show()
        end
        if ci > 1 then
            local ln = fly.lines:Get()
            ln:ClearAllPoints()
            ln:SetPoint("TOPLEFT", fly, "TOPLEFT", x - 5, -FLY_PAD)
            ln:SetPoint("BOTTOMLEFT", fly, "BOTTOMLEFT", x - 5, FLY_PAD)
            ln:Show()
        end
        tallest = math.max(tallest, y)
    end
    fly:SetSize(FLY_PAD * 2 + #cols * colW + (#cols - 1) * 9, tallest + FLY_PAD)
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if sw > 300 and sh > 300 then
        fly:SetScale(math.min(fly:GetScale(), (sw - 16) / fly:GetWidth(), (sh - 16) / fly:GetHeight()))
    end
    fly:ClearAllPoints()
    -- its top edge sits on the dropdown's bottom edge
    fly:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, 1)
    fly:Show()
end
function Codex.CloseFlyout() if fly then fly:Hide() end end

---------------------------------------------------------------- the rail: sections of the list

local function chooseSection(index)
    if not ui.list then return end
    rememberScroll()
    local sec = (ui.list.sets or ui.list.encounter) and sectionsOf(ui.list)[index]
    saved().sec[ui.list.key] = sec and sec.title or index
    scrollTop()
    Codex.Refresh()
end

local RAIL_ROW, FACE_MIN, FACE_MAX = 30, 36, 44
local function makeRailButton(parent)
    local b = FDJ.NewFrame("Button", nil, parent)
    b:SetHeight(RAIL_ROW)
    b.bg = Kit.Fill(b, C.white, 0, "BACKGROUND", 0)
    b.wash = Kit.Gradient(b, "HORIZONTAL", C.accent, 0.34, 0.06, "BACKGROUND", 1)
    b.wash:SetAllPoints()
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetWidth(3)
    b.bar:SetPoint("TOPLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMLEFT", 0, 0)
    b.bar:SetColorTexture(RGB(C.accent))
    b.face = Kit.Portrait(b, 24)
    b.face:SetPoint("CENTER", b, "LEFT", 25, 0)
    b.face.face:ClearAllPoints()
    b.face.face:SetPoint("TOPLEFT", 1, -1)
    b.face.face:SetPoint("BOTTOMRIGHT", -1, 1)
    b.face:EnableMouse(false)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("CENTER", b.face)
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetPoint("CENTER", b.face)
    b.under = b:CreateTexture(nil, "ARTWORK")
    Addon.UIKit.PixelLine(b.under)
    b.under:SetPoint("BOTTOMLEFT", 8, -5)
    b.under:SetPoint("BOTTOMRIGHT", -8, -5)
    Kit.Paint(b.under, C.border, 0.8)
    b.label = Kit.Text(b, 12, C.tab)
    b.label:SetPoint("LEFT", 50, 0)
    b.label:SetWordWrap(true)
    b.star = Kit.Text(b, 12, C.muted, "RIGHT")
    b.star:SetPoint("RIGHT", -10, 0)
    b.label:SetPoint("RIGHT", b.star, "LEFT", -6, 0)
    b:SetScript("OnEnter", function(self) if not self.on then self.bg:SetColorTexture(1, 1, 1, 0.045) end end)
    b:SetScript("OnLeave", function(self) self.bg:SetColorTexture(1, 1, 1, 0) end)
    b:SetScript("OnClick", function(self) chooseSection(self.index) end)
    b:EnableMouseWheel(false)
    return b
end

local function qualityTone(sec)
    local count, best = {}, nil
    for _, id in ipairs(sec.items or {}) do
        local q = select(3, C_Item.GetItemInfo(id)) or (Codex.Quality and Codex.Quality[id])
        if q then
            count[q] = (count[q] or 0) + 1
            if not best or count[q] > count[best] or (count[q] == count[best] and q > best) then best = q end
        end
    end
    local qc = best and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[best]
    return qc and { qc.r, qc.g, qc.b } or nil
end
local function paintRailButton(b, sec, index, on, allLabel, list, st, size)
    b.index, b.on = index, on
    b.face:SetSize(size, size)
    b.bg:SetColorTexture(1, 1, 1, 0)
    b.wash:SetShown(on)
    b.bar:SetShown(on)
    b.face:Hide()
    b.icon:Hide()
    b.dot:Hide()
    b.under:SetShown(sec == nil)
    Addon.UIKit.Crop(b.icon)
    b.icon:SetSize(size - 2, size - 2)
    local tone = on and C.white or C.tab
    local name = sec and (sec.title and Codex.SecTitle(sec) or allLabel) or allLabel
    local function picture(tex, whole)
        b.icon:SetTexture(tex or 134400)
        if whole then b.icon:SetTexCoord(0, 1, 0, 1) end
        b.icon:Show()
    end
    if not sec then
        local raid = list.raid and raidIcon(list)
        local face = not raid and lastFace(list)
        if face then b.face:SetCreature(face) b.face:Show() else picture(raid or catIcon(ui.cat), raid) end
    elseif sec.boss and sec.icon and not sec.face then picture(sec.icon, true)
    elseif sec.face or sec.trash or sec.boss then
        b.face:SetCreature(sec.face, sec.trash and FDJ.TRASH_ICON or nil)
        b.face:Show()
    elseif sec.set then
        local info = sec.group and sec.group[4] == "tier" and readSet(sec.set)
        local cls = info and info.classes and #info.classes == 1 and info.classes[1]
        if cls and setClassTexture(b.icon, cls) then
            tone = classColour(cls)
            b.icon:Show()
        else
            picture(setIcon(sec))
            tone = qualityTone(sec) or tone
        end
    elseif sec.level or sec.standing then
        local locked = sec.level and st and st.level < sec.level
        local dot = sec.level and (STANDING_TONE[sec.level] or C.text) or C.muted
        if locked and not on then tone = C.muted end
        Codex.View.StandingMark(b.dot, sec, dot, locked)
    else
        if sec.rank and not on then
            local mine = Codex.MyRank()
            if mine and mine < sec.rank[1] then tone = C.muted elseif mine and mine <= sec.rank[2] then tone = C.good end
        end
        picture(sec.icon or (sec.items[1] and (C_Item.GetItemIconByID(sec.items[1]) or select(5, instant(sec.items[1])))))
    end
    b.face.ring:SetVertexColor(RGB(on and C.accent or sec and sec.rare and C.info or C.border))
    b.label:SetText(name)
    b.label:SetTone(tone)
    local wished = sec and wishedIn(sec.items) or 0
    local n = sec and not sec.set and Codex.View.Size(sec) or 0
    b.star:SetWidth(0)
    b.star:SetTone(on and C.white or C.muted)
    b.star:SetText(wished > 0 and wishText(wished) or n > 0 and tostring(n) or "")
    b.star:SetWidth(math.ceil(b.star:GetStringWidth() or 0) + 1)
end

local function paintRail(list, sections, which, st)
    local r = ui.rail
    r.head:Dress(list, sections, st)
    if list.raid then
        for _, sec in ipairs(sections) do
            sec.boss = true
            -- a face where one is known, then the speedrun picture, then a skull
            sec.icon = sec.icon or raidIcon(list, sec.title)
        end
    end
    r.buttons:Reset()
    local y = 0
    local chosenY, chosenH
    local rowH = RAIL_ROW
    if list.dungeon or list.raid or list.world then
        rowH = math.max(FACE_MIN, math.min(FACE_MAX, math.floor(((r:GetHeight() or 0) - 10) / (#sections + 1)) - 1))
    end
    local function add(sec, index)
        local b = r.buttons:Get()
        b:SetPoint("TOPLEFT", 0, -y)
        b:SetPoint("RIGHT", r.content, "RIGHT", 0, 0)
        paintRailButton(b, sec, index, which == index, (list.dungeon or list.raid) and Tr("All bosses") or list.world and Tr("All bosses") or Tr("All items"), list, st, rowH - 6)
        b:SetHeight(math.max(rowH, math.ceil(b.label:GetStringHeight() or 0) + 8))
        if which == index then chosenY, chosenH = y, b:GetHeight() end
        y = y + b:GetHeight() + 1
        -- room for the line under the first row
        if not sec then y = y + 10 end
    end
    -- sets nobody knows the source of start folded away
    local kept = store()
    if not kept.foldSeeded then
        kept.foldSeeded = true
        kept.setFold = kept.setFold or {}
        kept.setFold["Source not known yet"] = true
    end
    local fold = kept.setFold or {}
    r.heads:Reset()
    if not list.sets then add(nil, 0) end
    local lastGroup
    for i, s in ipairs(sections) do
        if s.group and s.group[2] ~= lastGroup then
            lastGroup = s.group[2]
            local h = r.heads:Get()
            h.group = s.group[2]
            if y > 0 then y = y + 8 end
            h:SetPoint("TOPLEFT", 0, -y)
            h:SetPoint("RIGHT", r.content, "RIGHT", 0, 0)
            Kit.Crisp(h.chev, fold[h.group] and "fc:icon-chevron-right" or "fc:icon-chevron-down", 8)
            local classIcon = s.group[3] ~= nil and setClassTexture(h.icon, s.group[3]) or false
            h.icon:SetShown(classIcon)
            h.hl:SetColorTexture(1, 1, 1, 0)
            local n = 0
            for _, o in ipairs(sections) do if o.group and o.group[2] == s.group[2] then n = n + 1 end end
            h.count:SetText(tostring(n))
            h.count:SetWidth(math.ceil(h.count:GetStringWidth() or 0) + 1)
            h.text:SetText(s.group[2])
            h.text:SetTone(s.group[3] and classColour(s.group[3]) or C.accent)
            h.text:ClearAllPoints()
            h.text:SetPoint("LEFT", classIcon and 36 or 18, 0)
            h.text:SetPoint("RIGHT", h.count, "LEFT", -6, 0)
            y = y + 24
        end
        if not (s.group and fold[s.group[2]]) then add(s, i) end
    end
    r:SetContentHeight(y)
    -- keep the chosen one in view
    local key = list.key .. "|" .. tostring(which)
    local height = r:GetHeight() or 0
    if chosenY and height > 0 and (key ~= r.lastKey or height ~= r.lastSize or chosenY ~= r.lastY or chosenH ~= r.lastH) then
        local top = r:GetVerticalScroll() or 0
        if chosenY < top or chosenY + chosenH > top + height then
            r:To(math.max(0, chosenY - math.min(chosenH, math.max(0, height - chosenH))))
        end
    end
    r.lastSize, r.lastY, r.lastH = height, chosenY, chosenH
    r.lastKey = key
end

local function paintAll()
    for _, b in ipairs(ui.tabs.buttons) do b:Paint() end
    ui.tabs:Fit()
    local finding = ui.query ~= "" or ui.cat == "wish"
    local list = not finding and ui.list or nil
    if ui.lootList ~= list then
        ui.wishOnly, ui.favorProf, ui.hideLearnt, ui.folds = nil, nil, nil, nil
        ui.lootList = list
    end
    local sections = list and sectionsOf(list) or {}
    local which = 0
    if list then
        which = saved().sec[list.key]
        -- Older raid selections were numbered as trash, bosses, then special
        -- drops. Store the title so a newly identified drop cannot shift them.
        if list.encounter and type(which) == "number" and which > 0 then
            local raid, old = list.encounter, {}
            if raid.trashBoss then old[#old + 1] = "Trash" end
            for _, boss in ipairs(raid.bosses) do old[#old + 1] = boss.n end
            if raid.unknownBoss then old[#old + 1] = raid.unknownBoss.n end
            if raid.pendingLoot then old[#old + 1] = raid.pendingLoot.n end
            for _, r in ipairs(raid.rewards or {}) do old[#old + 1] = r.title end
            which = old[which]
            saved().sec[list.key] = which
        end
        if (list.sets or list.encounter) and type(which) == "string" then
            local found
            for i, sec in ipairs(sections) do if sec.title == which then found = i end end
            which = found
        end
        local firstOnly = list.sets ~= nil
        if #sections <= 1 then which = ((list.sets or list.raid) and #sections == 1) and 1 or 0
        elseif which == nil or which > #sections or (which == 0 and firstOnly) then
            which = (list.world or list.sets) and 1 or 0
        end
    end
    ui.which = which
    ui.table.view:Dress(Loot.Page(list), Loot.Mode(list, which), finding and ui.table.head or ui.banner)
    ui.banner:SetShown(not finding)
    ui.body:SetPoint("TOPLEFT", finding and ui.tabs or ui.banner, "BOTTOMLEFT", 0, -10)
    local st = list and paintBanner(list) or nil
    local railOn = list and #sections > 1
    local sideWidth = Loot.SideWidth()
    ui.side:SetWidth(sideWidth)
    ui.side:SetShown(railOn and true or false)
    ui.table:ClearAllPoints()
    ui.table:SetPoint("TOPLEFT", ui.body, "TOPLEFT", railOn and (sideWidth + 10) or 0, 0)
    ui.table:SetPoint("BOTTOMRIGHT", ui.body, "BOTTOMRIGHT", 0, 0)
    if railOn then paintRail(list, sections, which, st) end
    if ui.restore then
        ui.restore = nil
        local key = viewKey()
        local at = scrolls[key]
        if at and at > 0 and not finding then
            C_Timer.After(0, function() if key == viewKey() then ui.table.scroll:To(at) end end)
        end
    end
    local bits = Codex.View.Paint(list, sections, which, st)
    -- footer: where the numbers come from, and what you have to spend
    if list then
        local learnt, priced = false, false
        for _, npc in ipairs(list.vendors or {}) do if store().seen[npc] then learnt = true end end
        for _, e in ipairs(list.items or {}) do if type(e) == "table" then priced = true break end end
        if list.vendors then
            local newest
            for _, npc in ipairs(list.vendors) do
                local seen = store().seen[npc]
                if seen and seen.t and (not newest or seen.t > newest) then newest = seen.t end
            end
            local ago
            if newest then
                local days = math.floor((time() - newest) / 86400)
                ago = days <= 0 and "Prices checked at the vendor today" or days == 1 and "Prices checked at the vendor yesterday" or Addon.Tr("Prices checked at the vendor %d days ago"):format(days)
            end
            local msg = ago or (priced and (ui.cat == "pvp" and "Gold prices from Wowhead" or "Prices from Wowhead"))
            if msg then table.insert(bits, 1, msg) end
        elseif list.template then
            table.insert(bits, 1, Addon.Tr("Bosses only · Loot unconfirmed"))
        elseif list.sections and not finding and bits.dropSource then
            table.insert(bits, 1, bits.dropSource)
        end
    end
    local filtered = bits.filtered == true
    local purse = purseText(list) or ""
    ui.purse:SetText(purse)
    ui.body:SetPoint("BOTTOMRIGHT", 0, (#bits > 0 or purse ~= "" or list and not list.sets) and 22 or 4)
    ui.note:SetWidth(0)
    ui.note:SetText(table.concat(bits, FDJ.Paint(C.dim, "   ·   ")))
    ui.noteBtn:SetShown(filtered)
    -- the note takes what it needs, short of the link and what you have to spend
    local linkW = filtered and (math.ceil(ui.noteBtn.text:GetStringWidth() or 0) + 2) or 0
    if filtered then ui.noteBtn:SetWidth(linkW) end
    local all = ui.inner:GetWidth() or 0
    if all <= 0 then all = 900 end
    local room = all - 2 - math.ceil(ui.purse:GetStringWidth() or 0) - 16 - (filtered and (linkW + 12) or 0)
    ui.note:SetWidth(math.max(60, math.min(math.ceil(ui.note:GetStringWidth() or 0) + 2, room)))
end

-- clear the filters on this list
function Codex.ShowEverything()
    ui.wishOnly, ui.favorProf, ui.hideLearnt, ui.folds = nil, nil, nil, nil
    ui.slot = nil
    saved().usable[ui.list and ui.query == "" and ui.list.key or "found"] = false
    Codex.Refresh()
end

-- from a search or the wishlist: open the list an item comes from, on its section
function Codex.GoTo(hit)
    if not (hit and hit.list) then return end
    if ui.query ~= "" or ui.cat == "wish" then
        ui.back = { text = ui.tabs.box:GetText(), query = ui.query, wish = ui.query == "",
            offset = ui.table.scroll:GetVerticalScroll() or 0, slot = ui.slot }
    elseif ui.list and ui.list.sets then
        ui.back = { list = ui.list, cat = ui.cat, text = "", query = "", offset = ui.table.scroll:GetVerticalScroll() or 0 }
    end
    ui.query = ""
    ui.tabs.box:SetText("")
    ui.cat = hit.cat or ui.cat
    store().cat = ui.cat
    ui.list = hit.list
    ui.wishOnly, ui.favorProf, ui.hideLearnt, ui.folds = nil, nil, nil, nil
    local s = store()
    s.last = s.last or {}
    s.last[ui.cat] = hit.list.key
    local si = 0
    for i, sec in ipairs(sectionsOf(hit.list)) do
        if hit.sec and (sec == hit.sec or sec.title == hit.sec.title) then si = i break end
        for _, sub in ipairs(hit.sec and sec.sub or {}) do if sub == hit.sec then si = i end end
    end
    saved().sec[hit.list.key] = (hit.list.encounter or hit.list.sets) and si > 0 and hit.sec.title or si
    ui.slot = nil
    if hit.id and not (usableByMe(hit.id) and Codex.ClassFits(hit.id)) then saved().usable[hit.list.key] = false end
    scrollTop()
    ui.restore = nil
    if hit.id then ui.flashID, ui.flashUntil = hit.id, GetTime() + 1.2 end
    Codex.Refresh()
    if hit.id then C_Timer.After(1.3, function() if ui.flashID == hit.id then ui.flashID, ui.flashUntil = nil, nil Codex.Refresh() end end) end
end

---------------------------------------------------------------- building

function Codex.Build(page)
    if FDJ.SyncTheme then FDJ.SyncTheme() end
    -- every class's sets show until you pick My class
    allClasses = saved().allClasses
    if allClasses == nil then allClasses = true end
    local inner = CreateFrame("Frame", nil, page)
    inner:SetPoint("TOPLEFT", 0, -54)
    inner:SetPoint("BOTTOMRIGHT", 0, 12)
    ui.tabs = buildTabs(inner)
    ui.tabs:SetPoint("TOPLEFT", 0, 0)
    ui.tabs:SetPoint("TOPRIGHT", 0, 0)
    ui.banner = buildBanner(inner)
    ui.banner:SetPoint("TOPLEFT", ui.tabs, "BOTTOMLEFT", 0, -10)
    ui.banner:SetPoint("TOPRIGHT", ui.tabs, "BOTTOMRIGHT", 0, -10)
    ui.banner:HookScript("OnSizeChanged", function() FDJ.Debounce("codex-banner", 0.05, function() if ui.banner:IsVisible() then Codex.Refresh() end end) end)
    ui.body = CreateFrame("Frame", nil, inner)
    ui.body:SetPoint("TOPLEFT", ui.banner, "BOTTOMLEFT", 0, -10)
    ui.body:SetPoint("BOTTOMRIGHT", 0, 22)
    ui.side = Codex.View.Panel(ui.body)
    ui.side:SetPoint("TOPLEFT", 0, 0)
    ui.side:SetPoint("BOTTOMLEFT", 0, 0)
    ui.rail = Kit.Scroller(ui.side)
    ui.rail:SetPoint("TOPLEFT", 5, -47)
    ui.rail:SetPoint("BOTTOMRIGHT", -3, 6)
    ui.rail.head = Codex.View.SideHead(ui.side)
    ui.rail.buttons = Kit.Pool(function() return makeRailButton(ui.rail.content) end)
    -- a class heading over its sets
    ui.rail.heads = Kit.Pool(function()
        -- click to fold a class's sets away
        local h = FDJ.NewFrame("Button", nil, ui.rail.content)
        h:SetHeight(24)
        h.chev = h:CreateTexture(nil, "ARTWORK")
        h.chev:SetSize(8, 8)
        h.chev:SetPoint("LEFT", 4, 0)
        h.chev:SetVertexColor(RGB(C.muted))
        h.icon = h:CreateTexture(nil, "ARTWORK")
        h.icon:SetSize(14, 14)
        h.icon:SetPoint("LEFT", 16, 0)
        h.text = Kit.Text(h, 12, C.muted)
        h.text:SetPoint("LEFT", 36, 0)
        h.text:SetWordWrap(false)
        h.count = Kit.Text(h, "tiny", C.muted, "RIGHT")
        h.count:SetPoint("RIGHT", -10, 0)
        h.rule = Kit.Line(h, "BOTTOM", C.borderDim, 0.9)
        h.hl = Kit.Fill(h, C.white, 0, "BACKGROUND", 1)
        h:SetScript("OnEnter", function(self)
            self.hl:SetColorTexture(1, 1, 1, ui.hover)
            if self.text:IsTruncated() then Kit.Tip(self, self.text:GetText()) end
        end)
        h:SetScript("OnLeave", function(self) self.hl:SetColorTexture(1, 1, 1, 0) Kit.HideTip() end)
        h:SetScript("OnClick", function(self)
            local st = store()
            st.setFold = st.setFold or {}
            st.setFold[self.group] = not st.setFold[self.group] or nil
            Codex.Refresh()
        end)
        return h
    end)
    ui.table = Codex.View.Build(ui.body)
    ui.table.view = Codex.View.Selector(ui.banner)
    Kit.OnRepaint(function() if Codex.Refresh then Codex.Refresh() end end)
    ui.note = Kit.Text(inner, "tiny", C.muted)
    ui.note:SetPoint("BOTTOMLEFT", 2, 2)
    ui.purse = Kit.Text(inner, "small", C.text, "RIGHT")
    ui.purse:SetPoint("BOTTOMRIGHT", 0, 2)
    ui.noteBtn = CreateFrame("Button", nil, inner)
    ui.noteBtn:SetSize(110, 16)
    ui.noteBtn:SetPoint("BOTTOMLEFT", ui.note, "BOTTOMRIGHT", 12, -2)
    ui.noteBtn.text = Kit.Text(ui.noteBtn, "tiny", C.accent)
    ui.noteBtn.text:SetPoint("LEFT", 0, 0)
    ui.noteBtn.text:SetText("Show everything")
    ui.noteBtn.line = ui.noteBtn:CreateTexture(nil, "ARTWORK")
    Addon.UIKit.PixelLine(ui.noteBtn.line)
    ui.noteBtn.line:SetPoint("TOPLEFT", ui.noteBtn.text, "BOTTOMLEFT", 0, -1)
    ui.noteBtn.line:SetPoint("TOPRIGHT", ui.noteBtn.text, "BOTTOMRIGHT", 0, -1)
    Kit.Paint(ui.noteBtn.line, C.accent, 0.5)
    ui.noteBtn:SetScript("OnEnter", function(self) self.text:SetTone(C.white) Kit.Paint(self.line, C.white, 0.7) end)
    ui.noteBtn:SetScript("OnLeave", function(self) self.text:SetTone(C.accent) Kit.Paint(self.line, C.accent, 0.5) end)
    ui.noteBtn:SetScript("OnHide", function(self) self.text:SetTone(C.accent) Kit.Paint(self.line, C.accent, 0.5) end)
    ui.noteBtn:SetScript("OnClick", function() Codex.ShowEverything() end)
    ui.noteBtn:Hide()
    ui.inner = inner
    ui.page = page
    page:HookScript("OnHide", function()
        stopFeed()
        retry:Hide()
        if Codex.StopWarm then Codex.StopWarm() end
    end)
    page:HookScript("OnShow", function()
        if next(waiting) then retry:Show() end
        Codex.Warm()
        -- inside a dungeon, open on it
        local here = dungeonHere(visibleLists(catOf("dungeons")))
        if here and here ~= ui.lastHere and ui.query == "" then
            ui.lastHere = here
            ui.cat = "dungeons"
            store().cat = ui.cat
            ui.slot = nil
            ui.list = here
        elseif not here then ui.lastHere = nil end
        if not ui.list and ui.cat ~= "wish" and ui.query == "" then
            local last = store().cat or "dungeons"
            if last ~= "wish" and not catOf(last) then last = "dungeons" end
            openCategory(last)
            return
        end
        Codex.Refresh()
    end)
    FDJ:On("FDJ_WISHES", function() if ui.page:IsVisible() then FDJ.Debounce("codex-wish", 0, Codex.Refresh) end end)
end

local function priceNotice(list)
    for _, npc in ipairs(list.vendors) do if store().seen[npc] then return nil end end
    for _, e in ipairs(list.items or {}) do if type(e) == "table" then return nil end end
    local n = Codex.Npcs and Codex.Npcs[list.vendors[1]]
    local z = n and areaName(n[3])
    return n and Addon.Tr("Prices not checked yet. Visit %s%s to fill them in."):format(n[1], z and Addon.Tr(" in %s"):format(z) or "") or "Prices not checked yet. Visit the vendor to fill them in."
end

function Codex.Refresh()
    if not (ui.page and ui.page:IsVisible()) then return end
    if ui.query == "" and next(queued) then stopFeed() end
    curCache = {}
    if not ui.list and ui.cat ~= "wish" then ui.list = visibleLists(catOf(ui.cat))[1] end
    paintAll()
end

function Codex.Toggle()
    if Addon.TogglePagePopout then Addon.TogglePagePopout("codex", "Codex")
    elseif FojjiCore and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("codex") end
end

if Addon.Keybinds then
    Addon.Keybinds.Register({ id = "codex", label = "Codex", group = "Windows", groupOrder = 1, order = 25,
        run = function() Codex.Toggle() end })
end

-- the FojjiCore window asks for this when it builds its pages
function Addon.CreateCodexPage(page) Codex.Build(page) end

-- The Codex opens from FojjiCore's own minimap button (right-click) and /fc codex.

-- Asks the server for every Codex item in the background, once a session, so lists open with names
do
    local warm, ids, at, wait
    function Codex.StopWarm()
        if warm then warm:Hide() end
    end
    function Codex.Warm()
        if warm then if at and at <= #ids then warm:Show() end return end
        warm = CreateFrame("Frame")
        ids, at, wait = {}, 1, 0
        local have = {}
        for _, h in ipairs(Codex.Index()) do
            if type(h.id) == "number" and not have[h.id] then have[h.id] = true ids[#ids + 1] = h.id end
        end
        for id in pairs(Codex.Gone or {}) do if not have[id] then ids[#ids + 1] = id end end
        warm:SetScript("OnUpdate", function(self, dt)
            wait = wait + dt
            if wait < 0.1 then return end
            wait = 0
            if InCombatLockdown() then return end
            local asked, stop = 0, math.min(#ids, at + 59)
            while at <= stop and asked < 20 do
                local id = ids[at]
                at = at + 1
                if not (dead[id] or waiting[id] or queued[id]) and not cachedInGame(id) then ask(id) asked = asked + 1 end
            end
            if at > #ids then
                self:Hide()
                self:SetScript("OnUpdate", nil)
                ids, at = nil, nil
            end
        end)
        warm:Show()
    end
end

---------------------------------------------------------------- checking the lists against the game

-- /fc codex scan: asks the game for every item in every list, and keeps what it says
-- (name, quality and any "Requires ..." lines), so the lists can be corrected from it
local scanner
local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function requires(id)
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
    if not ok or type(data) ~= "table" or not data.lines then return nil end
    local pre = type(ITEM_REQ_SKILL) == "string" and ITEM_REQ_SKILL:match("^(.-)%%s") or "Requires "
    local out
    for i = 2, #data.lines do
        local text = data.lines[i].leftText
        if type(text) == "string" and not secret(text) and pre ~= "" and text:sub(1, #pre) == pre then
            out = out or {}
            out[#out + 1] = plain(text)
        end
    end
    return out
end
local function startScan()
    if scanner and scanner:IsShown() then FDJ.Print("Codex check is already running.") return end
    local ids, have = {}, {}
    for _, h in ipairs(Codex.Index()) do
        if type(h.id) == "number" and not have[h.id] then have[h.id] = true ids[#ids + 1] = h.id end
    end
    local result = { t = time(), items = {} }
    store().scan = result
    local tries, last, at, done, found, gone = {}, {}, 1, 0, 0, 0
    local pending = {}
    scanner = scanner or CreateFrame("Frame")
    local wait = 0
    FDJ.Print(("Codex check: looking up %d items. This takes a few minutes; keep playing."):format(#ids))
    scanner:SetScript("OnUpdate", function(self, dt)
        wait = wait + dt
        if wait < 0.1 then return end
        wait = 0
        if InCombatLockdown() then return end
        local asked = 0
        while at <= #ids and asked < 8 and #pending < 64 do
            local id = ids[at]
            at = at + 1
            asked = asked + 1
            pending[#pending + 1] = id
            if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
            last[id] = GetTime()
            tries[id] = 1
        end
        -- see which have come back
        local now = GetTime()
        for i = #pending, 1, -1 do
            local id = pending[i]
            local name, _, quality = C_Item.GetItemInfo(id)
            if name then
                result.items[id] = { name, quality, requires(id) }
                found = found + 1
                table.remove(pending, i)
            elseif now - last[id] > 2 then
                if tries[id] >= 4 then
                    result.items[id] = 0
                    gone = gone + 1
                    table.remove(pending, i)
                else
                    tries[id] = tries[id] + 1
                    last[id] = now
                    if C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
                end
            end
        end
        local total = found + gone
        if total >= done + 500 then
            done = total - total % 500
            FDJ.Print(("Codex check: %d of %d"):format(total, #ids))
        end
        if at > #ids and #pending == 0 then
            self:Hide()
            self:SetScript("OnUpdate", nil)
            result.done = time()
            FDJ.Print(("Codex check done: %d found, %d unresolved. Type /reload to save it."):format(found, gone))
        end
    end)
    scanner:Show()
end

-- /fc codex vendors: the vendors in the lists you haven't opened yet, and where they are
local function vendorsLeft()
    local seen = store().seen
    local left, total = 0, 0
    local npcs = Codex.Npcs or {}
    for _, cat in ipairs(Codex.Data or {}) do
        for _, list in ipairs(cat.lists) do
            local missing = {}
            for _, npc in ipairs(list.vendors or {}) do
                total = total + 1
                if not seen[npc] then
                    left = left + 1
                    local n = npcs[npc]
                    missing[#missing + 1] = n and (n[1] .. (zoneName(n[3]) and (" (" .. zoneName(n[3]) .. ")") or "")) or ("NPC " .. npc)
                end
            end
            if #missing > 0 then FDJ.Print(list.name .. ": " .. table.concat(missing, ", ")) end
        end
    end
    FDJ.Print(("Codex vendors: %d of %d opened. Opening one records what it sells and its prices."):format(total - left, total))
end

function Codex.Slash(rest)
    local cmd = type(rest) == "string" and rest:lower():match("^%s*(%S+)") or ""
    if cmd == "scan" or cmd == "check" then startScan() return true end
    if cmd == "vendors" then vendorsLeft() return true end
    return false
end

Codex.In = {
    store = store, saved = saved, secret = secret, mySide = mySide, instant = instant, owns = owns, upgrade = upgrade, wornLevel = wornLevel,
    needLevel = needLevel, needText = needText, needFromItem = needFromItem, standingLabel = standingLabel, STANDING_TONE = STANDING_TONE,
    priceBits = priceBits, canPay = canPay, priceValue = priceValue, rankOrder = rankOrder, num = num, priceNotice = priceNotice,
    itemTip = itemTip, classColour = classColour, className = className, classesFromMask = classesFromMask,
    bestSource = bestSource, pieceOrder = pieceOrder, areaName = areaName, nameOf = nameOf, searchName = searchName, feed = feed,
    SLOT_FILTER = SLOT_FILTER, SLOT_ORDER = SLOT_ORDER, INV_SLOTS = INV_SLOTS, ARMOUR_NAME = ARMOUR_NAME, slotFits = slotFits,
    dead = dead, exists = exists, whenLoaded = whenLoaded, usableByMe = usableByMe, lastFace = lastFace, raidIcon = raidIcon,
    listIcon = listIcon, setIcon = setIcon, catIcon = catIcon, chooseSection = chooseSection, rememberScroll = rememberScroll, scrollTop = scrollTop,
    Loot = Loot, anyClass = function() return allClasses end, paintLater = function() pendingPaint = true end,
}
