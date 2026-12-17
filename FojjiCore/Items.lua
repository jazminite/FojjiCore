local _, Addon = ...

local Items = { version = 1 }
FojjiCore = FojjiCore or {}
FojjiCore.Items = Items

local CONFIRM_DELAY = 0.3
local STAGGER = 0.35
local MAX_ATTEMPTS = 3
local TIMEOUT = 60

local queue = {}
local listeners = {}
local current = {}
local store
local ticker

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
local GetItemInfoInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

local function Num(value)
    if IsSecret(value) then return nil end
    if type(value) == "number" then return value end
    return nil
end

local function Str(value)
    if IsSecret(value) then return nil end
    if type(value) == "string" then return value end
    return nil
end

local function Equipped(invSlot)
    return Num(GetInventoryItemID("player", invSlot))
end

local function ItemName(itemID)
    if itemID == 0 then return "Unequip" end
    local name = GetItemInfo and Str((GetItemInfo(itemID)))
    if name then return name end
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    return "Item " .. itemID
end

local function ItemIcon(itemID)
    if itemID == 0 then return 134400 end
    local icon
    if GetItemInfoInstant then icon = Num((select(5, GetItemInfoInstant(itemID)))) end
    if not icon and GetItemInfo then icon = Num((select(10, GetItemInfo(itemID)))) end
    return icon or 134400
end

local spellCache = {}
local function ItemSpell(itemID)
    local cached = spellCache[itemID]
    if cached == nil then
        local getter = (C_Item and C_Item.GetItemSpell) or GetItemSpell
        local id
        if getter then id = select(2, getter(itemID)) end
        cached = Num(id) or false
        if cached then spellCache[itemID] = cached end
    end
    return cached or nil
end

local ITEM_BUFFS

