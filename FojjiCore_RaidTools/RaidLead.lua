local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RL = {}
Addon.RaidLead = RL
FojjiCore = FojjiCore or {}
FojjiCore.RaidLead = RL

local PREFIX = "FJRL"
local K
local function kit() K = K or Addon.UIKit; return K end
local function say(msg) if Addon.Print then Addon.Print(msg) else print("FojjiCore: " .. msg) end end
local function trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function short(n) return (strsplit("-", n or "")) end
-- a character is its whole name, surname included
local function charKey(n) return short(n) end
local function flat(n) return (short(n):gsub("%s", ""):lower()) end
-- the same character: whole names match, or one is a first name alone and the first names match
local function sameChar(a, b)
    a, b = trim(short(a)):lower(), trim(short(b)):lower()
    if flat(a) == flat(b) then return true end
    if a:find("%s") and b:find("%s") then return false end
    return a:match("^(%S+)") == b:match("^(%S+)")
end
local function readable(v) if issecretvalue and issecretvalue(v) then return nil end return v end

local function db()
    FojjiCoreDB = FojjiCoreDB or {}
    local d = FojjiCoreDB.raidLead
    if type(d) ~= "table" then d = {}; FojjiCoreDB.raidLead = d end
    d.invite = d.invite or { keywords = "inv", keywordOn = false, guildOnly = true, autoAccept = false, autoRaid = false, maxRank = 3 }
    if not d.invite.v2 then d.invite.autoAccept, d.invite.autoRaid, d.invite.v2 = false, false, true end
    d.roles = d.roles or { promote = "", promoteOn = false, tanks = "", tanksOn = false, ml = "", mlOn = false, threshold = 4 }
    d.log = d.log or { raids = false, dungeons = false }
    if not d.log.v2 then d.log.raids, d.log.dungeons, d.log.v2 = false, false, true end
    d.attendance = d.attendance or { sessions = {} }
    d.loot = d.loot or { list = {}, minQuality = 4 }
    if not d.loot.where then d.loot.where = d.loot.raidsOnly == false and "always" or "raid"; d.loot.raidsOnly = nil end
    return d
end
RL.DB = db

local callbacks = {}
function RL:OnChange(fn) callbacks[#callbacks + 1] = fn end
local function changed(what) for i = 1, #callbacks do pcall(callbacks[i], what) end end

local function isLeader() return UnitIsGroupLeader and UnitIsGroupLeader("player") end
local function canLead() return isLeader() or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) end

