local _, Addon = ...

local Messages = { version = 1, prefix = "FOJJICORE" }
FojjiCore = FojjiCore or {}
FojjiCore.Messages = Messages

local PREFIX = Messages.prefix
local SLICE = 230
local GAP = 0.3
local MAX_PARTS = 18
local MAX_INBOX = 50
local MAX_WAITING = 50

local queue = {}
local listeners = {}
local GROUP = { PARTY = true, RAID = true, INSTANCE_CHAT = true }
local optIn = { GUILD = 0, WHISPER = 0 }

local function Recount()
    optIn.GUILD, optIn.WHISPER = 0, 0
    for _, list in pairs(listeners) do
        for _, l in pairs(list) do
            if l.guild then optIn.GUILD = optIn.GUILD + 1 end
            if l.whisper then optIn.WHISPER = optIn.WHISPER + 1 end
        end
    end
end

local function Accepted(channel)
    return GROUP[channel] or (optIn[channel] or 0) > 0
end
local serial = 0
local pumping = false

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

local function Locked()
    return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() == true or false
end

-- Forever blocks addon messages inside battlegrounds, so nothing is sent or left waiting there.
local function InBattleground()
    if not IsInInstance then return false end
    local ok, inside, kind = pcall(IsInInstance)
    return ok and inside and kind == "pvp" or false
end
Messages.InBattleground = InBattleground

local function GroupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end

local function SendOne(item)
    local api = C_ChatInfo
    if not (api and api.SendAddonMessage) then return true end
    local result = api.SendAddonMessage(PREFIX, item.text, item.channel, item.target)
    if result == false then return false end
    if type(result) == "number" and Enum and Enum.SendAddonMessageResult then
        local r = Enum.SendAddonMessageResult
        if result == r.AddonMessageThrottle or result == r.ChannelThrottle or result == r.GeneralError then return false end
    end
    return true
end

function Addon.NewMessageBudget()
    local nextSlot = 0
    return function()
        local now = GetTime()
        local wait = nextSlot - now - 9
        if wait > 0 then return math.max(0.01, wait) end
        nextSlot = math.max(now, nextSlot) + 1
    end
end

local budget = Addon.NewMessageBudget()
local function guildQuiet(topic)
    return topic ~= "FCV" and topic ~= "FCQ" and IsInRaid and IsInRaid()
end

local function Pump()
    if #queue == 0 then pumping = false return end
    if InBattleground() then
        for i = #queue, 1, -1 do queue[i] = nil end
        pumping = false
        return
    end
    while queue[1] and queue[1].channel == "GUILD" and guildQuiet(queue[1].topic) do
        table.remove(queue, 1)
    end
    if not queue[1] then pumping = false return end
    if not Locked() then
        local msg = queue[1].msg
        if msg.valid then
            local ok, keep = pcall(msg.valid)
            if not ok or not keep then
                for i = #queue, 1, -1 do
                    if queue[i].msg.valid == msg.valid then table.remove(queue, i) end
                end
                C_Timer.After(GAP, Pump)
                return
            end
        end
        local wait = budget()
        if wait then C_Timer.After(wait, Pump) return end
        local item = queue[1]
        item.tries = (item.tries or 0) + 1
        -- an error here must not stop the pump for the rest of the session
        local ok, sent = pcall(SendOne, item)
        if (ok and sent) or not ok or item.tries >= 20 then
            item.msg.started = true
            table.remove(queue, 1)
        end
    end
    C_Timer.After(GAP, Pump)
end

