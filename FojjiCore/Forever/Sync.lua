local _, Addon = ...
local ForeverAuras = Addon.AuraAPI or Addon.NoAuras
local LibDeflate = LibStub:GetLibrary("LibDeflate", true)
local LibSerialize = LibStub("LibSerialize", true)
local AceComm = LibStub:GetLibrary("AceComm-3.0", true)
if not (LibDeflate and LibSerialize and AceComm) then return end

local MESSAGE_PREFIX = "WA_SYNC_EVENTS"
local ALLOWED_CHANNELS = {
    ["PARTY"] = true,
    ["RAID"] = true,
    ["INSTANCE_CHAT"] = true,
    ["GUILD"] = true,
    ["OFFICER"] = true,
}

function _G.SyncEvents(channel, target, event, ...)
    local data = {
        event = event,
        payload = {...},
    }
    local serialized = LibSerialize:Serialize(data)
    local compressed = LibDeflate:CompressDeflate(serialized)
    local encoded = LibDeflate:EncodeForWoWAddonChannel(compressed)
    AceComm:SendCommMessage(MESSAGE_PREFIX, encoded, channel, target)
end

local MAX_ENCODED = 8000
local MAX_ARGS = 20
local LOCAL_ONLY = {
    WA_DELAYED_PLAYER_ENTERING_WORLD = true,
    WA_NUMEN_TIMER = true,
    WA_NUMEN_EMPHASIZED_TIMER = true,
}

local function fojjiAllowed(event)
    if not event:find("^WA_FJI_") then return true end
    return event:find("_VERSION_CHECK_REQUEST$") ~= nil or event:find("_VERSION_CHECK_RESPOND$") ~= nil
        or event:find("_BERSERK$") ~= nil or event:find("_BERSERK_%d+$") ~= nil
end

local RATE_WINDOW, RATE_MAX = 5, 15
local rate = {}
local function overLimit(sender)
    local now = GetTime()
    local r = rate[sender]
    if not r or now - r.t > RATE_WINDOW then r = { t = now, n = 0 }; rate[sender] = r end
    r.n = r.n + 1
    if r.n > RATE_MAX then return true end
    if r.n == 1 then
        for k, v in pairs(rate) do if now - v.t > 60 then rate[k] = nil end end
    end
    return false
end

local function isSecret(v) return issecretvalue ~= nil and issecretvalue(v) == true end

local function safeEvent(data)
    if type(data) ~= "table" then return nil end
    local event, payload = data.event, data.payload
    if type(event) ~= "string" or #event > 64 or not event:match("^WA_[%w_]+$") or LOCAL_ONLY[event] or not fojjiAllowed(event) then return nil end
    if payload == nil then payload = {} end
    if type(payload) ~= "table" then return nil end
    local args, n = {}, 0
    for k in pairs(payload) do
        if type(k) ~= "number" or k < 1 or k > MAX_ARGS or k % 1 ~= 0 then return nil end
        if k > n then n = k end
    end
    for i = 1, n do
        local v = payload[i]
        local t = type(v)
        if t == "string" then
            if #v > 255 then return nil end
        elseif t ~= "number" and t ~= "boolean" and t ~= "nil" then
            return nil
        end
        args[i] = v
    end
    return event, args, n
end

local function receiveSyncEvent(prefix, encoded, channel, sender)
    if isSecret(encoded) or isSecret(channel) or isSecret(sender) then return end
    if not ALLOWED_CHANNELS[channel] then
        return false
    end
    if type(encoded) ~= "string" or #encoded > MAX_ENCODED then return end
    if type(sender) ~= "string" or overLimit(sender) then return end
    local compressed = LibDeflate:DecodeForWoWAddonChannel(encoded)
    if not compressed then
        return
    end
    local serialized = Addon.Inflate(compressed, 16000)
    if type(serialized) ~= "string" or #serialized > 16000 then
        return
    end
    local success, data = LibSerialize:Deserialize(serialized)
    if not success then
        return
    end
    local event, args, n = safeEvent(data)
    if not event then return end
    ForeverAuras.ScanEvents(event, unpack(args, 1, n))
end

AceComm:RegisterComm(MESSAGE_PREFIX, receiveSyncEvent)
