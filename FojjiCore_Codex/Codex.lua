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

local ROW_H, HEAD_H, GAP, SET_H = 34, 28, 12, 52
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
    return sec.rare and (sec.title .. "  |cffa9b4c8Rare|r") or sec.title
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
                live[id] = Codex.CostRead(id, cost)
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
            key, title = 100 + e[3], ("Rank %d"):format(e[3])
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
local function currencyPart(c)
    if c[1] == HONOUR then return FDJ.Paint(C.amber, num(c[2]) .. " Honour") end
    local tex = c[3]
    if not tex and c[1] and c[1] > 0 and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local info = C_CurrencyInfo.GetCurrencyInfo(c[1])
        tex = info and info.iconFileID
    end
    if not tex and c[4] then tex = currencyByName(c[4]) end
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
    if e[3] and e[3] > 0 then return ("Rank %d"):format(e[3]) end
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
    local pat = type(ITEM_REQ_REPUTATION) == "string" and ("^" .. ITEM_REQ_REPUTATION:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$")
    local req = type(ITEM_REQ_SKILL) == "string" and ("^" .. ITEM_REQ_SKILL:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$")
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
local waiting, dead = {}, {}
local nameQueue, queued = {}, {}
local pendingPaint
local function paintLoaded()
    if InCombatLockdown() then pendingPaint = true return end
    pendingPaint = nil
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
function Codex.IsGone(id)
    return Codex.Gone and Codex.Gone[id] and not C_Item.GetItemInfo(id) or false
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
    if wanted or ok ~= false then repaintSoon() end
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
    if C_Item.DoesItemExistByID then
        local ok, yes = pcall(C_Item.DoesItemExistByID, itemID)
        if ok and yes == false then return false end
    end
    return true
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
        store().seen[id] = { t = time(), items = items }
        if Codex.ForgetIndex then Codex.ForgetIndex() end
        if Codex.Refresh then Codex.Refresh() end
    end
end
FDJ:On("MERCHANT_SHOW", function() C_Timer.After(0.3, function() pcall(Codex.Learn) end) end)
local function repChanged() if Codex.Refresh then Codex.Refresh() end end
FDJ:On("UPDATE_FACTION", function() FDJ.Debounce("codex-rep", 0.5, repChanged) end)

---------------------------------------------------------------- sets: who wears them

local CLASS_FILE = { [1] = "WARRIOR", [2] = "PALADIN", [3] = "HUNTER", [4] = "ROGUE", [5] = "PRIEST", [7] = "SHAMAN", [8] = "MAGE", [9] = "WARLOCK", [11] = "DRUID" }
local CLASS_ORDER = { 1, 2, 3, 4, 5, 7, 8, 9, 11 }
-- the heaviest armour each class wears
local WEARS = { WARRIOR = 4, PALADIN = 4, HUNTER = 3, SHAMAN = 3, ROGUE = 2, DRUID = 2, PRIEST = 1, MAGE = 1, WARLOCK = 1 }
local ARMOUR_NAME = { "Cloth", "Leather", "Mail", "Plate" }
local SLOT_ORDER = { INVTYPE_HEAD = 1, INVTYPE_SHOULDER = 2, INVTYPE_CLOAK = 3, INVTYPE_CHEST = 4, INVTYPE_ROBE = 4, INVTYPE_WRIST = 5,
    INVTYPE_HAND = 6, INVTYPE_WAIST = 7, INVTYPE_LEGS = 8, INVTYPE_FEET = 9, INVTYPE_NECK = 10, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 12 }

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

local ui = {}
Codex.UI = ui
local current, search = nil, ""
local slotFilter = nil

local RAIL_W, TABS_H, TROW_H = 280, 38, 40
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
                add(("Ranks %d to %d"):format(lo, hi), tiers[i], { rank = { lo, hi }, icon = badge, span = names[lo] .. " to " .. names[hi] })
            end
        end
    end
    add("Other", other)
    -- no ranks here: not honour gear
    if not next(tiers) then return nil end
    return out
end

local function itemTip(owner, id, sources, go)
    -- follows the cursor, like the game's own item tooltips
    GameTooltip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT", 18, -12)
    FDJ.ItemTip(id)
    if sources and #sources > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Comes from", 1, 0.72, 0.3)
        for i = 1, math.min(8, #sources) do GameTooltip:AddLine(sources[i], 0.9, 0.9, 0.9) end
        if #sources > 8 then GameTooltip:AddLine(("and %d more"):format(#sources - 8), 0.6, 0.6, 0.65) end
    end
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
    return FDJ.Paint(C.muted, "You have") .. "   " .. table.concat(parts, "   ")
end
-- the money and currency part of a price; the items it costs get their own small frames
local function pricePart(e)
    if not e then return nil end
    local parts = {}
    local m = coins(e[4])
    if m then parts[#parts + 1] = m end
    for _, c in ipairs(e[5] or {}) do parts[#parts + 1] = currencyPart(c) end
    if #parts == 0 then return nil end
    return table.concat(parts, "   ")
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

-- Loot views share one navigation model, including the old raid overview preference.
function Loot.Mode(list, which)
    if not list or list.sets or list.vendors then return nil end
    local s = saved()
    if s.lootView == "list" or s.lootView == "icons" or s.lootView == "compact" then return s.lootView end
    if s.compact == false then return "list" end
    return list.raid and which == 0 and "icons" or "compact"
end

-- The client reports a token as a quest item. Use the slot it redeems for.
Loot.tokens = {}
do
    local families = {
        { "DRUID", "MAGE", "HUNTER" }, { "PRIEST", "PALADIN", "ROGUE" }, { "WARLOCK", "WARRIOR", "SHAMAN" },
    }
    for start, loc in pairs({ [279024] = "INVTYPE_CHEST", [279028] = "INVTYPE_SHOULDER", [279031] = "INVTYPE_HEAD",
        [279034] = "INVTYPE_HAND", [279037] = "INVTYPE_LEGS", [279040] = "INVTYPE_FEET" }) do
        for i, classes in ipairs(families) do
            Loot.tokens[start + i - 1] = { loc = loc, classes = classes }
        end
    end
end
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
    if Loot.tokens[id] then slot = slot and (slot .. " token") or "Tier token" end
    return slot, Loot.Kind(id, loc, kind, cid, family)
end

-- slot groups for the slot filter
local SLOT_FILTER = {
    { "head", "Head", { INVTYPE_HEAD = true } }, { "neck", "Neck", { INVTYPE_NECK = true } },
    { "shoulder", "Shoulder", { INVTYPE_SHOULDER = true } }, { "back", "Back", { INVTYPE_CLOAK = true } },
    { "chest", "Chest", { INVTYPE_CHEST = true, INVTYPE_ROBE = true } }, { "wrist", "Wrist", { INVTYPE_WRIST = true } },
    { "hands", "Hands", { INVTYPE_HAND = true } }, { "waist", "Waist", { INVTYPE_WAIST = true } },
    { "legs", "Legs", { INVTYPE_LEGS = true } }, { "feet", "Feet", { INVTYPE_FEET = true } },
    { "ring", "Ring", { INVTYPE_FINGER = true } }, { "trinket", "Trinket", { INVTYPE_TRINKET = true } },
    { "weapon", "Weapon", { INVTYPE_WEAPON = true, INVTYPE_2HWEAPON = true, INVTYPE_WEAPONMAINHAND = true } },
    { "offhand", "Off-hand", { INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true, INVTYPE_WEAPONOFFHAND = true } },
    { "ranged", "Ranged", { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true, INVTYPE_RELIC = true } },
}
local function slotFits(id)
    if not slotFilter then return true end
    local loc = Loot.Slot(id)
    for _, s in ipairs(SLOT_FILTER) do if s[1] == slotFilter then return s[3][loc] == true end end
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
    if #parts > 1 and z and not many then return ("Sold by %d vendors in %s"):format(#parts, z) end
    if #parts == 1 then return "Sold by " .. parts[1] end
    return ("Sold by %s and %d other%s"):format(parts[1], #parts - 1, #parts > 2 and "s" or "")
end

---------------------------------------------------------------- picking a list

local catKey = "dungeons"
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
    if catKey == "rep" then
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
    return (current and current.key or catKey) .. "|" .. tostring(ui.which or 0) .. "|" ..
        (Loot.Mode(current, ui.which) or "") .. (ui.wishOnly and "|wish" or "")
end
local function rememberScroll()
    if ui.table and ui.table.scroll.GetVerticalScroll then scrolls[viewKey()] = ui.table.scroll:GetVerticalScroll() end
end
local flashID, flashUntil
local function scrollTop()
    flashID, flashUntil = nil, nil
    if ui.table then ui.table.scroll:To(0) end
    ui.restore = true
end
local function pick(list)
    if not list then return end
    rememberScroll()
    current = list
    local s = store()
    s.last = s.last or {}
    s.last[catKey] = list.key
    scrollTop()
    Codex.Refresh()
end
local function openCategory(key)
    ui.back = nil
    catKey = key
    store().cat = key
    slotFilter = nil
    if key == "wish" then
        current = nil
        scrollTop()
        Codex.Refresh()
        return
    end
    local lists = visibleLists(catOf(key))
    local want = store().last and store().last[key]
    local chosenList
    for _, l in ipairs(lists) do if l.key == want then chosenList = l end end
    if key == "dungeons" and not chosenList then chosenList = dungeonForMe(lists) end
    current = chosenList or lists[1]
    scrollTop()
    Codex.Refresh()
end
Codex.OpenCategory = openCategory
local function step(by)
    local lists = visibleLists(catOf(catKey))
    for i, l in ipairs(lists) do
        if l == current then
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
    ["Bloodsoul Embrace"] = "Leatherworking", ["Blood Tiger Harness"] = "Leatherworking", ["Primal Batskin"] = "Leatherworking",
    ["Bloodvine Garb"] = "Tailoring", ["The Darksoul"] = "Blacksmithing",
}
local craftedItem
local sourceIndex
-- every place an item comes from: { what, where, chance, list, section }
local function buildSources()
    if sourceIndex then return sourceIndex end
    craftedItem = {}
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
                            add(id, { what = sec.trash and "Trash" or sec.title or list.name, where = where, chance = sec.odds and sec.odds[id],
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
                local what = q[1] == "q" and ("Quest: " .. q[2]) or q[1] == "v" and ("Sold by " .. q[2]) or q[1] == "o" and ("Found in " .. q[2]) or ("Dropped by " .. q[2])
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
    local source = { what = "Token from " .. at[1], rank = 1, kind = "Raid sets" }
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
-- the place a source is in, for grouping a set's pieces
local function placeOf(s)
    if not s then return nil end
    if s.rank <= 2 then return s.where end
    if s.rank == 5 then return "Crafted, " .. s.where end
    if s.kind == "Quest rewards" then return "Quests" end
    if s.rank == 3 then return s.what end
    if s.kind == "World drops" then return s.where or "World drops" end
    return s.what
end
-- where a set's pieces come from: { place = count }, places most first
local function setPlaces(sec)
    local places, order = {}, {}
    for _, id in ipairs(sec.items or {}) do
        local w = placeOf(sourcesOf(id)[1])
        if w then
            if not places[w] then places[w] = 0 order[#order + 1] = w end
            places[w] = places[w] + 1
        end
    end
    table.sort(order, function(a, b) return places[a] > places[b] end)
    return places, order
end
-- the line under an item: who drops it (in the normal colour), then where and the chance;
-- the place is left out when the heading already says it
local function sourceText(id, sec, samePlace)
    local list = sourcesOf(id)
    local shown, extra = nil, 0
    for _, s in ipairs(list) do
        if not (sec and s.sec == sec) then
            if not shown then shown = s else extra = extra + 1 end
        end
    end
    if not shown then return nil, list end
    local text = FDJ.Paint(C.text, shown.what)
    if shown.where and shown.where ~= samePlace and not (shown.rank == 5) then text = text .. FDJ.Paint(C.muted, "  ·  " .. shown.where) end
    if shown.rank == 5 and shown.where then text = text .. FDJ.Paint(C.muted, "  ·  " .. shown.where) end
    if shown.chance then text = text .. "  " .. FDJ.Paint(C.accent, FDJ.DropPercent(shown.chance) .. "%") end
    if extra > 0 then text = text .. FDJ.Paint(C.dim, ("   +%d more"):format(extra)) end
    return text, list
end
Codex.SourceText = sourceText
function Codex.ForgetIndex() index = nil sourceIndex = nil end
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
    if search == "" or not (ui.page and ui.page:IsVisible()) then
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
        b.bg = Kit.Fill(b, C.white, 0, "BACKGROUND", 1)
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
        b.line:SetPoint("BOTTOMLEFT", 4, 0)
        b.line:SetPoint("BOTTOMRIGHT", -4, 0)
        function b:Paint()
            local on = catKey == self.key and search == ""
            if self.key == "wish" then
                local n = 0
                for _ in pairs(FDJ.char and FDJ.char.wishes or {}) do n = n + 1 end
                self.label:SetText(n > 0 and ("Wishlist " .. FDJ.Paint(C.amber, n)) or "Wishlist")
                if not self.iconOnly then self:SetWidth(tabWidth(self, bar.compact)) end
            end
            self.bg:SetColorTexture(1, 1, 1, on and 0.06 or (self.hot and ui.hover or 0))
            self.line:SetColorTexture(RGB(C.accent))
            self.line:SetShown(on)
            self.label:SetTone(on and C.white or (self.hot and C.text or C.muted))
            self.icon:SetAlpha((on or self.hot) and 1 or 0.55)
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
            if search ~= "" then bar.box:SetText("") search = "" end
            openCategory(self.key)
        end)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 2, 0) else b:SetPoint("LEFT", 0, 0) end
        prev = b
        bar.buttons[#bar.buttons + 1] = b
    end
    Kit.Line(bar, "BOTTOM", C.borderDim, 0.9)
    bar.box = Kit.Input(bar, 190, 26, "Search loot or bosses", function()
        FDJ.Debounce("codex-search", 0.25, function()
            local t = (bar.box:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
            t = #t >= 2 and t or ""
            if t == search then return end
            ui.back = nil
            if t ~= "" and search == "" then slotFilter = nil end
            search = t
            scrollTop()
            Codex.Refresh()
        end)
    end, nil, "fc:icon-search")
    bar.box:SetPoint("RIGHT", 0, 0)
    bar.box:HookScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    -- a narrow window: the search box gives way first, then the tabs lose their pictures
    function bar:Fit()
        local w = self:GetWidth() or 0
        if w <= 0 then return end
        local function total(compact)
            local n = 0
            for _, b in ipairs(self.buttons) do n = n + tabWidth(b, compact) + 2 end
            return n
        end
        local compact = w - total(false) - 12 < 130
        if compact ~= self.compact then
            self.compact = compact
            for _, b in ipairs(self.buttons) do
                b.icon:SetShown(not compact)
                b.label:ClearAllPoints()
                if compact then b.label:SetPoint("LEFT", 10, 0) else b.label:SetPoint("LEFT", b.icon, "RIGHT", 7, 0) end
            end
        end
        for _, b in ipairs(self.buttons) do b:SetWidth(tabWidth(b, compact)) end
        local boxWidth = math.max(130, math.min(190, w - total(compact) - 12))
        self.box:SetWidth(boxWidth)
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

-- the wishlist star: the client's own, where it has one
local STAR_ATLAS = "PetJournal-FavoritesIcon"
local function starAtlas()
    if ui.star == nil then
        local ok, info = pcall(function() return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(STAR_ATLAS) end)
        ui.star = ok and info and true or false
    end
    return ui.star
end
local function setStar(tex, size)
    if starAtlas() and tex.SetAtlas then
        tex:SetAtlas(STAR_ATLAS)
        tex:SetSize(size + 2, size + 2)
        tex.atlas = true
    else
        tex:SetTexture(FDJ.Glyph("mark-star"), nil, nil, "TRILINEAR")
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetSize(size, size)
        tex.atlas = nil
    end
end
-- a count of wishes, for a line of text
local function wishText(n)
    if starAtlas() then return ("|A:%s:12:12|a %s"):format(STAR_ATLAS, FDJ.Paint(C.amber, n)) end
    return FDJ.Paint(C.amber, "|T" .. FDJ.Glyph("mark-star") .. ":12:12|t " .. n)
end

---------------------------------------------------------------- the banner: what you're looking at, and the picker

local BANNER_H = 44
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
function Loot.RaidPicker(anchor, lists)
    if not fly.raids then
        fly.raids = Kit.Pool(function()
            local c = FDJ.NewFrame("Button", nil, fly)
            c.art = c:CreateTexture(nil, "BACKGROUND", nil, 0)
            c.art:SetAllPoints()
            c.shade = Kit.Gradient(c, "HORIZONTAL", C.content, 1, 0.18, "BACKGROUND", 1)
            c.shade:SetAllPoints()
            c.hot = Kit.Fill(c, C.white, 0, "BACKGROUND", 2)
            c.bar = Kit.Line(c, "LEFT", C.accent, 1, 0, 3)
            c.name = Kit.Text(c, 15, C.white)
            c.name:SetPoint("LEFT", 15, 9)
            c.note = Kit.Text(c, "tiny", C.text)
            c.note:SetPoint("LEFT", 15, -10)
            c:SetScript("OnClick", function(self) fly:Hide() pick(self.list) end)
            c:SetScript("OnEnter", function(self) Kit.Paint(self.hot, C.white, 0.08) end)
            c:SetScript("OnLeave", function(self) Kit.Paint(self.hot, C.white, 0) end)
            return c
        end)
    end
    local w, height = 308, 58
    for _, list in ipairs(lists) do
        local c = fly.raids:Get()
        c.list = list
        c.name:SetText(list.name)
        c.note:SetText(Loot.RaidSummary(list.encounter))
        w = math.max(w, math.ceil(c.name:GetStringWidth() or 0) + 56, math.ceil(c.note:GetStringWidth() or 0) + 56)
        c.bar:SetShown(list == current)
        Kit.Paint(c.hot, C.white, 0)
    end
    local y = 7
    for _, c in ipairs(fly.raids.used) do
        c:SetSize(w, height)
        c:SetPoint("TOPLEFT", 6, -y)
        if Loot.Art(c.art, c.list.encounter, w, height) then c.art:SetAlpha(0.85) end
        y = y + height + 3
    end
    fly:SetSize(w + 12, y + 3)
    fly:SetScale(anchor:GetEffectiveScale() / UIParent:GetEffectiveScale())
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
        if target.wish then
            openCategory("wish")
        else
            ui.tabs.box:SetText(target.text)
            search = target.query
        end
        flashID, flashUntil = nil, nil
        slotFilter = target.slot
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
    b.title = Kit.Text(b.pick, "large", C.white)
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
        Kit.EdgeColor(self, hot and C.accent or C.border, many and (hot and 0.9 or 1) or 0)
        self.box.bg:SetColorTexture(RGB(open and C.accent or C.field, open and 0.30 or 1))
        Kit.Paint(self.box.rule, hot and C.accent or C.border, hot and 0.9 or 1)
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
    b.sub = Kit.Text(b, "small", C.muted)
    b.sub:SetPoint("LEFT", b.pick, "RIGHT", 12, 0)
    b.sub:SetPoint("RIGHT", b, "RIGHT", -12, 0)
    b.sub:SetWordWrap(false)
    -- your standing with the list's faction, on the right
    b.rep = CreateFrame("Frame", nil, b)
    b.rep:SetSize(200, 22)
    b.rep:SetPoint("RIGHT", -12, 0)
    b.rep.text = Kit.Text(b.rep, "small", C.white)
    b.rep.text:SetPoint("TOPLEFT", 0, 0)
    b.rep.num = Kit.Text(b.rep, "tiny", C.muted, "RIGHT")
    b.rep.num:SetPoint("TOPRIGHT", 0, -2)
    b.rep.track = b.rep:CreateTexture(nil, "BACKGROUND", nil, 3)
    b.rep.track:SetHeight(4)
    b.rep.track:SetPoint("BOTTOMLEFT", 0, 0)
    b.rep.track:SetPoint("BOTTOMRIGHT", 0, 0)
    b.rep.track:SetColorTexture(1, 1, 1, 0.10)
    b.rep.fill = b.rep:CreateTexture(nil, "ARTWORK")
    b.rep.fill:SetHeight(4)
    b.rep.fill:SetPoint("BOTTOMLEFT", 0, 0)
    b.rep:Hide()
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

-- the name (and chevron when there's a choice), then the line about it
local function placeTitle(b, text, left, many, hasRep)
    b.title:SetText(text or "")
    local all = b:GetWidth() or 0
    if all <= 0 then all = 600 end
    local views = ui.table.view:IsShown() and ui.table.view:GetWidth() or 0
    local room = math.max(80, all - left - (views > 0 and views + 75 or 420))
    b.title:SetWidth(0)
    local w = math.min(math.ceil(b.title:GetStringWidth() or 0) + 2, room)
    b.title:SetWidth(w)
    b.pick.many = many
    b.chev:SetShown(many)
    -- a lone name sits where the text of a dropdown would
    b.title:ClearAllPoints()
    b.title:SetPoint("LEFT", many and 10 or 0, 0)
    b.pick:SetWidth(many and (w + 10 + 10 + 27) or w)
    b.pick:ClearAllPoints()
    b.pick:SetPoint("LEFT", left, 0)
    b.pick:Paint()
    -- the line about it runs to the standing, or to the edge; it goes when there's no room for it
    local right = hasRep and 228 or (views > 0 and (views + 28) or 12)
    b.sub:SetPoint("RIGHT", b, "RIGHT", -right, 0)
    local space = all - left - b.pick:GetWidth() - 12 - right
    b.sub:SetShown(space >= 60 and (views == 0 or space >= (b.sub:GetStringWidth() or 0)))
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
        b.badge:SetTexture((list and listIcon(list)) or catIcon(list and catKey or (search ~= "" and "dungeons" or "wish")))
        Addon.UIKit.Crop(b.badge)
    end
    local on = not art and not face
    b.badge:SetShown(on)
    b.badgeEdge:SetShown(on)
end

local function paintBanner(list)
    local b = ui.banner
    b.back:SetShown(list and ui.back ~= nil or false)
    if b.back:IsShown() then b.back:SetLabel(ui.back.wish and "Wishlist" or "Results") end
    if not list then
        placeTitle(b, search ~= "" and "Search" or "Wishlist", 46, false)
        b.sub:SetText(search ~= "" and "Items, bosses and instances" or "Saved items by source")
        b.art:Hide()
        paintBadge(b, nil, false)
        b.rep:Hide()
        return nil
    end
    local sub
    if list.dungeon then
        local d = list.dungeon
        sub = FDJ.Paint(levelTone(list.range), ("Levels %d to %d"):format(list.range[1], list.range[2])) .. (d.zone and ("   ·   " .. d.zone) or "")
    elseif list.vendors then
        sub = vendorLine(list)
    elseif list.sets then
        local n = #sectionsOf(list)
        local _, me = UnitClass("player")
        local cls = me and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[me] or "your class"
        sub = allClasses and ("%d sets for every class"):format(n) or (n == 1 and ("1 set for %s"):format(cls) or ("%d sets for %s"):format(n, cls))
    elseif list.raid then
        local d = list.encounter
        if d and d.bosses then
            sub = Loot.RaidSummary(d)
        else
            sub = list.zone or "Raid"
        end
    elseif list.world then
        sub = "Dragons and demons out in the world"
    end
    b.sub:SetText(sub or "")
    local d = list.dungeon or list.encounter
    local art = Loot.Art(b.art, d, b:GetWidth(), b:GetHeight())
    if art then b.art:SetAlpha(0.78) else b.art:Hide() end
    paintBadge(b, list, art and true or false)
    local many = #visibleLists(catOf(catKey)) > 1
    local st = list.vendors and standingOf(list) or nil
    if ui.back then b.badge:Hide() b.badgeEdge:Hide() b.face:Hide() end
    placeTitle(b, list.name, ui.back and 120 or (art and (many and 8 or 12) or 46), many, st ~= nil)
    b.rep:SetShown(st ~= nil)
    if st then
        local tone = STANDING_TONE[st.level] or C.text
        local frac = (st.max and st.max > 0) and math.min(1, math.max(0, (st.value or 0) / st.max)) or 1
        b.rep.fill:SetWidth(math.max(2, 200 * frac))
        b.rep.fill:SetColorTexture(tone[1], tone[2], tone[3], 1)
        b.rep.text:SetText(standingLabel(st.level))
        b.rep.text:SetTone(tone)
        b.rep.num:SetText((st.max and st.max > 0) and ("%s / %s"):format(num(st.value or 0), num(st.max)) or "")
    end
    return st
end

---------------------------------------------------------------- the picker: which dungeon, faction or vendor

local BANDS = { { 1, 30, "Levels 10 to 30" }, { 31, 50, "Levels 31 to 50" }, { 51, 99, "Levels 51 to 60" } }
-- the lists as columns: dungeons by level band, anything else in columns of 12
local function pickerColumns()
    local lists = visibleLists(catOf(catKey))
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
    fly.cells:Reset()
    fly.heads:Reset()
    fly.tints:Reset()
    fly.lines:Reset()
    if fly.raids then fly.raids:Reset() end
    if current and current.raid and current.encounter and FDJ.Journal and FDJ.Journal.PaintWideArt then
        local lists = visibleLists(catOf(catKey))
        local ready = #lists <= 6
        for _, l in ipairs(lists) do if not l.encounter then ready = false end end
        if ready then Loot.RaidPicker(anchor, lists) return end
    end
    local cols = pickerColumns()
    local dungeons = catKey == "dungeons"
    local cellH = dungeons and 27 or 28
    local function width(fs) return (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0 end
    -- fill every cell first, then size the columns to the longest name and range so nothing is cut
    local widest, widestRight, built = 0, 0, {}
    for ci, col in ipairs(cols) do
        built[ci] = {}
        for _, l in ipairs(col.lists) do
            local c = fly.cells:Get()
            c.list = l
            c.on = l == current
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
    fly:SetScale(anchor:GetEffectiveScale() / UIParent:GetEffectiveScale())
    fly:ClearAllPoints()
    -- its top edge sits on the dropdown's bottom edge
    fly:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, 1)
    fly:Show()
end
function Codex.CloseFlyout() if fly then fly:Hide() end end

---------------------------------------------------------------- the rail: sections of the list

local function chooseSection(index)
    if not current then return end
    rememberScroll()
    local sec = (current.sets or current.encounter) and sectionsOf(current)[index]
    saved().sec[current.key] = sec and sec.title or index
    scrollTop()
    Codex.Refresh()
end

local function makeRailButton(parent)
    local b = FDJ.NewFrame("Button", nil, parent)
    b:SetHeight(30)
    b.bg = Kit.Fill(b, C.accent, 0, "BACKGROUND", 1)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetWidth(3)
    b.bar:SetPoint("TOPLEFT", 0, 0)
    b.bar:SetPoint("BOTTOMLEFT", 0, 0)
    b.bar:SetColorTexture(RGB(C.accent))
    b.face = Kit.Portrait(b, 24)
    b.face:SetPoint("LEFT", 10, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(22, 22)
    b.icon:SetPoint("LEFT", 11, 0)
    -- a standing: a pip in a ring, the size of the other pictures
    b.ring = b:CreateTexture(nil, "BORDER")
    b.ring:SetSize(22, 22)
    b.ring:SetPoint("LEFT", 11, 0)
    b.ring:SetTexture(FDJ.Glyph("ui-dot"))
    b.ring:SetVertexColor(RGB(C.border))
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetSize(12, 12)
    b.dot:SetPoint("LEFT", 16, 0)
    b.dot:SetTexture(FDJ.Glyph("ui-dot"))
    -- a line under the first row, which is all of them
    b.under = b:CreateTexture(nil, "ARTWORK")
    Addon.UIKit.PixelLine(b.under)
    b.under:SetPoint("BOTTOMLEFT", 10, -4)
    b.under:SetPoint("BOTTOMRIGHT", -10, -4)
    Kit.Paint(b.under, C.borderDim, 0.9)
    b.label = Kit.Text(b, 13, C.text)
    b.label:SetPoint("LEFT", 44, 0)
    b.label:SetWordWrap(false)
    b.star = Kit.Text(b, "tiny", C.amber, "RIGHT")
    b.star:SetPoint("RIGHT", -10, 0)
    b.label:SetPoint("RIGHT", b.star, "LEFT", -6, 0)
    b:SetScript("OnEnter", function(self)
        if not self.on then self.bg:SetColorTexture(1, 1, 1, ui.hover) end
        if self.label:IsTruncated() then Kit.Tip(self, self.label:GetText()) end
    end)
    b:SetScript("OnLeave", function(self)
        if not self.on then self.bg:SetColorTexture(1, 1, 1, 0) end
        Kit.HideTip()
    end)
    b:SetScript("OnClick", function(self) chooseSection(self.index) end)
    b:EnableMouseWheel(false)
    return b
end

-- a section in the rail: a boss face, a class, a standing or the first item's icon
local function paintRailButton(b, sec, index, on, allLabel, list, st)
    b.index = index
    b.on = on
    b.bg:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], on and ui.chosen or 0)
    b.bar:SetShown(on)
    if on then b.label:SetTone(C.white) else b.label:SetTone({ C.text[1] * 0.84, C.text[2] * 0.84, C.text[3] * 0.86 }) end
    b.face:Hide()
    b.icon:Hide()
    b.dot:Hide()
    b.ring:Hide()
    b.under:SetShown(sec == nil)
    b.face:SetAlpha(1)
    Addon.UIKit.Crop(b.icon)
    b.icon:SetSize(22, 22)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("LEFT", 11, 0)
    local items
    if not sec then
        b.label:SetText(allLabel)
        -- the raid's own picture, else its (or the dungeon's) last boss with a face, else the category's
        local raid = list and list.raid and raidIcon(list)
        local face = not raid and list and lastFace(list)
        if face then
            b.face:SetCreature(face)
            b.face:SetAlpha(1)
            b.face:Show()
        else
            b.icon:SetTexture(raid or catIcon(catKey))
            if raid then b.icon:SetTexCoord(0, 1, 0, 1) end
            b.icon:Show()
        end
    elseif sec.boss and sec.icon and not sec.face then
        b.label:SetText(Codex.SecTitle(sec))
        b.icon:SetTexture(sec.icon)
        b.icon:SetTexCoord(0, 1, 0, 1)
        b.icon:SetSize(24, 24)
        b.icon:ClearAllPoints()
        b.icon:SetPoint("LEFT", 11, 0)
        b.icon:Show()
        items = sec.items
    elseif sec.face or sec.trash or sec.boss then
        b.label:SetText(Codex.SecTitle(sec))
        b.face:SetCreature(sec.face, sec.trash and 132597 or nil)
        b.face:Show()
        items = sec.items
    elseif sec.set then
        b.label:SetText(sec.title)
        local cls
        if sec.group and sec.group[4] == "tier" then
            local info = readSet(sec.set)
            cls = info.classes and #info.classes == 1 and info.classes[1]
        end
        if cls and setClassTexture(b.icon, cls) then
            b.label:SetTone(classColour(cls))
        else
            Addon.UIKit.Crop(b.icon)
            b.icon:SetTexture(setIcon(sec) or 134400)
            -- coloured by the quality most of its pieces have (the higher one on a tie)
            local count, best = {}, nil
            for _, id in ipairs(sec.items or {}) do
                local q = select(3, C_Item.GetItemInfo(id)) or (Codex.Quality and Codex.Quality[id])
                if q then
                    count[q] = (count[q] or 0) + 1
                    if not best or count[q] > count[best] or (count[q] == count[best] and q > best) then best = q end
                end
            end
            local qc = best and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[best]
            if qc then b.label:SetTone({ qc.r, qc.g, qc.b }) end
        end
        b.icon:SetSize(22, 22)
        b.icon:ClearAllPoints()
        b.icon:SetPoint("LEFT", 11, 0)
        b.icon:Show()
        items = sec.items
    elseif sec.level or sec.standing then
        -- a standing you haven't reached yet is dimmed
        local locked = sec.level and st and st.level < sec.level
        local tone = sec.level and (STANDING_TONE[sec.level] or C.text) or C.muted
        b.label:SetText(sec.title)
        if locked and not on then b.label:SetTone(C.muted) end
        b.dot:SetVertexColor(tone[1], tone[2], tone[3], locked and 0.4 or 1)
        b.dot:Show()
        b.ring:Show()
        items = sec.items
    else
        b.label:SetText(sec.title or allLabel)
        if sec.rank and not on then
            -- the ranks you hold are lit, the ones still ahead dimmed, when the game says your rank
            local mine = Codex.MyRank()
            if mine and mine < sec.rank[1] then b.label:SetTone(C.muted)
            elseif mine and mine <= sec.rank[2] then b.label:SetTone(C.good) end
        end
        b.icon:SetTexture(sec.icon or (sec.items[1] and (C_Item.GetItemIconByID(sec.items[1]) or select(5, instant(sec.items[1])))) or 134400)
        b.icon:Show()
        items = sec.items
    end
    local w = items and wishedIn(items) or 0
    local loot = list.raid or list.dungeon or list.world
    b.label:SetWordWrap(loot and true or false)
    b.star:SetWidth(0)
    b.star:SetTone(on and C.white or C.muted)
    b.star:SetText(w > 0 and wishText(w) or (loot and items and #items > 0 and tostring(#items) or ""))
    b.star:SetWidth(math.ceil(b.star:GetStringWidth() or 0) + 1)
end

---------------------------------------------------------------- the table

local function makeCostItem(row)
    local b = CreateFrame("Button", nil, row)
    b:SetHeight(16)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(14, 14)
    b.icon:SetPoint("LEFT")
    Addon.UIKit.Crop(b.icon)
    b.count = Kit.Text(b, "small", C.white)
    b.count:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
    b:SetScript("OnEnter", function(self)
        row:Hover(true)
        if self.itemID then itemTip(self, self.itemID) end
    end)
    b:SetScript("OnLeave", function() row:Hover(false) Kit.HideTip() end)
    return b
end

-- columns, right to left from the edge: { key, width, label, sort starts high }
-- the item's slot and type sit under its name, so the name keeps its room
local COLUMNS = {
    drops = { { "value", 150, "Chance", true } },
    vendor = { { "need", 90, "Needs" }, { "value", 190, "Price" } },
    set = {},
    found = { { "from", 220, "From" }, { "value", 170, "Chance or price" } },
}

local CHANCE_W = 72
local function makeRow(parent)
    local row = Kit.Row(parent, TROW_H)
    row.rule:SetAlpha(0)
    row.zebra = Kit.Fill(row, C.white, 0, "BACKGROUND", 0)
    row.flash = Kit.Fill(row, C.accent, 0, "BACKGROUND", 1)
    -- the star: click to add to your wishlist
    row.starBtn = FDJ.NewFrame("Button", nil, row)
    row.starBtn:SetSize(22, 22)
    row.starBtn:SetPoint("LEFT", 6, 0)
    row.starBtn.tex = row.starBtn:CreateTexture(nil, "ARTWORK")
    row.starBtn.tex:SetPoint("CENTER")
    setStar(row.starBtn.tex, 14)
    row.starBtn:SetScript("OnClick", function()
        if row.itemID and FDJ.Runs and FDJ.Runs.ToggleWish then FDJ.Runs.ToggleWish(row.itemID) end
    end)
    row.starBtn:SetScript("OnEnter", function() row:Hover(true) row:PaintStar(true) end)
    row.starBtn:SetScript("OnLeave", function() row:Hover(false) row:PaintStar(false) end)
    -- the star shows on a wish, or while the row is under the mouse
    function row:PaintStar(hot)
        local wished = self.itemID and FDJ.Runs and FDJ.Runs.IsWished and FDJ.Runs.IsWished(self.itemID)
        local tex = self.starBtn.tex
        tex:SetShown((wished or hot or self.hot) and true or false)
        if tex.atlas then
            -- the client's star is gold already: grey it until it's a wish
            tex:SetDesaturated(not wished)
            if wished then tex:SetVertexColor(1, 1, 1) else tex:SetVertexColor(RGB(hot and C.white or C.muted)) end
            tex:SetAlpha((wished or hot) and 1 or 0.7)
        else
            tex:SetVertexColor(RGB(wished and C.amber or (hot and C.white or C.muted)))
            tex:SetAlpha(1)
        end
    end
    local baseHover = row.Hover
    function row:Hover(on)
        baseHover(self, on)
        self.hl:SetColorTexture(1, 1, 1, on and ui.hover or 0)
        self.hot = on
        self:PaintStar(false)
    end
    row.icon = Kit.ItemIcon(row, 30)
    row.icon:SetPoint("LEFT", 32, 0)
    row.icon:EnableMouse(false)
    row.name = Kit.Text(row, 12, C.text)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -1)
    row.name:SetWordWrap(false)
    row.sub = Kit.Text(row, "tiny", C.muted)
    row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 10, 1)
    row.sub:SetWordWrap(false)
    row.tick = row.icon:CreateTexture(nil, "OVERLAY", nil, 5)
    row.tick:SetSize(12, 12)
    row.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    row.up = Kit.Text(row, "tiny", C.good)
    row.wait = row:CreateTexture(nil, "ARTWORK")
    row.wait:SetSize(120, 8)
    row.wait:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -4)
    Kit.Paint(row.wait, C.field, 1)
    row.slot = Kit.Text(row, "small", C.text)
    row.slot:SetWordWrap(false)
    row.kind = Kit.Text(row, "small", C.muted)
    row.kind:SetWordWrap(false)
    row.level = Kit.Text(row, "small", C.text)
    row.need = Kit.Text(row, "small", C.text)
    row.need:SetWordWrap(false)
    -- only there when what it needs is cut short
    row.needHit = CreateFrame("Frame", nil, row)
    row.needHit:SetPoint("TOPLEFT", row.need, "TOPLEFT", 0, 8)
    row.needHit:SetPoint("BOTTOMRIGHT", row.need, "BOTTOMRIGHT", 0, -8)
    row.needHit:EnableMouse(true)
    if row.needHit.SetMouseClickEnabled then row.needHit:SetMouseClickEnabled(false) end
    row.needHit:SetScript("OnEnter", function(self)
        row:Hover(true)
        local text = row.need:GetText()
        if text and text ~= "" then Kit.Tip(self, text) end
    end)
    row.needHit:SetScript("OnLeave", function() row:Hover(false) Kit.HideTip() end)
    row.needHit:Hide()
    row.from = FDJ.NewFrame("Button", nil, row)
    row.from:SetHeight(TROW_H)
    row.from.text = Kit.Text(row.from, "small", C.muted)
    row.from.text:SetAllPoints()
    row.from.text:SetWordWrap(true)
    row.from:SetScript("OnEnter", function(self)
        row:Hover(true)
        self.text:SetTone(C.white)
        if self.text:IsTruncated() then Kit.Tip(self, self.text:GetText()) end
    end)
    row.from:SetScript("OnLeave", function(self) row:Hover(false) self.text:SetTone(C.muted) Kit.HideTip() end)
    row.from:SetScript("OnClick", function() if row.hit then Codex.GoTo(row.hit) end end)
    row.value = Kit.Text(row, "small", C.white, "RIGHT")
    row.value:SetWordWrap(false)
    row.chanceBack = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    row.chanceBack:SetHeight(3)
    row.chanceBack:SetWidth(CHANCE_W)
    row.chanceBack:SetColorTexture(1, 1, 1, 0.08)
    row.chance = row:CreateTexture(nil, "ARTWORK")
    row.chance:SetHeight(3)
    row.costs = {}
    row:SetScript("OnEnter", function(self)
        self:Hover(true)
        if not self.itemID then return end
        local lines, go = nil, nil
        if self.srcList then
            lines = {}
            for _, s in ipairs(Codex.SourcesOf(self.itemID)) do
                lines[#lines + 1] = Codex.SourceLine(s)
                if not go and s.list then go = s end
            end
        end
        self.goTo = go
        itemTip(self.icon, self.itemID, lines, go)
    end)
    row:SetScript("OnLeave", function(self) self:Hover(false) Kit.HideTip() end)
    row:SetScript("OnClick", function(self, button)
        if not self.itemID then return end
        if button == "RightButton" then
            if IsControlKeyDown() then FDJ.PreviewItem(self.itemID) return end
            if FDJ.Runs and FDJ.Runs.ToggleWish then FDJ.Runs.ToggleWish(self.itemID) end
            return
        end
        local _, link = C_Item.GetItemInfo(self.itemID)
        if link and IsModifiedClick() then HandleModifiedItemClick(link) return end
        if row.hit and row.from:IsShown() and not IsModifiedClick() then Codex.GoTo(row.hit) return end
        -- a set piece: go to where it drops
        local go = self.goTo
        if go and not IsModifiedClick() then
            Codex.GoTo({ list = go.list, cat = go.cat, si = go.si, sec = go.sec, id = self.itemID })
        end
    end)
    return row
end

local CELLS = { "slot", "kind", "level", "need", "from", "value" }
-- lays the columns out from the right edge; the name gets what's left
local function placeColumns(row, cols, width)
    row:SetWidth(width)
    local x = -12
    local used = {}
    for i = #cols, 1, -1 do
        local c = cols[i]
        used[c[1]] = { x = x, w = c[2] }
        x = x - c[2] - 16
    end
    for _, key in ipairs(CELLS) do
        local cell, u = row[key], used[key]
        cell:ClearAllPoints()
        if u then
            cell:SetPoint("RIGHT", row, "RIGHT", u.x, 0)
            cell:SetWidth(u.w)
            cell:Show()
        else
            cell:Hide()
        end
    end
    return used, math.max(80, width + x + 12 - 32 - 30 - 10 - 16)
end

-- A comparison list gets extra columns only where there is room for them.
-- In smaller windows the same details move under the name.
function Loot.Columns(width, view, odds)
    local cols = {}
    if view == "list" then
        local chance = odds > 0 and (width >= 790 and 138 or 62) or 0
        local room = width - chance
        if room >= 610 then
            cols[#cols + 1] = { "slot", 90, "Slot" }
            cols[#cols + 1] = { "kind", math.min(186, math.floor(room * 0.22)), "Type" }
        end
        if room >= 420 then cols[#cols + 1] = { "level", 68, "Item lvl", true } end
        if chance > 0 then cols[#cols + 1] = { "value", chance, "Chance", true } end
    end
    return cols
end

-- All three views use the same item actions. Compact presents the metadata
-- below the name, leaving the first line free for long names in either column.
function Loot.Row(r, ctx, used, nameRoom, slot, kind, ilvl, up, odds)
    local compact = ctx.view == "compact"
    local inline = used.slot ~= nil
    local size = compact and 31 or 24
    local offset = compact and 6 or 32
    r.icon:SetSize(size, size)
    r.icon:SetPoint("LEFT", offset, 0)
    r.starBtn:ClearAllPoints()
    if compact then r.starBtn:SetPoint("RIGHT", -2, 0) else r.starBtn:SetPoint("LEFT", 5, 0) end
    r.name:SetWordWrap(true)
    r.sub:SetWordWrap(true)
    r.rule:SetAlpha(compact and 0.5 or 0)
    r.wait:ClearAllPoints()
    r.wait:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
    r.up:SetShown(up ~= nil)
    r.up:SetText(up and ("+" .. up) or "")
    r.up:ClearAllPoints()
    r.tick:ClearAllPoints()
    r.tick:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 2, -2)
    r.tick:SetShown(r.owned and true or false)
    local labelW = compact and ctx.width - offset - size - 10 - 26 or nameRoom + 6
    local nameW = math.max(40, labelW)
    local subW = nameW
    if used.level then
        r.level:SetText(ilvl or "")
        r.up:SetPoint("LEFT", r.level, "LEFT", 30, 0)
    elseif up then
        subW = subW - math.ceil(r.up:GetStringWidth() or 0) - 10
    end
    local oddsRight = subW
    if compact and odds then
        r.value:SetText(FDJ.DropPercent(odds) .. "%")
        r.value:SetWidth(56)
        r.value:ClearAllPoints()
        r.value:Show()
        subW = subW - math.ceil(r.value:GetStringWidth() or 0) - 10
    end
    local details = slot and kind and (slot .. FDJ.Paint(C.dim, "  ·  ") .. kind) or slot or kind or ""
    r.name:SetWidth(nameW)
    r.name:ClearAllPoints()
    r.sub:SetWidth(math.max(40, subW))
    r.sub:ClearAllPoints()
    r.sub:SetText("")
    local height = math.max(13, math.ceil(r.name:GetStringHeight() or 0))
    if inline then
        r.slot:SetWordWrap(true)
        r.slot:SetText(slot or "")
        r.kind:SetWordWrap(true)
        r.kind:SetText(kind or "")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
        height = math.max(height, math.ceil(r.kind:GetStringHeight() or 0), math.ceil(r.slot:GetStringHeight() or 0))
    elseif details ~= "" or (not used.level and up) or (compact and odds) then
        r.sub:SetText(details)
        local total = height + 2 + math.max(11, math.ceil(r.sub:GetStringHeight() or 0))
        r.name:SetPoint("TOPLEFT", r.icon, "RIGHT", 10, math.floor(total / 2))
        r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
        if not used.level then
            r.up:SetPoint("BOTTOMRIGHT", r.name, "TOPRIGHT", 0, -total)
        end
        if compact and odds then
            r.value:SetPoint("BOTTOMRIGHT", r.name, "TOPLEFT", oddsRight, -total)
        end
        height = total
    else
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 10, 0)
    end
    r:SetHeight(math.max(compact and 40 or 32, height + 8))
    r.loot = true
end
-- Restore the shared row when it goes back to a vendor, set or search.
function Loot.Restore(r)
    r.loot = nil
    r:SetHeight(TROW_H)
    r.starBtn:ClearAllPoints()
    r.starBtn:SetPoint("LEFT", 6, 0)
    r.icon:SetSize(30, 30)
    r.icon:SetPoint("LEFT", 32, 0)
    r.name:ClearAllPoints()
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -1)
    r.name:SetWordWrap(false)
    r.sub:ClearAllPoints()
    r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, 1)
    r.sub:SetWordWrap(false)
    r.wait:ClearAllPoints()
    r.wait:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -4)
    r.rule:SetAlpha(0)
end

-- The row, gallery and pinned item already have these values for their labels.
-- Avoid a second item lookup just to draw the icon.
function Loot.Icon(b, id, tex, quality)
    b.itemID = id
    b.icon:SetTexture(tex or C_Item.GetItemIconByID(id) or 134400)
    local q = quality or (Codex.Quality and Codex.Quality[id])
    local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if qc then Kit.EdgeColor(b, { qc.r, qc.g, qc.b }, 0.9) else Kit.EdgeColor(b, C.borderDim) end
    return qc
end

local function paintRow(row, hit, ctx, i)
    local id, sec = hit.id, hit.sec
    if row.loot and not ctx.view then Loot.Restore(row) end
    row.itemID = id
    row.hit = hit
    row.goTo = nil
    -- a row reused while the mouse was on it lets go of its hover
    if row.hot and not (row.IsMouseOver and row:IsMouseOver()) then row:Hover(false) end
    row.from.text:SetTone(C.muted)
    row.needHit:Hide()
    row.zebra:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.025 or 0)
    row.flash:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], (ctx.flash == id) and 0.16 or 0)
    row.owned = owns(id)
    row:PaintStar(false)
    local name, _, quality, ilvl, minLevel, _, itemSub, _, equipLoc = C_Item.GetItemInfo(id)
    local _, _, sub2, loc2, tex, classID, family = instant(id)
    local shown = name or (Codex.Names and Codex.Names[id])
    row.name:SetText(shown or "")
    row.wait:SetShown(shown == nil)
    local qc = Loot.Icon(row.icon, id, tex, quality)
    if qc then row.name:SetTextColor(qc.r, qc.g, qc.b) else row.name:SetTextColor(RGB(C.text)) end
    if ctx.search and shown then
        local a, z = shown:lower():find(ctx.search, 1, true)
        if a then
            local r, g, bl = qc and qc.r or C.text[1], qc and qc.g or C.text[2], qc and qc.b or C.text[3]
            local hex = ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(bl * 255 + 0.5))
            row.name:SetText(hex .. shown:sub(1, a - 1) .. "|r|cffffffff" .. shown:sub(a, z) .. "|r" .. hex .. shown:sub(z + 1) .. "|r")
        end
    end
    local loc = equipLoc or loc2
    local slot, kind = Loot.Details(id, loc, itemSub or sub2, classID, family)
    local used, nameRoom = placeColumns(row, ctx.cols, ctx.width)
    -- owned and upgrade marks follow the name
    local have = row.owned
    local up = not have and name and not Loot.tokens[id] and upgrade(id, ilvl, minLevel, loc)
    if not up or up <= 0 then up = nil end
    if ctx.view then
        row.srcList = nil
        local level = loc and loc ~= "" and not Loot.tokens[id] and ilvl
        Loot.Row(row, ctx, used, nameRoom, slot, kind, level, up, sec.odds and sec.odds[id])
    else
        -- the tick or the upgrade, never both: 6 after the name, on its line
        row.up:SetText(up and ("+" .. up) or "")
        local extra = have and 18 or (up and (6 + math.ceil(row.up:GetStringWidth() or 0)) or 0)
        local nameW = math.max(60, nameRoom - extra)
        row.name:SetWidth(nameW)
        row.sub:SetWidth(math.max(60, nameRoom))
        local nw = math.min(math.ceil(row.name:GetStringWidth() or 0), nameW)
        row.tick:ClearAllPoints()
        row.tick:SetPoint("LEFT", row.name, "LEFT", nw + 6, 0)
        row.tick:SetShown(have and shown ~= nil)
        row.up:ClearAllPoints()
        row.up:SetPoint("BOTTOMLEFT", row.name, "BOTTOMLEFT", nw + 6, 1)
        row.up:SetShown(up ~= nil)
        local kindText = slot and kind and (slot .. FDJ.Paint(C.dim, "  ·  ") .. kind) or slot or kind or ""
        -- where it comes from, when that isn't the page you're on
        local src = (ctx.mode == "set" or ctx.mode == "found") and sourceText(id, sec, ctx.place) or nil
        if not src and ctx.mode == "set" then src = FDJ.Paint(C.dim, "Source not known yet") end
        row.sub:SetText(kindText .. (src and ((kindText ~= "" and "      " or "") .. src) or ""))
        row.srcList = src and ctx.mode ~= "found" and true or nil
    end
    if used.from then
        local from = hit.from or ""
        if hit.list and (hit.list.raid or hit.list.dungeon or hit.list.world) and hit.sec.title then
            from = FDJ.Paint(C.text, hit.sec.title) .. "\n" .. hit.list.name
        end
        row.from.text:SetText(from)
    end
    if not ctx.view then
        row.name:SetWordWrap(true)
        row.sub:SetWordWrap(true)
        local h = math.max(13, math.ceil(row.name:GetStringHeight() or 0))
        local detail = math.ceil(row.sub:GetStringHeight() or 0)
        local tall = math.max(TROW_H, h + detail + 12, used.from and math.ceil(row.from.text:GetStringHeight() or 0) + 10 or 0)
        row.name:ClearAllPoints()
        row.name:SetPoint("TOPLEFT", row.icon, "RIGHT", 10, math.floor((h + detail + 2) / 2))
        row.sub:ClearAllPoints()
        row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
        row:SetHeight(tall)
        if used.from then row.from:SetHeight(tall) end
    end
    for _, b in ipairs(row.costs) do b:Hide() end
    row.chance:Hide()
    row.chanceBack:Hide()
    local e = (sec.live and sec.live[id]) or (sec.info and sec.info[id])
    local odds = sec.odds and sec.odds[id]
    local mode = ctx.mode
    if mode == "found" then mode = odds and "drops" or (hit.list.vendors and "vendor" or "set") end
    if mode == "drops" and used.value then
        if odds then
            row.value:SetText(FDJ.Paint(odds >= 15 and C.white or C.text, FDJ.DropPercent(odds) .. "%"))
            local u = used.value
            row.chanceBack:ClearAllPoints()
            row.chanceBack:SetPoint("RIGHT", row, "RIGHT", u.x - 50, 0)
            row.chanceBack:SetShown(u.w >= 128)
            row.chance:ClearAllPoints()
            row.chance:SetPoint("LEFT", row.chanceBack, "LEFT", 0, 0)
            row.chance:SetWidth(math.max(2, CHANCE_W * math.min(1, odds / 100)))
            row.chance:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], odds >= 15 and 1 or 0.7)
            row.chance:SetShown(u.w >= 128)
        else
            row.value:SetText(FDJ.Paint(C.dim, "—"))
        end
    elseif mode == "vendor" and used.value then
        local level = needLevel(e)
        if used.need then
            row.need:SetText(needText(e) or needFromItem(id) or "")
            row.needHit:SetShown((row.need:GetStringWidth() or 0) > used.need.w + 0.5)
        end
        local locked = ctx.st and level and ctx.st.level < level
        local tone = locked and C.dim or (canPay(e) and C.white or C.bad)
        local text = pricePart(e)
        -- items it costs sit at the right edge, gold and honour before them
        local x = used.value.x
        for k = #(e and e[6] or {}), 1, -1 do
            local it = e[6][k]
            local b = row.costs[k]
            if not b then b = makeCostItem(row) row.costs[k] = b end
            b.itemID = it[1]
            b.icon:SetTexture(C_Item.GetItemIconByID(it[1]) or 134400)
            b.count:SetText(num(it[2]))
            b.count:SetTone(tone)
            local bw = 18 + math.ceil(b.count:GetStringWidth() or 0)
            b:SetWidth(bw)
            b:ClearAllPoints()
            b:SetPoint("RIGHT", row, "RIGHT", x, 0)
            b:Show()
            x = x - bw - 8
        end
        row.value:ClearAllPoints()
        row.value:SetPoint("RIGHT", row, "RIGHT", x, 0)
        row.value:SetWidth(math.max(1, used.value.w - (used.value.x - x)))
        row.value:SetText(text and FDJ.Paint(tone, text) or (e and "" or FDJ.Paint(C.dim, "Not priced")))
    elseif used.value then
        row.value:SetText("")
    end
