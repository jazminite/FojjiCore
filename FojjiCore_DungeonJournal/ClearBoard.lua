local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local Clears = FDJ.Clears

local ClearBoard = {}
ClearBoard.__index = ClearBoard
FDJ.ClearBoard = ClearBoard

local ROW, GAP, HEAD = 34, 4, 26
-- the room beside the group: rank, time and date with their gaps
local FIXED = 8 + 26 + 8 + 58 + 10 + 10 + 12 + 82 + 12
local MEDALS = { { 1.00, 0.82, 0.26 }, { 0.78, 0.80, 0.84 }, { 0.80, 0.52, 0.28 } }

local function clock(t)
    if t >= 3600 then return ("%d:%02d:%02d"):format(math.floor(t / 3600), math.floor(t % 3600 / 60), t % 60) end
    return ("%d:%02d"):format(math.floor(t / 60), t % 60)
end
ClearBoard.Clock = clock

-- the recorder in full class colour, the rest of the group a shade quieter
local function tint(class, strong)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local r, g, b = C.text[1], C.text[2], C.text[3]
    if c then r, g, b = c.r, c.g, c.b end
    if not strong then r, g, b = r * 0.72, g * 0.72, b * 0.72 end
    return { r, g, b }
end

local function groupText(rec)
    local bits = { FDJ.Paint(tint(rec.class, true), rec.name or "?") }
    for _, m in ipairs(rec.party or {}) do bits[#bits + 1] = FDJ.Paint(tint(m.class), m.name) end
    return table.concat(bits, FDJ.Paint("dim", ", "))
end
ClearBoard.GroupText = groupText

-- The group over as many lines as it needs: a name is never split, and a line breaks only between names.
local function groupLines(rec, ruler, width)
    local names = { { rec.name or "?", tint(rec.class, true) } }
    for _, m in ipairs(rec.party or {}) do names[#names + 1] = { m.name or "?", tint(m.class) } end
    local lines, line, used = {}, {}, 0
    for i, n in ipairs(names) do
        local tail = i < #names and "," or ""
        ruler:SetText(n[1] .. tail .. " ")
        local w = ruler:GetStringWidth() or 0
        if #line > 0 and width > 0 and used + w > width then
            lines[#lines + 1] = table.concat(line, " ")
            line, used = {}, 0
        end
        line[#line + 1] = FDJ.Paint(n[2], n[1]) .. (tail ~= "" and FDJ.Paint("dim", tail) or "")
        used = used + w
    end
    if #line > 0 then lines[#lines + 1] = table.concat(line, " ") end
    return table.concat(lines, "\n"), #lines
end
ClearBoard.GroupLines = groupLines

function ClearBoard.New(parent)
    local self = setmetatable({}, ClearBoard)
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame
    local scroll = Kit.Scroller(frame)
    scroll:SetAllPoints()
    self.scroll = scroll
    self.ruler = Kit.Text(scroll.content, "small", C.text)
    self.ruler:Hide()
    self.empty = Kit.Text(scroll, "normal", C.muted, "CENTER")
    self.empty:SetPoint("TOP", 0, -30)
    self.empty:SetText(L.CLEARS_EMPTY)
    self.rows = Kit.Pool(function() return self:MakeRow() end)
    self.heads = Kit.Pool(function()
        local head = CreateFrame("Frame", nil, scroll.content)
        head:SetHeight(HEAD)
        head.text = Kit.Section(head, "")
        head.text:SetPoint("BOTTOMLEFT", 2, 7)
        return head
    end)
    local function refresh()
        if frame:IsVisible() then self:Refresh() end
    end
    -- a guild catching up sends many times in a row: one repaint covers them
    FDJ:On("FDJ_CLEARS", function() if frame:IsVisible() then FDJ.Debounce("clearboard-times", 0.3, refresh) end end)
    FDJ:On("GUILD_ROSTER_UPDATE", function() if frame:IsVisible() then FDJ.Debounce("clearboard", 1, refresh) end end)
    -- the names flow to the width, so a new width lays them out again
    frame:SetScript("OnSizeChanged", function() if frame:IsVisible() then FDJ.Debounce("clearboard-size", 0.05, refresh) end end)
    return self
end

function ClearBoard:MakeRow()
    local row = CreateFrame("Frame", nil, self.scroll.content)
    row:SetHeight(ROW)
    Kit.Fill(row, C.panel, 0.55, "BACKGROUND", 0)
    row.wash = Kit.Fill(row, C.accent, 0, "BACKGROUND", 1)
    row.stripe = row:CreateTexture(nil, "ARTWORK")
    row.stripe:SetPoint("TOPLEFT")
    row.stripe:SetPoint("BOTTOMLEFT")
    row.stripe:SetWidth(2)
    row.rank = Kit.Text(row, "small", C.muted, "CENTER")
    row.rank:SetPoint("LEFT", 8, 0)
    row.rank:SetWidth(26)
    row.time = Kit.Text(row, "small", C.white)
    row.time:SetPoint("LEFT", row.rank, "RIGHT", 8, 0)
    row.time:SetWidth(58)
    row.date = Kit.Text(row, 11, C.muted, "RIGHT")
    row.date:SetPoint("RIGHT", -12, 0)
    row.date:SetWidth(82)
    row.tag = Kit.Text(row, 11, C.dim, "RIGHT")
    row.tag:SetPoint("RIGHT", row.date, "LEFT", -12, 0)
    row.group = Kit.Text(row, "small", C.text)
    row.group:SetPoint("LEFT", row.time, "RIGHT", 10, 0)
    row.group:SetPoint("RIGHT", row.tag, "LEFT", -10, 0)
    row.group:SetWordWrap(true)
    row.group:SetSpacing(3)
    return row
end

function ClearBoard:SetDungeon(d)
    self.dungeon = d
    self.scroll:To(0)
    self:Refresh()
end

function ClearBoard:Refresh()
    self.rows:Reset()
    self.heads:Reset()
    local content = self.scroll.content
    local routes = Clears.RoutesFor(self.dungeon)
    local y, shown = 0, 0
    for _, route in ipairs(routes) do
        local list = Clears.Rows(route.key)
        if #list > 0 and #routes > 1 then
            local head = self.heads:Get()
            head:SetPoint("TOPLEFT", 0, -y)
            head:SetPoint("RIGHT", content, "RIGHT", 0, 0)
            head.text:SetText(route.name)
            y = y + HEAD
        end
        local need = Clears.Required(route.key)
        for rank, entry in ipairs(list) do
            local rec = entry.rec
            local row = self.rows:Get()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("RIGHT", content, "RIGHT", 0, 0)
            local medal = MEDALS[rank]
            if medal then
                row.stripe:SetColorTexture(medal[1], medal[2], medal[3], 1)
            else
                row.stripe:SetColorTexture(Kit.RGB(C.borderDim))
            end
            Kit.Paint(row.wash, C.accent, entry.me and 0.12 or 0)
            row.rank:SetText(tostring(rank))
            row.rank:SetTone(medal or C.muted)
            row.time:SetText(clock(rec.t))
            row.tag:SetText(rec.full and "" or L.CLEARS_BOSSES:format(rec.n or 0, math.max(need, rec.n or 0)))
            local tagW = rec.full and 1 or 78
            row.tag:SetWidth(tagW)
            row.date:SetText(date("%d %b %Y", rec.at))
            local room = (content:GetWidth() or 0) - FIXED - tagW
            local text, lines = groupLines(rec, self.ruler, room)
            row.group:SetText(text)
            local h = lines > 1 and math.ceil(row.group:GetStringHeight() or 0) + 18 or ROW
            row:SetHeight(math.max(ROW, h))
            y = y + math.max(ROW, h) + GAP
            shown = shown + 1
        end
    end
    self.empty:SetShown(shown == 0)
    self.scroll:SetContentHeight(y)
end
