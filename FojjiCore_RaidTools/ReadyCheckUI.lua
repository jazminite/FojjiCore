local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RC = Addon.ReadyCheck
local ROW, PAD, ICON, SHOWN = 26, 12, 16, 16
local NAME = 29
local HEAD, LABELS, FOOT = 40, 28, 44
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
    GameTooltip:AddLine(p.name, classColour(p.class))
    local function line(label, value, c)
        c = c or { 0.88, 0.89, 0.91 }
        GameTooltip:AddDoubleLine(Addon.Tr(label), Addon.Tr(value), 0.6, 0.63, 0.67, c[1], c[2], c[3])
    end
    line("Group", p.group > 0 and tostring(p.group) or "Unknown")
    if not p.online then line("Status", "Offline", BAD)
    elseif p.answer then line("Status", p.answer == "yes" and "Ready" or p.answer == "no" and "Not ready" or p.answer == "away" and "No answer" or "No answer yet", p.answer == "yes" and GOOD or p.answer == "no" and BAD or WARN) end
    if p.online and p.unknown then line("Buffs", "Out of sight or hidden", WARN)
    elseif p.online and p.read then
        local function named(name, icon)
            return icon and ("|T" .. icon .. ":14:14:0:0:64:64:5:59:5:59|t " .. name) or name
        end
        line("Food", named(p.food, p.foodIcon) or "None", not p.food and BAD or nil)
        local list = p.drinks
        if list and #list > 0 then
            for i = 1, #list, 2 do
                line(i == 1 and "Flask or elixir" or " ", named(list[i], list[i + 1]))
            end
        else
            line("Flask or elixir", RC.sure and "None" or "Unknown", RC.sure and BAD or nil)
        end
        for _, b in ipairs(RC.tally.buffs) do
            local lacks
            for _, l in ipairs(p.lacks) do if l == b then lacks = true end end
            if lacks then line(b.name, "Missing", BAD) elseif p.has[b.key] then line(b.name, p.has[b.key]) end
        end
    end
    if p.online and p.percent then
        line("Durability", p.broken > 0 and Addon.Tr("%d%% (%d broken)"):format(p.percent, p.broken) or p.percent .. "%", p.repair and BAD or nil)
    else line("Durability", "Unknown") end
    GameTooltip:Show()
end

local function buffPicture(row, size)
    local t = row:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    K.Crop(t)
    local edge = K.solid(row:CreateTexture(nil, "BORDER"), "border")
    edge:SetPoint("TOPLEFT", t, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 1, -1)
    t.edge = edge
    return t
end

