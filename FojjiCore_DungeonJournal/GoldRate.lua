local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

-- Gold per hour, shown as a section of the Group XP window (just for you, nothing is shared).
-- It counts the gold you gain and spend while you play; time logged out isn't counted.
-- Only PLAYER_MONEY is listened to; while the section is on screen its numbers are
-- refreshed every few seconds (text only, the window isn't rebuilt).
local Gold = {}
FDJ.GoldRate = Gold
Addon.GoldRate = Gold

local TICK = 10
local RUNS_KEPT = 200
local events = CreateFrame("Frame")
local ticker
local last
local liveSince
local runSince

local function readable(v) return not (issecretvalue and issecretvalue(v)) end
local function money()
    local m = GetMoney and GetMoney()
    if m == nil or not readable(m) or type(m) ~= "number" then return nil end
    return m
end

local function store()
    local c = FDJ.char
    if not c then return nil end
    if type(c.goldRate) ~= "table" then c.goldRate = { earned = 0, spent = 0, secs = 0 } end
    return c.goldRate
end

-- today, by the realm's own clock: a new day starts at the server's midnight
-- asked of the game at most once a second: the panel needs it many times for each refresh
local dayKey, dayAt
local function serverDay()
    local now = GetTime and math.floor(GetTime())
    if dayKey and now and now == dayAt then return dayKey end
    local key
    if C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime then
        local ok, t = pcall(C_DateAndTime.GetCurrentCalendarTime)
        if ok and type(t) == "table" and t.year and t.month and t.monthDay then
            key = t.year * 10000 + t.month * 100 + t.monthDay
        end
    end
    key = key or tonumber(date("%Y%m%d"))
    dayKey, dayAt = key, now
    return key
end
-- what today has brought: kept apart from the session, so a reset doesn't clear it.
-- A finished day goes into s.days, newest first, so earlier days can be looked back on.
local DAYS_KEPT = 30
local function today(s)
    local key = serverDay()
    if type(s.day) ~= "table" or s.day.key ~= key then
        local old = s.day
        if type(old) == "table" and old.key and ((old.secs or 0) >= 60 or (old.earned or 0) > 0 or (old.spent or 0) > 0) then
            if type(s.days) ~= "table" then s.days = {} end
            table.insert(s.days, 1, old)
            for i = #s.days, DAYS_KEPT + 1, -1 do s.days[i] = nil end
        end
        s.day = { key = key, earned = 0, spent = 0, secs = 0, items = {} }
    end
    return s.day
end
Gold.Today = function()
    local s = store()
    return s and today(s) or nil
end

local function bank(s)
    if liveSince then
        local gone = GetTime() - liveSince
        s.secs = (s.secs or 0) + gone
        local d = today(s)
        d.secs = (d.secs or 0) + gone
        liveSince = GetTime()
    end
    if s.run and runSince then
        s.run.secs = (s.run.secs or 0) + (GetTime() - runSince)
        runSince = GetTime()
    end
end

-- money moved by hand (trades, the guild bank) isn't income or spending
local function transfer()
    return (TradeFrame and TradeFrame:IsShown()) or (GuildBankFrame and GuildBankFrame:IsShown()) or false
end

-- while looted items are already counted, gold from selling them would count twice:
-- money you get at a vendor (items counted) or from the mailbox (auction price on) is skipped
local function doubleCount()
    local items = FDJ:Option("goldVendor") or FDJ:Option("goldAH")
    if items and MerchantFrame and MerchantFrame:IsShown() then return true end
    if FDJ:Option("goldAH") and MailFrame and MailFrame:IsShown() then return true end
    return false
end

-- where money came from or went: worked out from what's open (or just happened) when it changes
local recent = {}
local looting = false
local function just(key, secs) return recent[key] and GetTime() - recent[key] <= (secs or 2) end
local function shown(name) local f = _G[name] return f and f.IsShown and f:IsShown() end
local function gainKind()
    if looting or just("money", 1.5) or just("lootclosed", 1.5) then return "loot" end
    if just("quest", 3) or shown("QuestFrame") then return "quest" end
    if shown("MerchantFrame") then return "vendor" end
    if shown("MailFrame") then return "mail" end
    return "other"
end
local function spendKind()
    if just("repair", 2) then return "repair" end
    if shown("MerchantFrame") then return "buy" end
    if shown("ClassTrainerFrame") or just("trainer", 2) then return "training" end
    if shown("TaxiFrame") or shown("FlightMapFrame") or just("taxi", 3) then return "flight" end
    if shown("AuctionHouseFrame") or shown("AuctionFrame") then return "auction" end
    if shown("MailFrame") then return "mail" end
    return "other"
end
local function add(t, key, v) t[key] = (t[key] or 0) + v end
if hooksecurefunc then
    if RepairAllItems then hooksecurefunc("RepairAllItems", function() recent.repair = GetTime() end) end
    if TakeTaxiNode then hooksecurefunc("TakeTaxiNode", function() recent.taxi = GetTime() end) end
    if BuyTrainerService then hooksecurefunc("BuyTrainerService", function() recent.trainer = GetTime() end) end
end

local function capped()
    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
    local lv = UnitLevel and UnitLevel("player")
    return readable(lv) and type(lv) == "number" and lv >= cap
end

-- one coin only: gold from 1 gold up, silver under that, copper under 1 silver, with its coin icon
local COIN = { gold = "UI-GoldIcon", silver = "UI-SilverIcon", copper = "UI-CopperIcon" }
local function icon(kind, size)
    size = size or 14
    return ("|TInterface\\MoneyFrame\\%s:%d:%d:2:0|t"):format(COIN[kind], size, size)
end
local function group3(n)
    local out = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
-- the same amounts are written out again and again as the panel refreshes: the last few hundred are kept
local coinText, coinCount = {}, 0
function Gold.Coins(c, size)
    c = math.floor(math.max(0, c or 0) + 0.5)
    local bySize = coinText[size or 0]
    if not bySize then bySize = {} coinText[size or 0] = bySize end
    local text = bySize[c]
    if text then return text end
    if c >= 10000 then text = group3(math.floor(c / 10000)) .. icon("gold", size)
    elseif c >= 100 then text = math.floor(c / 100) .. icon("silver", size)
    else text = c .. icon("copper", size) end
    if c ~= c then return text end
    if coinCount >= 400 then
        for _, t in pairs(coinText) do wipe(t) end
        coinCount = 0
    end
    bySize[c], coinCount = text, coinCount + 1
    return text
end

function Gold.Clock(sec)
    sec = math.max(0, math.floor(sec or 0))
    return ("%dh %02dm"):format(sec / 3600, (sec % 3600) / 60)
end

-- looted items can be counted too: at the price a vendor pays, at the auction price, or both
-- (then items with an auction price use it, and the rest use the vendor price)
function Gold.VendorOn() return FDJ:Option("goldVendor") and true or false end
function Gold.AHOn() return FDJ:Option("goldAH") and Addon.Auctions ~= nil and true or false end
function Gold.ItemsOn() return Gold.VendorOn() or Gold.AHOn() end

-- what a vendor pays never changes, so the game is asked once for each item (false: it can't be sold)
local sellKnown = {}
local function sellPrice(id)
    local hit = sellKnown[id]
    if hit ~= nil then return hit or nil end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local v = info and select(11, info(id))
    if type(v) ~= "number" or not readable(v) then
        if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
        return nil
    end
    if id ~= nil then sellKnown[id] = v > 0 and v or false end
    return v > 0 and v or nil
end

-- what the looted items are worth right now (auction prices change with each scan)
-- a sensible auction price for valuing loot: the lowest listing, but no higher than the usual
-- price of the last few days (one odd listing shouldn't make a green worth 47 gold), and only
-- from a scan in the last two weeks
local STALE = 14 * 86400
-- one refresh of the panel asks for the same prices many times over: each is worked out once, then
-- kept for a few seconds or until the auction prices change (false: no price)
local AH_KEEP = 10
local ahKnown, ahAt, ahHooked = {}, 0, false
local function auctionPrice(id)
    local AH = Addon.Auctions
    if not (AH and AH.Price) then return nil end
    if not ahHooked and AH.OnChange then
        ahHooked = true
        AH.OnChange(function() wipe(ahKnown) end)
    end
    local now = GetTime()
    if now - ahAt > AH_KEEP or now < ahAt then
        wipe(ahKnown)
        ahAt = now
    end
    local hit = id ~= nil and ahKnown[id]
    if hit ~= nil and id ~= nil then return hit or nil end
    local p, _, t = AH.Price(id)
    if p and p > 0 and not (t and t > 0 and time() - t > STALE) then
        local avg = AH.Average and AH.Average(id)
        if avg and avg > 0 and avg < p then p = avg end
        p = p * 0.95
    else
        p = nil
    end
    if id ~= nil then ahKnown[id] = p or false end
    return p
end
local function priceOf(id)
    local AH = Gold.AHOn() and Addon.Auctions
    local p = AH and AH.Price(id)
    if p then return p * 0.95 end
    if Gold.VendorOn() then return sellPrice(id) end
    return nil
end
-- an item's worth for the loot list: auction price after the cut when you have one, else what a vendor pays
local function shownPrice(id)
    -- the auction price only when you've turned it on; otherwise (or without one) the vendor price
    if Gold.AHOn() then
        local p = auctionPrice(id)
        if p then return p, "ah" end
    end
    local v = sellPrice(id)
    return v, v and "vendor" or nil
end
-- the looted items at vendor price, and at auction price (only items the scan has a price for)
local function splitValue(items)
    local vendor, auction = 0, 0
    for id, n in pairs(items or {}) do
        local v = sellPrice(id)
        if v then vendor = vendor + v * n end
        local p = auctionPrice(id)
        if p then auction = auction + p * n end
    end
    return vendor, auction
end
local function itemsValue(s)
    if not (s.items and Gold.ItemsOn()) then return 0 end
    local ah = Gold.AHOn()
    local vendor = Gold.VendorOn()
    local total = 0
    for id, n in pairs(s.items) do
        local p = ah and auctionPrice(id)
        if p then total = total + p * n
        elseif vendor then
            local v = sellPrice(id)
            if v then total = total + v * n end
        end
    end
    return total
end

-- earlier days, newest first: { key, earned, items, spent, secs, net, rate, all }, where all is the
-- day's net across every character on this account
function Gold.Days(limit)
    local s = store()
    if not s then return {} end
    today(s)
    local totals = {}
    for _, c in pairs(FDJ.db and FDJ.db.chars or {}) do
        local g = type(c) == "table" and c.goldRate
        local list = type(g) == "table" and type(g.days) == "table" and g.days or {}
        local cur = type(g) == "table" and g.day
        local function count(d)
            if type(d) == "table" and d.key then
                totals[d.key] = (totals[d.key] or 0) + (d.earned or 0) + itemsValue(d) - (d.spent or 0)
            end
        end
        for _, d in ipairs(list) do count(d) end
        if g ~= s then count(cur) end
    end
    local out = {}
    for i, d in ipairs(type(s.days) == "table" and s.days or {}) do
        if limit and i > limit then break end
        local items = itemsValue(d)
        local gained = (d.earned or 0) + items
        out[#out + 1] = { key = d.key, earned = d.earned or 0, items = Gold.ItemsOn() and items or nil, spent = d.spent or 0,
            secs = d.secs or 0, net = gained - (d.spent or 0), rate = (d.secs or 0) >= 60 and gained / d.secs * 3600 or nil,
            all = totals[d.key] }
    end
    return out
end
-- today's net across every character on this account
function Gold.TodayAll()
    local key = serverDay()
    local total, n = 0, 0
    for _, c in pairs(FDJ.db and FDJ.db.chars or {}) do
        local g = type(c) == "table" and c.goldRate
        local d = type(g) == "table" and g.day
        if type(d) == "table" and d.key == key then
            total = total + (d.earned or 0) + itemsValue(d) - (d.spent or 0)
            n = n + 1
        end
    end
    return total, n
end

-- when the last auction scan was, for the GPH panel
function Gold.ScanAgo()
    local AH = Addon.Auctions
    if not (AH and AH.Store and AH.Ago) then return nil end
    local t = AH.LastScan and AH.LastScan() or AH.Store().scanned
    if not t or t <= 0 then return "no scan yet" end
    return AH.Ago(t)
end

-- { earned, items, spent, secs, rate } for this character since the last reset
function Gold.Data()
    local s = store()
    if s then bank(s) else s = { earned = 0, spent = 0, secs = 0 } end
    local secs = s.secs or 0
    local items = itemsValue(s)
    local gained = (s.earned or 0) + items
    local out = {
        earned = s.earned or 0,
        items = Gold.ItemsOn() and items or nil,
        spent = s.spent or 0,
        secs = secs,
        rate = secs >= 60 and gained / secs * 3600 or nil,
        money = money(),
        vendorValue = Gold.VendorOn() and select(1, splitValue(s.items)) or nil,
        auctionValue = Gold.AHOn() and select(2, splitValue(s.items)) or nil,
        runs = s.runs or {},
        today = (function()
            local d = today(s)
            local gained = (d.earned or 0) + itemsValue(d)
            return { net = gained - (d.spent or 0), secs = d.secs or 0,
                rate = (d.secs or 0) >= 60 and gained / d.secs * 3600 or nil }
        end)(),
        gains = (s.run and s.run.gains) or s.gains or {},
        spends = (s.run and s.run.spends) or s.spends or {},
    }
    -- the dungeon you're in right now
    local r = s.run
    if r then
        local rItems = itemsValue(r)
        local rGained = (r.earned or 0) + rItems
        out.run = {
            name = r.name, diff = r.diff, secs = r.secs or 0, earned = r.earned or 0, spent = r.spent or 0,
            items = Gold.ItemsOn() and rItems or nil,
            vendorValue = Gold.VendorOn() and select(1, splitValue(r.items)) or nil,
            auctionValue = Gold.AHOn() and select(2, splitValue(r.items)) or nil,
            net = rGained - (r.spent or 0),
            rate = (r.secs or 0) >= 60 and rGained / r.secs * 3600 or nil,
            kills = Gold.Kills(r), looted = Gold.Looted(r), xp = r.xp or 0,
        }
    end
    -- what you've looted (in this dungeon while you're in one, otherwise this session), most valuable first
    local list = {}
    for id, n in pairs((r and r.items) or s.items or {}) do
        local each, kind = shownPrice(id)
        list[#list + 1] = { id = id, n = n, value = each and each * n or nil, kind = kind }
    end
    table.sort(list, function(a, b)
        if (a.value ~= nil) ~= (b.value ~= nil) then return a.value ~= nil end
        if a.value and b.value and a.value ~= b.value then return a.value > b.value end
        return a.id < b.id
    end)
    out.loot = list
    return out
end

-- just the session's gold per hour (the same number as Gold.Data().rate), for the folded panel
function Gold.Rate()
    local s = store()
    if not s then return nil end
    bank(s)
    local secs = s.secs or 0
    if secs < 60 then return nil end
    return ((s.earned or 0) + itemsValue(s)) / secs * 3600
end

-- what a finished run made, worked out from what it recorded
function Gold.RunNet(r)
    return (r.earned or 0) + (r.value or itemsValue(r)) - (r.spent or 0)
end

-- what to show in the panel (all on unless switched off in its cog)
function Gold.Show(part) return not FDJ:Option("goldHide" .. part) end
function Gold.SetShow(part, on)
    FDJ:SetOption("goldHide" .. part, (not on) or nil)
    local Lev = Addon.Levelling
    if Lev and Lev.Paint and Lev.IsOpen and Lev.IsOpen() then Lev.Paint() end
end

-- inside a run: what dies and what XP you get, heard only while you're in there
local inside = CreateFrame("Frame")
local dead = {}
-- WoW Forever runs the Midnight client: addons get no combat log (registering for it is blocked),
-- but the game sends UNIT_DIED (a GUID) for deaths nearby and PARTY_KILL (killer, victim) for
-- your group's kills. UNIT_DIED also covers pets, totems and friendly creatures, so a death only
-- counts there if that creature was seen as an enemy (nameplate, target or mouseover) first.
local foes = {}
local function plainGuid(g)
    return type(g) == "string" and readable(g) and g:sub(1, 9) == "Creature-" and g or nil
end
local function note(unit)
    local guid = plainGuid(UnitGUID(unit))
    if not guid or foes[guid] then return end
    local pc, foe = UnitPlayerControlled(unit), UnitCanAttack("player", unit)
    if readable(pc) and not pc and readable(foe) and foe then foes[guid] = true end
end
local function killed(r, guid)
    if not guid or dead[guid] then return end
    dead[guid] = true
    r.kills = (r.kills or 0) + 1
    r.heard = true
end
local function listen(on)
    if on then
        for _, e in ipairs({ "CHAT_MSG_COMBAT_XP_GAIN", "UNIT_DIED", "PARTY_KILL", "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT" }) do
            pcall(inside.RegisterEvent, inside, e)
        end
    else
        inside:UnregisterAllEvents()
        dead, foes = {}, {}
    end
end
inside:SetScript("OnEvent", function(_, event, ...)
    local s = FDJ.char and FDJ.char.goldRate
    local r = s and s.run
    if not r then return end
    if event == "NAME_PLATE_UNIT_ADDED" then
        note((...))
    elseif event == "PLAYER_TARGET_CHANGED" then
        note("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        note("mouseover")
    elseif event == "UNIT_DIED" then
        local guid = plainGuid((...))
        if guid and foes[guid] then killed(r, guid) end
    elseif event == "PARTY_KILL" then
        local _, victim = ...
        killed(r, plainGuid(victim))
    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" then
        local msg = ...
        if type(msg) ~= "string" or not readable(msg) then return end
        local n = tonumber(msg:match("(%d+)"))
        if not n then return end
        r.xp = (r.xp or 0) + n
        -- kills that gave XP, for when no deaths were seen
        if (not COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED or not msg:find((COMBATLOG_XPGAIN_FIRSTPERSON_UNNAMED:gsub("%%d.*$", "")), 1, true)) then
            r.xpKills = (r.xpKills or 0) + 1
        end
    end
end)
-- items looted in a run, counted one by one
function Gold.Looted(r)
    if r and r.looted and not r.items then return r.looted end
    local n = 0
    for _, q in pairs(r and r.items or {}) do n = n + q end
    return n
end
function Gold.Kills(r)
    if not r then return 0 end
    -- whichever saw more: deaths around you, or kills that gave XP
    return math.max(r.kills or 0, r.xpKills or 0)
end

-- The creatures you target, mouse over or see a nameplate for are only read to learn which copy of
-- the dungeon a run is in. Those events fire all the time out in the world, so they are listened
-- to only while a run is open and its copy isn't known yet.
local LOOK = { "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT" }
local looking = false
local function syncLook()
    local s = FDJ.char and FDJ.char.goldRate
    local r = type(s) == "table" and s.run
    local want = (not FDJ.off and type(r) == "table" and not r.copy) and true or false
    if want == looking then return end
    looking = want
    for _, e in ipairs(LOOK) do
        if want then pcall(events.RegisterEvent, events, e) else events:UnregisterEvent(e) end
    end
end

-- a dungeon or raid run: starts when you go in, ends when you leave (a /reload inside carries on)
local MERGE_WITHIN = 30 * 60
local function closeRun(s)
    local r = s.run
    listen(false)
    if not r then return end
    bank(s)
    s.run, runSince = nil, nil
    if (r.secs or 0) < 30 and (r.earned or 0) == 0 and (r.spent or 0) == 0 and (r.kills or 0) == 0 then return end
    r.ended = time()
    -- what it looted and what that was worth, kept as they were when it ended
    r.looted = Gold.Looted(r)
    r.value = itemsValue(r)
    s.runs = s.runs or {}
    table.insert(s.runs, 1, r)
    for i = #s.runs, RUNS_KEPT + 1, -1 do table.remove(s.runs, i) end
    -- the item lists only for the newest runs: the rest keep their counts
    for i = 21, #s.runs do s.runs[i].items = nil end
    local Lev = Addon.Levelling
    if Lev and Lev.HistoryRepaint then Lev.HistoryRepaint() end
end

-- Which copy of the dungeon you're in: every creature's GUID carries the id of the copy it lives in,
-- so a reset (for example logging out to reset on another character) gives a new id, while dying and
-- running back, or a relog without a reset, finds the same one again. When the first creature you see
-- is in the same copy as the run that just ended, that run carries on instead of starting a new one.
local function copyOf(guid)
    if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then return nil end
    local kind, _, _, inst, zone = strsplit("-", guid)
    if (kind == "Creature" or kind == "Vehicle") and inst and zone then return inst .. "-" .. zone end
    return nil
end
local function addAll(into, from)
    for k, v in pairs(from or {}) do into[k] = (into[k] or 0) + v end
end
local function readCopy(guid)
    local s = store()
    local r = s and s.run
    if not r or r.copy then return end
    local copy = copyOf(guid)
    if not copy then return end
    r.copy = copy
    local prev = s.runs and s.runs[1]
    if prev and prev.copy == copy and prev.name == r.name and time() - (prev.ended or 0) <= MERGE_WITHIN then
        -- the same copy as the run that just ended: put them back together
        bank(s)
        table.remove(s.runs, 1)
        prev.secs = (prev.secs or 0) + (r.secs or 0)
        prev.earned = (prev.earned or 0) + (r.earned or 0)
        prev.spent = (prev.spent or 0) + (r.spent or 0)
        prev.kills = (prev.kills or 0) + (r.kills or 0)
        prev.xpKills = (prev.xpKills or 0) + (r.xpKills or 0)
        prev.xp = (prev.xp or 0) + (r.xp or 0)
        prev.heard = prev.heard or r.heard
        prev.items = prev.items or {}
        addAll(prev.items, r.items)
        if r.gains then prev.gains = prev.gains or {} addAll(prev.gains, r.gains) end
        if r.spends then prev.spends = prev.spends or {} addAll(prev.spends, r.spends) end
        prev.ended, prev.looted, prev.value = nil, nil, nil
        s.run = prev
    end
    syncLook()
end
Gold.ReadCopy = readCopy
local function readInstance()
    local s = store()
    if not s then return end
    local inside, kind = false, nil
    if IsInInstance then inside, kind = IsInInstance() end
    if inside and (kind == "party" or kind == "raid") then
        local name, _, _, diff = GetInstanceInfo()
        if s.run and s.run.name == name then
            runSince = runSince or GetTime()
            listen(Gold.Mode() ~= "never")
            return
        end
        -- a new visit: which copy it is gets worked out from the first creature you see (readCopy)
        closeRun(s)
        s.run = { name = name or "?", diff = (diff ~= "" and diff) or nil, t = time(), secs = 0, earned = 0, spent = 0, items = {} }
        runSince = GetTime()
        listen(Gold.Mode() ~= "never")
    else
        closeRun(s)
    end
end
local function checkInstance()
    readInstance()
    syncLook()
end
function Gold.ClearRuns()
    local s = store()
    if s then s.runs = {} end
    local Lev = Addon.Levelling
    if Lev and Lev.Paint and Lev.IsOpen and Lev.IsOpen() then Lev.Paint() end
end

-- "cap" (only at max level), "always" or "never" (default)
local MODES = { cap = true, always = true, never = true }
function Gold.Mode()
    local m = FDJ:Option("goldWhen")
    return MODES[m] and m or "never"
end
function Gold.Enabled()
    if FDJ.off then return false end
    local m = Gold.Mode()
    return m == "always" or (m == "cap" and capped())
end

local function tick()
    local Lev = Addon.Levelling
    if Lev and Lev.GoldTick then Lev.GoldTick() end
end
Gold.TickNow = tick
-- every second while you're in a dungeon (the run's clock), every few seconds otherwise
local tickEvery
local function syncTicker()
    if Gold.Enabled() and not FDJ.off then
        local s = FDJ.char and FDJ.char.goldRate
        local want = (s and s.run) and 1 or TICK
        if ticker and tickEvery ~= want then ticker:Cancel() ticker = nil end
        if not ticker then ticker = C_Timer.NewTicker(want, tick) tickEvery = want end
    elseif ticker then
        ticker:Cancel()
        ticker = nil
    end
end

-- the loot messages are only read while looted items are being counted
function Gold.SyncLoot()
    if liveSince then events:RegisterEvent("CHAT_MSG_LOOT") else events:UnregisterEvent("CHAT_MSG_LOOT") end
end

local function repaint()
    local Lev = Addon.Levelling
    if Lev and Lev.Paint and Lev.IsOpen and Lev.IsOpen() then Lev.Paint() end
end

function Gold.SetItems(key, on)
    FDJ:SetOption(key, on and true or false)
    Gold.SyncLoot()
    repaint()
end

function Gold.SetMode(mode)
    FDJ:SetOption("goldWhen", MODES[mode] and mode or "never")
    syncTicker()
    local Lev = Addon.Levelling
    if Lev and Lev.Apply then Lev.Apply() else repaint() end
    if Lev and Lev.Paint and Lev.IsOpen and Lev.IsOpen() then Lev.Paint() end
    if Lev and Gold.Enabled() and Lev.IsOpen and not Lev.IsOpen() and Lev.AutoWanted and Lev.AutoWanted() then Lev.Open(true) end
end

function Gold.Reset()
    if not FDJ.char then return end
    local old = FDJ.char.goldRate
    -- recent runs are kept; the dungeon you're in starts counting again from now
    local run = type(old) == "table" and old.run or nil
    if run then
        run = { name = run.name, diff = run.diff, t = time(), secs = 0, earned = 0, spent = 0, items = {} }
        runSince = GetTime()
    end
    FDJ.char.goldRate = { earned = 0, spent = 0, secs = 0, items = {}, runs = type(old) == "table" and old.runs or nil, run = run,
        day = type(old) == "table" and old.day or nil, days = type(old) == "table" and old.days or nil }
    syncLook()
    liveSince = GetTime()
    last = money()
    repaint()
end

-- the journal was switched off: stop counting
function Gold.Stop()
    listen(false)
    local s = store()
    if s then bank(s) end
    liveSince = nil
    events:UnregisterAllEvents()
    looking = false
    syncTicker()
end

local SELF_LOOT = LOOT_ITEM_SELF and (LOOT_ITEM_SELF:gsub("%%s.*$", ""))
local SELF_LOOT_MANY = LOOT_ITEM_SELF_MULTIPLE and (LOOT_ITEM_SELF_MULTIPLE:gsub("%%s.*$", ""))
events:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_MONEY" then
        local m = money()
        local s = store()
        if not (m and s) then return end
        bank(s)
        if last and not transfer() then
            local d = m - last
            if d > 0 then
                if not doubleCount() then
                    local k = gainKind()
                    s.earned = (s.earned or 0) + d
                    s.gains = s.gains or {}
                    add(s.gains, k, d)
                    local day = today(s)
                    day.earned = (day.earned or 0) + d
                    if s.run then
                        s.run.earned = (s.run.earned or 0) + d
                        s.run.gains = s.run.gains or {}
                        add(s.run.gains, k, d)
                    end
                end
            elseif d < 0 then
                local k = spendKind()
                s.spent = (s.spent or 0) - d
                s.spends = s.spends or {}
                add(s.spends, k, -d)
                local day = today(s)
                day.spent = (day.spent or 0) - d
                if s.run then
                    s.run.spent = (s.run.spent or 0) - d
                    s.run.spends = s.run.spends or {}
                    add(s.run.spends, k, -d)
                end
            end
        end
        last = m
        tick()
    elseif event == "NAME_PLATE_UNIT_ADDED" or event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
        local s = FDJ.char and FDJ.char.goldRate
        if s and s.run and not s.run.copy then
            local unit = (event == "NAME_PLATE_UNIT_ADDED" and ...) or (event == "PLAYER_TARGET_CHANGED" and "target") or "mouseover"
            readCopy(UnitGUID and UnitGUID(unit))
        end
    elseif event == "CHAT_MSG_MONEY" then
        recent.money = GetTime()
    elseif event == "LOOT_OPENED" or event == "LOOT_READY" then
        looting = true
        local s = FDJ.char and FDJ.char.goldRate
        if s and s.run and not s.run.copy and GetLootSourceInfo and GetNumLootItems then
            for i = 1, GetNumLootItems() do
                local guid = GetLootSourceInfo(i)
                if guid then readCopy(guid) break end
            end
        end
    elseif event == "LOOT_CLOSED" then
        looting = false
        recent.lootclosed = GetTime()
    elseif event == "QUEST_TURNED_IN" then
        recent.quest = GetTime()
    elseif event == "CHAT_MSG_LOOT" then
        -- only "You receive loot" lines: not items bought, made, or given by quests
        local msg = ...
        if type(msg) ~= "string" or not readable(msg) then return end
        local one = SELF_LOOT and msg:find(SELF_LOOT, 1, true) == 1
        local many = SELF_LOOT_MANY and msg:find(SELF_LOOT_MANY, 1, true) == 1
        if not (one or many) then return end
        local id = tonumber(msg:match("item:(%d+)"))
        local s = store()
        if not (id and s) then return end
        local qty = many and tonumber(msg:match("(%d+)%.?%s*$")) or 1
        s.items = s.items or {}
        s.items[id] = (s.items[id] or 0) + qty
        local day = today(s)
        day.items = day.items or {}
        day.items[id] = (day.items[id] or 0) + qty
        if s.run then
            s.run.items = s.run.items or {}
            s.run.items[id] = (s.run.items[id] or 0) + qty
        end
        tick()
    elseif event == "PLAYER_LEVEL_UP" then
        C_Timer.After(1, function()
            syncTicker()
            local Lev = Addon.Levelling
            if Lev and Lev.Apply then Lev.Apply() end
            repaint()
        end)
    elseif event == "PLAYER_ENTERING_WORLD" then
        local login, reload = ...
        -- a fresh login always ends the run that was open: logging out (for example to reset the
        -- dungeon on another character) and back in starts a new run, even in the same dungeon.
        -- A /reload carries on the same run.
        if login and not reload then
            local s = store()
            if s and s.run then closeRun(s) end
        end
        -- each login starts a fresh count (a /reload doesn't), unless you chose to keep counting
        if login and not reload and not FDJ:Option("goldKeep") then Gold.Reset() end
        checkInstance()
        syncTicker()
        tick()
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        checkInstance()
        syncTicker()
        tick()
    elseif event == "PLAYER_LOGOUT" then
        local s = store()
        if s then bank(s) end
    end
end)

-- the GPH settings everyone starts with (applied once, also to existing setups): count across
-- logins, loot at vendor price (not auction), show your gold, items and dungeon runs, at max level
local function defaults()
    if not FDJ.opt then return end
    if not FDJ:Option("goldDefaults1") then
        FDJ:SetOption("goldKeep", true)
        FDJ:SetOption("goldVendor", true)
        FDJ:SetOption("goldAH", false)
        FDJ:SetOption("goldHideMoney", nil)
        FDJ:SetOption("goldHideLoot", nil)
        FDJ:SetOption("goldHideRuns", nil)
        FDJ:SetOption("goldWhen", "never")
        FDJ:SetOption("goldDefaults1", true)
    end
    if not FDJ:Option("goldDefaults2") then
        local m = FDJ:Option("goldWhen")
        if m == "cap" or m == "always" then
            FDJ:SetOption("goldWhenBack", m)
            FDJ:SetOption("goldWhen", "never")
        end
        FDJ:SetOption("goldDefaults2", true)
    end
end

FDJ:On("PLAYER_LOGIN", function()
    if FDJ.off then return end
    defaults()
    store()
    liveSince = GetTime()
    last = money()
    events:RegisterEvent("PLAYER_MONEY")
    events:RegisterEvent("PLAYER_LOGOUT")
    events:RegisterEvent("PLAYER_LEVEL_UP")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    pcall(events.RegisterEvent, events, "CHAT_MSG_MONEY")
    for _, e in ipairs({ "LOOT_OPENED", "LOOT_READY", "LOOT_CLOSED" }) do
        pcall(events.RegisterEvent, events, e)
    end
    syncLook()
    pcall(events.RegisterEvent, events, "QUEST_TURNED_IN")
    Gold.SyncLoot()
    syncTicker()
end)