end

local function makeGroupHead(parent)
    local h = CreateFrame("Frame", nil, parent)
    h:SetHeight(30)
    h.icon = h:CreateTexture(nil, "ARTWORK")
    h.icon:SetSize(18, 18)
    h.icon:SetPoint("LEFT", 9, 0)
    Addon.UIKit.Crop(h.icon)
    h.face = Kit.Portrait(h, 22)
    h.face:SetPoint("LEFT", 7, 0)
    h.ring = h:CreateTexture(nil, "BORDER")
    h.ring:SetSize(16, 16)
    h.ring:SetPoint("LEFT", 10, 0)
    h.ring:SetTexture(FDJ.Glyph("ui-dot"))
    h.ring:SetVertexColor(RGB(C.border))
    h.dot = h:CreateTexture(nil, "ARTWORK")
    h.dot:SetSize(8, 8)
    h.dot:SetPoint("LEFT", 14, 0)
    h.dot:SetTexture(FDJ.Glyph("ui-dot"))
    h.text = Kit.Text(h, "normal", C.white)
    h.text:SetPoint("LEFT", 36, 0)
    h.meta = Kit.Text(h, "tiny", C.muted, "RIGHT")
    h.meta:SetPoint("RIGHT", -12, 0)
    h.text:SetPoint("RIGHT", h.meta, "LEFT", -12, 0)
    h.band = Kit.Fill(h, C.field, 0.55, "BACKGROUND", 0)
    h.rule = Kit.Line(h, "BOTTOM", C.borderDim, 0.9)
    return h