local function cell(row)
    local c = {}
    c.icon = K.Glyph(row, "icon-check", 13, "dim")
    c.text = K.T(row, 12, "dim", "CENTER")
    local function picture(t, icon, offset)
        if not icon then
            if t then t:Hide() t.edge:Hide() end
            return t
        end
        if not t then t = buffPicture(row, 17) end
        t:ClearAllPoints()
        t:SetPoint("CENTER", c.icon, "CENTER", offset, 0)
        t:SetTexture(icon)
        t.edge:Show()
        t:Show()
        return t
    end
    function c:Set(kind, icon, list)
        local extra = list and #list / 2 - 1 or 0
        local pair = icon and extra == 1 and list[4]
        self.pic = picture(self.pic, icon, extra > 0 and -10 or 0)
        self.second = picture(self.second, pair, 10)
        if icon then
            self.icon:Hide()
            self.text:SetShown(extra > 0 and not pair)
            if extra > 0 and not pair then
                self.text:ClearAllPoints()
                self.text:SetPoint("LEFT", self.pic, "RIGHT", 3, 0)
                self.text:SetText("+" .. extra)
            end
            return
        end
        self.icon:SetShown(kind == "yes" or kind == "no")
        self.text:SetShown(kind == "?" or kind == "-")
        if kind == "yes" then self.icon:SetTexture(K.TEX .. "icon-check") paint(self.icon, GOOD, 0.85)
        elseif kind == "no" then self.icon:SetTexture(K.TEX .. "close-cross") paint(self.icon, BAD)
        elseif kind then self.text:SetText(kind == "-" and "–" or "?") end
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
    r.line = K.Hairline(r)
    r.line:SetPoint("BOTTOMLEFT")
    r.line:SetPoint("BOTTOMRIGHT")
    r.line:SetAlpha(0.5)
    r.hl = r:CreateTexture(nil, "HIGHLIGHT")
    r.hl:SetTexture(K.WHITE)
    r.hl:SetAllPoints()
    r.hl:SetVertexColor(1, 1, 1, 0.05)
    r.flag = r:CreateTexture(nil, "ARTWORK")
    r.flag:SetTexture(K.WHITE)
    r.flag:SetPoint("TOPLEFT", 0, -3)
    r.flag:SetPoint("BOTTOMLEFT", 0, 3)
    K.PixelLine(r.flag, true, 2)
    r.group = K.T(r, 11, "dim", "CENTER")
    r.group:SetPoint("CENTER", r, "LEFT", 15, 0)
    r.answer = K.Glyph(r, "icon-clock", 13, "dim")
    r.name = K.T(r, 12, "text")
    r.food, r.flask, r.buffs = cell(r), cell(r), cell(r)
    r.lacks = {}
    r.worn = K.T(r, 12, "dim", "CENTER")
    r.repair = K.Glyph(r, "icon-shield", 13, "dim")
    r.repair:SetPoint("RIGHT", r.worn, "LEFT", -3, 0)
    r.state = K.T(r, 12, "dim")
    r:SetScript("OnEnter", function(self) rowTip(self) K.KeepTip(self, rowTip) end)
    r:SetScript("OnLeave", K.DropTip)
    r:SetScript("OnHide", K.DropTip)
    rows[i] = r
    return r
end

local function lackIcon(r, i)
    local t = r.lacks[i]
    if not t then
        t = buffPicture(r, ICON)
        r.lacks[i] = t
    end
    return t
end

local replies = {
    yes = { "Ready", "icon-check", GOOD },
    no = { "Not ready", "close-cross", BAD },
    wait = { "Waiting", "icon-clock", WARN },
    away = { "No answer", "icon-stopwatch", WARN },
    offline = { "Offline", "ui-close" },
    unknown = { "Unknown", "icon-info" },
    checking = { "Checking...", "icon-clock" },
    food = { "No food", "close-cross", BAD },
    flask = { "No flask", "close-cross", BAD },
    buffs = { "Missing buffs", "close-cross", BAD },
    repair = { "Repair", "icon-shield", BAD },
    late = { "Not checked", "icon-info" },
    clear = { "No issues", "icon-check", GOOD },
}

local function status(p)
    if not p.online then return "offline" end
    if RC.asked then return p.answer or "late" end
    if not p.read then return "checking" end
    if p.bad then
        if p.repair then return "repair" end
        if RC.tally.wantFood and not p.food then return "food" end
        if RC.tally.wantFlask and not (p.flask or p.elixir) then return "flask" end
        return "buffs"
    end
    if p.unknown then return "unknown" end
    return "clear"
end

local function supply(p, has, want, unsure)
    if not (p.online and p.read) then return nil end
    if p.unknown or not has and unsure then return "?" end
    return has and "yes" or want and "no" or "-"
end

