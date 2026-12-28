local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Runs = FDJ.Runs

local BossList = {}
BossList.__index = BossList
FDJ.BossList = BossList

local Shelf = { ORDER = { "Weapons", Addon.TrAs("Armor", "pieces"), "Jewellery", "Tier tokens", "Recipes", "Other" },
    ROW = 46, LABEL = 27, GAP = 14, COL = 18, WIDE = 244, ICON = 34, TEXT = 48,
    NAME = 13, KIND = 11, TOP = 7, UNDER = 25 }
Shelf.LIST = { ROW = 46, ICON = 34, TEXT = 55, NAME = 13, KIND = 11, TOP = 7, UNDER = 25, single = true }
local STAGE_H = 112
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
FDJ.Shelf = Shelf
local ACCESSORY = { INVTYPE_NECK = true, INVTYPE_FINGER = true, INVTYPE_TRINKET = true }
local SLOT_ORDER = { INVTYPE_HEAD = 1, INVTYPE_SHOULDER = 2, INVTYPE_CLOAK = 3, INVTYPE_CHEST = 4, INVTYPE_ROBE = 4, INVTYPE_WRIST = 5,
    INVTYPE_HAND = 6, INVTYPE_WAIST = 7, INVTYPE_LEGS = 8, INVTYPE_FEET = 9, INVTYPE_NECK = 10, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 12 }
Shelf.SLOT_ORDER = SLOT_ORDER
function Shelf.Kind(id)
    if FDJ.TierTokens[id] then return 4 end
    local _, _, _, loc, _, class = C_Item.GetItemInfoInstant(id)
    return class == 9 and 5 or ACCESSORY[loc] and 3 or (class == 2 or loc == "INVTYPE_HOLDABLE" or loc == "INVTYPE_SHIELD") and 1 or class == 4 and 2 or 6, loc
