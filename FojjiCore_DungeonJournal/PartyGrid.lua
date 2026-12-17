local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Quests = FDJ.Quests
local Party = FDJ.Party

local PartyGrid = {}
PartyGrid.__index = PartyGrid
FDJ.PartyGrid = PartyGrid

local STATUS = {
    done = { tex = "Interface\\RaidFrame\\ReadyCheck-Ready", size = 16 },
    ready = { tex = "Interface\\GossipFrame\\ActiveQuestIcon", size = 16 },
    active = { tex = "Interface\\RaidFrame\\ReadyCheck-Ready", size = 16, tint = { 0.35, 0.68, 1 } },
    missing = { tex = "Interface\\RaidFrame\\ReadyCheck-NotReady", size = 14, alpha = 0.75 },
    unknown = { glyph = "ui-dot", size = 7, tint = { 0.5, 0.52, 0.56 }, alpha = 0.8 },
}
-- the narrow pocket's own marks: small coloured pips instead of the full-size ready-check icons
local PIPS = {
    done = { glyph = "ui-dot", size = 7, tint = { 0.40, 0.87, 0.47 } },
    ready = { glyph = "ui-dot", size = 7, tint = { 1.00, 0.82, 0.20 } },
    active = { glyph = "ui-dot", size = 7, tint = { 0.40, 0.72, 1.00 } },
    missing = { dash = true, size = 6, tint = { 0.90, 0.35, 0.35 }, alpha = 0.7 },
    unknown = { glyph = "ui-dot", size = 4, tint = { 0.5, 0.52, 0.56 }, alpha = 0.6 },
}
local LEGEND = { "done", "ready", "active", "missing", "unknown" }

local function paintStatus(tex, code, pips)
    local s = (pips and PIPS or STATUS)[code] or (pips and PIPS or STATUS).unknown
    if s.dash then
        tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        tex:SetSize(s.size, 2)
        tex:SetDesaturated(false)
        tex:SetVertexColor(s.tint[1], s.tint[2], s.tint[3])
        tex:SetAlpha(s.alpha or 1)
        return
    end
    tex:SetTexture(s.glyph and FDJ.Glyph(s.glyph) or s.tex)
    tex:SetSize(s.size, s.size)
    tex:SetDesaturated(s.tint ~= nil and s.glyph == nil)
    if s.tint then tex:SetVertexColor(s.tint[1], s.tint[2], s.tint[3]) else tex:SetVertexColor(1, 1, 1) end
    tex:SetAlpha(s.alpha or 1)
end

function PartyGrid.PaintStatus(tex, code, max)
    paintStatus(tex, code)
    local size = (STATUS[code] or STATUS.unknown).size
    if code == "unknown" or not STATUS[code] then tex:SetSize(6, 6) else tex:SetSize(math.min(size, max or size), math.min(size, max or size)) end
end

local CELL = 34
local ROW = 30