end
-- a group's picture: the boss's face, a standing's pip, the list's own, or its first item
local function paintGroupHead(h, g, st)
    local sec = g.sec
    if h.jump then h.jump:Hide() end
    if not h.side then h.meta:SetPoint("RIGHT", -12, 0) end
    h.icon:Hide()
    h.face:Hide()
    h.ring:Hide()
    h.dot:Hide()
    Addon.UIKit.Crop(h.icon)
    local from = g.list
    local face = sec.face or (from and lastFace(from))
    local raid = (sec.boss and sec.icon) or (from and from.raid and raidIcon(from))
    h.face:SetAlpha(1)
    if face or sec.trash then
        h.face:SetCreature(face, sec.trash and 132597 or nil)
        h.face:Show()
    elseif raid then
        h.icon:SetTexture(raid)
        h.icon:SetTexCoord(0, 1, 0, 1)
        h.icon:Show()
    elseif sec.level or sec.standing then
        local locked = sec.level and st and st.level < sec.level
        local tone = sec.level and (STANDING_TONE[sec.level] or C.text) or C.muted
        h.dot:SetVertexColor(tone[1], tone[2], tone[3], locked and 0.4 or 1)
        h.dot:Show()
        h.ring:Show()
    elseif from then
        -- on the wishlist, a vendor's or faction's own picture, or its tab's
        h.icon:SetTexture(listIcon(from) or catIcon(g.cat))
        h.icon:Show()
    else
        h.icon:SetTexture((sec.items[1] and (C_Item.GetItemIconByID(sec.items[1]) or select(5, instant(sec.items[1])))) or 134400)
        h.icon:Show()
    end
    h.text:SetText(g.title or (sec.title and Codex.SecTitle(sec)) or "")
    h.text:SetTone(sec.level and (STANDING_TONE[sec.level] or C.white) or C.white)
    Kit.Paint(h.band, C.field, 0.55)