end
function Shelf.Split(list, idOf)
    local groups, out = {}, {}
    for i, name in ipairs(Shelf.ORDER) do groups[i] = { name = name, at = i } end
    local armour
    for _, e in ipairs(list) do
        local kind, loc = Shelf.Kind(idOf(e))
        local g = groups[kind]
        if kind == 2 then
            local at = SLOT_ORDER[loc] or 10
            armour = armour or {}
            armour[at] = armour[at] or {}
            g = armour[at]
        end
        g[#g + 1] = e
    end
    if armour then
        local g = groups[2]
        for i = 1, 10 do
            local bucket = armour[i]
            if bucket then
                for _, e in ipairs(bucket) do g[#g + 1] = e end
            end
        end
    end
    for _, g in ipairs(groups) do if #g > 0 then out[#out + 1] = g end end
    return out
end
local function flatten(parts)
    local out = {}
    for _, g in ipairs(parts) do for _, e in ipairs(g) do out[#out + 1] = e end end
    return out
end
function Shelf.Sorted(list, idOf)
    return flatten(Shelf.Split(list, idOf))
end
function Shelf.Columns(width, least)
    local most = math.max(1, math.floor((width + Shelf.COL) / (least + Shelf.COL)))
    return math.min(most, math.max(math.ceil(width / 430), 2)), most
end
function Shelf.ColumnWidth(width, cols) return math.floor((width - (cols - 1) * Shelf.COL) / cols) end
function Shelf.FitName(fs, name, size, room, height)
    local wide = Addon.UIKit.TextWidth(name, size, fs)
    local one = wide <= room
    fs:SetWordWrap(not one)
    fs:SetSpacing(1)
    fs:SetWidth(one and 0 or room)
    fs:SetText(name)
    while true do
        if fs.fitted ~= size then Kit.SetFont(fs, size) fs.fitted = size end
        if one or size <= 9 or fs:GetStringHeight() <= height then break end
        size = size - 1
    end
    return one
end
function Shelf.NameColour(q)
    if not q then return C.text end
    local mix = q.b > 0.8 and q.g < 0.6 and 0.22 or 0
    return { q.r + (1 - q.r) * mix, q.g + (1 - q.g) * mix, q.b + (1 - q.b) * mix }
end
local rowOf = Shelf.ROW
local function pileHeight(pile)
    local h = -Shelf.GAP
    for _, p in ipairs(pile) do h = h + Shelf.GAP + Shelf.LABEL + math.ceil(#p / pile.span) * rowOf end
    return h
end
local function byPlace(a, b) return a.at < b.at end
local function pack(parts, cols)
    local order, piles = {}, {}
    for i, p in ipairs(parts) do order[i] = p end
    table.sort(order, function(a, b)
        if #a ~= #b then return #a > #b end
        return a.at < b.at
    end)
    for c = 1, math.min(cols, #parts) do piles[c] = { span = 1 } end
    for _, p in ipairs(order) do
        local low
        for _, pile in ipairs(piles) do if not low or pileHeight(pile) < pileHeight(low) then low = pile end end
        low[#low + 1] = p
    end
    return piles
end
local function arrange(parts, cols)
    local big, rest, whole = parts[1], {}, { span = cols }
    for i, p in ipairs(parts) do
        if #p > #big then big = p end
        whole[i] = p
    end
    for _, p in ipairs(parts) do if p ~= big then rest[#rest + 1] = p end end
    local best, least
    local function try(piles)
        local tallest = 0
        for _, pile in ipairs(piles) do tallest = math.max(tallest, pileHeight(pile)) end
        if not least or tallest < least then best, least = piles, tallest end
    end
    try(pack(parts, cols))
    for span = 2, cols - 1 do
        local piles = pack(rest, cols - span)
        piles[#piles + 1] = { span = span, big }
        try(piles)
    end
    try({ whole })
    for _, pile in ipairs(best) do table.sort(pile, byPlace) end
    table.sort(best, function(a, b) return a[1].at < b[1].at end)
    return best, least
end
function Shelf.Lay(list, idOf, width, room, at)
    at = at or Shelf
    rowOf = at.ROW
    local parts = Shelf.Split(list, idOf)
    local cols, most = Shelf.Columns(width, at.WIDE)
    local plain = #list < 10 or #parts == 1
    if not plain then cols = math.min(most, math.max(cols, 3)) end
    local piles, tallest
    while true do
        if plain then tallest = math.ceil(#list / cols) * rowOf else piles, tallest = arrange(parts, cols) end
        if cols >= most or tallest <= room then break end
        cols = cols + 1
    end
    local w = Shelf.ColumnWidth(width, cols)
    local out = { w = w, height = tallest, labels = {}, rows = {} }
    local function put(entries, at, span, y)
        local rows = math.ceil(#entries / span)
        for i, e in ipairs(entries) do
            out.rows[#out.rows + 1] = { e = e, x = (at + math.floor((i - 1) / rows)) * (w + Shelf.COL), y = y + (i - 1) % rows * rowOf }
        end
        return y + rows * rowOf
    end
    if plain then
        put(flatten(parts), 0, cols, 0)
        return out
    end
    local at = 0
    for _, pile in ipairs(piles) do
        local y = 0
        for _, p in ipairs(pile) do
            out.labels[#out.labels + 1] = { text = p.name, count = #p, x = at * (w + Shelf.COL), y = y }
            y = put(p, at, pile.span, y + Shelf.LABEL) + Shelf.GAP
        end
        at = at + pile.span
    end
    return out
end

local ICON = 26
local GAP = 4
local DOT = "   ·   "
local TAG_RARE = { 0.52, 0.72, 0.96 }

function BossList.New(parent)
    local self = setmetatable({}, BossList)
    self.open = {}
    self.pendingLoot = {}
    self.visibleSpells = {}
    local lootKey = "bosslist" .. tostring(self)
    local spellKey = "bossspell" .. tostring(self)
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame
    local scroll = Kit.Scroller(frame)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT")
    self.scroll = scroll
    self.rows = Kit.Pool(function() return self:MakeRow() end)
    self.heads = Kit.Pool(function()
        local h = CreateFrame("Frame", nil, self.scroll.content)
        h:SetHeight(26)
        -- a floor heading in the theme colour, with a short fading theme line under it
        h:SetHeight(30)
        h.text = Kit.Text(h, "small", C.accent)
        h.text:SetPoint("BOTTOMLEFT", 2, 9)
        h.line = Kit.Gradient(h, "HORIZONTAL", C.accent, 0.6, 0, "ARTWORK")
        Addon.UIKit.PixelLine(h.line)
        h.line:SetWidth(140)
        h.line:SetPoint("TOPLEFT", h.text, "BOTTOMLEFT", 0, -4)
        return h
    end)
    -- never rebuild the rows in the middle of a click (that lost right-clicks on loot)
    local function refresh()
        if not frame:IsVisible() then return end
        if IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
            FDJ.Debounce(lootKey, 0.15, refresh)
            return
        end
        self:Refresh()
    end
    FDJ:On("FDJ_KILLS", refresh)
    FDJ:On("FDJ_WISHES", refresh)
    local function itemChanged(id, ok)
        if not id or self.pendingLoot[id] == nil or not frame:IsVisible() then return end
        if ok == false then
            if not self.pendingLoot[id] or not FDJ.ItemMissing(id) then return end
            self.pendingLoot[id] = false
        else
            self.pendingLoot[id] = nil
        end
        FDJ.Debounce(lootKey, 0.1, refresh)
    end
    FDJ:On("GET_ITEM_INFO_RECEIVED", itemChanged)
    FDJ:On("ITEM_DATA_LOAD_RESULT", itemChanged)
    FDJ:On("SPELL_DATA_LOAD_RESULT", function(id)
        if issecretvalue and issecretvalue(id) then return end
        if self.visibleSpells[id] and frame:IsVisible() then FDJ.Debounce(spellKey, 0.05, refresh) end
    end)
    frame:SetScript("OnShow", function() self:Refresh() end)
    return self
end

-- Only request spells when an encounter is opened or its share menu is shown.
local warmed = {}
local function warmSpell(spell)
    if warmed[spell] or not (C_Spell and C_Spell.RequestLoadSpellData) then return end
    warmed[spell] = true
    pcall(C_Spell.RequestLoadSpellData, spell)
end

function BossList:SetDungeon(d)
    if self.dungeon ~= d then
        self.dungeon = d
        self.retries = 0
        self.open = {}
        self.scroll:To(0)
    end
    if self.frame:IsVisible() then self:Refresh() end
end

local function spellRow(parent)
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(24)
    b.icon = Kit.SpellIcon(b, 20)
    b.icon:SetPoint("TOPLEFT", 0, -1)
    b.name = Kit.Text(b, "small", C.white)
    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 10, -3)
    b.name:SetWordWrap(true)
    return b
end

local function lootIcon(parent)
    local b = Kit.ItemIcon(parent, ICON)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.star = Kit.Mark(b, 13, "gui-star", C.amber, 6)
    b.star:SetPoint("TOPRIGHT", 3, 3)
    b.oddsBack = b:CreateTexture(nil, "OVERLAY", nil, 5)
    b.oddsBack:SetPoint("BOTTOMLEFT", 1, 1)
    b.oddsBack:SetPoint("BOTTOMRIGHT", -1, 1)
    b.oddsBack:SetHeight(10)
    b.oddsBack:SetColorTexture(0, 0, 0, 0.72)
    b.oddsBack:Hide()
    b.odds = Kit.Text(b, "tiny", C.quest, "RIGHT", "OVERLAY")
    b.odds:SetDrawLayer("OVERLAY", 7)
    b.odds:SetShadowColor(0, 0, 0, 1)
    b.odds:SetPoint("BOTTOMRIGHT", -1, 1)
    b:SetScript("OnClick", function(self, button)
        if not self.itemID then return end
        if button == "RightButton" then
            if IsControlKeyDown() then FDJ.PreviewItem(self.itemID) return end
            Runs.ToggleWish(self.itemID)
            if GameTooltip:IsOwned(self) and self:GetScript("OnEnter") then self:GetScript("OnEnter")(self) end
            return
        end
        local _, link = C_Item.GetItemInfo(self.itemID)
        if link and IsModifiedClick() then HandleModifiedItemClick(link) end
    end)
    return b
end

function FDJ.BossMenu(anchor, boss)
    for _, spell in ipairs(boss.spells or {}) do warmSpell(spell) end
    Kit.Menu(anchor, {
        { text = boss.n, title = true },
        { text = L.SHOW_BOSS_MAP, disabled = boss.trash or boss.dungeon.raid, onClick = function() FDJ.Journal.Open(boss.dungeon, "map", boss) end },
        { text = Runs.Killed(boss) and L.UNMARK_KILL or L.MARK_KILL, disabled = boss.trash or boss.dungeon.raid, onClick = function()
            if Runs.Killed(boss) then
                FDJ.char.run.kills[boss.dungeon.key][boss.index] = nil
                FDJ:Emit("FDJ_KILLS")
            else
                Runs.Mark(boss)
            end
        end },
        { text = L.POST_ABILITIES, disabled = not boss.spells, onClick = function() FDJ.Journal.PostAbilities(boss) end },
    })
end

function BossList:MakeRow()
    local row = CreateFrame("Frame", nil, self.scroll.content)
    local head = Kit.Row(row, 40)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    row.head = head
    row.portrait = Kit.Portrait(head, 28)
    row.portrait:SetPoint("LEFT", 6, 0)
    row.portrait:EnableMouse(false)
    row.check = Kit.Tick(head, 13)
    row.check:SetPoint("BOTTOMRIGHT", row.portrait, "BOTTOMRIGHT", 3, -2)
    row.chev = Kit.Glyph(head, "fc:icon-chevron-down", 12, C.dim)
    row.chev:SetPoint("RIGHT", -10, 0)
    row.name = Kit.Text(head, "small", C.white)
    row.meta = Kit.Text(head, "tiny", C.muted)
    row.name:SetPoint("TOPLEFT", row.portrait, "TOPRIGHT", 9, -1)
    row.meta:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    row.name:SetPoint("RIGHT", row.chev, "LEFT", -10, 0)
    row.meta:SetPoint("RIGHT", row.chev, "LEFT", -10, 0)
    head:SetScript("OnClick", function(_, button)
        local boss = row.boss
        if button == "RightButton" then
            FDJ.BossMenu(head, boss)
            return
        end
        self.open[boss] = not self.open[boss] or nil
        self:Refresh()
    end)
    local body = CreateFrame("Frame", nil, row)
    body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
    body.bg = Kit.Fill(body, C.field, 0.55)
    Kit.Line(body, "BOTTOM", C.borderDim, 0.6)
    row.body = body
    row.abilityTitle = Kit.Section(body, "")
    row.abilityTitle:SetText(L.ABILITIES)
    row.lootTitle = Kit.Section(body, "")
    row.lootTitle:SetText(L.LOOT)
    row.spellRows = {}
    row.loot = {}
    return row
end

local UNLOCK = "Resurrect Sonya Darkhallow after defeating her to open the way to Umbrinoth."
local function advice(boss)
    if not boss.secret then return boss.tip end
    return boss.tip and (UNLOCK .. "\n" .. boss.tip) or UNLOCK
end

function BossList:Body(row, boss)
    local body = row.body
    local inset = 14
    local width = math.max(1, self.scroll.content:GetWidth() - inset - 14)
    local y = 12
    for _, s in ipairs(row.spellRows) do s:Hide() end
    for _, l in ipairs(row.loot) do l:Hide() end
    if row.unlock then row.unlock:Hide() end
    local tip = advice(boss)
    if tip then
        if not row.unlock then
            row.unlock = Kit.Text(body, "small", C.text)
            row.unlock:SetJustifyH("LEFT")
            row.unlock:SetWordWrap(true)
            row.unlock:SetSpacing(2)
        end
        row.unlock:ClearAllPoints()
        row.unlock:SetPoint("TOPLEFT", inset, -y)
        row.unlock:SetWidth(width)
        row.unlock:SetText(tip)
        row.unlock:Show()
        y = y + math.ceil(row.unlock:GetStringHeight()) + 10
    end
    if boss.spells and #boss.spells > 0 then
        row.abilityTitle:ClearAllPoints()
        row.abilityTitle:SetPoint("TOPLEFT", inset, -y)
        row.abilityTitle:Show()
        y = y + 18
        local textWidth = math.max(1, width - 30)
        for i, spell in ipairs(boss.spells) do
            self.visibleSpells[spell] = true
            warmSpell(spell)
            local s = row.spellRows[i]
            if not s then
                s = spellRow(body)
                row.spellRows[i] = s
            end
            s.icon:SetSpell(spell)
            s.name:SetWidth(textWidth)
            s.name:SetText(C_Spell.GetSpellName(spell) or ("#" .. spell))
            local nameHeight = math.ceil(s.name:GetStringHeight())
            local h = math.max(24, nameHeight + 8)
            s:SetHeight(h)
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", inset, -y)
            s:SetPoint("RIGHT", body, "RIGHT", -14, 0)
            s:Show()
            y = y + h
        end
        y = y + 6
    else
        row.abilityTitle:Hide()
    end
    row.lootTitle:ClearAllPoints()
    row.lootTitle:SetPoint("TOPLEFT", inset, -y)
    row.lootTitle:SetText(#boss.loot == 0 and (L.LOOT .. "  ·  not known yet") or L.LOOT)
    y = y + 18
    local perRow = math.max(1, math.floor((width + GAP) / (ICON + GAP)))
    for i, itemID in ipairs(boss.loot) do
        local b = row.loot[i]
        if not b then
            b = lootIcon(body)
            row.loot[i] = b
        end
        local col, line = (i - 1) % perRow, math.floor((i - 1) / perRow)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", inset + col * (ICON + GAP), -(y + line * (ICON + GAP)))
        b:SetItem(itemID)
        Runs.PaintMark(b.star, itemID)
        local chance = boss.odds and boss.odds[i]
        b.odds:SetText(chance and (chance > 0 and chance < 1 and "<1%" or math.floor(chance + 0.5) .. "%") or "")
        b.oddsBack:SetShown(chance and true or false)
        b:Show()
    end
    y = y + math.ceil(#boss.loot / perRow) * (ICON + GAP) + 10
    body:SetHeight(y)
    return y
end

function BossList:Refresh()
    wipe(self.visibleSpells)
    self.rows:Reset()
    wipe(self.pendingLoot)
    local d = self.dungeon
    if not d then return end
    self.heads:Reset()
    local y = 0
    local bosses = d.lootRows or d.bosses
    local trashShown, bossHead = false, false
    for _, boss in ipairs(bosses) do
        if trashShown and not boss.trash and not bossHead then
            bossHead = true
            local h = self.heads:Get()
            h:SetPoint("TOPLEFT", 0, -(y + 2))
            h:SetPoint("RIGHT", self.scroll.content, "RIGHT")
            h.text:SetText(L.BOSSES)
            y = y + 32
        end
        if boss.trash then trashShown = true end
        local row = self.rows:Get()
        row.boss = boss
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", self.scroll.content, "RIGHT")
        row.portrait:SetCreature(boss.face, boss.icon)
        local dead = Runs.Killed(boss)
        row.portrait.face:SetDesaturated(dead)
        row.check:SetShown(dead)
        row.portrait.ring:SetVertexColor(RGB(boss.trash and C.borderDim or (boss.rare and C.info or C.border)))
        row.head:SetAlpha(dead and 0.6 or 1)
        row.name:SetText(boss.trash and boss.n or (FDJ.Paint("dim", boss.index .. ".") .. "  " .. boss.n))
        row.name:SetTone(dead and C.muted or C.white)
        local bits = {}
        if boss.lv then
            local c = GetQuestDifficultyColor and GetQuestDifficultyColor(boss.lv)
            local lvText = L.LEVEL .. " " .. boss.lv
            if c and not dead then
                lvText = ("|T%sui-dot:8:8:0:0:64:64:0:64:0:64:%d:%d:%d|t  %s"):format(FDJ.media, math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255), lvText)
            end
            bits[#bits + 1] = lvText
        end
        if boss.rare then bits[#bits + 1] = FDJ.Paint("info", L.RARE) end
        if boss.sourceLabel then bits[#bits + 1] = boss.sourceLabel
        elseif boss.reward then bits[#bits + 1] = "Quest rewards"
        elseif boss.secret then bits[#bits + 1] = "Secret encounter"
        elseif boss.unverified then bits[#bits + 1] = "Possible raid items"
        elseif boss.uncertain then bits[#bits + 1] = "Reported loot"
        elseif boss.trash then bits[#bits + 1] = d.raid and "From any enemy in the raid" or "From any enemy in the dungeon" end
        if #boss.loot > 0 then bits[#bits + 1] = #boss.loot == 1 and "1 item" or L.ITEMS_N:format(#boss.loot) end
        local wished = 0
        for _, item in ipairs(boss.loot) do if Runs.IsWished(item) then wished = wished + 1 end end
        if wished > 0 then bits[#bits + 1] = FDJ.Paint("amber", L.WISHED_N:format(wished)) end
        row.meta:SetText(table.concat(bits, FDJ.Paint("dim", DOT)))
        local open = self.open[boss]
        local height = row.head:GetHeight()
        if open then
            row.body:Show()
            Kit.SetGlyph(row.chev, "fc:icon-chevron-up")
            height = height + self:Body(row, boss)
        else
            row.body:Hide()
            Kit.SetGlyph(row.chev, "fc:icon-chevron-down")
        end
        row:SetHeight(height)
        y = y + height
    end
    self.scroll:SetContentHeight(y)
    local missing = false
    for _, boss in ipairs(bosses) do
        for _, itemID in ipairs(boss.loot) do
            if C_Item.GetItemInfo(itemID) == nil then
                local pending = not FDJ.ItemMissing(itemID)
                self.pendingLoot[itemID] = pending
                if pending then
                    missing = true
                    FDJ.RequestItem(itemID, true)
                end
            end
        end
    end
    -- a few retries while items load, then stop: an item the client never answers for shouldn't repaint forever
    if missing and not self.retrying and (self.retries or 0) < 5 then
        self.retries = (self.retries or 0) + 1
        self.retrying = true
        C_Timer.After(3, function()
            self.retrying = nil
            if self.frame:IsVisible() then self:Refresh() end
        end)
    end
end

local Overview = {}
Overview.__index = Overview
FDJ.BossOverview = Overview

local SIDE_W, ROW_H, CARD_H, CARD_GAP, CHIP_H, BAND_H = 264, 48, 52, 8, 32, 28
local function panel(parent)
    local f = CreateFrame("Frame", nil, parent)
    Kit.Fill(f, C.panel, 0.55)
    Kit.Edge(f, C.borderDim)
    return f
end
local function fitText(fs, text, size, least, width)
    local plain = tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    while size > least and Addon.UIKit.TextWidth(plain, size, fs) > width do size = size - 1 end
    Kit.SetFont(fs, size)
    fs:SetText(text)
    return Addon.UIKit.TextWidth(plain, size, fs) <= width
end
local function levelDot(parent, portrait, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f:SetPoint("CENTER", portrait, "BOTTOMLEFT", 5, 5)
    f:SetFrameLevel(portrait:GetFrameLevel() + 4)
    f.rim = f:CreateTexture(nil, "BACKGROUND")
    f.rim:SetAllPoints()
    f.rim:SetTexture(FDJ.Glyph("ui-disc"), nil, nil, "TRILINEAR")
    f.dot = f:CreateTexture(nil, "ARTWORK")
    f.dot:SetPoint("TOPLEFT", 1.5, -1.5)
    f.dot:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
    f.dot:SetTexture(FDJ.Glyph("ui-disc"), nil, nil, "TRILINEAR")
    f.dot:SetVertexColor(0.055, 0.055, 0.07)
    f.text = Kit.Text(f, size > 22 and 12 or 10, C.white, "CENTER")
    f.text:SetPoint("CENTER", 0.5, 0)
    function f:Paint(boss, dead)
        self:SetShown(boss.lv ~= nil and not boss.trash)
        if not boss.lv then return end
        self.text:SetText(boss.lv)
        local c = dead and C.muted or Kit.Difficulty(boss.lv) or C.text
        self.text:SetTextColor(c[1], c[2], c[3])
        self.rim:SetVertexColor(RGB(dead and C.good or boss.rare and TAG_RARE or C.border))
    end
    return f
end
local function tickOn(portrait, size)
    local mark = CreateFrame("Frame", nil, portrait)
    mark:SetAllPoints()
    mark:SetFrameLevel(portrait:GetFrameLevel() + 2)
    local veil = mark:CreateTexture(nil, "ARTWORK")
    veil:SetPoint("TOPLEFT", 2, -2)
    veil:SetPoint("BOTTOMRIGHT", -2, 2)
    veil:SetTexture(FDJ.Glyph("ui-dot"))
    veil:SetVertexColor(0, 0, 0, 0.5)
    local tick = Kit.Glyph(mark, "fc:icon-check", size, C.good, "OVERLAY")
    tick:SetPoint("CENTER")
    return mark
end
local function note(boss, d)
    if boss.sourceLabel then return boss.sourceLabel end
    if boss.reward then return "Quest rewards" end
    if boss.secret then return "Secret encounter" end
    if boss.unverified then return "Possible raid items" end
    if boss.uncertain then return "Reported loot" end
    if boss.trash then return d.raid and "From any enemy in the raid" or "From any enemy in the dungeon" end
    if boss.rare then return L.RARE end
end
local function plainTrash(row)
    return row.trash and not (row.sourceLabel or row.reward or row.secret or row.unverified or row.uncertain)
end
local function itemsText(boss) return #boss.loot == 1 and "1 item" or L.ITEMS_N:format(#boss.loot) end

function Overview:MakeBoss()
    local row = CreateFrame("Button", nil, self.list.content)
    row:SetHeight(ROW_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.bg = Kit.Fill(row, C.white, 0, "BACKGROUND", 0)
    row.wash = Kit.Gradient(row, "HORIZONTAL", C.accent, 0.34, 0.06, "BACKGROUND", 1)
    row.wash:SetAllPoints()
    row.strip = row:CreateTexture(nil, "ARTWORK")
    row.strip:SetPoint("TOPLEFT")
    row.strip:SetPoint("BOTTOMLEFT")
    row.strip:SetWidth(3)
    row.face = Kit.Portrait(row, 36)
    row.face:SetPoint("LEFT", 12, 0)
    row.face:EnableMouse(false)
    row.level = levelDot(row, row.face, 20)
    row.tick = tickOn(row.face, 18)
    row.name = Kit.Text(row, 12, C.tab)
    row.meta = Kit.Text(row, 11, C.muted)
    row.star = Kit.Glyph(row, "gui-star", 12, C.amber, "OVERLAY")
    row.star:SetPoint("RIGHT", -10, 0)
    row.name:SetPoint("TOPLEFT", 60, -9)
    row.meta:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -5)
    row:SetScript("OnEnter", function(self) self.bg:SetColorTexture(1, 1, 1, 0.045) end)
    row:SetScript("OnLeave", function(self) self.bg:SetColorTexture(1, 1, 1, 0) end)
    row:SetScript("OnClick", function(button, mouse)
        if mouse == "RightButton" then FDJ.BossMenu(button, button.boss) return end
        self:Pick(button.boss)
    end)
    return row
end

function Overview:MakeCard()
    local card = CreateFrame("Button", nil, self.loot.content)
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    card.hl = Kit.Fill(card, C.white, 0, "BACKGROUND", 1)
    card.icon = Kit.ItemIcon(card, Shelf.ICON)
    card.icon:SetPoint("LEFT", 4, 0)
    card.rule = Kit.Line(card, "BOTTOM", C.borderDim, 0.7)
    card.chance = Kit.Text(card, 12, C.white, "RIGHT")
    card.chance:SetPoint("RIGHT", -14, 0)
    card.track = card:CreateTexture(nil, "ARTWORK")
    card.track:SetSize(70, 3)
    card.track:SetPoint("RIGHT", -66, 0)
    Kit.Paint(card.track, C.white, 0.09)
    card.fill = card:CreateTexture(nil, "ARTWORK", nil, 1)
    card.fill:SetPoint("LEFT", card.track)
    card.fill:SetHeight(3)
    Kit.Paint(card.fill, C.accent, 0.9)
    card.icon:EnableMouse(false)
    card.star = Kit.Mark(card.icon, 14, "gui-star", C.amber, 6)
    card.star:SetPoint("TOPLEFT", card.icon, "TOPLEFT", -3, 3)
    card.name = Kit.Text(card, 12, C.text)
    card.name:SetSpacing(1)
    card.kind = Kit.Text(card, 11, C.muted)
    card:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0.06)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        FDJ.ItemTip(self.itemID)
        GameTooltip:AddLine(Addon.TrText(FDJ.WishHint(self.itemID)), 1, 0.72, 0.3)
        GameTooltip:Show()
    end)
    card:SetScript("OnLeave", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0)
        Kit.HideTip(self)
    end)
    card:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if IsControlKeyDown() then FDJ.PreviewItem(self.itemID) return end
            Runs.ToggleWish(self.itemID)
            if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
            return
        end
        local _, link = C_Item.GetItemInfo(self.itemID)
        if link and IsModifiedClick() then HandleModifiedItemClick(link) end
    end)
    return card
end

function Overview:MakeMove()
    local card = CreateFrame("Frame", nil, self.loot.content)
    Kit.Fill(card, C.field, 0.45)
    card.icon = Kit.SpellIcon(card, 38)
    card.icon:SetPoint("TOPLEFT", 7, -7)
    card.name = Kit.Text(card, 13, C.white)
    card.name:SetWordWrap(true)
    card.name:SetPoint("TOPLEFT", 56, -9)
    card.desc = Kit.Text(card, 12, C.muted)
    card.desc:SetWordWrap(true)
    card.desc:SetSpacing(3)
    card.desc:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -5)
    return card
end
local function dressMove(card, spell, width)
    warmSpell(spell)
    card.icon:SetSpell(spell)
    card:SetWidth(width)
    local desc = C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spell)
    if type(desc) ~= "string" then desc = "" end
    card.name:SetWidth(width - 56 - 12)
    card.name:SetText(C_Spell.GetSpellName(spell) or ("#" .. spell))
    card.desc:SetWidth(width - 56 - 12)
    card.desc:SetText(desc)
    card.name:ClearAllPoints()
    if desc == "" then card.name:SetPoint("LEFT", 56, 0) else card.name:SetPoint("TOPLEFT", 56, -9) end
    local h = 9 + math.ceil(card.name:GetStringHeight()) + 10
    if desc ~= "" then h = h + 5 + math.ceil(card.desc:GetStringHeight()) end
    return math.max(CARD_H, h)
end

function Overview:MakeChip()
    local chip = CreateFrame("Button", nil, self.loot.content)
    chip:SetHeight(CHIP_H)
    chip.icon = Kit.SpellIcon(chip, 28)
    chip.icon:SetPoint("LEFT", 4, 0)
    chip.name = Kit.Text(chip, 12, C.text)
    chip.name:SetPoint("LEFT", chip.icon, "RIGHT", 9, 0)
    chip.icon:EnableMouse(false)
    chip.mark = Kit.Line(chip, "BOTTOM", C.accent, 1, 4, 2)
    chip.hover = Kit.Fill(chip, C.white, 0.06)
    chip:SetScript("OnEnter", function(b)
        b.hover:Show()
        b.name:SetTone(C.white)
        b.icon:GetScript("OnEnter")(b.icon)
    end)
    chip:SetScript("OnLeave", function(b)
        b.hover:Hide()
        b.name:SetTone(b.mark:IsShown() and C.accent or C.text)
        b.icon:GetScript("OnLeave")(b.icon)
    end)
    chip:SetScript("OnHide", function(b)
        if GameTooltip:IsOwned(b.icon) then GameTooltip:Hide() end
        Kit.EdgeColor(b.icon, C.shadow, 0.9)
    end)
    chip:SetScript("OnClick", function(b)
        if IsModifiedClick("CHATLINK") then return b.icon:GetScript("OnClick")(b.icon) end
        self.focusSpell = self.focusSpell ~= b.icon.spell and b.icon.spell or nil
        self:Detail(self.boss)
    end)
    return chip
end
function Overview:MakeBand()
    local band = CreateFrame("Button", nil, self.loot.content)
    band:SetHeight(BAND_H)
    band.title = Kit.Text(band, 14, C.white)
    band.title:SetPoint("LEFT", 4, 0)
    band.count = Kit.Text(band, 12, C.muted)
    band.count:SetPoint("LEFT", band.title, "RIGHT", 9, 0)
    band.chev = Kit.Glyph(band, "fc:icon-chevron-down", 13, C.muted)
    band.chev:SetPoint("LEFT", band.count, "RIGHT", 7, 0)
    local function leave(b)
        b.chev:SetVertexColor(RGB(C.muted))
        b.title:SetTone(C.white)
        if GameTooltip:IsOwned(b) then Kit.HideTip(b) end
    end
    band:SetScript("OnEnter", function(b)
        if b.open == nil then return end
        b.title:SetTone(C.accent)
        b.chev:SetVertexColor(RGB(C.accent))
        Kit.Tip(b, b.open and "Collapse all" or "Expand all")
    end)
    band:SetScript("OnLeave", leave)
    band:SetScript("OnHide", leave)
    band:SetScript("OnClick", function(b)
        if b.open == nil then return end
        self.focusSpell = nil
        FDJ.db.window.moves = not FDJ.db.window.moves or nil
        self:Detail(self.boss)
    end)
    return band
end
function Overview:Band(text, count, y, width, open)
    local band = self.bands:Get()
    band:SetPoint("TOPLEFT", 0, -y)
    band.open = open
    band.title:SetText(Addon.Tr(text))
    band.count:SetText(count > 0 and count or "")
    band:EnableMouse(open ~= nil)
    band.chev:SetShown(open ~= nil)
    if open ~= nil then
        Kit.SetGlyph(band.chev, open and "fc:icon-chevron-up" or "fc:icon-chevron-down")
        width = math.min(width, 44 + math.ceil(band.title:GetStringWidth() + band.count:GetStringWidth()))
    end
    band:SetWidth(width)
    return y + BAND_H + 4
end

local function classNames(files)
    local out = {}
    for i, file in ipairs(files) do out[i] = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[file] or file end
    return table.concat(out, ", ")
end
local function dressCard(card, itemID, odds, width, size, given, at, last)
    card.itemID = itemID
    card:SetHeight(at.ROW)
    card.icon:SetSize(at.ICON, at.ICON)
    card.icon:SetPoint("LEFT", at.single and 10 or 4, 0)
    local bar = at.single and odds and true or false
    card.rule:SetShown(at.single and not last or false)
    card.chance:SetShown(bar)
    card.track:SetShown(bar)
    card.fill:SetShown(bar)
    if bar then
        card.chance:SetText(FDJ.DropPercent(odds) .. "%")
        card.fill:SetWidth(math.max(2, 70 * math.min(1, odds / 100)))
        odds = nil
    end
    card.icon:SetItem(itemID)
    local name, _, quality, _, _, kind, subKind, _, slot, _, _, class, subClass = C_Item.GetItemInfo(itemID)
    if not name then name, quality = FDJ.ItemLabel(itemID) end
    local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    Kit.EdgeColor(card.icon, qc and { qc.r, qc.g, qc.b } or C.borderDim, 0.9)
    local room = width - at.TEXT - (bar and 150 or 6)
    local one = Shelf.FitName(card.name, name or "", size, room, 30)
    card.name:ClearAllPoints()
    card.name:SetPoint("TOPLEFT", at.TEXT, one and -at.TOP or -2)
    card.name:SetTextColor(RGB(Shelf.NameColour(qc)))
    local bits = {}
    local token = FDJ.TierTokens[itemID]
    if token then
        bits[1] = classNames(token.classes)
    else
        local slotName = slot and slot ~= "" and _G[slot]
        if slotName == "" then slotName = nil end
        if class == 2 and slot ~= "INVTYPE_WEAPONMAINHAND" and slot ~= "INVTYPE_WEAPONOFFHAND" and subKind and subKind ~= "" then slotName = nil
        elseif not slotName and kind ~= subKind and class ~= 9 then slotName = kind end
        if slotName then bits[1] = slotName end
        if subKind and subKind ~= "" and subKind ~= slotName and not (class == 4 and subClass == 0 and slotName) then bits[#bits + 1] = subKind end
    end
    if given then bits[#bits + 1] = FDJ.Paint("quest", Addon.Tr("Quest reward")) end
    local owner = FDJ.EquipmentClass and FDJ.EquipmentClass[itemID]
    local cc = owner and RAID_CLASS_COLORS and RAID_CLASS_COLORS[owner]
    if cc then bits[#bits + 1] = ("|cff%02x%02x%02x%s|r"):format(cc.r * 255, cc.g * 255, cc.b * 255, LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[owner] or owner) end
    if FDJ.QuestNeeds[itemID] then bits[#bits + 1] = FDJ.Paint("quest", L.QUEST_ITEM) end
    if FDJ.TagOf[itemID] == "added" then bits[#bits + 1] = FDJ.Paint("good", Addon.TrAs("New", "badge")) end
    local dot = FDJ.Paint("dim", "  ·  ")
    local function line()
        local text = table.concat(bits, dot)
        if not odds then return text end
        return text .. (text ~= "" and dot or "") .. FDJ.Paint(odds >= 15 and C.white or C.text, FDJ.DropPercent(odds) .. "%")
    end
    while #bits > 1 and not fitText(card.kind, line(), at.KIND, 10, room) do table.remove(bits) end
    if #bits <= 1 then fitText(card.kind, line(), at.KIND, 8, room) end
    card.kind:ClearAllPoints()
    card.kind:SetPoint("TOPLEFT", at.TEXT, one and -at.UNDER or -32)
    Runs.PaintMark(card.star, itemID)
end

function Overview.New(parent)
    local self = setmetatable({ auto = true, pending = {} }, Overview)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints()
    self.frame = frame
    local side = panel(frame)
    side:SetPoint("TOPLEFT")
    side:SetPoint("BOTTOMLEFT")
    side:SetWidth(SIDE_W)
    self.title = Kit.Text(side, 15, C.accent)
    self.title:SetPoint("LEFT", side, "TOPLEFT", 14, -21)
    self.title:SetText(L.BOSSES)
    self.count = Kit.Text(side, 13, C.muted, "RIGHT")
    self.reset = Kit.IconButton(side, "fc:icon-reset", 22, L.RESET_RUN, function() Runs.Reset() end)
    self.reset:SetPoint("RIGHT", side, "TOPRIGHT", -9, -21)
    local track = side:CreateTexture(nil, "BORDER")
    track:SetPoint("TOPLEFT", 14, -37)
    track:SetPoint("TOPRIGHT", -14, -37)
    track:SetHeight(3)
    Kit.Paint(track, C.field)
    self.bar = side:CreateTexture(nil, "ARTWORK")
    self.bar:SetPoint("TOPLEFT", track)
    self.bar:SetHeight(3)
    Kit.Paint(self.bar, C.good)
    self.list = Kit.Scroller(side)
    self.list:SetPoint("TOPLEFT", 6, -48)
    self.list:SetPoint("BOTTOMRIGHT", -4, 6)
    self.rows = Kit.Pool(function() return self:MakeBoss() end)
    self.rules = {}
    for i = 1, 2 do
        local t = self.list.content:CreateTexture(nil, "ARTWORK")
        Addon.UIKit.PixelLine(t)
        Kit.Paint(t, C.border, 0.8)
        self.rules[i] = t
    end

    local main = panel(frame)
    main:SetPoint("TOPLEFT", side, "TOPRIGHT", 10, 0)
    main:SetPoint("BOTTOMRIGHT")
    self.main = main
    self.wash = Kit.Gradient(main, "HORIZONTAL", C.accent, 0.13, 0, "BACKGROUND", 1)
    self.wash:SetPoint("TOPLEFT", 1, -1)
    self.wash:SetPoint("TOPRIGHT", -1, -1)
    self.wash:SetHeight(68)
    self.face = Kit.Portrait(main, 48)
    self.face:SetPoint("LEFT", self.wash, "LEFT", 13, 0)
    self.level = levelDot(main, self.face, 22)
    self.tick = tickOn(self.face, 24)
    self.name = Kit.Text(main, 17, C.white)
    self.meta = Kit.Text(main, 11, C.muted)
    self.meta:SetPoint("LEFT", self.face, "RIGHT", 14, -11)
    self.loot = Kit.Scroller(main)
    self.cards = Kit.Pool(function() return self:MakeCard() end)
    self.moves = Kit.Pool(function() return self:MakeMove() end)
    self.chips = Kit.Pool(function() return self:MakeChip() end)
    self.bands = Kit.Pool(function() return self:MakeBand() end)
    self.plan = CreateFrame("Frame", nil, self.loot.content)
    self.plan:SetPoint("TOPLEFT")
    Kit.Fill(self.plan, C.field, 0.45)
    self.explanation = Kit.Text(self.plan, 12, C.muted)
    self.explanation:SetWordWrap(true)
    self.explanation:SetSpacing(3)
    self.board = CreateFrame("Frame", nil, self.loot.content)
    Kit.Fill(self.board, C.field, 0.45)
    Kit.Edge(self.board, C.borderDim)
    self:MakeStage(main)
    self.tip = Kit.Text(self.plan, 12, C.text)
    self.tip:SetWordWrap(true)
    self.tip:SetSpacing(4)
    self.tip:SetPoint("TOPLEFT", 11, -10)
    self.heads = Kit.Pool(function()
        local t = Kit.Text(self.loot.content, 12, C.accent)
        return t
    end)
    self.none = Kit.Text(main, 13, C.dim, "CENTER")
    self.none:SetPoint("CENTER", 0, -30)

    local key = "bossoverview" .. tostring(self)
    local function refresh()
        if not frame:IsVisible() then return end
        if IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) then
            FDJ.Debounce(key, 0.15, refresh)
            return
        end
        self:Refresh()
    end
    FDJ:On("FDJ_KILLS", refresh)
    FDJ:On("FDJ_WISHES", refresh)
    local function loaded(id)
        if id and self.pending[id] and frame:IsVisible() then
            self.pending[id] = nil
            FDJ.Debounce(key, 0.1, refresh)
        end
    end
    FDJ:On("GET_ITEM_INFO_RECEIVED", loaded)
    FDJ:On("ITEM_DATA_LOAD_RESULT", loaded)
    FDJ:On("SPELL_DATA_LOAD_RESULT", function(id)
        if FDJ.Secret(id) or not self.reading or not frame:IsVisible() then return end
        for _, spell in ipairs(self.boss and self.boss.spells or {}) do
            if spell == id then FDJ.Debounce(key, 0.05, refresh) return end
        end
    end)
    frame:SetScript("OnShow", function() self:Refresh() end)
    main:SetScript("OnSizeChanged", function() if frame:IsVisible() then FDJ.Debounce(key, 0.03, refresh) end end)
    return self
end

local function listOf(d)
    local trash, out, rest = {}, {}, {}
    for _, boss in ipairs(d.bosses) do out[#out + 1] = boss end
    for _, row in ipairs(d.lootRows or {}) do
        if row.trash and #row.loot > 0 then
            local to = plainTrash(row) and trash or rest
            to[#to + 1] = row
        end
    end
    return out, trash, rest
end

function Overview:SetDungeon(d)
    if self.dungeon ~= d then
        self.dungeon, self.boss, self.auto = d, nil, true
        self.list:To(0)
        self.loot:To(0)
    end
    self:Refresh()
end

function Overview:Pick(boss)
    self.boss, self.auto = boss, false
    self.loot:To(0)
    self:Refresh()
    local y = self.offsets and self.offsets[boss]
    if y then
        local top, tall = self.list:GetVerticalScroll() or 0, self.list:GetHeight() or 0
        if y < top or y + ROW_H > top + tall then self.list:To(y - tall / 2 + ROW_H / 2) end
    end
end

function Overview:Refresh()
    local d = self.dungeon
    if not d or not self.frame:IsVisible() then return end
    local bosses, trash, rest = listOf(d)
    if self.auto then
        self.boss = nil
        for _, boss in ipairs(bosses) do if not Runs.Killed(boss) then self.boss = boss break end end
        self.boss = self.boss or bosses[1] or trash[1] or rest[1]
    end
    local kills, total = Runs.Count(d), #bosses
    local running = not d.raid and kills > 0
    self.reset:SetShown(running)
    self.count:ClearAllPoints()
    if running then self.count:SetPoint("RIGHT", self.reset, "LEFT", -5, 0)
    else self.count:SetPoint("RIGHT", self.reset, "RIGHT", -5, 0) end
    self.count:SetText(running and FDJ.Paint("good", kills) .. FDJ.Paint("dim", " / ") .. FDJ.Paint("text", total) or tostring(total))
    self.bar:SetShown(running)
    self.bar:SetWidth(math.max(0.01, (SIDE_W - 28) * math.min(1, total > 0 and kills / total or 0)))
    self.rows:Reset()
    self.offsets = {}
    local y = 0
    local function add(boss)
        local row = self.rows:Get()
        row.boss = boss
        self.offsets[boss] = y
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", self.list.content, "RIGHT")
        local on, dead = boss == self.boss, Runs.Killed(boss)
        row.wash:SetShown(on)
        row.strip:SetShown(on or dead)
        row.strip:SetColorTexture(RGB(on and C.accent or C.good, on and 1 or 0.55))
        row.face:SetCreature(boss.face, boss.icon)
        row.face.face:SetDesaturated(dead)
        row.face.ring:SetVertexColor(RGB(on and C.accent or dead and C.good or boss.rare and TAG_RARE or C.border))
        row.level:Paint(boss, dead)
        row.tick:SetShown(dead)
        local wished = false
        for _, item in ipairs(boss.loot) do if Runs.IsWished(item) then wished = true break end end
        row.star:SetShown(wished)
        fitText(row.name, boss.n, 12, 10, SIDE_W - 60 - 42)
        row.name:SetTone(on and C.white or dead and C.muted or C.tab)
        local bits = {}
        if dead then bits[#bits + 1] = FDJ.Paint("good", "Killed") end
        if boss.rare then bits[#bits + 1] = FDJ.Paint(TAG_RARE, L.RARE) end
        bits[#bits + 1] = #boss.loot > 0 and itemsText(boss) or "Loot not known yet"
        row.meta:SetText(table.concat(bits, FDJ.Paint("dim", "  ·  ")))
        y = y + ROW_H + 3
    end
    for i, group in ipairs({ trash, bosses, rest }) do
        local line = self.rules[i - 1]
        if line then
            local on = #group > 0 and y > 0
            line:SetShown(on)
            if on then
                line:ClearAllPoints()
                line:SetPoint("TOPLEFT", 8, -(y + 4))
                line:SetPoint("RIGHT", self.list.content, "RIGHT", -8, 0)
                y = y + 12
            end
        end
        for _, boss in ipairs(group) do add(boss) end
    end
    self.list:SetContentHeight(y)
    self:Detail(self.boss)
end

function Overview:Detail(boss)
    if self.detailBoss ~= boss then self.detailBoss, self.focusSpell = boss, nil end
    self.explanation:Hide()
    self.cards:Reset()
    self.moves:Reset()
    self.chips:Reset()
    self.bands:Reset()
    self.heads:Reset()
    self.board:Hide()
    self.plan:Hide()
    self.reading = false
    wipe(self.pending)
    local d = self.dungeon
    for _, w in ipairs({ self.face, self.name, self.meta, self.wash }) do w:SetShown(boss ~= nil) end
    if not boss then
        self.stage:Hide()
        self.level:Hide()
        self.tick:Hide()
        self.none:SetText("")
        return
    end
    local wide = math.max(300, self.main:GetWidth() or 0)
    local dead = Runs.Killed(boss)
    self.face:SetCreature(boss.face, boss.icon)
    self.face.face:SetDesaturated(dead)
    self.face.ring:SetVertexColor(RGB(dead and C.good or boss.rare and TAG_RARE or C.accent))
    self.level:Paint(boss, dead)
    self.tick:SetShown(dead)
    local spells = boss.spells or {}
    local tip = advice(boss)
    self.reading = #spells > 0
    local staged = self.stage.model and boss.face ~= nil and not boss.trash and wide >= 600
    local stageW = math.min(290, math.floor(wide * 0.35))
    local room = wide - 92 - (staged and stageW or 0)
    local one = fitText(self.name, boss.n, 17, 13, room)
    self.name:SetWordWrap(not one)
    self.name:SetWidth(one and 0 or room)
    local bits = {}
    if dead then bits[#bits + 1] = FDJ.Paint("good", L.KILLED_THIS_RUN) end
    bits[#bits + 1] = note(boss, d)
    self.name:ClearAllPoints()
    self.name:SetPoint("LEFT", self.face, "RIGHT", 14, #bits > 0 and 10 or 0)
    fitText(self.meta, table.concat(bits, FDJ.Paint("dim", "  ·  ")), 11, 10, room)
    local headH = staged and STAGE_H or 68
    self.wash:SetHeight(headH)
    if staged then self:ShowStage(boss, d, stageW) else self.stage:Hide() end
    self.loot:ClearAllPoints()
    self.loot:SetPoint("TOPLEFT", 14, -headH - 10)
    self.loot:SetPoint("BOTTOMRIGHT", -6, 10)
    local list = {}
    for i, itemID in ipairs(boss.loot) do
        list[i] = { itemID, boss.odds and boss.odds[i] or nil }
        if C_Item.GetItemInfo(itemID) == nil and not FDJ.ItemMissing(itemID) then
            self.pending[itemID] = true
            FDJ.RequestItem(itemID, true)
        end
    end
    local function idOf(e) return e[1] end
    local tall = math.max(100, (self.main:GetHeight() or 0) - headH - 20)
    local width, y, at, lay = wide - 30, 0
    if #spells > 0 or tip then y = self:Fight(spells, tip, width, #list > 0) end
    if y > 0 and #list > 0 then y = self:Band("Items", #list, y + 6, width) end
    if #list * Shelf.LIST.ROW + y <= tall or #list < 9 then at = Shelf.LIST
    else at, lay = Shelf, Shelf.Lay(list, idOf, width - 20, tall - y - 16) end
    self.none:SetText(y == 0 and #list == 0 and "Loot not known yet" or "")
    if #list == 0 then self.loot:SetContentHeight(math.max(1, y)) return end
    self.board:ClearAllPoints()
    self.board:SetPoint("TOPLEFT", 0, -y)
    self.board:SetSize(width, at.single and #list * at.ROW or lay.height + 16)
    self.board:Show()
    local left = at.single and 0 or 10
    if at.single then
        lay = { w = width, height = #list * at.ROW, labels = {}, rows = {} }
        for i, e in ipairs(Shelf.Sorted(list, idOf)) do lay.rows[i] = { e = e, x = 0, y = (i - 1) * at.ROW } end
    end
    if left > 0 then y = y + 8 end
    for _, l in ipairs(lay.labels) do
        local h = self.heads:Get()
        h:SetParent(self.board)
        h:SetPoint("BOTTOMLEFT", self.loot.content, "TOPLEFT", left + l.x + 4, -(y + l.y + Shelf.LABEL - 7))
        h:SetText(Addon.Tr(l.text) .. FDJ.Paint("muted", "  " .. l.count))
    end
    local size = at.NAME
    for i, r in ipairs(lay.rows) do
        local card = self.cards:Get()
        card:SetPoint("TOPLEFT", left + r.x, -(y + r.y))
        card:SetWidth(lay.w)
        card:SetFrameLevel(self.board:GetFrameLevel() + 2)
        dressCard(card, r.e[1], r.e[2], lay.w, size, boss.given and boss.given[r.e[1]], at, i == #lay.rows)
    end
    self.loot:SetContentHeight(math.max(1, y + lay.height + left + 2))
end

local function frameBoss(m)
    if m.SetPortraitZoom then pcall(m.SetPortraitZoom, m, 0) end
    if m.SetPosition then pcall(m.SetPosition, m, 0, 0, -0.08) end
    if m.SetCamDistanceScale then pcall(m.SetCamDistanceScale, m, 1.24) end
    if m.SetFacing then pcall(m.SetFacing, m, m.turn) end
end
function Overview:MakeStage(main)
    local s = CreateFrame("Frame", nil, main)
    s:SetPoint("TOPRIGHT", -1, -1)
    s:SetSize(220, STAGE_H - 1)
    s:SetClipsChildren(true)
    s.art = s:CreateTexture(nil, "BACKGROUND", nil, -2)
    s.art:SetAllPoints()
    if s.art.SetGradient and CreateColor then
        s.art:SetGradient("HORIZONTAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.75))
    else
        s.art:SetAlpha(0.3)
    end
    s.light = s:CreateTexture(nil, "BORDER", nil, 1)
    s.light:SetTexture(UI .. "glow-soft")
    s.light:SetBlendMode("ADD")
    s.floor = s:CreateTexture(nil, "BORDER", nil, 2)
    s.floor:SetTexture(UI .. "glow-soft")
    s.floor:SetBlendMode("ADD")
    local ok, m = pcall(CreateFrame, "PlayerModel", nil, s)
    if ok and m then
        m:EnableMouse(true)
        m.turn = 0
        local keep = m.SetKeepModelOnHide and pcall(m.SetKeepModelOnHide, m, true)
        m:SetScript("OnModelLoaded", frameBoss)
        m:SetScript("OnShow", function(model)
            if not s.face then return end
            if not keep then pcall(model.SetDisplayInfo, model, s.face) end
            frameBoss(model)
        end)
        m:SetScript("OnMouseDown", function(self)
            local from, start = GetCursorPosition(), self.turn
            self:SetScript("OnUpdate", function()
                self.turn = start + (GetCursorPosition() - from) / 90
                self:SetFacing(self.turn)
            end)
        end)
        local function drop(self) self:SetScript("OnUpdate", nil) end
        m:SetScript("OnMouseUp", drop)
        m:SetScript("OnHide", drop)
        s.model = m
    end
    s:Hide()
    self.stage = s
end
function Overview:ShowStage(boss, d, width)
    local s = self.stage
    s:SetWidth(width)
    s:Show()
    local tall = s:GetHeight()
    FDJ.Journal.PaintTallArt(s.art, d, width, tall)
    local a = C.accent
    s.light:SetVertexColor(a[1], a[2], a[3], 0.34)
    s.light:SetSize(tall * 1.6, tall * 1.2)
    s.floor:SetVertexColor(a[1], a[2], a[3], 0.45)
    s.floor:SetSize(tall * 1.15, tall * 0.27)
    local m = s.model
    local x = math.floor(width * 0.08)
    s.light:SetPoint("CENTER", s, "BOTTOM", x, tall * 0.5)
    s.floor:SetPoint("CENTER", s, "BOTTOM", x, tall * 0.075)
    if not m then return end
    m:ClearAllPoints()
    m:SetPoint("TOP", s, "TOP", x, -6)
    m:SetSize(width - 2 * x - 2, tall)
    if s.face == boss.face then return end
    m.turn = 0
    if m.ClearModel then pcall(m.ClearModel, m) end
    if pcall(m.SetDisplayInfo, m, boss.face) then
        s.face = boss.face
        frameBoss(m)
    else
        s.face = nil
        s:Hide()
    end
end

function Overview:Fight(spells, tip, width, folds)
    local open = not folds or FDJ.db.window.moves == true
    local y = 0
    if #spells > 0 then
        if folds then y = self:Band(L.ABILITIES, #spells, y, width, open) else y = self:Band(L.ABILITIES, #spells, y, width) end
    end
    local card, inset = y, 0
    self.tip:SetText(tip or "")
    if tip then
        self.tip:SetWidth(width - 22)
        inset = 10 + math.ceil(self.tip:GetStringHeight())
    end
    local function frame(h)
        self.plan:ClearAllPoints()
        self.plan:SetPoint("TOPLEFT", 0, -card)
        self.plan:SetSize(width, h)
        self.plan:Show()
        return card + h
    end
    if not open then
        local x, room, selected = 0, width - 14
        local function endRow()
            y = y + CHIP_H + 4
            if selected then
                local text = C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(selected)
                local desc = self.explanation
                desc:SetWidth(room - 8)
                desc:SetText(type(text) == "string" and text ~= "" and text or Addon.Tr("No description available."))
                desc:ClearAllPoints()
                desc:SetPoint("TOPLEFT", 11, card - y - 4)
                desc:Show()
                y = y + 12 + math.ceil(desc:GetStringHeight())
            end
            x, selected = 0, nil
        end
        y = y + inset + 9
        for _, spell in ipairs(spells) do
            local chip = self.chips:Get()
            warmSpell(spell)
            chip.icon:SetSpell(spell)
            chip.name:SetWidth(0)
            chip.name:SetText(C_Spell.GetSpellName(spell) or ("#" .. spell))
            local w = math.min(room, 51 + math.ceil(Addon.UIKit.FullWidth(chip.name)))
            if x > 0 and x + w > room then endRow() end
            local focused = spell == self.focusSpell
            if focused then selected = spell end
            chip.name:SetWidth(w - 47)
            chip.name:SetTone(focused and C.accent or C.text)
            chip.mark:SetShown(focused)
            chip.hover:Hide()
            chip:SetWidth(w)
            chip:SetPoint("TOPLEFT", x + 7, -y)
            chip:SetFrameLevel(self.plan:GetFrameLevel() + 2)
            x = x + w + 4
        end
        if x > 0 then endRow() end
        return frame(y + (#spells > 0 and 5 or 1) - card) + 6
    end
    if tip then y = frame(inset + 10) + CARD_GAP end
    local cols = width >= 520 and 2 or 1
    local cardW = math.floor((width - (cols - 1) * CARD_GAP) / cols)
    for i = 1, #spells, cols do
        local line, tall = {}, 0
        for k = 0, cols - 1 do
            local spell = spells[i + k]
            if spell then
                local card = self.moves:Get()
                line[#line + 1] = card
                card:SetPoint("TOPLEFT", k * (cardW + CARD_GAP), -y)
                tall = math.max(tall, dressMove(card, spell, cardW))
            end
        end
        for _, card in ipairs(line) do card:SetHeight(tall) end
        y = y + tall + CARD_GAP
    end
    return y
end