local function paintRow(r, p, x)
    r.person = p
    r.group:SetText(p.group > 0 and p.group or "?")
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", NAME, 0)
    r.name:SetWidth(x.reply - NAME - 9)
    if r.name.trSetText then r.name:trSetText(p.name) else r.name:SetText(p.name) end
    r.name:SetTextColor(classColour(p.class))
    r.name:SetAlpha(p.online and 1 or 0.65)
    local state = status(p)
    local reply = replies[state]
    r.answer:ClearAllPoints()
    r.answer:SetPoint("LEFT", x.reply, 0)
    r.answer:SetTexture(K.TEX .. reply[2])
    r.state:ClearAllPoints()
    r.state:SetPoint("LEFT", r.answer, "RIGHT", 5, 0)
    r.state:SetText(reply[1])
    if reply[3] then
        local c = reply[3]
        paint(r.answer, c)
        r.state:SetTextColor(c[1], c[2], c[3])
    else
        r.answer:SetColorName("dim")
        r.state:SetColorName("dim")
    end
    r.flag:SetShown(p.bad)
    if p.bad then
        local colour = state == "away" and WARN or BAD
        paint(r.band, colour, 0.06)
        if state == "offline" then r.flag:SetVertexColor(K.C("dim")) else paint(r.flag, colour, 0.88) end
    elseif state == "wait" then paint(r.band, WARN, 0.035)
    else r.band:SetVertexColor(1, 1, 1, 0.018) end
    local asked = p.online and p.read
    r.food:At(x.food, x.col)
    r.flask:At(x.flask, x.col)
    r.buffs:At(x.buffs, x.buffW)
    local known = asked and not p.unknown
    local list = known and p.drinks
    r.food:Set(supply(p, p.food, RC.tally.wantFood), known and p.foodIcon)
    r.flask:Set(supply(p, p.flask or p.elixir, RC.tally.wantFlask, not RC.sure), list and list[2], list)
    local n = asked and #p.lacks or 0
    r.buffs:Set(asked and n == 0 and (p.unknown and "?" or p.buffChecked and "yes" or "-") or nil)
    local from = x.buffs + (x.buffW - n * (ICON + 4) + 4) / 2
    for i = 1, n do
        local t = lackIcon(r, i)
        t:SetTexture(p.lacks[i].icon)
        t:ClearAllPoints()
        t:SetPoint("LEFT", from + (i - 1) * (ICON + 4), 0)
        paint(t.edge, BAD, 0.85)
        t.edge:Show()
        t:Show()
    end
    for i = n + 1, #r.lacks do r.lacks[i]:Hide() r.lacks[i].edge:Hide() end
    local repair = p.online and p.repair
    r.repair:SetShown(repair)
    if repair then paint(r.repair, BAD) end
    r.worn:ClearAllPoints()
    r.worn:SetPoint("CENTER", r, "LEFT", x.worn + x.gearW / 2 + (repair and 8 or 0), 0)
    r.worn:SetText(not p.online and "" or p.percent and p.percent .. "%" or "?")
    if repair then r.worn:SetTextColor(BAD[1], BAD[2], BAD[3])
    elseif p.percent and p.percent < 60 then r.worn:SetTextColor(WARN[1], WARN[2], WARN[3])
    else r.worn:SetTextColor(K.C("dim")) end
    if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(r) then rowTip(r) end
end

