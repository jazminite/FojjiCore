local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RC = Addon.ReadyCheck
local ROW, PAD, ICON, SHOWN = 22, 14, 16, 16
local GOOD, BAD, WARN = { 0.27, 0.80, 0.45 }, { 1.00, 0.33, 0.33 }, { 1.00, 0.78, 0.30 }
local K, win
local rows = {}
local showAll

local function classColour(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return K.C("text")
end

local function paint(t, c, a) t:SetVertexColor(c[1], c[2], c[3], a or 1) end

local function rowTip(self)
    local p = self.person
    if not (p and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(Addon.TrText(p.name), classColour(p.class))
    local function line(label, value, c)
        c = c or { 0.88, 0.89, 0.91 }
        GameTooltip:AddDoubleLine(Addon.Tr(label), Addon.Tr(value), 0.6, 0.63, 0.67, c[1], c[2], c[3])
    end
    line("Group", tostring(p.group))
    if not p.online then line("Status", "Offline", BAD)
    elseif p.answer then line("Status", p.answer == "yes" and "Ready" or p.answer == "no" and "Not ready" or p.answer == "away" and "Away" or "No answer yet", p.answer == "yes" and GOOD or p.answer == "no" and BAD or WARN) end
    if not p.online then
    elseif p.unknown then line("Buffs", "Out of sight or hidden", WARN)
    elseif p.read then
        line("Food", p.food or "None", not p.food and BAD or nil)
        line("Flask or elixir", p.flask or p.elixir or RC.sure and "None" or "Unknown", RC.sure and not (p.flask or p.elixir) and BAD or nil)
        for _, b in ipairs(RC.tally.buffs) do
            local lacks
            for _, l in ipairs(p.lacks) do if l == b then lacks = true end end
            if lacks then line(b.name, "Missing", BAD) elseif p.has[b.key] then line(b.name, p.has[b.key]) end
        end
    end
    if p.percent then
        line("Durability", p.percent .. "%" .. (p.broken > 0 and (" (" .. p.broken .. " broken)") or ""), (p.percent < 30 or p.broken > 0) and BAD or nil)
    else line("Durability", "Unknown") end
    GameTooltip:Show()
end

local function cell(row)
    local c = {}
    c.icon = K.Glyph(row, "icon-check", 13, "dim")
    c.text = K.T(row, 12, "dim", "CENTER")
    function c:Set(kind, a)
        self.icon:SetShown(kind == "yes" or kind == "no" or kind == "away")
        self.text:SetShown(kind == "?" or kind == "-" or kind == "wait")
        if kind == "yes" then self.icon:SetTexture(K.TEX .. "icon-check") paint(self.icon, GOOD, a or 0.8)
        elseif kind == "no" then self.icon:SetTexture(K.TEX .. "close-cross") paint(self.icon, BAD, a)
        elseif kind == "away" then self.icon:SetTexture(K.TEX .. "icon-stopwatch") paint(self.icon, WARN, a)
        elseif kind then self.text:SetText(kind == "-" and "–" or kind == "wait" and "..." or "?") end
    end
    function c:At(x, w)
        self.icon:ClearAllPoints()
        self.icon:SetPoint("CENTER", row, "LEFT", x + w / 2, 0)
        self.text:ClearAllPoints()
        self.text:SetPoint("CENTER", row, "LEFT", x + w / 2, 0)
    end
    return c
end

local function getRow(i)
    local r = rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, win.body)
    r:SetHeight(ROW)
    r.band = r:CreateTexture(nil, "BACKGROUND")
    r.band:SetTexture(K.WHITE)
    r.band:SetAllPoints()
    r.band:SetVertexColor(1, 1, 1, i % 2 == 0 and 0.03 or 0)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetTexture(K.WHITE)
    r.hl:SetAllPoints()
    r.hl:SetVertexColor(1, 1, 1, 0.05)
    r.answer = cell(r)
    r.name = K.T(r, 12, "text")
    r.food, r.flask, r.buffs = cell(r), cell(r), cell(r)
    r.lacks = {}
    r.worn = K.T(r, 12, "dim", "CENTER")
    r.state = K.T(r, 12, "dim")
    r:SetScript("OnEnter", function(self) rowTip(self) K.KeepTip(self, rowTip) end)
    r:SetScript("OnLeave", K.DropTip)
    rows[i] = r
    return r
end

local function lackIcon(r, i)
    local t = r.lacks[i]
    if not t then
        t = r:CreateTexture(nil, "ARTWORK")
        t:SetSize(ICON, ICON)
        K.Crop(t)
        r.lacks[i] = t
    end
    return t
end

local ANSWERS = { yes = "yes", no = "no", wait = "wait", away = "away" }
local function paintRow(r, p, x)
    r.person = p
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", x.name, 0)
    r.name:SetText(p.name)
    r.name:SetTextColor(classColour(p.class))
    r.name:SetAlpha(p.online and 1 or 0.5)
    r.answer:At(x.answer, 20)
    r.answer:Set(p.online and p.answer and ANSWERS[p.answer] or nil, 1)
    local asked = p.online and p.read
    local function kind(has, want, unsure)
        if not asked then return nil end
        if not has and (p.unknown or unsure) then return "?" end
        return has and "yes" or want and "no" or "-"
    end
    r.food:At(x.food, x.col)
    r.flask:At(x.flask, x.col)
    r.buffs:At(x.buffs, x.buffW)
    r.state:SetShown(not p.online)
    r.state:ClearAllPoints()
    r.state:SetPoint("CENTER", r, "LEFT", x.food + x.col / 2, 0)
    r.state:SetText("Offline")
    r.food:Set(kind(p.food, RC.tally.wantFood))
    r.flask:Set(kind(p.flask or p.elixir, RC.tally.wantFlask, not RC.sure))
    local n = asked and #p.lacks or 0
    r.buffs:Set(asked and n == 0 and #RC.tally.buffs > 0 and (p.unknown and "?" or "yes") or nil)
    local from = x.buffs + (x.buffW - n * (ICON + 3) + 3) / 2
    for i = 1, n do
        local t = lackIcon(r, i)
        t:SetTexture(p.lacks[i].icon)
        t:ClearAllPoints()
        t:SetPoint("LEFT", from + (i - 1) * (ICON + 3), 0)
        t:Show()
    end
    for i = n + 1, #r.lacks do r.lacks[i]:Hide() end
    r.worn:ClearAllPoints()
    r.worn:SetPoint("CENTER", r, "LEFT", x.worn + x.col / 2, 0)
    r.worn:SetText(not p.online and "" or p.percent and p.percent .. "%" or "?")
    if p.percent and (p.percent < 30 or p.broken > 0) then r.worn:SetTextColor(BAD[1], BAD[2], BAD[3])
    elseif p.percent and p.percent < 60 then r.worn:SetTextColor(WARN[1], WARN[2], WARN[3])
    else r.worn:SetTextColor(K.C("dim")) end
end

local function refresh()
    if not (win and win:IsShown()) then return end
    local t = RC.tally
    local list, folded = {}, 0
    for _, p in ipairs(RC.order) do if p.bad then list[#list + 1] = p end end
    for _, p in ipairs(RC.order) do
        if not p.bad then
            if showAll or p.answer == "wait" then list[#list + 1] = p else folded = folded + 1 end
        end
    end
    local nameW = 130
    for _, p in ipairs(list) do nameW = math.max(nameW, math.ceil(K.TextWidth(p.name, 12)) + 14) end
    local x = { answer = 0, name = 26, col = 58, buffW = math.max(58, #t.buffs * (ICON + 3) + 14) }
    x.food = x.name + nameW
    x.flask = x.food + x.col
    x.buffs = x.flask + x.col
    x.worn = x.buffs + x.buffW
    local width = x.worn + x.col
    local shown = math.min(#list, SHOWN)
    local scrolls = #list > SHOWN
    win.body:SetWidth(width)
    for i, p in ipairs(list) do
        local r = getRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
        r:SetWidth(width)
        paintRow(r, p, x)
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() rows[i].person = nil end
    win.body:SetHeight(math.max(1, #list * ROW))
    win.scroll:SetHeight(math.max(1, shown * ROW))
    local heads = {
        { "Food", t.food, x.food, x.col }, { "Flask", t.flask, x.flask, x.col },
        { "Buffs", nil, x.buffs, x.buffW }, { "Repair", nil, x.worn, x.col },
    }
    for i, h in ipairs(heads) do
        local fs = win.heads[i]
        fs:ClearAllPoints()
        fs:SetPoint("TOP", win, "TOPLEFT", PAD + h[3] + h[4] / 2, -47)
        fs:SetText(h[2] and Addon.Tr(h[1]) .. " |cffffffff" .. h[2] .. "|r" or h[1])
        fs:SetShown(#list > 0)
    end
    win.title:SetText(RC.asked and "Ready check" or "Raid overview")
    win.sum:SetText(Addon.Tr("|cffffffff%d|r / %d ready"):format(t.ready, t.total))
    local y = #list > 0 and 66 + shown * ROW or 48
    win.fold:SetShown(folded > 0 or showAll)
    win.fold.label:SetText(showAll and "Only what is missing" or #list == 0 and "Everyone is ready" or folded .. " ready")
    win.fold.icon:SetTexture(K.TEX .. (showAll and "icon-chevron-up" or "icon-chevron-down"))
    win.fold:SetWidth(K.OwnWidth(win.fold.label) + 34)
    win.tell:SetEnabled(#list > 0)
    win:SetSize(width + PAD * 2 + (scrolls and 14 or 0), y + 44)
end
RC.OnChange = refresh

local function save()
    local p, _, rp, x, y = win:GetPoint()
    RC.Cfg().pos = { p, rp, x, y }
end

local function build()
    K = Addon.UIKit
    win = CreateFrame("Frame", "FojjiCoreReadyCheck", UIParent)
    win:SetFrameStrata("HIGH")
    win:SetSize(420, 200)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local left, top = self:GetLeft(), self:GetTop()
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        save()
    end)
    Addon.FreeWindow(win, nil, save)
    K.Surface(win, "frame", 0.97, "border", 1)
    K.Sheen(win, 40, 0.08)
    if Addon.EscapeCloses then Addon.EscapeCloses("FojjiCoreReadyCheck") end
    win.title = K.T(win, 14, "white")
    win.title:SetPoint("TOPLEFT", PAD, -13)
    win.sum = K.T(win, 12, "dim")
    win.sum:SetPoint("LEFT", win.title, "RIGHT", 12, 0)
    local close = K.WindowControl(win, "close-cross", 24)
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", RC.Close)
    local rule = K.Hairline(win)
    rule:SetPoint("TOPLEFT", PAD, -40)
    rule:SetPoint("TOPRIGHT", -PAD, -40)
    win.time = K.solid(win:CreateTexture(nil, "OVERLAY"), "accent", 1)
    win.time:SetPoint("TOPLEFT", rule, "TOPLEFT", 0, 1)
    K.PixelLine(win.time, nil, 2)
    win.time:Hide()
    win.heads = {}
    for i = 1, 4 do win.heads[i] = K.T(win, 11, "dim", "CENTER") end
    win.scroll = K.ScrollFrame(win)
    win.scroll:SetPoint("TOPLEFT", PAD, -64)
    win.scroll:SetPoint("RIGHT", win, "RIGHT", -PAD, 0)
    win.scroll.bar:ClearAllPoints()
    win.scroll.bar:SetPoint("TOPRIGHT", win.scroll, "TOPRIGHT", 2, 0)
    win.scroll.bar:SetPoint("BOTTOMRIGHT", win.scroll, "BOTTOMRIGHT", 2, 0)
    win.body = CreateFrame("Frame", nil, win.scroll)
    win.body:SetSize(400, 10)
    win.scroll:SetScrollChild(win.body)
    win.fold = K.Button(win, "Ready", 100, 26, "ghost", "icon-chevron-down")
    win.fold:SetScript("OnClick", function() showAll = not showAll refresh() end)
    win.fold:SetPoint("BOTTOMLEFT", PAD, 10)
    win.tell = K.Button(win, "Tell the raid", 116, 26, "primary")
    win.tell:SetPoint("BOTTOMRIGHT", -PAD, 10)
    win.tell:SetScript("OnClick", RC.Tell)
    win:SetScript("OnUpdate", function(self)
        local ends = RC.ends
        local left = ends and ends - GetTime() or 0
        if left <= 0 then self.time:Hide() return end
        self.from = math.max(self.from or left, left)
        self.time:SetWidth(math.max(1, (self:GetWidth() - PAD * 2) * left / self.from))
        self.time:Show()
    end)
    win:SetScript("OnHide", function() if RC.IsOpen then RC.IsOpen = nil RC.Close() end end)
    local pos = RC.Cfg().pos
    if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else win:SetPoint("TOP", 0, -140) end
end

function RC.IsShown() return win ~= nil and win:IsShown() end
function RC.Hovered() return win ~= nil and win:IsShown() and win:IsMouseOver() end
function RC.Show()
    if not win then build() end
    showAll = nil
    win.from = nil
    RC.IsOpen = true
    win:Show()
    win.scroll:SetVerticalScroll(0)
    refresh()
end
function RC.Hide()
    if not win then return end
    RC.IsOpen = nil
    win:Hide()
end