local function unitList()
    local list = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do list[#list + 1] = "raid" .. i end
    else
        list[1] = "player"
        for i = 1, GetNumSubgroupMembers() do list[#list + 1] = "party" .. i end
    end
    return list
end

local function groupChannel()
    if IsInRaid() then return "RAID" end
    if IsInGroup() then return "PARTY" end
end

local function resolveList(text)
    local out = {}
    local GS = Addon.GroupSetups
    for token in (text or ""):gmatch("[^,]+") do
        token = trim(token)
        if token ~= "" then
            local name = GS and GS.KeyName and GS:KeyName(token)
            out[#out + 1] = name or token
        end
    end
    return out
end
RL.ResolveList = resolveList

local function fullName(unit)
    local n = readable(UnitName(unit)) or ""
    local i = tonumber(unit:match("^raid(%d+)$"))
    local rn = i and readable(GetRaidRosterInfo(i))
    rn = rn and short(rn) or ""
    return #rn > #n and rn or n
end

local function wholeName(unit)
    local n = fullName(unit)
    local other = Addon.FullName and Addon.FullName(unit)
    if type(other) == "string" and readable(other) then
        other = short(other)
        if #other > #n then n = other end
    end
    return n
end

local function myWholeName()
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            if readable(UnitIsUnit("raid" .. i, "player")) then return wholeName("raid" .. i) end
        end
    end
    return wholeName("player")
end

RL.Flat, RL.SameChar, RL.WholeName, RL.MyName = flat, sameChar, wholeName, myWholeName

local function rosterUnitByName(name)
    local want = flat(name)
    local lone = not trim(short(name)):find("%s")
    local hit, hitName, many
    for _, u in ipairs(unitList()) do
        local n = readable(UnitName(u))
        if n then
            if flat(n) == want then return u, n end
            -- a first name alone only counts when one person in the group has it
            if lone and sameChar(n, name) then
                if hit then many = true else hit, hitName = u, n end
            end
        end
    end
    if hit and not many then return hit, hitName end
    if Addon.GroupSetups and Addon.GroupSetups.Roster then
        local r = Addon.GroupSetups:Roster()
        local hit = Addon.GroupSetups:Resolve(r, name)
        if hit then return "raid" .. hit.index, short(hit.name) end
    end
end

local send = C_ChatInfo and (C_ChatInfo.SendAddonMessage or C_ChatInfo.SendAddonMessageLogged)
local function sendMsg(msg, channel, target)
    channel = channel or groupChannel()
    if not channel or not send then return false end
    local ok, result = pcall(send, PREFIX, msg, channel, target)
    if not ok or (issecretvalue and issecretvalue(result)) then return false end
    local codes = Enum and Enum.SendAddonMessageResult
    return result == nil or result == true or result == (codes and codes.Success or 0)
end

RL.versions = {}
local GROUP_CHANNELS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }

local function myPacks()
    local parts = {}
    local RP = FojjiCore.RaidPacks
    if RP and RP.GetPacks then
        for _, p in ipairs(RP:GetPacks()) do parts[#parts + 1] = p.key .. "=" .. tostring(p.version or "?") end
    end
    return table.concat(parts, ";")
end

local commFrame = CreateFrame("Frame")
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
commFrame:RegisterEvent("CHAT_MSG_ADDON")
commFrame:SetScript("OnEvent", function(_, _, prefix, msg, channel, sender)
    if (issecretvalue and issecretvalue(prefix)) or prefix ~= PREFIX or type(msg) ~= "string" then return end
    if not (readable(msg) and readable(channel) and readable(sender)) or type(sender) ~= "string" or #msg > 255 then return end
    local kind = msg:sub(1, 2)
    if RL.NeckMessage and (kind == "NQ" or kind == "NR") then
        RL.NeckMessage(kind, msg, channel, sender)
        return
    end
    if not GROUP_CHANNELS[channel] then
        if channel ~= "WHISPER" or not ((UnitInParty and UnitInParty(sender)) or (UnitInRaid and UnitInRaid(sender))) then return end
    end
    local full = short(sender)
    sender = charKey(full)
    if kind == "VQ" then
        if GetTime() - (RL.lastVersionAnswer or -10) < 3 then return end
        RL.lastVersionAnswer = GetTime()
        sendMsg("VR\t" .. tostring(FojjiCore_Version or "?") .. "\t" .. myPacks() .. "\t" .. (select(2, UnitClass("player")) or "") .. "\t" .. myWholeName(), channel == "WHISPER" and "WHISPER" or nil, channel == "WHISPER" and full or nil)
    elseif kind == "VR" then
        local _, ver, packs, class, who = strsplit("\t", msg)
        if who and trim(who) ~= "" and sameChar(who, full) then
            full = trim(who)
            sender = charKey(full)
        end
        local p = {}
        for pair in (packs or ""):gmatch("[^;]+") do
            local k, v = pair:match("^([^=]+)=(.*)$")
            if k then p[k] = v end
        end
        RL.versions[sender] = { fc = ver, packs = p, t = GetTime(), full = full, class = class ~= "" and class or nil }
        changed("versions")
    end
end)

function RL:CheckVersions()
    wipe(self.versions)
    local me = charKey(myWholeName())
    self.versions[me] = { fc = tostring(FojjiCore_Version or "?"), packs = {}, t = GetTime(), full = me, class = select(2, UnitClass("player")) }
    for pair in myPacks():gmatch("[^;]+") do
        local k, v = pair:match("^([^=]+)=(.*)$")
        if k then self.versions[me].packs[k] = v end
    end
    if not groupChannel() then say("Not in a group - showing your own versions only.") end
    sendMsg("VQ")
    self.versionAsked = GetTime()
    changed("versions")
end

local inviteUnit = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
local convertToRaid = (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid

local function invite(name)
    if not name or name == "" or not inviteUnit then return end
    if UnitInRaid(name) or UnitInParty(name) then return end
    if db().invite.autoRaid and IsInGroup() and not IsInRaid() and isLeader() and GetNumGroupMembers() >= 5 and convertToRaid then convertToRaid() end
    pcall(inviteUnit, name)
end

local queue, queueTimer = {}, nil
local WAVE, PATIENCE = 10, 60
local needRaid, nextWave, giveUp
local function inviteFour()
    for _ = 1, 4 do
        if #queue == 0 then return end
        invite(table.remove(queue, 1))
    end
end
local function pump()
    queueTimer = nil
    if needRaid and not IsInRaid() then
        if IsInGroup() then
            if isLeader() and convertToRaid then convertToRaid() end
        elseif #queue > 0 and GetTime() >= nextWave then
            inviteFour()
            nextWave, giveUp = GetTime() + WAVE, GetTime() + PATIENCE
        end
        if GetTime() < giveUp then
            queueTimer = C_Timer.NewTimer(1, pump)
        else
            if #queue > 0 then say("The group did not become a raid, so " .. #queue .. " more were not invited.") end
            wipe(queue)
            needRaid = nil
        end
        return
    end
    inviteFour()
    if #queue > 0 then queueTimer = C_Timer.NewTimer(1.2, pump) else needRaid = nil end
end
function RL:InviteNames(names, asRaid)
    if asRaid and IsInGroup() and not isLeader() and not (IsInRaid() and Addon.GroupSetups.CanMove()) then
        say(IsInRaid() and "Only the raid leader or assistants can invite." or "You need to lead the group.")
        return
    end
    local me = UnitName("player")
    local added = 0
    for _, n in ipairs(names) do
        n = trim(short(n))
        if n ~= "" and flat(n) ~= flat(me) then queue[#queue + 1] = n; added = added + 1 end
    end
    if added == 0 then say("Nobody to invite.") return end
    if asRaid then needRaid, nextWave, giveUp = true, 0, GetTime() + PATIENCE end
    say("Inviting " .. added .. " player" .. (added == 1 and "" or "s") .. "...")
    if not queueTimer then pump() end
end

function RL:GuildRanks()
    local ranks = {}
    if GuildControlGetNumRanks then
        for i = 1, GuildControlGetNumRanks() do ranks[i] = GuildControlGetRankName(i) end
    end
    return ranks
end

function RL:InviteGuild(maxRank)
    if not IsInGuild() then say("You are not in a guild.") return end
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() elseif GuildRoster then GuildRoster() end
    local names = {}
    for i = 1, GetNumGuildMembers() do
        local name, _, rankIndex, _, _, _, _, _, online = GetGuildRosterInfo(i)
        if name and online and rankIndex and rankIndex + 1 <= maxRank then names[#names + 1] = name end
    end
    self:InviteNames(names)
end

function RL:InviteRoster()
    local GS = Addon.GroupSetups
    local names = GS and GS.RosterNames and GS:RosterNames() or {}
    if #names == 0 then say("No roster imported - import a roster under Raid Data > Roster first.") return end
    self:InviteNames(names)
end

local function isGuildMate(name)
    if not IsInGuild() then return false end
    name = short(name):lower()
    for i = 1, GetNumGuildMembers() do
        local n = GetGuildRosterInfo(i)
        if n and short(n):lower() == name then return true end
    end
    return false
end

local function isFriend(name)
    name = short(name):lower()
    if C_FriendList and C_FriendList.GetNumFriends then
        for i = 1, C_FriendList.GetNumFriends() do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info and info.name and short(info.name):lower() == name then return true end
        end
    end
    return false
end

local inviteFrame = CreateFrame("Frame")
inviteFrame:RegisterEvent("CHAT_MSG_WHISPER")
inviteFrame:RegisterEvent("PARTY_INVITE_REQUEST")
inviteFrame:SetScript("OnEvent", function(_, event, a1, a2)
    local c = db().invite
    if event == "CHAT_MSG_WHISPER" then
        if not c.keywordOn then return end
        -- "Use Raid Invites" switched off on the Adventuring page: outside a raid the group's own keyword invites answer
        local V = Addon.Vendor
        if V and V.UseRaidInvites and not V.UseRaidInvites() and V.KeywordOn and V.KeywordOn() and not IsInRaid() then return end
        local text, sender = readable(a1), readable(a2)
        if not text or not sender then return end
        if IsInGroup() and not canLead() then return end
        text = trim(text):lower()
        for word in (c.keywords or ""):gmatch("[^,]+") do
            if text == trim(word):lower() then
                if c.guildOnly and not isGuildMate(sender) then return end
                invite(short(sender))
                return
            end
        end
    elseif event == "PARTY_INVITE_REQUEST" then
        local from = readable(a1)
        if c.autoAccept and from and (isGuildMate(from) or isFriend(from)) then
            if Addon.Vendor and Addon.Vendor.AcceptInvite then
                Addon.Vendor.AcceptInvite()
            else
                AcceptGroup()
                if StaticPopup_Hide and not (Addon.GamepadUI and Addon.GamepadUI()) then StaticPopup_Hide("PARTY_INVITE") end
            end
        end
    end
end)

local THRESHOLDS = { [2] = "Uncommon", [3] = "Rare", [4] = "Epic" }
RL.THRESHOLDS = THRESHOLDS

local P = C_PartyInfo
local ML_ENUM = Enum and Enum.LootMethod and (Enum.LootMethod.Masterlooter or Enum.LootMethod.MasterLooter or Enum.LootMethod.Master)

local function getLootMethod()
    if GetLootMethod then return GetLootMethod() end
    if P and P.GetLootMethod then return P.GetLootMethod() end
end

function RL.HasMasterLooter()
    local method = readable((getLootMethod()))
    return method == "master" or ML_ENUM ~= nil and method == ML_ENUM
end

function RL.IsMasterLooter(name)
    local method, partyIndex, raidIndex = getLootMethod()
    if not (method == "master" or (ML_ENUM and method == ML_ENUM)) then return false end
    local current = raidIndex and GetRaidRosterInfo(raidIndex)
    return current ~= nil and sameChar(current, name)
end

if SetLootMethod or (P and P.SetLootMethod) then
    function RL.SetMasterLooter(name)
        local ok
        if SetLootMethod then ok = pcall(SetLootMethod, "master", name) end
        if not ok and P and P.SetLootMethod then
            ok = pcall(P.SetLootMethod, ML_ENUM or 2, name)
            if not ok then ok = pcall(P.SetLootMethod, "master", name) end
        end
        return ok
    end
end

function RL.SetThreshold(q)
    local get = GetLootThreshold or (P and P.GetLootThreshold)
    local set = SetLootThreshold or (P and P.SetLootThreshold)
    if set and (not get or get() ~= q) then pcall(set, q) end
end

function RL:ApplyRoles(manual)
    if not IsInRaid() then if manual then say("You need to be in a raid.") end return end
    if not isLeader() then if manual then say("You need to be raid leader.") end return end
    local r = db().roles
    local did = {}
    -- automatic runs try each role once a minute at most, so a refused call isn't repeated (and announced)
    -- on every roster change
    RL.tried = RL.tried or {}
    local function fresh(k)
        if manual then return true end
        if GetTime() - (RL.tried[k] or -999) < 60 then return false end
        RL.tried[k] = GetTime()
        return true
    end
    if r.promoteOn or manual then
        local promote = PromoteToAssistant or C_PartyInfo and C_PartyInfo.PromoteToAssistant
        local function lift(u, name)
            if not promote or UnitIsGroupAssistant(u) or UnitIsGroupLeader(u) then return end
            if not manual and RL.demoted and RL.demoted[flat(wholeName(u))] then return end
            if fresh("as" .. name) and pcall(promote, u) then did[#did + 1] = Addon.Tr("%s assist"):format(name) end
        end
        for _, n in ipairs(resolveList(r.promote)) do
            local u, name = rosterUnitByName(n)
            if u then lift(u, name) end
        end
        if (r.promoteRank or 0) > 0 and IsInGuild() then
            local ranks = {}
            for i = 1, GetNumGuildMembers() do
                local name, _, rankIndex = GetGuildRosterInfo(i)
                name, rankIndex = readable(name), readable(rankIndex)
                if type(name) == "string" and rankIndex and rankIndex + 1 <= r.promoteRank then ranks[flat(name)] = true end
            end
            for i = 1, GetNumGroupMembers() do
                local u = "raid" .. i
                local name = wholeName(u)
                if ranks[flat(name)] then lift(u, name) end
            end
        end
    end
    if (r.tanksOn or manual) and SetPartyAssignment then
        for _, n in ipairs(resolveList(r.tanks)) do
            local u, name = rosterUnitByName(n)
            if u and not (GetPartyAssignment and GetPartyAssignment("MAINTANK", u)) and fresh("mt" .. name) then
                if pcall(SetPartyAssignment, "MAINTANK", u) then did[#did + 1] = Addon.Tr("%s main tank"):format(name) end
            end
        end
    end
    if r.mlOn or manual then
        local master
        for _, n in ipairs(resolveList(r.ml)) do
            local u, name = rosterUnitByName(n)
            if u and UnitIsConnected(u) then master = name break end
        end
        if not master then
            if manual and trim(r.ml or "") ~= "" then say("Master looter: nobody on that list is in the raid.") end
        elseif not RL.SetMasterLooter then
            if manual then say("Master looter: this game client has no way to set the loot method.") end
        elseif RL.IsMasterLooter(master) then
        elseif fresh("ml" .. master) and RL.SetMasterLooter(master) then
            did[#did + 1] = Addon.Tr("%s master looter"):format(master)
            C_Timer.After(1, function() RL.SetThreshold(r.threshold) end)
        elseif manual then
            say(Addon.Tr("Master looter: the game refused to set %s."):format(master))
        end
    end
    if #did > 0 then say(Addon.Tr("Raid roles: %s."):format(table.concat(did, ", "))) elseif manual then say("Raid roles already set.") end
end

local rolesFrame = CreateFrame("Frame")
rolesFrame:RegisterEvent("GROUP_ROSTER_UPDATE")
rolesFrame:SetScript("OnEvent", function()
    local r = db().roles
    if not (r.promoteOn or r.tanksOn or r.mlOn) or InCombatLockdown() then return end
    if rolesFrame.t then rolesFrame.t:Cancel() end
    rolesFrame.t = C_Timer.NewTimer(1.5, function()
        rolesFrame.t = nil
        if not InCombatLockdown() then RL:ApplyRoles(false) end
    end)
end)

local logFrame = CreateFrame("Frame")
logFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
logFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
logFrame:SetScript("OnEvent", function()
    if not LoggingCombat then return end
    C_Timer.After(1, function()
        local c = db().log
        local _, kind = IsInInstance()
        local want = (kind == "raid" and c.raids) or (kind == "party" and c.dungeons)
        if want and not LoggingCombat() then
            LoggingCombat(true)
            RL.startedLog = true
            say(Addon.Tr("Combat logging |cff44ff88on|r (%s)."):format(GetInstanceInfo() or kind))
        elseif not want and RL.startedLog and LoggingCombat() then
            LoggingCombat(false)
            RL.startedLog = nil
            say("Combat logging |cffff8866off|r.")
        end
    end)
end)

if Addon.IsForever then
    local ONYXIA, NECK = 249, 16309
    local check, lastReply
    local function blocked()
        return InCombatLockdown() or (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown())
            or (FojjiCore.Messages and FojjiCore.Messages.InBattleground and FojjiCore.Messages.InBattleground())
    end
    local function neckStatus()
        local equipped = C_Item and C_Item.IsEquippedItem or IsEquippedItem
        if equipped then
            local ok, worn = pcall(equipped, NECK)
            if not ok or (issecretvalue and issecretvalue(worn)) then return end
            if worn then return "Y" end
        end
        local count = C_Item and C_Item.GetItemCount or GetItemCount
        if not count then return end
        local ok, n = pcall(count, NECK, false, false, false, false)
        if ok and type(readable(n)) == "number" and n >= 0 then return n > 0 and "Y" or "N" end
    end
    local function fromLeader(sender)
        if not IsInRaid() or readable(isLeader()) then return false end
        local key = flat(sender)
        for i = 1, GetNumGroupMembers() do
            local name, rank = GetRaidRosterInfo(i)
            if readable(rank) == 2 then
                return type(readable(name)) == "string" and flat(name) == key
            end
        end
        return false
    end
    local function report(label, colour, names)
        if #names == 0 then return end
        table.sort(names)
        local title = colour .. Addon.Tr(label) .. " (" .. #names .. ")|r  "
        local line = ""
        for _, name in ipairs(names) do
            if #line + #name > 180 then say(title .. line); line = "" end
            line = line == "" and name or (line .. ", " .. name)
        end
        say(title .. line)
    end
    local function finishCheck()
        local poll = check
        check = nil
        if not (IsInRaid() and readable(isLeader())) then return end
        if blocked() then say("Amulet checks are unavailable in combat or while chat is locked.") return end
        local total = GetNumGroupMembers()
        local has, missing, silent, offline = {}, {}, {}, {}
        for i = 1, total do
            local name, _, _, _, _, _, _, online = GetRaidRosterInfo(i)
            if type(readable(name)) == "string" and name ~= "" then
                local answer = poll.answers[flat(name)]
                local list = silent
                if readable(online) == false then list = offline
                elseif answer == "Y" then list = has
                elseif answer == "N" then list = missing end
                list[#list + 1] = short(name)
            end
        end
        say(Addon.Tr("Drakefire Amulet   %d/%d confirmed"):format(#has, total))
        if #has < total then report("Has amulet", "|cff44ff88", has) end
        report("Offline", "|cffaaaaaa", offline)
        report("No reply", "|cffffcc44", silent)
        report("Missing", "|cffff5555", missing)
    end
    function RL:CheckOnyxia()
        if not (IsInRaid() and readable(isLeader())) then say("Only the raid leader can check amulets.") return end
        if check then say("Amulet check already in progress.") return end
        if blocked() then say("Amulet checks are unavailable in combat or while chat is locked.") return end
        local id = tostring(math.floor(GetTime() * 1000))
        local answers = {}
        for i = 1, GetNumGroupMembers() do
            local name = readable(GetRaidRosterInfo(i))
            if type(name) == "string" and name ~= "" then
                local me = readable(UnitIsUnit("raid" .. i, "player"))
                answers[flat(name)] = me and (neckStatus() or "?") or "-"
            end
        end
        check = { id = id, answers = answers }
        if not sendMsg("NQ\t" .. id, "RAID") then
            check = nil
            say("Could not send the amulet check.")
            return
        end
        say("Checking Drakefire Amulets...")
        C_Timer.After(5, finishCheck)
    end
    function RL.NeckMessage(kind, msg, channel, sender)
        if #msg > 22 or sender == "" then return end
        if kind == "NR" then
            if not check or channel ~= "WHISPER" then return end
            local id, status = msg:match("^NR\t(%d+)\t([YN])$")
            if id ~= check.id then return end
            local key = flat(sender)
            if check.answers[key] == "-" then check.answers[key] = status end
            return
        end
        if channel ~= "RAID" or (lastReply and GetTime() - lastReply < 3) then return end
        local id = msg:match("^NQ\t(%d+)$")
        if not id or blocked() or db().replyAmulet == false or not fromLeader(sender) then return end
        lastReply = GetTime()
        C_Timer.After(0.15 + math.random() * 0.85, function()
            if blocked() or db().replyAmulet == false or not fromLeader(sender) then return end
            local status = neckStatus()
            if status then sendMsg("NR\t" .. id .. "\t" .. status, "WHISPER", sender) end
        end)
    end

    local box, timer, asked
    local function inOnyxia()
        local name, kind, _, _, _, _, _, id = GetInstanceInfo()
        if kind ~= "raid" then return false end
        return readable(id) == ONYXIA or readable(name) == "Onyxia's Lair"
    end
    local function hide()
        if timer then timer:Cancel(); timer = nil end
        if box then box:Hide() end
    end
    local function ask()
        hide()
        if not (IsInRaid() and isLeader()) then return end
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() then
            say("Chat is locked right now, so the raid was not asked.")
            return
        end
        local _, link = (C_Item and C_Item.GetItemInfo or GetItemInfo)(NECK)
        local send = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
        send("Onyxia's Lair: do you have your " .. (link or "Drakefire Amulet") .. " on you? You need it to get in.", "RAID_WARNING")
    end
    local function show()
        kit()
        if not box then
            box = CreateFrame("Frame", "FojjiCoreNeckAsk", UIParent)
            box:SetFrameStrata("DIALOG")
            box:SetPoint("TOP", 0, -150)
            box:EnableMouse(true)
            K.Surface(box, "frame", 0.98, "accent", 0.85)
            box.title = K.T(box, 14, "white")
            box.title:SetPoint("TOPLEFT", 14, -12)
            box.title:SetText("Onyxia's Lair")
            box.ask = K.Button(box, "Ask the raid for Drakefire Amulets", 240, 26, "primary")
            box.ask:SetPoint("TOPLEFT", 14, -38)
            box.ask:SetScript("OnClick", ask)
            box.close = K.Button(box, "Close", 70, 26)
            box.close:SetPoint("LEFT", box.ask, "RIGHT", 6, 0)
            box.close:SetScript("OnClick", hide)
        end
        for _, b in ipairs({ box.ask, box.close }) do
            local w = b.label.GetUnboundedStringWidth and b.label:GetUnboundedStringWidth() or b.label:GetStringWidth() or 0
            if w > 0 then b:SetWidth(math.ceil(w) + 28) end
        end
        box:SetSize(14 + box.ask:GetWidth() + 6 + box.close:GetWidth() + 14, 76)
        box:Show()
    end
    local neckFrame = CreateFrame("Frame")
    neckFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    neckFrame:SetScript("OnEvent", function(_, _, _, reloading)
        if reloading then return end
        C_Timer.After(1.5, function()
            if not inOnyxia() then
                asked = nil
                hide()
                return
            end
            if asked or not (IsInRaid() and isLeader()) then return end
            asked = true
            if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, NECK) end
            hide()
            show()
            timer = C_Timer.NewTimer(10, function() timer = nil; if box then box:Hide() end end)
        end)
    end)
end

local function currentSession(name)
    local sessions = db().attendance.sessions
    local today = date("%Y-%m-%d")
    for i = #sessions, 1, -1 do
        local s = sessions[i]
        if s.date == today and s.instance == name then return s end
    end
    local s = { date = today, instance = name, start = time(), members = {}, bosses = {} }
    sessions[#sessions + 1] = s
    while #sessions > 60 do table.remove(sessions, 1) end
    return s
end

local attFrame = CreateFrame("Frame")
attFrame:RegisterEvent("ENCOUNTER_END")
attFrame:SetScript("OnEvent", function(_, event, encounterID, encounterName, _, _, success)
    success = readable(success)
    if event ~= "ENCOUNTER_END" or (success ~= 1 and success ~= true) or not IsInRaid() then return end
    local instance, kind = GetInstanceInfo()
    instance = readable(instance)
    if readable(kind) ~= "raid" or not instance then return end
    local name = readable(encounterName)
    RL.lastBoss = { name = name, instance = instance, t = GetTime() }
    local session, list = nil, {}
    for i = 1, GetNumGroupMembers() do
        local player, _, _, _, _, class, _, online = GetRaidRosterInfo(i)
        player = readable(player)
        if readable(online) and type(player) == "string" and player ~= "" then
            session = session or currentSession(instance)
            local key = short(player)
            session.members[key] = readable(class) or session.members[key] or ""
            list[#list + 1] = key
        end
    end
    if not session then return end
    session.bosses[#session.bosses + 1] = {
        name = name or ("Encounter " .. tostring(readable(encounterID) or "?")), kill = true, t = time(), members = list,
    }
    changed("attendance")
end)

-- Older nights include wipes. Only the boss rosters tell us who was there for a kill.
function RL:Sessions(days)
    local cutoff = days and (time() - days * 86400) or 0
    local nights = {}
    for index, s in ipairs(db().attendance.sessions) do
        if (s.start or 0) >= cutoff then
            local night = { date = s.date, instance = s.instance, start = s.start, source = s, index = index,
                members = {}, bosses = {}, players = 0 }
            for _, boss in ipairs(s.bosses or {}) do
                if boss.kill == true or boss.kill == 1 then
                    night.bosses[#night.bosses + 1] = boss
                    for _, player in ipairs(boss.members or {}) do
                        if not night.members[player] then
                            night.members[player] = s.members and s.members[player] or ""
                            night.players = night.players + 1
                        end
                    end
                end
            end
            if #night.bosses > 0 then nights[#nights + 1] = night end
        end
    end
    return nights
end

function RL:AttendanceTable(days, selected, boss)
    local nights = self:Sessions(days)
    local total, seen, class, current = #nights, {}, {}
    for _, night in ipairs(nights) do
        if night.source == selected then current = night break end
    end
    if current then
        total = #current.bosses
        class = current.members
        for _, kill in ipairs(current.bosses) do
            for _, n in ipairs(kill.members or {}) do seen[n] = (seen[n] or 0) + 1 end
        end
        if boss then
            local roster = {}
            for _, n in ipairs(boss.members or {}) do roster[n] = seen[n] end
            seen = roster
        end
    else
        for _, night in ipairs(nights) do
            for n, c in pairs(night.members) do seen[n] = (seen[n] or 0) + 1; class[n] = c end
        end
    end
    local rows = {}
    for n, count in pairs(seen) do
        rows[#rows + 1] = { name = n, class = class[n], count = count, pct = math.floor(count / total * 100 + 0.5) }
    end
    table.sort(rows, function(a, b) if a.count ~= b.count then return a.count > b.count end return a.name < b.name end)
    return rows, total, nights, current
end

function RL:AttendanceCSV(days, selected, boss)
    local rows, total, _, current = self:AttendanceTable(days, selected, boss)
    local out = { current and "name,class,kills,of,percent" or "name,class,raids,of,percent" }
    for _, r in ipairs(rows) do out[#out + 1] = ("%s,%s,%d,%d,%d"):format(r.name, r.class or "", r.count, total, r.pct) end
    return table.concat(out, "\n")
end

function RL:DeleteSession(i)
    local night = self:Sessions()[i]
    if night then table.remove(db().attendance.sessions, night.index); changed("attendance") end
end

local function patternFrom(fmt)
    if not fmt then return nil end
    local p = fmt:gsub("([%(%)%.%[%]%*%+%-%?%^%$])", "%%%1")
    p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. p .. "$"
end
local LOOT_PATTERNS = {
    { patternFrom(LOOT_ITEM_MULTIPLE), "other", true },
    { patternFrom(LOOT_ITEM), "other" },
    { patternFrom(LOOT_ITEM_SELF_MULTIPLE), "self", true },
    { patternFrom(LOOT_ITEM_SELF), "self" },
}

local QUALITY_HEX = { ffa335ee = 4, ff0070dd = 3, ff1eff00 = 2, ffff8000 = 5, ffffffff = 1, ff9d9d9d = 0 }
local function linkQuality(link)
    local q = C_Item and C_Item.GetItemQualityByID and select(2, pcall(C_Item.GetItemQualityByID, link))
    if type(q) == "number" then return q end
    local info = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local quality
    if info then quality = select(3, info(link)) end
    if quality then return quality end
    local hex = link:match("|c(%x%x%x%x%x%x%x%x)")
    return hex and QUALITY_HEX[hex:lower()] or 1
end

RL.LinkQuality = linkQuality

-- Same local calendar day and instance as Attendance, including loot without a kill.
-- Keep each night's drops in acquisition order so recording a drop is an append.
local function appendLoot(nights, e)
    local day = e.t and date("%Y-%m-%d", e.t) or ""
    local instance = e.instance or ""
    local n = #nights
    local night = nights[n]
    if not night or night.date ~= day or night.instance ~= instance then
        night = nil
        for i = n, 1, -1 do
            local other = nights[i]
            if other.date ~= day then break end
            if other.instance == instance then night = table.remove(nights, i) break end
        end
        night = night or { date = day, instance = instance, items = {} }
        nights[#nights + 1] = night
    end
    night.items[#night.items + 1] = e
end

function RL:LootNights()
    local c = db().loot
    if not c.nights or (c.list and #c.list > 0) then
        -- Older versions store the newest item first. Keep their list available
        -- in case an earlier build records more loot between logins.
        local nights = {}
        for i, night in ipairs(c.nights or {}) do nights[i] = night end
        local list = c.list or {}
        for i = #list, 1, -1 do appendLoot(nights, list[i]) end
        c.nights, c.list = nights, {}
    end
    return c.nights
end

local lootFrame = CreateFrame("Frame")
lootFrame:RegisterEvent("CHAT_MSG_LOOT")
lootFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
lootFrame:SetScript("OnEvent", function(_, event, msg)
    if event == "PLAYER_ENTERING_WORLD" then RL.lastBoss = nil return end
    msg = readable(msg)
    if not msg then return end
    local c = db().loot
    local instName, kind = GetInstanceInfo()
    instName, kind = readable(instName), readable(kind)
    if c.where == "raid" and kind ~= "raid" then return end
    if c.where == "instance" and kind ~= "raid" and kind ~= "party" then return end
    for _, p in ipairs(LOOT_PATTERNS) do
        if p[1] then
            local a, b = msg:match(p[1])
            if a then
                local who, link
                if p[2] == "self" then who, link = (Addon.FullName and Addon.FullName("player")) or readable(UnitName("player")), a else who, link = a, b end
                if link and link:find("|Hitem:") then
                    if linkQuality(link) >= (c.minQuality or 4) then
                        local last = RL.lastBoss
                        local boss = kind == "raid" and last and last.instance == instName and GetTime() - last.t < 600 and last.name or nil
                        appendLoot(RL:LootNights(), { who = short(who), link = link, t = time(), instance = instName, boss = boss })
                        changed("loot")
                    end
                end
                return
            end
        end
    end
end)

local function lootItem(e)
    return e.link:match("%[(.-)%]") or e.link
end

-- Without a search, skip whole nights outside the page. Only materialise the
-- requested rows unless exporting or confirming a removal.
function RL:Loot(selected, query, offset, limit)
    local nights, matches, count = self:LootNights(), {}, 0
    local first = (offset or 0) + 1
    local last = (offset or 0) + (limit or math.huge)
    query = trim(query):lower()
    for i = #nights, 1, -1 do
        local night = nights[i]
        if not selected or selected == night then
            local items = night.items
            if query == "" or night.instance:lower():find(query, 1, true) or night.date:find(query, 1, true) then
                local start = #items - math.max(0, first - count - 1)
                local stop = math.max(1, #items - (last - count) + 1)
                for j = start, stop, -1 do matches[#matches + 1] = items[j] end
                count = count + #items
            else
                for j = #items, 1, -1 do
                    local e = items[j]
                    if (e.who or ""):lower():find(query, 1, true) or lootItem(e):lower():find(query, 1, true)
                        or (e.boss or ""):lower():find(query, 1, true) then
                        count = count + 1
                        if count >= first and count <= last then matches[#matches + 1] = e end
                    end
                end
            end
            if selected then break end
        end
    end
    return matches, count
end

local function csvField(value)
    return '"' .. (value or ""):gsub('"', '""') .. '"'
end
function RL:LootCSV(selected, query)
    local out = { "date,player,item,boss,instance" }
    local rows = self:Loot(selected, query)
    for _, e in ipairs(rows) do
        out[#out + 1] = table.concat({ e.t and date("%Y-%m-%d %H:%M", e.t) or "", csvField(e.who),
            csvField(lootItem(e)), csvField(e.boss), csvField(e.instance) }, ",")
    end
    return table.concat(out, "\n")
end
function RL:ClearLoot(rows)
    local nights = self:LootNights()
    if not rows then
        for _, night in ipairs(nights) do wipe(night.items) end
        wipe(nights)
    else
        -- A new drop may have arrived while the confirmation was open.
        local remove = {}
        for _, e in ipairs(rows) do remove[e] = true end
        for i = #nights, 1, -1 do
            local items, keep = nights[i].items, 0
            for j = 1, #items do
                if not remove[items[j]] then keep = keep + 1; items[keep] = items[j] end
            end
            for j = #items, keep + 1, -1 do items[j] = nil end
            if keep == 0 then table.remove(nights, i) end
        end
    end
    changed("loot")
end

function RL.Slash(cmd, rest)
    if cmd == "onyxia" and RL.CheckOnyxia then RL:CheckOnyxia() return true end
    if cmd == "raidversions" then RL:CheckVersions(); FojjiCore:ToggleOptions("raidlead"); if Addon.RaidLeadPage then Addon.RaidLeadPage.SelectView("versions") end return true end
    if cmd == "raiddata" and Addon.RaidData then FojjiCore:ToggleOptions("assignments"); if Addon.AssignmentsPage then Addon.AssignmentsPage.SelectView("raiddata") end return true end
    if cmd == "loot" and Addon.RaidLoot then Addon.RaidLoot.PostOpen() return true end
    if cmd == "ready" and Addon.ReadyCheck then Addon.ReadyCheck.Open() return true end
    if cmd == "roles" then RL:ApplyRoles(true) return true end
    if cmd == "invite" then
        if rest == "guild" then RL:InviteGuild(db().invite.maxRank) else RL:InviteRoster() end
        return true
    end
    return false
end

local function classColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return ("|cff%02x%02x%02x"):format(math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255)) end
    return "|cffd8dbe0"
end

local function lootTip(b)
    if not b.entry or not GameTooltip then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(b.entry)
    GameTooltip:Show()
end
local function hideLootTip(b)
    if GameTooltip and GameTooltip:GetOwner() == b then GameTooltip:Hide() end
end
local function lootClick(link)
    if not link then return end
    if Addon.IsLinkClick and Addon.IsLinkClick("LeftButton") and Addon.InsertLink(link) then return end
    if HandleModifiedItemClick and HandleModifiedItemClick(link) then return end
    if IsModifiedClick and IsModifiedClick() then return end
    local item = link:match("|H(item:[^|]+)|h")
    if item and SetItemRef then SetItemRef(item, link, "LeftButton") end
end

local function Table(card, columns, onClick)
    local height = onClick and 26 or 20
    local t = CreateFrame("Frame")
    t.cols, t.rows = columns, {}
    t.head = {}
    local function cell(parent, i, size, color)
        local fs = K.T(parent, size, color)
        fs:SetJustifyH(columns[i].align or "LEFT")
        if columns[i].wrap then fs:SetWordWrap(true) end
        return fs
    end
    for i in ipairs(columns) do t.head[i] = cell(t, i, 11, "dim"); t.head[i]:SetText(columns[i].title) end
    function t:Layout()
        local w = self:GetWidth() or 500
        if w < 100 then w = 500 end
        local x = 0
        for i, c in ipairs(self.cols) do
            local cw = c.w <= 1 and w * c.w or c.w
            c.x, c.cw = x, cw
            x = x + cw
        end
        local function place(fs, i, y)
            local c = self.cols[i]
            fs:ClearAllPoints()
            fs:SetPoint("TOPLEFT", c.x, y)
            fs:SetWidth(c.cw - 6)
        end
        for i, fs in ipairs(self.head) do place(fs, i, 0) end
        local y = -17
        for r = 1, self.count or 0 do
            local row, h = self.rows[r], height
            for i, fs in ipairs(row) do
                place(fs, i, y - (height - 14) / 2)
                if self.cols[i].wrap and not row.span then
                    h = math.max(h, math.ceil(fs:GetStringHeight() or 0) + height - 14)
                end
            end
            if row.span then row[1]:SetWidth(w - 6) end
            row.bg:ClearAllPoints()
            row.bg:SetPoint("TOPLEFT", -4, y)
            row.bg:SetPoint("RIGHT", 0, 0)
            row.bg:SetHeight(h)
            y = y - h
        end
        if self.count and self.h ~= 5 - y then
            self.h = 5 - y
            for _, it in ipairs(card.items) do if it.w == self then it.h = self.h end end
            self:SetHeight(self.h)
        end
    end
    function t:Set(data)
        for r, values in ipairs(data) do
            local row = self.rows[r]
            if not row then
                row = {}
                row.bg = self:CreateTexture(nil, "BACKGROUND")
                row.bg:SetTexture(K.WHITE)
                if onClick then
                    local button = CreateFrame("Button", nil, self)
                    button:SetAllPoints(row.bg)
                    local hover = K.solid(button:CreateTexture(nil, "HIGHLIGHT"), "accent", 0.14)
                    hover:SetAllPoints()
                    if onClick == lootClick then
                        button:SetScript("OnEnter", lootTip)
                        button:SetScript("OnLeave", hideLootTip)
                        button:SetScript("OnHide", hideLootTip)
                    else
                        local arrow = K.Glyph(button, "icon-chevron-right", 12, "accent")
                        arrow:SetPoint("RIGHT", -6, 0)
                    end
                    button:SetScript("OnClick", function(b) onClick(b.entry) end)
                    row.button = button
                end
                for i in ipairs(self.cols) do row[i] = cell(self, i, 12, "text") end
                self.rows[r] = row
            end
            row.bg:SetVertexColor(1, 1, 1, r % 2 == 0 and 0.03 or 0)
            row.bg:Show()
            for i = 1, #self.cols do row[i]:SetText(values[i] or ""); row[i]:Show() end
            row.span = #values == 1
            if row.button then
                local hovered = onClick == lootClick and GameTooltip and GameTooltip:GetOwner() == row.button
                row.button.entry = values.entry
                row.button:SetShown(values.entry ~= nil)
                if hovered and values.entry then lootTip(row.button) end
            end
        end
        for r = #data + 1, #self.rows do
            self.rows[r].bg:Hide()
            if self.rows[r].button then
                self.rows[r].button.entry = nil
                self.rows[r].button:Hide()
            end
            for i = 1, #self.cols do self.rows[r][i]:Hide() end
        end
        self.count = #data
        self:Layout()
    end
    t:SetScript("OnSizeChanged", function(self) self:Layout() end)
    return t
end

local function wide(card) card.wide = true; return card end

local function inputRow(label, value, onCommit, width)
    local f = CreateFrame("Frame")
    f.cap = K.Caption(f, label)
    f.cap:SetPoint("TOPLEFT", 0, 0)
    f.w = K.Input(f, onCommit)
    f.w.box:SetMaxLetters(0)
    f.w:SetPoint("TOPLEFT", 0, -19)
    if width then f.w:SetWidth(width) else f.w:SetPoint("RIGHT", 0, 0) end
    f.w:SetValue(value or "")
    return f
end

local function buttonRow(buttons, note)
    local f = CreateFrame("Frame")
    if not note then f.flow = buttons end
    local prev
    for _, b in ipairs(buttons) do
        b:SetParent(f)
        b:ClearAllPoints()
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("LEFT", 0, 0) end
        prev = b
    end
    if note then
        f.note = K.T(f, 12, "dim")
        f.note:SetPoint("LEFT", prev, "RIGHT", 12, 0)
        f.note:SetPoint("RIGHT", 0, 0)
        f.note:SetText(note)
    end
    return f
end

function Addon.BuildRaidDataView(frame, UI)
    kit()
    local RD = Addon.RaidData
    if RD then
        local v = { frame = frame, stack = K.CardStack(frame, -44, UI) }
        local RP = FojjiCore.RaidPacks
        local pack
        local function packs()
            local list = {}
            for key, p in pairs(RP and RP.packs or {}) do
                if not p.dynamic or (p.bossOrder and #p.bossOrder > 0) then list[#list + 1] = { key = key, name = p.name or key } end
            end
            table.sort(list, function(a, b) return a.name < b.name end)
            return list
        end
        local function packName(key)
            local p = key and RP and RP.packs[key]
            return p and (p.name or key) or "No raid packs"
        end

        local top = v.stack:Add(wide(K.Card(v.frame, "Raid data")))
        local packDD = K.Dropdown(UIParent, 210, function(self)
            local entries = {}
            for _, e in ipairs(packs()) do
                entries[#entries + 1] = { text = e.name, checked = pack == e.key, onClick = function() pack = e.key; v.refresh() end }
            end
            K.openMenu(self, entries)
        end)
        local sendBtn = K.Button(UIParent, "Send to raid", 130, 26, "primary", "icon-raid")
        sendBtn:SetScript("OnClick", function()
            if not pack then return end
            if GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() then GetCurrentKeyBoardFocus():ClearFocus() end
            RD:Send(pack)
        end)
        K.Tip(sendBtn, "Send to raid", "Raid leader or assistant. Raiders who join later ask for it, and the raid leader's FojjiCore answers.")
        local expBtn = K.Button(UIParent, "Export", 90, 26, nil, "icon-export")
        expBtn:SetScript("OnClick", function() if pack then K.CopyBox("Raid data: " .. packName(pack), RD:Export(pack), "Paste into Import on another FojjiCore, or keep it in a text file.", true) end end)
        local impBtn = K.Button(UIParent, "Import", 90, 26)
        local clrBtn = K.Button(UIParent, "Clear", 80, 26, "danger")
        local armed
        clrBtn:SetScript("OnClick", function()
            if not pack then return end
            if armed then
                armed = nil
                clrBtn.label:SetText("Clear")
                RD:Clear(pack)
            else
                armed = true
                clrBtn.label:SetText("Sure?")
                C_Timer.After(3, function() armed = nil; clrBtn.label:SetText("Clear") end)
            end
        end)
        top:Add(buttonRow({ packDD, sendBtn, expBtn, impBtn, clrBtn }), 28, 8)
        local status = K.T(UIParent, 12, "dim")
        local statusRow = CreateFrame("Frame")
        status:SetParent(statusRow); status:SetPoint("LEFT", 0, 0); status:SetPoint("RIGHT", 0, 0); status:SetJustifyH("LEFT")
        top:Add(statusRow, 18, 6)

        local importDlg
        impBtn:SetScript("OnClick", function()
            if not importDlg then
                local f = CreateFrame("Frame", "FojjiCoreRaidDataImport", UIParent)
                f:SetSize(560, 340); f:SetFrameStrata("FULLSCREEN_DIALOG"); f:EnableMouse(true)
                K.Surface(f, "frame", 0.98, "accent", 0.85)
                if UISpecialFrames then table.insert(UISpecialFrames, "FojjiCoreRaidDataImport") end
                local t = K.T(f, 15, "white"); t:SetPoint("TOPLEFT", 16, -14); t:SetText("Import raid data")
                local hint = K.T(f, 12, "dim"); hint:SetPoint("TOPLEFT", 16, -36); hint:SetPoint("RIGHT", -16, 0); hint:SetJustifyH("LEFT")
                hint:SetText("Importing replaces raid data for the target pack. Send it to the raid afterwards.")
                local field = CreateFrame("Frame", nil, f)
                K.Surface(field, "field", 1, "border", 1)
                field:SetPoint("TOPLEFT", 16, -58); field:SetPoint("BOTTOMRIGHT", -16, 50)
                local sc = CreateFrame("ScrollFrame", nil, field); sc:SetPoint("TOPLEFT", 6, -6); sc:SetPoint("BOTTOMRIGHT", -6, 6)
                local eb = CreateFrame("EditBox", nil, sc)
                eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetMaxLetters(0); K.Type(eb, K.Style.type.body); eb:SetWidth(510)
                eb:SetTextColor(0.95, 0.96, 0.98)
                sc:SetScrollChild(eb)
                field:EnableMouse(true); field:SetScript("OnMouseDown", function() eb:SetFocus() end)
                eb:SetScript("OnEscapePressed", function() f:Hide() end)
                local ok = K.Button(f, "Import", 110, 28, "primary"); ok:SetPoint("BOTTOMRIGHT", -14, 12)
                local cancel = K.Button(f, "Cancel", 90, 28); cancel:SetPoint("RIGHT", ok, "LEFT", -8, 0)
                cancel:SetScript("OnClick", function() f:Hide() end)
                ok:SetScript("OnClick", function()
                    local got = RD:Import(eb:GetText(), pack)
                    if got then f:Hide(); pack = got; v.refresh() end
                end)
                f.eb = eb
                importDlg = f
            end
            importDlg:ClearAllPoints(); importDlg:SetPoint("CENTER", 0, 80)
            importDlg.eb:SetText("")
            importDlg:Show(); importDlg:Raise(); importDlg.eb:SetFocus()
        end)

        local slotsCard = v.stack:Add(wide(K.Card(v.frame, "Assignments")))
        local boxes = {}
        local function slotBox(i)
            local b = boxes[i]
            if b then return b end
            b = CreateFrame("Frame")
            b.fill = nil
            b.title = K.T(b, 13, "white"); b.title:SetPoint("TOPLEFT", 0, 0); b.title:SetPoint("RIGHT", 0, 0); b.title:SetJustifyH("LEFT")
            b.help = K.T(b, 11, "dim"); b.help:SetPoint("TOPLEFT", 0, -18); b.help:SetPoint("RIGHT", 0, 0); b.help:SetJustifyH("LEFT"); b.help:Hide()
            b.field = CreateFrame("Frame", nil, b)
            K.Surface(b.field, "field", 1, "border", 1)
            b.field:SetPoint("TOPLEFT", 0, -22); b.field:SetPoint("BOTTOMRIGHT", 0, 0)
            local sc = CreateFrame("ScrollFrame", nil, b.field)
            sc:SetPoint("TOPLEFT", 8, -6); sc:SetPoint("BOTTOMRIGHT", -8, 6)
            local eb = CreateFrame("EditBox", nil, sc)
            eb:SetMultiLine(true); eb:SetAutoFocus(false); eb:SetMaxLetters(0)
            K.Type(eb, K.Style.type.body); eb:SetTextColor(0.95, 0.96, 0.98); eb:SetWidth(500)
            sc:SetScrollChild(eb)
            sc:SetScript("OnSizeChanged", function(_, w) eb:SetWidth(math.max(100, w)) end)
            b.field:EnableMouse(true); b.field:SetScript("OnMouseDown", function() eb:SetFocus() end)
            b.ph = K.T(b.field, 12, "dim"); b.ph:SetPoint("TOPLEFT", 9, -7); b.ph:SetPoint("RIGHT", -9, 0); b.ph:SetJustifyH("LEFT"); b.ph:SetJustifyV("TOP")
            b.ph:SetAlpha(0.6)
            eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
            eb:SetScript("OnTextChanged", function(self, user)
                b.ph:SetShown(self:GetText() == "")
                if user and b.pack and b.key then RD:Set(b.pack, b.key, self:GetText(), true) end
            end)
            eb:SetScript("OnEditFocusLost", function() if b.pack and b.key then RD.Fire(b.pack, b.key) end end)
            b.eb = eb
            slotsCard:Add(b, 100, 14)
            boxes[i] = b
            return b
        end

        local function stamp(t) return t and date("%d/%m %H:%M", t) or "" end
        v.refresh = function()
            local list = packs()
            if not (pack and RP and RP.packs[pack]) then
                local here = RP and RP.PackForInstance and RP:PackForInstance(select(8, GetInstanceInfo()))
                pack = here or (list[1] and list[1].key)
            end
            packDD:SetText(packName(pack))
            local info = pack and RD:Info(pack)
            if not pack then
                status:SetText("Install a Fojji raid pack to use raid data.")
            elseif not info or (info.count == 0 and not info.by) then
                status:SetText("Nothing set for this raid yet.")
            elseif info.mine then
                status:SetText(Addon.Tr("%d filled in - edited by you %s%s"):format(info.count, stamp(info.t),
                    info.sent and ("  |  |cff44ff88" .. Addon.Tr("sent %s"):format(stamp(info.sent)) .. "|r") or "  |  |cffffcc44" .. Addon.Tr("not sent yet") .. "|r"))
            else
                status:SetText(Addon.Tr("%d filled in - |cff44ff88from %s|r %s"):format(info.count, info.by or "?", stamp(info.t)))
            end
            local canSend = pack ~= nil and RD.CanSend()
            sendBtn:SetEnabled(canSend); sendBtn:SetAlpha(canSend and 1 or 0.45)
            local slots = pack and RD:GetSlots(pack) or {}
            for i, slot in ipairs(slots) do
                local b = slotBox(i)
                b.pack, b.key = pack, slot.key
                b.title:SetText((slot.bossName and ("|cff8a8f98" .. slot.bossName .. "  /|r  ") or "") .. (slot.name or slot.key) .. "   |cff5c6370" .. slot.key .. "|r")
                b.help:SetText(slot.help or "")
                b.ph:SetText(slot.example or "")
                local lines = slot.lines or 4
                local h = 22 + 12 + lines * 14
                b:SetHeight(h)
                for _, it in ipairs(slotsCard.items) do if it.w == b then it.h = h end end
                if not b.eb:HasFocus() then b.eb:SetText(RD:Get(pack, slot.key) or "") end
                b.ph:SetShown(b.eb:GetText() == "")
                b:Show()
            end
            for i = #slots + 1, #boxes do boxes[i]:Hide() end
            slotsCard:SetShown(#slots > 0)
            v.stack:Layout()
        end
        RD:OnChange(function() if frame:IsVisible() then v.refresh() end end)
        frame:HookScript("OnShow", function() v.refresh() end)
    end
end

function Addon.CreateRaidLeadPage(page, UI)
    kit()
    local d = db()
    local views = {}
    local tabs
    local tabList = { { "general", "General" } }
    if Addon.BuildGroupsView then tabList[#tabList + 1] = { "groups", "Groups" } end
    tabList[#tabList + 1] = { "versions", "Versions" }
    tabList[#tabList + 1] = { "invites", "Invites" }
    tabList[#tabList + 1] = { "roles", "Roles" }
    tabList[#tabList + 1] = { "attendance", "Attendance" }
    if Addon.BuildProgressView then tabList[#tabList + 1] = { "progress", "Progress" } end
    tabList[#tabList + 1] = { "loot", "Loot" }
    tabs = K.SubTabs(page, tabList, function(key) if views[key] and views[key].refresh then views[key].refresh() end end)

    local function view(key)
        local stack = K.CardStack(tabs.views[key], -44, UI)
        views[key] = { frame = tabs.views[key], stack = stack }
        return views[key]
    end
    local function dropdownText(dd, text) dd:SetText(text) end
    local function gridView(key)
        local g = K.Grid(tabs.views[key], -44, UI)
        views[key] = { frame = tabs.views[key], grid = g, refresh = function() g:Refresh() end }
        return views[key], g
    end

    if Addon.BuildGroupsView then K.Later(tabs.views.groups, function() Addon.BuildGroupsView(tabs.views.groups) end) end

    K.Later(tabs.views.versions, function()
        local v = view("versions")
        local ver = v.stack:Add(wide(K.Card(v.frame, "Versions")))
        local vt = Table(ver, { { title = "Player", w = 0.30 }, { title = "FojjiCore", w = 0.16 }, { title = "Raid packs", w = 0.54 } })
        local vbtn = K.Button(UIParent, "Check versions", 140, 26, "primary", "icon-check")
        vbtn:SetScript("OnClick", function() RL:CheckVersions() end)
        ver:Add(buttonRow({ vbtn }), 26, 10)
        ver:Add(vt, 22, 4)

        local timer, queued
        local function cancel()
            if timer then timer:Cancel() end
            timer, queued = nil, nil
        end
        local function update()
            timer, queued = nil, nil
            if v.frame:IsVisible() then v.refresh() end
        end
        function v.queue()
            if queued or not v.frame:IsVisible() then return end
            cancel()
            queued = true
            timer = C_Timer.NewTimer(0.1, update)
        end
        v.frame:HookScript("OnShow", function(self)
            self:RegisterEvent("GROUP_ROSTER_UPDATE")
            self:RegisterEvent("UNIT_CONNECTION")
            self:RegisterEvent("UNIT_NAME_UPDATE")
        end)
        v.frame:HookScript("OnHide", function(self)
            self:UnregisterEvent("GROUP_ROSTER_UPDATE")
            self:UnregisterEvent("UNIT_CONNECTION")
            self:UnregisterEvent("UNIT_NAME_UPDATE")
            cancel()
        end)
        v.frame:SetScript("OnEvent", function(_, event, unit)
            if event == "GROUP_ROSTER_UPDATE" or readable(unit) and type(unit) == "string" and
                (unit == "player" or unit:match("^raid%d+$") or unit:match("^party%d+$")) then v.queue() end
        end)
        v.refresh = function()
            cancel()
            if not v.frame:IsVisible() then return end
            local left = RL.versionAsked and RL.versionAsked + 5 - GetTime()
            local waiting = left and left > 0
            local pending
            local vrows = {}
            local names = {}
            for n in pairs(RL.versions) do names[#names + 1] = n end
            local unitOf, nameOf = {}, {}
            for _, u in ipairs(unitList()) do
                local n = wholeName(u)
                if n ~= "" then
                    local k = charKey(n)
                    unitOf[k], nameOf[k] = u, n
                    if not RL.versions[k] then names[#names + 1] = k end
                end
            end
            table.sort(names)
            -- versions compare part by part, so 4.0.62 is newer than 4.0.9
            local function newer(a, b)
                local pa, pb = {}, {}
                for n in tostring(a or "0"):gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
                for n in tostring(b or "0"):gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
                for i = 1, math.max(#pa, #pb) do
                    local x, y = pa[i] or 0, pb[i] or 0
                    if x ~= y then return x > y end
                end
                return false
            end
            local best = "0"
            for _, e in pairs(RL.versions) do if newer(e.fc, best) then best = e.fc end end
            for _, n in ipairs(names) do
                local e = RL.versions[n]
                local u = unitOf[n]
                if not u and not (e and e.class and e.full) then u = rosterUnitByName(n) end
                local class = (e and e.class) or (u and readable(select(2, UnitClass(u))))
                local shown = (e and e.full) or nameOf[n] or (u and wholeName(u)) or n
                if e then
                    local packs = {}
                    for k2, v2 in pairs(e.packs or {}) do packs[#packs + 1] = k2 .. " " .. v2 end
                    table.sort(packs)
                    vrows[#vrows + 1] = { classColor(class) .. shown .. "|r", (e.fc == best and "|cff44ff88" or "|cffffaa33") .. tostring(e.fc or "?") .. "|r", #packs > 0 and table.concat(packs, ",  ") or "|cff8a8f98none|r" }
                else
                    local offline = u and UnitIsConnected and readable(UnitIsConnected(u)) == false
                    if waiting and not offline then pending = true end
                    vrows[#vrows + 1] = { classColor(class) .. shown .. "|r", offline and "|cff8a8f98offline|r"
                        or (RL.versionAsked and (waiting and "|cff8a8f98waiting...|r" or "|cffff5555no FojjiCore|r"))
                        or "|cff8a8f98-|r", "" }
                end
            end
            vt:Set(vrows)
            v.stack:Layout()
            if pending then timer = C_Timer.NewTimer(math.max(0.01, left), update) end
        end
    end)

    K.Later(tabs.views.invites, function()
        local v, g = gridView("invites")
        local V = Addon.Vendor
        g:Section("Invite")
        local ib1 = K.Button(UIParent, "Invite roster", 130, 26, "primary")
        ib1:SetScript("OnClick", function() RL:InviteRoster() end)
        K.Tip(ib1, "Invite roster", "Everyone on the roster from Raid Data > Roster.")
        local rankDD = K.Dropdown(UIParent, 170, function(self)
            local entries = {}
            for i, rn in ipairs(RL:GuildRanks()) do
                entries[#entries + 1] = { text = Addon.Tr("Up to %s"):format(rn), checked = d.invite.maxRank == i, onClick = function() d.invite.maxRank = i; v.refresh() end }
            end
            K.openMenu(self, entries)
        end)
        local ib2 = K.Button(UIParent, "Invite guild", 120, 26)
        ib2:SetScript("OnClick", function() RL:InviteGuild(d.invite.maxRank) end)
        K.Tip(ib2, "Invite guild", "Everyone online in your guild, up to the rank picked beside it.")
        do
            local holder = CreateFrame("Frame")
            local br = buttonRow({ ib1, ib2, rankDD })
            br:SetParent(holder)
            br:SetPoint("LEFT", 2, 0)
            br:SetSize(460, 28)
            g:Wide(holder, 36)
        end
        g:Toggle("Convert to raid when full", function() return d.invite.autoRaid end, function(val) d.invite.autoRaid = val end)
        g:Toggle("Accept invites from guild members and friends", function() return d.invite.autoAccept end, function(val) d.invite.autoAccept = val end)

        if Addon.RaidInvites then
            g:Section("Lists")
            Addon.RaidInvites.BuildSection(g, function() v.refresh() end)
        end

        g:Section("Keyword invites")
        g:Toggle("Invite people who whisper a keyword", function() return d.invite.keywordOn end, function(val) d.invite.keywordOn = val end,
            "Works in a party or a raid, while you lead or assist.")
        if g.Gate then g:Gate() end
        g:Toggle("Guild members only", function() return d.invite.guildOnly end, function(val) d.invite.guildOnly = val end)
        g:Column()
        g:Input("Keywords (comma separated)", function() return d.invite.keywords end, function(val) d.invite.keywords = val end, 200)

        local paintRank = function()
            local ranks = RL:GuildRanks()
            dropdownText(rankDD, #ranks > 0 and Addon.Tr("Up to %s"):format(ranks[d.invite.maxRank] or ranks[#ranks]) or "No guild")
        end
        g.refresh[#g.refresh + 1] = paintRank
    end)

    K.Later(tabs.views.roles, function()
        local v = view("roles")
        local roles = v.stack:Add(wide(K.Card(v.frame, "Raid roles", "Set while you're raid leader. Names or roster keys, comma separated.")))
        local tanksSw = K.SwitchRow(UIParent, "Main tanks, in order", function(val) d.roles.tanksOn = val end)
        roles:Add(tanksSw, 24, 4)
        local tanks = inputRow("", d.roles.tanks, function(val) d.roles.tanks = val end)
        tanks.w:ClearAllPoints(); tanks.w:SetPoint("TOPLEFT", 0, 0); tanks.w:SetPoint("RIGHT", 0, 0)
        roles:Add(tanks, 28, 12)
        local promSw = K.SwitchRow(UIParent, "Assistants", function(val) d.roles.promoteOn = val end)
        roles:Add(promSw, 24, 4)
        local prom = inputRow("", d.roles.promote, function(val) d.roles.promote = val end)
        prom.w:ClearAllPoints(); prom.w:SetPoint("TOPLEFT", 0, 0); prom.w:SetPoint("RIGHT", 0, 0)
        roles:Add(prom, 28, 8)
        local rankDD = K.Dropdown(UIParent, 230, function(self)
            local entries = { { text = "None", checked = (d.roles.promoteRank or 0) == 0, onClick = function() d.roles.promoteRank = nil; v.refresh() end } }
            for i, rn in ipairs(RL:GuildRanks()) do
                entries[#entries + 1] = { text = Addon.Tr("Up to %s"):format(rn), checked = d.roles.promoteRank == i, onClick = function() d.roles.promoteRank = i; v.refresh() end }
            end
            K.openMenu(self, entries)
        end)
        local takeBtn = K.Button(UIParent, "Take from everyone", 150, 28)
        takeBtn:SetScript("OnClick", function() if Addon.RaidInvites then Addon.RaidInvites.TakeAssist() end end)
        roles:Add(buttonRow({ rankDD, takeBtn }), 30, 14)
        local mlSw = K.SwitchRow(UIParent, "Master looter - first one in the raid gets it", function(val) d.roles.mlOn = val end)
        roles:Add(mlSw, 24, 4)
        local ml = inputRow("", d.roles.ml, function(val) d.roles.ml = val end)
        ml.w:ClearAllPoints(); ml.w:SetPoint("TOPLEFT", 0, 0); ml.w:SetPoint("RIGHT", 0, 0)
        roles:Add(ml, 28, 12)
        local thDD = K.Dropdown(UIParent, 160, function(self)
            local entries = {}
            for q = 2, 4 do entries[#entries + 1] = { text = Addon.Tr("%s and better"):format(Addon.Tr(THRESHOLDS[q])), checked = d.roles.threshold == q, onClick = function() d.roles.threshold = q; v.refresh() end } end
            K.openMenu(self, entries)
        end)
        local now = K.Button(UIParent, "Set roles now", 130, 26, "primary", "icon-check")
        now:SetScript("OnClick", function() RL:ApplyRoles(true) end)
        local thCap = K.Caption(UIParent, "Loot threshold")
        local row = buttonRow({ now, thDD }); row.flow = nil
        thCap:SetParent(row); thCap:ClearAllPoints(); thCap:SetPoint("RIGHT", thDD, "LEFT", -8, 0)
        thDD:ClearAllPoints(); thDD:SetPoint("LEFT", now, "RIGHT", 120, 0)
        roles:Add(row, 28, 8)

        v.refresh = function()
            now:SetWidth(math.max(130, K.OwnWidth(now.label) + 40))
            takeBtn:SetWidth(math.max(150, K.OwnWidth(takeBtn.label) + 28))
            dropdownText(thDD, Addon.Tr("%s and better"):format(Addon.Tr(THRESHOLDS[d.roles.threshold])))
            local ranks = RL:GuildRanks()
            local rankText = (ranks[d.roles.promoteRank or 0] and Addon.Tr("Guild rank: up to %s"):format(ranks[d.roles.promoteRank]) or "Guild rank: none")
            rankDD:SetWidth(math.max(230, math.ceil(K.TextWidth(rankText, K.Style.type.body)) + 46))
            rankDD:SetText(rankText)
            tanksSw:SetValue(d.roles.tanksOn); promSw:SetValue(d.roles.promoteOn); mlSw:SetValue(d.roles.mlOn)
            tanks.w:SetValue(d.roles.tanks); prom.w:SetValue(d.roles.promote); ml.w:SetValue(d.roles.ml)
            v.stack:Layout()
        end
    end)

    K.Later(tabs.views.attendance, function()
        local v = view("attendance")
        local days, offset, limit = 30, 0, 6
        local selected, boss, current, previousScroll
        local hint = "Only boss kills count towards attendance."
        local sum = v.stack:Add(wide(K.Card(v.frame, "Attendance", hint)))
        local function range() if days > 0 then return days end end
        local function rangeName(n) return n == 0 and "All time" or ("Last " .. n .. " days") end
        local rangeDD = K.Dropdown(UIParent, 140, function(self)
            local entries = {}
            for _, dd in ipairs({ 7, 14, 30, 90, 0 }) do
                entries[#entries + 1] = { text = rangeName(dd), checked = days == dd,
                    onClick = function() days, offset = dd, 0; v.refresh() end }
            end
            K.openMenu(self, entries)
        end)
        local function selectNight(source)
            if source then previousScroll = v.stack.scroll:GetVerticalScroll() end
            selected, boss = source, nil
            v.refresh()
            v.stack.scroll:SetVerticalScroll(source and 0 or previousScroll or 0)
        end
        local back = K.Button(UIParent, "All raids", 142, 26, nil, "icon-chevron-left")
        back:SetScript("OnClick", function() selectNight(nil) end)
        local function bossLabel(b)
            if not b then return "All bosses" end
            return (b.name or "?") .. (b.t and ("  " .. date("%H:%M", b.t)) or "")
        end
        local bossDD = K.Dropdown(UIParent, 260, function(self)
            if not current then return end
            local entries = { { text = "All bosses", checked = not boss, onClick = function() boss = nil; v.refresh() end } }
            for _, b in ipairs(current.bosses) do
                entries[#entries + 1] = { text = bossLabel(b), checked = b == boss, onClick = function() boss = b; v.refresh() end }
            end
            K.openMenu(self, entries)
        end)
        local exp = K.Button(UIParent, "Export CSV", 120, 26, nil, "icon-export")
        exp:SetScript("OnClick", function()
            K.CopyBox("Attendance", RL:AttendanceCSV(range(), selected, boss), "Paste into a spreadsheet.", true)
        end)
        sum:Add(buttonRow({ back, rangeDD, bossDD, exp }), 28, 10)
        local st = Table(sum, { { title = "Date", w = 0.22 }, { title = "Raid", w = 0.40, wrap = true },
            { title = "Boss kills", w = 0.20 }, { title = "Players", w = 0.18 } }, selectNight)
        sum:Add(st, 22, 6)
        local newer = K.Button(UIParent, "Newer", 104, 24, nil, "icon-chevron-left")
        local older = K.Button(UIParent, "Older", 104, 24, nil, "icon-chevron-right")
        newer:SetScript("OnClick", function() offset = offset - limit; v.refresh() end)
        older:SetScript("OnClick", function() offset = offset + limit; v.refresh() end)
        local pager = sum:Add(buttonRow({ newer, older }), 26, 8)
        local at = Table(sum, { { title = "Player", w = 0.50, wrap = true }, { title = "Raids", w = 0.25 },
            { title = "Attendance", w = 0.25, align = "RIGHT" } })
        sum:Add(at, 22, 4)

        v.refresh = function()
            local rows, total, nights, night = RL:AttendanceTable(range(), selected, boss)
            current = night
            if not current then selected, boss = nil, nil end
            local detail = current ~= nil
            rangeDD:SetShown(not detail)
            back:SetShown(detail)
            bossDD:SetShown(detail)
            st:SetShown(not detail)
            pager:SetShown(not detail and #nights > limit)
            at.head[2]:SetText(detail and "Boss kills" or "Raids")
            if detail then
                sum.title:SetText((current.instance or "?") .. "   " .. (current.date or ""))
                sum.desc:SetText(Addon.Tr("Players") .. "  " .. #rows .. "     " .. Addon.Tr("Boss kills") .. "  " .. total)
                local label = bossLabel(boss)
                bossDD:SetWidth(math.max(220, math.ceil(K.TextWidth(label, K.Style.type.body)) + 44))
                bossDD:SetText(label)
            else
                sum.title:SetText("Attendance")
                sum.desc:SetText(hint)
                rangeDD:SetText(rangeName(days))
                rangeDD:SetWidth(math.max(140, K.OwnWidth(rangeDD.label) + 44))
                offset = math.max(0, math.min(offset, math.floor((#nights - 1) / limit) * limit))
                newer:SetEnabled(offset > 0)
                older:SetEnabled(offset + limit < #nights)
                local data = {}
                for i = #nights - offset, math.max(1, #nights - offset - limit + 1), -1 do
                    local s = nights[i]
                    data[#data + 1] = { s.date, s.instance or "?", tostring(#s.bosses), tostring(s.players), entry = s.source }
                end
                if #data == 0 then data[1] = { "|cff8a8f98No boss kills in this period.|r" } end
                st:Set(data)
            end
            local data = {}
            for _, r in ipairs(rows) do
                local color = r.pct >= 75 and "|cff44ff88" or (r.pct >= 50 and "|cffffcc44" or "|cffff5555")
                data[#data + 1] = { classColor(r.class) .. r.name .. "|r", r.count .. " / " .. total, color .. r.pct .. "%|r" }
            end
            at:SetShown(#data > 0)
            if #data > 0 then at:Set(data) end
            v.stack:Layout()
        end
    end)

    if Addon.BuildProgressView then
        K.Later(tabs.views.progress, function()
            views.progress = { frame = tabs.views.progress }
            Addon.BuildProgressView(views.progress, UI)
        end)
    end

    K.Later(tabs.views.loot, function()
        local v = view("loot")
        local selected, query, offset, limit = nil, "", 0, 20
        local WHERE = { { "raid", "In raids" }, { "instance", "In raids and dungeons" }, { "always", "Always" } }
        local function whereText() for _, w in ipairs(WHERE) do if w[1] == d.loot.where then return w[2] end end return "In raids" end
        local rec = v.stack:Add(wide(K.Card(v.frame, "Record loot")))
        local whereDD = K.Dropdown(UIParent, 190, function(self)
            local e = {}
            for _, w in ipairs(WHERE) do e[#e + 1] = { text = w[2], checked = d.loot.where == w[1], onClick = function() d.loot.where = w[1]; v.refresh() end } end
            K.openMenu(self, e)
        end)
        local qDD = K.Dropdown(UIParent, 178, function(self)
            local entries = {}
            for q = 2, 4 do entries[#entries + 1] = { text = Addon.Tr("%s and better"):format(Addon.Tr(THRESHOLDS[q])), checked = d.loot.minQuality == q, onClick = function() d.loot.minQuality = q; v.refresh() end } end
            K.openMenu(self, entries)
        end)
        rec:Add(buttonRow({ whereDD, qDD }), 30, 6)
        local LP, paintPost = Addon.RaidLoot, nil
        if LP then
            local post = v.stack:Add(wide(K.Card(v.frame, "Post boss loot")))
            local c = LP.Cfg()
            local autoSw
            local onSw = K.SwitchRow(UIParent, "As master looter or raid leader, offer to post boss loot in raid chat", function(val) c.on = val; LP.Watch(); v.refresh() end)
            post:Add(onSw, 24, 8)
            autoSw = K.SwitchRow(UIParent, "Post it without asking", function(val) c.auto = val end)
            post:Add(autoSw, 24, 8)
            local postDD = K.Dropdown(UIParent, 178, function(self)
                local entries = {}
                for q = 2, 4 do entries[#entries + 1] = { text = Addon.Tr("%s and better"):format(Addon.Tr(THRESHOLDS[q])), checked = c.quality == q, onClick = function() c.quality = q; v.refresh() end } end
                K.openMenu(self, entries)
            end)
            local ddRow = post:Add(buttonRow({ postDD }), 30, 6)
            paintPost = function()
                onSw:SetValue(c.on)
                autoSw:SetValue(c.auto)
                postDD:SetText(Addon.Tr("%s and better"):format(Addon.Tr(THRESHOLDS[c.quality])))
                autoSw:SetShown(c.on)
                ddRow:SetShown(c.on)
            end
        end
        local card = v.stack:Add(wide(K.Card(v.frame, "Loot history")))
        local function nightLabel(night)
            if not night then return "All history" end
            local day = night.date ~= "" and night.date or "Unknown date"
            return day .. "   ·   " .. (night.instance ~= "" and night.instance or "Other loot")
        end
        local function itemCount(n)
            return n == 1 and "1 item" or n .. " items"
        end
        local function choose(night)
            selected, offset = night, 0
            v.refresh()
            v.stack.scroll:SetVerticalScroll(0)
        end
        local history = K.Dropdown(UIParent, 250, function(self)
            local nights = RL:LootNights()
            local entries = { { text = "All history", checked = selected == nil, onClick = function() choose(nil) end } }
            local total = 0
            for i = #nights, 1, -1 do
                local night = nights[i]
                total = total + #night.items
                entries[#entries + 1] = { text = nightLabel(night), tag = itemCount(#night.items),
                    checked = selected == night, onClick = function() choose(night) end }
            end
            entries[1].tag = itemCount(total)
            K.openMenu(self, entries, math.max(330, self:GetWidth()))
        end)
        local search = K.Search(UIParent, 188, function(text)
            query, offset = trim(text), 0
            v.refresh()
        end)
        local exp = K.Button(UIParent, "Export CSV", 116, 30, nil, "icon-export")
        exp:SetScript("OnClick", function()
            K.CopyBox("Loot history", RL:LootCSV(selected, query), nightLabel(selected), true)
        end)
        K.Tip(exp, "Export CSV", "Includes matching items on every page.")
        local clear = K.Button(UIParent, "Clear", 86, 30, "danger")
        clear:SetScript("OnClick", function()
            local rows = RL:Loot(selected, query)
            if #rows == 0 then return end
            local scope = selected and nightLabel(selected) or "all loot history"
            local match = query ~= "" and " matching your search" or ""
            K.AskBox("Clear loot history", Addon.Translated and Addon.Tr("Remove %d items from the loot history?"):format(#rows) or "Remove " .. itemCount(#rows) .. match .. " from " .. scope .. "?",
                "Remove", function() RL:ClearLoot(rows) end)
        end)
        card:Add(buttonRow({ history, search, exp, clear }), 30, 10)
        local nextPage = K.Button(card, "", 24, 24, "ghost", "icon-chevron-right")
        nextPage:SetPoint("TOPRIGHT", -16, -10)
        local prevPage = K.Button(card, "", 24, 24, "ghost", "icon-chevron-left")
        prevPage:SetPoint("RIGHT", nextPage, "LEFT", -4, 0)
        local range = K.T(card, 12, "dim", "RIGHT")
        local function turn(step)
            offset = math.max(0, offset + step)
            v.refresh()
            v.stack.scroll:SetVerticalScroll(0)
        end
        prevPage:SetScript("OnClick", function() turn(-limit) end)
        nextPage:SetScript("OnClick", function() turn(limit) end)
        K.Tip(prevPage, "Newer items")
        K.Tip(nextPage, "Older items")
        local lt = Table(card, { { title = "When", w = 0.16, wrap = true }, { title = "Player", w = 0.19, wrap = true },
            { title = "Item", w = 0.38, wrap = true }, { title = "Boss", w = 0.27, wrap = true } }, lootClick)
        card:Add(lt, 22, 4)
        v.frame.history = { dropdown = history, search = search, export = exp, clear = clear, prev = prevPage,
            next = nextPage, range = range, table = lt }
        v.refresh = function()
            dropdownText(qDD, Addon.Tr("%s and better"):format(Addon.Tr(THRESHOLDS[d.loot.minQuality])))
            whereDD:SetText(whereText())
            if paintPost then paintPost() end
            if selected and #selected.items == 0 then selected, offset = nil, 0 end
            local label = nightLabel(selected)
            history:SetWidth(math.max(250, K.TextWidth(label, K.Style.type.body) + 46))
            history:SetText(label)
            local rows, count = RL:Loot(selected, query, offset, limit)
            if offset > 0 and offset >= count then
                offset = math.max(0, math.floor((count - 1) / limit) * limit)
                rows = RL:Loot(selected, query, offset, limit)
            end
            local paged = count > limit
            prevPage:SetShown(paged)
            nextPage:SetShown(paged)
            prevPage:SetEnabled(offset > 0)
            nextPage:SetEnabled(offset + limit < count)
            range:ClearAllPoints()
            if paged then
                range:SetPoint("RIGHT", prevPage, "LEFT", -10, 0)
                range:SetText(("%d–%d of %d"):format(offset + 1, offset + #rows, count))
            else
                range:SetPoint("TOPRIGHT", -16, -16)
                range:SetText(itemCount(count))
            end
            exp:SetEnabled(count > 0)
            clear:SetEnabled(count > 0)
            clear.label:SetText(query ~= "" and "Delete matches" or (selected and "Clear run" or "Clear all"))
            clear:SetWidth(math.max(86, K.OwnWidth(clear.label) + 26))
            lt.head[4]:SetText(selected and "Boss" or "Boss / Raid")
            local data = {}
            for _, e in ipairs(rows) do
                local when = e.t and date(selected and "%H:%M" or "%d/%m/%y  %H:%M", e.t) or "-"
                local source = e.boss or "-"
                if not selected and e.instance and e.instance ~= "" then
                    source = e.boss and (e.boss .. "\n|cffabb4c2" .. e.instance .. "|r") or e.instance
                end
                data[#data + 1] = { when, e.who or "-", e.link, source,
                    entry = e.link:find("|Hitem:", 1, true) and e.link or nil }
            end
            if #data == 0 then data[1] = { query ~= "" and "|cffabb4c2No matching items.|r" or "|cffabb4c2No loot recorded yet.|r" } end
            lt:Set(data)
            v.stack:Layout()
        end
    end)

    do
        local v, g = gridView("general")
        local GS = Addon.GroupSetups
        if GS then
            g:Section("Raid button")
            g:Toggle("Show the FojjiCore raid button", function() return GS:GetShowButton() end, function(val) GS:SetShowButton(val) end)
            g:Toggle("Only when I'm raid leader or assistant", function() return GS:GetButtonLeadOnly() end, function(val) GS:SetButtonLeadOnly(val) end)
            g:Column()
            g:Button("Button position", "Reset position", function() GS:ResetButton() end, 140)
        end
        local RC = Addon.ReadyCheck
        if RC then
            local c = RC.Cfg()
            g:Section("Ready check")
            g:Choice("Show the overview", { { "lead", "As leader or assistant" }, { "all", "Always" }, { "never", "Never" } },
                function() return c.show end, function(k) c.show = k end, 190, RC.HasOther() and "MRT shows its own window, so this one only opens from the raid button." or nil)
            g:Column()
            g:Toggle("Share my durability", function() return c.durability ~= false end, function(val) c.durability = val end)
        end
        if RL.CheckOnyxia then
            g:Section("Onyxia's Lair")
            g:Toggle("Reply to amulet checks", function() return d.replyAmulet ~= false end, function(val) d.replyAmulet = val end)
        end
        g:Section("Combat logging")
        g:Toggle("Log in raids", function() return d.log.raids end, function(val) d.log.raids = val end)
        g:Column()
        g:Toggle("Log in dungeons", function() return d.log.dungeons end, function(val) d.log.dungeons = val end)
    end

    RL:OnChange(function(what)
        if not page:IsVisible() then return end
        local m = (what == "versions" or what == "check") and "versions" or what
        local v = views[m]
        if v and m == tabs.current then (v.queue or v.refresh)() end
    end)
    page:HookScript("OnShow", function()
        K.repaint()
        tabs:Select(tabs.current)
    end)
    page.SelectView = function(key) if key == "check" then key = "versions" end tabs:Select(key) end
    Addon.RaidLeadPage = page
    tabs:Select("general")
end
