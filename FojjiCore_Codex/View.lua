local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.Codex and Addon.Codex.In) then return end
local FDJ = Addon.DJ
local Kit, C = FDJ.Kit, FDJ.Colors
local RGB, Tr = Kit.RGB, Addon.Tr
local Codex = Addon.Codex
local In, ui = Codex.In, Codex.UI
local Loot = In.Loot
local View = {}
Codex.View = View

local Shelf = FDJ.Shelf
local compact = { ROW = 39, WIDE = Shelf.WIDE, NAME = 11, KIND = 10 }
local HEAD_H, ROW_H, TALL_H, TILE_H, GAP, PAD = 44, compact.ROW, 53, 52, 8, 12
local BAND_H, LABEL_H, COLS_H = 34, Shelf.LABEL, 26
local COL_GAP, PART_GAP, ICON, TEXT_X, NAME_W = Shelf.COL, Shelf.GAP, 30, 44, compact.WIDE
local TOP_LEVEL = 60
local DOT = "  ·  "

local function textWidth(text, size, owner) return Addon.UIKit.TextWidth(text, size, owner) end
local function plain(text) return (tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function setSize(fs, size)
    if fs.fitted == size then return end
    fs.fitted = size
    Kit.SetFont(fs, size)
end
local function fit(fs, text, size, least, room)
    local bare = plain(text)
    while size > least and textWidth(bare, size, fs) > room do size = size - 1 end
    setSize(fs, size)
    fs:SetText(text)
    return textWidth(bare, size, fs) <= room
end
local function fitName(fs, name, size, room)
    local one = fit(fs, name, size, 10, room)
    fs:SetSpacing(one and 3 or 1)
    fs:SetWordWrap(not one)
    fs:SetWidth(one and 0 or room)
    if not one then
        for s = 10, 8, -1 do
            setSize(fs, s)
            fs:SetText(name)
            if fs:GetStringHeight() <= s * 2.8 then break end
        end
    end
    return one
end
local function count(n) return n == 1 and Tr("1 item") or Tr("%d items"):format(n) end
View.Fit, View.FitName, View.Count, View.DOT = fit, fitName, count, DOT

local function entryOf(hit)
    local sec = hit.sec
    return sec and ((sec.live and sec.live[hit.id]) or (sec.info and sec.info[hit.id])) or nil
end
View.EntryOf = entryOf

local function needLine(hit)
    local e = entryOf(hit)
    local text = In.needText(e) or (Codex.Ranks and Codex.Ranks[hit.id]) or In.needFromItem(hit.id)
    if text then return text end
    return hit.sec and hit.sec.info and hit.sec.info[hit.id] and FDJ.Paint(C.dim, Tr("No requirement")) or ""
end

local Flow = {}
Flow.__index = Flow
local KINDS = {}

local function keyOf(e)
    if e.key then return e.key end
    local hit = e.hit
    e.key = e.kind .. ":" .. (hit and (hit.id .. ":" .. tostring(hit.sec and hit.sec.title)) or tostring(e.title or e.text or e.y))
    return e.key
end

function Flow.New(scroll)
    local f = setmetatable({ scroll = scroll, list = {}, live = {}, spare = {} }, Flow)
    scroll:SetScript("OnVerticalScroll", function() f:Draw() end)
    scroll:HookScript("OnSizeChanged", function() f:Draw() end)
    return f
end
function Flow:Take(e, kept)
    local key = keyOf(e)
    local frame = kept and kept[key]
    if frame then
        kept[key] = nil
    else
        local pool = self.spare[e.kind]
        frame = pool and table.remove(pool) or KINDS[e.kind].make(self.scroll.content)
        frame.flowKind = e.kind
    end
    self.live[e] = frame
    frame.entry = e
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", e.x, -e.y)
    frame:SetSize(e.w, e.h)
    frame:Show()
    KINDS[e.kind].dress(frame, e)
    if frame.hot and frame.hotKey ~= key then self.recheck = true end
    return frame
end
function Flow:Drop(frame)
    if frame.hot and frame.Leave then frame:Leave() end
    frame:Hide()
    frame:ClearAllPoints()
    frame.entry = nil
    local pool = self.spare[frame.flowKind]
    if not pool then pool = {} self.spare[frame.flowKind] = pool end
    pool[#pool + 1] = frame
end
function Flow:Draw(kept)
    if self.drawing then return end
    self.drawing = true
    local top = self.scroll:GetVerticalScroll() or 0
    local bottom = top + math.max(1, self.scroll:GetHeight() or 0) + 40
    top = top - 40
    if not kept then
        for e, frame in pairs(self.live) do
            if e.y + e.h < top or e.y > bottom then
                self.live[e] = nil
                self:Drop(frame)
            end
        end
    end
    for _, e in ipairs(self.list) do
        if e.y > bottom then break end
        if e.y + e.h >= top and not self.live[e] then self:Take(e, kept) end
    end
    if kept then for _, frame in pairs(kept) do self:Drop(frame) end end
    if self.recheck then
        self.recheck = nil
        for _, frame in pairs(self.live) do
            if frame.hot and frame.entry and frame.hotKey ~= frame.entry.key then
                if frame.IsMouseOver and frame:IsMouseOver() then frame:Enter() else frame:Leave() end
            end
        end
    end
    self.drawing = nil
end
function Flow:Set(list, height)
    local kept = {}
    for e, frame in pairs(self.live) do
        local key = keyOf(e)
        if kept[key] then self:Drop(frame) else kept[key] = frame end
    end
    self.live = {}
    self.list = list
    self.drawing = true
    self.scroll:SetContentHeight(height)
    self.drawing = nil
    self:Draw(kept)
end
function Flow:Redress()
    for e, frame in pairs(self.live) do KINDS[e.kind].dress(frame, e) end
end
View.Flow = Flow

local function toggleWish(id)
    if FDJ.Runs and FDJ.Runs.ToggleWish then FDJ.Runs.ToggleWish(id) end
end
local function isWished(id) return FDJ.Runs and FDJ.Runs.IsWished and FDJ.Runs.IsWished(id) or false end

local function showTip(frame)
    local hit = frame.entry and frame.entry.hit
    if not hit then return end
    local lines
    if frame.entry.sources then
        lines = {}
        for _, s in ipairs(Codex.SourcesOf(hit.id)) do lines[#lines + 1] = Codex.SourceLine(s) end
    end
    In.itemTip(frame, hit.id, lines)
end
local function itemClick(frame, button)
    local e = frame.entry
    local hit = e and e.hit
    if not hit then return end
    if button == "RightButton" then
        if IsControlKeyDown() then FDJ.PreviewItem(hit.id) return end
        toggleWish(hit.id)
        if frame.hot and frame.entry then showTip(frame) end
        return
    end
    local _, link = C_Item.GetItemInfo(hit.id)
    if link and IsModifiedClick() then HandleModifiedItemClick(link) return end
    if IsModifiedClick() then return end
    if e.go then Codex.GoTo(e.go) elseif e.pick then e.pick(frame) end
end
local function wireItem(frame, tint)
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    function frame:Enter()
        self.hot, self.hotKey = true, self.entry and self.entry.key
        tint(self, true)
        showTip(self)
    end
    function frame:Leave()
        self.hot, self.hotKey = nil, nil
        tint(self, false)
        Kit.HideTip(self)
    end
    frame:SetScript("OnEnter", frame.Enter)
    frame:SetScript("OnLeave", frame.Leave)
    frame:SetScript("OnClick", itemClick)
end

local function makeCost(parent, owner)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(18)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.count = Kit.Text(b, 11, C.text)
    b:SetScript("OnEnter", function(self) if self.itemID then In.itemTip(self, self.itemID, nil, true) end end)
    b:SetScript("OnLeave", Kit.HideTip)
    b:SetScript("OnClick", function(_, button) itemClick(owner, button) end)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    return b
end
local function layCost(b, bit)
    b.itemID = bit.item
    b:EnableMouse(bit.item ~= nil)
    b.count:SetText(bit.text)
    local w = math.ceil(b.count:GetStringWidth() or 0)
    b.count:ClearAllPoints()
    b.icon:ClearAllPoints()
    b.icon:SetShown(bit.coin ~= nil or bit.icon ~= nil)
    if bit.coin then
        b.icon:SetTexture(bit.coin)
        b.icon:SetTexCoord(0, 1, 0, 1)
        b.icon:SetSize(11, 11)
        b.count:SetPoint("LEFT")
        b.icon:SetPoint("RIGHT")
        w = w + 13
    elseif bit.icon then
        b.icon:SetTexture(bit.icon)
        Addon.UIKit.Crop(b.icon)
        b.icon:SetSize(14, 14)
        b.icon:SetPoint("LEFT")
        b.count:SetPoint("LEFT", 18, 0)
        w = w + 18
    else
        b.count:SetPoint("LEFT")
    end
    b:SetWidth(w)
    return w
end
local function placePrice(frame, hit, st, point, x, y)
    local e = entryOf(hit)
    frame.costs = frame.costs or {}
    local level = In.needLevel(e)
    local locked = st and level and st.level < level
    local tone = locked and C.dim or (In.canPay(e) and C.text or C.bad)
    local at, bits = x, In.priceBits(e)
    for k = #bits, 1, -1 do
        local b, bit = frame.costs[k], bits[k]
        if not b then b = makeCost(frame, frame) frame.costs[k] = b end
        local w = layCost(b, bit)
        b.count:SetTone(tone)
        b.icon:SetAlpha(locked and 0.55 or 1)
        b:ClearAllPoints()
        b:SetPoint("RIGHT", frame, point, at, y)
        b:Show()
        at = at - w - (bit.coin and k > 1 and 4 or 8)
    end
    for k = #bits + 1, #frame.costs do frame.costs[k]:Hide() end
    frame.value:ClearAllPoints()
    frame.value:SetPoint("RIGHT", frame, point, at, y)
    frame.value:SetWidth(0)
    frame.value:SetText(#bits == 0 and not e and FDJ.Paint(C.dim, Tr("Not priced")) or "")
    if #bits == 0 then at = at - math.ceil(frame.value:GetStringWidth() or 0) - 8 end
    return x - at
end
local function hidePrice(frame)
    for _, b in ipairs(frame.costs or {}) do b:Hide() end
end

local Favor = {}
local function classMark(id)
    local owner = FDJ.EquipmentClass and FDJ.EquipmentClass[id]
    local cc = owner and RAID_CLASS_COLORS and RAID_CLASS_COLORS[owner]
    if cc then return FDJ.Paint({ cc.r, cc.g, cc.b }, In.className(owner)) end
end
local function describe(e, info)
    local id, list = e.hit.id, e.hit.list
    local slot, kind = Loot.Details(id, info.loc, info.kind, info.class, info.family)
    local bits, place = {}, slot
    if e.hit.trade then
        kind, slot = Tr(e.hit.trade), nil
        if e.hit.sorted and e.hit.sec.level then
            bits[1] = kind
            kind = FDJ.Paint(In.STANDING_TONE[e.hit.sec.level] or C.text, In.standingLabel(e.hit.sec.level))
        end
    end
    if info.class == 2 and kind and info.loc ~= "INVTYPE_WEAPONMAINHAND" and info.loc ~= "INVTYPE_WEAPONOFFHAND" then slot = nil end
    if not e.hit.trade and info.class == 4 and info.family and info.family > 5 then kind = nil end
    if Loot.tokens[id] and kind then slot = nil end
    if slot then bits[#bits + 1] = slot end
    if kind and kind ~= slot then bits[#bits + 1] = kind end
    if info.up then bits[#bits + 1] = FDJ.Paint(C.good, "+" .. info.up) end
    if info.high then bits[#bits + 1] = FDJ.Paint(C.bad, Tr("Level") .. " " .. info.high) end
    if e.hit.sec.given and e.hit.sec.given[id] then bits[#bits + 1] = FDJ.Paint("quest", Tr("Quest reward")) end
    bits[#bits + 1] = classMark(id)
    if FDJ.QuestNeeds and FDJ.QuestNeeds[id] and list and (list.dungeon or list.raid) then bits[#bits + 1] = FDJ.Paint("quest", FDJ.L.QUEST_ITEM) end
    if FDJ.TagOf and FDJ.TagOf[id] == "added" and list and list.dungeon then bits[#bits + 1] = FDJ.Paint(C.good, Addon.TrAs("New", "badge")) end
    return bits, place, kind
end
local function lookup(id)
    local name, _, quality, ilvl, minLevel, _, sub, _, equip = C_Item.GetItemInfo(id)
    local _, _, sub2, loc2, tex, class, family = In.instant(id)
    if not name then In.whenLoaded(id) end
    local loc = equip or loc2
    local info = { name = name or (Codex.Names and Codex.Names[id]), quality = quality or (Codex.Quality and Codex.Quality[id]),
        loc = loc, kind = sub or sub2, tex = tex, class = class, family = family, owned = In.owns(id) }
    local token = Loot.tokens[id]
    if name and not token then
        if loc and In.INV_SLOTS[loc] then info.level = ilvl end
        local up = not info.owned and In.upgrade(id, ilvl, minLevel, loc)
        if up and up > 0 then info.up = up end
        local mine = UnitLevel and UnitLevel("player")
        if type(minLevel) == "number" and type(mine) == "number" and minLevel > mine and minLevel < TOP_LEVEL then info.high = minLevel end
    end
    return info
end
View.Lookup = lookup

local function highlight(name, colour, words)
    if not words or not name then return name end
    local low = name:lower()
    if #low ~= #name then return name end
    local from, to
    for _, w in ipairs(words) do
        local a, z = low:find(w, 1, true)
        if a and (not from or a < from or (a == from and z > to)) then from, to = a, z end
    end
    if not from then return name end
    local hex = ("|cff%02x%02x%02x"):format(math.floor(colour[1] * 255 + 0.5), math.floor(colour[2] * 255 + 0.5), math.floor(colour[3] * 255 + 0.5))
    return hex .. name:sub(1, from - 1) .. "|r|cffffffff" .. name:sub(from, to) .. "|r" .. hex .. name:sub(to + 1) .. "|r"
end

local function dressIcon(icon, id, info, bare)
    icon.itemID = id
    icon.icon:SetTexture(info.tex or C_Item.GetItemIconByID(id) or 134400)
    local qc = info.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality]
    if qc then Kit.EdgeColor(icon, { qc.r, qc.g, qc.b }, 0.9) else Kit.EdgeColor(icon, C.borderDim) end
    local size = icon:GetWidth()
    if icon.plate then
        local on = info.level ~= nil and size >= 24 and not bare
        icon.plate:SetShown(on)
        icon.level:SetShown(on)
        if on then
            icon.level:SetText(info.level)
            icon.plate:SetWidth(math.ceil(icon.level:GetStringWidth() or 12) + 5)
        end
    end
    if icon.tick then icon.tick:SetShown(info.owned and true or false) end
    return Shelf.NameColour(qc)
end
local function richIcon(parent, size)
    local icon = Kit.ItemIcon(parent, size)
    icon:EnableMouse(false)
    icon.plate = icon:CreateTexture(nil, "ARTWORK", nil, 5)
    icon.plate:SetColorTexture(0, 0, 0, 0.78)
    icon.plate:SetPoint("BOTTOMRIGHT", -1, 1)
    icon.plate:SetHeight(13)
    icon.level = Kit.Text(icon, 10, C.white, "CENTER")
    icon.level:SetPoint("CENTER", icon.plate, "CENTER", 0.5, 0)
    icon.tick = Kit.Tick(icon, 14)
    icon.tick:SetPoint("TOPRIGHT", 3, 3)
    icon.star = Kit.Mark(icon, 14, "gui-star", C.amber)
    icon.star:SetPoint("TOPLEFT", -3, 3)
    return icon
end
local function dressStar(icon, id)
    if FDJ.Runs and FDJ.Runs.PaintMark then FDJ.Runs.PaintMark(icon.star, id)
    else icon.star:SetShown(isWished(id)) end
end

local function sourceOf(e)
    local s = e.src
    if not s then return nil end
    local text = FDJ.Paint(C.text, s.what or "")
    if s.where and s.where ~= "" and s.where ~= e.place then text = text .. FDJ.Paint(C.muted, DOT .. s.where) end
    if (e.more or 0) > 0 then text = text .. FDJ.Paint(C.dim, "   " .. Tr("+%d more"):format(e.more)) end
    return text
end

KINDS.card = {
    make = function(parent)
        local card = CreateFrame("Button", nil, parent)
        card.hl = Kit.Fill(card, C.white, 0, "BACKGROUND", 1)
        card.icon = richIcon(card, ICON)
        card.name = Kit.Text(card, compact.NAME, C.text)
        card.kindText = Kit.Text(card, compact.KIND, C.muted)
        card.src = Kit.Text(card, compact.KIND, C.text)
        card.value = Kit.Text(card, 12, C.white, "RIGHT")
        card.wait = card:CreateTexture(nil, "ARTWORK")
        card.wait:SetHeight(9)
        Kit.Paint(card.wait, C.white, 0.09)
        wireItem(card, function(self, on) self.hl:SetColorTexture(1, 1, 1, on and 0.06 or 0) end)
        return card
    end,
    dress = function(card, e)
        if e.lazy then e.lazy(e) e.lazy = nil end
        local hit, id = e.hit, e.hit.id
        local info = lookup(id)
        local tall = e.h > ROW_H
        local tone = dressIcon(card.icon, id, info, true)
        dressStar(card.icon, id)
        card.icon:ClearAllPoints()
        card.icon:SetPoint("LEFT", 4, 0)
        if e.flash then card.hl:SetColorTexture(RGB(C.accent, 0.22)) elseif not card.hot then card.hl:SetColorTexture(1, 1, 1, 0) end
        hidePrice(card)
        card.value:SetText("")
        local room = e.w - TEXT_X - 6
        if e.price then room = math.max(60, room - placePrice(card, hit, e.st, "RIGHT", -6, 0) - 2) end
        local one = Shelf.FitName(card.name, info.name or "", compact.NAME, room, 25)
        card.name:SetTextColor(RGB(tone))
        if e.words and one and info.name then card.name:SetText(highlight(info.name, tone, e.words)) end
        card.name:ClearAllPoints()
        card.wait:SetShown(info.name == nil)
        if not info.name then
            card.wait:SetPoint("TOPLEFT", TEXT_X, -7)
            card.wait:SetWidth(math.min(150, room * 0.7))
        end
        card.name:SetPoint("TOPLEFT", TEXT_X, one and -6 or -1)
        local odds = not e.price and hit.sec.odds and hit.sec.odds[id]
        local dot = FDJ.Paint(C.dim, DOT)
        local bits = describe(e, info)
        local function line()
            local text = table.concat(bits, dot)
            if not odds then return text end
            return text .. (text ~= "" and dot or "") .. FDJ.Paint(odds >= 15 and C.white or C.text, FDJ.DropPercent(odds) .. "%")
        end
        while #bits > 1 and not fit(card.kindText, line(), compact.KIND, 10, room) do table.remove(bits) end
        if #bits <= 1 then fit(card.kindText, line(), compact.KIND, 8, room) end
        card.kindText:ClearAllPoints()
        card.kindText:SetPoint("TOPLEFT", TEXT_X, one and -21 or -26)
        card.src:SetShown(tall)
        if tall then
            card.src:ClearAllPoints()
            card.src:SetPoint("TOPLEFT", TEXT_X, one and -35 or -40)
            local text = e.needs and needLine(hit) or e.line or sourceOf(e) or FDJ.Paint(C.dim, Tr("Source not known yet"))
            if not fit(card.src, text, compact.KIND, 9, room) and e.src then
                if not fit(card.src, FDJ.Paint(C.text, e.src.what or "") .. (e.src.where and e.src.where ~= e.place and FDJ.Paint(C.muted, DOT .. e.src.where) or ""), compact.KIND, 8, room) then
                    fit(card.src, FDJ.Paint(C.text, e.src.what or ""), compact.KIND, 8, room)
                end
            end
        end
    end,
}

local function cellText(row, key, size)
    local fs = Kit.Text(row, size or 12, C.text)
    row[key] = fs
    return fs
end
KINDS.row = {
    make = function(parent)
        local row = CreateFrame("Button", nil, parent)
        row.zebra = Kit.Fill(row, C.white, 0, "BACKGROUND", 0)
        row.hl = Kit.Fill(row, C.white, 0, "BACKGROUND", 1)
        row.rule = Kit.Line(row, "BOTTOM", C.borderDim, 0.55)
        row.icon = richIcon(row, 28)
        row.icon:SetPoint("LEFT", 10, 0)
        cellText(row, "name", 13)
        cellText(row, "sub", 11):SetTone(C.muted)
        cellText(row, "slot")
        cellText(row, "kindText"):SetTone(C.muted)
        cellText(row, "level")
        cellText(row, "need")
        cellText(row, "from")
        cellText(row, "where", 11):SetTone(C.muted)
        row.value = Kit.Text(row, 12, C.white, "RIGHT")
        row.back = row:CreateTexture(nil, "BACKGROUND", nil, 2)
        row.back:SetSize(72, 4)
        row.back:SetColorTexture(1, 1, 1, 0.09)
        row.bar = row:CreateTexture(nil, "ARTWORK")
        row.bar:SetHeight(4)
        row.wait = row:CreateTexture(nil, "ARTWORK")
        row.wait:SetSize(130, 9)
        row.wait:SetPoint("LEFT", row.icon, "RIGHT", 10, 0)
        Kit.Paint(row.wait, C.white, 0.09)
        wireItem(row, function(self, on) self.hl:SetColorTexture(1, 1, 1, on and 0.05 or 0) end)
        return row
    end,
    dress = function(row, e)
        if e.lazy then e.lazy(e) e.lazy = nil end
        local hit, id = e.hit, e.hit.id
        local info = lookup(id)
        local at, room = e.at, e.room
        local size = e.h >= 44 and 34 or 28
        row.icon:SetSize(size, size)
        local tone = dressIcon(row.icon, id, info, at.level ~= nil)
        dressStar(row.icon, id)
        row.zebra:SetColorTexture(1, 1, 1, e.odd and 0.022 or 0)
        if e.flash then row.hl:SetColorTexture(RGB(C.accent, 0.22)) elseif not row.hot then row.hl:SetColorTexture(1, 1, 1, 0) end
        local bits, slot, kind = describe(e, info)
        local x = 10 + size + 10
        local inline = at.slot ~= nil or hit.trade ~= nil
        local one = Shelf.FitName(row.name, info.name or "", Shelf.NAME, room, inline and 31 or 29)
        row.name:SetTextColor(RGB(tone))
        if e.words and one and info.name then row.name:SetText(highlight(info.name, tone, e.words)) end
        row.wait:SetShown(info.name == nil)
        row.name:ClearAllPoints()
        row.sub:ClearAllPoints()
        local under = ""
        if not inline then
            while #bits > 1 and not fit(row.sub, table.concat(bits, FDJ.Paint(C.dim, DOT)), 11, 10, room) do table.remove(bits) end
            under = table.concat(bits, FDJ.Paint(C.dim, DOT))
            fit(row.sub, under, 11, 8, room)
        else
            row.sub:SetText("")
        end
        if under ~= "" then
            row.name:SetPoint("TOPLEFT", x, one and -(math.floor((e.h - 28) / 2)) or -2)
            row.sub:SetPoint("BOTTOMLEFT", x, one and math.floor((e.h - 28) / 2) or 3)
        else
            row.name:SetPoint("LEFT", x, 0)
        end
        for _, key in ipairs({ "slot", "kindText", "level", "need", "from", "where" }) do row[key]:Hide() end
        local function cell(key, text, big, least)
            local c = at[key == "kindText" and "kind" or key]
            if not c then return end
            local fs = row[key]
            fs:ClearAllPoints()
            fs:SetPoint("LEFT", row, "LEFT", c.x, 0)
            fit(fs, text or "", big or 12, least or 9, c.w)
            fs:Show()
        end
        cell("slot", slot)
        cell("kindText", kind)
        cell("level", (info.level or "") .. (info.up and FDJ.Paint(C.good, "  +" .. info.up) or ""))
        if at.need then
            if hit.trade then
                local level = hit.sec.level
                cell("need", level and FDJ.Paint(In.STANDING_TONE[level] or C.text, In.standingLabel(level)) or FDJ.Paint(C.dim, "—"))
            else
                cell("need", In.needText(entryOf(hit)) or In.needFromItem(id) or "")
            end
        end
        if at.from then
            local s = e.src
            cell("from", s and s.what or (e.line or Tr("Source not known yet")), 12, 9)
            row.from:SetTone(s and C.text or C.dim)
            local where = s and s.where
            local more = (e.more or 0) > 0 and FDJ.Paint(C.dim, (where and DOT or "") .. Tr("+%d more"):format(e.more)) or ""
            if (where and where ~= "") or more ~= "" then
                row.from:SetPoint("LEFT", row, "LEFT", at.from.x, 8)
                row.where:ClearAllPoints()
                row.where:SetPoint("LEFT", row, "LEFT", at.from.x, -8)
                if not fit(row.where, (where or "") .. more, 11, 9, at.from.w) then fit(row.where, where or "", 11, 8, at.from.w) end
                row.where:Show()
            end
        end
        hidePrice(row)
        row.back:Hide()
        row.bar:Hide()
        local v = at.value
        row.value:SetText("")
        if v and e.price then
            placePrice(row, hit, e.st, "RIGHT", v.x + v.w - e.w, 0)
        elseif v then
            local odds = (hit.sec.odds and hit.sec.odds[id]) or (e.src and e.src.chance)
            row.value:ClearAllPoints()
            row.value:SetWidth(0)
            row.value:SetPoint("RIGHT", row, "LEFT", v.x + v.w, 0)
            if e.mine and info.owned then
                row.value:SetText(FDJ.Paint(C.good, Tr("Owned")))
            elseif odds then
                row.value:SetText(FDJ.Paint(odds >= 15 and C.white or C.text, FDJ.DropPercent(odds) .. "%"))
                if v.w >= 120 then
                    row.back:ClearAllPoints()
                    row.back:SetPoint("RIGHT", row, "LEFT", v.x + v.w - 52, 0)
                    row.back:Show()
                    row.bar:ClearAllPoints()
                    row.bar:SetPoint("LEFT", row.back, "LEFT", 0, 0)
                    row.bar:SetWidth(math.max(2, 72 * math.min(1, odds / 100)))
                    row.bar:SetColorTexture(RGB(C.accent, odds >= 15 and 1 or 0.7))
                    row.bar:Show()
                end
            elseif e.dash then
                row.value:SetText(FDJ.Paint(C.dim, "—"))
            end
        end
    end,
}

local marks = { [4] = "icon-flag", [5] = "ui-party", [6] = "icon-shield", [7] = "icon-star", [8] = "da-i-crown" }
function View.StandingMark(tex, sec, tone, locked)
    Kit.Crisp(tex, marks[sec.level] or "icon-unlock", 17)
    tex:SetVertexColor(tone[1], tone[2], tone[3], locked and 0.65 or 1)
    tex:Show()
end

local function dressFace(h, e, size)
    local sec, from = e.sec or {}, e.list
    h.face:Hide()
    h.icon:Hide()
    h.dot:Hide()
    Addon.UIKit.Crop(h.icon)
    local face = sec.face or (from and not sec.trash and not sec.boss and In.lastFace(from))
    local raid = (sec.boss and sec.icon) or (from and from.raid and In.raidIcon(from))
    h.face:SetSize(size, size)
    h.icon:SetSize(size - 2, size - 2)
    if face or sec.trash then
        h.face:SetCreature(face, sec.trash and FDJ.TRASH_ICON or nil)
        h.face.ring:SetVertexColor(RGB(sec.rare and C.info or C.border))
        h.face:Show()
    elseif raid then
        h.icon:SetTexture(raid)
        h.icon:SetTexCoord(0, 1, 0, 1)
        h.icon:Show()
    elseif sec.level or sec.standing then
        local locked = sec.level and e.st and e.st.level < sec.level
        local tone = sec.level and (In.STANDING_TONE[sec.level] or C.text) or C.muted
        View.StandingMark(h.dot, sec, tone, locked)
    else
        local id = sec.items and sec.items[1]
        h.icon:SetTexture(sec.icon or (sec.set and In.setIcon(sec)) or (from and (In.listIcon(from) or In.catIcon(e.cat))) or (id and C_Item.GetItemIconByID(id)) or 134400)
        h.icon:Show()
    end
end
local function faceParts(h)
    h.icon = h:CreateTexture(nil, "ARTWORK")
    h.face = Kit.Portrait(h, 28)
    h.face:EnableMouse(false)
    h.icon:SetPoint("CENTER", h.face)
    h.dot = h:CreateTexture(nil, "ARTWORK")
    h.dot:SetPoint("CENTER", h.face)
end
local function wirePlace(h)
    function h:Enter()
        self.hot, self.hotKey = true, self.entry and self.entry.key
        if not (self.entry and self.entry.onClick) then return end
        self.hl:SetColorTexture(1, 1, 1, 0.05)
        self.chev:SetVertexColor(RGB(C.accent))
    end
    function h:Leave()
        self.hot, self.hotKey = nil, nil
        self.hl:SetColorTexture(1, 1, 1, 0)
        self.chev:SetVertexColor(RGB(C.muted))
    end
    h:SetScript("OnEnter", h.Enter)
    h:SetScript("OnLeave", h.Leave)
    h:SetScript("OnClick", function(self) if self.entry and self.entry.onClick then self.entry.onClick() end end)
end

KINDS.band = {
    make = function(parent)
        local h = CreateFrame("Button", nil, parent)
        h.hl = Kit.Fill(h, C.white, 0, "BACKGROUND", 1)
        faceParts(h)
        h.face:SetPoint("LEFT", 4, 0)
        h.name = Kit.Text(h, 13, C.white)
        h.meta = Kit.Text(h, 11, C.muted)
        h.right = Kit.Text(h, 11, C.muted, "RIGHT")
        h.chev = h:CreateTexture(nil, "OVERLAY")
        Kit.Crisp(h.chev, "fc:icon-chevron-right", 10)
        h.chev:SetPoint("RIGHT", -10, 0)
        h.chev:SetVertexColor(RGB(C.muted))
        h.line = Kit.Line(h, "BOTTOM", C.borderDim, 0.9)
        wirePlace(h)
        return h
    end,
    dress = function(h, e)
        dressFace(h, e, 26)
        h.chev:SetShown(e.onClick ~= nil)
        Kit.Crisp(h.chev, e.fold and not e.closed and "icon-chevron-down" or "icon-chevron-right", 10)
        h.right:ClearAllPoints()
        h.right:SetPoint("RIGHT", e.onClick and -28 or -8, 0)
        h.right:SetText(e.right or "")
        local tone = e.sec and e.sec.level and In.STANDING_TONE[e.sec.level] or C.white
        h.name:SetTone(tone)
        h.meta:SetText(e.meta or "")
        local metaW = math.ceil(h.meta:GetStringWidth() or 0)
        local room = e.w - 42 - 14 - metaW - math.ceil(h.right:GetStringWidth() or 0) - 40
        local one = fitName(h.name, e.title or "", 13, math.max(60, room))
        h.name:ClearAllPoints()
        h.name:SetPoint("LEFT", 42, 0)
        h.meta:ClearAllPoints()
        if one then h.meta:SetPoint("LEFT", h.name, "RIGHT", 12, 0) else h.meta:SetPoint("LEFT", h, "LEFT", 42 + math.max(60, room) + 12, 0) end
    end,
}
KINDS.place = {
    make = function(parent)
        local h = CreateFrame("Button", nil, parent)
        Kit.Fill(h, C.panel, 0.9)
        Kit.Edge(h, C.border)
        h.hl = Kit.Fill(h, C.white, 0, "BACKGROUND", 1)
        faceParts(h)
        h.face:SetPoint("LEFT", 8, 0)
        h.name = Kit.Text(h, 13, C.white)
        h.meta = Kit.Text(h, 11, C.muted)
        h.chev = h:CreateTexture(nil, "OVERLAY")
        Kit.Crisp(h.chev, "fc:icon-chevron-right", 10)
        h.chev:SetPoint("RIGHT", -10, 0)
        h.chev:SetVertexColor(RGB(C.muted))
        wirePlace(h)
        return h
    end,
    dress = function(h, e)
        dressFace(h, e, 36)
        local room = e.w - 54 - 28
        local one = fitName(h.name, e.title or "", 13, room)
        h.name:SetTone(e.sec and e.sec.level and In.STANDING_TONE[e.sec.level] or C.white)
        h.name:ClearAllPoints()
        h.name:SetPoint("TOPLEFT", 54, one and -11 or -5)
        fit(h.meta, e.meta or "", 11, 8, room)
        h.meta:ClearAllPoints()
        h.meta:SetPoint("TOPLEFT", 54, one and -31 or -34)
    end,
}
KINDS.label = {
    make = function(parent)
        local h = CreateFrame("Frame", nil, parent)
        h.text = Kit.Text(h, 12, C.accent)
        h.text:SetPoint("BOTTOMLEFT", 1, 7)
        h.count = Kit.Text(h, 11, C.muted)
        h.count:SetPoint("LEFT", h.text, "RIGHT", 8, 0)
        return h
    end,
    dress = function(h, e)
        h.text:SetText(e.text)
        h.count:SetText(e.count or "")
    end,
}
KINDS.line = {
    make = function(parent)
        local h = CreateFrame("Frame", nil, parent)
        h.bg = Kit.Fill(h, C.field, 0.75)
        Kit.Edge(h, C.borderDim)
        h.pill = Kit.Text(h, 13, C.white, "CENTER")
        h.pill:SetPoint("LEFT", 0, 0)
        h.pill:SetWidth(40)
        h.rule = h:CreateTexture(nil, "ARTWORK")
        Addon.UIKit.PixelLine(h.rule, true)
        h.rule:SetPoint("TOPLEFT", 40, -7)
        h.rule:SetPoint("BOTTOMLEFT", 40, 7)
        Kit.Paint(h.rule, C.borderDim)
        h.text = Kit.Text(h, 12, C.text)
        h.text:SetWordWrap(true)
        h.text:SetSpacing(3)
        return h
    end,
    dress = function(h, e)
        local tone = e.got and C.good or e.text and C.text
        h.pill:SetShown(e.pill ~= nil)
        h.rule:SetShown(e.pill ~= nil)
        h.pill:SetText(e.pill or "")
        h.pill:SetTone(e.got and C.good or C.muted)
        h.text:ClearAllPoints()
        h.text:SetPoint("LEFT", e.pill and 52 or 12, 0)
        h.text:SetWidth(e.w - (e.pill and 64 or 24))
        h.text:SetText(e.text)
        h.text:SetTone(tone)
    end,
}
KINDS.cell = {
    make = function(parent)
        local c = Kit.ItemIcon(parent, 36)
        c:SetFrameLevel(parent:GetFrameLevel() + 4)
        c.odds = Kit.Text(c, 11, C.text, "CENTER")
        c.odds:SetPoint("TOP", c, "BOTTOM", 0, -3)
        c.glow = CreateFrame("Frame", nil, c)
        c.glow:SetPoint("TOPLEFT", -2, 2)
        c.glow:SetPoint("BOTTOMRIGHT", 2, -2)
        Kit.Edge(c.glow, C.white)
        c.hl = c:CreateTexture(nil, "ARTWORK", nil, 3)
        c.hl:SetAllPoints(c.icon)
        c.hl:SetColorTexture(1, 1, 1, 0)
        c.tick = Kit.Tick(c, 13)
        c.tick:SetPoint("TOPRIGHT", 3, 3)
        c.star = Kit.Mark(c, 13, "gui-star", C.amber)
        c.star:SetPoint("TOPLEFT", -3, 3)
        wireItem(c, function(self, on) self.hl:SetColorTexture(1, 1, 1, on and 0.16 or 0) end)
        return c
    end,
    dress = function(c, e)
        local id = e.hit.id
        local info = { tex = select(5, In.instant(id)), quality = select(3, C_Item.GetItemInfo(id)), owned = In.owns(id) }
        if not info.quality then
            In.whenLoaded(id)
            info.quality = Codex.Quality and Codex.Quality[id]
        end
        dressIcon(c, id, info)
        dressStar(c, id)
        local odds = e.odds and e.hit.sec.odds and e.hit.sec.odds[id]
        c.odds:SetText(odds and (FDJ.DropPercent(odds) .. "%") or "")
        c.glow:SetShown(e.flash or (View.inspected ~= nil and View.inspected == e.hit) or false)
    end,
}

KINDS.pile = {
    make = function(parent)
        local c = Kit.ItemIcon(parent, 36)
        c:SetFrameLevel(parent:GetFrameLevel() + 4)
        c.hl = c:CreateTexture(nil, "ARTWORK", nil, 3)
        c.hl:SetAllPoints(c.icon)
        c.hl:SetColorTexture(1, 1, 1, 0)
        c.back = c:CreateTexture(nil, "ARTWORK", nil, 5)
        c.back:SetColorTexture(0, 0, 0, 0.78)
        c.back:SetPoint("BOTTOMRIGHT", -1, 1)
        c.back:SetHeight(14)
        c.count = Kit.Text(c, 11, C.white, "CENTER")
        c.count:SetPoint("CENTER", c.back, "CENTER", 0.5, 0)
        function c:Enter()
            self.hot, self.hotKey = true, self.entry and self.entry.key
            self.hl:SetColorTexture(1, 1, 1, 0.16)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(Tr("Recipes"), 1, 1, 1)
            for _, hit in ipairs(self.entry.hits) do
                local quality = select(3, C_Item.GetItemInfo(hit.id)) or (Codex.Quality and Codex.Quality[hit.id])
                local q = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality] or { r = 1, g = 1, b = 1 }
                GameTooltip:AddLine(In.nameOf(hit.id) or "", q.r, q.g, q.b)
            end
            GameTooltip:Show()
        end
        function c:Leave()
            self.hot, self.hotKey = nil, nil
            self.hl:SetColorTexture(1, 1, 1, 0)
            Kit.HideTip()
        end
        c:SetScript("OnEnter", c.Enter)
        c:SetScript("OnLeave", c.Leave)
        c:SetScript("OnClick", function(self) if self.entry then self.entry.onClick() end end)
        return c
    end,
    dress = function(c, e)
        local id = e.hits[1].id
        dressIcon(c, id, { tex = select(5, In.instant(id)), quality = select(3, C_Item.GetItemInfo(id)) or (Codex.Quality and Codex.Quality[id]) })
        c.itemID = nil
        c.count:SetText(#e.hits)
        c.back:SetWidth(math.ceil(c.count:GetStringWidth() or 12) + 6)
    end,
}

local function gridColumns(width, least)
    return math.max(1, math.floor((width + GAP) / (least + GAP)))
end

local Page = {}
Page.__index = Page
function Page.New(width) return setmetatable({ list = {}, y = 0, width = width, shown = 0 }, Page) end
function Page:Add(kind, x, y, w, h, e)
    e = e or {}
    e.kind, e.x, e.y, e.w, e.h = kind, x, y, w, h
    self.list[#self.list + 1] = e
    return e
end
function Page:Space(n) if self.y > 0 then self.y = self.y + n end end
function Page:Label(text, n)
    self:Add("label", 0, self.y, self.width, LABEL_H, { text = text, count = n })
    self.y = self.y + LABEL_H
end
function Page:Band(e)
    self:Space(10)
    self:Add("band", 0, self.y, self.width, BAND_H, e)
    self.y = self.y + BAND_H + GAP
end
function Page:Grid(kind, entries, cols, height)
    local w = math.floor((self.width - (cols - 1) * GAP) / cols)
    for i, e in ipairs(entries) do
        self:Add(kind, ((i - 1) % cols) * (w + GAP), self.y + math.floor((i - 1) / cols) * (height + GAP), w, height, e)
    end
    self.y = self.y + math.ceil(#entries / cols) * (height + GAP)
end
function Page:Names(entries, cols, height, across)
    local w = Shelf.ColumnWidth(self.width, cols)
    local rows = math.ceil(#entries / cols)
    for i, e in ipairs(entries) do
        local c, r = math.floor((i - 1) / rows), (i - 1) % rows
        if across then c, r = (i - 1) % cols, math.floor((i - 1) / cols) end
        self:Add("card", c * (w + COL_GAP), self.y + r * height, w, height, e)
    end
    self.y = self.y + rows * height
end
function Page:Done()
    table.sort(self.list, function(a, b)
        if a.y ~= b.y then return a.y < b.y end
        return a.x < b.x
    end)
    return self.list, math.max(1, self.y)
end
View.Page = Page

local function idOf(hit) return hit.id end
local function byKind(hits) return Shelf.Sorted(hits, idOf) end
local function sortKey(hit, key)
    local id = hit.id
    if key == "name" then return (In.nameOf(id) or ""):lower() end
    if key == "slot" then return In.SLOT_ORDER[Loot.Slot(id)] or 99 end
    if key == "kind" then
        if hit.trade then return Tr(hit.trade):lower() end
        local _, _, sub, loc, _, cid, family = In.instant(id)
        return (Loot.Kind(id, loc, sub, cid, family) or ""):lower()
    end
    if key == "level" then
        local _, _, _, lvl, _, _, _, _, loc = C_Item.GetItemInfo(id)
        loc = loc or Loot.Slot(id)
        return (loc and loc ~= "" and not Loot.tokens[id] and lvl) or 0
    end
    if key == "from" then
        if not hit.go and hit.cat then Codex.Find.Resolve(hit) end
        return ((hit.src and hit.src.what) or hit.from or ""):lower()
    end
    local sec, e = hit.sec, entryOf(hit)
    if key == "need" then return hit.trade and (hit.sec.level or 0) or In.needLevel(e) or In.rankOrder(e, id) end
    if key == "value" then
        if sec.odds then return sec.odds[id] or 0 end
        if hit.src and hit.src.chance then return hit.src.chance end
        return In.priceValue(e)
    end
    return 0
end
local function sortHits(hits, mode, choice)
    local s = choice or In.saved().sort[mode]
    if not s then return hits end
    local keyed = {}
    for i, h in ipairs(hits) do keyed[i] = { h = h, k = sortKey(h, s.key), i = i } end
    table.sort(keyed, function(a, b)
        if a.k == b.k then return a.i < b.i end
        if type(a.k) ~= type(b.k) then return tostring(a.k) < tostring(b.k) end
        if s.desc then return a.k > b.k end
        return a.k < b.k
    end)
    local out = {}
    for i, k in ipairs(keyed) do out[i] = k.h end
    return out
end
View.Sort = sortHits

local costSig = setmetatable({}, { __mode = "k" })
local function signature(e)
    if not e then return "" end
    local hit = costSig[e]
    if hit then return hit end
    local parts = { tostring(e[4] or 0) }
    for _, c in ipairs(e[5] or {}) do parts[#parts + 1] = tostring(c[4] or c[1]) .. "x" .. tostring(c[2]) end
    for _, it in ipairs(e[6] or {}) do parts[#parts + 1] = it[1] .. "=" .. it[2] end
    hit = table.concat(parts, ";")
    costSig[e] = hit
    return hit
end
local sizes, stamp = setmetatable({}, { __mode = "k" }), nil
function View.Size(sec)
    if stamp ~= (ui.stamp or 0) then
        stamp = ui.stamp or 0
        wipe(sizes)
    end
    local n = sizes[sec]
    if n then return n end
    n = 0
    for _, s in ipairs(sec.sub or { sec }) do
        local seen = {}
        for _, id in ipairs(s.items or {}) do
            if not (In.dead[id] or Codex.IsGone(id)) and In.exists(id) then
                local name = In.nameOf(id)
                local key = name and name .. "|" .. signature(entryOf({ id = id, sec = s })) or id
                if not seen[key] then seen[key] = true n = n + 1 end
            end
        end
    end
    sizes[sec] = n
    return n
end
function View.Keep(hit, only, seen, counts)
    local id = hit.id
    if In.dead[id] or Codex.IsGone(id) or not In.exists(id) then counts.gone = counts.gone + 1 return false end
    if (only and not (In.usableByMe(id) and Codex.ClassFits(id))) or not In.slotFits(id) or (ui.wishOnly and not isWished(id)) then
        counts.filtered = counts.filtered + 1
        return false
    end
    local name = In.nameOf(id)
    if name and seen then
        local key = name .. "|" .. signature(entryOf(hit))
        if seen[key] then return false end
        seen[key] = true
    end
    return true
end

local function cardsOf(hits, ctx, extra)
    local out = {}
    for i, hit in ipairs(hits) do
        local e = { hit = hit, st = ctx.st, price = ctx.price, dash = ctx.odds, flash = ctx.flash == hit.id or nil }
        if extra then extra(e, hit) end
        out[i] = e
    end
    return out
end
local function goSection(si) return function() In.chooseSection(si) end end

local function standingNote(sec, st)
    if not (sec and sec.level and st) then return nil end
    if st.level >= sec.level then return FDJ.Paint(C.good, Tr("Reputation requirement met")) end
    if st.level == sec.level - 1 and st.max and st.max > 0 then
        return FDJ.Paint(C.warn, Tr("%s to go"):format(In.num(math.max(0, st.max - (st.value or 0)))))
    end
    return FDJ.Paint(C.muted, Tr("You need %s"):format(In.standingLabel(sec.level)))
end
local function rankNote(sec)
    if not (sec and sec.rank) then return nil end
    local mine = Codex.MyRank()
    local names = Codex.RankNames[In.mySide()] or Codex.RankNames.Alliance
    if mine and mine < sec.rank[1] then return FDJ.Paint(C.warn, Tr("You need %s"):format(names[sec.rank[1]])) end
    if mine and mine >= sec.rank[2] then return FDJ.Paint(C.good, Tr("Rank requirement met")) end
    return sec.span
end
View.StandingNote = standingNote

local function band(page, g, ctx, which)
    local canFold = g.top and g.top.sub and g.sec.title
    local fold, action
    if canFold then
        fold = which .. ":" .. g.hits[1].si .. ":" .. g.sec.key
        action = function()
            ui.folds = ui.folds or {}
            ui.folds[fold] = not ui.folds[fold] or nil
            Codex.Refresh()
        end
    else
        action = g.onClick or (which == 0 and ctx.list and goSection(g.hits[1].si)) or nil
    end
    local closed = fold and ui.folds and ui.folds[fold]
    page:Band({ sec = g.sec, list = g.list, cat = g.cat, title = g.title or Codex.SecTitle(g.sec), st = ctx.st,
        right = which == 0 and (standingNote(g.sec, ctx.st) or rankNote(g.top)) or nil, fold = fold, closed = closed, onClick = action })
    return closed
end

local function oneSource(page, hits, ctx, room)
    local lay = Shelf.Lay(hits, idOf, page.width, room, compact)
    for _, l in ipairs(lay.labels) do page:Add("label", l.x + 3, page.y + l.y, lay.w - 3, LABEL_H, { text = Tr(l.text), count = l.count }) end
    for _, r in ipairs(lay.rows) do
        local e = cardsOf({ r.e }, ctx)[1]
        page:Add("card", r.x, page.y + r.y, lay.w, ROW_H, e)
    end
    page.y = page.y + lay.height
end
function View.Names(page, groups, ctx, which, room)
    local many = #groups > 1
    for _, g in ipairs(groups) do
        if #g.hits > 0 then
            page.shown = page.shown + #g.hits
            local closed = many and (g.title or g.sec.title) and band(page, g, ctx, which)
            if closed then
                page.y = page.y - GAP
            elseif not many and not ctx.price then
                oneSource(page, g.hits, ctx, room)
            else
                local tall = false
                if ctx.price and not g.sec.level and not ctx.favor then
                    for _, h in ipairs(g.hits) do
                        local e = entryOf(h)
                        if (e and (e[3] or 0) > 0) or In.needLevel(e) or (Codex.Ranks and Codex.Ranks[h.id]) then tall = true break end
                    end
                end
                local height = tall and TALL_H or ROW_H
                local cols, most = Shelf.Columns(page.width, ctx.price and 300 or NAME_W)
                if many and not ctx.price then cols = most end
                while cols < most and math.ceil(#g.hits / cols) * height > room do cols = cols + 1 end
                local hits = ctx.price and g.hits or byKind(g.hits)
                page:Names(cardsOf(hits, ctx, function(e) e.needs = tall end), cols, height, ctx.favor or math.ceil(#hits / cols) * height > room)
            end
            page:Space(4)
        end
    end
end

local COLUMN = { slot = "Slot", kind = "Type", level = "Item level", need = "Needs", from = "Source" }
function View.Columns(mode, width, ctx)
    local cols = {}
    if mode == "set" then
        if width >= 740 then cols[#cols + 1] = { "slot", 84 } cols[#cols + 1] = { "kind", 90 } end
        cols[#cols + 1] = { "from", math.floor(width * (width >= 740 and 0.32 or 0.4)) }
        if ctx.odds then cols[#cols + 1] = { "value", 66, Tr("Chance"), true } end
    elseif mode == "found" then
        cols[#cols + 1] = { "from", math.floor(width * 0.34) }
        cols[#cols + 1] = { "value", ctx.price and 160 or 66, ctx.price and (ctx.odds and Tr("Chance or price") or Tr("Price")) or Tr("Chance"), true }
    elseif mode == "favor" then
        cols[#cols + 1] = { "kind", 126, Tr("Profession") }
        cols[#cols + 1] = { "need", 116, Tr("Standing") }
        cols[#cols + 1] = { "value", 100, Tr("Price") }
    elseif mode == "vendor" then
        if width >= (ctx.need and 930 or 790) then cols[#cols + 1] = { "slot", 84 } cols[#cols + 1] = { "kind", 130 } cols[#cols + 1] = { "level", 80, nil, true } end
        if ctx.need then cols[#cols + 1] = { "need", width >= 760 and 130 or 110 } end
        cols[#cols + 1] = { "value", 160, Tr("Price") }
    else
        if width >= 600 then cols[#cols + 1] = { "slot", 90 } cols[#cols + 1] = { "kind", 130 } end
        cols[#cols + 1] = { "level", 80, nil, true }
        if ctx.odds then cols[#cols + 1] = { "value", width >= 700 and 136 or 62, Tr("Chance"), true } end
    end
    local at, x = {}, width - 12
    for i = #cols, 1, -1 do
        local c = cols[i]
        x = x - c[2]
        at[c[1]] = { x = x, w = c[2] }
        c.x, c.label = x, c[3] or Tr(COLUMN[c[1]] or "")
        x = x - 16
    end
    return cols, at, x
end
function View.Rows(page, groups, ctx, which, mode)
    local cols, at, edge = View.Columns(mode, page.width, ctx)
    local tall = mode == "set" or mode == "found"
    local height = (at.slot or mode == "favor") and not tall and 38 or 48
    local icon = height >= 44 and 34 or 28
    for _, g in ipairs(groups) do
        if #g.hits > 0 then
            page.shown = page.shown + #g.hits
            local closed
            if g.loose then
                if #groups > 1 then page:Label(g.sec.title, #g.hits) end
            elseif #groups > 1 and (g.title or g.sec.title) then
                closed = band(page, g, ctx, which)
                page.y = page.y - GAP
            end
            for i, hit in ipairs(closed and {} or sortHits(g.hits, mode)) do
                local e = page:Add("row", 0, page.y, page.width, height, { hit = hit, at = at, room = edge - 10 - icon - 10, st = ctx.st, odd = i % 2 == 0,
                    price = ctx.price and (mode ~= "found" or hit.list and hit.list.vendors) and true or nil, dash = ctx.odds, mine = mode == "set",
                    flash = ctx.flash == hit.id or nil, words = ctx.words })
                if ctx.dress then ctx.dress(e, hit) end
                page.y = page.y + height
            end
            page.y = page.y + 6
        end
    end
    return cols
end

local function folded(hits)
    local books, out = {}, {}
    for _, hit in ipairs(hits) do if Shelf.Kind(hit.id) == 5 then books[#books + 1] = hit end end
    if #books < 4 then return hits end
    for _, hit in ipairs(hits) do
        if Shelf.Kind(hit.id) ~= 5 then out[#out + 1] = hit
        elseif hit == books[1] then out[#out + 1] = { all = books } end
    end
    return out
end
function View.Icons(page, groups, ctx, which, panel)
    local width = page.width
    local single = which > 0 or #groups == 1
    local size, gap = 42, 10
    local first, picked
    local function per() return math.max(1, math.floor((width - 2 + gap) / (size + gap))) end
    if panel then
        size, gap = math.max(36, math.min(44, math.floor((width - 84) / 9))), 9
    elseif not single then
        local best
        gap = 5
        for _, g in ipairs(groups) do g.cells = folded(byKind(g.hits)) end
        for try = 38, 30, -1 do
            local fits, lines = math.max(1, math.floor((width - 2 + gap) / (try + gap))), 0
            for _, g in ipairs(groups) do lines = lines + math.ceil(#g.cells / fits) end
            if not best or lines < best then best, size = lines, try end
        end
    end
    local function cells(hits, y)
        local under = single and ctx.odds and 17 or 0
        local n = per()
        for i, hit in ipairs(hits) do
            local x, at = 2 + ((i - 1) % n) * (size + gap), y + math.floor((i - 1) / n) * (size + under + gap)
            local e = hit.all and page:Add("pile", x, at, size, size, { hits = hit.all, onClick = goSection(hit.all[1].si), key = "pile:" .. tostring(hit.all[1].sec.title) })
                or page:Add("cell", x, at, size, size, { hit = hit, odds = under > 0, flash = ctx.flash == hit.id or nil })
            if panel then
                e.pick = function() View.Inspect(hit) end
                first = first or hit
                if hit.id == (ctx.flash or (View.inspected and View.inspected.id)) then picked = hit end
            end
        end
        return math.ceil(#hits / n) * (size + under + gap) - gap
    end
    for _, g in ipairs(groups) do
        if #g.hits > 0 then
            page.shown = page.shown + #g.hits
            if single and #groups == 1 then
                local parts = Shelf.Split(g.hits, idOf)
                for _, p in ipairs(parts) do
                    if #parts > 1 then page:Space(PART_GAP) page:Label(Tr(p.name), #p) end
                    page.y = page.y + 4
                    page.y = page.y + cells(p, page.y)
                end
            else
                page:Band({ sec = g.sec, title = g.title or Codex.SecTitle(g.sec), meta = count(#g.hits), st = ctx.st, onClick = which == 0 and goSection(g.hits[1].si) or nil })
                page.y = page.y + cells(g.cells, page.y) + 6
            end
        end
    end
    return picked or first
end

local function inspector(t)
    local p = CreateFrame("Frame", nil, t)
    p:SetPoint("TOPRIGHT", -10, -(HEAD_H + 10))
    p:SetPoint("BOTTOMRIGHT", -10, 10)
    Kit.Fill(p, C.field, 0.75)
    Kit.Edge(p, C.borderDim)
    p.scroll = Kit.Scroller(p)
    p.scroll:SetPoint("TOPLEFT", 14, -13)
    p.scroll:SetPoint("BOTTOMRIGHT", -4, 48)
    p.worn = CreateFrame("Frame", nil, p)
    p.worn:SetPoint("BOTTOMLEFT", 14, 48)
    p.worn:SetPoint("BOTTOMRIGHT", -16, 48)
    Kit.Line(p.worn, "TOP", C.borderDim)
    p.worn.title = Kit.Text(p.worn, 12, C.accent)
    p.worn.title:SetPoint("TOPLEFT", 0, -11)
    p.worn.title:SetText("Equipped")
    p.worn.rows = Kit.Pool(function()
        local f = Kit.Text(p.worn, 12, C.text)
        f:SetWordWrap(true)
        return f
    end)
    local inner = p.scroll.content
    p.icon = richIcon(inner, 42)
    p.icon:SetPoint("TOPLEFT", 3, -4)
    p.name = Kit.Text(inner, 15, C.white)
    p.name:SetPoint("TOPLEFT", 56, -3)
    p.name:SetWordWrap(true)
    p.meta = Kit.Text(inner, 12, C.muted)
    p.meta:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -4)
    p.meta:SetWordWrap(true)
    p.lines = Kit.Pool(function()
        local f = Kit.Text(inner, 12, C.text)
        f:SetWordWrap(true)
        return f
    end)
    p.rule = inner:CreateTexture(nil, "BORDER")
    Addon.UIKit.PixelLine(p.rule, false)
    Kit.Paint(p.rule, C.borderDim)
    p.wish = Kit.Button(p, "Add to wishlist", 136, 27, function() if p.id then toggleWish(p.id) end end)
    p.wish:SetPoint("BOTTOMLEFT", 12, 11)
    p.preview = Kit.Button(p, "Preview", 90, 27, function() if p.id then FDJ.PreviewItem(p.id) end end)
    p.preview:SetPoint("BOTTOMRIGHT", -12, 11)
    return p
end
local function dressWorn(p, loc, level, width)
    p.worn.rows:Reset()
    local y = 30
    for _, index in ipairs(loc and GetInventoryItemLink and In.INV_SLOTS[loc] or {}) do
        local link = GetInventoryItemLink("player", index)
        if link and not In.secret(link) then
            local label, _, quality, _, _, _, _, _, wornLoc = C_Item.GetItemInfo(link)
            if label and (loc ~= "INVTYPE_WEAPON" or index ~= 17 or wornLoc == "INVTYPE_WEAPON" or wornLoc == "INVTYPE_WEAPONOFFHAND") then
                local c = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
                local lvl = In.wornLevel(index)
                local diff = level and lvl and level - lvl
                local f = p.worn.rows:Get()
                f:SetPoint("TOPLEFT", 0, -y)
                f:SetWidth(width)
                f:SetTone(c and { c.r, c.g, c.b } or C.text)
                f:SetText((lvl and (lvl .. "   ") or "") .. label .. (diff and diff ~= 0 and FDJ.Paint(diff > 0 and C.good or C.bad, ("  (%+d)"):format(diff)) or ""))
                y = y + math.ceil(f:GetStringHeight() or 0) + 5
            end
        end
    end
    local on = y > 30
    p.worn:SetShown(on)
    p.worn:SetHeight(y + 4)
    p.scroll:SetPoint("BOTTOMRIGHT", -4, on and 48 + y + 10 or 48)
end
function View.Inspect(hit)
    local t = ui.table
    local p = t.inspector
    if not (p and p:IsShown() and hit) then return end
    local id = hit.id
    if id ~= p.id then p.scroll:To(0) end
    p.id = id
    View.inspected = hit
    for e, frame in pairs(t.flow.live) do if frame.glow then frame.glow:SetShown(e.hit == hit) end end
    local width = math.max(120, p:GetWidth() - 30)
    p.scroll.content:SetWidth(width)
    p.lines:Reset()
    local info = lookup(id)
    local tone = dressIcon(p.icon, id, info)
    dressStar(p.icon, id)
    p.name:SetWidth(width - 56)
    p.name:SetTone(tone)
    p.name:SetText(info.name or "")
    p.meta:SetWidth(width - 56)
    local slot, typ = Loot.Details(id, info.loc, info.kind, info.class, info.family)
    local token = Loot.tokens[id]
    local parts = {}
    if info.level then parts[#parts + 1] = Tr("Item level") .. " " .. info.level end
    if slot then parts[#parts + 1] = slot end
    if token and typ then parts[#parts + 1] = typ end
    if hit.sec.given and hit.sec.given[id] then parts[#parts + 1] = FDJ.Paint("quest", Tr("Quest reward")) end
    local odds = hit.sec.odds and hit.sec.odds[id]
    if odds then parts[#parts + 1] = FDJ.Paint(C.white, FDJ.DropPercent(odds) .. "%") end
    p.meta:SetText(table.concat(parts, FDJ.Paint(C.dim, DOT)))
    local y = math.max(50, math.ceil((p.name:GetStringHeight() or 0) + (p.meta:GetStringHeight() or 0)) + 8) + 12
    p.rule:SetPoint("TOPLEFT", 0, -y)
    p.rule:SetWidth(width)
    y = y + 11
    local function line(text, colour, gap, before)
        y = y + (before or 0)
        local f = p.lines:Get()
        f:SetPoint("TOPLEFT", 0, -y)
        f:SetWidth(width)
        f:SetTone(colour or C.text)
        f:SetText(text)
        y = y + math.ceil(f:GetStringHeight() or 0) + (gap or 5)
    end
    local topLine = type(ITEM_MIN_LEVEL) == "string" and ITEM_MIN_LEVEL:format(TOP_LEVEL) or nil
    if C_Item.GetItemInfo(id) and C_TooltipInfo and C_TooltipInfo.GetItemByID and not InCombatLockdown() then
        local ok, data = pcall(C_TooltipInfo.GetItemByID, id)
        if ok and type(data) == "table" and data.lines then
            for i = 2, #data.lines do
                local l = data.lines[i]
                local a, b, colour = l.leftText, l.rightText, l.leftColor
                if type(a) == "string" and not In.secret(a) and a:find("%S") and a ~= ("Item Level " .. tostring(info.level)) and a ~= topLine and
                    (a ~= slot or (type(b) == "string" and not In.secret(b) and b ~= "")) then
                    if type(b) == "string" and not In.secret(b) and b ~= "" then a = a .. "    " .. b end
                    local c
                    if colour and not In.secret(colour.r) and not In.secret(colour.g) and not In.secret(colour.b) and colour.r then
                        if colour.g > 0.9 and colour.r < 0.1 then c = C.good
                        elseif colour.r < 1 or colour.g < 1 or colour.b < 1 then c = { colour.r, colour.g, colour.b } end
                    end
                    line(a, c)
                end
            end
        end
    elseif InCombatLockdown() then
        In.paintLater()
    end
    if #p.lines.used == 0 and typ and not token then line(typ) end
    dressWorn(p, not token and info.loc or nil, info.level, width)
    p.scroll:SetContentHeight(y)
    p.wish:SetShown(FDJ.Runs and FDJ.Runs.ToggleWish ~= nil or false)
    p.wish:SetLabel(isWished(id) and "Remove from wishlist" or "Add to wishlist")
    local look = not token and In.INV_SLOTS[info.loc] ~= nil and FDJ.PreviewItem ~= nil
    p.preview:SetShown(look)
    p.preview:SetWidth(math.max(84, textWidth("Preview", 12) + 26))
    p.wish:SetWidth(p:GetWidth() - 24 - (look and p.preview:GetWidth() + 8 or 0))
end

local favorSort = {
    { key = "name", label = "Name" },
    { key = "value", label = "Lowest price" },
    { key = "value", label = "Highest price", desc = true },
}
local function isFavor(list)
    return list and (list.key == "favor_a" or list.key == "favor_h")
end
function Favor.Index(list)
    local data = Addon.ProfessionData
    if Favor.source == data and Favor.list == list then return end
    local map, labels, icons, names = {}, {}, {}, {}
    for _, prof in ipairs(Addon.Guild and Addon.Guild.PROFS or {}) do
        icons[prof.name] = prof.icon
        names[Tr(prof.name)] = prof.name
    end
    if data and data.profs and data.recipes then
        for _, p in ipairs(data.profs) do
            for _, r in ipairs(data.recipes[p.slug] or {}) do
                if r.b then map[r.b] = { label = p.name, slug = p.slug, recipe = r.n } end
            end
        end
    end
    for _, e in ipairs(list.items or {}) do
        local id = type(e) == "table" and e[1] or e
        local item = map[id]
        if not item then
            local _, _, sub, _, _, class = In.instant(id)
            local cert = Codex.Names and Codex.Names[id] and Codex.Names[id]:match("^(.-) Certification$")
            item = { label = cert or (class == 9 and sub ~= "" and (names[sub] or sub)) or "Other" }
            map[id] = item
        end
        labels[item.label] = true
    end
    local trades = {}
    for label in pairs(labels) do trades[#trades + 1] = label end
    table.sort(trades, function(a, b) return Tr(a) < Tr(b) end)
    Favor.map, Favor.trades, Favor.icons, Favor.source, Favor.list = map, trades, icons, data, list
end
function Favor.Keep(h, known)
    local item = Favor.map[h.id]
    h.trade = item and item.label or "Other"
    if ui.favorProf and h.trade ~= ui.favorProf then return false end
    if item and item.recipe and ui.hideLearnt and Addon.ProfGuide and Addon.ProfGuide.Known then
        if not known[item.slug] then known[item.slug] = Addon.ProfGuide.Known(item.slug) end
        if known[item.slug] and known[item.slug][item.recipe] then return false end
    end
    return true
end
function Favor.Choose(key, value)
    ui[key] = value
    ui.table.scroll:To(0)
    Codex.Refresh()
end
function Favor.TradeMenu(btn)
    local entries = {}
    if Addon.ProfGuide and Addon.ProfGuide.Known then
        entries[1] = { text = "Hide learnt recipes", toggle = true, checked = ui.hideLearnt == true,
            onClick = function() Favor.Choose("hideLearnt", not ui.hideLearnt) end }
    end
    entries[#entries + 1] = { text = "Profession", header = true }
    entries[#entries + 1] = { text = "All professions", checked = ui.favorProf == nil, onClick = function() Favor.Choose("favorProf", nil) end }
    for _, label in ipairs(Favor.trades) do
        entries[#entries + 1] = { text = label, checked = ui.favorProf == label, onClick = function() Favor.Choose("favorProf", label) end }
    end
    Addon.OptionsMenu.Open(btn, entries, { width = math.max(200, btn:GetWidth()), bare = true })
end
function Favor.SortMenu(btn)
    local entries = { { text = "Sort by", header = true },
        { text = "Standing", checked = ui.favorSort == nil, onClick = function() Favor.Choose("favorSort", nil) end } }
    for i, entry in ipairs(favorSort) do
        entries[#entries + 1] = { text = entry.label, checked = ui.favorSort == i, onClick = function() Favor.Choose("favorSort", i) end }
    end
    Addon.OptionsMenu.Open(btn, entries, { width = math.max(180, btn:GetWidth()), bare = true })
end
local function tradeButton(parent, i)
    local b = Kit.ItemIcon(parent, 26)
    b:SetPoint("LEFT", (i - 1) * 31, 0)
    b.tick = Kit.Tick(b, 13)
    b.tick:SetPoint("BOTTOMRIGHT", 2, -2)
    function b:Paint()
        local on = self.trade == ui.favorProf
        local muted = ui.favorProf and not (on or self.hot)
        self.icon:SetDesaturated(muted or false)
        self.icon:SetAlpha(muted and 0.6 or 1)
        Kit.EdgeColor(self, on and C.accent or self.hot and C.white or C.border)
        self.tick:SetShown(on)
    end
    b:SetScript("OnEnter", function(self)
        self.hot = true
        self:Paint()
        Kit.Tip(self, self.trade)
    end)
    local function leave(self)
        self.hot = nil
        self:Paint()
        if GameTooltip:IsOwned(self) then Kit.HideTip(self) end
    end
    b:SetScript("OnLeave", leave)
    b:SetScript("OnHide", leave)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(self)
        Favor.Choose("favorProf", self.trade ~= ui.favorProf and self.trade or nil)
    end)
    return b
end
function Favor.Controls(t, sorting, title)
    local function label(b, key, on)
        local text = Tr(key)
        b:SetLabel(text)
        b:SetWidth(math.max(114, textWidth(text, 12) + 43))
        if not b.nativeDropdown then b:SetActive(on) end
    end
    label(t.profession, ui.favorProf or "All professions", ui.favorProf ~= nil or ui.hideLearnt == true)
    if sorting then label(t.sortFavor, ui.favorSort and favorSort[ui.favorSort].label or "Sort by", ui.favorSort ~= nil) end
    if not t.trades then
        local strip = CreateFrame("Frame", nil, t.head)
        strip.buttons = {}
        strip.hideLearnt = Kit.Check(strip, "Hide learnt recipes", function() return ui.hideLearnt end,
            function(on) Favor.Choose("hideLearnt", on) end)
        strip.hideLearnt:SetPoint("RIGHT")
        t.trades = strip
    end
    local strip = t.trades
    local canHide = Addon.ProfGuide and Addon.ProfGuide.Known ~= nil
    local width = #Favor.trades * 31 - 5
    if canHide then
        strip.hideLearnt:SetWidth(math.ceil(textWidth(Tr("Hide learnt recipes"), 12, t)) + 40)
        width = width + strip.hideLearnt:GetWidth() + 16
    end
    local room = t:GetWidth() - (sorting and (t.sortFavor:GetWidth() + 7) or 0)
    if #Favor.trades == 0 or width + 80 + math.max(80, textWidth(title or "", 14, t)) > room then return false end
    for i, trade in ipairs(Favor.trades) do
        if not Favor.icons[trade] then return false end
    end
    strip:SetSize(width, 26)
    strip.hideLearnt:SetShown(canHide and true or false)
    strip.hideLearnt:Sync()
    for i, trade in ipairs(Favor.trades) do
        local b = strip.buttons[i] or tradeButton(strip, i)
        strip.buttons[i] = b
        b.trade = trade
        b.icon:SetTexture(Favor.icons[trade])
        b:Paint()
        b:Show()
    end
    for i = #Favor.trades + 1, #strip.buttons do strip.buttons[i]:Hide() end
    return true
end

local function usableKey() return ui.list and ui.query == "" and ui.list.key or "found" end
local function filterMenu(btn)
    local function switch(text, on, flip)
        local e = { text = text, toggle = true, keepOpen = true, checked = on and true or false }
        e.onClick = function()
            e.checked = not e.checked
            flip(e.checked)
            ui.table.scroll:To(0)
            Codex.Refresh()
        end
        return e
    end
    local items = { switch("Usable by me", btn.usable, function(on) In.saved().usable[usableKey()] = on end) }
    if btn.canWish then items[2] = switch("Wishlist only", ui.wishOnly, function(on) ui.wishOnly = on end) end
    items[#items + 1] = { text = "Slot", header = true }
    items[#items + 1] = { text = "All slots", checked = ui.slot == nil, onClick = function() ui.slot = nil Codex.Refresh() end }
    for _, s in ipairs(In.SLOT_FILTER) do
        items[#items + 1] = { text = s[2], checked = ui.slot == s[1], onClick = function() ui.slot = s[1] Codex.Refresh() end }
    end
    Addon.OptionsMenu.Open(btn, items, { width = math.max(170, btn:GetWidth()), maxRows = 19, bare = true })
end
local function dressFilter(b, only, canWish)
    local on = {}
    for _, s in ipairs(In.SLOT_FILTER) do if s[1] == ui.slot then on[1] = Tr(s[2]) end end
    if only then on[#on + 1] = Tr("Usable by me") end
    if ui.wishOnly then on[#on + 1] = Tr("Wishlist only") end
    b.usable, b.canWish = only, canWish or ui.wishOnly
    local text = #on > 0 and table.concat(on, " · ") or Tr("All items")
    b:SetLabel(text)
    b:SetWidth(math.max(120, textWidth(text, 12) + 40))
    if not b.nativeDropdown then b:SetActive(#on > 0) end
end

function View.LinkLoot(sec)
    local ids, links, size = {}, {}, 0
    for pass = 1, 2 do
        for _, id in ipairs(sec.items or {}) do if isWished(id) == (pass == 1) then ids[#ids + 1] = id end end
    end
    for _, id in ipairs(ids) do
        local _, l = C_Item.GetItemInfo(id)
        if l and #links < 5 and size + #l + 1 <= 250 then
            links[#links + 1] = l
            size = size + #l + 1
        end
    end
    if #links == 0 then return end
    local text = table.concat(links, " ")
    local box = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow()) or (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow())
    if box then box:Insert(text) elseif FDJ.OpenChat then FDJ.OpenChat(text) end
end

function View.Selector(banner)
    local v = CreateFrame("Frame", nil, banner)
    Kit.Fill(v, C.content, 0.94)
    local rim = CreateFrame("Frame", nil, v)
    rim:SetAllPoints()
    rim:SetFrameLevel(v:GetFrameLevel() + 4)
    Kit.Edge(rim, C.border)
    rim:EnableMouse(false)
    v.buttons = {}
    for i, def in ipairs({ { "compact", Addon.TrAs("Names", "items"), "qol-list" }, { "icons", "Icons", "gui-grid" }, { "list", "List", "icon-layout" } }) do
        local b = FDJ.NewFrame("Button", nil, v)
        b.key, b.title = def[1], def[2]
        b:SetSize(34, 28)
        b.bg = Kit.Fill(b, C.accent, 0)
        b.divider = Kit.Line(b, "LEFT", C.borderDim, 0.85, 6)
        b.mark = b:CreateTexture(nil, "OVERLAY")
        Kit.Crisp(b.mark, def[3], 15)
        b.mark:SetPoint("CENTER")
        function b:Paint()
            local on = v.value == self.key
            Kit.Paint(self.bg, on and C.accent or C.white, on and 0.3 or (self.hot and 0.07 or 0))
            self.mark:SetVertexColor(RGB((on or self.hot) and C.white or C.tab))
        end
        b:SetScript("OnClick", function(self)
            if v.value == self.key then return end
            In.rememberScroll()
            Loot.SetMode(self.key)
            In.scrollTop()
            Codex.Refresh()
        end)
        b:SetScript("OnEnter", function(self) self.hot = true self:Paint() Kit.Tip(self, self.title) end)
        b:SetScript("OnLeave", function(self) self.hot = nil self:Paint() Kit.HideTip() end)
        v.buttons[i] = b
    end
    function v:Dress(page, value, owner)
        local views = Loot.VIEWS[page]
        if self:GetParent() ~= owner then
            self:SetParent(owner)
            self:SetFrameLevel(owner:GetFrameLevel() + 3)
            rim:SetFrameLevel(self:GetFrameLevel() + 4)
        end
        self:SetShown(views ~= nil)
        self.value = value
        for _, b in ipairs(self.buttons) do
            b.on = views ~= nil and tContains(views, b.key)
            b:SetShown(b.on)
            b:Paint()
        end
    end
    function v:Fit()
        local x = 1
        for _, b in ipairs(self.buttons) do
            if b.on then
                b:ClearAllPoints()
                b:SetPoint("LEFT", x, 0)
                b.divider:SetShown(x > 1)
                x = x + 34
            end
        end
        self:SetSize(x + 1, 30)
    end
    return v
end

function View.SideHead(side)
    local h = CreateFrame("Frame", nil, side)
    h:SetPoint("TOPLEFT")
    h:SetPoint("TOPRIGHT")
    h:SetHeight(40)
    h.title = Kit.Text(h, 14, C.accent)
    h.title:SetPoint("LEFT", h, "TOPLEFT", 13, -20)
    h.count = Kit.Text(h, 12, C.muted, "RIGHT")
    h.count:SetPoint("RIGHT", h, "TOPRIGHT", -13, -20)
    h.track = h:CreateTexture(nil, "BORDER")
    h.track:SetPoint("TOPLEFT", 13, -36)
    h.track:SetPoint("TOPRIGHT", -13, -36)
    h.track:SetHeight(3)
    Kit.Paint(h.track, C.field)
    h.fill = h:CreateTexture(nil, "ARTWORK")
    h.fill:SetPoint("TOPLEFT", h.track)
    h.fill:SetHeight(3)
    function h:Dress(list, sections, st)
        local n = #sections
        local title, tone = Tr("Bosses"), C.accent
        if list.vendors then title = sections[1] and sections[1].standing and Tr("Standing") or Tr("Items")
        elseif list.sets then title = Tr("Item sets") end
        if list.dungeon or list.raid then n = #((list.dungeon or list.encounter).bosses or sections) end
        local text = tostring(n)
        self.fill:SetShown(st ~= nil)
        if st then
            title, tone = In.standingLabel(st.level), In.STANDING_TONE[st.level] or C.text
            local part = st.max and st.max > 0 and math.min(1, math.max(0, (st.value or 0) / st.max)) or 1
            text = st.max and st.max > 0 and ("%s / %s"):format(In.num(st.value or 0), In.num(st.max)) or ""
            self.fill:SetWidth(math.max(1, (side:GetWidth() - 26) * part))
            self.fill:SetColorTexture(tone[1], tone[2], tone[3], 1)
        elseif list.vendors then text = "" end
        self.count:SetText(text)
        self.title:SetTone(tone)
        fit(self.title, title, 14, 11, side:GetWidth() - 36 - math.ceil(self.count:GetStringWidth() or 0))
    end
    return h
end

function View.Panel(parent)
    local f = CreateFrame("Frame", nil, parent)
    Kit.Fill(f, C.panel, 0.55)
    Kit.Edge(f, C.borderDim)
    return f
end

local function sortButton(t, key)
    local b = FDJ.NewFrame("Button", nil, t.cols)
    b:SetHeight(COLS_H)
    b.key = key
    b.text = Kit.Text(b, 11, C.tab)
    b.arrow = b:CreateTexture(nil, "ARTWORK")
    b.arrow:SetSize(8, 8)
    b:SetScript("OnEnter", function(self) if not self.on then self.text:SetTone(C.white) end end)
    b:SetScript("OnLeave", function(self) if not self.on then self.text:SetTone(C.tab) end end)
    b:SetScript("OnClick", function(self)
        local s = In.saved().sort
        local cur, high = s[t.mode], self.high and true or false
        if not cur or cur.key ~= self.key then s[t.mode] = { key = self.key, desc = high }
        elseif cur.desc == high then cur.desc = not cur.desc
        else s[t.mode] = nil end
        t.scroll:To(0)
        Codex.Refresh()
    end)
    return b
end

function View.Build(parent)
    local t = View.Panel(parent)
    t.wash = Kit.Gradient(t, "HORIZONTAL", C.accent, 0.13, 0, "BACKGROUND", 1)
    t.wash:SetPoint("TOPLEFT", 1, -1)
    t.wash:SetPoint("TOPRIGHT", -1, -1)
    t.wash:SetHeight(HEAD_H - 1)
    t.head = CreateFrame("Frame", nil, t)
    t.head:SetPoint("TOPLEFT")
    t.head:SetPoint("TOPRIGHT")
    t.head:SetHeight(HEAD_H)
    faceParts(t.head)
    t.head.face:SetPoint("LEFT", 10, 0)
    t.name = Kit.Text(t.head, 15, C.white)
    t.meta = Kit.Text(t.head, 12, C.muted)
    t.filter = Kit.Button(t.head, "All items", 120, 26, filterMenu, "dropdown")
    t.profession = Kit.Button(t.head, "All professions", 140, 26, Favor.TradeMenu, "dropdown")
    t.sortFavor = Kit.Button(t.head, "Sort by", 114, 26, Favor.SortMenu, "dropdown")
    t.classes = Kit.Segmented(t.head, { { "mine", "My class" }, { "all", "All classes" } }, function(key) Codex.AllClasses(key == "all") end)
    t.classes:SetSize(190, 26)
    t.classes:SetPoint("RIGHT", -12, 0)
    t.link = Kit.IconButton(t.head, "icon-link", 26, "Link loot", function() if t.linkSec then View.LinkLoot(t.linkSec) end end, "square")
    t.bar = CreateFrame("Frame", nil, t.head)
    t.bar:SetSize(110, 4)
    Kit.Fill(t.bar, C.white, 0.1)
    t.bar.fill = t.bar:CreateTexture(nil, "ARTWORK")
    t.bar.fill:SetPoint("TOPLEFT")
    t.bar.fill:SetPoint("BOTTOMLEFT")
    t.cols = CreateFrame("Frame", nil, t)
    t.cols:SetHeight(COLS_H)
    t.cols:SetPoint("TOPLEFT", 1, -HEAD_H)
    t.cols:SetPoint("TOPRIGHT", -1, -HEAD_H)
    Kit.Fill(t.cols, C.field, 0.9)
    Kit.Line(t.cols, "BOTTOM", C.borderDim, 0.9)
    t.cols.item = sortButton(t, "name")
    t.cols.item:SetWidth(120)
    t.cols.item.text:SetPoint("LEFT")
    t.cols.item.text:SetText("Item")
    t.cols.labels = {}
    t.scroll = Kit.Scroller(t)
    t.flow = Flow.New(t.scroll)
    t.emptyIcon = t:CreateTexture(nil, "ARTWORK")
    t.emptyIcon:SetSize(40, 40)
    t.emptyIcon:SetPoint("CENTER", t, "CENTER", 0, 14)
    t.emptyIcon:SetDesaturated(true)
    t.emptyIcon:SetAlpha(0.5)
    Addon.UIKit.Crop(t.emptyIcon)
    t.empty = Kit.Text(t, 14, C.text, "CENTER")
    t.empty:SetPoint("TOP", t.emptyIcon, "BOTTOM", 0, -12)
    t.clear = Kit.Button(t, "Clear search", nil, 26, function()
        ui.tabs.box:SetText("")
        ui.query = ""
        Codex.Refresh()
    end)
    t.clear:SetPoint("TOP", t.empty, "BOTTOM", 0, -14)
    t.reset = Kit.Button(t, "Show everything", nil, 26, function() Codex.ShowEverything() end)
    t.reset:SetPoint("TOP", t.empty, "BOTTOM", 0, -14)
    t:SetScript("OnSizeChanged", function() FDJ.Debounce("codex-size", 0.05, function() if t:IsVisible() then Codex.Refresh() end end) end)
    return t
end

local function paintColumns(t, cols, mode)
    t.cols:SetShown(cols ~= nil)
    if not cols then return end
    for _, l in ipairs(t.cols.labels) do l:Hide() end
    local s = In.saved().sort[mode]
    local tall = mode == "set" or mode == "found"
    t.cols.item:ClearAllPoints()
    t.cols.item:SetPoint("LEFT", PAD + 20 + (tall and 34 or 28), 0)
    local all = { t.cols.item }
    for i, c in ipairs(cols) do
        local b = t.cols.labels[i]
        if not b then b = sortButton(t, c[1]) t.cols.labels[i] = b end
        b.key, b.high = c[1], c[4]
        b:ClearAllPoints()
        b:SetPoint("LEFT", PAD + c.x - 1, 0)
        b:SetWidth(c[2])
        b.text:ClearAllPoints()
        b.text:SetPoint(c[1] == "value" and "RIGHT" or "LEFT")
        fit(b.text, c.label, 11, 8, c[2])
        b:Show()
        all[#all + 1] = b
    end
    for _, b in ipairs(all) do
        b.on = s and s.key == b.key
        b.text:SetTone(b.on and C.white or C.tab)
        b.arrow:SetShown(b.on and true or false)
        if b.on then
            b.arrow:ClearAllPoints()
            if b.key == "value" then b.arrow:SetPoint("RIGHT", b.text, "LEFT", -5, 0) else b.arrow:SetPoint("LEFT", b.text, "RIGHT", 5, 0) end
            Kit.Crisp(b.arrow, s.desc and "fc:icon-chevron-down" or "fc:icon-chevron-up", 8)
        end
    end
end

local function paintHead(t, spec)
    local x = -12
    local function place(w, on)
        w:SetShown(on and true or false)
        if not on then return end
        w:ClearAllPoints()
        w:SetPoint("RIGHT", t.head, "RIGHT", x, 0)
        x = x - (w:GetWidth() or 0) - 7
    end
    if t.view:GetParent() == t.head then t.view:Hide() end
    if spec.view then t.view:Fit() place(t.view, true) end
    place(t.classes, spec.classes)
    if spec.filter then dressFilter(t.filter, spec.only, spec.wish) end
    place(t.filter, spec.filter)
    local strip = spec.favor and Favor.Controls(t, spec.sortFavor, spec.title)
    place(t.sortFavor, spec.sortFavor)
    place(t.profession, spec.favor and not strip)
    if t.trades then place(t.trades, strip) end
    t.linkSec = spec.link
    place(t.link, spec.link)
    dressFace(t.head, spec, 30)
    local at = 50
    local room = math.max(80, (t:GetWidth() or 0) + x - at - 10)
    local bits = {}
    for _, b in ipairs(spec.bits) do bits[#bits + 1] = b end
    local barW = spec.progress and 124 or 0
    local dot = FDJ.Paint(C.dim, DOT)
    local title = spec.title or ""
    local function beside() return textWidth(title, 15) + 14 + textWidth(plain(table.concat(bits, dot)), 12) + barW <= room end
    local row = beside()
    local one = fit(t.name, title, row and 15 or 14, 11, room)
    t.name:SetWordWrap(not one)
    t.name:SetWidth(one and 0 or room)
    t.name:SetTone(spec.tone or C.white)
    t.name:ClearAllPoints()
    t.meta:ClearAllPoints()
    if row then
        fit(t.meta, table.concat(bits, dot), 12, 12, room)
        t.name:SetPoint("LEFT", t.head, "LEFT", at, 0)
        t.meta:SetPoint("LEFT", t.name, "RIGHT", 12, 0)
    else
        while #bits > 1 and not fit(t.meta, table.concat(bits, dot), 11, 11, room - barW) do table.remove(bits) end
        if #bits <= 1 then fit(t.meta, bits[1] or "", 11, 9, room) end
        t.meta:SetShown(one)
        t.name:SetPoint("LEFT", t.head, "LEFT", at, one and #bits > 0 and 8 or 0)
        t.meta:SetPoint("LEFT", t.head, "LEFT", at, -9)
    end
    if row then t.meta:Show() end
    local bar = spec.progress ~= nil and (row or room >= barW + 60)
    t.bar:SetShown(bar)
    if bar then
        t.bar:ClearAllPoints()
        t.bar:SetPoint("LEFT", t.meta, "RIGHT", 14, 0)
        t.bar.fill:SetWidth(math.max(1, 110 * math.min(1, spec.progress)))
        t.bar.fill:SetShown(spec.progress > 0)
        t.bar.fill:SetColorTexture(RGB(spec.progress >= 1 and C.good or C.accent))
    end
end

local function setPage(page, sec, ctx)
    local ids = In.pieceOrder(sec.items)
    local hits, places, order, owned = {}, {}, {}, 0
    for _, id in ipairs(ids) do
        local hit = { id = id, sec = sec, list = ctx.list, si = ctx.which }
        if View.Keep(hit, false, ctx.seen, ctx.counts) then hits[#hits + 1] = hit end
        local have = In.owns(id)
        if have then owned = owned + 1 end
        local s = In.bestSource(id)
        if s and s.list and not have then
            local p = places[s.list]
            if not p then
                p = { list = s.list, cat = s.cat, n = 0, sec = s.sec, si = s.si, id = id }
                places[s.list] = p
                order[#order + 1] = p
            elseif p.sec ~= s.sec then
                p.sec = nil
            end
            p.n = p.n + 1
        end
    end
    ctx.odds = owned > 0
    for _, hit in ipairs(hits) do
        local s = In.bestSource(hit.id)
        if s and s.chance then ctx.odds = true break end
    end
    ctx.dress = function(e, hit)
        local all = Codex.SourcesOf(hit.id)
        local s = In.bestSource(hit.id) or all[1]
        e.src, e.sources, e.more = s, true, math.max(0, #all - 1)
        if s and s.list then e.go = { list = s.list, cat = s.cat, si = s.si, sec = s.sec, id = hit.id } end
    end
    local cols = View.Rows(page, { { sec = sec, hits = hits } }, ctx, 1, "set")
    table.sort(order, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.list.name < b.list.name end)
    if #order > 0 then
        page:Space(10)
        page:Label(owned > 0 and Tr("Still to get") or Tr("Where it drops"))
        local cards = {}
        for i, p in ipairs(order) do
            local where = p.sec and p.sec.title and p.sec.title ~= p.list.name and p.sec.title
            cards[i] = { title = p.list.name, list = p.list, cat = p.cat, meta = (p.n == 1 and Tr("1 piece") or Tr("%d pieces"):format(p.n)) .. (where and FDJ.Paint(C.dim, DOT) .. where or ""),
                onClick = function() Codex.GoTo({ list = p.list, cat = p.cat, si = p.sec and p.si or 0, sec = p.sec, id = p.sec and p.id or nil }) end }
        end
        page:Grid("place", cards, gridColumns(page.width, 230), TILE_H)
    end
    local info = Codex.ReadSet(sec.set)
    if info.bonuses and #info.bonuses > 0 then
        page:Space(10)
        page:Label(Tr("Set bonuses"))
        for _, b in ipairs(info.bonuses) do
            local need = tonumber(b:match("^%((%d+)%)"))
            local text = need and b:gsub("^%(%d+%)%s*", "") or b
            ctx.ruler:SetWidth(page.width - 64)
            ctx.ruler:SetText(text)
            local h = math.max(34, math.ceil(ctx.ruler:GetStringHeight() or 0) + 18)
            page:Add("line", 0, page.y, page.width, h, { pill = need, text = text, got = need ~= nil and owned >= need })
            page.y = page.y + h + 5
        end
    end
    return cols, owned, info
end

local function foundPage(page, found, ctx, view)
    if #found.places > 0 then
        page:Label(Tr("Places and bosses"))
        page:Grid("place", found.places, gridColumns(page.width, 230), TILE_H)
        if #found.hits > 0 then page:Space(6) end
    end
    if #found.hits == 0 then return end
    if ui.query ~= "" and #found.places > 0 then page:Label(Tr("Items"), #found.hits) end
    local function resolve(e)
        local hit = Codex.Find.Resolve(e.hit)
        e.src, e.more, e.go = hit.src, hit.more, hit.go
        e.price = hit.list and hit.list.vendors and true or nil
    end
    ctx.dress = function(e, hit)
        e.sources, e.lazy = true, resolve
        e.price = hit.list and hit.list.vendors and true or nil
        e.place, e.words, e.dash = hit.place, ctx.words, nil
    end
    if view == "list" then return View.Rows(page, found.groups, ctx, 0, "found") end
    for _, g in ipairs(found.groups) do
        page.shown = page.shown + #g.hits
        if g.loose then
            if #found.groups > 1 then page:Space(8) page:Label(g.sec.title, #g.hits) end
        elseif #found.groups > 1 or g.sec then
            page:Band({ sec = g.sec, list = g.list, cat = g.cat, title = g.sec.title, meta = count(#g.hits), onClick = g.onClick })
        end
        local _, cols = Shelf.Columns(page.width, NAME_W + 10)
        page:Names(cardsOf(g.hits, ctx, ctx.dress), cols, TALL_H, true)
        page:Space(4)
    end
end

function View.Shown()
    local out = {}
    for _, e in ipairs(ui.table and ui.table.flow.list or {}) do if e.hit then out[#out + 1] = e.hit.id end end
    return out
end
Codex.Shown = View.Shown

function View.Paint(list, sections, which, st)
    local t = ui.table
    if not t.ruler then
        t.ruler = Kit.Text(t, 12, C.text)
        t.ruler:SetWordWrap(true)
        t.ruler:SetSpacing(3)
        t.ruler:Hide()
    end
    local finding = list == nil
    local mode = finding and "found" or list.vendors and "vendor" or list.sets and "set" or "drops"
    t.mode = isFavor(list) and "favor" or mode
    local view = Loot.Mode(list, which)
    local wide = math.max(320, t:GetWidth() or 0)
    local sec = not finding and which > 0 and sections[which] or nil
    local only = mode ~= "set" and In.saved().usable[finding and "found" or list.key] == true
    t.classes:Select(In.anyClass() and "all" or "mine", true)

    local inspect = mode == "drops" and view == "icons" and wide >= 640 and (which > 0 or #sections == 1) and not (sec and sec.sub)
    local aside = inspect and math.min(320, math.max(276, math.floor(wide * 0.38))) or 0
    if inspect and not t.inspector then t.inspector = inspector(t) end
    if t.inspector then
        t.inspector:SetShown(inspect)
        if inspect then t.inspector:SetWidth(aside) end
    end
    local listed = mode == "set" or view == "list"
    local top = HEAD_H + (listed and COLS_H + 2 or 10)
    t.scroll:ClearAllPoints()
    t.scroll:SetPoint("TOPLEFT", PAD, -top)
    t.scroll:SetPoint("BOTTOMRIGHT", inspect and -(aside + 14) or -4, 8)
    local width = wide - PAD - 4 - 11 - (inspect and aside + 10 or 0)
    t.scroll.content:SetWidth(width)
    local room = math.max(100, (t:GetHeight() or 0) - top - 8)

    local page = Page.New(width)
    local counts = { gone = 0, filtered = 0 }
    local ctx = { st = st, list = list, which = which, counts = counts, seen = {}, ruler = t.ruler, words = nil,
        flash = ui.flashUntil and GetTime() < ui.flashUntil and ui.flashID or nil }
    local spec = { list = list, sec = sec, cat = ui.cat, st = st, bits = {}, filter = mode ~= "set", only = only, classes = mode == "set", view = finding }
    if isFavor(list) then
        ui.slot, spec.filter, spec.favor, spec.sortFavor = nil, false, true, not listed
        ctx.favor, ctx.known = true, {}
        only = false
        Favor.Index(list)
    end
    local cols, first
    if finding then
        local once = {}
        local found = Codex.Find.Run(ui.query, function(hit)
            local seen
            if ui.query ~= "" then
                seen = once[hit.from] or {}
                once[hit.from] = seen
            end
            return View.Keep(hit, only, seen, counts)
        end)
        ctx.words = found.words
        for _, h in ipairs(found.hits) do
            if h.list and h.list.vendors then ctx.price = true end
            if h.src and h.src.chance or (h.sec.odds and h.sec.odds[h.id]) then ctx.odds = true end
        end
        cols = foundPage(page, found, ctx, view)
        if ui.query ~= "" then
            spec.title = Tr("Results")
            spec.sec, spec.cat = { icon = "Interface\\Icons\\INV_Misc_Spyglass_03" }, "dungeons"
            if found.instead then spec.bits[1] = Tr("Showing results for \"%s\""):format(found.instead) end
            if #found.hits == 0 and #found.places > 0 and counts.filtered == 0 then spec.bits[#spec.bits + 1] = Tr("No items match \"%s\"."):format(ui.query) end
        else
            spec.title = Tr("Your wishlist")
            spec.sec, spec.cat = {}, "wish"
            spec.sec.icon = In.catIcon("wish")
        end
        if #found.hits + #found.places == 0 and counts.filtered == 0 then spec.filter, spec.view = nil, nil end
        page.any = #found.hits + #found.places > 0
        if #found.hits == 0 then page.shown = 0 end
    elseif mode == "set" then
        if sec then
            local owned, info
            cols, owned, info = setPage(page, sec, ctx)
            spec.title = sec.title
            local of = #sec.items
            spec.bits[1] = FDJ.Paint(owned == of and C.good or owned > 0 and C.amber or C.muted, Tr("%d of %d owned"):format(owned, of))
            spec.progress = of > 0 and owned / of or 0
            if info.classes and #info.classes > 0 then
                local names = {}
                for _, f in ipairs(info.classes) do names[#names + 1] = FDJ.Paint(In.classColour(f), In.className(f)) end
                spec.bits[2] = table.concat(names, FDJ.Paint(C.dim, ", "))
            end
            if info.armour then spec.bits[#spec.bits + 1] = Tr(In.ARMOUR_NAME[info.armour]) end
        end
    else
        local groups, odds, need = {}, false, false
        for si, topSec in ipairs(sec and { sec } or sections) do
            for _, s in ipairs(topSec.sub or { topSec }) do
                local hits, seen = {}, {}
                for _, id in ipairs(s.items or {}) do
                    local h = { id = id, sec = s, list = list, si = sec and which or si }
                    if View.Keep(h, only, seen, counts) then
                        if ctx.favor and not Favor.Keep(h, ctx.known) then
                            counts.filtered = counts.filtered + 1
                        else
                            hits[#hits + 1] = h
                            if s.odds and s.odds[id] then odds = true end
                        end
                    end
                    if mode == "vendor" and not need and not s.level then
                        local e = entryOf(h)
                        if In.needLevel(e) or (e and (e[3] or 0) > 0) or (Codex.Ranks and Codex.Ranks[id]) then need = true end
                    end
                end
                groups[#groups + 1] = { sec = s, top = topSec, hits = hits, title = topSec.sub and (sec and s.title or s.full) or nil }
            end
        end
        if ctx.favor and (listed or ui.favorSort) then
            local hits = {}
            for _, g in ipairs(groups) do
                for _, h in ipairs(g.hits) do
                    h.sorted = not listed and which == 0
                    hits[#hits + 1] = h
                end
            end
            if not listed then hits = sortHits(hits, nil, favorSort[ui.favorSort]) end
            groups = { { hits = hits, sec = sec or {} } }
        end
        ctx.odds, ctx.need, ctx.price = odds, need, mode == "vendor"
        local notice = mode == "vendor" and In.priceNotice(list)
        if notice then
            page:Add("line", 0, 0, width, 34, { text = notice })
            page.y = 42
        end
        if view == "icons" then first = View.Icons(page, groups, ctx, which, inspect)
        elseif view == "list" then cols = View.Rows(page, groups, ctx, which, t.mode)
        else View.Names(page, groups, ctx, which, room) end
        spec.title = sec and Codex.SecTitle(sec) or (list.dungeon or list.raid) and Tr("All bosses") or list.world and Tr("World bosses") or Tr("All items")
        if sec and sec.level then spec.tone = In.STANDING_TONE[sec.level] end
        if sec and sec.lv then
            local c = Kit.Difficulty(sec.lv)
            spec.bits[1] = FDJ.Paint(c or C.text, Tr("Level") .. " " .. sec.lv)
        end
        spec.bits[#spec.bits + 1] = sec and (standingNote(sec, st) or rankNote(sec)) or nil
        if not sec and mode == "vendor" and st and #sections <= 1 then
            spec.bits[#spec.bits + 1] = FDJ.Paint(In.STANDING_TONE[st.level] or C.text, In.standingLabel(st.level))
        end
        spec.wish = mode == "drops" and FDJ.Runs and FDJ.Runs.IsWished ~= nil
        spec.link = mode == "drops" and sec or nil
    end
    paintHead(t, spec)
    paintColumns(t, listed and cols or nil, t.mode)
    t.flow:Set(page:Done())
    local any = page.any or page.shown > 0
    if inspect then
        if any and first then View.Inspect(first) else t.inspector:Hide() end
    else
        View.inspected = nil
    end
    if ctx.flash then
        for _, e in ipairs(page.list) do
            if e.flash then
                if ui.flashed ~= ui.flashUntil then
                    ui.flashed = ui.flashUntil
                    t.scroll:To(math.max(0, e.y - 60))
                end
                break
            end
        end
    end
    t.empty:SetShown(not any)
    t.emptyIcon:SetShown(not any)
    t.clear:SetShown(not any and ui.query ~= "" and counts.filtered == 0)
    t.reset:SetShown(not any and counts.filtered > 0)
    if not any then
        t.emptyIcon:SetTexture(In.catIcon(finding and (ui.query ~= "" and "dungeons" or "wish") or ui.cat))
        t.empty:SetText(ui.query ~= "" and counts.filtered == 0 and Tr("Nothing found for \"%s\"."):format(ui.query)
            or finding and counts.filtered == 0 and "Nothing on your wishlist yet."
            or ui.wishOnly and counts.filtered > 0 and "No wishlist items match these filters."
            or counts.filtered > 0 and "Nothing here fits your filters."
            or list and list.template and "Loot not known yet." or "Nothing here yet.")
    end
    local note = {}
    if counts.filtered > 0 then note[#note + 1] = Tr("%d hidden by filters"):format(counts.filtered) note.filtered = true end
    if mode == "drops" and page.shown > 0 then
        note.dropSource = ctx.odds and (view ~= "icons" or which > 0) and Tr("Drop chances from Wowhead") or nil
        if view ~= "icons" then note[#note + 1] = FDJ.Paint(C.good, "+") .. " " .. Tr("Item level difference") end
    end
    return note
end

function View.Redress()
    local t = ui.table
    if not (t and t:IsVisible()) then return end
    t.flow:Redress()
    if t.inspector and t.inspector:IsShown() and View.inspected then View.Inspect(View.inspected) end
end
