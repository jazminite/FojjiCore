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
    done = { line = "fc:icon-check", size = 14, tint = C.good },
    ready = { tex = "Interface\\GossipFrame\\ActiveQuestIcon", size = 16 },
    active = { line = "fc:icon-check", size = 14, tint = { 0.35, 0.68, 1 } },
    missing = { line = "ui-close", size = 13, tint = C.bad, alpha = 0.75 },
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
    if s.line then
        Kit.Crisp(tex, s.line, s.size)
        tex:SetDesaturated(false)
        tex:SetVertexColor(s.tint[1], s.tint[2], s.tint[3])
        tex:SetAlpha(s.alpha or 1)
        return
    end
    Kit.Crisp(tex, false)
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
    local style = STATUS[code] or STATUS.unknown
    local size = style.size
    if style.line then Kit.Crisp(tex, style.line, math.min(size, max or size)) return end
    if code == "unknown" or not STATUS[code] then tex:SetSize(6, 6) else tex:SetSize(math.min(size, max or size), math.min(size, max or size)) end
end

local CELL = 34
local ROW = 30

local function labels()
    local lines = {}
    for _, code in ipairs(LEGEND) do
        local s = STATUS[code]
        local icon
        if s.line then
            icon = Addon.UIKit.Inline(s.line:sub(1,3) == "fc:" and s.line:sub(4) or s.line, 14, unpack(s.tint))
        else
            local size = code == "ready" and 14 or 7
            icon = ("|T%s:%d:%d|t"):format(s.tex or FDJ.Glyph(s.glyph), size, size)
            if s.tint then icon = FDJ.Paint(s.tint, icon) end
        end
        lines[#lines+1] = {L["PARTY_" .. code:upper()], icon}
    end
    return lines
end

function PartyGrid.New(parent, compact)
    local self = setmetatable({}, PartyGrid)
    self.compact = compact
    self.cell = compact and 28 or CELL
    self.rowH = compact and 24 or ROW
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local head = CreateFrame("Frame", nil, frame)
    self.head = head
    head:SetPoint("TOPLEFT", 0, compact and -28 or 0)
    head:SetPoint("TOPRIGHT", -10, compact and -28 or 0)
    head:SetHeight(compact and 20 or 40)
    Kit.Fill(head, C.field, 0.8)
    Kit.Line(head, "BOTTOM", C.borderDim)
    local bar = CreateFrame("Frame", nil, compact and frame or head)
    if compact then
        bar:SetPoint("TOPLEFT")
        bar:SetPoint("TOPRIGHT")
        bar:SetHeight(22)
    else
        bar:SetPoint("TOPLEFT", 10, 0)
        bar:SetPoint("BOTTOMLEFT", 10, 0)
    end
    self.bar = bar
    self.names = {}
    local function send()
        if self.dungeon then Party.Report(self.dungeon) end
    end
    local report = compact and Kit.IconButton(bar, "fc:icon-export", 18, L.REPORT, send)
        or Kit.Button(bar, L.REPORT, nil, 26, send, "flat", "fc:icon-export")
    report:SetPoint("RIGHT")
    report:RegisterForClicks("LeftButtonUp")
    report.tip, report.tipBody = L.REPORT, L.REPORT_TIP
    local sync = Kit.IconButton(bar, "fc:icon-reset", compact and 18 or 26, L.SYNC, function() Party.Request() end)
    sync:SetPoint("RIGHT", report, "LEFT", -3, 0)
    self.report, self.sync = report, sync
    local pager = CreateFrame("Frame", nil, bar)
    pager:SetSize(compact and 80 or 92, compact and 20 or 26)
    pager:SetPoint("RIGHT", sync, "LEFT", -6, 0)
    pager.text = Kit.Text(pager, compact and 10 or "tiny", C.muted, "CENTER")
    pager.text:SetPoint("CENTER")
    local function arrow(left)
        local b = Kit.IconButton(pager, left and "fc:icon-chevron-left" or "fc:icon-chevron-right",
            compact and 18 or 22, left and "Previous" or "Next", function()
                self.page = self.page + (left and -1 or 1)
                self:Refresh()
            end)
        b:SetPoint(left and "LEFT" or "RIGHT")
        return b
    end
    pager.prev, pager.next = arrow(true), arrow(false)
    self.pager, self.page = pager, 1
    self.note = Kit.Text(bar, compact and 10 or "small", C.text)
    self.note:SetPoint("LEFT", 0, 0)
    self.note:SetText(L.TAB_QUESTS)
    if not compact then
        local info = Kit.IconButton(bar, "fc:icon-info", 24, L.STATUS)
        info.tipBody = labels()
        info:SetPoint("LEFT", self.note, "RIGHT", 3, 0)
        self.info = info
    end

    local scroll = Kit.Scroller(frame)
    scroll:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    self.scroll = scroll

    self.empty = Kit.Text(frame, "normal", C.muted, "CENTER")
    self.empty:SetPoint("TOP", scroll, "TOP", 0, compact and -30 or -40)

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
    if self.dungeon ~= d then self.page = 1 self.scroll:To(0) end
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
    GameTooltip:SetText(Addon.TrText(member.name or "?"), c[1], c[2], c[3])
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
    local width = self.head:GetWidth()
    if not width or width < 50 then width = self.compact and 290 or 690 end
    if self.compact then
        self.cell = math.max(26, math.min(40, math.floor((width - 90) / math.max(count, 1))))
        return
    end
    local controls = self.report:GetWidth() + self.sync:GetWidth() + 3 + (self.pager:IsShown() and 98 or 0)
    local wanted = math.max(252, Addon.UIKit.OwnWidth(self.note) + controls + 60)
    self.cell = math.max(38, math.min(162, math.floor((width - math.max(wanted, width * 0.34)) / math.max(count, 1))))
    self.bar:SetWidth(math.max(1, width - count * self.cell - 24))
end

function PartyGrid:Header(roster)
    for _, h in ipairs(self.names) do h:Hide() end
    local pages = math.max(1, math.ceil((#roster - 1) / 4))
    self.page = math.max(1, math.min(pages, self.page))
    self.pager:SetShown(pages > 1)
    if pages > 1 then
        self.pager.text:SetText(self.page .. " / " .. pages)
        self.pager.prev:SetEnabled(self.page > 1)
        self.pager.next:SetEnabled(self.page < pages)
    end
    local count = math.min(#roster - 4 * (self.page - 1), 5)
    self.columns = math.min(#roster, 5)
    self:Layout(self.columns)
    local cell = self.cell
    local height = self.compact and 20 or 40
    for i = 1, count do
        local member = roster[i == 1 and 1 or i + (self.page - 1) * 4]
        local h = self.names[i]
        if not h then
            h = CreateFrame("Button", nil, self.head)
            h.text = Kit.Text(h, self.compact and 9 or "small", C.text, "CENTER")
            h.text:SetPoint("CENTER")
            h.text:SetWordWrap(not self.compact)
            h.text:SetNonSpaceWrap(not self.compact)
            h:SetScript("OnEnter", headEnter)
            h:SetScript("OnLeave", Kit.HideTip)
            self.names[i] = h
        end
        h.member = member
        local c = Party.ClassColor(member.class)
        local live = member.me or Party.HasAddon(member.name)
        h.text:SetWidth(cell - (self.compact and 2 or 10))
        h.text:SetText(self.compact and firstName(member.name) or ((member.name or "?"):gsub("%-.*$", "")))
        h.text:SetTone(c)
        h.text:SetAlpha(live and 1 or 0.85)
        if not self.compact then height = math.max(height, math.ceil(h.text:GetStringHeight()) + 14) end
        h:SetSize(cell, height)
        h:ClearAllPoints()
        h:SetPoint("RIGHT", self.head, "RIGHT", -(self.compact and 2 or 6) - (self.columns - i) * cell, 0)
        h:Show()
    end
    self.head:SetHeight(height)
    for i = 1, count do self.names[i]:SetHeight(height) end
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
    local alone = #roster < 2
    if not self.compact then
        self.bar:SetShown(not alone)
        self.head:SetShown(not alone)
        if alone then
            if self.footer then self.footer:Hide() end
            if self.backdrop then self.backdrop:Hide() end
            self.empty:SetPoint("TOP", self.frame, "TOP", 0, -40)
            self.empty:SetText(L.PARTY_SOLO)
            self.scroll:SetContentHeight(1)
            return
        end
        self.empty:SetPoint("TOP", self.scroll, "TOP", 0, -40)
    end
    self.sync.tipBody = alone and L.SYNC_TIP or { L.SYNC_TIP, L.PARTY_NOTE:format(withAddon, #roster - 1) }
    if self.compact then
        self.note:SetPoint("RIGHT", self.pager:IsShown() and self.pager or self.sync, "LEFT", -5, 0)
        self.note:SetText(alone and L.PARTY_SOLO or L.TAB_QUESTS)
    end
    -- the same rows as the quest list: chains and repeats of one quest fold together
    local list = Quests.Shown and Quests.Shown(d) or Quests.ForDungeon(d)
    self.empty:SetText(#list == 0 and L.NO_QUESTS or "")
    local y = 0
    for _, qid in ipairs(list) do
        local row = self.rows:Get()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
        row.title:SetPoint("RIGHT", row, "RIGHT", -(self.compact and 4 or 10) - self.columns * self.cell, 0)
        local code = Quests.Status(qid)
        local style = Quests.Style[code] or Quests.Style.unknown
        local q = FDJ.QuestBook[qid]
        local faded = code == "done" or code == "faction"
        local title = FDJ.Paint(faded and "muted" or "white", Quests.Title(qid))
        if code == "low" and q then title = title .. FDJ.Paint("muted", "   " .. L.STATUS_LOW:format(FDJ.Quests.NeedLevel(qid))) end
        row.title:SetText(title)
        for i = 1, 5 do
            local cell = row.cells[i]
            local member = i <= count and self.names[i].member
            if member then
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
                cell:SetPoint("RIGHT", row, "RIGHT", -(self.compact and 2 or 6) - (self.columns - i) * self.cell, 0)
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
