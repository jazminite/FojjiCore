local _, Addon = ...
-- An entry is a table. Whichever part of the addon wrote it, these all mean the same thing:
--   a heading:        header = true or title = true (with text), or head = "the heading"
--   what it does:     onClick or fn; keepOpen or keep leaves the menu up afterwards
--   selection:        checked, on or selected, with a dim dot for an inactive toggle
--   on the right:     tag or right (a short note), onRemove or onDelete (a cross), onFavorite
--   and:              disabled, color, tip, action
local Menu = {}
Addon.OptionsMenu = Menu
Addon.Menu = Menu

local FONT = Addon.LocalFont("Interface\\AddOns\\FojjiCore\\font\\Expressway.ttf")
local DISC = "Interface\\AddOns\\FojjiCore\\textures\\UI\\ui-disc"
local ROW_H, DEFAULT_ROWS = 27, 10
local ICON_SIZE, ICON_SPACE = 16, 24
local TYPE, INSET, PAD, RAIL, CHECK = 12, 9, 5, 9, 20

local function Color(name, alpha)
    local r, g, b = 0.6, 0.6, 0.6
    if Addon.GetColor then r, g, b = Addon.GetColor(name) end
    return r, g, b, alpha or 1
end

local function SetFont(fontString, size)
    if Addon.UIKit then
        Addon.UIKit.Type(fontString, size, Addon.UIKit.Style.shadow)
    elseif fontString:SetFont(Addon.UIFont or FONT, size, "") == false then
        fontString:SetFont(STANDARD_TEXT_FONT, size, "")
    end
end

local function isHead(e) return e.header or e.title or e.head ~= nil end
local function textOf(e)
    if type(e.head) == "string" then return e.head end
    return e.text or ""
end
local function clickOf(e) return e.onClick or e.fn end
local function removeOf(e) return e.onRemove or e.onDelete end
local function noteOf(e) return e.tag or e.right end
local function iconSpace(e, m) return (e.menuIcon or e.glyph or e.indent) and m.iconSpace or 0 end
local function sideOf(e)
    return e.onMore and "icon-chevron-right" or e.onFavorite and "gui-star" or removeOf(e) and "close-cross" or nil
end
local function lit(e) return (e.checked or e.on or e.selected) and true or false end
local function dotted(e) return e.mark ~= false and lit(e) or e.toggle and true or false end

local popup, catcher, track, thumb, measure, wrapMeasure
local edges = {}
local rows = {}
local current

local function Render() end

function Menu.IsOpen(owner) return current ~= nil and (owner == nil or current.owner == owner) end

function Menu.Close()
    if popup and popup:IsShown() then popup:Hide() end
    if catcher then catcher:Hide() end
    current = nil
end

local function Scroll(delta)
    if not current then return end
    local limit = math.max(0, #current.entries - current.maxRows)
    local offset = math.max(0, math.min(limit, current.offset - delta))
    if offset == current.offset then return end
    current.offset = offset
    Render()
end

local function clearTip(button)
    if button.tipped and GameTooltip then GameTooltip:Hide() end
    button.tipped = nil
end

local function shade(t, direction, r, g, b, a, z)
    t:SetTexture(Addon.UIKit.WHITE)
    if t.SetGradient and CreateColor then
        t:SetGradient(direction, CreateColor(r, g, b, a), CreateColor(r, g, b, z))
    elseif t.SetGradientAlpha then
        t:SetGradientAlpha(direction, r, g, b, a, r, g, b, z)
    else
        t:SetVertexColor(r, g, b, (a + z) / 2)
    end
end

local function hoverRow(self)
    local entry = self.entry
    self.hover:Hide()
    clearTip(self)
    if not entry or isHead(entry) then return end
    if not entry.disabled and (clickOf(entry) or sideOf(entry)) then
        if current and current.compact and not (Addon.Native and Addon.Skin) then
            local r, g, b = Color("accent")
            if not self.wash then
                self.wash = self:CreateTexture(nil, "BACKGROUND", nil, 2)
                self.wash:SetAllPoints()
            end
            shade(self.wash, "HORIZONTAL", r, g, b, lit(entry) and 0.08 or 0.21, 0.035)
            self.wash:Show()
            self.rail:SetColorTexture(r, g, b, 1)
            self.rail:Show()
            if self.glyph then self.glyph:SetColorName("accent", 1) end
        else
            self.hover:SetColorTexture(1, 1, 1, lit(entry) and 0.06 or 0.085)
            self.hover:Show()
        end
    end
    if entry.tip and GameTooltip then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Addon.TrText(Addon.Tr and Addon.Tr(textOf(entry)) or textOf(entry)), 1, 1, 1, true)
        GameTooltip:AddLine(Addon.TrText(Addon.Tr and Addon.Tr(entry.tip) or entry.tip), 0.75, 0.78, 0.82, true)
        GameTooltip:Show()
        self.tipped = true
    end
