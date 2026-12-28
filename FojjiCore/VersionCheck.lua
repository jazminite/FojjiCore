local _, Addon = ...

-- Guild version check. Opening the window asks the guild once; every copy that hears the question
-- says its version a few seconds later. Answers are only kept while a check is running.
local V = {}
Addon.VersionCheck = V

local Messages = FojjiCore and FojjiCore.Messages
local K = Addon.UIKit
if not (Messages and K and Messages.ParseVersion) then
    function V.Open() end
    return
end

local QUERY, ANSWER = "FCQ", "FCV"
local WAIT = 10          -- seconds the window waits for answers
local COOLDOWN = 45      -- seconds between two checks, guild-wide
local REPLY_GAP = 30     -- a copy answers at most once in this many seconds
local REPLY_MIN, REPLY_SPREAD = 1, 7
local ROW = 22
local TONE = { good = { 0.45, 0.86, 0.56 }, old = { 1, 0.48, 0.42 } }

local parse, newer = Messages.ParseVersion, Messages._newer
local round                 -- the check in progress: { at = when it was asked, got = { key = version } }
local lastReply, replyDue = -REPLY_GAP, false
local win
local list = {}             -- online guild members, as read when the window opened
local state = { token = 0 }

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local function key(name)
    if type(name) ~= "string" or secret(name) or name == "" then return nil end
    return (name:gsub("%-.*$", ""):gsub("%s", ""):lower())
end
local function myVersion() return parse(FojjiCore_Version) and FojjiCore_Version or nil end
local function myKey() return key((Addon.FullName and Addon.FullName("player")) or (UnitName and UnitName("player"))) end
local function inGuild() return IsInGuild and IsInGuild() and true or false end
local function active() return round ~= nil and GetTime() - round.at < COOLDOWN end
local function waiting() return round ~= nil and GetTime() - round.at < WAIT end

local function begin()
    round = { at = GetTime(), got = {} }
    -- nothing is kept once the check is over and no one is looking at it
    C_Timer.After(COOLDOWN + 1, function()
        if round and not active() and not (win and win:IsShown()) then round = nil end
    end)
end

local function reply()
    replyDue = false
    if not inGuild() then return end
    if Messages.SendVersion("GUILD") then lastReply = GetTime() end
end

local function note(name, version)
    local k = key(name)
    if not (k and active() and parse(version)) then return false end
    if round.got[k] == version then return false end
    round.got[k] = version
    return true
end

local function raidNote()
    local RN = Addon.RaidNote
    if not (RN and RN.AskHashes and RN.InGroup()) then return nil end
    return RN
end

local function noteOf(e, RN)
    local own, hash = RN.LiveHash(), RN.HashOf(e.name)
    if not hash or (own == "0" and hash == "0") then return nil end
    if hash == own then return "Same note", TONE.good end
    return hash == "0" and "No note" or "Other note", TONE.old
end

local function repaintSoon()
    if state.paintDue or not (win and win:IsShown()) then return end
    state.paintDue = true
    C_Timer.After(0.25, function()
        state.paintDue = false
        if win:IsShown() then V.Paint() end
    end)
end

Messages.Listen(V, QUERY, function(message, short, channel, _, fromMe)
    if channel ~= "GUILD" or type(message) ~= "string" or #message > 16 then return end
    if not active() then begin() end
    if note(short, message) then repaintSoon() end
    if fromMe or replyDue then return end
    local delay = REPLY_MIN + math.random() * REPLY_SPREAD
    if GetTime() + delay - lastReply < REPLY_GAP then return end
    replyDue = true
    C_Timer.After(delay, reply)
end, { guild = true })

Messages.Listen(V, ANSWER, function(message, short, channel)
    if channel ~= "GUILD" or not round then return end
    if note(short, message) then repaintSoon() end
end, { guild = true })

local function classColour(class)
    local set = type(CUSTOM_CLASS_COLORS) == "table" and CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = class and type(set) == "table" and set[class]
    if type(c) == "table" and type(c.r) == "number" then return c.r, c.g, c.b end
    return K.C("text")
