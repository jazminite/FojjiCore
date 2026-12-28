local Addon = FojjiCoreNS
if not Addon then return end
local SR = FojjiCore.Speedrun
local SharedMedia = LibStub("LibSharedMedia-3.0")

local UI = {}
Addon.SRUI = UI

local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local BASE_FONT = "Interface\\AddOns\\FojjiCore\\font\\Expressway.ttf"
local WIDE = Addon.WideFont
local K = Addon.UIKit

UI.ACCENTS = {
    blue = { 0.40, 0.70, 1.00 }, red = { 1.00, 0.30, 0.26 }, jade = { 0.20, 0.88, 0.66 },
    violet = { 0.70, 0.48, 1.00 }, gold = { 1.00, 0.82, 0.26 }, white = { 0.90, 0.92, 0.96 },
}
UI.PALETTES = {
    classic = {
        good = { 0.30, 0.91, 0.69 }, bad = { 1.00, 0.46, 0.42 },
        clockGood = { 0.40, 0.93, 0.55 }, clockBad = { 1.00, 0.64, 0.27 },
    },
    cool = { good = { 0.40, 0.75, 1.00 }, bad = { 1.00, 0.62, 0.20 } },
    mono = { good = { 0.95, 0.95, 0.98 }, bad = { 0.58, 0.60, 0.65 } },
}
local C = {
    bg = { 0.071, 0.075, 0.082 }, header = { 0.090, 0.094, 0.104 }, white = { 1, 1, 1 },
    tab = { 0.80, 0.82, 0.85 }, hover = { 0.21, 0.222, 0.245 },
    edge = { 0.240, 0.248, 0.264 }, borderDim = { 0.183, 0.188, 0.199 },
    text = { 0.965, 0.97, 1.00 }, dim = { 0.65, 0.69, 0.77 }, gold = { 1.00, 0.82, 0.26 },
}

function UI.Accent(db)
    db = db or SR:GetStore()
    local preset = UI.ACCENTS[db.accent]
    if preset then return preset[1], preset[2], preset[3] end
    if Addon.GetAccent then return Addon.GetAccent() end
    return 0.40, 0.70, 1.00
end

function UI.EngagedColor(db)
    db = db or SR:GetStore()
    local preset = UI.ACCENTS[db.engagedColor]
    if preset then return preset[1], preset[2], preset[3] end
    return UI.Accent(db)
end
local function Palette(db)
    return UI.PALETTES[db.colors] or UI.PALETTES.classic
end

local function FontPath(name)
    if WIDE then return STANDARD_TEXT_FONT end
    return (name and SharedMedia:Fetch("font", name, true)) or BASE_FONT
end

-- Use the pocket Journal colours even when the Journal is not installed.
local function ThemeColour(dst, key)
    if not Addon.GetColor then return end
    local r, g, b, alpha = Addon.GetColor(key)
    if r and g and b then dst[1], dst[2], dst[3], dst.a = r, g, b, alpha end
end

local function SetFont(fontString, path, size, flags)
    K.Type(fontString, size, K.Style.screenShadow, path, flags or "")
end

local Tip = {}

local function Tex(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
local function BuildTip()
    local t = CreateFrame("Frame", "FojjiSpeedrunTooltip", UIParent)
    t:SetFrameStrata("TOOLTIP")
    t:SetClampedToScreen(true)
    t.bg = Tex(t, "BACKGROUND", C.header[1], C.header[2], C.header[3], 0.97)
    t.bg:SetAllPoints()
    t.edges = {}
    for _, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = Tex(t, "BORDER", 1, 1, 1, 0.5)
        edge:SetPoint(spec[1]); edge:SetPoint(spec[2])
        t.edges[#t.edges + 1] = edge
    end
    Addon.UIKit.Edges(unpack(t.edges))
    t.title = Addon.Localize(t:CreateFontString(nil, "OVERLAY"))
    t.title:SetPoint("TOPLEFT", 10, -8)
    t.lines = {}
    t:Hide()
    Tip.frame = t
end
local function TipLine(index)
    local t = Tip.frame
    local line = t.lines[index]
    if line then return line end
    line = { left = Addon.Localize(t:CreateFontString(nil, "OVERLAY")), right = Addon.Localize(t:CreateFontString(nil, "OVERLAY")) }
    line.left:SetPoint("TOPLEFT", 10, -(24 + (index - 1) * 15))
    line.right:SetPoint("TOPRIGHT", -10, -(24 + (index - 1) * 15))
    t.lines[index] = line
    return line
end

function Tip.Show(owner, title, entries, anchor)
    if not Tip.frame then BuildTip() end
    local t = Tip.frame
    local db = SR:GetStore()
    local path = FontPath(db.font)
    local ar, ag, ab = UI.Accent(db)
    for _, edge in ipairs(t.edges) do edge:SetColorTexture(ar, ag, ab, 0.6) end
    SetFont(t.title, path, 12, "OUTLINE")
    t.title:SetTextColor(ar, ag, ab)
    t.title:SetText(title or "")
    local width = math.max(120, (t.title:GetStringWidth() or 100) + 20)
    local count = entries and #entries or 0
    for index = 1, count do
        local entry = entries[index]
        local line = TipLine(index)
        if type(entry) == "table" then
            SetFont(line.left, path, 11, ""); SetFont(line.right, path, 11, "")
            line.left:ClearAllPoints()
            line.left:SetPoint("TOPLEFT", 10, -(24 + (index - 1) * 15))
            line.left:SetText(entry[1] or "")
            line.left:SetTextColor(0.6, 0.64, 0.7)
            line.right:SetText(entry[2] or "")
            local c = { entry[3] or 0.9, entry[4] or 0.92, entry[5] or 0.96 }
            line.right:SetTextColor(c[1], c[2], c[3])
            width = math.max(width, (line.left:GetStringWidth() or 0) + (line.right:GetStringWidth() or 0) + 40)
        else
            SetFont(line.left, path, 11, ""); SetFont(line.right, path, 11, "")
            line.left:ClearAllPoints()
            line.left:SetPoint("TOPLEFT", 10, -(24 + (index - 1) * 15))
            line.left:SetText(tostring(entry))
            line.left:SetTextColor(0.85, 0.87, 0.92)
            line.right:SetText("")
            width = math.max(width, (line.left:GetStringWidth() or 0) + 20)
        end
        line.left:Show(); line.right:Show()
    end
    for index = count + 1, #t.lines do t.lines[index].left:Hide(); t.lines[index].right:Hide() end
    t:SetSize(width, 24 + count * 15 + 8)
    t:ClearAllPoints()
    t:SetPoint(anchor or "BOTTOM", owner, "TOP", 0, 6)
    t:Show()
end
function Tip.Hide() if Tip.frame then Tip.frame:Hide() end end

local frame, rows = nil, {}
local confirmReset
local function ClearReset()
    if confirmReset then confirmReset:Cancel(); confirmReset = nil end
end
local scrollOffset = 0
local engagedRow, appliedScale, appliedGrow

local function PaintButton(b)
    local hot = b.hot
    local c = b.rest or C.tab
    if hot then
        if b.close then
            b.bg:SetColorTexture(0.95, 0.40, 0.40, 0.22)
            b.icon:SetVertexColor(1, 1, 1)
        else
            b.bg:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], C.hover.a or 1)
            b.icon:SetVertexColor(UI.Accent())
        end
    else
        b.icon:SetVertexColor(c[1], c[2], c[3], c.a or 1)
    end
    b.bg:SetShown(hot == true)
end

local function GlyphButton(parent, glyph, size, iconSize)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 20, size or 20)
    b.close = glyph == "close-cross"
    b.bg = Tex(b, "BACKGROUND", 1, 1, 1, 0)
    if b.close then
        b.bg:SetPoint("TOPLEFT", 3, -3)
        b.bg:SetPoint("BOTTOMRIGHT", -3, 3)
    else
        b.bg:SetAllPoints()
    end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    K.Crispen(b.icon)
    b.icon:SetSize(iconSize or 12, iconSize or 12)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture(TEX .. glyph, nil, nil, "TRILINEAR")
    PaintButton(b)
    b:SetScript("OnEnter", function(self)
        self.hot = true
        PaintButton(self)
        if self.tipText then Tip.Show(self, self.tipText, nil, "BOTTOM") end
    end)
    b:SetScript("OnLeave", function(self)
        self.hot = nil
        PaintButton(self)
        Tip.Hide()
    end)
    b:HookScript("OnHide", function(self)
        if self.hot then self.hot = nil; PaintButton(self); Tip.Hide() end
    end)
    return b