end

local function GetRow(index)
    local row = rows[index]
    if row then return row end
    row = CreateFrame("Button", nil, popup)
    row:SetHeight(ROW_H)
    row.band = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    row.band:SetAllPoints()
    row.hover = row:CreateTexture(nil, "BACKGROUND", nil, 2)
    row.hover:SetAllPoints()
    row.hover:Hide()
    row.div = row:CreateTexture(nil, "BORDER")
    Addon.UIKit.PixelLine(row.div)
    row.rail = row:CreateTexture(nil, "ARTWORK")
    row.rail:SetPoint("TOPLEFT")
    row.rail:SetPoint("BOTTOMLEFT")
    Addon.UIKit.PixelLine(row.rail, true, 2)
    row.label = Addon.Localize(row:CreateFontString(nil, "OVERLAY"))
    SetFont(row.label, TYPE)
    row.label:SetJustifyH("LEFT")
    row.label:SetWordWrap(true)
    if row.label.SetNonSpaceWrap then row.label:SetNonSpaceWrap(true) end
    row.tag = Addon.Localize(row:CreateFontString(nil, "OVERLAY"))
    SetFont(row.tag, TYPE - 1)
    row.tag:SetJustifyH("RIGHT")
    row.tag:SetWordWrap(true)
    if row.tag.SetNonSpaceWrap then row.tag:SetNonSpaceWrap(true) end
    row.dot = row:CreateTexture(nil, "ARTWORK")
    row.dot:SetTexture(DISC, nil, nil, "TRILINEAR")
    row.dot:SetSize(6, 6)
    row.check = Addon.UIKit.Glyph(row, "icon-check", 14, "accent")
    row.check:Hide()
    row.remove = CreateFrame("Button", nil, row)
    row.remove:SetSize(ROW_H, ROW_H)
    row.remove:SetPoint("RIGHT")
    row.remove:SetFrameLevel(row:GetFrameLevel() + 3)
    row.remove.icon = Addon.UIKit.Glyph(row.remove, "close-cross", Addon.UIKit.Style.icon.small, "dim", 1, "OVERLAY")
    row.remove.icon:SetPoint("CENTER")
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    row:SetScript("OnEnter", function(self)
        self.hot = true
        hoverRow(self)
    end)
    row:SetScript("OnLeave", function(self)
        self.hot = nil
        self.hover:Hide()
        if self.wash and self.wash:IsShown() then
            self.wash:Hide()
            if not (self.entry and lit(self.entry)) then
                self.rail:Hide()
                if self.glyph then self.glyph:SetColorName("dim", 1) end
            end
        end
        clearTip(self)
    end)
    row:SetScript("OnClick", function(self)
        local entry = self.entry
        if not entry or entry.disabled or isHead(entry) then return end
        local click = clickOf(entry)
        if not click then return end
        -- some callers' functions take no entry and would misread one
        local arg = not (current and current.bare) and entry or nil
        if entry.keepOpen or entry.keep then
            click(arg)
            Menu.Refresh()
        else
            Menu.Close()
            click(arg)
        end
    end)
    row.remove:EnableMouseWheel(true)
    row.remove:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    row.remove:SetScript("OnEnter", function(self)
        local entry = row.entry
        if not entry or entry.disabled then return end
        self.icon:SetColorName((entry.onMore or entry.onFavorite) and "accent" or "warning")
        if entry and entry.deleteTip and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(Addon.TrText(Addon.Tr and Addon.Tr(entry.deleteTip) or entry.deleteTip), 1, 1, 1)
            GameTooltip:Show()
            self.tipped = true
        end
    end)
    row.remove:SetScript("OnLeave", function(self)
        self.icon:SetColorName(row.entry and row.entry.favorite and "accent" or "dim", row.entry and row.entry.disabled and 0.45 or 1)
        clearTip(self)
    end)
    row.remove:SetScript("OnClick", function()
        local entry = row.entry
        if not entry or entry.disabled or isHead(entry) then return end
        if entry.onMore then
            entry.onMore(entry)
            Menu.Refresh()
        elseif entry.onFavorite then
            entry.favorite = not entry.favorite
            entry.onFavorite(entry.favorite)
            Render()
        elseif entry.onRemove then
            entry.onRemove(entry)
            Menu.Refresh()
        elseif entry.onDelete then
            Menu.Close()
            entry.onDelete()
        end
    end)
    rows[index] = row
    return row
