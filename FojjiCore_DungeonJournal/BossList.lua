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
    b.star = b:CreateTexture(nil, "OVERLAY", nil, 7)
    b.star:SetSize(12, 12)
    b.star:SetPoint("TOPRIGHT", 3, 3)
    b.star:SetTexture(FDJ.Glyph("mark-star"))
    b.star:SetVertexColor(RGB(C.amber))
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
    row.check = head:CreateTexture(nil, "OVERLAY")
    row.check:SetSize(14, 14)
    row.check:SetPoint("BOTTOMRIGHT", row.portrait, "BOTTOMRIGHT", 3, -2)
    row.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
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

local SIDE_W, ROW_H, CARD_H, CARD_GAP = 292, 48, 52, 8
local function panel(parent)
    local f = CreateFrame("Frame", nil, parent)
    Kit.Fill(f, C.panel, 0.55)
    Kit.Edge(f, C.borderDim)
    return f
end
local function fitText(fs, text, size, least, width)
    local plain = tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    while size > least and Addon.UIKit.TextWidth(plain, size) > width do size = size - 1 end
    Kit.SetFont(fs, size)
    fs:SetText(text)
    return Addon.UIKit.TextWidth(plain, size) <= width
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
    local tick = mark:CreateTexture(nil, "OVERLAY")
    tick:SetSize(size, size)
    tick:SetPoint("CENTER")
    tick:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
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
    row.name = Kit.Text(row, 13, C.white)
    row.meta = Kit.Text(row, 11, C.muted)
    row.star = row:CreateTexture(nil, "OVERLAY")
    row.star:SetSize(12, 12)
    row.star:SetPoint("RIGHT", -10, 0)
    row.star:SetTexture(FDJ.Glyph("mark-star"))
    row.star:SetVertexColor(RGB(C.amber))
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
    card:SetHeight(CARD_H)
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    Kit.Fill(card, C.field, 0.75)
    Kit.Edge(card, C.borderDim)
    card.hl = Kit.Fill(card, C.white, 0, "BACKGROUND", 1)
    card.icon = Kit.ItemIcon(card, 38)
    card.icon:SetPoint("LEFT", 7, 0)
    card.icon:EnableMouse(false)
    card.star = card.icon:CreateTexture(nil, "OVERLAY", nil, 7)
    card.star:SetSize(14, 14)
    card.star:SetPoint("TOPLEFT", card.icon, "TOPLEFT", -5, 5)
    card.star:SetTexture(FDJ.Glyph("mark-star"))
    card.name = Kit.Text(card, 13, C.text)
    card.kind = Kit.Text(card, 11, C.muted)
    card.odds = Kit.Text(card, 12, C.muted, "RIGHT")
    card.odds:SetPoint("BOTTOMRIGHT", -10, 9)
    card:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0.05)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        FDJ.ItemTip(self.itemID)
        GameTooltip:AddLine(FDJ.WishHint(self.itemID), 1, 0.72, 0.3)
        GameTooltip:Show()
    end)
    card:SetScript("OnLeave", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0)
        Kit.HideTip()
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
    Kit.Fill(card, C.field, 0.75)
    Kit.Edge(card, C.borderDim)
    card.icon = Kit.SpellIcon(card, 38)
    card.icon:SetPoint("TOPLEFT", 7, -7)
    card.name = Kit.Text(card, 14, C.white)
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