end

local DEF_RIGHT, DEF_TOP = 0.03, 0.48

local function SavePosition()
    local db = SR:GetStore()
    local left = frame:GetLeft()
    local edge = db.growUp and frame:GetBottom() or frame:GetTop()
    if not left or not edge then return end
    local ps, fs = UIParent:GetEffectiveScale() or 1, frame:GetEffectiveScale() or 1
    db.pos = { x = left * fs / ps, y = edge * fs / ps, anchor = db.growUp and "BOTTOMLEFT" or "TOPLEFT" }
end

local function ApplyPosition()
    local db = SR:GetStore()
    local ps, fs = UIParent:GetEffectiveScale() or 1, frame:GetEffectiveScale() or 1
    frame:ClearAllPoints()
    local pos = db.pos
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        local anchor = db.growUp and "BOTTOMLEFT" or "TOPLEFT"
        frame:SetPoint(anchor, UIParent, "BOTTOMLEFT", pos.x * ps / fs, pos.y * ps / fs)
    else
        local w, h = UIParent:GetWidth() or 1000, UIParent:GetHeight() or 700
        local k = ps / fs
        if db.growUp then
            frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -w * DEF_RIGHT * k, h * (1 - DEF_TOP) * k - 40)
        else
            frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -w * DEF_RIGHT * k, -h * DEF_TOP * k)
        end
    end
end
function UI.Spot()
    local db = SR:GetStore()
    local ps = UIParent:GetEffectiveScale() or 1
    if frame and frame:IsShown() and frame:GetLeft() and frame:GetTop() then
        local k = (frame:GetEffectiveScale() or 1) / ps
        return frame:GetLeft() * k, frame:GetTop() * k, frame:GetWidth() * k, frame
    end
    local sc = db.scale or 1
    local w = (db.width or 240) * sc
    local pos = db.pos
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        local top = pos.y
        if db.growUp then top = top + ((frame and frame:GetHeight()) or 40) * sc end
        return pos.x, top, w
    end
    local W, H = UIParent:GetWidth() or 1000, UIParent:GetHeight() or 700
    return W - W * DEF_RIGHT - w, H - H * DEF_TOP, w
end

function UI.SetSpot(left, top)
    local db = SR:GetStore()
    if db.locked then return end
    local y = top
    if db.growUp then y = top - ((frame and frame:GetHeight()) or 40) * (db.scale or 1) end
    db.pos = { x = left, y = y, anchor = db.growUp and "BOTTOMLEFT" or "TOPLEFT" }
    if frame and frame:IsShown() then ApplyPosition() end
end

function UI.DragStart()
    if frame and frame:IsShown() and not SR:GetStore().locked then frame:StartMoving(); return true end
end
function UI.DragStop()
    if not frame then return end
    frame:StopMovingOrSizing(); SavePosition(); ApplyPosition()
end

function UI.ResetPosition()
    if not frame then return end
    SR:GetStore().pos = nil
    ApplyPosition()
end

local function PaceColour(delta, pal, clock)
    if not delta or math.floor(math.abs(delta) * 10 + 0.500001) == 0 then return clock and C.text or C.dim end
    if delta < 0 then return clock and pal.clockGood or pal.good end
    return clock and pal.clockBad or pal.bad
end