end

local function slotMenu(btn)
    local items = { { text = "All slots", checked = slotFilter == nil, onClick = function() slotFilter = nil Codex.Refresh() end } }
    for _, s in ipairs(SLOT_FILTER) do
        items[#items + 1] = { text = s[2], checked = slotFilter == s[1], onClick = function() slotFilter = s[1] Codex.Refresh() end }
    end
    Kit.Menu(btn, items, 140)
end

-- The icon sheet leaves room for one pinned item. Its contents scroll
-- independently, including long effects, enchantments and set bonuses.
function Loot.Inspector(t)
    local p = CreateFrame("Frame", nil, t)
    p:SetPoint("TOPRIGHT", 0, -40)
    p:SetPoint("BOTTOMRIGHT")
    Kit.Fill(p, C.panel, 0.72)
    Kit.Edge(p, C.borderDim)
    local wash = Kit.Gradient(p, "HORIZONTAL", C.accent, 0.10, 0, "BACKGROUND", 1)
    wash:SetPoint("TOPLEFT", 1, -1)
    wash:SetPoint("TOPRIGHT", -1, -1)
    wash:SetPoint("BOTTOMLEFT", 1, 1)
    p.scroll = Kit.Scroller(p)
    p.scroll:SetPoint("TOPLEFT", 14, -13)
    p.scroll:SetPoint("BOTTOMRIGHT", -4, 48)
    local inner = p.scroll.content
    p.icon = Kit.ItemIcon(inner, 42)
    p.icon:SetPoint("TOPLEFT", 0, -1)
    p.name = Kit.Text(inner, 15, C.white)
    p.name:SetPoint("TOPLEFT", 52, -1)
    p.name:SetWordWrap(true)
    p.meta = Kit.Text(inner, "tiny", C.muted)
    p.meta:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -4)
    p.meta:SetWordWrap(true)
    p.lines = Kit.Pool(function()
        local f = Kit.Text(inner, "small", C.text)
        f:SetWordWrap(true)
        return f
    end)
    p.rule = inner:CreateTexture(nil, "BORDER")
    Addon.UIKit.PixelLine(p.rule, false)
    Kit.Paint(p.rule, C.borderDim)
    p.wish = Kit.Button(p, "Add to wishlist", 136, 27, function()
        if p.id and FDJ.Runs and FDJ.Runs.ToggleWish then FDJ.Runs.ToggleWish(p.id) end
    end)
    p.wish:SetPoint("BOTTOMLEFT", 12, 11)
    p.preview = Kit.Button(p, "Preview", 90, 27, function()
        if p.id then FDJ.PreviewItem(p.id) end
    end)
    p.preview:SetPoint("BOTTOMRIGHT", -12, 11)
    return p
end

