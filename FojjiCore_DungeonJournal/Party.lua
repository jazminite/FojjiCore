local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Party = {}
FDJ.Party = Party

local L = FDJ.L
local Book = FDJ.QuestBook
local Quests = FDJ.Quests

Party.members = {}
Party.progress = {}

local CODE_OUT = { done = "d", ready = "r", active = "a" }
local CODE_IN = { d = "done", r = "ready", a = "active" }

local function syncing()
    return FDJ:Option("partySync") and not FDJ.Quiet() and FDJ.GroupChannel() ~= nil
end

-- the group, and whether the game hid anyone's name (it can in a fight): those are left out
function Party.Roster()
    local list, hidden = {}, false
    local _, myClass = UnitClass("player")
    list[1] = { unit = "player", name = FDJ.PlayerName(), class = myClass, me = true }
    local function add(unit)
        local name = GetUnitName(unit, true)
        if type(name) ~= "string" or FDJ.Secret(name) then hidden = true return end
        local _, class = UnitClass(unit)
        list[#list + 1] = { unit = unit, name = FDJ.Short(name), class = not FDJ.Secret(class) and class or nil }
    end
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local unit = "raid" .. i
            if UnitExists(unit) and not UnitIsUnit(unit, "player") then add(unit) end
        end
    else
        for i = 1, 4 do
            local unit = "party" .. i
            if UnitExists(unit) then add(unit) end
        end
    end
    return list, hidden
end

function Party.ClassColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return { c.r, c.g, c.b } end
    return FDJ.Colors.text
end

function Party.HasAddon(name)
    return Party.members[name] ~= nil
end

function Party.MemberStatus(member, qid)
    if member.me then
        local code = Quests.Status(qid)
        if code == "done" or code == "ready" or code == "active" then return code end
        return "missing"
    end
    local data = Party.members[member.name]
    if data then
        local code = CODE_IN[data.states[qid] or ""]
        if code then return code end
    end
    if C_QuestLog.IsUnitOnQuest then
        local ok, on = pcall(C_QuestLog.IsUnitOnQuest, member.unit, qid)
        if ok and not FDJ.Secret(on) and on then return "active" end
    end
    if data then return "missing" end
    return "unknown"
end

function Party.Holders(qid)
    local has, lacks = {}, {}
    for _, member in ipairs(Party.Roster()) do
        local code = Party.MemberStatus(member, qid)
        if code == "active" or code == "ready" then
            has[#has + 1] = member.name
        elseif code == "missing" then
            lacks[#lacks + 1] = member.name
        end
    end
    return has, lacks
end

local function toBase36(n)
    local digits, out = "0123456789abcdefghijklmnopqrstuvwxyz", ""
    repeat
        local r = n % 36
        out = digits:sub(r + 1, r + 1) .. out
        n = math.floor(n / 36)
    until n == 0
    return out
end

function Party.BuildState()
    local parts = {}
    for qid in pairs(Book) do
        local code = CODE_OUT[Quests.Status(qid)]
        if code then parts[#parts + 1] = code .. toBase36(qid) end
    end
    table.sort(parts)
    return ("1;%d;%s"):format(FDJ.Level(), table.concat(parts, ","))
end

function Party.ReadState(payload)
    local version, level, body = payload:match("^(%d+);(%d+);(.*)$")
    if version ~= "1" then return nil end
    local states = {}
    for code, id in body:gmatch("(%a)(%w+)") do
        local qid = tonumber(id, 36)
        if qid and CODE_IN[code] then states[qid] = code end
    end
    return states, tonumber(level)
end

local function objectives(qid)
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives) then return nil end
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
    if not ok or type(list) ~= "table" or #list == 0 then return nil end
    local out = {}
    for _, o in ipairs(list) do
        local f, r = tonumber(o.numFulfilled), tonumber(o.numRequired)
        if f and r and not FDJ.Secret(f) and not FDJ.Secret(r) then
            if r <= 0 then r, f = 1, o.finished and 1 or 0 end
            local text = type(o.text) == "string" and not FDJ.Secret(o.text) and o.text or nil
            out[#out + 1] = { math.min(f, r), r, text }
        end
    end
    return #out > 0 and out or nil
end
Party.Objectives = objectives

function Party.BuildProgress()
    local parts = {}
    for qid in pairs(Book) do
        local code = Quests.Status(qid)
        if code == "active" or code == "ready" then
            local list = objectives(qid)
            if list then
                local o = {}
                for i, v in ipairs(list) do o[i] = v[1] .. "/" .. v[2] end
                parts[#parts + 1] = toBase36(qid) .. "=" .. table.concat(o, ".")
            end
        end
    end
    table.sort(parts)
    return "1;" .. table.concat(parts, ",")
end

function Party.ReadProgress(payload)
    local version, body = payload:match("^(%d+);(.*)$")
    if version ~= "1" then return nil end
    local out = {}
    for id, list in body:gmatch("(%w+)=([%d/%.]+)") do
        local qid = tonumber(id, 36)
        if qid then
            local o = {}
            for f, r in list:gmatch("(%d+)/(%d+)") do o[#o + 1] = { tonumber(f), tonumber(r) } end
            if #o > 0 then out[qid] = o end
        end
    end
    return out
end

function Party.Progress(member, qid)
    if member.me then return objectives(qid) end
    local p = Party.progress[member.name]
    return p and p[qid]
end

-- both messages in one pass: done, in the log and finished only need the quest log, so the
-- chain and level work Quests.Status does for quests you haven't got is skipped
function Party.BuildBoth()
    local IsDone, IsComplete = C_QuestLog.IsQuestFlaggedCompleted, C_QuestLog.IsComplete
    local InLog, HasObjectives = Quests.InLog, Quests.HasObjectives
    local states, prog = {}, {}
    for qid in pairs(Book) do
        if IsDone(qid) then
            states[#states + 1] = "d" .. toBase36(qid)
        elseif InLog(qid) then
            local ready = IsComplete and IsComplete(qid) and HasObjectives(qid)
            states[#states + 1] = (ready and "r" or "a") .. toBase36(qid)
            local list = objectives(qid)
            if list then
                local o = {}
                for i, v in ipairs(list) do o[i] = v[1] .. "/" .. v[2] end
                prog[#prog + 1] = toBase36(qid) .. "=" .. table.concat(o, ".")
            end
        end
    end
    table.sort(states)
    table.sort(prog)
    return ("1;%d;%s"):format(FDJ.Level(), table.concat(states, ",")), "1;" .. table.concat(prog, ",")
end

local lastState, lastProgress, forceNext
function Party.Broadcast(force)
    if not syncing() then return end
    if force == true then forceNext = true end
    FDJ.Debounce("partystate", force == true and 0.5 or 3, function()
        if not syncing() then return end
        local state, progress = Party.BuildBoth()
        local all = forceNext
        forceNext = nil
        if all or state ~= lastState then
            lastState = state
            FDJ.Comm.Send("QS", state)
        end
        if all or progress ~= lastProgress then
            lastProgress = progress
            FDJ.Comm.Send("QP", progress)
        end
    end)
end

local pending

function Party.Request()
    if not syncing() then
        FDJ.Print(FDJ.Quiet() and L.RAID_QUIET or FDJ.GroupChannel() and L.SYNC_OFF or L.NOT_IN_GROUP)
        return
    end
    FDJ.Comm.Send("QR", "")
    Party.Broadcast(true)
    local asked = GetTime()
    FDJ.Print(L.SYNC_ASKING)
    pending = { at = asked, got = {} }
    local mine = pending
    C_Timer.After(6, function()
        if pending ~= mine then return end
        pending = nil
        local none = {}
        for _, member in ipairs(Party.Roster()) do
            if not member.me and not mine.got[member.name] then
                none[#none + 1] = FDJ.Paint(Party.ClassColor(member.class), member.name)
            end
        end
        if #none > 0 then FDJ.Print(L.SYNC_NONE:format(table.concat(none, ", "))) end
    end)
end

function Party.ShareSpot(qid)
    if not syncing() then return end
    local spot = FDJ.db.spots[qid]
    if not spot then return end
    FDJ.Comm.Send("SP", ("%d,%d,%.4f,%.4f"):format(qid, spot.m, spot.x, spot.y))
end

function Party.AskLine(qid)
    local has, lacks = Party.Holders(qid)
    if #has == 0 then return nil end
    local line = Quests.ChatName(qid) .. " - " .. L.REPORT_HAVE .. " " .. table.concat(has, ", ")
    if #lacks > 0 then line = line .. " - " .. L.REPORT_NEED .. " " .. table.concat(lacks, ", ") end
    return line
end

function Party.Ask(qid)
    if not FDJ.GroupChannel() then
        FDJ.Print(L.NOT_IN_GROUP)
        return
    end
    local line = Party.AskLine(qid)
    if not line then
        FDJ.Print(L.ASK_NOBODY:format(FDJ.Q(Quests.Title(qid))))
        return
    end
    FDJ.Say(line)
end

function Party.Report(d)
    local lines = { L.REPORT_HEAD:format(FDJ.DungeonTitle(d)) }
    local roster = Party.Roster()
    if #roster < 2 then
        FDJ.Print(L.NOT_IN_GROUP)
        return
    end
    for _, qid in ipairs(Quests.ForDungeon(d)) do
        local q = Book[qid]
        if not q.side or q.side == FDJ.Faction() then
            local line = Party.AskLine(qid)
            if line then lines[#lines + 1] = line end
        end
    end
    if #lines == 1 then lines[2] = L.REPORT_NONE end
    FDJ.Say(lines)
end

FDJ:On("FDJ_COMM", function(kind, payload, sender)
    if kind == "QS" then
        local states, level = Party.ReadState(payload)
        if states then
            Party.members[sender] = { states = states, level = level, seen = GetTime() }
            if pending and not pending.got[sender] then
                pending.got[sender] = true
                local class
                for _, member in ipairs(Party.Roster()) do
                    if member.name == sender then class = member.class end
                end
                FDJ.Print(L.SYNC_GOT:format(FDJ.Paint(Party.ClassColor(class), sender)))
            end
            FDJ.Calm("partyview", 0.5, function() FDJ:Emit("FDJ_PARTY") end)
        end
    elseif kind == "QP" then
        local progress = Party.ReadProgress(payload)
        if progress then
            Party.progress[sender] = progress
            FDJ.Calm("partyview", 0.5, function() FDJ:Emit("FDJ_PARTY") end)
        end
    elseif kind == "QR" then
        Party.Broadcast(true)
    elseif kind == "SP" then
        local qid, m, x, y = payload:match("^(%d+),(%d+),([%d%.]+),([%d%.]+)$")
        qid, m, x, y = tonumber(qid), tonumber(m), tonumber(x), tonumber(y)
        if qid and Book[qid] and m and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 then
            Quests.Remember(qid, m, x, y, "shared")
        end
    end
end)

local known = {}
local function partyView() FDJ:Emit("FDJ_PARTY") end
local function rosterChanged()
    if FDJ.Quiet() then
        if next(known) or next(Party.members) or next(Party.progress) then
            known = {}
            wipe(Party.members)
            wipe(Party.progress)
            lastState, lastProgress = nil, nil
            FDJ.Calm("partyview", 0.5, partyView)
        end
        return
    end
    local present, joined = {}, false
    local roster, hidden = Party.Roster()
    -- with a name hidden nobody can be told to have left: look again shortly
    if hidden then
        FDJ.Debounce("partyroster", 3, rosterChanged)
        return
    end
    local settled = false
    for _, member in ipairs(roster) do
        present[member.name] = true
        if not member.me then
            if known[member.name] then settled = true else joined = true end
        end
    end
    known = present
    for name in pairs(Party.members) do
        if not present[name] then Party.members[name] = nil end
    end
    for name in pairs(Party.progress) do
        if not present[name] then Party.progress[name] = nil end
    end
    if joined and not settled then
        if syncing() then
            FDJ.Debounce("partyask", 2, function() if syncing() then FDJ.Comm.Send("QR", "") end end)
        end
        Party.Broadcast(true)
    end
    FDJ.Calm("partyview", 0.5, partyView)
end

FDJ:On("GROUP_ROSTER_UPDATE", rosterChanged)
FDJ:On("PLAYER_ENTERING_WORLD", rosterChanged)
FDJ:On("FDJ_QUESTS", function() Party.Broadcast() end)
FDJ:On("UNIT_QUEST_LOG_CHANGED", function(unit)
    if unit ~= "player" then FDJ.Calm("partyview", 1, partyView) end
end)