local function BuffSpellIDs(itemID)
    local ids = {}
    local entry = ITEM_BUFFS[itemID] or {}
    for _, id in ipairs(entry.buffs or entry) do ids[#ids + 1] = id end
    local spellID = ItemSpell(itemID)
    if spellID then ids[#ids + 1] = spellID end
    return ids
end

local function PlayerAura(spellID)
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local aura = C_UnitAuras.GetPlayerAuraBySpellID(spellID)
        if type(aura) == "table" and not IsSecret(aura) then return aura end
        return nil
    end
    local byIndex = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not byIndex and not UnitAura then return nil end
    for i = 1, 40 do
        if byIndex then
            local aura = byIndex("player", i, "HELPFUL")
            if IsSecret(aura) or type(aura) ~= "table" then return nil end
            local id = aura.spellId
            if not IsSecret(id) and id == spellID then return aura end
        else
            local name, _, _, _, _, _, _, _, _, id = UnitAura("player", i, "HELPFUL")
            if IsSecret(name) or name == nil then return nil end
            if not IsSecret(id) and id == spellID then return true end
        end
    end
    return nil
end

local function BuffUp(request, equipped)
    if not request.waitForBuff or not equipped then return false end
    if request.buffSpellID then return PlayerAura(request.buffSpellID) ~= nil end
    if not ItemSpell(equipped) then return false end
    for _, spellID in ipairs(BuffSpellIDs(equipped)) do
        if PlayerAura(spellID) then return true end
    end
    return false
end

local function PlayerDead()
    local dead = UnitIsDeadOrGhost("player")
    if IsSecret(dead) then return false end
    return dead == true
end

local function LastBag()
    return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

local function FindBagItem(itemID)
    if not (C_Container and C_Container.GetContainerNumSlots) then return end
    for bag = 0, LastBag() do
        local numSlots = Num(C_Container.GetContainerNumSlots(bag)) or 0
        for bagSlot = 1, numSlots do
            if Num(C_Container.GetContainerItemID(bag, bagSlot)) == itemID then
                return bag, bagSlot
            end
        end
    end
end

-- only ordinary bags take gear: quivers, ammo pouches, soul bags and profession bags refuse it
local function GeneralBag(bag)
    if bag == 0 or not C_Container.GetContainerNumFreeSlots then return true end
    local _, family = C_Container.GetContainerNumFreeSlots(bag)
    if IsSecret(family) or family == nil then return true end
    return family == 0
end

local function FindFreeBagSlot()
    if not (C_Container and C_Container.GetContainerNumSlots) then return end
    for bag = 0, LastBag() do
        local numSlots = GeneralBag(bag) and Num(C_Container.GetContainerNumSlots(bag)) or 0
        for bagSlot = 1, numSlots do
            local id = C_Container.GetContainerItemID(bag, bagSlot)
            if not IsSecret(id) and id == nil then
                return bag, bagSlot
            end
        end
    end
end

local function CharKey()
    local name, realm = UnitName("player")
    name, realm = Str(name), Str(realm)
    if not name or name == "" then return nil end
    realm = realm and realm ~= "" and realm or Str(GetRealmName and GetRealmName()) or ""
    local key = realm ~= "" and (name .. "-" .. realm) or name
    -- characters can share a first name on Forever; the end of the GUID tells them apart
    local guid = Str(UnitGUID and UnitGUID("player"))
    local id = guid and guid:match("([^%-]+)$")
    return id and (key .. "-" .. id) or key
end

local function Save()
    if not store then return end
    local saved = {}
    for invSlot, r in pairs(queue) do
        saved[invSlot] = { itemID = r.itemID, name = r.name, icon = r.icon, waitForBuff = r.waitForBuff, buffSpellID = r.buffSpellID }
    end
    store.queue = saved
end

local function Public(request)
    return request and { itemID = request.itemID, name = request.name, icon = request.icon, status = request.status } or nil
end

local function Announce(invSlot, event, request, status)
    if status then request.status = status end
    local copy = Public(request)
    for _, fn in pairs(listeners) do fn(invSlot, event, copy) end
end

local function Updated()
    local api = Addon.AuraAPI
    if api and api.ScanEvents then api.ScanEvents("FOJJI_ITEMMANAGER_UPDATE") end
end

local Tick

local function Watch()
    if next(queue) then
        if not ticker then ticker = C_Timer.NewTicker(1, function() Tick() end) end
    elseif ticker then
        ticker:Cancel()
        ticker = nil
    end
end

local function Drop(invSlot)
    queue[invSlot] = nil
    Save()
    Watch()
end

local function Done(invSlot, request)
    Drop(invSlot)
    Announce(invSlot, "equipped", request, request.itemID == 0 and "Unequipped" or "Equipped")
    Updated()
end

local function Fail(invSlot, request, why)
    Drop(invSlot)
    Announce(invSlot, "failed", request, why)
    Updated()
end

local function Landed(request, equipped)
    if request.itemID == 0 then
        return equipped == nil and not IsSecret(GetInventoryItemID("player", request.invSlot))
    end
    return equipped == request.itemID
end

local function Blocked(invSlot, request)
    if InCombatLockdown() then return "Queued until combat ends" end
    if PlayerDead() then return "Queued until alive" end
    if BuffUp(request, Equipped(invSlot)) then return "Queued until the buff ends" end
    if request.confirming or GetCursorInfo() or (IsInventoryItemLocked and IsInventoryItemLocked(invSlot)) then
        return "Queued"
    end
end

local function TrySwap(invSlot, request)
    local itemID = request.itemID
    if Landed(request, Equipped(invSlot)) then
        Done(invSlot, request)
        return false
    end
    local why = Blocked(invSlot, request)
    if why then
        if why ~= request.status then
            if why == "Queued until the buff ends" then
                Announce(invSlot, "queued", request, why)
                Updated()
            else
                request.status = why
            end
        end
        return false
    end
    local bag, bagSlot
    if itemID == 0 then
        bag, bagSlot = FindFreeBagSlot()
        if not bag then Fail(invSlot, request, "No free bag space") return false end
        PickupInventoryItem(invSlot)
        C_Container.PickupContainerItem(bag, bagSlot)
    else
        bag, bagSlot = FindBagItem(itemID)
        if not bag then Fail(invSlot, request, "Item not found in bags") return false end
        C_Container.PickupContainerItem(bag, bagSlot)
        PickupInventoryItem(invSlot)
    end
    request.attempts = request.attempts + 1
    request.confirming = true
    C_Timer.After(CONFIRM_DELAY, function()
        request.confirming = nil
        if queue[invSlot] ~= request then return end
        if GetCursorInfo() then ClearCursor() end
        if Landed(request, Equipped(invSlot)) then
            Done(invSlot, request)
        elseif request.attempts >= MAX_ATTEMPTS then
            Fail(invSlot, request, "Swap not confirmed")
        else
            Updated()
        end
    end)
    return true
end

function Tick()
    local now = GetTime()
    local slots = {}
    for invSlot in pairs(queue) do slots[#slots + 1] = invSlot end
    table.sort(slots)
    local started = 0
    for _, invSlot in ipairs(slots) do
        local request = queue[invSlot]
        if request then
            local last = request.tickedAt or now
            request.tickedAt = now
            local why = Blocked(invSlot, request)
            if not why or why == "Queued" then request.tried = (request.tried or 0) + (now - last)
            else request.waited = (request.waited or 0) + (now - last) end
            -- a swap held back for over ten minutes (a buff that never ends) is dropped
            if request.waited and request.waited > 600 then
                Fail(invSlot, request, "Swap timed out")
            elseif request.tried and request.tried > TIMEOUT then
                Fail(invSlot, request, "Swap timed out")
            elseif why and why ~= "Queued" then
                TrySwap(invSlot, request)
            elseif started == 0 then
                if TrySwap(invSlot, request) then started = 1 end
            else
                local delay = STAGGER * started
                started = started + 1
                C_Timer.After(delay, function()
                    if queue[invSlot] == request then TrySwap(invSlot, request) end
                end)
            end
        end
    end
end

function Items.Equip(invSlot, itemID, opts)
    if type(invSlot) ~= "number" or type(itemID) ~= "number" then return end
    opts = type(opts) == "table" and opts or {}
    local request = {
        invSlot = invSlot, itemID = itemID, name = ItemName(itemID), icon = ItemIcon(itemID), attempts = 0,
        waitForBuff = opts.waitForBuff == true or nil,
        buffSpellID = type(opts.buffSpellID) == "number" and opts.buffSpellID or nil,
    }
    if Landed(request, Equipped(invSlot)) then
        if queue[invSlot] then Drop(invSlot) end
        Announce(invSlot, "equipped", request, itemID == 0 and "Unequipped" or "Equipped")
        Updated()
        return
    end
    local was = queue[invSlot]
    queue[invSlot] = request
    Save()
    Watch()
    local same = was and was.itemID == itemID
    if InCombatLockdown() then
        request.status = "Queued until combat ends"
        if not same then Announce(invSlot, "queued", request, request.status) end
    elseif PlayerDead() then
        request.status = "Queued until alive"
        if not same then Announce(invSlot, "queued", request, request.status) end
    else
        if not TrySwap(invSlot, request) and queue[invSlot] == request and request.status ~= "Queued until the buff ends" then
            request.status = request.status or "Queued"
            if not same then Announce(invSlot, "queued", request, "Queued") end
        end
    end
    Updated()
end

function Items.Cancel(invSlot)
    local request = queue[invSlot]
    if not request then return end
    Drop(invSlot)
    Announce(invSlot, "cancelled", request)
    Updated()
end

function Items.Queued(invSlot)
    return Public(queue[invSlot])
end

function Items.Previous(invSlot)
    local id = store and store.previous and store.previous[invSlot]
    if id == 0 then return nil end
    return id
end

function Items.OnChange(owner, fn)
    if owner == nil then return end
    listeners[owner] = type(fn) == "function" and fn or nil
end

function Items.RemoveOnChange(owner)
    if owner ~= nil then listeners[owner] = nil end
end

local function Seen(invSlot)
    local raw = GetInventoryItemID("player", invSlot)
    if IsSecret(raw) then return nil end
    return Num(raw) or 0
end

local function NoteSlot(invSlot)
    if not store then return end
    local now = Seen(invSlot)
    if now == nil then return end
    local was = current[invSlot]
    if was ~= nil and was ~= now then
        store.previous[invSlot] = was
    end
    current[invSlot] = now
    store.current[invSlot] = now
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_ALIVE")
events:RegisterEvent("PLAYER_UNGHOST")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        local key = CharKey()
        if not key then return end
        FojjiCoreDB = FojjiCoreDB or {}
        FojjiCoreDB.itemSwap = FojjiCoreDB.itemSwap or {}
        store = FojjiCoreDB.itemSwap[key] or {}
        FojjiCoreDB.itemSwap[key] = store
        store.previous = store.previous or {}
        store.current = store.current or {}
        for invSlot = 1, 19 do
            current[invSlot] = store.current[invSlot]
            NoteSlot(invSlot)
        end
        for invSlot, r in pairs(store.queue or {}) do
            invSlot = tonumber(invSlot)
            if invSlot and type(r) == "table" and type(r.itemID) == "number" then
                queue[invSlot] = {
                    invSlot = invSlot, itemID = r.itemID, name = r.name or ItemName(r.itemID), icon = r.icon or ItemIcon(r.itemID),
                    attempts = 0, status = "Queued", waitForBuff = r.waitForBuff, buffSpellID = r.buffSpellID,
                }
            end
        end
        Save()
        Watch()
        if next(queue) then Updated() end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
        local invSlot = Num(arg1)
        if invSlot then NoteSlot(invSlot) end
    elseif next(queue) then
        Tick()
    end
end)

ITEM_BUFFS = {

    [272437] = {buffs = {1291097}},
    [272440] = {buffs = {1291105}},
    [282778] = {buffs = {1314412}},
    [277910] = {buffs = {}, debuffs = {1302874}},
    [272439] = {buffs = {1291103}},
    [274386] = {buffs = {1293820}},
    [276895] = {buffs = {1316048, 1301168}, debuffs = {1301167}},

    [268873] = {buffs = {1294071}},
    [249473] = {buffs = {1249119}},
    [249469] = {buffs = {1249110}},
    [270226] = {buffs = {1287571}},
    [249470] = {buffs = {1249113}},
    [272438] = {buffs = {1291101}},

    [260806] = {buffs = {4079}},
    [273298] = {buffs = {12883}},
    [277844] = {buffs = {1302833, 1302834}},
    [280766] = {buffs = {1309728}},

    [270276] = {buffs = {1318004}},
    [270275] = {buffs = {1318001}},
    [273840] = {buffs = {1292674}},
    [272059] = {buffs = {1316055}},
    [272061] = {buffs = {1318124}},
    [271905] = {buffs = {1316053}},
    [271903] = {buffs = {1318131}},
    [260205] = {buffs = {1318159}},
    [260308] = {buffs = {1284734}},
    [270225] = {buffs = {1287561}},
    [272062] = {buffs = {1316051}},
    [272060] = {buffs = {1318129}},
    [269741] = {buffs = {1318323}},
    [274648] = {buffs = {1294646}},
    [271904] = {buffs = {1316057}},
    [271906] = {buffs = {1318102}},
    [277950] = {buffs = {1302968}},

    [274760] = {buffs = {}},
    [274759] = {buffs = {}},
    [260821] = {buffs = {}},
    [260802] = {buffs = {}},
    [260819] = {buffs = {}},
    [260824] = {buffs = {}},
    [274445] = {buffs = {}},
    [274444] = {buffs = {}},
    [275347] = {buffs = {}},
    [274761] = {buffs = {}},
    [274152] = {buffs = {}},
    [260820] = {buffs = {}},
    [276337] = {buffs = {}},
    [274641] = {buffs = {}},
    [231877] = {buffs = {}},
    [286556] = {buffs = {}},
    [273643] = {buffs = {}},

    [19336] = {buffs = {23721}},
    [21670] = {buffs = {26480, 26481}},
    [21326] = {buffs = {1294071}},
    [21180] = {buffs = {25891}},
    [21473] = {buffs = {26166}},
    [10725] = {buffs = {23060}},
    [19952] = {buffs = {24498}},
    [19957] = {buffs = {24543}},
    [19959] = {buffs = {24544}},
    [23570] = {buffs = {29604}},
    [22954] = {buffs = {28866}},
    [17774] = {buffs = {21970}},
    [19339] = {buffs = {23723}},
    [19344] = {buffs = {23734}},
    [19340] = {buffs = {23724}},
    [19343] = {buffs = {23733}},
    [23041] = {buffs = {28777}},
    [22678] = {buffs = {28200, 28204}},
    [18820] = {buffs = {23271}},
    [23046] = {buffs = {28779}},
    [19342] = {buffs = {23726}},
    [19956] = {buffs = {24499}},
    [19950] = {buffs = {24659}},
    [19949] = {buffs = {24662}},

    [19288] = {buffs = {23684}},
    [20525] = {buffs = {24884}},
    [23047] = {buffs = {28780}},
    [19958] = {buffs = {24546}},
    [20636] = {buffs = {24998}},
    [21625] = {buffs = {26467, 26470}},
    [19955] = {buffs = {24542}},

    [19345] = {buffs = {23780}},
    [19024] = {buffs = {23506, 1318318}},
    [2802] = {buffs = {13744}},
    [21120] = {buffs = {25750}},
    [21116] = {buffs = {25747}},
    [21115] = {buffs = {25746}},
    [20072] = {buffs = {23991}},
    [21488] = {buffs = {26168}},
    [10418] = {buffs = {12733}},
    [23040] = {buffs = {28773}},
    [18634] = {buffs = {23131}},
    [13164] = {buffs = {17275}},
    [18638] = {buffs = {23097}},
    [19341] = {buffs = {23725}},
    [23042] = {buffs = {28778}},
    [17759] = {buffs = {21956}},
    [18406] = {buffs = {1287808}},
    [21685] = {buffs = {26464}},
    [11811] = {buffs = {1300752}},
    [21119] = {buffs = {25750}},
    [21118] = {buffs = {25747}},
    [21117] = {buffs = {25746}},
    [20071] = {buffs = {23991}},
    [23558] = {buffs = {29506}},
    [18639] = {buffs = {23132}},
    [11302] = {buffs = {10368}},
    [19948] = {buffs = {24575}},

    [23716] = {buffs = {30167}},
    [23001] = {buffs = {28862}},
    [21647] = {buffs = {26400}},
    [4397] = {buffs = {4079}},
    [1490] = {buffs = {1300364}},
    [19979] = {buffs = {24347}},
    [2820] = {buffs = {14530}},

    [18706] = {buffs = {1317285}},
    [11122] = {buffs = {13587}},
    [19287] = {buffs = {23689}},
    [19289] = {buffs = {23686}},
    [19290] = {buffs = {23701}},
    [18815] = {buffs = {23266}},
    [12805] = {buffs = {16982}},
    [21567] = {buffs = {1317441}},
    [21568] = {buffs = {1315989}},
    [21565] = {buffs = {1317443}},
    [21566] = {buffs = {1315969}},
    [19120] = {buffs = {1318000}},

    [20534] = {buffs = {}},
    [1713] = {buffs = {}},
    [16022] = {buffs = {}},
    [12846] = {buffs = {}},
    [5079] = {buffs = {}},
    [13347] = {buffs = {}},
    [3456] = {buffs = {}},
    [19406] = {buffs = {}},
    [10645] = {buffs = {}},
    [10720] = {buffs = {}},
    [10716] = {buffs = {}},
    [7506] = {buffs = {}},
    [10587] = {buffs = {}},
    [10727] = {buffs = {}},
    [7148] = {buffs = {}},
    [18587] = {buffs = {}},
    [10577] = {buffs = {}},
    [21181] = {buffs = {}},
    [19951] = {buffs = {}},
    [11905] = {buffs = {}},
    [19141] = {buffs = {}},
    [18637] = {buffs = {}},
    [23207] = {buffs = {}},
    [23206] = {buffs = {}},
    [4396] = {buffs = {}},
    [4381] = {buffs = {}},
    [10576] = {buffs = {}},
    [19379] = {buffs = {}},
    [19395] = {buffs = {}},
    [19953] = {buffs = {}},
    [19954] = {buffs = {}},
    [21891] = {buffs = {}},
    [8703] = {buffs = {}},
    [7734] = {buffs = {}},
    [13171] = {buffs = {}},
    [4130] = {buffs = {}},
    [19431] = {buffs = {}},
    [19337] = {buffs = {}},
    [18646] = {buffs = {}},
    [18665] = {buffs = {}},
    [744] = {buffs = {}},
    [1404] = {buffs = {}},
    [21579] = {buffs = {}},
    [23027] = {buffs = {}},

    [19990] = {buffs = {24354}},
    [11832] = {buffs = {15646}},
    [19991] = {buffs = {24352}},
    [19992] = {buffs = {}},
    [20130] = {buffs = {24427}},
    [22268] = {buffs = {27675}},
    [20503] = {buffs = {}},
    [20036] = {buffs = {24389}},
    [11810] = {buffs = {15595}},
    [17744] = {buffs = {}},
    [19930] = {buffs = {24268}},
    [1973] = {buffs = {16739}},
    [20512] = {buffs = {24865}},
    [11819] = {buffs = {15604}},
}