local function ShowTooltip(row)
    local info = row.info
    if not info then return end
    local entries = {}
    if info.killed then
        entries[#entries + 1] = { "Killed", SR.FormatTime(info.time, 1) }
        if info.pull then entries[#entries + 1] = { "Pulled", SR.FormatTime(info.pull, 1) } end
        if info.fight then entries[#entries + 1] = { "Fight length", SR.FormatTime(info.fight, 1) } end
        if info.delta then
            local pal = Palette(SR:GetStore())
            local c = PaceColour(info.delta, pal)
            entries[#entries + 1] = { "Time gained / lost", SR.FormatDelta(info.delta, 1), c[1], c[2], c[3] }
        end
    elseif info.engaged then
        entries[#entries + 1] = Addon.Tr("Pull %d, %s in"):format(info.attempt or 1, SR.FormatTime(SR.engaged and GetTime() - SR.engaged.startTime or info.fightTime, 0))
    else
        entries[#entries + 1] = info.prior and "Killed before this run" or "Not killed yet"
    end
    if info.attempts and info.attempts > 0 then entries[#entries + 1] = { "Pulls", tostring(info.attempts) } end
    if info.refTime then entries[#entries + 1] = { "Comparison kill", SR.FormatTime(info.refTime, 1), 0.7, 0.72, 0.76 } end
    if info.refPull then entries[#entries + 1] = { "Comparison pull", SR.FormatTime(info.refPull, 1), 0.7, 0.72, 0.76 } end
    Tip.Show(row, info.name, entries, "RIGHT")
end

local function Wheel(delta)
    if SR:GetStore().collapsed then return end
    scrollOffset = scrollOffset - delta
    UI.Update()
end

local function Set(fs, color, text)
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetText(text)
end

local function Width(fs)
    return math.ceil((fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()) or 0)
end

local function Label(parent, side)
    local fs = Addon.Localize(parent:CreateFontString(nil, "OVERLAY"))
    fs:SetJustifyH(side or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

local function Place(region, point, parent, x, y)
    region:ClearAllPoints()
    region:SetPoint(point, parent, point, x, y)
end

local function Rule(parent, edge)
    local t = Tex(parent, "BORDER", 0.82, 0.86, 1, 0.075)
    t:SetPoint(edge .. "LEFT")
    t:SetPoint(edge .. "RIGHT")
    return K.PixelLine(t)
end

local function GetRow(index)
    local row = rows[index]
    if row then return row end
    row = CreateFrame("Frame", nil, frame.body)
    row:EnableMouse(true)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", function(_, delta) Wheel(delta) end)
    row:SetScript("OnEnter", ShowTooltip)
    row:SetScript("OnLeave", function() Tip.Hide() end)
    row.bg = Tex(row, "BACKGROUND", 1, 1, 1)
    row.bg:SetAllPoints()
    row.line = Rule(row, "BOTTOM")
    row.stripe = Tex(row, "ARTWORK", 1, 1, 1)
    row.stripe:SetPoint("TOPLEFT"); row.stripe:SetPoint("BOTTOMLEFT")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.rim = Tex(row, "BORDER", 0, 0, 0, 1)
    row.name = Label(row)
    row.name:SetWordWrap(true)
    if row.name.SetNonSpaceWrap then row.name:SetNonSpaceWrap(true) end
    row.att, row.time, row.delta = Label(row), Label(row, "RIGHT"), Label(row, "RIGHT")
    row.source = Label(row, "RIGHT")
    row.tick = K.Glyph(row, "icon-check", 12, "text")
    rows[index] = row
    return row
end

local preparing
function UI.Prepare(count)
    if preparing or not frame or type(count) ~= "number" or InCombatLockdown() then return end
    local db = SR:GetStore()
    if db.maxRows > 0 then count = math.min(count, db.maxRows) end
    if db.collapsed then count = 1 end
    if #rows >= count then return end
    preparing = C_Timer.NewTicker(0.05, function(self)
        if #rows >= count or InCombatLockdown() then
            self:Cancel()
            preparing = nil
        else
            GetRow(#rows + 1):Hide()
        end
    end)
end

local function Portrait(row, info, size, pad, active)
    row.rim:SetShown(size > 0)
    row.icon:SetShown(size > 0)
    if size == 0 then return end
    local u = K.PixelUnit(row)
    row.rim:SetSize(size + 2 * u, size + 2 * u)
    Place(row.rim, "LEFT", row, pad, 0)
    row.icon:SetSize(size, size)
    Place(row.icon, "LEFT", row, pad + u, 0)
    local face = Addon.SRData.FaceFor(info.id, info.name)
    -- Keep portraits on their pooled rows across clock and settings updates.
    if row.face ~= face or row.look ~= info.icon then
        row.face, row.look = face, info.icon
        if face and SetPortraitTextureFromCreatureDisplayID and pcall(SetPortraitTextureFromCreatureDisplayID, row.icon, face) then
            row.icon:SetTexCoord(0.15, 0.85, 0.15, 0.85)
        else
            row.icon:SetTexture(info.icon)
            K.Crop(row.icon)
        end
    end
    row.icon:SetDesaturated(info.killed or info.prior)
    row.icon:SetAlpha((info.killed or info.prior) and 0.48 or active and 1 or 0.82)
    row.rim:SetAlpha((info.killed or info.prior) and 0.5 or 1)
end

local RARE = "|cff85b8f5"
local sources = { custom = "Target", best = "Best", pinned = "Pinned", import = "Imported", sample = "Preview", demo = "Demo pace" }
local function PrepareRow(row, info, db, path, pal, current, ink, source)
    local active = info.engaged and (frame.isSample or SR.state == "running")
    local focus = db.collapsed
    row.info = info
    local size = db.textSize
    SetFont(row.name, path, size + ((focus or active) and 1 or 0))
    SetFont(row.att, path, math.max(8, size - 1))
    local target = not active and not info.killed and not info.prior and db.deltas and (info.refTime or info.refPull) ~= nil
    SetFont(row.time, path, target and math.max(8, size - 1) or size + ((focus or active) and 2 or 0))
    row.tick:SetShown(info.killed)
    if info.killed then
        row.tick:SetSize(size, size)
        row.tick:SetVertexColor(pal.good[1], pal.good[2], pal.good[3])
    end
    row.source:SetShown(target)
    if target then
        SetFont(row.source, path, math.max(8, size - 2))
        Set(row.source, C.dim, info.refTime and source or "Pull")
        row.source:SetAlpha(0.8)
    end
    SetFont(row.delta, path, focus and math.max(8, size - 1) or size)
    local colour = PaceColour(info.delta, pal)
    local tint = db.rowStyle == "tint" and info.killed and db.deltas and info.delta ~= nil
    local highlight = active and db.colorEngaged
    -- Let the frame show through. Only combat and split highlights add colour.
    local overlay = highlight and current or tint and colour
    local strength = highlight and 0.17 or 0.055
    if overlay then row.bg:SetColorTexture(overlay[1], overlay[2], overlay[3], strength * db.bgAlpha) end
    row.bg:SetShown(overlay and db.rowStyle ~= "minimal" or false)
    row.line:SetColorTexture(C.borderDim[1], C.borderDim[2], C.borderDim[3], 0.35 * db.bgAlpha)
    row.stripe:SetShown(highlight and db.rowStyle ~= "minimal")
    row.stripe:SetColorTexture(current[1], current[2], current[3], 1)
    K.PixelLine(row.stripe, true, 2)
    K.PixelLine(row.line)
    row.line:SetShown(db.rowStyle ~= "minimal" and not active and not focus)
    local muted = (info.killed or info.prior) and not focus
    Set(row.name, muted and C.dim or C.text, info.name)
    row.name:SetAlpha(muted and 0.83 or (active or focus) and 1 or 0.89)
    row.delta:SetAlpha(muted and 0.85 or 1)
    local note, clock, diff = "", "", ""
    if active then
        engagedRow = row
        if db.attempts and (focus or (info.attempt or 1) > 1) then
            note = Addon.Tr("Pull %d"):format(info.attempt or 1)
        end
        -- Reserve the fight clock in the selected font so digits never shift the name.
        row.time:SetText(info.fightTime >= 3600 and "88:88:88" or "88:88")
        row.clockWidth = Width(row.time) + 2
        clock = SR.FormatTime(info.fightTime, 0)
        diff = focus and "Fight" or ""
    else
        if db.attempts and info.attempts > 1 then note = Addon.Tr("%d pulls"):format(info.attempts) end
        if info.prior then
            clock = "Earlier"
        elseif info.killed then
            clock = SR.FormatTime(info.time, db.decimals)
            if db.deltas and info.delta then diff = SR.FormatDelta(info.delta, db.decimals) end
            if focus and diff == "" then diff = Addon.TrAs("Split", "time") end
        elseif target then
            clock = SR.FormatTime(info.refTime or info.refPull, db.decimals)
        end
        if focus and note == "" then note = info.killed and "Last kill" or "Up next" end
    end
    row.short = nil
    if not focus then
        local kind = info.rare and RARE .. Addon.Tr("Rare") .. "|r" or info.optional and not info.killed and Addon.Tr("Optional") or nil
        local pulls = active and (info.attempt or 1) or info.attempts
        if note ~= "" then
            row.short = (kind and kind .. "  " or "") .. "×" .. pulls
            if not active then note = "×" .. pulls end
        end
        if kind then note = note ~= "" and kind .. "  " .. note or kind end
    end
    Set(row.att, highlight and ink or C.dim, note)
    Set(row.time, highlight and not focus and ink or (target or info.prior) and C.dim or C.text, clock)
    row.time:SetAlpha(target and 0.88 or 1)
    Set(row.delta, info.killed and colour or C.dim, diff)
    row.hasNote, row.hasDiff = note ~= "", diff ~= ""
    row.att:SetShown(focus and row.hasNote)
    row.delta:SetShown(row.hasDiff)
end

local function LayoutRow(row, db, top, width, diffSpace, pad, gutter)
    local active, focus = row == engagedRow, db.collapsed
    local info, size = row.info, db.textSize
    local icon = db.icons and (focus and math.max(24, size * 2) or math.max(12, db.rowHeight - 6, size + 2)) or 0
    local u = K.PixelUnit(row)
    icon = K.Round(icon, u)
    Portrait(row, info, icon, pad, active)
    local left = icon > 0 and pad + icon + 7 or pad
    local shift = not focus and info.killed and diffSpace or 0
    local extra = info.killed and size + 3 or row.source:IsShown() and Width(row.source) + 5 or 0
    local right = Width(row.time) + extra + shift
    if active then right = math.max(right, row.clockWidth) end
    if focus and row.hasDiff then right = math.max(right, Width(row.delta)) end
    local space = width - left - pad
    local room = space - (right > 0 and right + 7 or 0)
    local named, beside = 0, false
    if not focus then
        named = Width(row.name)
        if row.hasNote then
            beside = named + 8 + Width(row.att) <= room
            if not beside and row.short then
                row.att:SetText(row.short)
                beside = named + 8 + Width(row.att) <= room
            end
        end
        row.att:SetShown(beside)
    end
    local below = room < math.min(space, math.max(size * 6, focus and row.hasNote and Width(row.att) or 0))
    local stackSource = row.source:IsShown() and right > width - 2 * pad
    if stackSource and Width(row.source) > width - 2 * pad then
        SetFont(row.source, FontPath(db.font), math.max(8, math.floor((size - 2) * (width - 2 * pad) / Width(row.source))))
    end
    local split = stackSource or below and row.hasDiff and (focus or right > width - 2 * pad)
    row.name:SetWidth(math.max(1, below and space or room))
    local nameH = math.max(size + ((focus or active) and 2 or 1), math.ceil(row.name:GetStringHeight() or 0))
    local noteH = focus and row.hasNote and (size + 4) or 0
    local valueH = (size + 5) + ((split or (focus and row.hasDiff)) and size + 2 or 0)
    local contentH = math.max(nameH + noteH, icon + 2)
    local height = math.max(db.rowHeight, focus and 40 or active and math.max(28, db.rowHeight + 6) or 0,
        below and (contentH + valueH + 6) or math.max(contentH, valueH, nameH + noteH + 4))
    Place(row, "TOPLEFT", frame.body, 0, -top)
    row:SetPoint("TOPRIGHT", frame.body, "TOPRIGHT", -gutter, -top)
    row:SetHeight(height)
    local mid = below and (height - valueH - 2) / 2 or height / 2
    local y = math.floor(mid - (nameH + noteH) / 2 + 0.5)
    Place(row.name, "TOPLEFT", row, left, -y)
    if beside then Place(row.att, "TOPLEFT", row, left + named + 8, -y - math.floor((nameH - size + 1) / 2 + 0.5))
    elseif focus and row.hasNote then Place(row.att, "TOPLEFT", row, left, -y - nameH - 2) end
    if below and icon > 0 then
        Place(row.rim, "LEFT", row, pad, height / 2 - mid)
        Place(row.icon, "LEFT", row, pad + u, height / 2 - mid)
    end
    local dy = below and (valueH - height) / 2 + 3 or 0
    local over = split or (focus and row.hasDiff)
    Place(row.time, "RIGHT", row, -pad - (split and 0 or shift), dy - (over and (size + 2) / 2 or 0))
    if info.killed then
        row.tick:ClearAllPoints()
        row.tick:SetPoint("RIGHT", row.time, "LEFT", -3, 0)
    elseif row.source:IsShown() then
        row.source:ClearAllPoints()
        if stackSource then Place(row.source, "RIGHT", row, -pad, dy + (size + 4) / 2)
        else row.source:SetPoint("RIGHT", row.time, "LEFT", -5, 0) end
    end
    Place(row.delta, "RIGHT", row, -pad, dy + (over and (size + 4) / 2 or 0))
    return height
end

-- the live timer ticks 20 times a second but its text only changes once a second (or tenth);
-- skip the font work when nothing visible changed
local function SetLive(fontString, color, text)
    if fontString.liveText == text and fontString.liveColor == color then return end
    fontString.liveText, fontString.liveColor = text, color
    fontString:SetTextColor(color[1], color[2], color[3])
    fontString:SetText(text)
end

local function Stack(element, db, offset, height, inset)
    element:ClearAllPoints()
    if db.growUp then
        element:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset, offset)
        element:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, offset)
    else
        element:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -offset)
        element:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset, -offset)
    end
    element:SetHeight(height)
end

function UI.GetEngagedRow() return engagedRow end

function UI.UpdateLive()
    if not frame or not frame:IsShown() or frame.isSample then return end
    local elapsed = SR:GetElapsed()
    local tick = math.floor(elapsed * (frame.decimals == 1 and 10 or 1) + (frame.decimals == 1 and 0.000001 or 0.0000001))
    if tick ~= frame.clockTick then
        frame.clockTick = tick
        SetLive(frame.timer, frame.clockColour, SR.FormatTime(elapsed, frame.decimals))
        if elapsed >= frame.nextHour then
            frame.nextHour = math.huge
            UI.RequestUpdate()
        end
    end
    local boss = SR.engaged
    if engagedRow and boss and SR.state == "running" and engagedRow.info.id == boss.id then
        local fight = math.floor(GetTime() - boss.startTime)
        if fight ~= frame.fightTick then
            frame.fightTick = fight
            engagedRow.time:SetText(SR.FormatTime(fight, 0))
            if fight >= 3600 and engagedRow.info.fightTime < 3600 then UI.RequestUpdate() end
        end
    end
end

-- several changes in a row (a pull, a split, a roster update) used to each rebuild the whole tracker;
-- now they're gathered and the tracker is redrawn once on the next frame
local updateQueued
function UI.RequestUpdate()
    if updateQueued then return end
    updateQueued = true
    C_Timer.After(0, function()
        updateQueued = nil
        UI.Update()
    end)
end

local function tick(self, dt)
    self.liveElapsed = (self.liveElapsed or 0) + dt
    if self.liveElapsed < 0.05 then return end
    self.liveElapsed = 0
    UI.UpdateLive()
end

-- Zone, roster and setting changes already request a layout. The only timed
-- visibility change is a stopped or finished run reaching its hide delay.
local expiry
local function watchRun(show, db)
    if expiry then expiry:Cancel(); expiry = nil end
    frame:SetScript("OnUpdate", show and SR.state == "running" and tick or nil)
    local run = SR.run
    if show and not SR.preview and run and run.endedAt and db.hideAfterFinish > 0 then
        local remaining = run.endedAt + db.hideAfterFinish - GetTime()
        expiry = C_Timer.NewTimer(math.max(0, remaining) + 0.05, function()
            expiry = nil
            UI.Update()
        end)
    end
end

-- Right insets keep the run actions together, just left of the Journal controls.
local RESET_RIGHT, START_RIGHT = 63, 83
local function LayoutTools(db, state, titleH, idleHint)
    local running = state == "running"
    local finished = state == "finished"
    local active = not frame.isSample
    frame.bStart.actionState = state
    frame.bStart.rest = finished and Palette(db).good or nil
    local icon, hint = "icon-play", "Start run"
    if finished then icon, hint = "icon-check", "Finish run"
    elseif running then icon, hint = "icon-stop", "Stop run"
    elseif state == "stopped" then hint = "Start a new run" end
    frame.bStart.icon:SetTexture(TEX .. icon)
    if idleHint and db.startMode ~= "manual" then hint = hint .. "  ·  " .. idleHint end
    if frame.bStart.tipText ~= hint then
        frame.bStart.tipText = hint
        if db.buttons and active and frame.bStart.hot then Tip.Show(frame.bStart, hint, nil, "BOTTOM") end
    end
    frame.bReset.rest = confirmReset and Palette(db).bad or nil
    for _, b in ipairs(frame.tools) do PaintButton(b) end
    frame.bReset.tipText = confirmReset and "Click again to reset" or "Reset run"
    local done = finished or state == "stopped"
    frame.bClose.tipText = frame.isSample and "Close preview" or (done and "End run and hide" or "Hide")
    frame.bGear.tipText = "Settings"
    frame.bList.icon:SetTexture(TEX .. (db.collapsed and "icon-chevron-down" or "icon-chevron-up"))
    frame.bList.tipText = db.collapsed and "Full route" or "Combat focus"
    -- Same positions and hit areas as the Journal above the timer.
    local top = -math.floor((titleH - 18) / 2)
    Place(frame.bGear, "TOPRIGHT", frame.bar, -3, top)
    Place(frame.bClose, "TOPRIGHT", frame.bar, -23, top)
    Place(frame.bList, "TOPRIGHT", frame.bar, -43, top)
    frame.bClose:SetShown(db.buttons)
    frame.bList:SetShown(db.buttons)
    frame.bGear:SetShown(db.buttons)
    Place(frame.bStart, "TOPRIGHT", frame.bar, -START_RIGHT, top)
    Place(frame.bReset, "TOPRIGHT", frame.bar, -RESET_RIGHT, top)
    -- The preview shows the same layout, but cannot start or reset a run.
    frame.bStart:SetEnabled(active)
    frame.bReset:SetEnabled(active)
    frame.bStart:SetShown(db.buttons)
    frame.bReset:SetShown(db.buttons)
end

local function Shade(t, direction, colour, a, b)
    local r, g, blue = unpack(colour)
    if t.SetGradient and CreateColor then
        t:SetGradient(direction, CreateColor(r, g, blue, a), CreateColor(r, g, blue, b))
    elseif t.SetGradientAlpha then
        t:SetGradientAlpha(direction, r, g, blue, a, r, g, blue, b)
    else
        t:SetColorTexture(r, g, blue, (a + b) / 2)
    end
end

local function Backdrop(db, route, width, height, colour)
    local alpha = db.headerAlpha or 1
    local artW = K.Round(width * 0.72, K.PixelUnit(frame))
    local show = db.instanceArt and alpha > 0 and Addon.SRData.PaintBackdrop(frame.art, route, artW, height)
    frame.art:SetShown(show)
    frame.fade:SetShown(show)
    frame.shade:SetShown(show)
    if not show then return end
    frame.art:SetWidth(artW)
    frame.art:SetAlpha(alpha * 0.34)
    if frame.fadeR ~= colour[1] or frame.fadeG ~= colour[2] or frame.fadeB ~= colour[3] or frame.fadeA ~= alpha then
        frame.fadeR, frame.fadeG, frame.fadeB, frame.fadeA = colour[1], colour[2], colour[3], alpha
        Shade(frame.fade, "HORIZONTAL", colour, alpha, alpha * 0.07)
        Shade(frame.shade, "VERTICAL", colour, alpha * 0.93, alpha * 0.15)
    end
end

local function Progress(snap, width, pad, ar, ag, ab)
    local count = snap.bossCount
    local u = K.PixelUnit(frame)
    local gap = 2 * u
    local single = count > 0 and width / count < gap * 2
    local n = single and 1 or count
    local step = (width + gap) / math.max(n, 1)
    for i = 1, n do
        local t = frame.segments[i]
        if not t then
            t = Tex(frame.bar, "OVERLAY", 1, 1, 1)
            frame.segments[i] = t
        end
        K.PixelLine(t)
        local left = K.Round((i - 1) * step, u)
        local right = i == n and width or K.Round(i * step, u) - gap
        Place(t, "BOTTOMLEFT", frame.bar, pad + left, 0)
        t:SetWidth(math.max(u, single and width * math.min(snap.killed / count, 1) or right - left))
        if i <= snap.killed then t:SetColorTexture(ar, ag, ab, 1)
        else t:SetColorTexture(0.7, 0.73, 0.85, 0.23) end
        t:SetShown(not single or snap.killed > 0)
    end
    for i = n + 1, #frame.segments do frame.segments[i]:Hide() end
end

local starts = { combat = "Starts in combat", instance = "Starts on entry", pull = "Starts on pull", manual = "Manual start" }
local function Pace(db, snap)
    if snap.state == "idle" then
        if not snap.name and db.startMode ~= "manual" then return "Ready", C.dim end
        return starts[db.startMode] or "Ready", C.dim
    end
    if snap.state == "stopped" then return "Stopped", C.dim end
    if snap.partial then return snap.state == "finished" and "Partial clear" or "Partial raid", C.gold end
    local done = snap.state == "finished"
    local delta
    if db.deltas and not snap.differentRoute then
        if done and snap.refFinal then delta = snap.elapsed - snap.refFinal
        elseif not done then delta = snap.lastDelta end
    end
    if done and snap.isPB then return "New best", C.gold, delta end
    if delta then return SR.FormatDelta(delta, db.decimals), PaceColour(delta, Palette(db)), delta end
    if done then return "Finished", C.text end
    if snap.engaged then return "In combat", C.text end
    return "", C.text
end

local function Title(db, snap, path, width, ar, ag, ab)
    local f = frame
    local show = db.statusLine or db.buttons or f.isSample
    f.status:SetShown(show)
    f.sampleTag:SetShown(f.isSample)
    f.glyph:SetShown(show)
    f.headLine:SetShown(show)
    f.barBG:SetShown(show)
    f.titleHover:SetShown(show)
    if not show then return 0 end

    -- The two wings still have separate routes, records and history.
    local name = snap.name
    if Addon.SRData.PhysicalKey(snap.key) == 329 then name = "Stratholme" end
    local head, left = db.headerSize, 33
    local right = db.buttons and (START_RIGHT + f.bStart:GetWidth() + 6) or 7
    local titleW = width - left - right
    SetFont(f.status, path, head)
    Set(f.status, C.white, (db.statusLine or f.isSample) and name or "Speedrun Timer")
    local nameW = Width(f.status)
    local separate = titleW < math.max(74, head * 5) and nameW > titleW
    if separate then left, titleW = 8, width - 16 end
    local extra = 0
    if f.isSample then
        SetFont(f.sampleTag, path, 10)
        Set(f.sampleTag, C.dim, "Preview")
        local labelW = Width(f.sampleTag)
        if nameW + 8 + labelW <= titleW then
            titleW = titleW - labelW - 6
        else
            extra = 13
        end
    end

    f.status:SetWidth(titleW)
    local textH = math.max(head, math.ceil(f.status:GetStringHeight() or 0))
    local h = (separate and 34 + textH or math.max(30, textH + 10)) + extra
    local titleTop = separate and 28 or math.floor((h - textH - extra) / 2)
    Place(f.status, "TOPLEFT", f.bar, left, -titleTop)
    if f.isSample then
        if extra > 0 then Place(f.sampleTag, "TOPLEFT", f.bar, left, -h + 16)
        else Place(f.sampleTag, "TOPLEFT", f.bar, left + nameW + 8, -titleTop - math.floor((textH - 10) / 2)) end
    end
    local toolsH = separate and 30 or h
    Place(f.glyph, "TOPLEFT", f.bar, 6, -math.floor((toolsH - 20) / 2))
    f.glyph:SetVertexColor(ar, ag, ab)
    f.barBG:SetHeight(h)
    if Addon.Native then
        f.headLine:SetColorTexture(C.borderDim[1], C.borderDim[2], C.borderDim[3], C.borderDim.a or 1)
    else
        f.headLine:SetColorTexture(ar, ag, ab, 0.30)
    end
    K.PixelLine(f.headLine)
    return h, toolsH
end

local function ClockWidth(db, elapsed, available)
    local timerPath = FontPath(db.timerFont)
    local size = db.timerSize
    local hours = math.floor(elapsed / 3600)
    frame.nextHour = hours == 0 and 3600 or 3600 * 10 ^ #tostring(hours)
    -- Reserve the entire clock, including tenths, until the next hour digit.
    local sample = (hours > 0 and ("8"):rep(#tostring(hours)) .. ":" or "") .. "88:88" .. (db.decimals > 0 and ".8" or "")
    SetFont(frame.timer, timerPath, size)
    frame.timer:SetText(sample)
    local clockW = Width(frame.timer) + 3
    if clockW > available then
        size = math.max(8, math.floor(size * available / clockW))
        SetFont(frame.timer, timerPath, size)
        clockW = Width(frame.timer) + 3
    end
    return clockW, size
end

local function Header(db, snap, path, width, pad, hc)
    local f = frame
    local ar, ag, ab = UI.Accent(db)
    local titleH, toolsH = Title(db, snap, path, width, ar, ag, ab)
    local size = db.textSize
    local inset, space = pad + 6, width - 2 * (pad + 6)
    local clockW, clockSize = ClockWidth(db, snap.elapsed, space)
    f.decimals = db.decimals
    SetFont(f.count, path, size)
    local hasCount = db.statusLine and snap.bossCount > 0
    f.count:SetShown(hasCount)
    Set(f.count, C.dim, hasCount and ("%d / %d"):format(snap.killed, snap.bossCount) or "")
    local pace, colour, delta = Pace(db, snap)
    -- At rest the boss count replaces the start hint. Keep it on the Start tooltip.
    local idleHint = hasCount and snap.state == "idle" and pace
    if idleHint then pace = "" end
    f.clockColour = (snap.state == "idle" or snap.state == "stopped") and C.dim or PaceColour(delta, Palette(db), true)
    local comparison = delta ~= nil and not snap.isPB
    if comparison then pace = "(" .. pace .. ")" end
    local paceSize = comparison and size + 2 or size
    SetFont(f.pace, path, paceSize)
    Set(f.pace, colour, pace)
    local countW, paceW = hasCount and Width(f.count) or 0, Width(f.pace)
    if comparison and paceW > space then
        paceSize = math.max(8, math.floor(paceSize * (space - 2) / paceW))
        SetFont(f.pace, path, paceSize)
        paceW = Width(f.pace)
    end
    -- Keep the count on the clock line if only the comparison needs to wrap.
    local countBelow = hasCount and clockW + countW + 6 > space
    local paceBelow = paceW > 0 and clockW + paceW + countW + (hasCount and 14 or 6) > space
    local third = countBelow and paceBelow and countW + paceW + 6 > space
    local lineH = math.max(22, size + 6)
    local clockH = math.max(clockSize + 9, lineH + 3)
    local title = not snap.partial and SR:ComparisonTitle(snap.key, snap.refKind, snap.refLabel)
    f.benchmark:SetShown(title and true or false)
    local y = titleH + pad
    if title then
        local small = math.max(9, size - 1)
        SetFont(f.benchmark, path, small)
        f.benchmark:SetTextColor(0.52 + ar * 0.48, 0.52 + ag * 0.48, 0.52 + ab * 0.48)
        f.benchmark:SetWidth(space)
        local text = snap.refFinal and title .. "   |cfff3f5ff" .. SR.FormatTime(snap.refFinal, db.decimals) .. "|r" or title
        local setTitle = f.benchmark.trSetText or f.benchmark.SetText
        setTitle(f.benchmark, text)
        Place(f.benchmark, "TOPLEFT", f.bar, inset, -y - 2)
        y = y + math.max(small, math.ceil(f.benchmark:GetStringHeight() or 0)) + 6
    end
    local mid, below = y + clockH / 2, y + clockH + lineH / 2
    local height = clockH + ((countBelow or paceBelow) and lineH or 0) + (third and lineH or 0)
    Place(f.timer, "TOPLEFT", f.bar, inset, -y - math.floor((clockH - clockSize) / 2))
    Place(f.count, "TOPRIGHT", f.bar, -inset, -math.floor((countBelow and below or mid) - size / 2))
    local paceY = -math.floor((paceBelow and below or mid) - paceSize / 2) - (third and lineH or 0)
    if comparison and not paceBelow then
        -- Reserve room for wide digits, but follow the actual edge of the clock.
        f.pace:ClearAllPoints()
        f.pace:SetPoint("LEFT", f.timer, "RIGHT", 6, 0)
    elseif comparison then
        Place(f.pace, "TOPLEFT", f.bar, inset, paceY)
    elseif hasCount and not third then
        local x = paceBelow and 0 or math.floor((clockW + space - countW - paceW) / 2)
        Place(f.pace, "TOPLEFT", f.bar, inset + x, paceY)
    else
        Place(f.pace, "TOPRIGHT", f.bar, -inset, paceY)
    end
    LayoutTools(db, snap.state, toolsH or 0, idleHint)

    Place(f.strip, "TOPLEFT", f.bar, pad, -y)
    f.strip:SetPoint("TOPRIGHT", f.bar, "TOPRIGHT", -pad, -y)
    f.strip:SetHeight(height)
    f.strip:SetColorTexture(hc[1], hc[2], hc[3], db.headerAlpha * (hc.a or 1))
    Backdrop(db, snap.route or SR.route, width - 2 * pad, height, hc)
    Progress(snap, width - 2 * pad, pad, ar, ag, ab)
    return y + height
end

function UI.Update()
    if not frame then return end
    frame.clockTick, frame.fightTick = nil, nil
    frame.timer.liveText = nil
    local db = SR:GetStore()
    local show = SR:ShouldShow()
    frame.isSample = show and SR.preview and not SR.showOnly and SR.state == "idle" and not SR.run or false
    frame:SetShown(show)
    watchRun(show, db)
    if not show then ClearReset(); frame.pendingPB = nil; return end
    local ar, ag, ab = UI.Accent(db)
    if appliedScale ~= db.scale or appliedGrow ~= db.growUp then
        if appliedScale ~= nil then
            local growWas = appliedGrow
            local growNow = db.growUp
            db.growUp = growWas
            SavePosition()
            db.growUp = growNow
        end
        appliedScale, appliedGrow = db.scale, db.growUp
        frame:SetScale(db.scale)
        for i, edge in ipairs(frame.edges or {}) do Addon.UIKit.PixelLine(edge, i > 2) end
        ApplyPosition()
    end
    frame:SetAlpha(db.alpha)
    frame:SetWidth(db.width)
    ThemeColour(C.bg, "frame")
    ThemeColour(C.header, "header")
    ThemeColour(C.edge, "border")
    ThemeColour(C.borderDim, "borderDim")
    ThemeColour(C.dim, "dim")
    ThemeColour(C.tab, "tab")
    ThemeColour(C.hover, "buttonHover")
    local bgc = type(db.bgColor) == "table" and db.bgColor or C.bg
    local hc = type(db.headerColor) == "table" and db.headerColor or C.header
    frame.bg:SetColorTexture(bgc[1], bgc[2], bgc[3], db.bgAlpha * (bgc.a or 1))
    frame.barBG:SetColorTexture(hc[1], hc[2], hc[3], (db.headerAlpha or 1) * (hc.a or 1))
    for _, edge in ipairs(frame.edges) do
        if Addon.Native then edge:SetColorTexture(C.edge[1], C.edge[2], C.edge[3], C.edge.a or 1)
        else edge:SetColorTexture(ar, ag, ab, 0.22) end
        edge:SetShown(db.border and not frame.nativeChrome)
    end
    if frame.nativeChrome then frame.nativeChrome:SetShown(db.border and true or false) end

    local snap = frame.isSample and Addon.SpeedrunPreview(db.order, db.showUnkilled) or SR:GetSnapshot(db.order, db.showUnkilled)
    local list = snap.rows
    local path, size = FontPath(db.font), db.textSize
    local u = K.PixelUnit(frame)
    local width = db.width - 2 * u
    local pad = 5
    local offset = u
    local barH = Header(db, snap, path, width, pad, hc)
    Stack(frame.bar, db, offset, barH, u)
    offset = offset + barH

    local current, upcoming, previous, follow
    for index, info in ipairs(list) do
        if info.engaged and snap.state == "running" then current = index end
        if not info.killed and not info.prior then
            local nextRow = upcoming and list[upcoming]
            if not nextRow or snap.refKind == "custom" and (info.refPull or info.refTime or math.huge)
                < (nextRow.refPull or nextRow.refTime or math.huge) then upcoming = index end
        end
        if info.killed and (not previous or info.time >= list[previous].time) then previous = index end
        if UI.followBoss and info.id == UI.followBoss then follow = index end
    end
    local done = snap.state == "finished" or snap.state == "stopped"
    local focus = current or (not done and upcoming) or previous
    local limit = db.maxRows > 0 and db.maxRows or #list
    local visible = math.min(#list, limit)
    local first = 1
    if db.collapsed then
        first, visible = focus or 1, focus and 1 or 0
        UI.lastEngaged = nil
    else
        if current and UI.lastEngaged ~= list[current].id then follow = current end
        UI.lastEngaged = current and list[current].id
        UI.followBoss = nil
        if follow then
            if follow <= scrollOffset then scrollOffset = follow - 1
            elseif follow > scrollOffset + visible then scrollOffset = follow - visible end
        end
        scrollOffset = math.max(0, math.min(scrollOffset, #list - visible))
        first = scrollOffset + 1
    end
    frame.visibleRows = visible
    local scrolling = not db.collapsed and #list > visible
    local gutter = scrolling and 3 * u or 0
    local source = sources[snap.refKind] or "Best"
    local pal, accent = Palette(db), { UI.EngagedColor(db) }
    local ink = { 0.52 + 0.48 * accent[1], 0.52 + 0.48 * accent[2], 0.52 + 0.48 * accent[3] }
    frame.body:SetShown(visible > 0)
    local diffW = 0
    engagedRow = nil
    for i = visible + 1, #rows do rows[i]:Hide(); rows[i].info = nil end
    for slot = 1, visible do
        local info = list[first + slot - 1]
        local row = GetRow(slot)
        row:Show()
        PrepareRow(row, info, db, path, pal, accent, ink, source)
        if not db.collapsed and row.hasDiff then
            diffW = math.max(diffW, Width(row.delta))
        end
    end
    local diffSpace = diffW > 0 and diffW + 12 or 0
    local height = 0
    if visible > 0 then
        for slot = 1, visible do
            height = height + LayoutRow(rows[slot], db, height, width - 2 * pad - gutter, diffSpace, pad, gutter)
        end
        Stack(frame.body, db, offset, height, u + pad)
        offset = offset + height
    end
    frame.scrollTrack:SetShown(scrolling)
    frame.scrollThumb:SetShown(scrolling)
    if scrolling then
        K.PixelLine(frame.scrollTrack, true, 2)
        K.PixelLine(frame.scrollThumb, true, 2)
        local thumb = math.max(10, height * visible / #list)
        frame.scrollThumb:SetHeight(thumb)
        Place(frame.scrollThumb, "TOPRIGHT", frame.body, 0, -(height - thumb) * scrollOffset / (#list - visible))
        frame.scrollThumb:SetColorTexture(ar, ag, ab, 0.85)
    end

    local showFooter = db.footer and snap.name ~= nil and (snap.refFinal ~= nil or snap.refKind == "custom" or snap.wipes > 0)
    frame.footer:SetShown(showFooter)
    if showFooter then
        local engaged = snap.sample and snap.engaged or SR.engaged
        local left, right = "", ""
        if snap.refFinal and not frame.benchmark:IsShown() then
            left = Addon.Tr(source) .. "   |cfff3f5ff" .. SR.FormatTime(snap.refFinal, db.decimals) .. "|r"
        end
        if done then right = snap.state == "finished" and "Finished" or "Stopped"
        elseif db.deltas and not snap.differentRoute and current and list[current].refPull and engaged and engaged.pull then
            right = "At pull   |cfff3f5ff" .. SR.FormatDelta(engaged.pull - list[current].refPull, db.decimals) .. "|r"
        elseif db.deltas and not current and upcoming and list[upcoming].refPull and SR:MatchesPull(list[upcoming].id) then
            right = "Next pull   |cfff3f5ff" .. SR.FormatTime(list[upcoming].refPull, db.decimals) .. "|r"
        end
        if snap.wipes > 0 and (done or right == "") then
            right = (right ~= "" and right .. "  ·  " or "") .. snap.wipes .. (snap.wipes == 1 and " wipe" or " wipes")
        end
        if left == "" then left, right = right, "" end
        if left == "" then frame.footer:Hide() end
        local small = math.max(8, size - 1)
        SetFont(frame.foot, path, small)
        SetFont(frame.footRight, path, small)
        Set(frame.foot, C.dim, left)
        Set(frame.footRight, C.dim, right)
        local room = width - 2 * pad
        local wrap = right ~= "" and Width(frame.foot) + Width(frame.footRight) + 8 > room
        frame.foot:SetWidth(math.max(1, room))
        frame.footRight:SetWidth(math.max(1, room))
        local leftH = math.max(small, math.ceil(frame.foot:GetStringHeight() or 0))
        local rightH = wrap and math.max(small, math.ceil(frame.footRight:GetStringHeight() or 0)) + 4 or 0
        Place(frame.foot, "TOPLEFT", frame.footer, pad, -6)
        Place(frame.footRight, "TOPRIGHT", frame.footer, -pad, wrap and -10 - leftH or -6)
        Stack(frame.footer, db, offset, leftH + rightH + 13, u)
        if left ~= "" then offset = offset + leftH + rightH + 13 end
    end
    frame:SetHeight(offset + u + (showFooter and 0 or pad))
    if frame.pbAnim then
        if frame.pendingPB and frame.pendingPB == SR.run and snap.isPB then
            frame.pbGlow:Show()
            frame.pbAnim:Play()
        elseif not snap.isPB and frame.pbGlow:IsShown() then
            frame.pbAnim:Stop()
            frame.pbGlow:Hide()
        end
    end
    frame.pendingPB = nil
    if frame.grip then
        frame.grip:ClearAllPoints()
        if db.growUp then
            frame.grip:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
        else
            frame.grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
        end
        K.FlipGlyph(frame.grip.tex, db.growUp)
        frame.grip:SetShown(not db.locked)
    end
    if frame.isSample then
        SetLive(frame.timer, frame.clockColour, SR.FormatTime(snap.elapsed, db.decimals))
    else
        UI.UpdateLive()
    end
end

local function FinishRun()
    if SR.state == "finished" and SR:EndRun() then UI.Update() end
end

local function ContextEntries()
    if frame.isSample then
        return {
            { text = SR:GetStore().collapsed and "Full route" or "Combat focus", onClick = function() frame.bList:Click() end },
            { text = "Settings", onClick = function() FojjiCore:ToggleOptions("speedrun") end },
            { text = "Close preview", onClick = function() if frame.isSample then SR:TogglePreview() end end },
        }
    end
    local db = SR:GetStore()
    local running = SR.state == "running"
    local entries = {
        { text = running and "Stop run" or "Start run", onClick = function() if running then SR:Stop() else SR:Start("manual") end end },
        { text = "Reset run", disabled = SR.state == "idle", onClick = function() SR:Reset() end },
        { text = db.collapsed and "Full route" or "Combat focus", onClick = function() db.collapsed = not db.collapsed; SR:Notify() end },
        { text = db.locked and "Unlock position" or "Lock position", onClick = function() db.locked = not db.locked; SR:Notify() end },
        { text = "Disable Speedrun Timer", checked = db.disabled, onClick = function() SR:SetDisabled(true) end },
        { text = "Settings...", onClick = function() if FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("speedrun") end end },
        { text = "Hide tracker", onClick = function()
            if db.visibility ~= "never" then db.lastVisibility = db.visibility end
            db.visibility = "never"; SR.showOnly, SR.preview = nil, false; SR:Notify()
            Addon.Print("Tracker hidden. /fc speedrun brings it back, or use the Speedrun Timer settings.")
        end },
    }
    if SR.state == "finished" then
        table.insert(entries, 1, { text = "Finish run", onClick = FinishRun })
    end
    return entries
end

function UI.SetEnabled(enabled)
    if not enabled then
        Tip.Hide()
        if frame then ClearReset(); watchRun(false); frame:Hide() end
    else UI.Update() end
end

function UI.Create()
    if not SR:IsEnabled() then return end
    if frame then return end
    local db = SR:GetStore()
    frame = CreateFrame("Frame", "FojjiSpeedrunFrame", UIParent)
    UI.frame = frame
    frame:SetFrameStrata("MEDIUM")
    Addon.FreeWindow(frame)
    frame:SetMovable(true)
    frame:SetSize(db.width, 40)
    frame:Hide()
    if Addon.Native and Addon.Skin then Addon.Skin.Panel(frame) end
    if Addon.DJ and Addon.DJ.Pocket and Addon.DJ.Pocket.Placed then Addon.DJ.Pocket.Placed() end

    frame.bg = Tex(frame, "BACKGROUND", C.bg[1], C.bg[2], C.bg[3], db.bgAlpha)
    frame.bg:SetAllPoints()
    frame.edges = {}
    for _, spec in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = Tex(frame, "BORDER", 0.36, 0.375, 0.445, 0.8)
        edge:SetPoint(spec[1]); edge:SetPoint(spec[2])
        frame.edges[#frame.edges + 1] = edge
    end
    K.Edges(unpack(frame.edges))

    frame.bar = CreateFrame("Frame", nil, frame)
    frame.barBG = Tex(frame.bar, "BACKGROUND", C.header[1], C.header[2], C.header[3], 1)
    frame.barBG:SetPoint("TOPLEFT"); frame.barBG:SetPoint("TOPRIGHT")
    frame.titleHover = Tex(frame.bar, "BORDER", 1, 1, 1)
    frame.titleHover:SetAllPoints(frame.barBG)
    frame.titleHover:SetAlpha(0)
    frame.headLine = Tex(frame.bar, "BORDER", 1, 1, 1)
    frame.headLine:SetPoint("BOTTOMLEFT", frame.barBG, "BOTTOMLEFT")
    frame.headLine:SetPoint("BOTTOMRIGHT", frame.barBG, "BOTTOMRIGHT")
    frame.glyph = frame.bar:CreateTexture(nil, "ARTWORK")
    K.Crispen(frame.glyph)
    frame.glyph:SetSize(20, 20)
    frame.glyph:SetTexture(TEX .. "icon-stopwatch")
    frame.strip = Tex(frame.bar, "BACKGROUND", 1, 1, 1)
    frame.art = frame.bar:CreateTexture(nil, "BACKGROUND", nil, 1)
    frame.art:SetPoint("TOPRIGHT", frame.strip, "TOPRIGHT")
    frame.art:SetPoint("BOTTOMRIGHT", frame.strip, "BOTTOMRIGHT")
    frame.fade = Tex(frame.bar, "BORDER", 1, 1, 1)
    frame.shade = Tex(frame.bar, "BORDER", 1, 1, 1)
    frame.fade:SetAllPoints(frame.art)
    frame.shade:SetAllPoints(frame.art)
    frame.segments = {}
    frame.pbGlow = Tex(frame.bar, "ARTWORK", 1, 0.78, 0.25, 1)
    frame.pbGlow:SetAllPoints()
    frame.pbGlow:Hide()
    if frame.pbGlow.CreateAnimationGroup then
        local anim = frame.pbGlow:CreateAnimationGroup()
        local flash = anim and anim:CreateAnimation("Alpha")
        if flash and flash.SetFromAlpha and flash.SetToAlpha then
            frame.pbAnim = anim
            flash:SetFromAlpha(0.21); flash:SetToAlpha(0); flash:SetDuration(0.75)
            anim:SetScript("OnFinished", function() frame.pbGlow:Hide() end)
        end
    end

    local hit = CreateFrame("Button", nil, frame.bar)
    hit:SetAllPoints()
    hit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    hit:RegisterForDrag("LeftButton")
    hit:SetScript("OnDragStart", function() if not SR:GetStore().locked then frame:StartMoving() end end)
    hit:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); SavePosition(); ApplyPosition() end)
    hit:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            if Addon.OptionsMenu then Addon.OptionsMenu.Open(hit, ContextEntries, { width = 150 }) end
        else
            local d = SR:GetStore(); d.collapsed = not d.collapsed; UI.Update()
        end
    end)
    frame.hit = hit

    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(11, 11)
    grip:SetFrameLevel(frame:GetFrameLevel() + 10)
    grip.tex = K.Glyph(grip, "ui-grip", 11, "white")
    grip.tex:SetPoint("CENTER")
    grip.tex:SetAlpha(0.3)
    grip:SetScript("OnEnter", function(self)
        self.tex:SetAlpha(1)
        Tip.Show(self, "Resize", { "Drag sideways: width", "Drag up / down: bosses shown" }, "BOTTOM")
    end)
    grip:SetScript("OnLeave", function(self) if not self.sizing then self.tex:SetAlpha(0.3) end Tip.Hide() end)
    grip:SetScript("OnMouseDown", function(self, mouse)
        if mouse ~= "LeftButton" then return end
        local d = SR:GetStore()
        if d.locked then return end
        Tip.Hide()
        self.sizing = true
        local scale = frame:GetEffectiveScale()
        local startX, startY = GetCursorPosition()
        local startW = d.width
        local listH = frame.body and frame.body:IsShown() and frame.body:GetHeight() or 0
        local startRows = not d.collapsed and frame.visibleRows or 0
        local step = startRows > 0 and listH / startRows or d.rowHeight
        local resizingRows = false
        self:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition()
            local dx, dy = (x - startX) / scale, (y - startY) / scale
            if d.growUp then dy = -dy end
            local width = math.floor(math.max(150, math.min(420, startW + dx)) / 5 + 0.5) * 5
            local changed = width ~= d.width
            d.width = width
            if startRows > 0 and (resizingRows or math.abs(dy) >= step * 0.5) then
                resizingRows = true
                local limit = math.max(1, math.min(20, math.floor(startRows - dy / step + 0.5)))
                if limit ~= d.maxRows then d.maxRows = limit; changed = true end
            end
            if changed then UI.Update() end
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        if not self.sizing then return end
        self.sizing = nil
        self:SetScript("OnUpdate", nil)
        if not self:IsMouseOver() then self.tex:SetAlpha(0.3) end
        SR:Notify()
    end)
    frame.grip = grip

    frame.timer = frame.bar:CreateFontString(nil, "OVERLAY")

    frame.bStart = GlyphButton(frame.bar, "icon-play", 18, 14)
    frame.bStart:SetScript("OnClick", function(self)
        -- A group start or a boss kill can change the action before the next redraw.
        if frame.isSample or self.actionState ~= SR.state then return end
        if SR.state == "finished" then FinishRun()
        elseif SR.state == "running" then SR:Stop()
        else SR:Start("manual") end
    end)
    frame.bReset = GlyphButton(frame.bar, "icon-reset", 18, 14)
    frame.bReset:SetScript("OnClick", function()
        if frame.isSample then return end
        if SR.state == "running" and not confirmReset then
            confirmReset = C_Timer.NewTimer(3, function()
                confirmReset = nil
                UI.Update()
                if frame.bReset:IsVisible() and frame.bReset:IsMouseOver() then
                    Tip.Show(frame.bReset, frame.bReset.tipText, nil, "BOTTOM")
                end
            end)
            UI.Update()
            if frame.bReset:IsVisible() and frame.bReset:IsMouseOver() then
                Tip.Show(frame.bReset, frame.bReset.tipText, nil, "BOTTOM")
            end
            return
        end
        ClearReset()
        SR:Reset()
    end)
    frame.bGear = GlyphButton(frame.bar, "icon-gear", 18, 14)
    frame.bGear:SetScript("OnClick", function() if FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("speedrun") end end)

    frame.bClose = GlyphButton(frame.bar, "close-cross", 18, 14)
    frame.bClose:SetScript("OnClick", function()
        if frame.isSample then SR:TogglePreview(); return end
        if not SR:EndRun() then
            SR.showOnly, SR.preview = nil, false
            SR.manuallyHidden = true
        end
        UI.Update()
    end)
    frame.bList = GlyphButton(frame.bar, "icon-chevron-up", 18, 14)
    frame.bList:SetScript("OnClick", function() local d = SR:GetStore(); d.collapsed = not d.collapsed; UI.Update() end)
    local function enter() frame.titleHover:SetAlpha(0.035) end
    local function leave() if not frame.bar:IsMouseOver() then frame.titleHover:SetAlpha(0) end end
    hit:SetScript("OnEnter", enter)
    hit:SetScript("OnLeave", leave)
    frame.bar:SetScript("OnHide", function() frame.titleHover:SetAlpha(0) end)
    frame.tools = { frame.bStart, frame.bReset, frame.bGear, frame.bClose, frame.bList }
    for _, b in ipairs(frame.tools) do
        b:SetFrameLevel(hit:GetFrameLevel() + 2)
        b:HookScript("OnEnter", enter)
        b:HookScript("OnLeave", leave)
    end
    frame.status = Label(frame.bar)
    frame.status:SetWordWrap(true)
    if frame.status.SetNonSpaceWrap then frame.status:SetNonSpaceWrap(true) end
    frame.benchmark = Label(frame.bar)
    frame.benchmark:SetWordWrap(true)
    if frame.benchmark.SetNonSpaceWrap then frame.benchmark:SetNonSpaceWrap(true) end
    frame.count = Label(frame.bar, "RIGHT")
    frame.sampleTag = Label(frame.bar)
    frame.pace = Label(frame.bar, "RIGHT")

    frame.body = CreateFrame("Frame", nil, frame)
    frame.rows = rows
    frame.body:EnableMouseWheel(true)
    frame.body:SetScript("OnMouseWheel", function(_, delta) Wheel(delta) end)
    frame.scrollTrack = Tex(frame.body, "ARTWORK", 0.12, 0.13, 0.16, 0.9)
    frame.scrollTrack:SetPoint("TOPRIGHT")
    frame.scrollTrack:SetPoint("BOTTOMRIGHT")
    K.PixelLine(frame.scrollTrack, true, 2)
    frame.scrollThumb = Tex(frame.body, "OVERLAY", 1, 1, 1, 0.8)
    K.PixelLine(frame.scrollThumb, true, 2)

    frame.footer = CreateFrame("Frame", nil, frame)
    frame.foot, frame.footRight = Label(frame.footer), Label(frame.footer, "RIGHT")
    frame.foot:SetWordWrap(true)
    frame.footRight:SetWordWrap(true)

    SR:Subscribe(function(event, id, elapsed, pb)
        if event == "FOJJI_CORE_SPEEDRUN_START" or event == "FOJJI_CORE_SPEEDRUN_RESET" or
           event == "FOJJI_CORE_SPEEDRUN_STOP" or event == "FOJJI_CORE_SPEEDRUN_FINISH" then ClearReset() end
        if event == "FOJJI_CORE_SPEEDRUN_FINISH" and pb and SR.run and not SR.run.demo then frame.pendingPB = SR.run end
        if event == "FOJJI_CORE_SPEEDRUN_SPLIT" then UI.followBoss = id end
        if event == "FOJJI_CORE_SPEEDRUN_RESET" or event == "FOJJI_CORE_SPEEDRUN_START" then scrollOffset = 0; UI.followBoss = nil end
    end)
    SR.OnChanged = UI.RequestUpdate
    UI.Update()
end

Addon.SpeedrunRefreshTheme = function() UI.Update() end