end

local function paintLabel(row, entry, head, active, r, g, b)
    local custom = entry.color
    if head then
        if Addon.Native and Addon.Skin then row.label:SetTextColor(1, 0.82, 0)
        else row.label:SetTextColor(0.26 + r * 0.74, 0.26 + g * 0.74, 0.26 + b * 0.74) end
    elseif entry.disabled then
        row.label:SetTextColor(0.50, 0.51, 0.54)
    elseif type(custom) == "table" then
        row.label:SetTextColor(custom[1] or 1, custom[2] or 1, custom[3] or 1)
    elseif current.quiet and not (active or entry.action) then
        row.label:SetTextColor(0.64, 0.66, 0.70)
    elseif active then
        row.label:SetTextColor(1, 1, 1)
    else
        row.label:SetTextColor(Color("text"))
    end
end

function Render()
    if not current or not popup then return end
    local m = current
    local K = Addon.UIKit
    local entries = m.entries
    local count = #entries
    local visible = math.min(count, m.maxRows)
    m.offset = math.max(0, math.min(m.offset, math.max(0, count - visible)))
    local scrolling = count > visible
    local unit, pad = m.unit, m.pad
    local inner = m.width - pad * 2 - (scrolling and m.gutter or 0)
    local classic = Addon.Native and Addon.Skin
    local tr, tg, tb = Color("accent")
    if m.tone then tr, tg, tb = m.tone[1], m.tone[2], m.tone[3] end
    local r, g, b = Color("content")
    if popup.tint and (classic or not m.compact) then popup.tint:Hide() end
    if classic then popup.bg:SetColorTexture(r, g, b, 0.6)
    elseif m.compact then
        popup.bg:SetColorTexture(0.045 + tr * 0.04, 0.045 + tg * 0.04, 0.065 + tb * 0.04, 0.98)
        if not popup.tint then
            popup.tint = popup:CreateTexture(nil, "BACKGROUND", nil, 1)
            popup.tint:SetAllPoints()
        end
        shade(popup.tint, "VERTICAL", tr, tg, tb, m.up and 0.09 or 0, m.up and 0 or 0.09)
        popup.tint:Show()
    else popup.bg:SetColorTexture(r * 0.42 + 0.055, g * 0.42 + 0.055, b * 0.42 + 0.063, 1) end
    for i, edge in ipairs(edges) do
        edge:SetShown(not classic)
        if i == (m.up and 2 or 1) then edge:SetColorTexture(tr, tg, tb, 0.95)
        else edge:SetColorTexture(0.26 + tr * 0.10, 0.26 + tg * 0.10, 0.28 + tb * 0.10, 1) end
    end

    local y = pad
    for index = 1, visible do
        local at = m.offset + index
        local entry = entries[at]
        local row = GetRow(index)
        local head = isHead(entry)
        local active = not head and lit(entry) and not entry.disabled
        local h = m.heights[at]
        if row.entry ~= entry then clearTip(row.remove) end
        row.entry = entry
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", popup, "TOPLEFT", pad, -y)
        row:SetSize(inner, h)
        row.hover:Hide()
        if row.wash then row.wash:Hide() end
        y = y + h

        local size = head and m.heading or m.type
        if row.fontSize ~= size or row.unit ~= unit then
            row.fontSize, row.unit = size, unit
            SetFont(row.label, size)
        end
        if row.tagSize ~= m.type or row.tagUnit ~= unit then
            row.tagSize, row.tagUnit = m.type, unit
            SetFont(row.tag, m.type - 1)
        end
        row.label:SetText(textOf(entry))
        paintLabel(row, entry, head, active, tr, tg, tb)
        row.band:SetShown(active or head and classic)
        row.rail:SetShown(active and not classic)
        row.div:Hide()
        if head then
            row.band:SetColorTexture(tr, tg, tb, classic and 0.10 or 0.075)
            local start = m.inset + m.names[at] + (m.compact and 7 or 11)
            if not classic and inner - start - m.inset >= 20 then
                row.div:ClearAllPoints()
                row.div:SetPoint("LEFT", row, "LEFT", K.Round(start, unit), 0)
                row.div:SetPoint("RIGHT", row, "RIGHT", -m.inset, 0)
                row.div:SetColorTexture(tr, tg, tb, 0.26)
                row.div:Show()
            end
        elseif active then
            row.band:SetColorTexture(tr, tg, tb, 0.17)
            row.rail:SetColorTexture(tr, tg, tb, 1)
        end

        local side = not head and sideOf(entry) or nil
        row.remove:SetShown(side ~= nil)
        if side then
            row.remove:SetSize(m.rowH, h)
            local arrow = m.compact and 12 or K.Style.icon.small
            row.remove.icon:SetSize(arrow, arrow)
            if row.side ~= side then
                row.side = side
                row.remove.icon:SetTexture(K.TEX .. side)
            end
            row.remove.icon:SetColorName(entry.favorite and "accent" or "dim", entry.disabled and 0.45 or 1)
        end

        row.dot:Hide()
        row.check:Hide()
        if not head and dotted(entry) then
            local mark = lit(entry) and row.check or row.dot
            mark:ClearAllPoints()
            mark:SetPoint("CENTER", row, "RIGHT", -(m.tail + 7), 0)
            local side = K.Round(lit(entry) and 14 or 5, unit)
            mark:SetSize(side, side)
            if active then mark:SetVertexColor(tr, tg, tb, 1)
            else mark:SetVertexColor(0.58, 0.60, 0.64, entry.disabled and 0.40 or 0.62) end
            mark:Show()
        end

        local inset = m.inset
        if entry.menuIcon and not head then
            if not row.menuIcon then
                row.menuIcon = row:CreateTexture(nil, "ARTWORK")
                K.Crop(row.menuIcon)
            end
            row.menuIcon:ClearAllPoints()
            row.menuIcon:SetPoint("LEFT", inset, 0)
            local side = K.Round(m.icon, unit)
            row.menuIcon:SetSize(side, side)
            row.menuIcon:SetTexture(entry.menuIcon)
            row.menuIcon:Show()
            inset = inset + m.iconSpace
        elseif row.menuIcon then row.menuIcon:Hide() end
        if entry.glyph and not entry.menuIcon and not head then
            if not row.glyph then
                row.glyph = K.Glyph(row, entry.glyph, K.Style.icon.normal, "dim")
                row.glyphName = entry.glyph
            elseif row.glyphName ~= entry.glyph then
                row.glyphName = entry.glyph
                row.glyph:SetTexture(K.TEX .. entry.glyph)
            end
            row.glyph:ClearAllPoints()
            row.glyph:SetPoint("LEFT", inset - 1, 0)
            row.glyph:SetSize(m.icon, m.icon)
            row.glyph:SetColorName(active and "accent" or "dim", entry.disabled and 0.45 or 1)
            row.glyph:Show()
            inset = inset + m.iconSpace
        else
            if row.glyph then row.glyph:Hide() end
            if entry.indent and not entry.menuIcon and not head then inset = inset + m.iconSpace end
        end
        row.label:SetWordWrap(not m.singleLine)
        row.tag:SetWordWrap(not m.singleLine)
        local stacked = m.stacked[at]
        local note = not head and noteOf(entry)
        local tail = head and m.inset or m.endX
        row.label:ClearAllPoints()
        row.tag:ClearAllPoints()
        if note then
            row.tag:SetText(note)
            row.tag:SetTextColor(Color(active and "text" or "dim", entry.disabled and 0.58 or 1))
            row.tag:SetJustifyH(stacked and "LEFT" or "RIGHT")
            if stacked then
                row.tag:SetPoint("BOTTOMLEFT", inset, 5)
                row.tag:SetWidth(math.max(1, inner - inset - tail))
            else
                row.tag:SetPoint("RIGHT", -tail, 0)
                row.tag:SetWidth(m.notes[at])
                tail = tail + m.notes[at] + 12
            end
            row.tag:Show()
        else
            row.tag:SetText("")
            row.tag:Hide()
        end
        if stacked then row.label:SetPoint("TOPLEFT", inset, -5)
        else row.label:SetPoint("LEFT", inset, 0) end
        row.label:SetWidth(math.max(1, inner - inset - tail))
        row:Show()
        if row.hot then hoverRow(row) end
    end
    for index = visible + 1, #rows do
        local row = rows[index]
        clearTip(row)
        clearTip(row.remove)
        row:Hide()
        row.entry, row.hot = nil, nil
    end
    popup:SetSize(m.width, y + pad)
    track:SetShown(scrolling)
    thumb:SetShown(scrolling)
    popup.grab:SetShown(scrolling)
    if scrolling then
        local span = y - pad
        local size = math.min(span, K.Round(math.max(14, span * visible / count), unit))
        local fraction = m.offset / math.max(1, count - visible)
        track:ClearAllPoints()
        track:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -pad, -pad)
        track:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -pad, pad)
        popup.grab:ClearAllPoints()
        popup.grab:SetPoint("TOPRIGHT", popup, "TOPRIGHT", 0, -pad)
        popup.grab:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", 0, pad)
        popup.grab:SetWidth(pad + m.gutter)
        thumb:SetHeight(size)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", track, "TOPRIGHT", 0, -K.Round((span - size) * fraction, unit))
        thumb:SetColorTexture(tr, tg, tb, 0.75)
        track:SetColorTexture(1, 1, 1, 0.09)
    end
