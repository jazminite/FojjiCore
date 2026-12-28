local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local GS, RT, RM = Addon.GroupSetups, Addon.RaidTimers, Addon.RaidMarkers
local RB = {}
Addon.RaidButton = RB

local LOGO = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local WIDTH = 184
local db, canLead = GS.DB, GS.CanMove
local K, button, anchor, page, ticker

local function say(msg) Addon.Print(msg) end
local function readable(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function locked() return InCombatLockdown and InCombatLockdown() or false end
local function chatLocked()
    local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not fn then return false end
    local on = fn()
    if issecretvalue and issecretvalue(on) then return true end
    return on and true or false
end
local function isLeader() return readable(UnitIsGroupLeader and UnitIsGroupLeader("player")) and true or false end

local function reason(leader)
    if leader and not isLeader() then return "leader only" end
    if not canLead() then return "needs assist" end
    if chatLocked() then return "chat locked" end
end

local function readyCheck()
    local why = reason()
    if why then
        say(why == "chat locked" and "A ready check is not possible while chat is locked." or "Only the raid leader or assistants can start a ready check.")
        return
    end
    local go = (C_PartyInfo and C_PartyInfo.DoReadyCheck) or DoReadyCheck
    if go then go() end
end
RB.ReadyCheck = readyCheck

local function row(text, glyph, why, tag, onClick, onMore)
    return { text = text, glyph = glyph, disabled = why ~= nil, tag = why or tag, onClick = onClick, onMore = not why and onMore or nil }
end
local function turn(to) return function() page = to end end
local function back(text)
    return { text = text, glyph = "icon-chevron-left", keepOpen = true, action = true, onClick = turn(nil) }
end
local function clock(left)
    left = math.ceil(left)
    return left < 60 and left .. " s" or ("%d:%02d"):format(math.floor(left / 60), left % 60)
end

local function lastSetup()
    local last, index
    for i, s in ipairs(GS:List()) do
        if s.used and (not last or s.used > last.used) then last, index = s, i end
    end
    return last, index
end

local pages = {}

function pages.pull()
    local e = { back("Pull timer") }
    for _, n in ipairs(RT.PULLS) do
        e[#e + 1] = { text = n .. " seconds", indent = true, checked = RT.PullTime() == n, onClick = function() RT.Pull(n) end }
    end
    return e
end

function pages.rest()
    local e = { back("Break") }
    for _, n in ipairs(RT.BREAKS) do
        e[#e + 1] = { text = n .. " minutes", indent = true, checked = RT.BreakTime() == n, onClick = function() RT.Break(n) end }
    end
    return e
end

function pages.setups()
    local e, order, list = { back("Apply groups") }, {}, GS:List()
    for i in ipairs(list) do order[i] = i end
    table.sort(order, function(a, b)
        local x, y = list[a].used or 0, list[b].used or 0
        if x ~= y then return x > y end
        return a > b
    end)
    for n, i in ipairs(order) do
        if n > 10 then break end
        e[#e + 1] = { text = list[i].name or ("Setup " .. i), indent = true, tag = tostring(GS:Count(list[i])), onClick = function() GS:Apply(GS:Get(i)) end }
    end
    e[#e + 1] = { text = "Group setups", glyph = "icon-popout", onClick = function() GS:TogglePopup() end }
    return e
end

function pages.invite()
    local RL = Addon.RaidLead
    local e = { back("Invite") }
    e[#e + 1] = { text = "Invite roster", indent = true, tag = tostring(#GS:RosterNames()), disabled = #GS:RosterNames() == 0, onClick = function() RL:InviteRoster() end }
    local ranks = RL:GuildRanks()
    local rank = RL.DB().invite.maxRank
    e[#e + 1] = { text = "Invite guild", indent = true, tag = ranks[rank] and Addon.Tr("up to %s"):format(ranks[rank]) or nil, disabled = not IsInGuild(), onClick = function() RL:InviteGuild(rank) end }
    if RB.MoreInvites then RB.MoreInvites(e) end
    return e
end

local function entries()
    if page and pages[page] then return pages[page]() end
    local RL, RN, CDA, AM = Addon.RaidLead, Addon.RaidNote, Addon.CDAssign, Addon.Assignments
    local why = reason()
    local e = {}
    e[1] = row("Ready check", "icon-check", why, nil, readyCheck)
    if Addon.ReadyCheck then e[2] = row("Who is ready?", "icon-eye", locked() and "in combat" or nil, nil, function() Addon.ReadyCheck.Open() end) end
    local pull, rest = RT.Left("pull"), RT.Left("rest")
    if pull then
        e[#e + 1] = { text = "Stop the pull", glyph = "icon-stop", checked = true, mark = false, tag = clock(pull), disabled = why ~= nil, keepOpen = true, onClick = RT.StopPull }
    else
        e[#e + 1] = row("Pull", "icon-stopwatch", why, clock(RT.PullTime()), function() RT.Pull() end, turn("pull"))
    end
    if rest then
        e[#e + 1] = { text = "Stop the break", glyph = "icon-stop", checked = true, mark = false, tag = clock(rest), disabled = why ~= nil, keepOpen = true, onClick = RT.StopBreak }
    elseif RT.HasBreak() then
        e[#e + 1] = row("Break", "gui-pause", why, RT.BreakTime() .. " min", function() RT.Break() end, turn("rest"))
    end
    local mark = not canLead() and "needs assist" or locked() and "in combat" or nil
    e[#e + 1] = { text = "Markers", glyph = "icon-pin", disabled = mark ~= nil, tag = mark or RM.IsOpen() and "shown" or nil, checked = not mark and RM.IsOpen(), mark = false, keepOpen = true, onClick = RM.Toggle }

    e[#e + 1] = { header = true, text = "Plans" }
    if RN and RN.Open then e[#e + 1] = row("Raid note", "ui-book", nil, nil, function() RN.Open() end) end
    if RN and RN.SendMenu then e[#e + 1] = row("Send note", "icon-export", why, nil, function() RN.SendMenu(anchor) end) end
    if AM and AM.Open then e[#e + 1] = row("Position maps", "ui-route", nil, nil, function() AM:Open() end) end
    if CDA and CDA.active and CDA.active.own then
        e[#e + 1] = row("Send assignments", "icon-timeline", why, CDA.active.title, function() CDA:Send() end)
    end
    if e[#e].header then e[#e] = nil end

    e[#e + 1] = { header = true, text = "Raid" }
    local last, index = lastSetup()
    if #GS:List() == 0 then
        e[#e + 1] = row("Group setups", "gui-grid", nil, nil, function() GS:TogglePopup() end)
    else
        local block = why or locked() and "in combat" or GS:IsBusy() and "sorting" or nil
        e[#e + 1] = row("Apply groups", "gui-grid", block, last and (last.name or "last") or tostring(#GS:List()),
            last and function() GS:Apply(GS:Get(index)) end or turn("setups"), turn("setups"))
        if not last then e[#e].keepOpen = true end
    end
    if RL then
        e[#e + 1] = row("Set raid roles", "da-i-crown", not isLeader() and "leader only" or nil, nil, function() RL:ApplyRoles(true) end)
        local add = row("Invite", "ui-party", not canLead() and "needs assist" or nil, nil, turn("invite"), turn("invite"))
        add.keepOpen = true
        e[#e + 1] = add
        e[#e + 1] = row("Check versions", "icon-info", nil, nil, function()
            RL:CheckVersions()
            if FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("raidlead") end
            if Addon.RaidLeadPage then Addon.RaidLeadPage.SelectView("versions") end
        end)
    end
    return e
end
RB.Entries = entries

local function placeAnchor()
    local l, t, w, h = RM.Area()
    if not l then return end
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    anchor:SetSize(w, h)
end

local function stopTicker()
    if ticker then ticker:Cancel() ticker = nil end
end
local function tick()
    if not Addon.OptionsMenu.IsOpen(anchor) then stopTicker() return end
    if not page then Addon.OptionsMenu.Refresh() end
    if not (RT.Left("pull") or RT.Left("rest")) then stopTicker() end
end
local function refreshMenu()
    if not (anchor and Addon.OptionsMenu.IsOpen(anchor)) then return end
    placeAnchor()
    if not page then Addon.OptionsMenu.Refresh() end
    if not ticker and (RT.Left("pull") or RT.Left("rest")) then ticker = C_Timer.NewTicker(1, tick) end
end
RT.OnChange(refreshMenu)
RM.OnToggle = refreshMenu

local function openMenu()
    if not anchor then
        anchor = CreateFrame("Frame", nil, button)
        function anchor:SetMenuOpen(open)
            button.open = open
            button:Paint()
            if not open then stopTicker() end
        end
    end
    if Addon.OptionsMenu.IsOpen(anchor) then Addon.OptionsMenu.Close() return end
    page = nil
    placeAnchor()
    Addon.OptionsMenu.Open(anchor, entries, { width = WIDTH, maxRows = 40, compact = true })
    refreshMenu()
end
RB.OpenMenu = openMenu

local function closeMenu()
    if anchor and Addon.OptionsMenu.IsOpen(anchor) then Addon.OptionsMenu.Close() end
end

local function follow() RM.Place() end
local function startMove(self)
    if locked() and RM.IsShown() then return end
    closeMenu()
    self.dragging = true
    self:StartMoving()
    self:SetScript("OnUpdate", follow)
end
local function stopMove(self)
    if not self.dragging then return end
    self.dragging = nil
    self:StopMovingOrSizing()
    self:SetScript("OnUpdate", nil)
    local p, _, rp, x, y = self:GetPoint()
    db().buttonPos = { p, rp, x, y }
    RM.Sync(self)
end

local function build()
    K = K or Addon.UIKit
    local b = CreateFrame("Button", "FojjiCoreRaidButton", UIParent)
    button = b
    b:SetSize(34, 34)
    b:SetFrameStrata("MEDIUM")
    Addon.FreeWindow(b, nil, function(self)
        local p, _, rp, x, y = self:GetPoint()
        db().buttonPos = { p, rp, x, y }
        RM.Sync(self)
    end)
    b:SetMovable(true)
    b:EnableMouse(true)
    b:RegisterForDrag("LeftButton")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    K.Surface(b, "frame", 0.94, "border", 1)
    b.sheen = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.sheen:SetPoint("TOPLEFT", 1, -1)
    b.sheen:SetPoint("TOPRIGHT", -1, -1)
    b.sheen:SetHeight(16)
    b.sheen:SetTexture(K.WHITE)
    if b.sheen.SetGradient and CreateColor then b.sheen:SetGradient("VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.06))
    else b.sheen:SetVertexColor(1, 1, 1, 0.03) end
    b.logo = b:CreateTexture(nil, "ARTWORK", nil, 1)
    b.logo:SetSize(24, 24)
    b.logo:SetPoint("CENTER")
    b.logo:SetTexture(LOGO .. "logo-small-base")
    b.arc = b:CreateTexture(nil, "ARTWORK", nil, 2)
    b.arc:SetAllPoints(b.logo)
    b.arc:SetTexture(LOGO .. "logo-small-arc")
    function b:Paint()
        local r, g, bl = K.C("accent")
        self.arc:SetVertexColor(r, g, bl)
        self.bd:Set(self.open and "accent" or self.hover and "dim" or "border", self.open and 0.9 or self.hover and 0.6 or 1)
        self.bg:SetVertexColor(K.C(self.open and "buttonHover" or "frame"))
    end
    K.paint(function() b:Paint() end)
    b:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = nil self:Paint() end)
    b:SetScript("OnDragStart", startMove)
    b:SetScript("OnDragStop", stopMove)
    b:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            closeMenu()
            if FojjiCore.ToggleOptions then FojjiCore:ToggleOptions() end
        else openMenu() end
    end)
    K.Tip(b, "FojjiCore", "Click: raid tools\nRight-click: open FojjiCore\nDrag: move")
    local pos = db().buttonPos
    if pos then b:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else b:SetPoint("TOP", UIParent, "TOP", 0, -14) end
    return b
end

local function update()
    if not button then return end
    local d = db()
    local show = d.showButton and IsInRaid() and (not d.buttonLeadOnly or canLead()) and true or false
    if not show and locked() and RM.IsShown() and IsInRaid() then show = true end
    button:SetShown(show)
    RT.Watch(show)
    if not show then closeMenu() else refreshMenu() end
    RM.Sync(button)
end

function GS:SetShowButton(v) db().showButton = v and true or false update() end
function GS:GetShowButton() return db().showButton end
function GS:SetButtonLeadOnly(v) db().buttonLeadOnly = v and true or false update() end
function GS:GetButtonLeadOnly() return db().buttonLeadOnly end
function GS:ResetButton()
    db().buttonPos = nil
    if not button or locked() and RM.IsShown() then return end
    button:ClearAllPoints()
    button:SetPoint("TOP", UIParent, "TOP", 0, -14)
    RM.Sync(button)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PARTY_LEADER_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        if button and button.dragging then stopMove(button) end
        return
    end
    if event == "PLAYER_LOGIN" and not button then build() end
    update()
end)
RM.OnUnlock = update
