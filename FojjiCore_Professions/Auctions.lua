local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end

local AH = {}
Addon.Auctions = AH

local HISTORY_DAYS = 7
-- a price nobody has listed for this long says nothing any more, and is let go at the next full scan
local FORGET_DAYS = 90
local FULL_WAIT = 15 * 60
local REPLY_WAIT = 300
local MAX_ROWS, READ_MS = 320, 1.5
local function inCombat() return InCombatLockdown and InCombatLockdown() end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end

local function realmKey()
    local realm = GetRealmName and GetRealmName() or "?"
    local faction = UnitFactionGroup and UnitFactionGroup("player") or ""
    return realm .. "-" .. (faction or "")
end

-- Each item is saved as one line of text in s.p ("lowest fair amount seen flag before history name")
-- rather than a table of its own: thousands of items take a fraction of the room. s.items still
-- answers by item as before: it unpacks a line when asked and keeps the few it has been asked for.
-- Saves from before this hold tables in s.items; those are read as they are and packed a few at a
-- time after login.
local function num(v) return v ~= nil and tostring(v) or "-" end
local function pack(e)
    return table.concat({ num(e.min), num(e.fair), num(e.n), num(e.t), e.atLeast and "a" or e.atr and "u" or "-", num(e.before),
        type(e.h) == "string" and e.h or "-", type(e.name) == "string" and e.name or "" }, " ")
end
local LINE = "^(%S+) (%S+) (%S+) (%S+) (%S+) (%S+) (%S+) ?(.*)$"
local function unpackLine(line)
    local min, fair, n, t, flag, before, h, name = line:match(LINE)
    if not min then return nil end
    return { min = tonumber(min), fair = tonumber(fair), n = tonumber(n), t = tonumber(t), atLeast = flag == "a" or nil, atr = flag == "u" or nil,
        before = tonumber(before), h = h ~= "-" and h or nil, name = name ~= "" and name or nil }
end
local caches = setmetatable({}, { __mode = "k" })
local function attach(s)
    if type(s.p) ~= "table" then s.p = {} end
    if type(s.items) ~= "table" then s.items = {} end
    if getmetatable(s.items) then return end
    local cache = { n = 0, e = {} }
    caches[s] = cache
    setmetatable(s.items, { __index = function(_, id)
        local e = cache.e[id]
        if e then return e end
        local line = s.p[id]
        if type(line) ~= "string" then return nil end
        e = unpackLine(line)
        if cache.n > 400 then cache.e, cache.n = {}, 0 end
        cache.e[id], cache.n = e, cache.n + 1
        return e
    end })
end
-- puts an item's changed entry back as text
local function keep(s, id, e)
    s.p[id] = pack(e)
    rawset(s.items, id, nil)
    local cache = caches[s]
    if cache then cache.e[id] = nil end
end
local function drop(s, id)
    s.p[id] = nil
    rawset(s.items, id, nil)
    local cache = caches[s]
    if cache then cache.e[id] = nil end
end

-- the realm-faction store, looked up once (prices are read thousands of times during route building)
-- WoW Forever gives addons no realm name, so the key there is just "-Alliance" or "-Horde": the two
-- sides never share prices, and one account's realms can't be told apart (the old realm names did
-- not come back as ids either: characters made on two of them now share one empty name).
-- Until the game says which side you're on, prices go to a table that isn't saved, so no store is
-- ever made under a key without a side.
local cached, cachedFor
local unsided = { scanned = 0, fullAt = 0 }
local function store()
    if cached and cachedFor == FojjiCoreDB then return cached end
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.auctions = FojjiCoreDB.auctions or {}
    local side = UnitFactionGroup and UnitFactionGroup("player")
    if side ~= "Alliance" and side ~= "Horde" then
        attach(unsided)
        return unsided
    end
    local key = realmKey()
    local s = FojjiCoreDB.auctions[key]
    if not s then
        s = { items = {}, scanned = 0, fullAt = 0 }
        FojjiCoreDB.auctions[key] = s
    end
    attach(s)
    if UnitFactionGroup and UnitFactionGroup("player") then cached, cachedFor = s, FojjiCoreDB end
    return s
end
AH.Store = store

-- how many items have a price
function AH.Count()
    local s = store()
    local n = 0
    for _ in pairs(s.p) do n = n + 1 end
    for _ in pairs(s.items) do n = n + 1 end
    return n