local function dressCard(card, itemID, odds, width)
    card.itemID = itemID
    card.icon:SetItem(itemID)
    local name, _, quality, _, _, kind, subKind, _, slot, _, _, class, subClass = C_Item.GetItemInfo(itemID)
    if not name then name, quality = FDJ.ItemLabel(itemID) end
    local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    local chance = odds and FDJ.DropPercent(odds) or ""
    card.odds:SetText(chance ~= "" and chance .. "%" or "")
    local room = width - 54 - 10
    local one = fitText(card.name, name, 13, 11, room)
    card.name:SetWordWrap(not one)
    card.name:SetWidth(one and 0 or room)
    if not one then
        for size = 11, 8, -1 do
            Kit.SetFont(card.name, size)
            card.name:SetText(name)
            if card.name:GetStringHeight() <= size * 2.8 then break end
        end
    end
    card.name:ClearAllPoints()
    card.name:SetPoint("TOPLEFT", card, "TOPLEFT", 54, one and -11 or -5)
    if qc then card.name:SetTextColor(qc.r, qc.g, qc.b) else card.name:SetTextColor(RGB(C.text)) end
    local bits = {}
    local slotName = slot and slot ~= "" and _G[slot]
    if slotName == "" then slotName = nil end
    if class == 2 and slot ~= "INVTYPE_WEAPONMAINHAND" and slot ~= "INVTYPE_WEAPONOFFHAND" and subKind and subKind ~= "" then slotName = nil
    elseif not slotName and kind ~= subKind then slotName = kind end
    if slotName then bits[1] = slotName end
    if subKind and subKind ~= "" and subKind ~= slotName and not (class == 4 and subClass == 0 and slotName) then bits[#bits + 1] = subKind end
    local owner = FDJ.EquipmentClass and FDJ.EquipmentClass[itemID]
    local cc = owner and RAID_CLASS_COLORS and RAID_CLASS_COLORS[owner]
    if cc then bits[#bits + 1] = ("|cff%02x%02x%02x%s|r"):format(cc.r * 255, cc.g * 255, cc.b * 255, LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[owner] or owner) end
    if FDJ.QuestNeeds[itemID] then bits[#bits + 1] = FDJ.Paint("quest", L.QUEST_ITEM) end
    local left = room - (chance ~= "" and Addon.UIKit.TextWidth(chance .. "%", 12) + 8 or 0)
    local dot = FDJ.Paint("dim", "  ·  ")
    local line = table.concat(bits, dot)
    if FDJ.TagOf[itemID] == "added" then
        for _, tag in ipairs({ L.TAG_ADDED, Addon.Tr("New") }) do
            local more = line .. (line ~= "" and dot or "") .. FDJ.Paint("good", tag)
            if fitText(card.kind, more, 11, 11, left) then line = more break end
        end
    end
    if not fitText(card.kind, line, 11, 10, left) then
        if class == 9 and #bits > 1 then table.remove(bits, 1) end
        fitText(card.kind, table.concat(bits, " "), 10, 8, left)
    end
    card.kind:ClearAllPoints()
    card.kind:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 54, one and 10 or 5)
    Runs.PaintMark(card.star, itemID)
end

local GROUPS = { "Gear", "Recipes", "Other" }
local function groupOf(itemID)
    local class = C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(itemID))
    return (class == 2 or class == 4) and 1 or class == 9 and 2 or 3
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
    self.wash:SetHeight(86)
    self.face = Kit.Portrait(main, 62)
    self.face:SetPoint("TOPLEFT", 16, -13)
    self.level = levelDot(main, self.face, 26)
    self.tick = tickOn(self.face, 28)
    self.name = Kit.Text(main, 21, C.white)
    self.name:SetPoint("LEFT", main, "TOPLEFT", 94, -34)
    self.meta = Kit.Text(main, 12, C.muted)
    self.meta:SetPoint("LEFT", main, "TOPLEFT", 95, -58)
    self.mode = "items"
    self.modes = Kit.Segmented(main, { { "items", "Items" }, { "abilities", L.ABILITIES } }, function(mode)
        if self.mode == mode then return end
        self.mode = mode
        self.loot:To(0)
        self:Refresh()
    end)
    self.modes:SetSize(198, 28)
    self.modes:SetPoint("RIGHT", main, "TOPRIGHT", -16, -44)
    self.modes:Select("items", true)
    self.loot = Kit.Scroller(main)
    self.cards = Kit.Pool(function() return self:MakeCard() end)
    self.moves = Kit.Pool(function() return self:MakeMove() end)
    self.plan = CreateFrame("Frame", nil, self.loot.content)
    self.plan:SetPoint("TOPLEFT")
    Kit.Fill(self.plan, C.accent, 0.09)
    self.plan.strip = self.plan:CreateTexture(nil, "ARTWORK")
    self.plan.strip:SetPoint("TOPLEFT")
    self.plan.strip:SetPoint("BOTTOMLEFT")
    self.plan.strip:SetWidth(3)
    Kit.Paint(self.plan.strip, C.accent)
    self.tip = Kit.Text(self.plan, 13, C.text)
    self.tip:SetWordWrap(true)
    self.tip:SetSpacing(4)
    self.tip:SetPoint("TOPLEFT", 15, -11)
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
        self.mode = "items"
        self.modes:Select("items", true)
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
        fitText(row.name, boss.n, 13, 10, SIDE_W - 60 - 42)
        row.name:SetTone(dead and not on and C.muted or C.white)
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
    self.cards:Reset()
    self.moves:Reset()
    self.heads:Reset()
    self.plan:Hide()
    self.reading = false
    wipe(self.pending)
    local d = self.dungeon
    for _, w in ipairs({ self.face, self.name, self.meta, self.wash }) do w:SetShown(boss ~= nil) end
    if not boss then
        self.level:Hide()
        self.tick:Hide()
        self.modes:Hide()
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
    local fights = #spells > 0 or tip ~= nil
    local both = fights and #boss.loot > 0
    self.modes:SetShown(both)
    self.reading = fights and (not both or self.mode == "abilities")
    local room = wide - 94 - 16 - (both and self.modes:GetWidth() + 14 or 0)
    local one = fitText(self.name, boss.n, 21, 14, room)
    self.name:SetWordWrap(not one)
    self.name:SetWidth(one and 0 or room)
    local bits = {}
    if dead then bits[#bits + 1] = FDJ.Paint("good", L.KILLED_THIS_RUN) end
    bits[#bits + 1] = note(boss, d) or L.TAG_BOSS
    if #boss.loot > 0 then bits[#bits + 1] = itemsText(boss) end
    if #spells > 0 then bits[#bits + 1] = #spells == 1 and "1 ability" or L.ABILITIES_N:format(#spells) end
    self.meta:SetText(table.concat(bits, FDJ.Paint("dim", "  ·  ")))
    self.loot:ClearAllPoints()
    self.loot:SetPoint("TOPLEFT", 14, -99)
    self.loot:SetPoint("BOTTOMRIGHT", -6, 10)
    self.none:SetText(not self.reading and #boss.loot == 0 and "Loot not known yet" or "")
    local width = wide - 14 - 16
    if self.reading then
        local y = 0
        if tip then
            self.plan:SetWidth(width)
            self.tip:SetWidth(width - 30)
            self.tip:SetText(tip)
            local h = math.ceil(self.tip:GetStringHeight()) + 22
            self.plan:SetHeight(h)
            self.plan:Show()
            y = h + CARD_GAP
        end
        local cols = width >= 560 and 2 or 1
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
        self.loot:SetContentHeight(math.max(1, y - CARD_GAP))
        return
    end
    local groups, kinds = { {}, {}, {} }, 0
    for i, itemID in ipairs(boss.loot) do
        local g = groups[groupOf(itemID)]
        if #g == 0 then kinds = kinds + 1 end
        g[#g + 1] = { itemID, boss.odds and boss.odds[i] or nil }
        if C_Item.GetItemInfo(itemID) == nil and not FDJ.ItemMissing(itemID) then
            self.pending[itemID] = true
            FDJ.RequestItem(itemID, true)
        end
    end
    local high = math.max(100, (self.main:GetHeight() or 0) - 99 - 10)
    local function tall(cols)
        local h = 0
        for _, g in ipairs(groups) do
            if #g > 0 then h = h + (kinds > 1 and 24 or 0) + math.ceil(#g / cols) * (CARD_H + CARD_GAP) end
        end
        return h
    end
    local cols = width < 460 and 1 or 2
    if cols == 2 and width >= 640 and tall(2) - CARD_GAP > high then cols = 3 end
    local cardW = math.floor((width - (cols - 1) * CARD_GAP) / cols)
    local y = 0
    for k, g in ipairs(groups) do
        if #g > 0 then
            if kinds > 1 then
                local h = self.heads:Get()
                h:SetPoint("TOPLEFT", 1, -(y + 2))
                h:SetText(GROUPS[k])
                y = y + 22
            end
            for i, e in ipairs(g) do
                local card = self.cards:Get()
                card:SetPoint("TOPLEFT", ((i - 1) % cols) * (cardW + CARD_GAP), -(y + math.floor((i - 1) / cols) * (CARD_H + CARD_GAP)))
                card:SetWidth(cardW)
                dressCard(card, e[1], e[2], cardW)
            end
            y = y + math.ceil(#g / cols) * (CARD_H + CARD_GAP) + 4
        end
    end
    self.loot:SetContentHeight(math.max(1, y - CARD_GAP))
end