function Messages.Send(topic, message, channel, target, opts)
    if IsSecret(topic) or IsSecret(message) or IsSecret(channel) or IsSecret(target) then return false end
    if type(topic) ~= "string" or not topic:match("^[%w_]+$") or #topic > 24 then return false end
    if type(message) == "number" or type(message) == "boolean" then message = tostring(message) end
    if message == nil then message = "" end
    if type(message) ~= "string" then return false end
    if InBattleground() then return false end
    channel = channel or GroupChannel()
    if type(channel) ~= "string" or (channel == "GUILD" and guildQuiet(topic)) then return false end
    if channel == "WHISPER" and (type(target) ~= "string" or target == "") then return false end
    local slice = math.min(SLICE, 255 - #topic - 11)
    local parts = math.max(1, math.ceil(#message / slice))
    if parts > MAX_PARTS then return false end
    local key = topic .. "\0" .. channel .. "\0" .. tostring(target)
    if not (type(opts) == "table" and opts.queue) then
        for i = #queue, 1, -1 do
            if queue[i].key == key and not queue[i].msg.started then table.remove(queue, i) end
        end
    else
        local waiting, oldest = {}, nil
        for _, item in ipairs(queue) do
            if item.key == key and not item.msg.started and not waiting[item.msg] then
                waiting[item.msg] = true
                waiting[#waiting + 1] = item.msg
            end
        end
        while #waiting >= MAX_WAITING do
            oldest = table.remove(waiting, 1)
            for i = #queue, 1, -1 do
                if queue[i].msg == oldest then table.remove(queue, i) end
            end
        end
    end
    serial = (serial % 4095) + 1
    local msg = { group = GROUP[channel] or (type(opts) == "table" and opts.group == true) }
    if type(opts) == "table" and type(opts.valid) == "function" then msg.valid = opts.valid end
    local urgent = channel == "GUILD" and parts == 1 and (topic == "FCQ" or topic == "FCV")
    for i = 1, parts do
        local item = {
            key = key, msg = msg, topic = topic, channel = channel, target = channel == "WHISPER" and target or nil,
            text = ("%s~%x~%x~%x~%s"):format(topic, serial, i, parts, message:sub((i - 1) * slice + 1, i * slice)),
        }
        if urgent then table.insert(queue, 1, item) else queue[#queue + 1] = item end
    end
    if not pumping then
        pumping = true
        Pump()
    end
    return true
end

function Messages.Listen(owner, topic, fn, opts)
    if owner == nil or type(topic) ~= "string" then return end
    listeners[topic] = listeners[topic] or {}
    if type(fn) == "function" then
        opts = type(opts) == "table" and opts or {}
        listeners[topic][owner] = { fn = Addon.Guard(fn), guild = opts.guild == true, whisper = opts.whisper == true }
    else
        listeners[topic][owner] = nil
    end
    Recount()
end

function Messages.Unlisten(owner, topic)
    if owner == nil then return end
    if topic then
        if listeners[topic] then listeners[topic][owner] = nil end
    else
        for _, list in pairs(listeners) do list[owner] = nil end
    end
    Recount()
end

local function MyName()
    local name = (Addon.FullName and Addon.FullName("player")) or UnitName("player")
    if IsSecret(name) then return nil end
    return name
end

local function senderKey(name)
    if not Addon.IsForever then return name end
    return (name:gsub("%-.*$", ""):gsub("%s", ""):lower())
end

local function Deliver(topic, message, sender, channel)
    local short = Ambiguate and Ambiguate(sender, "short") or sender:gsub("%-.*$", "")
    local me = MyName()
    local fromMe = me ~= nil and senderKey(short) == senderKey(me)
    local heard = listeners[topic]
    if heard then
        for _, l in pairs(heard) do
            if GROUP[channel] or (channel == "GUILD" and l.guild) or (channel == "WHISPER" and l.whisper) then
                l.fn(message, short, channel, sender, fromMe)
            end
        end
    end
    local api = Addon.AuraAPI
    if api and api.ScanEvents then api.ScanEvents("FOJJICORE_MESSAGE", topic, message, short, channel, sender, fromMe) end
end

-- One bounded inbox per protocol. Callers validate the sender, part numbers
-- and protocol-specific limits first. Expire abandoned messages even if no
-- more traffic arrives. A long transfer stays alive while new parts arrive.
function Addon.NewMessageInbox(limit, timeout)
    local boxes, count, scheduled = {}, 0, false
    local function discard(key)
        boxes[key] = nil
        count = count - 1
    end
    local function expire()
        local now, delay = GetTime(), timeout
        for key, box in pairs(boxes) do
            local left = box.updated + timeout - now
            if left <= 0 then discard(key) else delay = math.min(delay, left) end
        end
        scheduled = count > 0
        if scheduled then C_Timer.After(math.max(0.1, delay), expire) end
    end
    local function clearGroup()
        for key, box in pairs(boxes) do
            if not box.keepOnLeave then discard(key) end
        end
    end
    return function(key, index, total, slice, show, keepOnLeave)
        if total == 1 then return slice, show end
        local now = GetTime()
        local box = boxes[key]
        if box and now - box.updated >= timeout then
            discard(key)
            box = nil
        end
        if not box then
            if count >= limit then
                local oldest, stamp = nil, math.huge
                for k, other in pairs(boxes) do
                    if other.updated < stamp then oldest, stamp = k, other.updated end
                end
                discard(oldest)
            end
            box = { total = total, got = 0, parts = {}, keepOnLeave = keepOnLeave }
            boxes[key] = box
            count = count + 1
            if not scheduled then
                scheduled = true
                C_Timer.After(timeout, expire)
            end
        end
        if box.total ~= total or box.parts[index] then return end
        box.parts[index] = slice
        box.updated = now
        if show then box.show = true end
        box.got = box.got + 1
        if box.got == total then
            discard(key)
            return table.concat(box.parts, "", 1, total), box.show
        end
    end, clearGroup
end

local receivePart, clearGroup = Addon.NewMessageInbox(MAX_INBOX, 60)
local function Receive(prefix, text, channel, sender)
    if IsSecret(prefix) or prefix ~= PREFIX then return end
    if IsSecret(text) or IsSecret(channel) or IsSecret(sender) then return end
    if type(text) ~= "string" or type(sender) ~= "string" or type(channel) ~= "string" then return end
    if not Accepted(channel) then return end
    if channel == "GUILD" and IsInRaid and IsInRaid() and not text:find("^FC[VQ]~") then return end
    local topic, id, index, total, slice = text:match("^([%w_]+)~(%x+)~(%x+)~(%x+)~(.*)$")
    if not topic then return end
    index, total = tonumber(index, 16), tonumber(total, 16)
    if not index or not total or total < 1 or total > MAX_PARTS or index < 1 or index > total then return end
    if total == 1 then
        Deliver(topic, slice, sender, channel)
        return
    end
    local key = channel .. ":" .. senderKey(sender) .. ":" .. topic .. ":" .. id
    local body = receivePart(key, index, total, slice, nil, not GROUP[channel])
    if body then Deliver(topic, body, sender, channel) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_ADDON")
events:RegisterEvent("GROUP_LEFT")
events:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_ADDON" then Receive(...) return end
    clearGroup()
    for i = #queue, 1, -1 do
        if queue[i].msg.group then table.remove(queue, i) end
    end
end)
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
end

-- Newer-version notice. Each copy says its version in one tiny message: to the guild once a session
-- (in a town or inn, out of combat) and to a group once when joining it. Copies that don't know this
-- message simply ignore it. A newer version is mentioned on every login until you update: right after
-- logging in, or as soon as it's heard in the first few minutes (never after a /reload, never in combat).
do
    local VTOPIC = "FCV"
    local guildSaid, groupSaid, wasGrouped = false, false, false
    local loginAt, waiting, toldNow

    local function parse(v)
        if type(v) ~= "string" or IsSecret(v) or #v > 16 then return nil end
        local a, b, c = v:match("^(%d+)%.(%d+)%.(%d+)$")
        a, b, c = tonumber(a), tonumber(b), tonumber(c)
        if not (a and b and c) or a > 99 or b > 999 or c > 9999 then return nil end
        return { a, b, c }
    end
    local function mine() return parse(FojjiCore_Version) end
    local function newer(x, y)
        for i = 1, 3 do
            if x[i] ~= y[i] then return x[i] > y[i] end
        end
        return false
    end
    local function fighting()
        return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
    end
    local function store() FojjiCoreDB = FojjiCoreDB or {} return FojjiCoreDB end
    Messages._newer = newer
    Messages.ParseVersion = parse

    -- the newest version heard of that is still newer than mine (forgotten once I've updated)
    local function heardNewer()
        local db, own = store(), mine()
        local v = db.newerVersion and parse(db.newerVersion)
        -- heard over a month ago and never seen again: forget it
        if v and db.newerAt and time and time() - db.newerAt > 30 * 86400 then v = nil end
        if not (v and own) or not newer(v, own) then db.newerVersion, db.newerAt = nil, nil return nil end
        return db.newerVersion
    end
    local function tell()
        local v = heardNewer()
        if not v or toldNow == v then return end
        if fighting() then waiting = true return end
        waiting = nil
        toldNow = v
        local text = Addon.Tr("A newer FojjiCore is out: |cffffd100%s|r (you have %s)."):format(v, tostring(FojjiCore_Version))
        if Addon.Print then Addon.Print(text) else print(text) end
    end
    local function justLoggedIn() return loginAt and GetTime() - loginAt < 180 end

    -- which version each guildmate or group member said they run, for this session
    Messages.versions = Messages.versions or {}
    local versionsByName = {}
    function Messages.VersionOf(name)
        if type(name) ~= "string" or IsSecret(name) then return end
        if Addon.IsForever then return versionsByName[senderKey(name)] end
        return Messages.versions[(name:match("^([^%-]+)") or name)]
    end
    -- whether that player said they run at least this version (nil: never heard)
    function Messages.HasVersion(name, want)
        local v, w = parse(Messages.VersionOf(name)), parse(want)
        if not (v and w) then return nil end
        return not newer(w, v)
    end
    Messages.Listen(Messages, VTOPIC, function(message, short)
        local theirs, own = parse(message), mine()
        if type(short) == "string" and theirs then
            Messages.versions[short] = message
            if Addon.IsForever then versionsByName[senderKey(short)] = message end
        end
        -- a big jump in the first number is more likely nonsense than a real release
        -- a jump of more than one minor version is more likely nonsense than a real release
        local sane = theirs and own and ((theirs[1] == own[1] and theirs[2] <= own[2] + 1) or (theirs[1] == own[1] + 1 and theirs[2] == 0))
        if not sane or not newer(theirs, own) then return end
        local db = store()
        local known = db.newerVersion and parse(db.newerVersion)
        if not known or newer(theirs, known) then db.newerVersion = message end
        if db.newerVersion == message and time then db.newerAt = time() end
        if justLoggedIn() then tell() end
    end, { guild = true })

    local function sendTo(channel)
        if not mine() then return false end
        return Messages.Send(VTOPIC, FojjiCore_Version, channel)
    end
    -- says my version on a channel; saying it to the guild covers the once-a-session announcement too
    function Messages.SendVersion(channel)
        local sent = sendTo(channel)
        if sent and channel == "GUILD" then guildSaid = true end
        return sent
    end
    local function tryGuild()
        if guildSaid or not (IsInGuild and IsInGuild()) then return end
        if IsInInstance and IsInInstance() == true then return end
        if sendTo("GUILD") then guildSaid = true end
    end

    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("PLAYER_UPDATE_RESTING")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("GROUP_ROSTER_UPDATE")
    f:SetScript("OnEvent", function(_, event, isLogin)
        if event == "PLAYER_ENTERING_WORLD" and not guildSaid then C_Timer.After(20 + math.random() * 20, tryGuild) end
        if event == "PLAYER_ENTERING_WORLD" then
            -- a real login, not a /reload or a loading screen
            if isLogin == true then
                loginAt, toldNow = GetTime(), nil
                C_Timer.After(12, tell)
            end
        elseif event == "PLAYER_LOGIN" then
            C_Timer.After(30 + math.random() * 60, tryGuild)
        elseif event == "PLAYER_UPDATE_RESTING" then
            if not guildSaid then C_Timer.After(5 + math.random() * 20, tryGuild) end
        elseif event == "PLAYER_REGEN_ENABLED" then
            if waiting then C_Timer.After(2, tell) end
        elseif event == "GROUP_ROSTER_UPDATE" then
            local grouped = GroupChannel() ~= nil
            if grouped and not wasGrouped then
                groupSaid = false
                C_Timer.After(8 + math.random() * 12, function()
                    if groupSaid or not GroupChannel() then return end
                    if sendTo(GroupChannel()) then groupSaid = true end
                end)
            end
            wasGrouped = grouped
        end
    end)
end