end

local function readRoster()
    for i = #list, 1, -1 do list[i] = nil end
    if not (inGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return end
    local me, seen = myKey(), {}
    for i = 1, GetNumGuildMembers() or 0 do
        local name, _, _, _, _, _, _, _, online, _, class, _, _, mobile = GetGuildRosterInfo(i)
        local k = key(name)
        if k and online and not mobile and not seen[k] then
            seen[k] = true
            list[#list + 1] = { name = (name:gsub("%-.*$", "")), key = k, class = type(class) == "string" and class or nil, me = k == me }
        end
    end
    if me and not seen[me] then
        local _, class = UnitClass("player")
        list[#list + 1] = { name = (Addon.FullName and Addon.FullName("player")) or UnitName("player"), key = me, class = class, me = true }
    end
end

local function askRoster()
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif GuildRoster then GuildRoster() end
end

local function order(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.rank == 2 and a.version ~= b.version then return newer(a.parsed, b.parsed) end
    return a.name < b.name
end

local function hex(r, g, b)
    return ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

local function row(i)
    local r = win.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, win.child)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("RIGHT")
    if i % 2 == 0 then
        r.stripe = K.solid(r:CreateTexture(nil, "BACKGROUND"), "white", 0.025)
        r.stripe:SetAllPoints()
    end
    r.version = K.T(r, 12, "dim", "RIGHT")
    r.version:SetPoint("RIGHT", -8, 0)
    r.version:SetWidth(84)
    r.note = K.T(r, 12, "dim", "RIGHT")
    r.note:SetPoint("RIGHT", r.version, "LEFT", -4, 0)
    r.name = K.T(r, 13, "text")
    r.name:SetPoint("LEFT", 8, 0)
    r.name:SetPoint("RIGHT", r.note, "LEFT", -8, 0)
    win.rows[i] = r
    return r
end

local function build()
    local f = CreateFrame("Frame", "FojjiCoreVersionCheck", UIParent)
    f:Hide()
    f:SetSize(380, 500)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    Addon.FreeWindow(f)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    K.Surface(f, "frame", 0.98, "accent", 0.7)
    K.Sheen(f, 84, 0.16)
    Addon.EscapeCloses("FojjiCoreVersionCheck")

    local logo = f:CreateTexture(nil, "ARTWORK")
    logo:SetSize(40, 40)
    logo:SetPoint("TOPLEFT", 20, -15)
    logo:SetTexture(K.TEX .. "logo-mid-base")
    local arc = f:CreateTexture(nil, "ARTWORK", nil, 1)
    arc:SetAllPoints(logo)
    arc:SetTexture(K.TEX .. "logo-mid-arc")
    K.paint(function() arc:SetVertexColor(K.C("accent")) end)
    f.spin = K.SpinOnce(arc)
    -- a turning ring finishes the turn it's on, then makes one last eased turn
    if f.spin then
        f.spin:SetScript("OnFinished", function(self)
            if not state.lastTurn then return end
            state.lastTurn = nil
            if f:IsShown() then V.Spin(false) end
        end)
    end

    local brand = K.T(f, 10, "accent", nil, true)
    brand:SetPoint("LEFT", logo, "RIGHT", 13, 10)
    brand:SetText("FOJJICORE")
    local title = K.T(f, 18, "white", nil, true)
    title:SetPoint("LEFT", logo, "RIGHT", 13, -7)
    title:SetText("Guild versions")

    local pill = CreateFrame("Frame", nil, f)
    pill:SetHeight(20)
    pill:SetPoint("LEFT", title, "RIGHT", 10, 0)
    K.Surface(pill, "accent", 0.14, "accent", 0.6)
    pill.text = K.T(pill, 11, "accent", "CENTER", true)
    pill.text:SetPoint("CENTER")
    f.pill = pill

    local x = K.WindowControl(f, "close-cross", 26)
    x:SetPoint("TOPRIGHT", -12, -12)
    x:SetScript("OnClick", function() f:Hide() end)

    local line = K.Hairline(f)
    line:SetPoint("TOPLEFT", 20, -70)
    line:SetPoint("TOPRIGHT", -20, -70)
    local glow = K.Rule(f, 0.8)
    glow:SetPoint("TOPLEFT", line, "TOPLEFT")
    glow:SetWidth(K.RULE_W)

    f.summary = K.T(f, 12, "dim")
    f.summary:SetPoint("TOPLEFT", 20, -82)
    f.summary:SetPoint("RIGHT", -20, 0)

    f.scroll = K.ScrollFrame(f)
    f.scroll:SetPoint("TOPLEFT", 12, -106)
    f.scroll:SetPoint("BOTTOMRIGHT", -30, 56)
    f.child = CreateFrame("Frame", nil, f.scroll)
    f.child:SetSize(338, 1)
    f.scroll:SetScrollChild(f.child)
    f.rows = {}

    f.empty = K.T(f, 14, "dim", "CENTER")
    f.empty:SetPoint("CENTER", 0, -20)
    f.empty:Hide()

    f.refresh = K.Button(f, "Refresh", 104, 28, "primary")
    f.refresh:SetPoint("BOTTOMRIGHT", -20, 16)
    f.refresh:SetScript("OnClick", function() V.Check() end)
    f.again = K.Button(f, "Send note again", 132, 28)
    f.again:SetPoint("RIGHT", f.refresh, "LEFT", -8, 0)
    f.again:SetScript("OnClick", function()
        local RN = raidNote()
        if not RN then return end
        RN.Send(RN.DB().main)
        V.Paint()
    end)

    f:SetScript("OnEvent", function()
        if state.rosterDue then return end
        state.rosterDue = true
        C_Timer.After(1, function()
            state.rosterDue = false
            if not f:IsShown() then return end
            readRoster()
            V.Paint()
        end)
    end)
    f:SetScript("OnShow", function(self) self:RegisterEvent("GUILD_ROSTER_UPDATE") end)
    f:SetScript("OnHide", function(self)
        self:UnregisterEvent("GUILD_ROSTER_UPDATE")
        state.token = state.token + 1
        state.lastTurn = nil
        if self.spin then self.spin:Stop() end
        if round and not active() then round = nil end
    end)
    K.AboveSettings(f)
    return f
end

-- the ring: turning steadily while answers come in, one eased turn otherwise
function V.Spin(loop)
    local g = win and win.spin
    if not g then return end
    local turn = g.turn
    state.lastTurn = nil
    g:Stop()
    if g.SetLooping then g:SetLooping(loop and "REPEAT" or "NONE") end
    if turn then
        turn:SetDuration(loop and 1.3 or 0.9)
        if turn.SetSmoothing then turn:SetSmoothing(loop and "NONE" or "OUT") end
    end
    g:Play()
end

local function settle()
    local g = win.spin
    if g and g.SetLooping and g.IsPlaying and g:IsPlaying() then
        state.lastTurn = true
        g:SetLooping("NONE")
    else
        V.Spin(false)
    end
end

local function setRefresh(on)
    state.canAsk = on and true or false
    local b = win.refresh
    if on then b:Enable() else b:Disable() end
    b:SetAlpha(on and 1 or 0.4)
end

function V.Paint()
    if not win then return end
    local f = win
    local own = myVersion()
    local RN = raidNote()
    f.again:SetShown(RN and RN.CanResend() and RN.CanSend() and true or false)
    f.pill:SetShown(own ~= nil)
    if own then
        f.pill.text:SetText(own)
        f.pill:SetWidth(math.ceil(f.pill.text:GetStringWidth() or 0) + 18)
    end

    local message = state.message
    f.empty:SetShown(message ~= nil)
    f.scroll:SetShown(message == nil)
    f.summary:SetShown(message == nil)
    V.shown, V.summary = {}, nil
    if message then
        f.empty:SetText(message)
        return
    end

    local got = round and round.got or {}
    local pending = waiting()
    local best = own and parse(own)
    local bestText = own
    for _, e in ipairs(list) do
        e.version = e.me and own or got[e.key]
        e.parsed = e.version and parse(e.version) or nil
        if e.parsed and (not best or newer(e.parsed, best)) then best, bestText = e.parsed, e.version end
    end
    local count = { 0, 0, 0 }
    for _, e in ipairs(list) do
        e.rank = (not e.parsed and 3) or (newer(best, e.parsed) and 2) or 1
        count[e.rank] = count[e.rank] + 1
    end
    table.sort(list, order)

    local Tr = Addon.Tr
    local none = pending and "..." or Tr("No reply")
    for i, e in ipairs(list) do
        local r = row(i)
        r.name:SetText(e.name)
        r.name:SetTextColor(classColour(e.class))
        if e.rank == 3 then
            r.version:SetText(none)
            r.version:SetTextColor(K.C("dim"))
        else
            r.version:SetText(e.version)
            local tone = e.rank == 1 and TONE.good or TONE.old
            r.version:SetTextColor(tone[1], tone[2], tone[3])
        end
        local said, tint
        if RN then said, tint = noteOf(e, RN) end
        r.note:SetText(said and Tr(said) or "")
        if said then r.note:SetTextColor(tint[1], tint[2], tint[3]) end
        r:Show()
        V.shown[i] = { name = e.name, version = e.version, rank = e.rank, text = e.rank == 3 and none or e.version, note = said }
    end
    for i = #list + 1, #f.rows do f.rows[i]:Hide() end
    f.child:SetHeight(math.max(1, #list * ROW))

    local parts = {}
    if bestText then
        parts[#parts + 1] = hex(TONE.good[1], TONE.good[2], TONE.good[3]) .. Tr("%d on %s"):format(count[1], bestText) .. "|r"
    end
    if count[2] > 0 then parts[#parts + 1] = hex(TONE.old[1], TONE.old[2], TONE.old[3]) .. Tr("%d older"):format(count[2]) .. "|r" end
    if count[3] > 0 then parts[#parts + 1] = Tr(pending and "%d waiting" or "%d no reply"):format(count[3]) end
    V.summary = table.concat(parts, "  ·  ")
    f.summary:SetText(V.summary)
end

-- asks the guild, or joins the check someone else has just started
function V.Check()
    if not win then return end
    state.token = state.token + 1
    local token = state.token
    state.message = nil
    if not inGuild() then
        state.message = "You're not in a guild."
    elseif Messages.InBattleground() then
        state.message = "Not available in battlegrounds."
    end
    if state.message then
        setRefresh(false)
        V.Paint()
        V.Spin(false)
        return
    end

    askRoster()
    readRoster()
    if not active() then
        local own = myVersion()
        if own and Messages.Send(QUERY, own, "GUILD") then begin() end
    end
    local RN = raidNote()
    if RN then
        if not state.noteHook then
            state.noteHook = true
            RN.OnChange(function(what) if what == "hashes" then repaintSoon() end end)
        end
        RN.AskHashes()
    end
    V.Paint()

    setRefresh(false)
    local left = round and (COOLDOWN - (GetTime() - round.at)) or 5
    C_Timer.After(math.max(0.1, left), function()
        if state.token == token and win:IsShown() then setRefresh(true) end
    end)

    if waiting() then
        V.Spin(true)
        C_Timer.After(math.max(0.1, WAIT - (GetTime() - round.at)), function()
            if state.token ~= token or not win:IsShown() then return end
            V.Paint()
            settle()
        end)
    else
        V.Spin(false)
    end
end

function V.Open()
    win = win or build()
    K.repaint()
    if not win:IsShown() then
        win.scroll:SetVerticalScroll(0)
        if Addon.FadeIn then Addon.FadeIn(win, 0.2, 1) else win:Show() end
    end
    win:Raise()
    V.Check()
end

-- for tests
function V.State() return round, state, list end
