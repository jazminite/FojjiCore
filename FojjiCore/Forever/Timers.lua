local _, Addon = ...
local MESSAGE_PREFIX = "FojjiTimerAddon"

C_ChatInfo.RegisterAddonMessagePrefix(MESSAGE_PREFIX)

local function handle(prefix, message, channel, sender)
    local command, value = strsplit(":", message)
    if command == "BREAK_CANCEL" then
        if Addon.AuraAPI then Addon.AuraAPI.ScanEvents("FOJJI_CORE_BREAK_TIMER", prefix, message, channel, sender) end
        Addon.Print(sender .. " cancelled the break timer.")
    elseif command == "BREAK" then
        local duration = tonumber(value)
        if duration and duration >= 1 and duration <= 3600 and duration % 1 == 0 then
            if Addon.AuraAPI then Addon.AuraAPI.ScanEvents("FOJJI_CORE_BREAK_TIMER", prefix, message, channel, sender) end
            Addon.Print(("%s started a break timer for %d:%02d."):format(sender, math.floor(duration / 60), duration % 60))
        end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
frame:SetScript("OnEvent", function(_, _, prefix, message, channel, sender)
    if hasanysecretvalues and hasanysecretvalues(prefix, message, channel, sender) then return end
    if prefix ~= MESSAGE_PREFIX or (channel ~= "RAID" and channel ~= "PARTY") then return end
    if type(sender) ~= "string" then return end
    -- "Name-Realm" isn't always a unit; the plain name is
    local unit = Ambiguate and Ambiguate(sender, "none") or sender
    if not (UnitIsGroupLeader(unit) or UnitIsGroupAssistant(unit)) then return end
    sender = Ambiguate and Ambiguate(sender, "short") or sender
    handle(prefix, message, channel, sender)
end)

local function bossMod()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return loaded and (loaded("DBM-Core") or loaded("BigWigs") or loaded("BigWigs_Core")) or false
end

SLASH_FOJJIPULL1 = "/pull"

SlashCmdList["FOJJIPULL"] = function(msg)
    if IsInGroup() and not (UnitIsGroupAssistant("player") or UnitIsGroupLeader("player")) then
        Addon.Print("You do not have permission.")
        return
    end

    if msg == "cancel" then
        SlashCmdList.COUNTDOWN("0")
        return
    end

    local duration = tonumber(msg)

    if duration and duration > 0 then
        SlashCmdList.COUNTDOWN(tostring(duration))
    else
        Addon.Print("Invalid pull time specified.")
    end
end

SLASH_FOJJIBREAK1 = "/break"

SlashCmdList["FOJJIBREAK"] = function(msg)
    -- works in a raid (leader or assistants), a party (leader) or on your own
    if IsInGroup() and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        Addon.Print(IsInRaid() and "Only the raid leader or assistants can send a break timer."
            or "Only the party leader can send a break timer.")
        return
    end

    msg = msg:match("^%s*(.-)%s*$"):lower()
    local message
    if msg == "cancel" then
        message = "BREAK_CANCEL::" .. UnitName("player")
    else
        local minutes, seconds = msg:match("^(%d+):(%d%d)$")
        minutes = tonumber(minutes or msg)
        seconds = tonumber(seconds) or 0
        if not minutes or minutes < 0 or minutes > 60 or minutes % 1 ~= 0 or seconds > 59 or minutes * 60 + seconds < 1 or minutes * 60 + seconds > 3600 then
            Addon.Print("Use /break 5, /break 3:30, or /break cancel. Maximum: 60 minutes.")
            return
        end
        message = ("BREAK:%d:%s"):format(minutes * 60 + seconds, UnitName("player"))
    end

    if not IsInGroup() then
        handle(MESSAGE_PREFIX, message, "SOLO", UnitName("player"))
        return
    end
    local channel = IsInRaid() and "RAID" or "PARTY"
    local ok, result = pcall(C_ChatInfo.SendAddonMessageLogged, MESSAGE_PREFIX, message, channel)
    if not ok then
        Addon.Print("The client could not send the logged break timer message.")
    elseif result ~= nil and result ~= true and not (Enum and Enum.SendAddonMessageResult and result == Enum.SendAddonMessageResult.Success) then
        local reason = tostring(result)
        for name, value in pairs(Enum and Enum.SendAddonMessageResult or {}) do
            if value == result then reason = name; break end
        end
        Addon.Print("Break timer message was not sent: " .. reason .. ".")
    end
end

-- DBM and BigWigs own /pull and /break when they're loaded
local hand = CreateFrame("Frame")
hand:RegisterEvent("PLAYER_LOGIN")
hand:SetScript("OnEvent", function()
    if not bossMod() then return end
    SlashCmdList["FOJJIPULL"], SLASH_FOJJIPULL1 = nil, nil
    SlashCmdList["FOJJIBREAK"], SLASH_FOJJIBREAK1 = nil, nil
end)
