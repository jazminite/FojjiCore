local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Comm = {}
FDJ.Comm = Comm

local PREFIX = "FojjiDJ2"
local SLICE, MAX_PARTS = 200, 400
local budget = Addon.NewMessageBudget()
local GAP = 0.35

local queue = {}
local serial = 0
local ticking = false

local function send(item)
    local api = C_ChatInfo
    if not api or not api.SendAddonMessage then return true end
    local ok, result = pcall(api.SendAddonMessage, PREFIX, item.text, item.channel, item.target)
    if not ok then return true end
    if result == false then return false end
    if type(result) == "number" and Enum and Enum.SendAddonMessageResult then
        local r = Enum.SendAddonMessageResult
        if result == r.AddonMessageThrottle or result == r.ChannelThrottle or result == r.GeneralError then return false end
    end
    return true
end

local function current(item, locked)
    if item.expires and GetTime() >= item.expires then return false end
    if locked or not item.valid then return true end
    local ok, keep = pcall(item.valid)
    return ok and keep
end

local function pump()
    if FDJ.Quiet() then wipe(queue) end
    local locked = queue[1] and FDJ.ChatLocked()
    while queue[1] and not current(queue[1], locked) do table.remove(queue, 1) end
    if #queue == 0 then
        ticking = false
        return
    end
    if not locked then
        local wait = budget()
        if wait then C_Timer.After(wait, pump) return end
        local item = queue[1]
        item.tries = (item.tries or 0) + 1
        if send(item) or item.tries >= 20 then table.remove(queue, 1) end
    end
    C_Timer.After(GAP, pump)
end

function Comm.Send(kind, payload, channel, target, valid)
    if FDJ.Quiet() then return false end
    channel = channel or FDJ.GroupChannel()
    if not channel then return false end
    if target and FDJ.WhisperTarget then target = FDJ.WhisperTarget(target) end
    payload = payload or ""
    local total = math.max(1, math.ceil(#payload / SLICE))
    if total > MAX_PARTS then return false end
    serial = (serial % 4095) + 1
    for i = 1, total do
        local slice = payload:sub((i - 1) * SLICE + 1, i * SLICE)
        local item = {
            text = ("%s~%x~%x~%x~%s"):format(kind, serial, i, total, slice),
            channel = channel,
            target = target,
            valid = valid,
        }
        if kind == "IR" and payload == "" then
            if queue[1] and queue[1].expires then table.remove(queue, 1) end
            item.expires = GetTime() + 5
            table.insert(queue, 1, item)
        else
            queue[#queue + 1] = item
        end
    end
    if not ticking then
        ticking = true
        pump()
    end
    return true
end

function Comm.Busy()
    return #queue
end

local CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true, GUILD = true, WHISPER = true }
local receivePart, clearGroup = Addon.NewMessageInbox(50, 180)

local guild = {}
local function readGuild()
    wipe(guild)
    if not (IsInGuild and IsInGuild()) or not GetNumGuildMembers or not GetGuildRosterInfo then return end
    for i = 1, GetNumGuildMembers() or 0 do
        local name = GetGuildRosterInfo(i)
        if type(name) == "string" and not FDJ.Secret(name) then
            if FDJ.CrossRealm and FDJ.RealmName then
                guild[(FDJ.RealmName(name) or name):lower()] = true
            else
                guild[name:lower()] = true
                guild[(name:gsub("%-.*$", "")):lower()] = true
            end
        end
    end
end
local function askRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif GuildRoster then GuildRoster() end
end
local guildDirty = true
local function trusted(sender, who)
    -- the guild list is only read when a whisper actually needs checking, not on every roster update
    if guildDirty then
        guildDirty = false
        readGuild()
    end
    if guild[sender:lower()] or guild[who:lower()] then return true end
    if UnitInParty and (UnitInParty(sender) or UnitInParty(who)) then return true end
    if UnitInRaid and (UnitInRaid(sender) or UnitInRaid(who)) then return true end
    return false
end

local PARTY_ONLY = { QS = true, QP = true, QR = true, SP = true, IR = true, RT = true }
local function nameKey(name)
    return (name:gsub("%-.*$", ""):gsub("%s", ""):lower())
end
local function partyMember(sender, leader)
    local key = nameKey(sender)
    for i = 1, 4 do
        local unit = "party" .. i
        local name = GetUnitName(unit, true)
        if type(name) == "string" and not FDJ.Secret(name) and nameKey(name) == key then
            if leader then
                local rank = UnitIsGroupLeader and UnitIsGroupLeader(unit)
                if FDJ.Secret(rank) or not rank then return end
            end
            return FDJ.Short(name)
        end
    end
end

local function receive(prefix, text, channel, sender)
    if FDJ.Quiet() then return end
    if FDJ.Secret(prefix) or prefix ~= PREFIX or FDJ.Secret(text) or FDJ.Secret(sender) or FDJ.Secret(channel) then return end
    if type(text) ~= "string" or type(sender) ~= "string" or not CHANNELS[channel] then return end
    local kind, id, index, total, slice = text:match("^(%w+)~(%x+)~(%x+)~(%x+)~(.*)$")
    if not kind then return end
    index, total = tonumber(index, 16), tonumber(total, 16)
    if not index or not total or total < 1 or total > MAX_PARTS or index < 1 or index > total then return end
    if kind == "IR" and (total ~= 1 or slice ~= "") then return end
    local who
    if PARTY_ONLY[kind] then
        if channel ~= "PARTY" and channel ~= "INSTANCE_CHAT" then return end
        who = partyMember(sender, kind == "IR")
        if not who then return end
    else
        who = FDJ.Short(sender)
    end
    if channel == "WHISPER" and not trusted(sender, who) then return end
    if FDJ.CrossRealm and FDJ.RealmName then
        if who == UnitName("player") then return end
    else
        local me = FDJ.PlayerName()
        if type(me) == "string" and not FDJ.Secret(me) and nameKey(sender) == nameKey(me) then return end
        if UnitIsUnit and UnitExists and UnitExists(sender) and UnitIsUnit(sender, "player") then return end
        local full = GetUnitName and GetUnitName("player", true)
        if type(full) == "string" and not FDJ.Secret(full) and nameKey(sender) == nameKey(full) then return end
    end
    if total == 1 then
        FDJ:Emit("FDJ_COMM", kind, slice, who, channel)
        return
    end
    local key = who .. ":" .. channel .. ":" .. kind .. ":" .. id
    local body = receivePart(key, index, total, slice, nil, channel == "GUILD" or channel == "WHISPER")
    if body then FDJ:Emit("FDJ_COMM", kind, body, who, channel) end
end

FDJ:On("PLAYER_LOGIN", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    end
    askRoster()
end)
FDJ:On("GUILD_ROSTER_UPDATE", function() guildDirty = true end)
FDJ:On("PLAYER_GUILD_UPDATE", function() askRoster(); guildDirty = true end)

FDJ:On("GROUP_LEFT", function()
    clearGroup()
    for i = #queue, 1, -1 do
        local ch = queue[i].channel
        if ch == "PARTY" or ch == "INSTANCE_CHAT" or ch == "RAID" then table.remove(queue, i) end
    end
end)
FDJ:On("CHAT_MSG_ADDON", receive)
