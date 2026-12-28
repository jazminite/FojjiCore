local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RT = {}
Addon.RaidTimers = RT

local OURS = { ["/pull"] = "FOJJIPULL", ["/break"] = "FOJJIBREAK" }
RT.PULLS, RT.BREAKS = { 5, 8, 10, 12, 15, 20, 30 }, { 3, 5, 10, 15 }

local ends = {}
local listeners = {}
function RT.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

local function db() return Addon.GroupSetups.DB() end
function RT.PullTime() return tonumber(db().pull) or 10 end
function RT.BreakTime() return tonumber(db().rest) or 5 end

local function command(word)
    local hashed = hash_SlashCmdList and hash_SlashCmdList[word:upper()]
    if type(hashed) == "function" then return hashed, hashed == SlashCmdList[OURS[word]] and OURS[word] or "" end
    local ours
    for key, fn in pairs(SlashCmdList) do
        local i = 1
        local slash = _G["SLASH_" .. tostring(key) .. i]
        while type(slash) == "string" do
            if slash:lower() == word then
                if key ~= OURS[word] then return fn, key end
                ours = fn
            end
            i = i + 1
            slash = _G["SLASH_" .. tostring(key) .. i]
        end
    end
    if ours then return ours, OURS[word] end
end
RT.Command = command

local function run(word, text)
    local fn, key = command(word)
    if not fn then return false end
    if text == "stop" then text = key == OURS[word] and "cancel" or "0" end
    return pcall(fn, text), key ~= OURS[word]
end

local function set(kind, seconds)
    ends[kind] = seconds and seconds > 0 and GetTime() + seconds or nil
    changed()
end

function RT.Left(kind)
    local t = ends[kind]
    if not t then return end
    local left = t - GetTime()
    if left <= 0 then ends[kind] = nil return end
    return left
end

function RT.Pull(seconds)
    seconds = seconds or RT.PullTime()
    db().pull = seconds
    if run("/pull", tostring(seconds)) then return end
    if C_PartyInfo and C_PartyInfo.DoCountdown then C_PartyInfo.DoCountdown(seconds) end
end
function RT.StopPull()
    if not run("/pull", "stop") and C_PartyInfo and C_PartyInfo.DoCountdown then C_PartyInfo.DoCountdown(0) end
    set("pull")
end
function RT.Break(minutes)
    minutes = minutes or RT.BreakTime()
    db().rest = minutes
    local ok, foreign = run("/break", tostring(minutes))
    if ok and foreign then set("rest", minutes * 60) end
end
function RT.StopBreak()
    run("/break", "stop")
    set("rest")
end
function RT.HasBreak() return command("/break") ~= nil end

local function hidden(...)
    if hasanysecretvalues then return hasanysecretvalues(...) end
    for i = 1, select("#", ...) do
        if issecretvalue and issecretvalue((select(i, ...))) then return true end
    end
    return false
end

local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function(_, event, a, b, channel, sender)
    if event == "START_PLAYER_COUNTDOWN" then
        if not hidden(b) and type(b) == "number" then set("pull", b) end
    elseif event == "CANCEL_PLAYER_COUNTDOWN" then
        set("pull")
    else
        if hidden(a, b, channel, sender) or a ~= "FojjiTimerAddon" or type(b) ~= "string" or type(sender) ~= "string" then return end
        if channel ~= "RAID" and channel ~= "PARTY" then return end
        local unit = Ambiguate and Ambiguate(sender, "none") or sender
        if not (UnitIsGroupLeader(unit) or UnitIsGroupAssistant(unit)) then return end
        local kind, value = strsplit(":", b)
        value = tonumber(value)
        if kind == "BREAK_CANCEL" then set("rest")
        elseif kind == "BREAK" and value and value >= 1 and value <= 3600 then set("rest", value) end
    end
end)

function RT.Watch(on)
    if on == RT.watching then return end
    RT.watching = on
    if on then
        watch:RegisterEvent("START_PLAYER_COUNTDOWN")
        watch:RegisterEvent("CANCEL_PLAYER_COUNTDOWN")
        watch:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
    else
        watch:UnregisterAllEvents()
        ends = {}
    end
end