function Loot.Inspect(t, cell)
    local p = t.inspector
    if not p or not p:IsShown() or not cell then return end
    if p.cell and p.cell ~= cell then p.cell.glow:Hide() end
    p.cell = cell
    cell.glow:Show()
    local id = cell.itemID
    if id ~= p.id then p.scroll:To(0) end
    p.id = id
    local width = math.max(120, p:GetWidth() - 30)
    p.scroll.content:SetWidth(width)
    p.lines:Reset()
    local name, _, q, level, _, _, kind, _, loc = C_Item.GetItemInfo(id)
    local _, _, sub, loc2, tex, cid, family = instant(id)
    loc = loc or loc2
    local qc = Loot.Icon(p.icon, id, tex, q)
    local tone = qc and { qc.r, qc.g, qc.b } or C.white
    p.name:SetWidth(width - 52)
    p.name:SetTone(tone)
    p.name:SetText(name or (Codex.Names and Codex.Names[id]) or "")
    p.meta:SetWidth(width - 52)
    local slot, typ = Loot.Details(id, loc, kind or sub, cid, family)
    local parts = {}
    local token = Loot.tokens[id]
    if level and INV_SLOTS[loc] and not token then parts[#parts + 1] = "Item level " .. level end
    if slot then parts[#parts + 1] = slot end
    if token and typ then parts[#parts + 1] = typ end
    p.meta:SetText(table.concat(parts, "   ·   "))
    local y = math.max(44, math.ceil(p.name:GetStringHeight() + p.meta:GetStringHeight()) + 6) + 12
    p.rule:SetPoint("TOPLEFT", 0, -y)
    p.rule:SetWidth(width)
    y = y + 11
    local function line(text, colour, gap)
        local f = p.lines:Get()
        f:SetPoint("TOPLEFT", 0, -y)
        f:SetWidth(width)
        f:SetTone(colour or C.text)
        f:SetText(text)
        y = y + math.ceil(f:GetStringHeight() or 0) + (gap or 4)
    end
    -- Use the client's actual item lines, including localised equip effects.
    if name and C_TooltipInfo and C_TooltipInfo.GetItemByID and not InCombatLockdown() then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
        if ok and type(data) == "table" and data.lines then
            for i = 2, #data.lines do
                local l = data.lines[i]
                local a, b, colour = l.leftText, l.rightText, l.leftColor
                if type(a) == "string" and not secret(a) and a:find("%S") and
                    a ~= ("Item Level " .. tostring(level)) and (a ~= slot or (type(b) == "string" and not secret(b) and b ~= "")) then
                    if type(b) == "string" and not secret(b) and b ~= "" then a = a .. "    " .. b end
                    local c
                    if colour and not secret(colour.r) and not secret(colour.g) and not secret(colour.b) and colour.r then
                        if colour.g > 0.9 and colour.r < 0.1 then c = C.good
                        elseif colour.r < 1 or colour.g < 1 or colour.b < 1 then c = { colour.r, colour.g, colour.b } end
                    end
                    line(a, c)
                end
            end
        end
    elseif not name then
        whenLoaded(id)
    elseif InCombatLockdown() then
        pendingPaint = true
    end
    if #p.lines.used == 0 and typ and not token then line(typ) end
    local slots = not token and INV_SLOTS[loc]
    local heading
    if slots and GetInventoryItemLink then
        for _, index in ipairs(slots) do
            local link = GetInventoryItemLink("player", index)
            if link and not secret(link) then
                local label, _, quality, _, _, _, _, _, wornLoc = C_Item.GetItemInfo(link)
                if label and (loc ~= "INVTYPE_WEAPON" or index ~= 17 or wornLoc == "INVTYPE_WEAPON" or wornLoc == "INVTYPE_WEAPONOFFHAND") then
                    if not heading then
                        y = y + 10
                        line("Equipped", C.muted, 6)
                        heading = true
                    end
                    local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
                    local lvl = wornLevel(index)
                    local diff = level and lvl and level - lvl
                    local delta = diff and diff ~= 0 and FDJ.Paint(diff > 0 and C.good or C.bad, ("  (%+d)"):format(diff)) or ""
                    line((lvl and (lvl .. "   ") or "") .. label .. delta, c and { c.r, c.g, c.b })
                end
            end
        end
    end
    p.scroll:SetContentHeight(y)
    local wished = FDJ.Runs and FDJ.Runs.IsWished and FDJ.Runs.IsWished(id)
    p.wish:SetShown(FDJ.Runs and FDJ.Runs.ToggleWish ~= nil or false)
    p.wish:SetLabel(wished and "Remove from wishlist" or "Add to wishlist")
    p.wish:SetWidth(p:GetWidth() - 116)
    p.preview:SetShown(slots and FDJ.PreviewItem ~= nil or false)
    p.preview:SetWidth(84)
end

-- The view selector lives with the instance, away from the filters on a boss.
function Loot.Selector(banner)
    local v = CreateFrame("Frame", nil, banner)
    v:SetPoint("RIGHT", -12, 0)
    Kit.Fill(v, C.content, 0.94)
    Kit.Edge(v, C.border)
    v.buttons = {}
    local defs = {
        { "compact", "Compact", "fc:icon-layout", "Item names and gear details in two columns." },
        { "icons", "Icons", "gui-grid", "Browse by boss or item type. Hover an icon for details." },
        { "list", "List", "qol-list", "Click a column to sort. Click again to reverse the order." },
    }
    function v:Select(key, silent)
        if not silent then
            rememberScroll()
            saved().lootView = key
            scrollTop()
            Codex.Refresh()
            return
        end
        self.value = key
        for _, b in ipairs(self.buttons) do b:Paint() end
    end
    function v:Fit(w)
        local small = w < self.full + 362
        local x = 1
        for _, b in ipairs(self.buttons) do
            local width = small and 36 or b.full
            b:SetWidth(width)
            b:SetPoint("LEFT", x, 0)
            b.caption:SetShown(not small)
            b.mark:ClearAllPoints()
            if small then b.mark:SetPoint("CENTER") else b.mark:SetPoint("LEFT", 13, 0) end
            x = x + width
        end
        self:SetSize(x + 1, 30)
    end
    v.full = 2
    for i, def in ipairs(defs) do
        local b = FDJ.NewFrame("Button", nil, v)
        b.key, b.title, b.hint = def[1], def[2], def[4]
        b:SetHeight(28)
        b.bg = Kit.Fill(b, C.accent, 0)
        b.rule = Kit.Line(b, "BOTTOM", C.accent, 1, 0, 2)
        if i > 1 then Kit.Line(b, "LEFT", C.borderDim, 0.85, 5) end
        b.mark = b:CreateTexture(nil, "OVERLAY")
        Kit.Crisp(b.mark, def[3], 15)
        b.caption = Kit.Text(b, "small", C.text)
        b.caption:SetText(def[2])
        b.caption:SetPoint("LEFT", 35, 0)
        b.full = math.ceil(b.caption:GetStringWidth() or 0) + 50
        v.full = v.full + b.full
        function b:Paint()
            local on = v.value == self.key
            Kit.Paint(self.bg, on and C.accent or C.white, on and 0.19 or (self.hot and 0.07 or 0))
            self.rule:SetShown(on)
            self.mark:SetVertexColor(RGB(on and C.accent or (self.hot and C.white or C.muted)))
            self.caption:SetTone((on or self.hot) and C.white or C.muted)
        end
        b:SetScript("OnClick", function(self) v:Select(self.key) end)
        b:SetScript("OnEnter", function(self)
            self.hot = true
            self:Paint()
            Kit.Tip(self, self.title, self.hint)
        end)
        b:SetScript("OnLeave", function(self) self.hot = nil self:Paint() Kit.HideTip() end)
        v.buttons[i] = b
    end
    v:Fit(900)
    return v
end

function Loot.WishButton(parent)
    local b = FDJ.NewFrame("Button", nil, parent)
    b:SetSize(28, 24)
    b.bg = Kit.Fill(b, C.field, 1)
    Kit.Edge(b, C.borderDim)
    b.mark = b:CreateTexture(nil, "OVERLAY")
    setStar(b.mark, 14)
    b.mark:SetPoint("CENTER")
    function b:Paint()
        local on = ui.wishOnly
        local colour = (on or self.hot) and C.amber or C.muted
        Kit.Paint(self.bg, on and C.amber or C.field, on and 0.13 or 1)
        Kit.EdgeColor(self, (on or self.hot) and C.amber or C.borderDim)
        if self.mark.atlas then self.mark:SetDesaturated(not on) end
        self.mark:SetVertexColor(RGB(on and self.mark.atlas and C.white or colour))
    end
    b:SetScript("OnClick", function(self)
        ui.wishOnly = not ui.wishOnly
        ui.table.scroll:To(0)
        Codex.Refresh()
        Kit.HideTip()
    end)
    b:SetScript("OnEnter", function(self)
        self.hot = true
        self:Paint()
        Kit.Tip(self, "Wishlist", ui.wishOnly and "Show all drops." or "Only show items on your wishlist.")
    end)
    b:SetScript("OnLeave", function(self) self.hot = nil self:Paint() Kit.HideTip() end)
    return b
end

local function buildTable(parent)
    local t = CreateFrame("Frame", nil, parent)
    -- what you're looking at, and the filters
    t.head = CreateFrame("Frame", nil, t)
    t.head:SetHeight(36)
    t.head:SetPoint("TOPLEFT", 0, 0)
    t.head:SetPoint("TOPRIGHT", 0, 0)
    t.title = Kit.Text(t.head, "large", C.white)
    t.title:SetPoint("LEFT", 8, 0)
    t.title:SetWordWrap(false)
    t.info = Kit.Text(t.head, "small", C.muted)
    t.info:SetPoint("LEFT", t.title, "RIGHT", 14, -1)
    t.info:SetWordWrap(false)
    t.journal = Kit.Button(t.head, "Open in journal", nil, 24, function()
        if t.journalBoss and FDJ.Journal and FDJ.Journal.Open then FDJ.Journal.Open(t.journalBoss[1], "overview", t.journalBoss[2]) end
    end)
    t.filter = Kit.Segmented(t.head, { { "mine", "Usable by me" }, { "all", "Everything" } }, function(key)
        if current then saved().usable[current.key] = key == "mine" end
        Codex.Refresh()
    end)
    t.filter:SetSize(200, 24)
    t.filter:SetPoint("RIGHT", -8, 0)
    t.classes = Kit.Segmented(t.head, { { "mine", "My class" }, { "all", "All classes" } }, function(key)
        Codex.AllClasses(key == "all")
    end)
    t.classes:SetSize(190, 24)
    t.classes:SetPoint("RIGHT", -8, 0)
    t.view = Loot.Selector(ui.banner)
    t.wish = Loot.WishButton(t.head)
    t.bar = CreateFrame("Frame", nil, t.head)
    t.bar:SetSize(80, 3)
    Kit.Fill(t.bar, C.white, 0.08)
    t.bar.fill = t.bar:CreateTexture(nil, "ARTWORK")
    t.bar.fill:SetPoint("TOPLEFT", 0, 0)
    t.bar.fill:SetPoint("BOTTOMLEFT", 0, 0)
    t.bar:Hide()
    -- put the boss's loot in chat, wishes first
    t.link = Kit.Button(t.head, "Link loot", nil, 24, function()
        local d = t.journalBoss
        if not d then return end
        local ids, links = {}, {}
        for _, id in ipairs(d[2].loot or {}) do if FDJ.Runs and FDJ.Runs.IsWished and FDJ.Runs.IsWished(id) then ids[#ids + 1] = id end end
        for _, id in ipairs(d[2].loot or {}) do if not (FDJ.Runs and FDJ.Runs.IsWished and FDJ.Runs.IsWished(id)) then ids[#ids + 1] = id end end
        local size = 0
        for _, id in ipairs(ids) do
            local _, l = C_Item.GetItemInfo(id)
            if l and #links < 5 and size + #l + 1 <= 250 then
                links[#links + 1] = l
                size = size + #l + 1
            end
        end
        if #links == 0 then return end
        local text = table.concat(links, " ")
        local box = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow())
            or (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow())
        if box then box:Insert(text) elseif FDJ.OpenChat then FDJ.OpenChat(text) end
    end)
    t.link:SetPoint("LEFT", t.journal, "RIGHT", 8, 0)
    t.slot = Kit.Button(t.head, "All slots", 110, 24, function(self) slotMenu(self) end, "dropdown")
    t.slot.label:ClearAllPoints()
    t.slot.label:SetPoint("LEFT", 10, 0)
    t.slot.label:SetPoint("RIGHT", -22, 0)
    t.slot.label:SetJustifyH("LEFT")
    -- column names: click to sort
    t.cols = CreateFrame("Frame", nil, t)
    t.cols:SetHeight(24)
    t.cols:SetPoint("TOPLEFT", 0, -40)
    t.cols:SetPoint("TOPRIGHT", 0, -40)
    Kit.Fill(t.cols, C.field, 0.9)
    Kit.Line(t.cols, "BOTTOM", C.borderDim, 0.9)
    local function sortButton(key)
        local b = FDJ.NewFrame("Button", nil, t.cols)
        b:SetHeight(24)
        b.key = key
        b.text = Kit.Text(b, "tiny", C.muted)
        b.text:SetPoint("LEFT", 0, 0)
        b.text:SetPoint("RIGHT", 0, 0)
        b.arrow = b:CreateTexture(nil, "ARTWORK")
        b.arrow:SetSize(8, 8)
        b:SetScript("OnEnter", function(self) if not self.on then self.text:SetTone(C.text) end end)
        b:SetScript("OnLeave", function(self) if not self.on then self.text:SetTone(C.muted) end end)
        b:SetScript("OnClick", function(self)
            local mode = t.mode
            local s = saved().sort
            local cur = s[mode]
            if not cur or cur.key ~= self.key then
                s[mode] = { key = self.key, desc = self.startHigh and true or false }
            elseif cur.desc == (self.startHigh and true or false) then
                cur.desc = not cur.desc
            else
                s[mode] = nil
            end
            Codex.Refresh()
        end)
        return b
    end
    t.cols.item = sortButton("name")
    t.cols.item:SetWidth(120)
    t.cols.item.text:SetText("Item")
    t.cols.labels = {}
    t.cols.sortButton = sortButton
    -- a note above the rows, for vendors with no prices yet
    t.notice = CreateFrame("Frame", nil, t)
    t.notice:SetHeight(28)
    t.notice:SetPoint("TOPLEFT", 0, -68)
    t.notice:SetPoint("TOPRIGHT", 0, -68)
    Kit.Fill(t.notice, C.field, 1)
    Kit.Edge(t.notice, C.borderDim)
    t.notice.text = Kit.Text(t.notice, "small", C.text)
    t.notice.text:SetPoint("LEFT", 12, 0)
    t.notice.text:SetPoint("RIGHT", -12, 0)
    t.notice:Hide()
    t.scroll = Kit.Scroller(t)
    t.scroll:SetPoint("TOPLEFT", 0, -68)
    t.scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    -- a set's bonuses: a pill per piece count beside the column names, the bonus itself on mouseover
    t.bonus = CreateFrame("Frame", nil, t.cols)
    t.bonus:SetHeight(24)
    t.bonus:SetPoint("RIGHT", -12, 0)
    t.bonus.label = Kit.Text(t.bonus, "tiny", C.muted)
    t.bonus.label:SetPoint("LEFT", 0, 0)
    t.bonus.label:SetText("Bonuses")
    t.bonus.lines = {}
    t.bonus.pills = Kit.Pool(function()
        local p = FDJ.NewFrame("Frame", nil, t.bonus)
        p:SetSize(20, 16)
        p:EnableMouse(true)
        p.bg = Kit.Fill(p, C.field, 1)
        Kit.Edge(p, C.borderDim)
        p.text = Kit.Text(p, "tiny", C.muted, "CENTER")
        p.text:SetPoint("CENTER", 0, 0)
        p:SetScript("OnEnter", function(self)
            local box = t.bonus
            Kit.EdgeColor(self, self.got and C.good or C.accent, 0.9)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT", 20, -4)
            GameTooltip:AddLine(box.name or "", 1, 1, 1)
            GameTooltip:AddLine(("%d of %d pieces"):format(box.owned, box.total), 0.6, 0.6, 0.65)
            GameTooltip:AddLine(" ")
            for _, l in ipairs(box.lines) do
                local c = l.got and C.good or (l.need == self.need and C.white or C.muted)
                GameTooltip:AddLine(l.text, c[1], c[2], c[3], true)
            end
            GameTooltip:Show()
        end)
        p:SetScript("OnLeave", function(self)
            Kit.EdgeColor(self, self.got and C.good or C.borderDim, self.got and 0.55 or 1)
            GameTooltip:Hide()
        end)
        return p
    end)
    t.bonus:Hide()
    t.emptyIcon = t:CreateTexture(nil, "ARTWORK")
    t.emptyIcon:SetSize(32, 32)
    t.emptyIcon:SetPoint("CENTER", t.scroll, "CENTER", 0, 30)
    t.emptyIcon:SetDesaturated(true)
    t.emptyIcon:SetAlpha(0.5)
    Addon.UIKit.Crop(t.emptyIcon)
    t.empty = Kit.Text(t, "normal", C.muted, "CENTER")
    t.empty:SetPoint("TOP", t.emptyIcon, "BOTTOM", 0, -10)
    t.clear = Kit.Button(t, "Clear search", nil, 24, function()
        ui.tabs.box:SetText("")
        search = ""
        Codex.Refresh()
    end)
    t.clear:SetPoint("TOP", t.empty, "BOTTOM", 0, -10)
    t.reset = Kit.Button(t, "Show everything", nil, 24, function() Codex.ShowEverything() end)
    t.reset:SetPoint("TOP", t.empty, "BOTTOM", 0, -10)
    -- never shown: for finding how wide a column's text is
    t.measure = Kit.Text(t, "small", C.text)
    t.measure:Hide()
    t.rows = Kit.Pool(function() return makeRow(t.scroll.content) end)
    t.groups = Kit.Pool(function() return makeGroupHead(t.scroll.content) end)
    t.categories = Kit.Pool(function()
        local h = CreateFrame("Frame", nil, t.scroll.content)
        h:SetHeight(24)
        h.text = Kit.Text(h, 13, C.white)
        h.text:SetPoint("LEFT", 10, 0)
        h.count = Kit.Text(h, "tiny", C.muted)
        h.count:SetPoint("LEFT", h.text, "RIGHT", 9, 0)
        local rule = h:CreateTexture(nil, "ARTWORK")
        rule:SetPoint("LEFT", h.count, "RIGHT", 12, 0)
        rule:SetPoint("RIGHT", -10, 0)
        Addon.UIKit.PixelLine(rule, false)
        Kit.Paint(rule, C.borderDim, 0.9)
        return h
    end)
    t.cells = Kit.Pool(function() return Codex.MakeCell(t.scroll.content) end)
    t.blocks = Kit.Pool(function() return Codex.MakeBossBlock(t.scroll.content) end)
    t.scroll:HookScript("OnSizeChanged", function() FDJ.Debounce("codex-size", 0.05, function() if t:IsVisible() then Codex.Refresh() end end) end)
    return t
end

---------------------------------------------------------------- painting

local function sortKey(hit, key)
    local id = hit.id
    if key == "name" then return (nameOf(id) or ""):lower() end
    if key == "slot" then
        local loc = Loot.Slot(id)
        return SLOT_ORDER[loc] or 99
    end
    if key == "kind" then
        local _, _, sub, loc, _, cid, family = instant(id)
        return (Loot.Kind(id, loc, sub, cid, family) or ""):lower()
    end
    if key == "level" then
        local _, _, _, lvl, _, _, _, _, loc = C_Item.GetItemInfo(id)
        loc = loc or Loot.Slot(id)
        return (loc and loc ~= "" and not Loot.tokens[id] and lvl) or 0
    end
    if key == "from" then return (hit.from or ""):lower() end
    local sec = hit.sec
    local e = (sec.live and sec.live[id]) or (sec.info and sec.info[id])
    if key == "need" then return needLevel(e) or rankOrder(e, id) end
    if key == "value" then
        if sec.odds then return sec.odds[id] or 0 end
        return priceValue(e)
    end
    return 0
end
local function sortHits(hits, mode)
    local s = saved().sort[mode]
    if not s then return hits end
    local keyed = {}
    for i, h in ipairs(hits) do keyed[i] = { h = h, k = sortKey(h, s.key), i = i } end
    table.sort(keyed, function(a, b)
        if a.k == b.k then return a.i < b.i end
        if type(a.k) ~= type(b.k) then return tostring(a.k) < tostring(b.k) end
        if s.desc then return a.k > b.k end
        return a.k < b.k
    end)
    for i, k in ipairs(keyed) do hits[i] = k.h end
    return hits
end

-- does this item show: in the game, matching the filters, not a repeat
local function keep(hit, only, seenName, counts, quiet)
    local id = hit.id
    if dead[id] or Codex.IsGone(id) or not exists(id) then counts.gone = counts.gone + 1 return false end
    local name, loaded = nameOf(id)
    if not loaded and not quiet then whenLoaded(id) end
    if (only and not (usableByMe(id) and Codex.ClassFits(id))) or not slotFits(id) or
        (ui.wishOnly and not FDJ.Runs.IsWished(id)) then
        counts.filtered = counts.filtered + 1
        return false
    end
    if name then
        local sec = hit.sec
        local e = (sec.live and sec.live[id]) or (sec.info and sec.info[id])
        local key = name .. "|" .. (costText(e) or "") .. "|" .. (hit.from or "")
        if seenName[key] then return false end
        seenName[key] = true
    end
    return true
end

local function paintColumns(t, cols, mode)
    for _, l in ipairs(t.cols.labels) do l:Hide() end
    local s = saved().sort[mode]
    t.cols.item:SetPoint("LEFT", mode == "drops" and 66 or 72, 0)
    local x = -24
    for i = #cols, 1, -1 do
        local c = cols[i]
        local b = t.cols.labels[i]
        if not b then b = t.cols.sortButton(c[1]) t.cols.labels[i] = b end
        b.key = c[1]
        b.startHigh = c[4]
        b:ClearAllPoints()
        b:SetPoint("RIGHT", t.cols, "RIGHT", x, 0)
        b:SetWidth(c[2])
        b.text:SetJustifyH(c[1] == "value" and "RIGHT" or "LEFT")
        b.text:SetText(c[3])
        b:Show()
        x = x - c[2] - 16
    end
    local all = { t.cols.item }
    for _, b in ipairs(t.cols.labels) do if b:IsShown() then all[#all + 1] = b end end
    for _, b in ipairs(all) do
        b.on = s and s.key == b.key
        b.text:SetTone(b.on and C.white or C.muted)
        b.arrow:ClearAllPoints()
        if b.on then
            local w = math.min(b.text:GetStringWidth() or 0, b:GetWidth())
            if b.text:GetJustifyH() == "RIGHT" then b.arrow:SetPoint("RIGHT", b, "RIGHT", -w - 4, 0)
            else b.arrow:SetPoint("LEFT", b, "LEFT", w + 4, 0) end
            Kit.Crisp(b.arrow, s.desc and "fc:icon-chevron-down" or "fc:icon-chevron-up", 8)
            b.arrow:Show()
        else
            b.arrow:Hide()
        end
    end
end

function Codex.MakeCell(parent)
    local c = Kit.ItemIcon(parent, 36)
    c:SetFrameLevel(parent:GetFrameLevel() + 3)
    c.odds = Kit.Text(c, "tiny", C.muted, "CENTER")
    c.odds:SetPoint("TOP", c, "BOTTOM", 0, -2)
    c.glow = CreateFrame("Frame", nil, c)
    c.glow:SetPoint("TOPLEFT", -2, 2)
    c.glow:SetPoint("BOTTOMRIGHT", 2, -2)
    Kit.Edge(c.glow, C.white)
    local highlight = c:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints(c.icon)
    highlight:SetColorTexture(1, 1, 1, 0.13)
    c.tick = c:CreateTexture(nil, "OVERLAY")
    c.tick:SetSize(14, 14)
    c.tick:SetPoint("BOTTOMRIGHT", 3, -3)
    c.tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    c.star = c:CreateTexture(nil, "OVERLAY")
    c.star:SetPoint("TOPLEFT", -3, 3)
    setStar(c.star, 12)
    c:SetScript("OnEnter", function(self)
        if self.itemID then itemTip(self, self.itemID) end
    end)
    c:SetScript("OnLeave", function() Kit.HideTip() end)
    c:SetScript("OnClick", function(self, button)
        if not self.itemID then return end
        if button == "RightButton" then
            if IsControlKeyDown() then FDJ.PreviewItem(self.itemID) return end
            if FDJ.Runs and FDJ.Runs.ToggleWish then FDJ.Runs.ToggleWish(self.itemID) end
            return
        end
        local _, link = C_Item.GetItemInfo(self.itemID)
        if link and IsModifiedClick() then HandleModifiedItemClick(link) return end
        if not IsModifiedClick() then
            flashID, flashUntil = nil, nil
            Loot.Inspect(ui.table, self)
        end
    end)
    return c
end

function Codex.MakeBossBlock(parent)
    local h = CreateFrame("Frame", nil, parent)
    h.icon = h:CreateTexture(nil, "ARTWORK")
    h.icon:SetSize(36, 36)
    h.icon:SetPoint("TOPLEFT", 8, -8)
    Addon.UIKit.Crop(h.icon)
    h.face = Kit.Portrait(h, 40)
    h.face:SetPoint("TOPLEFT", 6, -6)
    h.ring = h:CreateTexture(nil, "BORDER")
    h.ring:SetSize(24, 24)
    h.ring:SetPoint("TOPLEFT", 14, -14)
    h.ring:SetTexture(FDJ.Glyph("ui-dot"))
    h.ring:SetVertexColor(RGB(C.border))
    h.dot = h:CreateTexture(nil, "ARTWORK")
    h.dot:SetSize(12, 12)
    h.dot:SetPoint("CENTER", h.ring, "CENTER", 0, 0)
    h.dot:SetTexture(FDJ.Glyph("ui-dot"))
    h.text = Kit.Text(h, "large", C.white)
    h.text:SetPoint("TOPLEFT", 56, -8)
    h.text:SetWordWrap(true)
    h.text:SetJustifyV("TOP")
    h.meta = Kit.Text(h, "tiny", C.muted)
    h.meta:SetPoint("TOPLEFT", h.text, "BOTTOMLEFT", 0, -3)
    h.band = Kit.Fill(h, C.field, 0.55, "BACKGROUND", 0)
    h.rule = Kit.Line(h, "BOTTOM", C.borderDim, 0.9)
    return h
end

function Codex.PaintCell(c, hit, size)
    c:SetSize(size, size)
    local _, _, _, _, tex = instant(hit.id)
    local _, _, quality = C_Item.GetItemInfo(hit.id)
    Loot.Icon(c, hit.id, tex, quality)
    c.tick:SetShown(owns(hit.id) and true or false)
    local wished = FDJ.Runs and FDJ.Runs.IsWished and FDJ.Runs.IsWished(hit.id)
    c.star:SetShown(wished and true or false)
    if not c.star.atlas then c.star:SetVertexColor(RGB(C.amber)) end
end

-- All bosses is also a directory. Its headings are shortcuts into each encounter.
function Loot.Link(h, si)
    if not h.jump then
        local b = FDJ.NewFrame("Button", nil, h)
        h.jump = b
        b:SetPoint("TOPLEFT")
        b:SetPoint("BOTTOMLEFT")
        b.hot = Kit.Fill(b, C.white, 0)
        b.arrow = b:CreateTexture(nil, "OVERLAY")
        Kit.Crisp(b.arrow, "fc:icon-chevron-right", 10)
        b.arrow:SetPoint("RIGHT", -9, 0)
        b.arrow:SetVertexColor(RGB(C.muted))
        b:SetScript("OnClick", function(self) chooseSection(self.si) end)
        b:SetScript("OnEnter", function(self)
            Kit.Paint(self.hot, C.white, 0.055)
            self.arrow:SetVertexColor(RGB(C.accent))
        end)
        b:SetScript("OnLeave", function(self)
            Kit.Paint(self.hot, C.white, 0)
            self.arrow:SetVertexColor(RGB(C.muted))
        end)
    end
    h.jump.si = si
    h.jump:SetWidth(h.side or h:GetWidth())
    h.jump:Show()
    if not h.side then h.meta:SetPoint("RIGHT", -30, 0) end
end

function Loot.Jump(t, y)
    local key, id = viewKey(), flashID
    C_Timer.After(0, function()
        if ui.table == t and viewKey() == key and flashID == id then t.scroll:To(math.max(0, y - 48)) end
    end)
end

-- A boss's icon sheet is divided by type. Keep the encounter order on All bosses.
function Loot.Buckets(group)
    local names = { "Weapons", "Armour", "Accessories", "Tier tokens", "Other" }
    local groups = {}
    for i, name in ipairs(names) do groups[i] = { category = name, hits = {} } end
    for _, hit in ipairs(group.hits) do
        local _, _, _, loc, _, class = instant(hit.id)
        local n = SLOT_ORDER[loc]
        local k = Loot.tokens[hit.id] and 4 or (n and n >= 10 and 3) or
            ((class == 2 or loc == "INVTYPE_HOLDABLE" or loc == "INVTYPE_SHIELD") and 1) or
            ((class == 4 or n) and 2) or 5
        local hits = groups[k].hits
        hits[#hits + 1] = hit
    end
    return groups
end

function Loot.Icons(t, groups, ctx, which)
    local width = ctx.width
    local single = which > 0 or #groups == 1
    if single and #groups == 1 and #groups[1].hits > 0 then groups = Loot.Buckets(groups[1]) end
    local panel = t.inspector and t.inspector:IsShown() and t.inspector
    local size, gap, pad = single and 42 or 32, single and 10 or 6, 10
    local chosen, first
    local selected = ctx.flash or (panel and panel.id)
    if panel then
        size = math.max(36, math.min(44, math.floor((width - 84) / 9)))
        gap = 8
    end
    local side = not single and width >= 580 and math.min(213, math.floor(width * 0.29)) or 0
    local per = math.max(1, math.floor((width - side - pad * 2 + gap) / (size + gap)))
    local y, count = 0, 0
    for _, g in ipairs(groups) do
        local hits = sortHits(g.hits, "drops")
        if #hits > 0 then
            local lines = math.ceil(#hits / per)
            local cost = single and ctx.hasOdds and 15 or 0
            local tall = 2 * pad + lines * (size + cost + gap) - gap
            if g.category then
                local h = t.categories:Get()
                h:SetPoint("TOPLEFT", 0, -y)
                h:SetWidth(width)
                h.text:SetText(g.category)
                h.count:SetText(#hits)
                y = y + 24
            elseif g.sec and (g.title or g.sec.title) then
                local h = side > 0 and t.blocks:Get() or t.groups:Get()
                h:SetPoint("TOPLEFT", 0, -y)
                h:SetWidth(width)
                h.side = side > 0 and side or nil
                paintGroupHead(h, g, ctx.st)
                h.meta:SetText(Loot.Count(#hits))
                if not single then Loot.Link(h, hits[1].si) end
                if side > 0 then
                    h.text:SetWidth(side - 76)
                    tall = math.max(tall, math.ceil(h.text:GetStringHeight() or 16) + 32)
                    h:SetHeight(tall)
                else
                    y = y + 30
                end
            end
            for i, hit in ipairs(hits) do
                local c = t.cells:Get()
                local col, line = (i - 1) % per, math.floor((i - 1) / per)
                local at = y + pad + line * (size + cost + gap)
                c:SetPoint("TOPLEFT", side + pad + col * (size + gap), -at)
                Codex.PaintCell(c, hit, size)
                local odds = hit.sec.odds and hit.sec.odds[hit.id]
                c.odds:SetText(cost > 0 and odds and (FDJ.DropPercent(odds) .. "%") or "")
                c.glow:SetShown(ctx.flash == hit.id)
                if panel then
                    first = first or c
                    if selected == hit.id then chosen = c end
                end
                if ctx.flash == hit.id then Loot.Jump(t, at) ctx.flash = nil end
            end
            count = count + #hits
            y = y + tall + 5
        end
    end
    if panel then Loot.Inspect(t, chosen or first) end
    return y, count > 0, count
end

-- Read down each column like a loot sheet. Both halves of each line share
-- the taller row's height, so a wrapped label never disturbs the alignment.
function Loot.Rows(t, groups, ctx, which)
    local width, y, count = ctx.width, 0, 0
    local pair = ctx.view == "compact" and width >= 558
    local gap = 12
    ctx.width = pair and math.floor((width - gap) / 2) or width
    for _, g in ipairs(groups) do
        local hits = sortHits(g.hits, ctx.mode)
        if #hits > 0 then
            if g.sec and (g.title or g.sec.title) and #groups > 1 then
                local h = t.groups:Get()
                h:SetPoint("TOPLEFT", 0, -y)
                h:SetWidth(width)
                h.meta:SetText(Loot.Count(#hits))
                paintGroupHead(h, g, ctx.st)
                if which == 0 then Loot.Link(h, hits[1].si) end
                y = y + 32
            end
            local lines = pair and math.ceil(#hits / 2) or #hits
            local start = #t.rows.used
            for i, hit in ipairs(hits) do
                local row = t.rows:Get()
                paintRow(row, hit, ctx, (i - 1) % lines + 1)
            end
            for line = 1, lines do
                local left = t.rows.used[start + line]
                local right = t.rows.used[start + line + lines]
                local h = math.max(left:GetHeight(), right and right:GetHeight() or 0)
                left:SetPoint("TOPLEFT", 0, -y)
                if right then
                    right:SetPoint("TOPLEFT", ctx.width + gap, -y)
                    left:SetHeight(h)
                    right:SetHeight(h)
                end
                if ctx.flash and (ctx.flash == left.itemID or (right and ctx.flash == right.itemID)) then
                    Loot.Jump(t, y)
                    ctx.flash = nil
                end
                y = y + h
            end
            count = count + #hits
            if #groups > 1 then y = y + 8 end
        end
    end
    return y, count > 0, count
end

local function paintTable(list, sections, which, st)
    local t = ui.table
    t.setBits, t.placeBit, t.placeOnly = nil, nil, nil
    t.rows:Reset()
    t.groups:Reset()
    t.cells:Reset()
    t.categories:Reset()
    t.blocks:Reset()
    local finding = list == nil
    local mode = finding and "found" or (list.vendors and "vendor" or (list.sets and "set" or "drops"))
    t.mode = mode
    local cols = COLUMNS[mode]
    local width = math.max(300, t:GetWidth() - 12)
    -- filters
    local only = false
    if not finding and not list.sets then
        local u = saved().usable[list.key]
        if u == nil then u = false end
        only = u
    end
    t.filter:SetShown(not finding and not list.sets)
    if t.filter.Select then t.filter:Select(only and "mine" or "all", true) end
    t.classes:SetShown(not finding and list.sets ~= nil)
    if t.classes.Select then t.classes:Select(allClasses and "all" or "mine", true) end
    local viewOn = mode == "drops"
    local view = Loot.Mode(list, which)
    t.lootView = view
    local compact = viewOn and view ~= "list"
    if viewOn then t.view:Select(view, true) end
    t.slot:SetShown(not (list and list.sets))
    t.slot:ClearAllPoints()
    if t.filter:IsShown() then t.slot:SetPoint("RIGHT", t.filter, "LEFT", -8, 0)
    else t.slot:SetPoint("RIGHT", -8, 0) end
    t.wish:SetShown(viewOn and FDJ.Runs and FDJ.Runs.IsWished ~= nil or false)
    if t.wish:IsShown() then
        t.wish:SetPoint("RIGHT", t.slot, "LEFT", -8, 0)
        t.wish:Paint()
    end
    local slotName = "All slots"
    for _, s in ipairs(SLOT_FILTER) do if s[1] == slotFilter then slotName = s[2] end end
    t.slot:SetLabel(slotName)
    -- head
    local sec = (not finding and which > 0) and sections[which] or nil
    local title, info = nil, nil
    t.journalBoss = nil
    if finding then
        title = search ~= "" and "Results" or "Your wishlist"
    elseif sec then
        title = sec.title or list.name
        if viewOn then
            local d = list.dungeon or list.encounter
            if d and FDJ.Journal and FDJ.Journal.Open then
                for _, boss in ipairs(d.bosses or {}) do
                    if boss.n == sec.title then t.journalBoss = { d, boss } break end
                end
            end
        elseif sec.set then
            local si = readSet(sec.set)
            local bits = {}
            -- owned first, then where it's from, then who it's for
            local have = 0
            for _, id in ipairs(sec.items) do if owns(id) then have = have + 1 end end
            local tone = have == #sec.items and C.good or have > 0 and C.amber or C.muted
            bits[#bits + 1] = FDJ.Paint(tone, ("%d/%d"):format(have, #sec.items)) .. FDJ.Paint(C.dim, " owned")
            if #sec.items > 0 then t.progress = have / #sec.items end
            local places, order = setPlaces(sec)
            if #order > 0 then
                local p = {}
                for i = 1, math.min(2, #order) do
                    local n = places[order[i]]
                    p[#p + 1] = FDJ.Paint(C.text, order[i]) .. ((#order > 1 and n > 0) and FDJ.Paint(C.dim, " " .. n) or "")
                end
                bits[#bits + 1] = table.concat(p, FDJ.Paint(C.dim, ", "))
                t.placeBit, t.placeOnly = #bits, #order == 1 and order[1] or nil
            end
            t.setBits = bits
            if si.classes and #si.classes > 0 then
                local names = {}
                for _, f in ipairs(si.classes) do names[#names + 1] = FDJ.Paint(classColour(f), className(f)) end
                bits[#bits + 1] = table.concat(names, FDJ.Paint(C.dim, ", "))
            end
            if si.armour then bits[#bits + 1] = FDJ.Paint(C.muted, ARMOUR_NAME[si.armour]) end
            info = table.concat(bits, FDJ.Paint(C.dim, "   ·   "))
        elseif sec.rank then
            local mine = Codex.MyRank()
            local names = Codex.RankNames[mySide()] or Codex.RankNames.Alliance
            if mine and mine < sec.rank[1] then info = FDJ.Paint(C.warn, "You need " .. names[sec.rank[1]])
            elseif mine and mine >= sec.rank[2] then info = FDJ.Paint(C.good, "You can buy these")
            else info = sec.span end
        elseif sec.level then
            local locked = st and st.level < sec.level
            info = st and (locked and FDJ.Paint(C.warn, "You need " .. standingLabel(sec.level)) or FDJ.Paint(C.good, "You can buy these")) or nil
        end
    else
        title = (list.dungeon or list.raid) and "All bosses" or "Everything"
    end
    t.title:SetWidth(0)
    t.title:SetWordWrap(false)
    t.info:SetWidth(0)
    if viewOn then info = Loot.Count(0) end
    t.title:SetText(title or "")
    t.info:SetText(info or "")
    local hasBar = t.progress ~= nil
    t.bar:SetShown(hasBar)
    if hasBar then
        t.bar.fill:SetWidth(math.max(1, 80 * math.min(1, t.progress)))
        t.bar.fill:SetShown(t.progress > 0)
        t.bar.fill:SetColorTexture(RGB(t.progress >= 1 and C.good or C.accent))
        t.bar:ClearAllPoints()
        t.bar:SetPoint("LEFT", t.info, "RIGHT", 12, -1)
    end
    t.progress = nil
    -- what the filters take on the right; the name, the line about it and the buttons share the rest
    local taken = 0
    if t.slot:IsShown() then taken = taken + (t.slot:GetWidth() or 110) + 8 end
    if t.filter:IsShown() then taken = taken + (t.filter:GetWidth() or 200) + 8 end
    if t.classes:IsShown() then taken = taken + (t.classes:GetWidth() or 190) + 8 end
    if t.wish:IsShown() then taken = taken + 36 end
    local room = width + 12 - 8 - taken - 12
    local boss = t.journalBoss ~= nil
    local jw = boss and (16 + (t.journal:GetWidth() or 110)) or 0
    local lw = boss and (8 + (t.link:GetWidth() or 80)) or 0
    local bw = hasBar and 92 or 0
    local titleW = math.ceil(t.title:GetStringWidth() or 0) + 2
    if not viewOn then titleW = math.min(titleW, math.max(80, room * 0.6)) end
    if t.setBits then t.info:SetWidth(2000) end
    local infoW = (info and info ~= "") and (math.ceil(t.info:GetStringWidth() or 0) + 2) or 0
    if viewOn then infoW = infoW + 20 end
    -- short of room, the link button goes first, then the line is cut, then the journal button goes
    local showLink = boss and titleW + (infoW > 0 and 14 + infoW or 0) + jw + lw <= room
    if not showLink then lw = 0 end
    local showJournal = boss
    if infoW > 0 then
        local left = room - titleW - jw - bw - 14
        if t.setBits then
            while infoW > left and #t.setBits > 1 do
                table.remove(t.setBits, t.placeBit or #t.setBits)
                t.placeBit, t.placeOnly = nil, nil
                t.info:SetWidth(2000)
                t.info:SetText(table.concat(t.setBits, FDJ.Paint(C.dim, "   ·   ")))
                infoW = math.ceil(t.info:GetStringWidth() or 0) + 2
            end
            if infoW > left then infoW = 0 end
        end
        if left < 40 and jw > 0 and titleW + jw > room then showJournal, jw = false, 0 left = room - titleW - 14 end
        if left < 40 then infoW = 0 else infoW = math.min(infoW, left) end
    elseif titleW + jw > room then
        showJournal, jw = false, 0
    end
    if viewOn and infoW < (t.info:GetStringWidth() or 0) + 20 then infoW = 0 end
    t.title:SetWordWrap(viewOn)
    t.info:SetShown(infoW > 0)
    t.title:SetWidth(math.max(1, math.min(titleW, room)))
    t.info:SetWidth(math.max(1, infoW))
    if hasBar and infoW == 0 then t.bar:Hide() end
    t.journal:SetShown(showJournal)
    t.link:SetShown(showJournal and showLink)
    t.journal:ClearAllPoints()
    t.journal:SetPoint("LEFT", infoW > 0 and t.info or t.title, "RIGHT", 16, infoW > 0 and 1 or 0)
    local noticeText
    if not finding and list.vendors then
        local learnt, priced = false, false
        for _, npc in ipairs(list.vendors) do if store().seen[npc] then learnt = true end end
        for _, e in ipairs(list.items or {}) do if type(e) == "table" then priced = true break end end
        if not learnt and not priced then
            local n = Codex.Npcs and Codex.Npcs[list.vendors[1]]
            local z = n and areaName(n[3])
            noticeText = n and ("Prices not checked yet. Visit %s%s to fill them in."):format(n[1], z and (" in " .. z) or "") or "Prices not checked yet. Visit the vendor to fill them in."
        end
    end
    t.notice:SetShown(noticeText ~= nil)
    t.notice:ClearAllPoints()
    t.notice:SetPoint("TOPLEFT", 0, compact and -40 or -68)
    t.notice:SetPoint("TOPRIGHT", 0, compact and -40 or -68)
    t.notice.text:SetText(noticeText or "")
    t.scroll:ClearAllPoints()
    t.cols:SetShown(not compact)
    t.scroll:SetPoint("TOPLEFT", 0, compact and (noticeText and -72 or -40) or (noticeText and -100 or -68))
    local inspect = view == "icons" and width >= 635 and
        (which > 0 or #sections == 1) and not (sec and sec.sub)
    local aside = inspect and math.min(308, math.max(270, math.floor(width * 0.38))) or 0
    t.scroll:SetPoint("BOTTOMRIGHT", -aside, 0)
    width = width - aside
    t.scroll.content:SetWidth(width)
    if inspect and not t.inspector then t.inspector = Loot.Inspector(t) end
    if t.inspector then
        t.inspector:SetShown(inspect and true or false)
        if inspect then t.inspector:SetWidth(aside - 6) end
    end
    -- the rows
    local maxOdds = 0
    local groups = {}
    local counts = { gone = 0, filtered = 0 }
    if finding then
        local hits, seen = {}, {}
        if search ~= "" then
            -- The index is in section order. Check the source once per boss, then
            -- match any remaining words against each item ("Hyjal maul", either order).
            local words, need, extra = {}, {}, {}
            for word in search:gmatch("%S+") do words[#words + 1] = word end
            local last, matched
            local function sourceMatch(h, name)
                if not (h.list.dungeon or h.list.raid or h.list.world) then return false end
                if last ~= h.sec then
                    last, matched = h.sec, false
                    wipe(need)
                    local from = h.from:lower()
                    local d = h.list.dungeon
                    if d and d.short then from = from .. " " .. d.short:lower() end
                    if d and d.key == "brd" then from = from .. " brd" end
                    if from:find("'", 1, true) then from = from .. " " .. from:gsub("'", "") end
                    for _, word in ipairs(words) do
                        if not from:find(word, 1, true) then
                            need[#need + 1] = word
                        elseif #word > 1 and word ~= "of" and word ~= "the" and word ~= "and" then
                            matched = true
                        end
                    end
                end
                if not matched then return false end
                for _, word in ipairs(need) do
                    if not name or not name:find(word, 1, true) then return false end
                end
                return true
            end
            -- Keep item name matches ahead of source matches under the result cap.
            for _, h in ipairs(buildIndex()) do
                local name, loaded = searchName(h.id)
                if not loaded then feed(h.id) end
                local direct = name and name:find(search, 1, true)
                if (direct or sourceMatch(h, name)) and keep(h, false, seen, counts, true) then
                    local out = direct and hits or extra
                    out[#out + 1] = h
                end
            end
            for _, h in ipairs(extra) do hits[#hits + 1] = h end
        else
            for _, h in ipairs(buildIndex()) do
                if FDJ.Runs and FDJ.Runs.IsWished and FDJ.Runs.IsWished(h.id) and keep(h, false, seen, counts, true) then
                    hits[#hits + 1] = h
                end
            end
        end
        if search == "" then
            -- the wishlist, a group per dungeon or vendor
            local byList, order = {}, {}
            for _, h in ipairs(hits) do
                local g = byList[h.list]
                if not g then
                    g = { sec = { title = h.list.name, items = { h.id } }, list = h.list, cat = h.cat, hits = {} }
                    byList[h.list] = g
                    order[#order + 1] = g
                end
                g.hits[#g.hits + 1] = h
            end
            groups = order
        else
            groups[1] = { hits = hits }
        end
    else
        local show = sec and { sec } or sections
        for si, top in ipairs(show) do
            -- a section split by kind shows a group for each; under Everything each says its section too
            for _, s in ipairs(top.sub or { top }) do
                local hits, seen = {}, {}
                for _, id in ipairs(s.items or {}) do
                    local h = { id = id, sec = s, list = list, si = sec and which or si }
                    if search == "" and keep(h, only, seen, counts) then hits[#hits + 1] = h end
                end
                groups[#groups + 1] = { sec = s, hits = hits, title = top.sub and (sec and s.title or s.full) or nil }
                for _, h in ipairs(hits) do
                    local o = s.odds and s.odds[h.id]
                    if o and o > maxOdds then maxOdds = o end
                end
            end
        end
    end
    -- Needs only when some item here needs a standing the section doesn't already say
    if mode == "vendor" then
        local need, widest = false, 0
        if not (sec and sec.level) then
            for _, g in ipairs(groups) do
                for _, h in ipairs(g.hits) do
                    local e = (h.sec.live and h.sec.live[h.id]) or (h.sec.info and h.sec.info[h.id])
                    local text = needText(e) or needFromItem(h.id)
                    if text then
                        need = true
                        t.measure:SetText(text)
                        widest = math.max(widest, t.measure:GetStringWidth() or 0)
                    end
                end
            end
        end
        if not need then cols = { COLUMNS.vendor[2] }
        else
            -- wider than 150 only while the name keeps 240
            local cap = math.max(150, math.min(240, width - 12 - COLUMNS.vendor[2][2] - 32 - 88 - 240))
            cols = { { "need", math.max(70, math.min(cap, math.ceil(widest) + 4)), "Needs" }, COLUMNS.vendor[2] }
        end
    end
    if viewOn then
        cols = Loot.Columns(width, view, maxOdds)
    elseif finding then
        local chance, price
        for _, g in ipairs(groups) do
            for _, h in ipairs(g.hits) do
                if h.sec.odds and h.sec.odds[h.id] then chance = true end
                if h.list.vendors then price = true end
            end
        end
        cols = { { "from", math.min(330, math.floor(width * 0.34)), "Source" } }
        if chance or price then
            cols[2] = { "value", price and 170 or 138, price and (chance and "Chance or price" or "Price") or "Chance" }
        end
    end
    paintColumns(t, cols, mode)
    local ctx = { mode = mode, cols = cols, width = width, st = st, maxOdds = maxOdds > 0 and maxOdds or 100, search = search ~= "" and search or nil,
        flash = flashUntil and GetTime() < flashUntil and flashID or nil }
    -- a set's main place is in its heading, so its rows needn't repeat it
    if mode == "set" and sections[which] and sections[which].set then ctx.place = t.placeOnly end
    t.setBits, t.placeBit, t.placeOnly = nil, nil, nil
    local y, any, shownCount = 0, false, 0
    if viewOn then
        ctx.view, ctx.hasOdds = view, maxOdds > 0
        local draw = view == "icons" and Loot.Icons or Loot.Rows
        y, any, shownCount = draw(t, groups, ctx, which)
        if inspect and not any then t.inspector:Hide() end
        t.info:SetText(Loot.Count(shownCount))
        groups = {}
    end
    for _, g in ipairs(groups) do
        local hits = sortHits(g.hits, mode)
        if #hits > 0 and not (finding and shownCount >= 100) then
            any = true
            if g.sec and (g.title or g.sec.title) and (#groups > 1 or finding) then
                local h = t.groups:Get()
                h:SetPoint("TOPLEFT", 0, -y)
                h:SetWidth(width)
                h.meta:SetText(#hits == 1 and "1 item" or (#hits .. " items"))
                paintGroupHead(h, g, st)
                y = y + 34
            end
            for i, hit in ipairs(hits) do
                if shownCount >= 100 and finding then break end
                local row = t.rows:Get()
                row:SetPoint("TOPLEFT", 0, -y)
                if not C_Item.GetItemInfo(hit.id) then whenLoaded(hit.id) end
                paintRow(row, hit, ctx, i)
                if ctx.flash == hit.id and not t.flashed then
                    t.flashed = true
                    local at = y
                    C_Timer.After(0, function() t.scroll:To(math.max(0, at - 60)) end)
                end
                y = y + row:GetHeight()
                shownCount = shownCount + 1
            end
            y = y + 8
        end
    end
    t.flashed = nil
    if finding then
        local total = 0
        for _, g in ipairs(groups) do total = total + #g.hits end
        t.title:SetText((search ~= "" and "Results" or "Your wishlist") .. (total > 0 and FDJ.Paint(C.muted, "  ·  " .. total) or ""))
        t.title:SetWidth(math.ceil(t.title:GetStringWidth() or 0) + 2)
    end
    -- a set's bonuses, as pills lit by how many pieces are owned
    local strip = t.bonus
    strip.pills:Reset()
    strip:Hide()
    if sec and sec.set and any then
        local si = readSet(sec.set)
        if si.bonuses and #si.bonuses > 0 then
            local owned = 0
            for _, pid in ipairs(sec.items) do if owns(pid) then owned = owned + 1 end end
            strip.name, strip.owned, strip.total = sec.title, owned, #sec.items
            local lines, n, x, last = strip.lines, 0, 0, nil
            strip.label:SetShown(width >= 460)
            if strip.label:IsShown() then x = math.ceil(strip.label:GetStringWidth() or 44) + 8 end
            for _, b in ipairs(si.bonuses) do
                local need = tonumber(b:match("^%((%d+)%)"))
                local got = need ~= nil and owned >= need
                n = n + 1
                local l = lines[n] or {}
                lines[n] = l
                l.text, l.need, l.got = b, need, got
                if need and need ~= last then
                    last = need
                    local p = strip.pills:Get()
                    p.need, p.got = need, got
                    p.text:SetText(need)
                    p.text:SetTone(got and C.good or C.muted)
                    Kit.Paint(p.bg, got and C.good or C.field, got and 0.14 or 1)
                    Kit.EdgeColor(p, got and C.good or C.borderDim, got and 0.55 or 1)
                    p:SetPoint("LEFT", x, 0)
                    x = x + 20 + 4
                end
            end
            for i = n + 1, #lines do lines[i] = nil end
            strip:SetWidth(math.max(1, x - 4))
            strip:Show()
        end
    end
    -- empty states
    t.empty:SetShown(not any)
    t.emptyIcon:SetShown(not any)
    t.clear:SetShown(not any and search ~= "")
    t.reset:SetShown(not any and search == "" and counts.filtered > 0)
    if not any then
        t.emptyIcon:SetTexture(catIcon(finding and (search ~= "" and "dungeons" or "wish") or catKey))
        if search ~= "" then t.empty:SetText(("No items match \"%s\"."):format(search))
        elseif finding then t.empty:SetText("Nothing on your wishlist yet.")
        elseif ui.wishOnly and counts.filtered > 0 then t.empty:SetText("No wishlist items match these filters.")
        elseif counts.filtered > 0 then t.empty:SetText("Nothing here fits your filters.")
        elseif list and list.template then t.empty:SetText("Loot not known yet.")
        else t.empty:SetText("Nothing here yet.") end
    end
    t.scroll:SetContentHeight(y)
    local note = {}
    if finding and shownCount >= 100 then note[#note + 1] = "Showing the first 100" end
    if counts.filtered > 0 then note[#note + 1] = ("%d hidden by filters"):format(counts.filtered) end
    if mode == "drops" and shownCount > 0 then
        note.dropSource = maxOdds > 0 and (view ~= "icons" or which > 0) and "Drop chances from Wowhead" or nil
        if view ~= "icons" then note[#note + 1] = FDJ.Paint(C.good, "+") .. " Item level difference" end
    end
    return note
end

local function paintRail(list, sections, which, st)
    local r = ui.rail
    if list.raid then
        for _, sec in ipairs(sections) do
            sec.boss = true
            -- a face where one is known, then the speedrun picture, then a skull
            sec.icon = sec.icon or raidIcon(list, sec.title)
        end
    end
    r.buttons:Reset()
    local y = 0
    local chosenY
    local rowH = 30
    local function add(sec, index)
        local b = r.buttons:Get()
        b:SetHeight(rowH)
        b:SetPoint("TOPLEFT", 0, -y)
        b:SetPoint("RIGHT", r.content, "RIGHT", 0, 0)
        paintRailButton(b, sec, index, which == index, (list.dungeon or list.raid) and "All bosses" or "Everything", list, st)
        if which == index then chosenY = y end
        if list.raid or list.dungeon or list.world then
            b:SetHeight(math.max(rowH, math.ceil(b.label:GetStringHeight() or 0) + 8))
        end
        y = y + b:GetHeight() + 1
        -- room for the line under the first row
        if not sec then y = y + 8 end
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
            h.text:SetText(s.group[2]:upper())
            h.text:SetTone(s.group[3] and classColour(s.group[3]) or C.muted)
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
    if chosenY and key ~= r.lastKey and r.GetVerticalScroll and r.GetHeight then
        local top, h = r:GetVerticalScroll() or 0, r:GetHeight() or 0
        if h > 0 and (chosenY < top or chosenY + 40 > top + h) then r:To(math.max(0, chosenY - 42)) end
    end
    r.lastKey = key
end

local function paintAll()
    for _, b in ipairs(ui.tabs.buttons) do b:Paint() end
    ui.tabs:Fit()
    local finding = search ~= "" or catKey == "wish"
    local list = not finding and current or nil
    local lists = list and visibleLists(catOf(catKey)) or {}
    local loot = Loot.Mode(list, 0) ~= nil
    if ui.lootList ~= list then ui.wishOnly = nil ui.lootList = list end
    ui.table.view:SetShown(loot)
    ui.banner.tint:SetShown(loot)
    ui.banner:SetHeight(loot and 54 or BANNER_H)
    if loot then ui.table.view:Fit(ui.banner:GetWidth()) end
    local st = paintBanner(list)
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
        if #sections <= 1 then which = (list.sets and #sections == 1) and 1 or 0
        elseif which == nil or which > #sections or (which == 0 and firstOnly) then
            which = (list.world or list.sets) and 1 or 0
        end
    end
    local railOn = list and #sections > 1
    ui.rail:ClearAllPoints()
    ui.rail:SetPoint("TOPLEFT", ui.side, "TOPLEFT", 0, 0)
    ui.rail:SetPoint("BOTTOMRIGHT", ui.side, "BOTTOMRIGHT", 0, 0)
    ui.rail:SetShown(railOn and true or false)
    local sideOn = railOn
    local sideWidth = loot and math.min(244, math.max(190, math.floor(ui.body:GetWidth() * 0.236))) or RAIL_W
    ui.side:SetWidth(sideWidth)
    ui.side:SetShown(sideOn and true or false)
    ui.table:ClearAllPoints()
    ui.table:SetPoint("TOPLEFT", ui.body, "TOPLEFT", sideOn and (sideWidth + 14) or 0, 0)
    ui.table:SetPoint("BOTTOMRIGHT", ui.body, "BOTTOMRIGHT", 0, 0)
    ui.which = which
    if railOn then paintRail(list, sections, which, st) end
    if ui.restore then
        ui.restore = nil
        local key = viewKey()
        local at = scrolls[key]
        if at and at > 0 and not finding then
            C_Timer.After(0, function() if key == viewKey() then ui.table.scroll:To(at) end end)
        end
    end
    local bits = paintTable(list, sections, which, st)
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
                ago = days <= 0 and "Prices checked at the vendor today" or days == 1 and "Prices checked at the vendor yesterday" or ("Prices checked at the vendor %d days ago"):format(days)
            end
            local msg = ago or (priced and (catKey == "pvp" and "Gold prices from Wowhead" or "Prices from Wowhead"))
            if msg then table.insert(bits, 1, msg) end
        elseif list.template then
            table.insert(bits, 1, "Bosses only, the loot isn't known yet")
        elseif list.sections and not finding and bits.dropSource then
            table.insert(bits, 1, bits.dropSource)
        end
    end
    local filtered = false
    for _, b in ipairs(bits) do if b:find("hidden by filters", 1, true) then filtered = true end end
    ui.purse:SetText(purseText(list) or "")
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
    ui.wishOnly = nil
    slotFilter = nil
    if current then saved().usable[current.key] = false end
    Codex.Refresh()
end

-- from a search or the wishlist: open the list an item comes from, on its section
function Codex.GoTo(hit)
    if not (hit and hit.list) then return end
    if search ~= "" or catKey == "wish" then
        ui.back = { text = ui.tabs.box:GetText(), query = search, wish = search == "",
            offset = ui.table.scroll:GetVerticalScroll() or 0, slot = slotFilter }
    end
    ui.tabs.box:SetText("")
    search = ""
    catKey = hit.cat or catKey
    store().cat = catKey
    current = hit.list
    ui.wishOnly = nil
    local s = store()
    s.last = s.last or {}
    s.last[catKey] = hit.list.key
    local si = 0
    for i, sec in ipairs(sectionsOf(hit.list)) do
        if sec.title == hit.sec.title then si = i break end
    end
    saved().sec[hit.list.key] = hit.list.encounter and si > 0 and hit.sec.title or si
    slotFilter = nil
    if not (usableByMe(hit.id) and Codex.ClassFits(hit.id)) then saved().usable[hit.list.key] = false end
    scrollTop()
    flashID, flashUntil = hit.id, GetTime() + 1.2
    ui.restore = nil
    Codex.Refresh()
    C_Timer.After(1.3, function() Codex.Refresh() end)
end

---------------------------------------------------------------- building

function Codex.Build(page)
    -- every class's sets show until you pick My class
    allClasses = saved().allClasses
    if allClasses == nil then allClasses = true end
    local inner = CreateFrame("Frame", nil, page)
    inner:SetPoint("TOPLEFT", 18, -58)
    inner:SetPoint("BOTTOMRIGHT", -18, 12)
    ui.tabs = buildTabs(inner)
    ui.tabs:SetPoint("TOPLEFT", 0, 0)
    ui.tabs:SetPoint("TOPRIGHT", 0, 0)
    ui.banner = buildBanner(inner)
    ui.banner:SetPoint("TOPLEFT", ui.tabs, "BOTTOMLEFT", 0, -12)
    ui.banner:SetPoint("TOPRIGHT", ui.tabs, "BOTTOMRIGHT", 0, -12)
    ui.banner:HookScript("OnSizeChanged", function() FDJ.Debounce("codex-banner", 0.05, function() if ui.banner:IsVisible() then Codex.Refresh() end end) end)
    ui.body = CreateFrame("Frame", nil, inner)
    ui.body:SetPoint("TOPLEFT", ui.banner, "BOTTOMLEFT", 0, -12)
    ui.body:SetPoint("BOTTOMRIGHT", 0, 22)
    -- the left side: which dungeon (or faction, or vendor), then its bosses (or standings, or sets)
    ui.side = CreateFrame("Frame", nil, ui.body)
    ui.side:SetWidth(RAIL_W)
    ui.side:SetPoint("TOPLEFT", 0, 0)
    ui.side:SetPoint("BOTTOMLEFT", 0, 0)
    ui.rail = Kit.Scroller(ui.side)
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
        h.text = Kit.Text(h, "tiny", C.muted)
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
    local divider = ui.side:CreateTexture(nil, "ARTWORK")
    Addon.UIKit.PixelLine(divider, true)
    divider:SetPoint("TOPLEFT", ui.side, "TOPRIGHT", 6, 0)
    divider:SetPoint("BOTTOMLEFT", ui.side, "BOTTOMRIGHT", 6, 0)
    Kit.Paint(divider, C.borderDim)
    ui.table = buildTable(ui.body)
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
        if here and here ~= ui.lastHere and search == "" then
            ui.lastHere = here
            catKey = "dungeons"
            store().cat = catKey
            slotFilter = nil
            current = here
        elseif not here then ui.lastHere = nil end
        if not current and catKey ~= "wish" and search == "" then
            local last = store().cat or "dungeons"
            if last ~= "wish" and not catOf(last) then last = "dungeons" end
            openCategory(last)
            return
        end
        Codex.Refresh()
    end)
    FDJ:On("FDJ_WISHES", function() if ui.page:IsVisible() then Codex.Refresh() end end)
end

function Codex.Refresh()
    if not (ui.page and ui.page:IsVisible()) then return end
    if search == "" and next(queued) then stopFeed() end
    curCache = {}
    if not current and catKey ~= "wish" then current = visibleLists(catOf(catKey))[1] end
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
        warm:SetScript("OnUpdate", function(self, dt)
            wait = wait + dt
            if wait < 0.1 then return end
            wait = 0
            if InCombatLockdown() then return end
            local asked, stop = 0, math.min(#ids, at + 59)
            while at <= stop and asked < 20 do
                local id = ids[at]
                at = at + 1
                if not (dead[id] or waiting[id] or queued[id]) and not C_Item.GetItemInfo(id) then ask(id) asked = asked + 1 end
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
