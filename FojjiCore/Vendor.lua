local _, Addon = ...

local Vendor = {}
Addon.Vendor = Vendor

local function db() return FojjiCoreDB or {} end
function Vendor.SellOn() return db().autoSell == true end
function Vendor.RepairOn() return db().autoRepair ~= false end
function Vendor.RepairLevel() return tonumber(db().autoRepairLevel) or 10 end
function Vendor.RepairNow() return Vendor.RepairOn() and (UnitLevel("player") or 1) >= Vendor.RepairLevel() end
function Vendor.GuildOn() return db().autoRepairGuild == true end
-- repairing gear in your bags too: on by default at max level, off while levelling, unless you set it
function Vendor.BagsOn()
    local v = db().autoRepairBags
    if v ~= nil then return v == true end
    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
    return (UnitLevel("player") or 1) >= cap
end
function Vendor.SetBags(on) if FojjiCoreDB then FojjiCoreDB.autoRepairBags = on and true or false end end

local function coins(amount) return Addon.Money(math.floor(tonumber(amount) or 0), 0, true) end

local function sellGreys()
    local C = C_Container
    if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo and C.UseContainerItem) then return 0, 0 end
    local count, total = 0, 0
    for bag = 0, tonumber(NUM_BAG_SLOTS) or 4 do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do
            local info = C.GetContainerItemInfo(bag, slot)
            if info and info.quality == 0 and not info.hasNoValue and not info.isLocked then
                local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                local price = select(11, getInfo(info.itemID or info.hyperlink)) or 0
                if price > 0 then
                    C.UseContainerItem(bag, slot)
                    count = count + 1
                    total = total + price * (info.stackCount or 1)
                end
            end
        end
    end
    return count, total
end