function PartyGrid.New(parent, compact)
    local self = setmetatable({}, PartyGrid)
    self.compact = compact
    self.cell = compact and 28 or CELL
    self.rowH = compact and 24 or ROW
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(compact and 22 or 26)
    local sync, report
    if compact then
        -- the narrow pocket: icon buttons instead of words
        sync = Kit.IconButton(bar, "fc:icon-reset", 18, L.SYNC, function() Party.Request() end)
        report = Kit.IconButton(bar, "fc:icon-export", 18, L.REPORT, function()
            if self.dungeon then Party.Report(self.dungeon) end
        end)
    else
        sync = Kit.Button(bar, L.SYNC, nil, 26, function() Party.Request() end)
        report = Kit.Button(bar, L.REPORT, nil, 26, function()
            if self.dungeon then Party.Report(self.dungeon) end
        end)
    end
    report:SetPoint("RIGHT")
    report.tip = L.REPORT_TIP
    sync:SetPoint("RIGHT", report, "LEFT", -6, 0)
    sync.tip = L.SYNC_TIP
    self.note = Kit.Text(bar, compact and 10 or "small", C.muted)
    self.note:SetPoint("LEFT", 2, 0)

    local head = CreateFrame("Frame", nil, frame)
    head:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -6)
    head:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -6)
    head:SetHeight(compact and 22 or 30)
    Kit.Fill(head, C.field, 0.8)
    Kit.Line(head, "BOTTOM", C.borderDim)
    self.head = head
    self.names = {}

    local scroll = Kit.Scroller(frame)
    scroll:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    self.scroll = scroll

    -- the key sits in the top bar, between the addon count and the buttons, right above the marks it explains
    local legend = CreateFrame("Frame", nil, bar)
    legend:SetHeight(18)
    legend:SetShown(not compact) -- the narrow pocket explains the marks in each cell's tooltip
    local first, prev
    for _, code in ipairs(LEGEND) do
        local icon = legend:CreateTexture(nil, "ARTWORK")
        paintStatus(icon, code)
        local s = STATUS[code]
        icon:SetSize(math.min(s.size, 15), math.min(s.size, 15))
        if code == "unknown" then icon:SetSize(7, 7) end
        if prev then icon:SetPoint("LEFT", prev, "RIGHT", 14, 0) else icon:SetPoint("LEFT", 0, 0) first = icon end
        local text = Kit.Text(legend, "small", C.muted)
        text:SetPoint("LEFT", icon, "RIGHT", 5, 0)
        text:SetText(L["PARTY_" .. code:upper()])
        prev = text
    end
    -- sized to its contents once the text has a width, then anchored left of Sync
    local function fit()
        local l, r = first and first:GetLeft(), prev and prev:GetRight()
        if l and r and r > l then legend:SetWidth(r - l + 2) else legend:SetWidth(360) end
    end
    legend:SetWidth(360)
    legend:SetPoint("RIGHT", sync, "LEFT", -18, 0)
    legend:SetScript("OnShow", function() C_Timer.After(0, fit) end)
    if compact then
        self.note:SetPoint("RIGHT", sync, "LEFT", -6, 0)
    else
        self.note:SetPoint("RIGHT", legend, "LEFT", -12, 0)
    end

    self.empty = Kit.Text(scroll, "normal", C.muted, "CENTER")
    self.empty:SetPoint("TOP", 0, -30)

    self.rows = Kit.Pool(function() return self:MakeRow() end)

    local viewKey = "partygrid" .. tostring(self)
    local function refresh()
        if frame:IsVisible() then FDJ.Stagger(viewKey, function() if frame:IsVisible() then self:Refresh() end end) end
    end
    FDJ:On("FDJ_PARTY", refresh)
    FDJ:On("FDJ_QUESTS", refresh)
    FDJ:On("FDJ_OPTION", refresh)
    frame:SetScript("OnShow", function() self:Refresh() end)
    frame:SetScript("OnSizeChanged", function()
        if frame:IsVisible() then FDJ.Debounce("partygrid" .. tostring(self), 0.1, function() self:Refresh() end) end
    end)
    return self
end

function PartyGrid:SetDungeon(d)
    self.dungeon = d
    if self.frame:IsVisible() then self:Refresh() end
end

local function sum(list)
    local f, r = 0, 0
    for _, o in ipairs(list) do f, r = f + o[1], r + o[2] end
    return f, r
end

