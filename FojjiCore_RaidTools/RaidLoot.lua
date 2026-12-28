local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RL = Addon.RaidLead
local LP = {}
Addon.RaidLoot = LP

local STEP, KEEP, FRESH = 0.5, 20, 900
local K, box, open, hideTimer, queue
local heard = {}

local function readable(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function locked() return InCombatLockdown and InCombatLockdown() or false end
local function chatLocked()
    local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not fn then return false end
    local on = fn()
    if issecretvalue and issecretvalue(on) then return true end
    return on and true or false
end
local function cfg()
    local d = RL.DB()
    d.post = d.post or { on = false, auto = false, quality = 4, done = {} }
    return d.post
end
LP.Cfg = cfg

local function mine()
    if not IsInRaid() then return false end
    if RL.HasMasterLooter() then return RL.IsMasterLooter(RL.MyName()) end
    return readable(UnitIsGroupLeader("player")) and true or false
end

local function itemOf(link) return tonumber(link:match("|Hitem:(%d+)")) end

local function collect()
    if not (GetNumLootItems and GetLootSlotLink) then return end
    local items, source = {}, nil
    for slot = 1, readable(GetNumLootItems()) or 0 do
        local link = readable(GetLootSlotLink(slot))
        if type(link) == "string" and link:find("|Hitem:", 1, true) then
            local count, quality
            if GetLootSlotInfo then
                local _, _, n, _, q = GetLootSlotInfo(slot)
                count, quality = readable(n), readable(q)
            end
            if type(quality) ~= "number" then quality = RL.LinkQuality(link) end
            if quality >= cfg().quality then items[#items + 1] = { link = link, count = type(count) == "number" and count or 1 } end
            if not source and GetLootSourceInfo then
                local ok, guid = pcall(GetLootSourceInfo, slot)
                guid = ok and readable(guid) or nil
                source = type(guid) == "string" and guid or nil
            end
        end
    end
    if #items == 0 then return end
    if not source then
        source = ""
        for _, item in ipairs(items) do source = source .. item.link end
    end
    return { items = items, source = source }
end

local function fromBoss(source)
    local boss = RL.lastBoss
    if not boss or GetTime() - boss.t > FRESH or boss.instance ~= readable((GetInstanceInfo())) then return false end
    if source:find("^GameObject") then return true, true end
    if readable(UnitGUID("target")) == source then
        local kind = UnitClassification and readable(UnitClassification("target"))
        return kind == "worldboss" or readable(UnitLevel("target")) == -1 or readable(UnitName("target")) == boss.name, true
    end
    return not boss.offered, false
end

local function isDone(source)
    for _, s in ipairs(cfg().done or {}) do if s == source then return true end end
    return false
end
local function done(source)
    local c = cfg()
    c.done = c.done or {}
    table.insert(c.done, 1, source)
    c.done[13] = nil
end

local function alreadyPosted(loot)
    for _, item in ipairs(loot.items) do
        local t = heard[itemOf(item.link) or 0]
        if not t or GetTime() - t > 180 then return false end
    end
    return true
end

local listening
local CHAT = { "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING" }
local function listen(on)
    if on == (listening ~= nil) then return end
    if listening then listening:Cancel() listening = nil end
    if on then
        for _, e in ipairs(CHAT) do LP.frame:RegisterEvent(e) end
        listening = C_Timer.NewTimer(FRESH, function() listen(false) end)
    else
        for _, e in ipairs(CHAT) do LP.frame:UnregisterEvent(e) end
        wipe(heard)
    end
end

local function hide()
    if hideTimer then hideTimer:Cancel() hideTimer = nil end
    if box then box:Hide() end
end

local function pump()
    if not queue then return end
    local line = not chatLocked() and IsInRaid() and table.remove(queue, 1)
    if not line then queue = nil return end
    local fn = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    fn(line, "RAID")
    if #queue > 0 then C_Timer.After(STEP, pump) else queue = nil end
end

function LP.Post(loot)
    hide()
    if not loot or queue then return end
    listen(false)
    if chatLocked() then Addon.Print("Chat is locked right now, so the loot was not posted.") return end
    if not isDone(loot.source) then done(loot.source) end
    queue = {}
    for i, item in ipairs(loot.items) do queue[i] = item.count > 1 and item.link .. " x" .. item.count or item.link end
    pump()
end

local function show(loot)
    if not box then
        K = Addon.UIKit
        box = CreateFrame("Frame", "FojjiCoreLootPost", UIParent)
        box:SetFrameStrata("DIALOG")
        box:EnableMouse(true)
        K.Surface(box, "frame", 0.97, "border", 1)
        box.post = K.Button(box, "Post loot", 120, 26, "primary")
        box.post:SetPoint("LEFT", 5, 0)
        box.post:SetScript("OnClick", function() LP.Post(open) end)
        box.close = K.WindowControl(box, "close-cross", 26)
        box.close:SetPoint("LEFT", box.post, "RIGHT", 4, 0)
        box.close:SetScript("OnClick", hide)
    end
    box.post.label:SetText(Addon.Tr("Post loot (%d)"):format(#loot.items))
    box.post:SetWidth(K.OwnWidth(box.post.label) + 28)
    box:SetSize(box.post:GetWidth() + 40, 36)
    box:ClearAllPoints()
    local f = LootFrame
    local left, top = f and f:IsShown() and f:GetLeft(), f and f:IsShown() and f:GetTop()
    if left and top and top + 40 < UIParent:GetHeight() then box:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, top + 4)
    else box:SetPoint("TOP", 0, -210) end
    box:Show()
end

local function opened()
    if locked() or not mine() then return end
    local _, kind = GetInstanceInfo()
    if readable(kind) ~= "raid" then return end
    local loot = collect()
    if not loot or isDone(loot.source) then return end
    local boss, sure = fromBoss(loot.source)
    if not boss then return end
    if alreadyPosted(loot) then done(loot.source) return end
    RL.lastBoss.offered = true
    open = loot
    if cfg().auto and sure then LP.Post(loot) else show(loot) end
end

function LP.PostOpen()
    if not IsInRaid() then Addon.Print("You need to be in a raid.") return end
    local loot = collect() or open
    if not loot then Addon.Print("There is no loot to post.") return end
    LP.Post(loot)
end

local ev = CreateFrame("Frame")
LP.frame = ev
ev:SetScript("OnEvent", function(_, event, text, sender, _, _, success)
    if event == "LOOT_OPENED" then
        if hideTimer then hideTimer:Cancel() hideTimer = nil end
        opened()
    elseif event == "LOOT_CLOSED" then
        if box and box:IsShown() and not hideTimer then hideTimer = C_Timer.NewTimer(KEEP, hide) end
    elseif event == "PLAYER_REGEN_DISABLED" then
        queue = nil
        hide()
        listen(false)
    elseif event == "ENCOUNTER_END" then
        success = readable(success)
        if success == 1 or success == true then listen(true) end
    else
        text, sender = readable(text), readable(sender)
        if type(text) ~= "string" or type(sender) ~= "string" or RL.SameChar(sender, RL.MyName()) then return end
        for id in text:gmatch("|Hitem:(%d+)") do heard[tonumber(id)] = GetTime() end
        if box and box:IsShown() and open and alreadyPosted(open) then
            done(open.source)
            hide()
        end
    end
end)

local EVENTS = { "LOOT_OPENED", "LOOT_CLOSED", "PLAYER_REGEN_DISABLED", "ENCOUNTER_END" }
function LP.Watch()
    local on = cfg().on and IsInRaid() and true or false
    if on == LP.on then return end
    LP.on = on
    if on then for _, e in ipairs(EVENTS) do ev:RegisterEvent(e) end
    else
        listen(false)
        ev:UnregisterAllEvents()
        open = nil
        hide()
    end
end

local group = CreateFrame("Frame")
group:RegisterEvent("PLAYER_LOGIN")
group:RegisterEvent("GROUP_ROSTER_UPDATE")
group:SetScript("OnEvent", LP.Watch)