end

local function Build()
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN_DIALOG")
    catcher:SetFrameLevel(900)
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", function() Menu.Close() end)
    catcher:Hide()

    popup = CreateFrame("Frame", "FojjiCoreSRMenu", UIParent)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(910)
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    popup:EnableMouseWheel(true)
    popup:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    if Addon.Native and Addon.Skin then Addon.Skin.Panel(popup) end
    popup.bg = popup:CreateTexture(nil, "BACKGROUND")
    popup.bg:SetAllPoints()
    for _, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = popup:CreateTexture(nil, "OVERLAY")
        edge:SetPoint(spec[1]); edge:SetPoint(spec[2])
        edges[#edges + 1] = edge
    end
    Addon.UIKit.Edges(unpack(edges))
    track = popup:CreateTexture(nil, "ARTWORK")
    Addon.UIKit.PixelLine(track, true, 3)
    thumb = popup:CreateTexture(nil, "OVERLAY")
    Addon.UIKit.PixelLine(thumb, true, 3)
    local grab = CreateFrame("Frame", nil, popup)
    grab:SetFrameLevel(popup:GetFrameLevel() + 20)
    grab:EnableMouse(true)
    grab:EnableMouseWheel(true)
    grab:SetScript("OnMouseWheel", function(_, delta) Scroll(delta) end)
    local function follow(self)
        if not current then return end
        local count, visible = #current.entries, math.min(#current.entries, current.maxRows)
        if count <= visible then return end
        local top, h = self:GetTop(), self:GetHeight()
        if not (top and h and h > 0) then return end
        local _, y = GetCursorPosition()
        y = y / (self:GetEffectiveScale() or 1)
        local size = math.max(14, h * visible / count)
        local f = (top - y - size / 2) / math.max(1, h - size)
        local off = math.floor(math.max(0, math.min(1, f)) * (count - visible) + 0.5)
        if off ~= current.offset then current.offset = off Render() end
    end
    local function stop(self) self:SetScript("OnUpdate", nil) end
    grab:SetScript("OnMouseDown", function(self) follow(self) self:SetScript("OnUpdate", follow) end)
    grab:SetScript("OnMouseUp", stop)
    grab:SetScript("OnHide", stop)
    popup.grab = grab
    popup:SetScript("OnHide", function()
        if catcher then catcher:Hide() end
        local owner = current and current.owner
        for _, row in ipairs(rows) do
            row.entry, row.hot = nil, nil
            if (row.tipped or row.remove.tipped) and GameTooltip then GameTooltip:Hide() end
            row.tipped, row.remove.tipped = nil, nil
        end
        current = nil
        if owner and owner.SetMenuOpen then owner:SetMenuOpen(false) end
    end)
    popup:SetScript("OnUpdate", function()
        if current and current.owner and current.owner.IsVisible and not current.owner:IsVisible() then Menu.Close() end
    end)
    popup:Hide()
    Addon.EscapeCloses("FojjiCoreSRMenu")
    measure = popup:CreateFontString(nil, "OVERLAY")
    measure:SetWordWrap(false)
    measure:Hide()
    wrapMeasure = popup:CreateFontString(nil, "OVERLAY")
    wrapMeasure:SetWordWrap(true)
    if wrapMeasure.SetNonSpaceWrap then wrapMeasure:SetNonSpaceWrap(true) end
    wrapMeasure:Hide()
end

-- entries left out of a list (nil) are skipped
local function Resolve(entriesOrFn)
    local list = type(entriesOrFn) == "function" and entriesOrFn() or entriesOrFn
    if type(list) ~= "table" then return {} end
    local top, count = 0, 0
    for k, entry in pairs(list) do
        if type(entry) == "table" and type(k) == "number" and k > 0 and k == math.floor(k) then
            count = count + 1
            if k > top then top = k end
        end
    end
    if top == count and #list == count then return list end
    local keys = {}
    for k, entry in pairs(list) do
        if type(entry) == "table" and type(k) == "number" and k > 0 and k == math.floor(k) then keys[#keys + 1] = k end
    end
    table.sort(keys)
    for i, k in ipairs(keys) do keys[i] = list[k] end
    return keys
end

local function widthOf(text, size)
    if measure.fcMeasureSize ~= size then
        measure.fcMeasureSize = size
        SetFont(measure, size)
    end
    measure:SetText(Addon.TrText and Addon.TrText(text) or text)
    return math.ceil(measure:GetStringWidth() or 0)
end

local function multiline(text)
    return type(text) == "string" and text:find("\n", 1, true)
end

local function wrappedHeight(text, size, width)
    SetFont(wrapMeasure, size)
    wrapMeasure:SetWidth(math.max(1, width))
    wrapMeasure:SetText(Addon.TrText and Addon.TrText(text) or text)
    return math.max(size + 3, math.ceil(wrapMeasure:GetStringHeight() or 0))
end

-- Recompute on refresh as well as on open. A favourite or filter may change
-- the available actions, longest name or number of rows.
local function layout(m, opening)
    local K = Addon.UIKit
    local owner, list, unit = m.owner, m.entries, m.unit
    local screenScale = UIParent:GetEffectiveScale() or 1
    local scale = popup:GetEffectiveScale() or 1
    local screen = (UIParent:GetHeight() or 768) * screenScale / scale
    local limit = math.floor((UIParent:GetWidth() or 1024) * screenScale / scale) - 16
    local gap = K.Round(3, unit)
    local pad = m.pad
    local top = owner.GetTop and owner:GetTop()
    local bottom = owner.GetBottom and owner:GetBottom()
    local above = top and (screen - top - gap - 6) or 0
    local below = bottom and (bottom - gap - 6) or screen
    local room = math.max(m.rowH, math.min(screen * 0.8, math.max(above, below)) - 2 * pad)
    local dots, actions, widest, header, checked = false, false, 0, 0, nil
    measure.fcMeasureSize = nil
    for i, e in ipairs(list) do
        local head = isHead(e)
        local name = widthOf(textOf(e), head and m.heading or m.type) + 2
        m.names[i], m.notes[i] = name, nil
        if head then
            header = math.max(header, name)
        else
            if dotted(e) then dots = true end
            if not checked and lit(e) then checked = i end
            if sideOf(e) then actions = true end
            local note = noteOf(e)
            if note then m.notes[i] = widthOf(note, m.type - 1) + 3 end
            local icon = iconSpace(e, m)
            widest = math.max(widest, icon + name + (note and (m.notes[i] + 12) or 0))
        end
    end
    -- The same right edge for counts, ticks and secondary actions on every row.
    m.tail = actions and (m.rowH + 2) or m.inset
    m.endX = m.tail + (dots and CHECK or 0)
    local ownerW = owner.GetWidth and owner:GetWidth() or 0
    local minimum = math.max(owner.SetMenuOpen and 80 or 128, m.compact and 0 or ownerW, m.minWidth)
    local natural = math.max(header + 2 * m.inset, widest + m.inset + m.endX) + 2 * pad
    local scrolling = #list > m.requested or #list * m.rowH > room
    -- Labels wider than a normal panel wrap instead of spanning the screen.
    local width = math.max(minimum, math.min(m.compact and 252 or 460, natural + (scrolling and m.gutter or 0)))
    local left = owner.GetLeft and owner:GetLeft()
    if m.compact then width = math.ceil(width / unit - 0.0001) * unit end
    m.width = K.Round(math.min(limit, width), unit)
    if left and width == ownerW and ownerW <= limit then
        m.width = K.Round(left + ownerW, unit) - K.Round(left, unit)
    end
    local inner = m.width - 2 * pad - (scrolling and m.gutter or 0)
    local available = inner - m.inset - m.endX
    local total, start, maximum = 0, 1, m.requested
    for i, e in ipairs(list) do
        local head = isHead(e)
        local textRoom = head and (inner - 2 * m.inset) or available - iconSpace(e, m)
        local h = head and not scrolling and m.headH or m.rowH
        local note = m.notes[i]
        local stack = not m.singleLine and note and (note + 12 + m.names[i] > textRoom or multiline(noteOf(e)))
        m.stacked[i] = stack
        if stack then
            h = wrappedHeight(textOf(e), m.type, textRoom)
                + wrappedHeight(noteOf(e), m.type - 1, textRoom) + 13
        elseif not m.singleLine and (m.names[i] > textRoom or multiline(textOf(e))) then
            h = math.max(h, wrappedHeight(textOf(e), head and m.heading or m.type, textRoom) + 10)
        end
        h = math.ceil(h / unit - 0.0001) * unit
        m.heights[i] = h
        -- Largest number of entries that will fit even at the tallest scroll position.
        total = total + h
        while total > room and start < i do
            maximum = math.min(maximum, i - start)
            total = total - m.heights[start]
            start = start + 1
        end
    end
    if maximum < #list and not scrolling then
        -- Wrapped rows caused the scrollbar. Allow its width without squeezing names.
        m.width = math.min(K.Round(limit, unit), m.width + m.gutter)
    end
    m.maxRows = math.max(1, maximum)
    if opening and checked then m.offset = math.max(0, checked - math.floor(m.maxRows / 2)) end
    m.offset = math.max(0, math.min(m.offset, #list - m.maxRows))
    -- Anchor once to the side that fits the tallest page, even when long
    -- descriptions are further down the list.
    local height, pageH = 0, 0
    for i = 1, #list do
        pageH = pageH + m.heights[i]
        if i > m.maxRows then pageH = pageH - m.heights[i - m.maxRows] end
        height = math.max(height, pageH)
    end
    height = height + 2 * pad
    m.up = (m.openUp and (above >= height or above >= below)) or (below < height and above > below)
    popup:ClearAllPoints()
    Render()
    local x = 0
    if left then
        local startX = left
        if left + m.width > limit + 8 then startX = math.max(8, left + ownerW - m.width) end
        x = K.Round(startX, unit) - left
    end
    if m.up then
        popup:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", x, gap + (top and K.Round(top, unit) - top or 0))
    else
        popup:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", x, -gap + (bottom and K.Round(bottom, unit) - bottom or 0))
    end
end

function Menu.Refresh()
    if not current then return end
    current.entries = Resolve(current.source)
    if #current.entries == 0 then Menu.Close(); return end
    layout(current)
end

-- menuIcon reserves an icon column. singleLine keeps short tags beside the label.
-- opts: width (the least it may be), maxRows, openUp, tone ({ r, g, b } for its headings and dots),
-- quiet (rows that aren't on or actions are greyed, as in the cog menus), bare (clicks are
-- called with no entry)
function Menu.Open(owner, entries, opts)
    if not popup then Build() end
    if current and current.owner == owner then Menu.Close(); return end
    Menu.Close()
    opts = opts or {}
    local list = Resolve(entries)
    if #list == 0 then return end
    local ownerScale = owner.GetEffectiveScale and owner:GetEffectiveScale() or 1
    local screenScale = UIParent:GetEffectiveScale() or 1
    -- the owner's own label sets the size: the same, within sensible limits
    local size = TYPE
    for _, key in ipairs({ "label", "text", "Text" }) do
        local fs = owner[key]
        if type(fs) == "table" and fs.GetFont then
            local _, px = fs:GetFont()
            if type(px) == "number" and px > 0 then size = math.max(10, math.min(12, px)) break end
        end
    end
    popup:SetScale(ownerScale / screenScale)
    local K = Addon.UIKit
    local unit = K.PixelUnit(popup)
    local compact = opts.compact
    if compact then size = math.min(size, 11) end
    current = {
        compact = compact, inset = compact and 6 or INSET,
        icon = compact and 13 or ICON_SIZE, iconSpace = compact and 19 or ICON_SPACE,
        owner = owner, source = entries, entries = list, offset = 0, tone = opts.tone, quiet = opts.quiet, bare = opts.bare,
        singleLine = opts.singleLine,
        minWidth = opts.width or 0, requested = math.max(4, math.floor(opts.maxRows or DEFAULT_ROWS)), openUp = opts.openUp,
        type = size, heading = Addon.Native and Addon.Skin and math.max(K.Style.type.section, size + 1) or (compact and 10 or size), unit = unit,
        pad = K.Round(Addon.Native and 7 or compact and 4 or PAD, unit), gutter = K.Round(RAIL, unit),
        rowH = K.Round(compact and 21 or ROW_H, unit), headH = K.Round(compact and 18 or 30, unit),
        names = {}, notes = {}, heights = {}, stacked = {},
    }
    -- a menu opened from a window that already sits on the top layers goes above it
    local onTop = false
    local w = owner
    while w and w.GetFrameStrata do
        local strata = w:GetFrameStrata()
        if strata == "FULLSCREEN_DIALOG" or strata == "TOOLTIP" then onTop = true break end
        w = w.GetParent and w:GetParent()
    end
    local strata = onTop and "TOOLTIP" or "FULLSCREEN_DIALOG"
    catcher:SetFrameStrata(strata)
    catcher:SetFrameLevel(900)
    popup:SetFrameStrata(strata)
    popup:SetFrameLevel(910)
    layout(current, true)
    if owner.SetMenuOpen then owner:SetMenuOpen(true) end
    catcher:Show()
    popup:Show()
end

-- the closed dropdown: the same button the settings pages use
function Menu.Button(UI, parent, width, height)
    local K = Addon.UIKit
    if K and K.Dropdown then
        local button = K.Dropdown(parent, width or 200)
        button:SetHeight(height or K.Style.height.field)
        button.text = button.label
        function button:SetLabel(text) self.label:SetText(text or "") end
        return button
    end
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width or 200, height or 24)
    UI.Panel(button)
    button.hover = UI.Texture(button, "ARTWORK", "accent", 0.08)
    button.hover:SetAllPoints()
    button.hover:Hide()
    button.text = UI.Text(button, "", 11, "text")
    button.text:SetPoint("LEFT", 8, 0)
    button.text:SetPoint("RIGHT", -20, 0)
    button.text:SetJustifyH("LEFT")
    button.text:SetWordWrap(false)
    button.arrow = UI.Text(button, "v", 10, "dim")
    button.arrow:SetPoint("RIGHT", -8, 1)
    button:SetScript("OnEnter", function(self) self.hover:Show() end)
    button:SetScript("OnLeave", function(self) self.hover:Hide() end)
    function button:SetLabel(text) self.text:SetText(text or "") end
    return button
end