local function cellEnter(cell)
    if not cell.member then return end
    local lines = { Quests.Title(cell.qid), L["PARTY_" .. cell.code:upper()] }
    local list = cell.progress
    if list then
        local mine = Party.Objectives(cell.qid) or {}
        lines[#lines + 1] = " "
        for i, o in ipairs(list) do
            local name = mine[i] and mine[i][3] and mine[i][3]:gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", ""):gsub("^%d+%s*/%s*%d+%s*", "")
            if not name or name == "" then name = L.PARTY_OBJECTIVE:format(i) end
            local c = o[1] >= o[2] and C.good or C.text
            lines[#lines + 1] = { name, ("%d/%d"):format(o[1], o[2]), c }
        end
    end
    Kit.Tip(cell, cell.member.name, lines)
end

function PartyGrid:MakeRow()
    local row = CreateFrame("Frame", nil, self.scroll.content)
    row:SetHeight(self.rowH)
    row.bg = Kit.Fill(row, C.white, 0)
    Kit.Line(row, "BOTTOM", C.borderDim, 0.6)
    row.title = Kit.Text(row, self.compact and 10 or "small", C.text)
    row.title:SetPoint("LEFT", self.compact and 6 or 10, 0)
    row.cells = {}
    for i = 1, 5 do
        local cell = CreateFrame("Button", nil, row)
        cell:SetSize(self.cell, self.rowH)
        cell.icon = cell:CreateTexture(nil, "ARTWORK")
        cell.icon:SetSize(16, 16)
        cell.icon:SetPoint("CENTER")
        -- the progress count sits at the same visual weight as the 16px status icons next to it
        cell.prog = Kit.Text(cell, self.compact and 9 or 12, C.white, "CENTER")
        cell.prog:SetPoint("CENTER", 0, self.compact and 2 or 3)
        cell.track = cell:CreateTexture(nil, "ARTWORK")
        cell.track:SetHeight(self.compact and 2 or 3)
        cell.track:SetPoint("TOP", cell.prog, "BOTTOM", 0, -3)
        cell.track:SetColorTexture(1, 1, 1, 0.12)
        cell.fill = cell:CreateTexture(nil, "OVERLAY")
        cell.fill:SetHeight(self.compact and 2 or 3)
        cell.fill:SetPoint("LEFT", cell.track, "LEFT")
        cell.fill:SetColorTexture(0.45, 0.78, 1, 1)
        cell:SetScript("OnEnter", cellEnter)
        cell:SetScript("OnLeave", Kit.HideTip)
        row.cells[i] = cell
    end
    return row
end

local function headEnter(self)
    local member = self.member
    if not member then return end
    local c = Party.ClassColor(member.class)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(member.name or "?", c[1], c[2], c[3])
    if member.me then
        GameTooltip:AddLine(L.PARTY_YOU, C.muted[1], C.muted[2], C.muted[3])
    elseif Party.HasAddon(member.name) then
        GameTooltip:AddLine(L.PARTY_HAS_ADDON, C.accent[1], C.accent[2], C.accent[3])
    else
        GameTooltip:AddLine(L.PARTY_NO_ADDON, C.muted[1], C.muted[2], C.muted[3], true)
    end
    GameTooltip:Show()
end

local function firstName(name)
    name = name or "?"
    return name:match("^(%S+)") or name
end

function PartyGrid:Layout(count)
    local width = self.frame:GetWidth()
    if not width or width < 50 then width = self.compact and 300 or 700 end
    local room = width - (self.compact and 100 or 260)
    self.cell = math.max(self.compact and 26 or 30, math.min(self.compact and 40 or 80, math.floor(room / math.max(count, 1))))
    self.head:SetHeight(self.compact and 20 or 26)
end

function PartyGrid:Header(roster)
    for _, h in ipairs(self.names) do h:Hide() end
    local count = math.min(#roster, 5)
    self:Layout(count)
    local cell = self.cell
    local size = self.compact and 9 or (cell < 40 and 11 or 12)
    for i = 1, count do
        local member = roster[i]
        local h = self.names[i]
        if not h then
            h = CreateFrame("Button", nil, self.head)
            h.text = Addon.Localize(h:CreateFontString(nil, "OVERLAY"))
            h.text:SetShadowColor(0, 0, 0, 0.8)
            h.text:SetShadowOffset(1, -1)
            h.text:SetPoint("CENTER")
            h.text:SetJustifyH("CENTER")
            h.text:SetWordWrap(false)
            h:SetScript("OnEnter", headEnter)
            h:SetScript("OnLeave", Kit.HideTip)
            self.names[i] = h
        end
        h.member = member
        local c = Party.ClassColor(member.class)
        local live = member.me or Party.HasAddon(member.name)
        h.text:SetFont(STANDARD_TEXT_FONT, size, "")
        h.text:SetWidth(cell - 2)
        h.text:SetText(firstName(member.name))
        h.text:SetTextColor(c[1], c[2], c[3], live and 1 or 0.75)
        h:SetSize(cell, 20)
        h:ClearAllPoints()
        h:SetPoint("RIGHT", self.head, "RIGHT", -(self.compact and 2 or 6) - (count - i) * cell, 0)
        h:Show()
    end
    return count
end

function PartyGrid:Refresh()
    self.rows:Reset()
    local d = self.dungeon
    if not d then return end
    local roster = Party.Roster()
    local count = self:Header(roster)
    local withAddon = 0
    for _, member in ipairs(roster) do
        if not member.me and Party.HasAddon(member.name) then withAddon = withAddon + 1 end
    end
    if #roster < 2 then
        self.note:SetText(L.PARTY_SOLO)
    else
        self.note:SetText(L.PARTY_NOTE:format(withAddon, #roster - 1))
    end
    -- the same rows as the quest list: chains and repeats of one quest fold together
    local list = Quests.Shown and Quests.Shown(d) or Quests.ForDungeon(d)
    self.empty:SetText(#list == 0 and L.NO_QUESTS or "")
    local y = 0
    for _, qid in ipairs(list) do
        local row = self.rows:Get()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
        row.title:SetPoint("RIGHT", row, "RIGHT", -(self.compact and 4 or 10) - count * self.cell, 0)
        local code = Quests.Status(qid)
        local style = Quests.Style[code] or Quests.Style.unknown
        local q = FDJ.QuestBook[qid]
        local faded = code == "done" or code == "faction"
        local title = FDJ.Paint(faded and "muted" or "white", Quests.Title(qid))
        if code == "low" and q then title = title .. FDJ.Paint("muted", "   " .. L.STATUS_LOW:format(FDJ.Quests.NeedLevel(qid))) end
        row.title:SetText(title)
        for i = 1, 5 do
            local cell = row.cells[i]
            local member = roster[i]
            if member and i <= count then
                local mc = Party.MemberStatus(member, qid)
                cell.member, cell.qid, cell.code = member, qid, mc
                paintStatus(cell.icon, mc, self.compact)
                local list = (mc == "active" or mc == "ready") and Party.Progress(member, qid) or nil
                cell.progress = list
                local f, r = 0, 0
                if list then f, r = sum(list) end
                if mc == "active" and list and r > 0 then
                    cell.icon:Hide()
                    cell.prog:SetText(("%d/%d"):format(f, r))
                    local w = math.min(self.compact and 22 or 40, self.cell - (self.compact and 6 or 10))
                    cell.track:SetWidth(w)
                    cell.fill:SetWidth(math.max(0.01, w * f / r))
                    cell.prog:Show() cell.track:Show() cell.fill:Show()
                else
                    cell.icon:Show()
                    cell.prog:Hide() cell.track:Hide() cell.fill:Hide()
                end
                cell:SetWidth(self.cell)
                cell:ClearAllPoints()
                cell:SetPoint("RIGHT", row, "RIGHT", -(self.compact and 2 or 6) - (count - i) * self.cell, 0)
                cell:Show()
            else
                cell:Hide()
            end
        end
        row.bg:SetColorTexture(1, 1, 1, (#self.rows.used % 2 == 0) and 0.02 or 0)
        y = y + self.rowH
    end
    if not self.compact and #list > 0 and FDJ.QuestList and FDJ.QuestList.Footer then y = FDJ.QuestList.Footer(self, y)
    elseif self.footer then self.footer:Hide() end
    self.scroll:SetContentHeight(y)
end