end
-- every priced item whose name holds this text (lower case): { id = , e = } for each
function AH.Search(text)
    local s = store()
    local hits = {}
    for id, line in pairs(s.p) do
        local name = line:match("^%S+ %S+ %S+ %S+ %S+ %S+ %S+ (.+)$")
        if name and name:lower():find(text, 1, true) then hits[#hits + 1] = { id = id, e = s.items[id] } end
    end
    for id, e in pairs(s.items) do
        if type(e) == "table" and type(e.name) == "string" and e.name:lower():find(text, 1, true) then hits[#hits + 1] = { id = id, e = e } end
    end
    return hits
end

-- when prices were last read: a full scan, or one that stopped part way (it still updated prices)
function AH.LastScan()
    local s = store()
    local t = math.max(s.scanned or 0, s.partial or 0)
    if t <= 0 then
        local cache = caches[s]
        if cache and cache.lastOld ~= nil then return cache.lastOld end
        -- older saves: the newest price we have
        for _, e in pairs(s.items or {}) do if type(e) == "table" and (e.t or 0) > t then t = e.t end end
        for _, line in pairs(s.p or {}) do
            local seen = tonumber(line:match("^%S+ %S+ %S+ (%S+)"))
            if seen and seen > t and not line:find("^%S+ %S+ %S+ %S+ u ") then t = seen end
        end
        if cache then cache.lastOld = t end
    end
    return t
end

local function today() return math.floor(time() / 86400) end

-- Auctionator's price, when it has one (its public API: the latest price and how many days ago it was seen)
local atrPrice, atrAge, atrAt = {}, {}, 0 -- false = looked up, nothing there
local function resetAuctionator()
    wipe(atrPrice)
    wipe(atrAge)
    atrAt = GetTime()
end
function AH.HasAuctionator()
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    return api and type(api.GetAuctionPriceByItemID) == "function" and type(api.GetAuctionAgeByItemID) == "function"
end
function AH.AuctionatorLatest()
    local s = store()
    return s.atrAt and s.atrAt > math.max(s.scanned or 0, s.partial or 0) and s.atrAt or nil
end
local function readPrice(api, itemID)
    local ok, p = pcall(api.GetAuctionPriceByItemID, "FojjiCore", itemID)
    if not (ok and type(p) == "number" and not secret(p) and p > 0 and p < math.huge) then return nil end
    local ok2, age = pcall(api.GetAuctionAgeByItemID, "FojjiCore", itemID)
    if not (ok2 and type(age) == "number" and not secret(age) and age >= 0 and age <= FORGET_DAYS) then return nil end
    return p, age
end
local function auctionator(itemID)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not (api and api.GetAuctionPriceByItemID and api.GetAuctionAgeByItemID) then return nil end
    if GetTime() - atrAt > 30 then resetAuctionator() end
    local price = atrPrice[itemID]
    if price == false then return nil end
    if price then return price, atrAge[itemID] end
    local p, age = readPrice(api, itemID)
    atrPrice[itemID], atrAge[itemID] = p or false, age
    return p, age
end

-- TradeSkillMaster's market value (DBMarket).
local tsmPrice, tsmAt = {}, 0 -- false = looked up, nothing there
function AH.HasTSM()
    return TSM_API ~= nil and type(TSM_API.GetCustomPriceValue) == "function"
end
function AH.TSMEnabled()
    return not FojjiCoreDB or FojjiCoreDB.profUseTSM ~= false
end
function AH.UseTSM() return AH.TSMEnabled() and AH.HasTSM() end
function AH.SetTSM(enabled)
    if AH.TSMEnabled() == enabled then return end
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profUseTSM = enabled == true
    wipe(tsmPrice)
    AH.Changed()
end
local function tsm(itemID)
    if GetTime() - tsmAt > 30 then
        wipe(tsmPrice)
        tsmAt = GetTime()
    end
    local price = tsmPrice[itemID]
    if price == false then return nil end
    if price then return price end
    local ok, p = pcall(TSM_API.GetCustomPriceValue, "DBMarket", "i:" .. itemID)
    if not (ok and type(p) == "number" and not secret(p) and p > 0) then
        tsmPrice[itemID] = false
        return nil
    end
    tsmPrice[itemID] = p
    return p
end

-- TSM's market value when enabled; otherwise our price from the last scan, or Auctionator's when it
-- saw the item on a later day
function AH.Price(itemID)
    if type(itemID) ~= "number" or secret(itemID) then return nil end
    if AH.UseTSM() then
        local p = tsm(itemID)
        if p then return p, nil, time(), "tsm" end
    end
    local s = store()
    local e = s.items[itemID]
    local aPrice, aAge = auctionator(itemID)
    if aPrice then
        local ours = e and e.t and (today() - math.floor(math.max(e.t, s.scanned or 0) / 86400)) or nil
        -- only when it's newer than ours (a newer scan of ours that found none up still wins)
        if not e or not ours or aAge < ours or (aAge == ours and e.atr and e.n == nil) then
            return aPrice, nil, (today() - aAge) * 86400, "auctionator"
        end
    end
    if not e then return nil end
    return e.fair or e.min, e.n, e.t, e.atr and "auctionator" or nil
end

function AH.Lowest(itemID)
    local e = type(itemID) == "number" and store().items[itemID]
    return e and not e.atr and e.min or nil
end

-- what a vendor pays for one (0 or nil when it can't be sold to a vendor)
local sellCache = {}
function AH.VendorSell(itemID)
    if not itemID then return nil end
    -- an item's vendor price never changes, so it is asked of the game once
    local hit = sellCache[itemID]
    if hit ~= nil then return hit or nil end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not info then return nil end
    local name, _, _, _, _, _, _, _, _, _, v = info(itemID)
    if name == nil then return nil end
    if type(v) ~= "number" or (issecretvalue and issecretvalue(v)) then return nil end
    sellCache[itemID] = v > 0 and v or false
    return v > 0 and v or nil
end

-- Browse compares a craft with the buyout it displays. Routes can still use the market estimate.
function AH.BestSale(itemID, count, useBuyout)
    count = count or 1
    local p, source
    if useBuyout then
        local e = store().items[itemID]
        if e and e.min and not e.atr then p, source = e.min, e.n == 0 and "last" or "buyout" end
    end
    if not p then
        local value, _, _, provider = AH.Price(itemID)
        p, source = value, provider or "market"
    end
    local ah = p and p * count * 0.95
    local v = AH.VendorSell(itemID)
    local vendor = v and v * count
    if vendor and (not ah or vendor >= ah) then return vendor, "vendor", v, "vendor" end
    if ah then return ah, "ah", p, source end
    return nil
end

-- how many are up: "none up", or just the amount ("255 up") after a scan with gaps
function AH.CountText(itemID, short)
    local e = itemID and store().items[itemID]
    if not e then return nil end
    if e.atLeast then return (e.n or 0) .. " up" end
    if e.n == 0 then return "none up" end
    return nil
end

-- An item's daily prices are kept as one short text ("day:price;day:price", oldest first) rather
-- than a table for each item: thousands of items make that several megabytes lighter. Saves from
-- before this hold a table (e.days); both are read, and a scan rewrites what it touches.
local scratchDays = {}
local function readDays(e, into)
    wipe(into)
    if type(e.h) == "string" then
        for day, price in e.h:gmatch("(%d+):([%d%.]+)") do into[tonumber(day)] = tonumber(price) end
    elseif type(e.days) == "table" then
        for day, price in pairs(e.days) do into[day] = price end
    end
    return into
end
local order = {}
local function writeDays(e, from, now)
    wipe(order)
    for day in pairs(from) do
        if now - day < HISTORY_DAYS then order[#order + 1] = day end
    end
    table.sort(order)
    for i, day in ipairs(order) do order[i] = day .. ":" .. from[day] end
    e.h = #order > 0 and table.concat(order, ";") or nil
    e.days = nil
end
function AH.Average(itemID)
    local e = itemID and store().items[itemID]
    if not (e and (e.h or e.days)) then return nil end
    local now, sum, n = today(), 0, 0
    if type(e.h) == "string" then
        for day, price in e.h:gmatch("(%d+):([%d%.]+)") do
            if now - tonumber(day) < HISTORY_DAYS then sum, n = sum + tonumber(price), n + 1 end
        end
    else
        for day, price in pairs(e.days) do
            if now - day < HISTORY_DAYS then sum, n = sum + price, n + 1 end
        end
    end
    if n == 0 then return nil end
    return math.floor(sum / n + 0.5), n
end

-- materials every trade supplies vendor sells: threads, dyes, salt, flux, vials, wood and stock,
-- spices, water and milk. Their price is what a vendor asks unless the auction house is cheaper.
local VENDOR_SOLD = {
    [2320] = true, [2321] = true, [4291] = true, [8343] = true, [14341] = true,
    [2324] = true, [2325] = true, [2604] = true, [2605] = true, [4340] = true, [4341] = true,
    [4342] = true, [6260] = true, [6261] = true, [10290] = true,
    [4289] = true, [2880] = true, [3466] = true,
    [3371] = true, [3372] = true, [8925] = true, [18256] = true,
    [4470] = true, [11291] = true, [6217] = true, [4399] = true, [4400] = true,
    [2678] = true, [2692] = true, [3713] = true, [159] = true, [1179] = true,
}
AH.VENDOR_SOLD = VENDOR_SOLD
local function shopPrice(itemID)
    local learned = FojjiCoreDB and FojjiCoreDB.vendorPrices and FojjiCoreDB.vendorPrices[itemID]
    if learned then return learned end
    if not VENDOR_SOLD[itemID] then return nil end
    -- a vendor sells for four times what it pays for an item
    local D = Addon.ProfessionData
    local d = D and D.items and D.items[itemID]
    if d and d[3] and d[3] > 0 then return d[3] * 4 end
    local sell = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(itemID))
    if type(sell) == "number" and sell > 0 then return sell * 4 end
end
function AH.Value(itemID)
    local p = AH.Price(itemID)
    local v = shopPrice(itemID)
    if v and (not p or v <= p) then return v, "vendor" end
    if p then return p, "auction" end
    return nil
end

local function group(n)
    local s = tostring(n)
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
function AH.Money(copper, plain)
    if not copper then return "-" end
    copper = Addon.RoundCopper(copper)
    if plain then
        local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
        if g > 0 then return ("%sg %ds"):format(group(g), s) end
        if s > 0 then return c > 0 and ("%ds %dc"):format(s, c) or (s .. "s") end
        return c .. "c"
    end
    return Addon.Money(copper, 12, true, true, true)
end

function AH.Ago(t)
    if not t or t <= 0 then return "never" end
    local d = time() - t
    if d < 90 then return "just now" end
    if d < 3600 then return math.floor(d / 60) .. " min ago" end
    if d < 86400 * 2 then return math.floor(d / 3600) .. " h ago" end
    return math.floor(d / 86400) .. " days ago"
end

function AH.Seen(e)
    if not (e and e.atr and e.t) then return AH.Ago(e and e.t) end
    local days = today() - math.floor(e.t / 86400)
    if days < 1 then return "today" end
    return days == 1 and "yesterday" or days .. " days ago"
end

local merchant = CreateFrame("Frame")
merchant:RegisterEvent("MERCHANT_SHOW")
merchant:SetScript("OnEvent", function()
    if not GetMerchantNumItems then return end
    FojjiCoreDB.vendorPrices = FojjiCoreDB.vendorPrices or {}
    for i = 1, GetMerchantNumItems() or 0 do
        local price, quantity, numAvailable, extendedCost
        if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
            local info = C_MerchantFrame.GetItemInfo(i)
            if type(info) == "table" then
                price, quantity, numAvailable, extendedCost = info.price, info.stackCount, info.numAvailable, info.hasExtendedCost
            end
        elseif GetMerchantItemInfo then
            local _
            _, _, price, quantity, numAvailable, _, _, extendedCost = GetMerchantItemInfo(i)
        end
        local link = GetMerchantItemLink(i)
        local id = type(link) == "string" and not secret(link) and tonumber(link:match("item:(%d+)"))
        if id and type(price) == "number" and price > 0 and not extendedCost and (numAvailable or -1) < 0 then
            FojjiCoreDB.vendorPrices[id] = math.floor(price / math.max(1, quantity or 1) + 0.5)
        end
    end
end)

local scan
local listeners = {}
function AH.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end
AH.Changed = changed

local function modern() return C_AuctionHouse and C_AuctionHouse.ReplicateItems and C_AuctionHouse.GetNumReplicateItems end
local function legacy() return QueryAuctionItems and GetNumAuctionItems and GetAuctionItemInfo end
local function classicWindow()
    if not legacy() then return false end
    if not modern() then return true end
    local old = _G.AuctionFrame
    return old ~= nil and old.IsShown ~= nil and old:IsShown() == true
end

local saving
function AH.Scanning() return scan ~= nil or saving ~= nil end
function AH.Progress() if scan and scan.total and scan.total > 0 then return (scan.index - 1) / scan.total end return 0 end

local function group3(n)
    local t = tostring(math.floor(n or 0)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (t:gsub("^,", ""))
end
-- what the scan is doing right now, in a few words, and a longer line for tooltips
function AH.Phase()
    if saving and saving.atr then return "auctionator" end
    if saving then return "saving" end
    if not scan then return nil end
    if scan.retryAt or scan.retrying then return "retry" end
    if scan.total then return "reading" end
    return "waiting"
end
function AH.StatusText(long)
    local p = AH.Phase()
    if p == "auctionator" then
        return ("Auctionator  %s prices"):format(group3(saving.n))
    elseif p == "waiting" then
        local secs = math.floor(GetTime() - (scan.t0 or GetTime()))
        if long then return ("Waiting for the auction house. %ds of %ds elapsed."):format(secs, REPLY_WAIT) end
        return ("Waiting for the server  %ds"):format(secs)
    elseif p == "reading" then
        return ("Reading auctions  %s / %s"):format(group3(scan.index - 1), group3(scan.total))
    elseif p == "retry" then
        return ("Retrying %d auctions"):format(math.max(0, #(scan.retryList or scan.unread) - (scan.retryPos or 1) + 1))
    elseif p == "saving" then
        return ("Saving prices  %s / %s items"):format(group3(saving.n), group3(saving.of))
    end
    return ""
end

function AH.Wait()
    local left = (store().fullAt or 0) + FULL_WAIT - time()
    if classicWindow() and CanSendAuctionQuery then
        local _, all = CanSendAuctionQuery()
        if all then return 0 end
        return math.max(1, left)
    end
    return math.max(0, left)
end

local reader = CreateFrame("Frame")
reader:Hide()
local runner = CreateFrame("Frame")
local failed

-- Limit the number of entries as well as elapsed time, including on empty scans.
local function slice()
    local start, count = debugprofilestop(), 0
    return function()
        count = count + 1
        if count >= MAX_ROWS or debugprofilestop() - start >= READ_MS then
            coroutine.yield()
            start, count = debugprofilestop(), 0
        end
    end
end

local lastTell = 0
local function progress()
    local now = GetTime()
    if now - lastTell < 0.2 then return end
    lastTell = now
    changed()
end

local function giveBack(sc)
    if sc and sc.blizzard then pcall(sc.blizzard.RegisterEvent, sc.blizzard, "AUCTION_ITEM_LIST_UPDATE") end
end

local function finish(complete)
    local sc = scan
    scan = nil
    reader:Hide()
    giveBack(sc)
    if not (sc and sc.total) then changed() return end
    local s = store()
    local now, day, n = time(), today(), 0
    sc.retryList, sc.unread = nil, nil
    saving = { n = 0, of = sc.distinct or 0 }
    changed()
    local merge = coroutine.create(function()
        local yieldIfLong = slice()
        for id, price in pairs(sc.mins) do
            price = math.floor(price * 10 + 0.5) / 10
            local e = s.items[id] or {}
            -- some of this item's auctions weren't read: keep what was confirmed, flagged as a minimum,
            -- with the last full count alongside it as history (the real number could be lower)
            local count = sc.counts[id]
            -- unread rows that couldn't be named, or a scan stopped early, could hold more of any item
            if sc.unsure[id] or sc.unknownGap or not complete then
                if not e.atLeast then e.before = e.n end
                e.atLeast = true
            else
                e.atLeast, e.before = nil, nil
            end
            e.min, e.n, e.t, e.atr = price, count, now, nil
            local fair = AH.Fair(sc.low[id], count) or price
            local usual, seen = AH.Average(id)
            if usual and seen and seen >= 3 and fair > usual * 1.5 then fair = math.max(price, usual * 1.5) end
            fair = math.floor(fair * 10 + 0.5) / 10
            e.fair = fair > price and fair or nil
            if sc.names[id] then e.name = sc.names[id] end
            local days = readDays(e, scratchDays)
            if not days[day] or fair < days[day] then days[day] = fair end
            writeDays(e, days, day)
            keep(s, id, e)
            sc.low[id], sc.names[id] = nil, nil
            n = n + 1
            saving.n = n
            yieldIfLong()
        end
        -- items the game never sent keep their last count, and if some rows couldn't even be
        -- named, nothing is marked as none up and the scan doesn't count as a full one
        if complete and not sc.unknownGap then
            -- saves from before the packed form first, then the packed lines; an item not seen for
            -- FORGET_DAYS is dropped altogether
            local function unseen(id, e)
                if type(e) ~= "table" then return end
                if (e.t or 0) > 0 and now - e.t > FORGET_DAYS * 86400 then
                    drop(s, id)
                    return
                end
                local before = e.h
                if e.days or e.h then writeDays(e, readDays(e, scratchDays), day) end
                if e.n ~= 0 or e.atLeast or e.before or e.h ~= before or rawget(s.items, id) then
                    e.n, e.atLeast, e.before = 0, nil, nil
                    keep(s, id, e)
                end
            end
            for id, e in pairs(s.items) do
                if not sc.mins[id] and not sc.unsure[id] then unseen(id, e) end
                yieldIfLong()
            end
            for id in pairs(s.p) do
                if not sc.mins[id] and not sc.unsure[id] then unseen(id, s.items[id]) end
                yieldIfLong()
            end
            if (sc.missing or 0) == 0 then s.scanned = now else s.partial = now end
        elseif n > 0 then
            s.partial = now
        end
    end)
    runner:SetScript("OnUpdate", function(self)
        if inCombat() then return end
        local ok, err = coroutine.resume(merge)
        if coroutine.status(merge) ~= "dead" then progress() return end
        self:SetScript("OnUpdate", nil)
        saving = nil
        failed = not ok or not complete
        if not ok and Addon.Report then Addon.Report(err) end
        if Addon.Print then
            if not ok then
                Addon.Print("Could not save all auction prices.")
            elseif complete and sc.total == 0 then
                Addon.Print("Auction scan done: the auction house is empty.")
            elseif complete then
                local gaps = sc.missing or 0
                Addon.Print(("Auction scan done: %d auctions, prices for %d items%s."):format(sc.total, n,
                    gaps > 0 and (" (" .. gaps .. " auctions the game didn't send in time were left out)") or ""))
            else
                Addon.Print(("Auction scan stopped: %d of %d auctions read, prices updated for %d items. The rest keep their last prices."):format(sc.index - 1, sc.total, n))
            end
        end
        changed()
    end)
end

local function gap(i, itemID)
    if scan.retrying then
        scan.missing = (scan.missing or 0) + 1
        if itemID then scan.unsure[itemID] = true else scan.unknownGap = true end
    else
        scan.unread[#scan.unread + 1] = i
    end
end

local LOW_KEEP = 12
-- the cheapest listings of each item, kept as one flat list for the item (price, amount, price,
-- amount, ... cheapest first) so a scan of a hundred thousand auctions doesn't make a table for each
function AH.Keep(low, itemID, unit, count)
    local l = low[itemID]
    if not l then l = {} low[itemID] = l end
    local n = #l / 2
    if n >= LOW_KEEP and unit >= l[2 * n - 1] then return end
    local at = n + 1
    for j = 1, n do if unit < l[2 * j - 1] then at = j break end end
    for j = math.min(n, LOW_KEEP - 1), at, -1 do
        l[2 * j + 1], l[2 * j + 2] = l[2 * j - 1], l[2 * j]
    end
    l[2 * at - 1], l[2 * at] = unit, count
end

-- the price you'd pay for a fair share of what's up: lone cheap listings are passed over, so a few
-- undercut items don't set the price
function AH.Fair(l, total)
    if type(l) ~= "table" or #l == 0 then return nil end
    local n = #l / 2
    local mid = l[2 * math.ceil(n / 2) - 1]
    local need = math.max(5, math.ceil((total or 0) * 0.15))
    local have, last = 0, nil
    for j = 1, n do
        local unit = l[2 * j - 1]
        if unit >= mid * 0.5 then
            have, last = have + l[2 * j], unit
            if have >= need then return unit end
        end
    end
    return last
end

local function readOne(i)
    local name, count, buyout, itemID, all, _
    if scan.api == "modern" then
        name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID, all = C_AuctionHouse.GetReplicateItemInfo(i - 1)
    else
        name, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID, all = GetAuctionItemInfo("list", i)
    end
    -- a row the game hasn't filled in, or one with nothing readable in it, is a gap, not an empty slot
    -- "all" being false only means the item's name and details aren't cached yet; the price, stack and item are still good
    if type(itemID) ~= "number" or secret(itemID) then gap(i) return end
    if secret(buyout) or secret(count) or secret(all) or (all == false and (type(buyout) ~= "number" or type(count) ~= "number")) then
        gap(i, itemID)
        return
    end
    if type(itemID) == "number" and type(name) == "string" and not secret(name) and name ~= "" then scan.names[itemID] = name end
    if type(itemID) == "number" and type(buyout) == "number" and buyout > 0 and type(count) == "number" and count > 0 then
        local unit = buyout / count
        local m = scan.mins[itemID]
        if not m then scan.distinct = (scan.distinct or 0) + 1 end
        if not m or unit < m then scan.mins[itemID] = unit end
        scan.counts[itemID] = (scan.counts[itemID] or 0) + count
        if scan.low then AH.Keep(scan.low, itemID, unit, count) end
    end
end

reader:SetScript("OnUpdate", function()
    if not scan or not scan.total or inCombat() then return end
    local start = debugprofilestop()
    if scan.retryAt then
        if GetTime() < scan.retryAt then return end
        -- the second try at rows the game hadn't sent yet, a few milliseconds per frame like the first pass
        if not scan.retrying then
            scan.retrying, scan.retryList, scan.retryPos = true, scan.unread, 1
            scan.unread = {}
        end
        local list, pos = scan.retryList, scan.retryPos
        local last = math.min(#list, pos + MAX_ROWS - 1)
        while pos <= last do
            local ok = pcall(readOne, list[pos])
            if not ok then scan.errors = (scan.errors or 0) + 1 gap(list[pos]) end
            pos = pos + 1
            if debugprofilestop() - start >= READ_MS then break end
        end
        scan.retryPos = pos
        progress()
        if pos > #list then finish(true) end
        return
    end
    local i, last = scan.index, math.min(scan.total, scan.index + MAX_ROWS - 1)
    while i <= last do
        local ok = pcall(readOne, i)
        if not ok then scan.errors = (scan.errors or 0) + 1 gap(i) end
        i = i + 1
        if debugprofilestop() - start >= READ_MS then break end
    end
    scan.index = i
    progress()
    if scan.index > scan.total then
        if #scan.unread > 0 then scan.retryAt = GetTime() + 1.5 else finish(true) end
    end
end)

local function startReading(total)
    if not scan or scan.total or secret(total) or type(total) ~= "number" or total < 0 then return end
    scan.total, scan.index = total, 1
    if scan.total == 0 then finish(true) return end
    reader:Show()
end

local function stopWaiting(token)
    if not scan or scan.token ~= token or scan.total then return end
    giveBack(scan)
    scan, failed = nil, true
    if Addon.Print then Addon.Print("The auction house didn't send the scan. Try again later.") end
    changed()
end

local events = CreateFrame("Frame")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
pcall(events.RegisterEvent, events, "REPLICATE_ITEM_LIST_UPDATE")
pcall(events.RegisterEvent, events, "AUCTION_ITEM_LIST_UPDATE")
events:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_CLOSED" then
        if saving and saving.atr then saving.closed = true end
        if scan then
            if scan.total then finish(false) else
                giveBack(scan)
                scan, failed = nil, true
                reader:Hide()
                changed()
            end
        end
        return
    end
    if not scan or scan.total then return end
    if event == "REPLICATE_ITEM_LIST_UPDATE" and scan.api == "modern" then
        startReading(C_AuctionHouse.GetNumReplicateItems())
    elseif event == "AUCTION_ITEM_LIST_UPDATE" and scan.api == "legacy" then
        local batch, total = GetNumAuctionItems("list")
        if secret(batch) or secret(total) then return end
        if (batch or 0) > 0 and (batch or 0) >= (total or 0) then startReading(batch)
        elseif batch == 0 and total == 0 then startReading(0) end
    end
end)

local function fullScan()
    if scan or saving or inCombat() then return false end
    if AH.Wait() > 0 then
        if Addon.Print then Addon.Print(("The auction house allows a full scan again in %d min."):format(math.ceil(AH.Wait() / 60))) end
        return false
    end
    local s = store()
    local before = s.fullAt
    -- Retain only a token in the timeout, never the auction tables.
    local token = {}
    local sc = { token = token, mins = {}, counts = {}, low = {}, names = {}, unread = {}, unsure = {}, t0 = GetTime() }
    failed = false
    local ok
    if classicWindow() then
        sc.api = "legacy"
        scan = sc
        local browse = _G.AuctionFrameBrowse
        if browse and browse.UnregisterEvent then
            browse:UnregisterEvent("AUCTION_ITEM_LIST_UPDATE")
            sc.blizzard = browse
        end
        ok = pcall(QueryAuctionItems, "", nil, nil, 0, nil, nil, true, false, nil)
    elseif modern() then
        sc.api = "modern"
        scan = sc
        ok = pcall(C_AuctionHouse.ReplicateItems)
    else
        return false
    end
    if not ok then
        scan = nil
        giveBack(sc)
        s.fullAt = before
        if Addon.Print then Addon.Print("The auction house scan couldn't start. Try again in a moment.") end
        changed()
        return false
    end
    s.fullAt = time()
    C_Timer.After(REPLY_WAIT, function() stopWaiting(token) end)
    changed()
    return true
end

-- Auctionator exposes per-item prices and whole days, not listing counts or
-- scan times. Never interpret a missing price as an empty auction house.
local function readAuctionator(auto)
    local s, day = store(), today()
    local api = Auctionator.API.v1
    local job = { atr = true, n = 0 }
    saving, failed = job, false
    resetAuctionator()
    local import = coroutine.create(function()
        local yieldIfLong = slice()
        local seen = {}
        local function visit(id, name)
            if not seen[id] and type(id) == "number" then
                seen[id] = true
                local price, age = readPrice(api, id)
                if price and age == 0 then
                    local e = s.items[id] or {}
                    -- A same-day native scan has real stock and buyouts, and is more precise.
                    if (e.atr and e.n == nil) or math.max(e.t or 0, s.scanned or 0) < day * 86400 then
                        e.n, e.fair, e.before, e.atLeast = nil, nil, nil, nil
                        e.name, e.min, e.t, e.atr = e.name or name, price, day * 86400, true
                        local days = readDays(e, scratchDays)
                        if not days[day] or price < days[day] then days[day] = price end
                        writeDays(e, days, day)
                        keep(s, id, e)
                        job.n = job.n + 1
                    end
                end
            end
            yieldIfLong()
        end
        local d = Addon.ProfessionData
        if d and d.VisitPriceItems then d.VisitPriceItems(visit) end
        for id in pairs(s.items) do visit(id) end
        for id in pairs(s.p) do visit(id) end
    end)
    runner:SetScript("OnUpdate", function(self)
        if inCombat() then return end
        local ok, err = coroutine.resume(import)
        if coroutine.status(import) ~= "dead" then progress() return end
        self:SetScript("OnUpdate", nil)
        saving = nil
        if not ok and Addon.Report then Addon.Report(err) end
        if ok and job.n > 0 then
            s.atrAt, s.atrCount = time(), job.n
            if not auto and Addon.Print then Addon.Print(("Updated %s prices from Auctionator."):format(group3(job.n))) end
        else
            if not auto and not job.closed and fullScan() then return end
            failed = true
        end
        changed()
    end)
    changed()
    return true
end

function AH.Scan(forceFull)
    if AH.Scanning() or inCombat() then return false end
    if not forceFull and AH.HasAuctionator() then return readAuctionator(false) end
    return fullScan()
end

-- The public callback also fires for ordinary searches. Only bulk-read
-- prices after a list larger than one search page has finished processing.
local subscribed
local function subscribe()
    if subscribed or not AH.HasAuctionator() then return end
    local api = Auctionator.API.v1
    if type(api.RegisterForDBUpdate) ~= "function" then return end
    subscribed = pcall(api.RegisterForDBUpdate, "FojjiCore", function()
        resetAuctionator()
        if AH.Scanning() or inCombat() or not GetNumAuctionItems then return end
        local ok, batch, total = pcall(GetNumAuctionItems, "list")
        if ok and not secret(batch) and not secret(total) and type(batch) == "number"
            and batch > (NUM_AUCTION_ITEMS_PER_PAGE or 50) and batch == total then
            readAuctionator(true)
        end
    end)
end

local button
local ICON = "Interface\\AddOns\\FojjiCore\\textures\\UI\\ah-scan"

local SHEEN_W = 20

-- one screen pixel in this frame's units, so every edge lands on a whole pixel
local function onePixel(f)
    local sc = f:GetEffectiveScale()
    if not sc or sc <= 0 then return 1 end
    if PixelUtil and PixelUtil.GetNearestPixelSize then return PixelUtil.GetNearestPixelSize(1, sc, 1) end
    local _, h = GetPhysicalScreenSize()
    return (768 / (tonumber(h) or 768)) / sc
end
local function snap(v, px) return math.floor(v / px + 0.5) * px end

local function buildButton(frame)
    local K = Addon.UIKit
    local b = CreateFrame("Button", "FojjiCoreAuctionScanButton", UIParent)
    b:SetHeight(36)
    -- the FojjiCore tab's own surface and 1px border
    K.Surface(b, "header", 1, "border", 1)
    local function crisp(t)
        if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
        if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
        return t
    end
    local function tex(layer, sub)
        local t = crisp(b:CreateTexture(nil, layer, nil, sub))
        t:SetTexture(K.WHITE)
        return t
    end
    -- the icon's square, the size of the FojjiCore tab above, and a 1px rule after it
    b.cell = tex("BACKGROUND", 2)
    b.rule = tex("BORDER", 1)
    b.fill = tex("BACKGROUND", 3)
    b.line = tex("BORDER", 2)
    -- a band of light that sweeps across once, clipped to the button
    local c = CreateFrame("Frame", nil, b)
    c:SetAllPoints()
    if c.SetClipsChildren then c:SetClipsChildren(true) end
    local sf = CreateFrame("Frame", nil, c)
    sf:SetAllPoints()
    sf:SetAlpha(0)
    local function band(a1, a2)
        local t = sf:CreateTexture(nil, "ARTWORK")
        t:SetTexture(K.WHITE)
        t:SetBlendMode("ADD")
        t:SetSize(SHEEN_W / 2, 36)
        if t.SetGradient and CreateColor then t:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, a1), CreateColor(1, 1, 1, a2))
        else t:SetVertexColor(1, 1, 1, 0.05) end
        return t
    end
    b.sheenL, b.sheenR = band(0, 0.10), band(0.10, 0)
    b.sheenL:SetPoint("LEFT", b, "LEFT", -SHEEN_W, 0)
    b.sheenR:SetPoint("LEFT", b.sheenL, "RIGHT")
    local over = CreateFrame("Frame", nil, b)
    over:SetAllPoints()
    over:SetFrameLevel(c:GetFrameLevel() + 2)
    b.icon = crisp(over:CreateTexture(nil, "OVERLAY"))
    b.icon:SetTexture(ICON)
    b.text = K.T(over, 13, "white", "LEFT", true)
    b.text:SetWordWrap(false)
    b.flash = over:CreateTexture(nil, "OVERLAY", nil, 7)
    b.flash:SetTexture(K.WHITE)
    b.flash:SetBlendMode("ADD")
    b.flash:SetAllPoints()
    b.flash:SetAlpha(0)
    b.status = K.T(b, 11, "dim", "LEFT", true)
    b.status:SetWordWrap(false)

    -- every whole-pixel size and offset, worked out again when the scale changes
    function b:Lay()
        local px = onePixel(self)
        self.px = px
        local h = snap(36, px)
        self:SetHeight(h)
        local cell = h
        self.cell:ClearAllPoints()
        self.cell:SetPoint("TOPLEFT", px, -px)
        self.cell:SetSize(cell - 2 * px, h - 2 * px)
        self.rule:ClearAllPoints()
        self.rule:SetPoint("TOPLEFT", cell - px, -px)
        self.rule:SetSize(px, h - 2 * px)
        local isz = snap(20, px)
        local inset = snap((cell - isz) / 2, px)
        self.icon:SetSize(isz, isz)
        self.iconAt = inset
        self.fill:ClearAllPoints()
        self.fill:SetPoint("TOPLEFT", cell, -px)
        self.fill:SetHeight(h - 2 * px)
        self.line:ClearAllPoints()
        self.line:SetPoint("BOTTOMLEFT", cell, px)
        self.line:SetHeight(px)
        self.textAt = cell + snap(10, px)
        self.cellW = cell
        self.layScale = self:GetEffectiveScale()
    end

    local function alphaGroup(region, from, to, dur, loop)
        local ag = region:CreateAnimationGroup()
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(from) a:SetToAlpha(to) a:SetDuration(dur)
        if a.SetSmoothing then a:SetSmoothing(loop and "IN_OUT" or "OUT") end
        if loop then ag:SetLooping("BOUNCE") end
        return ag
    end
    do
        local ag = sf:CreateAnimationGroup()
        local hold = ag:CreateAnimation("Alpha")
        hold:SetFromAlpha(1) hold:SetToAlpha(1) hold:SetDuration(0.6)
        local move = ag:CreateAnimation("Translation")
        move:SetDuration(0.6)
        if move.SetSmoothing then move:SetSmoothing("IN_OUT") end
        b.sheenMove = move
        ag:SetScript("OnFinished", function() sf:SetAlpha(0) end)
        ag:SetScript("OnStop", function() sf:SetAlpha(0) end)
        b.sheenAG = ag
    end
    b.pulseAG = alphaGroup(b.icon, 1, 0.55, 0.8, true)
    b.breatheAG = alphaGroup(b.fill, 0.6, 1, 0.9, true)
    b.flashAG = alphaGroup(b.flash, 0.25, 0, 0.45)
    b.flashAG:SetScript("OnFinished", function() b.flash:SetAlpha(0) end)
    function b:Sheen()
        if self.sheenAG:IsPlaying() then return end
        self.sheenMove:SetOffset((self:GetWidth() or 100) + SHEEN_W * 2, 0)
        sf:SetAlpha(1)
        self.sheenAG:Play()
    end
    b:SetScript("OnHide", function(self)
        for _, ag in ipairs({ self.sheenAG, self.pulseAG, self.breatheAG, self.flashAG }) do ag:Stop() end
        self.state = nil
    end)

    b:SetScript("OnClick", function(self) if self.state == "ready" then AH.Scan(IsShiftKeyDown and IsShiftKeyDown()) end end)
    b:SetScript("OnMouseDown", function(self) if self.state == "ready" then self.down = true self:Paint(true) end end)
    b:SetScript("OnMouseUp", function(self) self.down = nil self:Paint(true) end)
    b:SetScript("OnEnter", function(self)
        self.hover = true
        self:Paint(true)
        if self.state == "ready" then self:Sheen() end
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Scan prices", 1, 1, 1)
        local wait = AH.Wait()
        if AH.Scanning() then
            GameTooltip:AddLine(AH.StatusText(true), 0.85, 0.87, 0.9, true)
        else
            if AH.HasAuctionator() then
                GameTooltip:AddLine("Uses today's Auctionator prices when available.", 0.85, 0.87, 0.9, true)
                if wait <= 0 then GameTooltip:AddLine("Shift-click for a full scan with stock counts.", 1, 0.82, 0.48, true) end
            elseif wait <= 0 then
                GameTooltip:AddLine("Checks current buyouts and stock.", 0.85, 0.87, 0.9)
            end
            if wait > 0 then GameTooltip:AddLine(("Next full scan in %d min."):format(math.ceil(wait / 60)), 1, 0.5, 0.5) end
        end
        GameTooltip:AddLine("Last FojjiCore scan: " .. AH.Ago(AH.LastScan()), 0.6, 0.62, 0.66)
        if AH.AuctionatorLatest() then GameTooltip:AddLine("Auctionator import: " .. AH.Ago(AH.AuctionatorLatest()), 0.6, 0.62, 0.66) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self.hover, self.down = nil, nil self:Paint(true) if GameTooltip then GameTooltip:Hide() end end)

    local function fit(self, label, widest)
        local px = self.px or 1
        self.text:SetText(widest or label)
        local w = math.ceil(self.text:GetStringWidth() or 40)
        self.text:SetText(label)
        w = math.max(w, math.ceil(self.text:GetStringWidth() or 40))
        self:SetWidth(snap(self.textAt + w + 14, px))
    end
    function b:Paint(force)
        if self.layScale ~= self:GetEffectiveScale() then self:Lay() self.label = nil force = true end
        local wait = AH.Wait()
        local busy = AH.Scanning()
        local phase = AH.Phase()
        local now = GetTime()
        -- a scan that just ended: a flash, then "Done" for a moment
        if self.wasBusy and not busy and not failed then
            self.doneUntil = now + 1.5
            self.flash:SetAlpha(0.25)
            self.flashAG:Play()
        end
        self.wasBusy = busy
        local state
        if busy then state = (phase == "reading" or phase == "waiting") and "scanning" or "saving"
        elseif self.doneUntil and now < self.doneUntil then state = "done"
        elseif wait > 0 and not AH.HasAuctionator() then state = "cooldown"
        else state = "ready" end
        local was = self.state
        self.state = state

        local label, widest
        if state == "scanning" then
            label = phase == "reading" and ("Scanning " .. math.floor(AH.Progress() * 100) .. "%") or "Waiting..."
            widest = "Scanning 100%"
        elseif state == "saving" then
            label = phase == "auctionator" and "Importing..." or phase == "saving" and "Saving..." or "Finishing..."
            widest = "Finishing..."
        elseif state == "done" then
            label = "Done"
        elseif state == "cooldown" then
            label = wait >= 60 and ("Scan " .. math.ceil(wait / 60) .. "m") or ("Scan " .. math.ceil(wait) .. "s")
            widest = "Scan 15m"
        else
            label = wait > 0 and "Auctionator" or "Scan"
        end
        if label ~= self.label or state ~= was then
            self.label = label
            fit(self, label, widest)
        end
        if state == was and not force and state ~= "scanning" and state ~= "saving" and state ~= "cooldown" then return end

        local px = self.px or 1
        local r, g, bl = K.C("accent")
        local lum = 0.2126 * r + 0.7152 * g + 0.0722 * bl
        local lift = lum < 0.25 and 1.5 or 1
        local live = state ~= "cooldown"
        local hot = self.hover and state == "ready"
        -- the border: the accent, softer until hovered; plain while waiting
        if live then self.bd:Set("accent", math.min(1, (hot and 1 or (state == "ready" or state == "done") and 0.6 or 0.4) * lift))
        else self.bd:Set("border", 1) end
        if live then self.cell:SetVertexColor(r, g, bl, math.min(1, (hot and 0.24 or 0.14) * lift))
        else self.cell:SetVertexColor(1, 1, 1, 0.03) end
        self.rule:SetVertexColor(r, g, bl, live and 0.35 or 0)
        if not live then self.rule:SetVertexColor(K.C("border")) end
        -- progress: a faint fill behind the label and a 1px line along the bottom
        local inner = self:GetWidth() - self.cellW - px
        local pct
        if state == "scanning" then pct = phase == "reading" and AH.Progress() or 0
        elseif state == "saving" then pct = 1 end
        if pct then
            self.fill:Show() self.line:Show()
            self.fill:SetVertexColor(r, g, bl, 0.16)
            self.fill:SetWidth(math.max(px, snap(inner * pct, px)))
            self.line:SetVertexColor(r, g, bl, 1)
            self.line:SetWidth(math.max(px, snap(inner * pct, px)))
        else
            self.fill:Hide() self.line:Hide()
        end
        if state == "saving" then if not self.breatheAG:IsPlaying() then self.breatheAG:Play() end else self.breatheAG:Stop() end
        if state == "scanning" then if not self.pulseAG:IsPlaying() then self.pulseAG:Play() end else self.pulseAG:Stop() end
        self.icon:SetDesaturated(not live)
        if not self.pulseAG:IsPlaying() then self.icon:SetAlpha(live and 1 or 0.4) end
        if not live then self.text:SetTextColor(0.42, 0.44, 0.47)
        elseif state == "done" then self.text:SetTextColor(r, g, bl)
        else self.text:SetTextColor(1, 1, 1) end
        local dy = self.down and -px or 0
        self.icon:ClearAllPoints()
        self.icon:SetPoint("TOPLEFT", self.iconAt, -self.iconAt + dy)
        self.text:ClearAllPoints()
        self.text:SetPoint("LEFT", self, "LEFT", self.textAt, dy)
        -- the longer status beside it, or under it when there's no room on the right
        self.status:SetText((state == "scanning" or state == "saving") and AH.StatusText() or "")
        self.status:ClearAllPoints()
        local right = (self:GetRight() or 0) + 8 + (self.status:GetStringWidth() or 0)
        if right > (UIParent:GetRight() or right) then self.status:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 0, -4)
        else self.status:SetPoint("LEFT", self, "RIGHT", 8, 0) end
        if state == "ready" and (was == "cooldown" or was == nil) then self:Sheen() end
    end
    b:Lay()
    AH.OnChange(function() if b:IsVisible() then b:Paint() end end)
    K.paint(function() if b:IsVisible() then b:Paint(true) end end)
    local tick = 0
    b:SetScript("OnUpdate", function(self, dt)
        tick = tick + dt
        if tick < (AH.Scanning() and 0.2 or 1) then return end
        tick = 0
        self:Place()
        self:Paint()
    end)
    function b:Place()
        -- top right, outside the window, under the FojjiCore tab: the same spot whatever skin the window has
        if self.at == self.host then return end
        self.at = self.host
        self:ClearAllPoints()
        local tab = _G.FojjiCoreProfessionsTab
        if tab and tab:IsShown() then self:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", 0, -4)
        else self:SetPoint("TOPLEFT", self.host, "TOPRIGHT", 2, -44) end
    end
    return b
end

local function placeButton()
    local frame = _G.AuctionHouseFrame or _G.AuctionFrame
    if not frame or not frame:IsShown() or not Addon.UIKit then return end
    if not button then button = buildButton(frame) end
    -- above the window's own art, and gone with it
    button.host = frame
    button:SetParent(UIParent)
    button:SetFrameStrata("HIGH")
    button:SetFrameLevel(50)
    if not button.hooked then
        button.hooked = true
        frame:HookScript("OnHide", function() button:Hide() end)
    end
    button.at = nil
    button:Place()
    button:Show()
    button:Paint(true)
end
AH._place, AH._button = placeButton, function() return button end
local show = CreateFrame("Frame")
show:RegisterEvent("AUCTION_HOUSE_CLOSED")
show:RegisterEvent("AUCTION_HOUSE_SHOW")
show:SetScript("OnEvent", function(_, event)
    resetAuctionator()
    if event == "AUCTION_HOUSE_CLOSED" then if button then button:Hide() end return end
    subscribe()
    for _, t in ipairs({ 0, 0.5 }) do C_Timer.After(t, placeButton) end
end)

-- What an uncommon or rare weapon or armour piece disenchants into on Forever, by the level needed to
-- equip it (wow-professions.com): up to that level, dust (count), essence (count), shard
local DE = {
    { 10, 10940, 1.5, 10938, 1.5, nil },
    { 15, 10940, 2.5, 10939, 1.5, 10978 },
    { 20, 10940, 5, 10998, 1.5, 10978 },
    { 25, 11083, 1.5, 11082, 1.5, 11084 },
    { 30, 11083, 3.5, 11134, 1.5, 11138 },
    { 35, 11137, 1.5, 11135, 1.5, 11139 },
    { 40, 11137, 3.5, 11174, 1.5, 11177 },
    { 45, 11176, 1.5, 11175, 1.5, 11178 },
    { 50, 11176, 3.5, 16202, 1.5, 14343 },
    { 55, 16204, 1.5, 16203, 1.5, 14344 },
    { 60, 16204, 3.5, 16203, 2, 14344 },
}
local NO_DE = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true,
    INVTYPE_AMMO = true, INVTYPE_NON_EQUIP_IGNORE = true }

-- The game's localised restriction overrides the usual rules for that equipment slot.
function AH.CanDisenchant(itemID, classID, slot, link, tip)
    if secret(itemID) or secret(classID) or secret(slot) or secret(link) then return false end
    if (classID ~= 2 and classID ~= 4) or not slot or slot == "" or NO_DE[slot] then return false end
    local marker = ITEM_DISENCHANT_NOT_DISENCHANTABLE
    if type(marker) ~= "string" or marker == "" then return true end
    local ok, data
    if tip and tip.GetTooltipData then ok, data = pcall(tip.GetTooltipData, tip) end
    if not (ok and data and data.lines) and C_TooltipInfo then
        if type(link) == "string" and C_TooltipInfo.GetHyperlink then
            ok, data = pcall(C_TooltipInfo.GetHyperlink, link)
        elseif C_TooltipInfo.GetItemByID then
            ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
        end
    end
    if ok and data and data.lines then
        for _, line in ipairs(data.lines) do
            local left, right = line.leftText, line.rightText
            if secret(left) or secret(right) then return false end
            if (type(left) == "string" and left:find(marker, 1, true))
                or (type(right) == "string" and right:find(marker, 1, true)) then return false end
        end
    end
    return true
end
-- the average an item fetches when disenchanted, from the auction prices of what it gives; nil when it
-- can't be disenchanted or its dust and essence have no price. Epics aren't counted.
function AH.DisenchantValue(itemID, link, tip)
    if type(itemID) ~= "number" or secret(itemID) then return nil end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if not info then return nil end
    local _, itemLink, quality, _, req, _, _, _, slot, _, _, classID = info(itemID)
    if secret(quality) or secret(req) or secret(link) then return nil end
    if not quality or (quality ~= 2 and quality ~= 3) then return nil end
    if not AH.CanDisenchant(itemID, classID, slot, link or itemLink, tip) then return nil end
    local row
    for _, r in ipairs(DE) do if (req or 0) <= r[1] then row = r break end end
    if not row then return nil end
    local function price(id) return id and AH.Price(id) or nil end
    if quality == 3 then
        local p = price(row[6])
        return p and math.floor(p + 0.5) or nil
    end
    local weapon = classID == 2
    local dust, ess, shard = 0.75, 0.20, row[6] and 0.05 or 0
    if not row[6] then dust = 0.80 end
    if weapon then dust, ess = ess, row[6] and 0.75 or 0.80 end
    local pd, pe, ps = price(row[2]), price(row[4]), price(row[6])
    if not (pd and pe) then return nil end
    local total = dust * row[3] * pd + ess * row[5] * pe + (ps and shard * ps or 0)
    if total <= 0 then return nil end
    return math.floor(total + 0.5)
end

if Addon.Tooltips then
    local TT = Addon.Tooltips
    TT.Register({ key = "ahPrice", group = "Items", order = 10, kind = "item", default = true,
        label = "Show the auction price (from your last scan)",
        add = function(tooltip, item)
            local price, n, t = AH.Price(item.id)
            if not price then return end
            return TT.Line(tooltip, "Auction", AH.Money(price))
        end })
    TT.Register({ key = "ahHistory", group = "Items", order = 11, kind = "item", default = false,
        label = "Show the 7-day average auction price",
        add = function(tooltip, item)
            local avg, days = AH.Average(item.id)
            if not avg or (days or 0) < 2 then return end
            return TT.Line(tooltip, ("Auction, %d-day average"):format(days), AH.Money(avg))
        end })
    TT.Register({ key = "deValue", group = "Items", order = 12, kind = "item", default = true,
        label = "Show the disenchant value",
        add = function(tooltip, item)
            local v = AH.DisenchantValue(item.id, item.link, tooltip)
            if not v then return end
            return TT.Line(tooltip, "Disenchant", AH.Money(v))
        end })
end

-- Saves from before the packed form: a few hundred items are packed each frame, a little after
-- login and out of combat, until none are left. Returns how many are still to do.
function AH.Migrate(limit, s)
    s = s or store()
    local done = 0
    for id, e in pairs(s.items) do
        if type(e) == "table" then
            if e.days then writeDays(e, readDays(e, scratchDays), today()) end
            keep(s, id, e)
        else
            rawset(s.items, id, nil)
        end
        done = done + 1
        if done >= (limit or 200) then break end
    end
    local left = next(s.items) ~= nil
    if not left and done > 0 then
        -- a fresh table, so the room the old entries took is given back
        s.items = {}
        attach(s)
    end
    return left
end

-- Prices saved for other realms (and for this realm under a name it no longer has) can't be brought
-- up to date from here. They are packed the same way, and let go once nothing has been scanned
-- there for ORPHAN_DAYS.
local ORPHAN_DAYS = 30
local function lastSeen(s)
    local t = math.max(tonumber(s.scanned) or 0, tonumber(s.partial) or 0, tonumber(s.fullAt) or 0)
    if t > 0 then return t end
    for _, e in pairs(type(s.items) == "table" and s.items or {}) do
        if type(e) == "table" and type(e.t) == "number" and e.t > t then t = e.t end
    end
    for _, line in pairs(type(s.p) == "table" and s.p or {}) do
        local seen = type(line) == "string" and tonumber(line:match("^%S+ %S+ %S+ (%S+)"))
        if seen and seen > t then t = seen end
    end
    return t
end
local function settled()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return (faction == "Alliance" or faction == "Horde") and type(GetRealmName and GetRealmName()) == "string"
end
-- true while another realm's prices are still being packed
function AH.Tidy(limit)
    local all = FojjiCoreDB and FojjiCoreDB.auctions
    if type(all) ~= "table" or not settled() then return false end
    local mine = store()
    for key, s in pairs(all) do
        if s ~= mine then
            if type(s) ~= "table" or time() - lastSeen(s) > ORPHAN_DAYS * 86400 then
                all[key] = nil
            elseif type(s.items) == "table" and next(s.items) ~= nil then
                attach(s)
                AH.Migrate(limit, s)
                return true
            end
        end
    end
    return false
end
do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    local wait = 0
    local function step(self, dt)
        wait = wait + (dt or 0)
        if wait < 5 then return end
        if InCombatLockdown and InCombatLockdown() then return end
        if scan or saving then return end
        local ok, left = pcall(AH.Migrate, 200)
        if ok and not left then ok, left = pcall(AH.Tidy, 200) end
        if not ok or not left then self:SetScript("OnUpdate", nil) end
    end
    f:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        local mine = store()
        local work = next(mine.items) ~= nil
        for _, s in pairs(FojjiCoreDB.auctions) do if s ~= mine then work = true end end
        if work then self:SetScript("OnUpdate", step) end
    end)
end
