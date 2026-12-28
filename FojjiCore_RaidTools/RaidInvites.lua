local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RL = Addon.RaidLead
local RI = {}
Addon.RaidInvites = RI

local MAX_LISTS, MAX_NAMES, MAX_LENGTH = 12, 80, 60

local function readable(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
local function isLeader() return readable(UnitIsGroupLeader and UnitIsGroupLeader("player")) and true or false end
local function lists()
    local d = RL.DB().invite
    d.lists = d.lists or {}
    return d.lists
end
RI.Lists = lists

function RI.Parse(text)
    local names, seen = {}, {}
    for token in ((text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "\n"):gmatch("([^,;\t\r\n]*)[,;\t\r\n]") do
        local name = trim(token:gsub("^%s*%d+[%.%)]%s*", "")):gsub("%s+", " ")
        local key = RL.Flat(name)
        if key ~= "" and #name <= MAX_LENGTH and not name:find("[%d%.:/\\|<>=]") then
            if not seen[key] and #names < MAX_NAMES then
                seen[key] = true
                names[#names + 1] = name
            end
        end
    end
    return names
end

function RI.Save(name, names, index)
    local all = lists()
    name = trim(name)
    if name == "" then name = "List " .. (#all + 1) end
    if index and all[index] then
        all[index].name, all[index].names = name, names
        return index
    end
    if #all >= MAX_LISTS then
        Addon.Print("There is room for " .. MAX_LISTS .. " lists.")
        return
    end
    all[#all + 1] = { name = name, names = names }
    return #all
end
function RI.Delete(index) table.remove(lists(), index) end

function RI.Remember()
    if not IsInRaid() then return end
    local names, me = {}, RL.Flat(RL.MyName())
    for i = 1, GetNumGroupMembers() do
        local name, _, _, _, _, _, _, online = GetRaidRosterInfo(i)
        name = readable(name)
        if type(name) == "string" and name ~= "" and readable(online) ~= false then
            local whole = RL.WholeName("raid" .. i)
            if RL.Flat(whole) ~= me then names[#names + 1] = whole end
        end
    end
    return names
end

local again
local function continueAgain()
    if not again then return end
    if IsInGroup() and GetTime() < again.untilT then C_Timer.After(1, continueAgain) return end
    local names = again.names
    again = nil
    if IsInGroup() then Addon.Print("The raid did not disband, so nobody was invited again.") return end
    RL:InviteNames(names, true)
end

function RI.CanAgain()
    if not IsInRaid() then return false, "You need to be in a raid." end
    if not isLeader() then return false, "You need to be raid leader." end
    if InCombatLockdown() then return false, "Not possible in combat." end
    if IsInInstance() then return false, "Not possible inside an instance." end
    return true
end
function RI.Again()
    local can, why = RI.CanAgain()
    if not can then Addon.Print(why) return end
    local names = RI.Remember()
    if not names or #names == 0 then return end
    Addon.UIKit.AskBox("Invite again", "Disband the raid and invite the same " .. #names .. " players again?", "Disband and invite", function()
        if not RI.CanAgain() then return end
        local uninvite = (C_PartyInfo and C_PartyInfo.UninviteUnit) or UninviteUnit
        if not uninvite then return end
        RL.DB().invite.last = names
        again = { names = names, untilT = GetTime() + 15 }
        for i = GetNumGroupMembers(), 1, -1 do
            local name = readable((GetRaidRosterInfo(i)))
            if name and not readable(UnitIsUnit("raid" .. i, "player")) then pcall(uninvite, name) end
        end
        C_Timer.After(2, continueAgain)
    end)
end

function RI.TakeAssist()
    if not (IsInRaid() and isLeader()) then Addon.Print("You need to be raid leader.") return end
    local demote = DemoteAssistant or C_PartyInfo and C_PartyInfo.DemoteAssistant
    if not demote then return end
    RL.demoted = RL.demoted or {}
    local n = 0
    for i = 1, GetNumGroupMembers() do
        local _, rank = GetRaidRosterInfo(i)
        if readable(rank) == 1 then
            RL.demoted[RL.Flat(RL.WholeName("raid" .. i))] = true
            if pcall(demote, "raid" .. i) then n = n + 1 end
        end
    end
    Addon.Print(n == 0 and "There are no assistants." or n == 1 and "Took assistant from 1 player." or "Took assistant from " .. n .. " players.")
end

if Addon.RaidButton then
    Addon.RaidButton.MoreInvites = function(e)
        for _, l in ipairs(lists()) do
            local names = l.names
            e[#e + 1] = { text = l.name, indent = true, tag = tostring(#names), onClick = function() RL:InviteNames(names, true) end }
        end
        if IsInRaid() then
            local can, why = RI.CanAgain()
            e[#e + 1] = { text = "Invite again", glyph = "icon-reset", disabled = not can, tag = not can and (not isLeader() and "leader only" or InCombatLockdown() and "in combat" or "in an instance") or nil,
                tip = not can and why or nil, onClick = RI.Again }
        end
    end
end

function RI.BuildSection(g, refresh)
    local K = Addon.UIKit
    local picked = 1
    local holder = CreateFrame("Frame")
    local dd = K.Dropdown(holder, 190, function(self)
        local entries = {}
        for i, l in ipairs(lists()) do
            entries[#entries + 1] = { text = l.name, tag = tostring(#l.names), checked = i == picked, onClick = function() picked = i refresh() end }
        end
        entries[#entries + 1] = { text = "New list", glyph = #entries == 0 and "icon-plus" or nil, action = true, onClick = function()
            K.NameBox("New list", "", "Create", function(name)
                picked = RI.Save(name, {}) or picked
                refresh()
                C_Timer.After(0, function() RI.Edit(picked, refresh) end)
            end)
        end }
        K.openMenu(self, entries)
    end)
    dd:SetPoint("LEFT", 2, 0)
    local go = K.Button(holder, "Invite", 90, 26)
    go:SetPoint("LEFT", dd, "RIGHT", 8, 0)
    go:SetScript("OnClick", function() local l = lists()[picked] if l then RL:InviteNames(l.names, true) end end)
    local edit = K.Button(holder, "Edit", 80, 26, nil, "ri-edit")
    edit:SetPoint("LEFT", go, "RIGHT", 8, 0)
    edit:SetScript("OnClick", function() RI.Edit(picked, refresh) end)
    local del = K.Button(holder, "", 26, 26, "danger", "icon-trash")
    del:SetPoint("LEFT", edit, "RIGHT", 8, 0)
    K.Tip(del, "Delete list")
    del:SetScript("OnClick", function()
        local l = lists()[picked]
        if not l then return end
        K.AskBox("Delete list", ('Delete the list "%s"?'):format(l.name), "Delete", function() RI.Delete(picked) picked = 1 refresh() end)
    end)
    g:Wide(holder, 36)
    local shown = CreateFrame("Frame")
    shown.t = K.T(shown, 12, "dim")
    shown.t:SetPoint("TOPLEFT", 4, -2)
    shown.t:SetPoint("RIGHT", -4, 0)
    shown.t:SetWordWrap(true)
    g:Wide(shown, 20)
    local function measure()
        local h = math.max(18, math.ceil(shown.t:GetStringHeight() or 18) + 14)
        if h == shown.tall then return end
        shown.tall = h
        for _, it in ipairs(g.items) do if it.f == shown then it.h = h end end
        shown:SetHeight(h)
        return true
    end
    local function paint()
        local l = lists()[picked]
        if not l then picked = 1 l = lists()[1] end
        dd:SetText(l and l.name or "No lists yet")
        go:SetEnabled(l ~= nil and #l.names > 0)
        edit:SetShown(l ~= nil)
        del:SetShown(l ~= nil)
        shown.t:SetText(l and (#l.names > 0 and "|cffffffff" .. #l.names .. "|r   " .. table.concat(l.names, ",  ") or "This list is empty.") or "")
        measure()
    end
    g.refresh[#g.refresh + 1] = paint
    shown:SetScript("OnSizeChanged", function() if measure() then C_Timer.After(0, function() g:Layout() end) end end)
end

function RI.Edit(index, refresh)
    local K = Addon.UIKit
    local l = lists()[index]
    if not l then return end
    K.PasteBox(l.name, "One name per line, or with commas.", "Save", function(text)
        local names = RI.Parse(text)
        RI.Save(l.name, names, index)
        Addon.Print(l.name .. ": " .. #names .. (#names == 1 and " name." or " names."))
        refresh()
    end)
    local box = _G.FojjiCoreCopyBox
    if box and box.eb then
        box.hint:SetText("")
        box.eb:SetText(table.concat(l.names, "\n"))
    end
end