-- what one equipped piece costs to repair (nil if the game won't say)
local function slotCost(slot)
    if C_TooltipInfo and C_TooltipInfo.GetInventoryItem then
        local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
        if ok and type(data) == "table" and type(data.repairCost) == "number" then return data.repairCost end
    end
    return nil
end

-- the equipped pieces that are damaged, and what they cost together (nil when a cost can't be read)
local function damagedGear()
    local slots, total = {}, 0
    for slot = 1, 19 do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and cur < max then
            slots[#slots + 1] = slot
            local c = slotCost(slot)
            if total and c then total = total + c else total = nil end
        end
    end
    return slots, total
end

-- What you're wearing is repaired, and gear in your bags too when that's on (Vendor.BagsOn).
local function repair()
    if not (CanMerchantRepair and CanMerchantRepair() and GetRepairAllCost and RepairAllItems and GetInventoryItemDurability) then return 0 end
    local all, needed = GetRepairAllCost()
    if not needed or not all or all <= 0 then return 0 end
    local bags = Vendor.BagsOn()
    local slots, cost = damagedGear()
    if #slots == 0 and not bags then return 0 end
    -- everything, or nothing damaged in the bags: one Repair All does it (and can use the guild bank)
    if bags or (cost and cost >= all) then
        if Vendor.GuildOn() and IsInGuild and IsInGuild() and CanGuildBankRepair and CanGuildBankRepair()
            and (not GetGuildBankWithdrawMoney or GetGuildBankWithdrawMoney() == -1 or GetGuildBankWithdrawMoney() >= all) then
            RepairAllItems(true)
            return all, true
        end
        if GetMoney() < all then return -all end
        RepairAllItems()
        return all
    end
    -- otherwise piece by piece with the repair cursor (paid from your own gold)
    if not (ShowRepairCursor and HideRepairCursor and InRepairMode and PickupInventoryItem) then return 0 end
    if CursorHasItem and CursorHasItem() then return 0 end
    if cost and GetMoney() < cost then return -cost end
    ShowRepairCursor()
    if not InRepairMode() then HideRepairCursor() return 0 end
    for _, slot in ipairs(slots) do
        if not InRepairMode() then break end
        PickupInventoryItem(slot)
    end
    HideRepairCursor()
    if CursorHasItem and CursorHasItem() then ClearCursor() end
    return cost or 0, nil, not cost
end

function Vendor.OnMerchant()
    local parts = {}
    if Vendor.SellOn() then
        local count, total = sellGreys()
        if count > 0 then parts[#parts + 1] = Addon.Tr(count == 1 and "sold %d grey item for %s" or "sold %d grey items for %s"):format(count, coins(total)) end
    end
    if Vendor.RepairNow() then
        local cost, guild, unknown = repair()
        if unknown then parts[#parts + 1] = Addon.Tr("repaired your gear")
        elseif cost > 0 then parts[#parts + 1] = Addon.Tr("repaired for %s"):format(coins(cost)) .. (guild and " " .. Addon.Tr("(guild bank)") or "")
        elseif cost < 0 then parts[#parts + 1] = Addon.Tr("not enough gold to repair (%s)"):format(coins(-cost)) end
    end
    if #parts > 0 and Addon.Print then
        local line = table.concat(parts, ", ")
        Addon.Print(line:sub(1, 1):upper() .. line:sub(2) .. ".")
    end
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("MERCHANT_SHOW")
watch:SetScript("OnEvent", Vendor.OnMerchant)

function Vendor.ShotOn() return db().capScreenshot ~= false end
local ding = CreateFrame("Frame")
ding:RegisterEvent("PLAYER_LEVEL_UP")
ding:SetScript("OnEvent", function(_, _, level)
    if not Vendor.ShotOn() or not Screenshot then return end
    local cap = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
    -- wrapped: some clients hand Screenshot over as something C_Timer won't take as a callback
    if tonumber(level) and tonumber(level) >= cap then C_Timer.After(1.2, function() pcall(Screenshot) end) end
end)

function Vendor.SparkleMode()
    local value = db().lootSparkles
    if value == "replace" then return "replace" end
    return value == true and "respect" or "default"
end
function Vendor.SparkleOn() return Vendor.SparkleMode() ~= "default" end
local EFFECT = "outlineModeShowLootEffectWhenDisabled"
local SPARKLE = {
    graphicsOutlineMode = "0", raidGraphicsOutlineMode = "0",
    OutlineEngineMode = "0", RAIDOutlineEngineMode = "0",
    [EFFECT] = "1",
}
local function cvar(name)
    local ok, v = pcall(GetCVar, name)
    if ok and type(v) == "string" then return v end
end
local pending = false
local function applySparkle()
    if InCombatLockdown() then pending = true; return end
    pending = false
    local d, mode = db(), Vendor.SparkleMode()
    local backup = type(d.sparkleBackup) == "table" and d.sparkleBackup or {}
    -- Older versions disabled outlines for everyone using sparkles. Restore
    -- only values we still own, before touching the loot effect itself.
    -- Snapshot all four outline settings before changing any. Setting a
    -- graphics preset can also change the corresponding engine setting.
    local writes = {}
    for name, value in pairs(SPARKLE) do
        local now = cvar(name)
        if mode == "replace" or (name == EFFECT and mode == "respect") then
            if now and now ~= value then
                backup[name] = now
                writes[name] = value
            end
        elseif backup[name] ~= nil then
            if backup[name] and now == value and backup[name] ~= value then writes[name] = backup[name] end
            backup[name] = nil
        end
    end
    for _, name in ipairs({ "graphicsOutlineMode", "raidGraphicsOutlineMode", "OutlineEngineMode", "RAIDOutlineEngineMode", EFFECT }) do
        if writes[name] then pcall(SetCVar, name, writes[name]) end
    end
    d.sparkleBackup = next(backup) and backup or nil
end
Vendor.ApplySparkle = applySparkle
local sparkle = CreateFrame("Frame")
sparkle:RegisterEvent("PLAYER_LOGIN")
sparkle:RegisterEvent("PLAYER_REGEN_ENABLED")
local waiting = false
sparkle:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if pending then C_Timer.After(4.8, function() if pending and not InCombatLockdown() then applySparkle() end end) end
        return
    end
    if not Vendor.SparkleOn() and not db().sparkleBackup then return end
    if waiting then return end
    waiting = true
    C_Timer.After(0.5, function() waiting = false; applySparkle() end)
end)

function Vendor.TransmogOn() return db().transmogTip ~= false end
local KNOWN = TRANSMOGRIFY_TOOLTIP_APPEARANCE_KNOWN or "You've collected this appearance"
local OTHER = TRANSMOGRIFY_TOOLTIP_ITEM_UNKNOWN_APPEARANCE_KNOWN or "You've collected this appearance, but not from this item"
local UNKNOWN = TRANSMOGRIFY_TOOLTIP_APPEARANCE_UNKNOWN or "You haven't collected this appearance"

local function alreadySays(tooltip)
    local name = tooltip.GetName and tooltip:GetName()
    if not name then return false end
    for i = 1, tooltip:NumLines() do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if t == KNOWN or t == OTHER or t == UNKNOWN then return true end
    end
    return false
end

local stateByLink, stateCount, currentLink = {}, 0, nil
local cacheWipe = CreateFrame("Frame")
pcall(cacheWipe.RegisterEvent, cacheWipe, "TRANSMOG_COLLECTION_UPDATED")
cacheWipe:SetScript("OnEvent", function() wipe(stateByLink) stateCount = 0 end)
local function addLine(tooltip, state)
    if currentLink and stateByLink[currentLink] == nil then
        if stateCount > 600 then wipe(stateByLink) stateCount = 0 end
        stateByLink[currentLink] = state
        stateCount = stateCount + 1
    end
    if state == "known" then
        tooltip:AddLine(Addon.UIKit.InlineTick(12) .. " " .. Addon.TrText(KNOWN), 0.45, 0.85, 0.45)
    elseif state == "other" then
        tooltip:AddLine(Addon.TrText(OTHER), 0.45, 0.85, 0.45, true)
    else
        tooltip:AddLine(Addon.TrText(UNKNOWN), 0.53, 0.67, 1)
    end
    tooltip:Show()
end

local function transmogLine(tooltip)
    if not Vendor.TransmogOn() or not (tooltip == GameTooltip or tooltip == ItemRefTooltip
        or tooltip == ShoppingTooltip1 or tooltip == ShoppingTooltip2) then return end
    local TC = C_TransmogCollection
    if not TC then return end
    local _, link = tooltip:GetItem()
    if not link or (issecretvalue and issecretvalue(link)) then return end
    local itemID = tonumber(link:match("item:(%d+)"))
    if not itemID then return end
    currentLink = link
    if C_Item and C_Item.IsDressableItemByID then
        local okD, dress = pcall(C_Item.IsDressableItemByID, itemID)
        if okD and not dress then return end
    end
    -- the answer for this link is remembered until the collection changes
    local cachedState = stateByLink[link]
    if cachedState ~= nil then
        if cachedState and not alreadySays(tooltip) then addLine(tooltip, cachedState) end
        return
    end
    if alreadySays(tooltip) then return end
    local appearanceID, sourceID
    if TC.GetItemInfo then
        local ok, a, sId = pcall(TC.GetItemInfo, link)
        if ok and a then appearanceID, sourceID = a, sId else
            ok, a, sId = pcall(TC.GetItemInfo, itemID)
            if ok and a then appearanceID, sourceID = a, sId end
        end
    end
    if sourceID and TC.PlayerHasTransmogItemModifiedAppearance then
        local okH, has = pcall(TC.PlayerHasTransmogItemModifiedAppearance, sourceID)
        if okH and has then return addLine(tooltip, "known") end
        if appearanceID and TC.GetAllAppearanceSources then
            local okS, sources = pcall(TC.GetAllAppearanceSources, appearanceID)
            for _, id in ipairs(okS and type(sources) == "table" and sources or {}) do
                local okK, known = pcall(TC.PlayerHasTransmogItemModifiedAppearance, id)
                if okK and known then return addLine(tooltip, "other") end
            end
        end
        return addLine(tooltip, "missing")
    end
    if TC.PlayerHasTransmog then
        local okP, has = pcall(TC.PlayerHasTransmog, itemID)
        if okP then return addLine(tooltip, has and "known" or "missing") end
    end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip) pcall(transmogLine, tooltip) end)
end
if Addon.Tooltips and C_TransmogCollection then
    Addon.Tooltips.Register({ key = "transmog", group = "Items", order = 20, label = "Transmog Collection Status",
        get = function() return Vendor.TransmogOn() end, set = function(on) FojjiCoreDB.transmogTip = on and true or false end })
end

function Vendor.PartyOn() return db().partyHelper == true end

function Vendor.PartyNames()
    local out = {}
    for name in tostring(db().partyNames or ""):gmatch("[^,;\n]+") do
        name = name:gsub("^%s+", ""):gsub("%s+$", "")
        if name ~= "" then out[#out + 1] = name end
    end
    return out
end

local function plain(name)
    if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then return nil end
    -- WoW Forever has no realm to cut off: the whole name is the character
    if Addon.IsForever then return (name:gsub("%s", "")):lower() end
    return (name:gsub("%-.*$", "")):lower()
end

local function members()
    local list = {}
    local raid = IsInRaid and IsInRaid()
    local n = raid and (GetNumGroupMembers() or 0) or 4
    for i = 1, n do
        local unit = (raid and "raid" or "party") .. i
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then
            local name = GetUnitName and GetUnitName(unit, true) or UnitName(unit)
            local key = plain(name)
            if key then list[#list + 1] = { unit = unit, name = name, key = key } end
        end
    end
    return list
end

local helper

local function grouped() return (IsInGroup and IsInGroup()) or (GetNumGroupMembers and GetNumGroupMembers() > 0) end

local function refreshHelper()
    if not helper then return end
    local show = false
    if Vendor.PartyOn() then
        if not grouped() then
            show = #Vendor.PartyNames() > 0
        else
            local want = {}
            for _, name in ipairs(Vendor.PartyNames()) do want[plain(name)] = true end
            for _, m in ipairs(members()) do if want[m.key] then show = true break end end
        end
    end
    helper:SetShown(show)
    if show then
        helper.disband:SetEnabled(grouped())
        helper.disband:SetAlpha(grouped() and 1 or 0.45)
    end
end

function Vendor.Disband()
    if not grouped() then return end
    local leader = UnitIsGroupLeader and UnitIsGroupLeader("player")
    if leader then
        local uninvite = (C_PartyInfo and C_PartyInfo.UninviteUnit) or UninviteUnit
        for _, m in ipairs(members()) do pcall(uninvite, m.name) end
    else
        local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
        if leave then leave() end
    end
end

function Vendor.InviteListed()
    local here = {}
    for _, m in ipairs(members()) do here[m.key] = true end
    local me = plain((Addon.FullName and Addon.FullName("player")) or UnitName("player"))
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    for _, name in ipairs(Vendor.PartyNames()) do
        local key = plain(name)
        if key and key ~= me and not here[key] and invite then
            pcall(invite, name)
        end
    end
end

local function buildHelper()
    local K = Addon.UIKit
    if helper or not K then return end
    local f = CreateFrame("Frame", "FojjiCorePartyHelper", UIParent)
    f:SetSize(6 + 18 + 6 + 64 + 4 + 62 + 6, 30)
    f:SetFrameStrata("MEDIUM")
    Addon.FreeWindow(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    K.Surface(f, "frame", 0.94, "border", 1)
    local pos = db().partyHelperPos
    if type(pos) == "table" and pos[1] then f:SetPoint(pos[1], UIParent, pos[1], pos[2] or 0, pos[3] or 0) else f:SetPoint("CENTER", 0, -180) end
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        if FojjiCoreDB then FojjiCoreDB.partyHelperPos = { point, x, y } end
    end)
    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetSize(18, 18)
    logo:SetPoint("LEFT", 6, 0)
    logo:SetTexture(K.TEX .. "logo-small-base")
    local ring = f:CreateTexture(nil, "ARTWORK", nil, 1)
    ring:SetAllPoints(logo)
    ring:SetTexture(K.TEX .. "logo-small-arc")
    K.paint(function() ring:SetVertexColor(K.C("accent")) end)
    f.disband = K.Button(f, "Disband", 64, 20, "danger")
    f.disband:SetPoint("LEFT", logo, "RIGHT", 6, 0)
    f.disband:SetScript("OnClick", Vendor.Disband)
    f.invite = K.Button(f, "Invite", 62, 20, "primary")
    f.invite:SetPoint("LEFT", f.disband, "RIGHT", 4, 0)
    f.invite:SetScript("OnClick", Vendor.InviteListed)
    f:Hide()
    helper = f
end

function Vendor.SetParty(on)
    if FojjiCoreDB then FojjiCoreDB.partyHelper = on and true or nil end
    if on then buildHelper() end
    refreshHelper()
end

function Vendor.SetPartyNames(text)
    if FojjiCoreDB then FojjiCoreDB.partyNames = text end
    refreshHelper()
end

local party = CreateFrame("Frame")
party:RegisterEvent("PLAYER_LOGIN")
party:RegisterEvent("GROUP_ROSTER_UPDATE")
party:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if Vendor.PartyOn() then buildHelper() end
    end
    refreshHelper()
end)

function Vendor.GuildInviteOn() return db().guildAccept == true end

local function inGuild(name, guid)
    if not (IsInGuild and IsInGuild()) then return false end
    if guid and IsGuildMember then
        local ok, yes = pcall(IsGuildMember, guid)
        if ok and yes then return true end
    end
    local want = plain(name)
    if not want or not GetNumGuildMembers or not GetGuildRosterInfo then return false end
    for i = 1, GetNumGuildMembers() or 0 do
        if plain((GetGuildRosterInfo(i))) == want then return true end
    end
    return false
end

local function closeInvitePopup()
    for i = 1, tonumber(STATICPOPUP_NUMDIALOGS) or 4 do
        local popup = _G["StaticPopup" .. i]
        local which = popup and popup:IsShown() and popup.which
        if which == "PARTY_INVITE" or which == "PARTY_INVITE_XREALM" then
            popup.inviteAccepted = 1
            if StaticPopup_Hide and not (Addon.GamepadUI and Addon.GamepadUI()) then StaticPopup_Hide(which) end
            return true
        end
    end
end
function Vendor.AcceptInvite()
    if not AcceptGroup then return end
    AcceptGroup()
    if not closeInvitePopup() and C_Timer then C_Timer.After(0, closeInvitePopup) end
end

local invites = CreateFrame("Frame")
invites:RegisterEvent("PARTY_INVITE_REQUEST")
invites:RegisterEvent("PLAYER_LOGIN")
invites:SetScript("OnEvent", function(_, event, name, ...)
    if not Vendor.GuildInviteOn() or db().levUseRaid == true then return end
    if event == "PLAYER_LOGIN" then
        local ask = (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster
        if ask and IsInGuild and IsInGuild() then pcall(ask) end
        return
    end
    local guid = select(6, ...)
    if type(guid) ~= "string" then guid = nil end
    if not (inGuild(name, guid) and AcceptGroup) then return end
    Vendor.AcceptInvite()
end)

function Vendor.KeywordOn() return db().levInvite == true end
function Vendor.KeywordWords() return db().levInviteWords or "inv" end
function Vendor.KeywordGuildOnly() return db().levInviteGuild ~= false end
function Vendor.RaidKeywordOn()
    local RL = Addon.RaidLead
    local d = RL and RL.DB and RL.DB()
    return d and d.invite and d.invite.keywordOn == true or false
end

-- "Use Raid Invites" on the Adventuring page: Raid Management's invite settings do the work and
-- the group ones here stand down. Until it has been set either way, the old rule holds: Raid
-- Management's keyword invites win whenever they are on.
function Vendor.UseRaidInvites()
    if not Addon.RaidLead then return false end
    local v = db().levUseRaid
    if v ~= nil then return v == true end
    return Vendor.RaidKeywordOn()
end
function Vendor.SetUseRaidInvites(on) FojjiCoreDB.levUseRaid = on and true or false end

local keyword = CreateFrame("Frame")
local function keywordWatch()
    if Vendor.KeywordOn() then keyword:RegisterEvent("CHAT_MSG_WHISPER") else keyword:UnregisterAllEvents() end
end
keyword:SetScript("OnEvent", function(_, _, text, sender)
    if not Vendor.KeywordOn() or Vendor.UseRaidInvites() then return end
    if type(text) ~= "string" or type(sender) ~= "string" or (issecretvalue and (issecretvalue(text) or issecretvalue(sender))) then return end
    if IsInRaid() then return end
    if IsInGroup() and not (UnitIsGroupLeader and UnitIsGroupLeader("player")) then return end
    if (GetNumGroupMembers() or 0) >= 5 then return end
    text = text:lower():gsub("^%s+", ""):gsub("%s+$", "")
    for word in Vendor.KeywordWords():gmatch("[^,]+") do
        if text == word:lower():gsub("^%s+", ""):gsub("%s+$", "") then
            local name = Addon.IsForever and sender or (strsplit("-", sender))
            if Vendor.KeywordGuildOnly() and not inGuild(sender) then return end
            if UnitInParty(name) then return end
            local inviteUnit = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
            if inviteUnit then pcall(inviteUnit, name) end
            return
        end
    end
end)
function Vendor.SetKeyword(on)
    FojjiCoreDB.levInvite = on and true or nil
    keywordWatch()
end
function Vendor.SetKeywordWords(v)
    v = tostring(v or ""):gsub("^%s+", ""):gsub("%s+$", "")
    FojjiCoreDB.levInviteWords = v ~= "" and v or nil
end
function Vendor.SetKeywordGuildOnly(on) if on then FojjiCoreDB.levInviteGuild = nil else FojjiCoreDB.levInviteGuild = false end end
keyword:RegisterEvent("PLAYER_LOGIN")
keyword:SetScript("OnEvent", (function(handler)
    return function(self, event, ...)
        if event == "PLAYER_LOGIN" then self:UnregisterEvent("PLAYER_LOGIN") keywordWatch() return end
        handler(self, event, ...)
    end
end)(keyword:GetScript("OnEvent")))