local function columns()
    local nameW, replyW = 134, 88
    for _, p in ipairs(RC.order) do nameW = math.max(nameW, K.TextWidth(p.name, 12, win) + NAME + 12) end
    for _, entry in pairs(replies) do
        replyW = math.max(replyW, K.TextWidth(entry[1], 12, win) + 30)
    end
    local counts = K.TextWidth("  40/40", 11, win) + 10
    local col = math.max(64, K.TextWidth("Food", 11, win) + counts, K.TextWidth("Flask", 11, win) + counts)
    local gearW = math.max(60, K.TextWidth("Durability", 11, win) + 14)
    local x = { reply = nameW, col = col, buffW = math.max(K.TextWidth("Buffs", 11, win) + counts, #Addon.ReadyData.buffs * (ICON + 4) + 6) }
    x.food = x.reply + replyW
    x.flask = x.food + col
    x.buffs = x.flask + col
    x.worn = x.buffs + x.buffW
    x.gearW = gearW
    x.width = x.worn + gearW
    return x
end

local function countReply(text, previous, label, n, c)
    text:SetShown(n > 0)
    if n == 0 then return previous end
    text:ClearAllPoints()
    text:SetPoint("LEFT", previous, "RIGHT", 14, 0)
    text:SetText(Addon.Tr(label):format(n))
    if c then text:SetTextColor(c[1], c[2], c[3]) end
    return text
end

local function refresh()
    if not (win and win:IsShown()) then return end
    local t = RC.tally
    local list, waiting, issues, ready = {}, 0, 0, 0
    local declined, away, offline = 0, 0, 0
    local buckets = { list, {}, {}, {} }
    for _, p in ipairs(RC.order) do
        if p.bad then issues = issues + 1 end
        if not p.online then offline = offline + 1
        elseif p.answer == "wait" then waiting = waiting + 1
        elseif p.answer == "yes" then ready = ready + 1
        elseif p.answer == "no" then declined = declined + 1
        elseif p.answer == "away" then away = away + 1 end
        local priority
        if not p.online or p.answer == "no" or p.answer == "away" then priority = 1
        elseif p.answer == "wait" then priority = 2
        elseif p.bad or not p.read or p.unknown or RC.asked and not p.answer then priority = 3
        elseif showAll then priority = 4 end
        if priority then
            local group = buckets[priority]
            group[#group + 1] = p
        end
    end
    for i = 2, #buckets do
        for _, p in ipairs(buckets[i]) do list[#list + 1] = p end
    end
    local x = columns()
    local width = x.width
    local room = UIParent:GetHeight() / win:GetScale() - HEAD - LABELS - FOOT - 8
    local shown = math.min(#list, SHOWN, math.max(1, math.floor(room / ROW)))
    win:SetSize(width + PAD * 2, HEAD + (shown > 0 and LABELS + shown * ROW or 0) + FOOT)
    win.body:SetSize(width, math.max(1, #list * ROW))
    win.scroll:SetHeight(math.max(1, shown * ROW))
    win.scroll:SetShown(shown > 0)
    if win.scroll:GetVerticalScroll() > (#list - shown) * ROW then win.scroll:SetVerticalScroll((#list - shown) * ROW) end
    for i, p in ipairs(list) do
        local r = getRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
        r:SetWidth(width)
        paintRow(r, p, x)
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide() rows[i].person = nil end
    win.header:SetShown(shown > 0)
    local function heading(i, title, left, w, count, checked)
        local fs = win.heads[i]
        fs:ClearAllPoints()
        if w then fs:SetPoint("CENTER", win.header, "LEFT", left + w / 2, 0)
        else fs:SetPoint("LEFT", left, 0) end
        if checked and checked > 0 then
            fs:SetText(Addon.Tr(title) .. "  |cffffffff" .. count .. "|r/" .. checked)
        else fs:SetText(title) end
    end
    heading(1, "Player", NAME)
    heading(2, RC.asked and "Reply" or "Status", x.reply)
    heading(3, "Food", x.food, x.col, t.food, t.seen)
    heading(4, "Flask", x.flask, x.col, t.flask, RC.sure and t.seen)
    heading(5, "Buffs", x.buffs, x.buffW, t.buffFull, t.buffChecked)
    heading(6, "Durability", x.worn, x.gearW)
    win.title:SetText(RC.asked and "Ready check" or "Raid overview")
    win.sum:SetText(RC.asked and Addon.Tr("|cffffffff%d|r / %d ready"):format(ready, t.total) or Addon.Tr("%d players"):format(t.total))
    win.waiting = waiting
    win.pending:SetShown(waiting > 0)
    win.pending:SetText(Addon.Tr("%d waiting"):format(waiting))
    win.pending:SetTextColor(WARN[1], WARN[2], WARN[3])
    local previous = countReply(win.declined, waiting > 0 and win.pending or win.sum, "%d not ready", declined, BAD)
    previous = countReply(win.away, previous, "%d no reply", away, WARN)
    countReply(win.offline, previous, "%d offline", offline)
    win.fold:SetShown(#list < t.total or showAll)
    win.fold.label:SetText(showAll and "Show fewer" or Addon.Tr("Show all %d"):format(t.total))
    win.fold.icon:SetTexture(K.TEX .. (showAll and "icon-chevron-up" or "icon-chevron-down"))
    win.fold:SetWidth(K.OwnWidth(win.fold.label) + 42)
    win.tell:SetShown(shown > 0)
    win.tell:SetEnabled(issues > 0)
    win.clear:SetShown(shown == 0 and t.total > 0)
    win.clear:SetText(RC.asked and ready == t.total and "Everyone is ready" or "No issues found")
    win.clear:SetTextColor(GOOD[1], GOOD[2], GOOD[3])
    win.done:SetShown(win.clear:IsShown())
    paint(win.done, GOOD)
    if RC.ends and waiting > 0 and RC.ends > GetTime() and not win:GetScript("OnUpdate") then win:SetScript("OnUpdate", win.countdown) end
    win:countdown()
end
RC.OnChange = refresh

local function save()
    local p, _, rp, x, y = win:GetPoint()
    local scale = win:GetScale()
    RC.Cfg().pos = { p, rp, x * scale, y * scale }
end

local function resize()
    local old, scale = win:GetScale(), Addon.WindowScale()
    if math.abs(old - scale) > 0.00001 then
        local p, parent, rp, x, y = win:GetPoint()
        win:SetScale(scale)
        win:ClearAllPoints()
        win:SetPoint(p, parent, rp, x * old / scale, y * old / scale)
        K.RefreshScale()
    end
    refresh()
end

local function build()
    K = Addon.UIKit
    win = CreateFrame("Frame", "FojjiCoreReadyCheck", UIParent)
    win:SetScale(Addon.WindowScale())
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
    win:SetClampedToScreen(true)
    Addon.FreeWindow(win, nil, save, { keepClamp = true })
    K.Surface(win, "frame", 0.97, "border", 1)
    K.Sheen(win, HEAD, 0.11)
    if Addon.EscapeCloses then Addon.EscapeCloses("FojjiCoreReadyCheck") end
    local mark = K.Glyph(win, "icon-raid", 17, "accent")
    mark:SetPoint("LEFT", win, "TOPLEFT", PAD + 1, -HEAD / 2)
    win.title = K.T(win, 14, "white")
    win.title:SetPoint("LEFT", mark, "RIGHT", 8, 0)
    win.sum = K.T(win, 12, "dim")
    win.sum:SetPoint("LEFT", win.title, "RIGHT", 16, 0)
    win.pending = K.T(win, 12, "dim")
    win.pending:SetPoint("LEFT", win.sum, "RIGHT", 14, 0)
    win.declined = K.T(win, 12, "dim")
    win.away = K.T(win, 12, "dim")
    win.offline = K.T(win, 12, "dim")
    local close = K.WindowControl(win, "close-cross", 24)
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", RC.Close)
    win.seconds = K.T(win, 12, "white", "RIGHT")
    win.seconds:SetPoint("RIGHT", close, "LEFT", -10, 0)
    win.clock = K.Glyph(win, "icon-stopwatch", 13, "accent")
    win.clock:SetPoint("RIGHT", win.seconds, "LEFT", -6, 0)
    local rule = K.Hairline(win)
    rule:SetPoint("TOPLEFT", PAD, -HEAD)
    rule:SetPoint("TOPRIGHT", -PAD, -HEAD)
    win.time = K.solid(win:CreateTexture(nil, "OVERLAY"), "accent", 1)
    win.time:SetPoint("TOPLEFT", rule, "TOPLEFT", 0, 1)
    K.PixelLine(win.time, nil, 2)
    win.time:Hide()
    win.header = CreateFrame("Frame", nil, win)
    win.header:SetPoint("TOPLEFT", PAD, -HEAD)
    win.header:SetPoint("TOPRIGHT", -PAD, -HEAD)
    win.header:SetHeight(LABELS)
    local tint = K.solid(win.header:CreateTexture(nil, "BACKGROUND"), "accent", 0.045)
    tint:SetAllPoints()
    local party = K.Glyph(win.header, "ui-party", 14, "accent")
    party:SetPoint("CENTER", win.header, "LEFT", 15, 0)
    win.heads = {}
    for i = 1, 6 do win.heads[i] = K.T(win.header, 11, "dim", "CENTER") end
    win.scroll = K.ScrollFrame(win)
    win.scroll:SetPoint("TOPLEFT", PAD, -HEAD - LABELS)
    win.scroll:SetPoint("TOPRIGHT", -PAD, -HEAD - LABELS)
    win.scroll.bar:ClearAllPoints()
    win.scroll.bar:SetPoint("TOPRIGHT", win.scroll, "TOPRIGHT", 9, 0)
    win.scroll.bar:SetPoint("BOTTOMRIGHT", win.scroll, "BOTTOMRIGHT", 9, 0)
    win.body = CreateFrame("Frame", nil, win.scroll)
    win.body:SetSize(400, 10)
    win.scroll:SetScrollChild(win.body)
    win.fold = K.Button(win, "Ready", 100, 26, "ghost", "icon-chevron-down")
    win.fold:SetScript("OnClick", function()
        showAll = not showAll
        win.scroll:SetVerticalScroll(0)
        refresh()
    end)
    win.fold:SetPoint("BOTTOMLEFT", PAD, 9)
    win.tell = K.Button(win, "Tell the raid", 124, 26, "primary", "icon-gossip")
    win.tell:SetPoint("BOTTOMRIGHT", -PAD, 9)
    win.tell:SetScript("OnClick", RC.Tell)
    win.clear = K.T(win, 12, "white", "RIGHT")
    win.clear:SetPoint("BOTTOMRIGHT", -PAD - 4, 16)
    win.done = K.Glyph(win, "icon-check", 15, "dim")
    win.done:SetPoint("RIGHT", win.clear, "LEFT", -5, 0)
    function win:countdown()
        local left = RC.ends and RC.ends - GetTime() or 0
        if left <= 0 or self.waiting == 0 then
            self.time:Hide()
            self.clock:Hide()
            self.seconds:Hide()
            self:SetScript("OnUpdate", nil)
            return
        end
        local seconds = math.ceil(left)
        if seconds ~= self.last then
            self.last = seconds
            self.seconds:SetText(("%d:%02d"):format(math.floor(seconds / 60), seconds % 60))
        end
        if not self.time:IsShown() then self.seconds:Show() self.clock:Show() self.time:Show() end
        self.time:SetWidth(math.max(1, (self:GetWidth() - PAD * 2) * math.min(left / self.duration, 1)))
    end
    win:SetScript("OnHide", function() if RC.IsOpen then RC.IsOpen = nil RC.Close() end end)
    win:Hide()
    K.paint(refresh)
    K.resnapHooks[#K.resnapHooks + 1] = resize
    local pos = RC.Cfg().pos
    local s = win:GetScale()
    if pos then win:SetPoint(pos[1], UIParent, pos[2], pos[3] / s, pos[4] / s) else win:SetPoint("TOP", 0, -140) end
end

function RC.IsShown() return win ~= nil and win:IsShown() end
function RC.Hovered() return win ~= nil and win:IsShown() and win:IsMouseOver() end
function RC.Show()
    if not win then build() end
    showAll = nil
    if RC.ends and (not win:IsShown() or RC.ends ~= win.deadline) then
        win.deadline = RC.ends
        win.duration = math.max(1, RC.ends - GetTime())
    end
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
