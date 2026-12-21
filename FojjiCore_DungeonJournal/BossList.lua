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
-- the wide rows share the quest cards' look: the same parting dot and the same blue-grey tag
local CARD_DOT = FDJ.Paint("dim", "  ·  ")
local TAG_RARE = { 0.52, 0.72, 0.96 }
local CARD_ICON = 24

function BossList.New(parent, wide)
    local self = setmetatable({}, BossList)
    self.open = {}
    self.pendingLoot = {}
    self.visibleSpells = {}
    local lootKey = "bosslist" .. tostring(self)
    local spellKey = "bossspell" .. tostring(self)
    self.wide = wide
    self.filter = ""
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

function BossList:SetFilter(text)
    self.filter = (text or ""):lower()
    self:Refresh()
end

function BossList:Expand(boss, only)
    if only then self.open = {} end
    self.open[boss] = true
    self:Refresh()
    if self.offsets and self.offsets[boss] then self.scroll:To(self.offsets[boss]) end
end

function BossList:ExpandAll(on)
    self.open = {}
    if on and self.dungeon then
        for _, boss in ipairs(self.dungeon.lootRows or self.dungeon.bosses) do self.open[boss] = true end
    end
    self:Refresh()
end

function BossList:AllOpen()
    if not self.dungeon then return false end
    for _, boss in ipairs(self.dungeon.lootRows or self.dungeon.bosses) do
        if not self.open[boss] then return false end
    end
    return true
end

local function itemMatches(itemID, needle)
    if needle == "" then return true end
    local name = C_Item.GetItemInfo(itemID)
    return name ~= nil and name:lower():find(needle, 1, true) ~= nil
end

local function spellRow(parent, wide)
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(wide and 40 or 24)
    b.icon = Kit.SpellIcon(b, wide and 26 or 20)
    b.icon:SetPoint("TOPLEFT", 0, wide and -2 or -1)
    b.name = Kit.Text(b, "small", C.white)
    b.name:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 10, wide and -1 or -3)
    b.name:SetWordWrap(true)
    if wide then
        b.desc = Kit.Text(b, "small", C.muted)
        b.desc:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -4)
        b.desc:SetWordWrap(true)
        b.desc:SetJustifyV("TOP")
        b.desc:SetSpacing(2)
    end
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

local function lootRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(36)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.hl = Kit.Fill(row, C.white, 0, "BACKGROUND", 1)
    row.icon = Kit.ItemIcon(row, 28)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:EnableMouse(false)
    row.star = row.icon:CreateTexture(nil, "OVERLAY", nil, 7)
    row.star:SetSize(13, 13)
    row.star:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -4, 4)
    row.star:SetTexture(FDJ.Glyph("mark-star"))
    row.star:SetVertexColor(RGB(C.amber))
    row.odds = Kit.Text(row, "small", C.white, "RIGHT")
    row.odds:SetPoint("RIGHT", -6, 0)
    row.odds:SetWidth(44)
    row.name = Kit.Text(row, "small", C.text)
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 9, -1)
    row.name:SetPoint("RIGHT", row.odds, "LEFT", -6, 0)
    row.kind = Kit.Text(row, "tiny", C.muted)
    row.kind:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    row.kind:SetPoint("RIGHT", row.odds, "LEFT", -6, 0)
    row:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0.04)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        FDJ.ItemTip(self.itemID)
        GameTooltip:AddLine(FDJ.WishHint(self.itemID), 1, 0.72, 0.3)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0)
        Kit.HideTip()
    end)
    row:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if IsControlKeyDown() then FDJ.PreviewItem(self.itemID) return end
            Runs.ToggleWish(self.itemID)
            if GameTooltip:IsOwned(self) and self:GetScript("OnEnter") then self:GetScript("OnEnter")(self) end
            return
        end
        local _, link = C_Item.GetItemInfo(self.itemID)
        if link and IsModifiedClick() then HandleModifiedItemClick(link) end
    end)
    function row:SetItem(itemID, odds)
        self.itemID = itemID
        self.icon:SetItem(itemID)
        local name, _, quality, _, _, kind, subKind, _, slot = C_Item.GetItemInfo(itemID)
        if not name then
            name, quality = FDJ.ItemLabel(itemID)
        end
        local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
        self.name:SetText(name)
        if qc then self.name:SetTextColor(qc.r, qc.g, qc.b) else self.name:SetTextColor(RGB(C.text)) end
        local bits = {}
        local slotName = slot and slot ~= "" and _G[slot]
        if slotName then bits[#bits + 1] = slotName end
        if subKind and subKind ~= "" then bits[#bits + 1] = subKind elseif kind then bits[#bits + 1] = kind end
        local tag = FDJ.TagOf[itemID]
        -- only brand-new items are tagged: by now nearly every item has been changed in Forever
        if tag == "added" then bits[#bits + 1] = FDJ.Paint("good", L.TAG_ADDED) end
        if FDJ.QuestNeeds[itemID] then bits[#bits + 1] = FDJ.Paint("quest", L.QUEST_ITEM) end
        self.kind:SetText(table.concat(bits, FDJ.Paint("dim", "  ·  ")))
        self.odds:SetText(odds and (FDJ.DropPercent(odds) .. "%") or "")
        Runs.PaintMark(self.star, itemID)
    end
    return row
end

function BossList:MakeRow()
    local wide = self.wide
    local row = CreateFrame("Frame", nil, self.scroll.content)
    local head = Kit.Row(row, wide and 54 or 40)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    row.head = head
    if wide then
        head.bg = Kit.Fill(head, C.panel, 0.55, "BACKGROUND", 0)
        head.rule:Hide()
        head.strip = head:CreateTexture(nil, "ARTWORK")
        head.strip:SetPoint("TOPLEFT")
        head.strip:SetPoint("BOTTOMLEFT")
        head.strip:SetWidth(3)
        head.glow = head:CreateTexture(nil, "BACKGROUND", nil, 1)
        head.glow:SetColorTexture(1, 1, 1, 1)
        head.glow:SetPoint("TOPLEFT")
        head.glow:SetPoint("BOTTOMLEFT")
        head.glow:SetWidth(260)
        head.glow:Hide()
    end
    row.portrait = Kit.Portrait(head, wide and 36 or 28)
    row.portrait:SetPoint("LEFT", wide and 11 or 6, 0)
    row.portrait:EnableMouse(false)
    if wide then
        local function seg(parent)
            local t = parent:CreateTexture(nil, "BORDER", nil, 2)
            t:SetWidth(2)
            return t
        end
        row.pathUp = seg(head)
        row.pathUp:SetPoint("TOP", row.portrait, "TOP", 0, 12)
        row.pathUp:SetPoint("BOTTOM", row.portrait, "CENTER", 0, 0)
        row.pathDown = seg(head)
        row.pathDown:SetPoint("TOP", row.portrait, "CENTER", 0, 0)
        row.pathDown:SetPoint("BOTTOM", row.portrait, "BOTTOM", 0, -9)
        row.num = CreateFrame("Frame", nil, head)
        row.num:SetSize(16, 16)
        row.num:SetPoint("BOTTOMLEFT", row.portrait, "BOTTOMLEFT", -4, -3)
        row.num:SetFrameLevel(row.portrait:GetFrameLevel() + 3)
        row.num.dot = row.num:CreateTexture(nil, "ARTWORK")
        row.num.dot:SetAllPoints()
        row.num.dot:SetTexture(FDJ.Glyph("ui-dot"))
        row.num.text = Kit.Text(row.num, "tiny", C.white, "CENTER")
        row.num.text:SetPoint("CENTER", 0, 0)
    end
    if wide then
        -- a dead boss: its face dims under a tick
        local mark = CreateFrame("Frame", nil, head)
        mark:SetAllPoints(row.portrait)
        mark:SetFrameLevel(row.portrait:GetFrameLevel() + 2)
        mark.veil = mark:CreateTexture(nil, "ARTWORK")
        mark.veil:SetPoint("TOPLEFT", 2, -2)
        mark.veil:SetPoint("BOTTOMRIGHT", -2, 2)
        mark.veil:SetTexture(FDJ.Glyph("ui-dot"))
        mark.veil:SetVertexColor(0, 0, 0, 0.5)
        row.check = mark:CreateTexture(nil, "OVERLAY")
        row.check:SetSize(18, 18)
        row.check:SetPoint("CENTER")
        row.mark = mark
    else
        row.check = head:CreateTexture(nil, "OVERLAY")
        row.check:SetSize(14, 14)
        row.check:SetPoint("BOTTOMRIGHT", row.portrait, "BOTTOMRIGHT", 3, -2)
    end
    row.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    row.chev = Kit.Glyph(head, "fc:icon-chevron-down", 12, C.dim)
    row.chev:SetPoint("RIGHT", -10, 0)
    row.lootIcons = {}
    if wide then
        for i = 1, 8 do
            local b = Kit.ItemIcon(head, CARD_ICON)
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b.star = b:CreateTexture(nil, "OVERLAY", nil, 7)
            b.star:SetSize(12, 12)
            b.star:SetPoint("TOPRIGHT", 3, 3)
            b.star:SetTexture(FDJ.Glyph("mark-star"))
            b.star:SetVertexColor(RGB(C.amber))
            b:HookScript("OnEnter", function(self)
                if not self.itemID then return end
                GameTooltip:AddLine(FDJ.WishHint(self.itemID), 1, 0.72, 0.3)
                GameTooltip:Show()
            end)
            b:SetScript("OnClick", function(self, button)
                if not self.itemID then return end
                if button == "RightButton" then
                    if IsControlKeyDown() then FDJ.PreviewItem(self.itemID) return end
                    Runs.ToggleWish(self.itemID)
                    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
                    return
                end
                local _, link = C_Item.GetItemInfo(self.itemID)
                if link and IsModifiedClick() then HandleModifiedItemClick(link) end
            end)
            b:Hide()
            row.lootIcons[i] = b
        end
    end
    if wide then
        row.div = head:CreateTexture(nil, "ARTWORK")
        row.div:SetHeight(24)
        Addon.UIKit.PixelLine(row.div, true)
        row.div:SetColorTexture(C.border[1], C.border[2], C.border[3], 0.9)
        row.div:SetPoint("RIGHT", row.chev, "LEFT", -12, 0)
    end
    row.name = Kit.Text(head, wide and 12 or "small", C.white)
    row.meta = Kit.Text(head, wide and 11 or "tiny", C.muted)
    if wide then
        -- the text starts where the quest cards' does
        row.name:SetPoint("TOPLEFT", head, "TOPLEFT", 56, -11)
        row.meta:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -5)
    else
        row.name:SetPoint("TOPLEFT", row.portrait, "TOPRIGHT", 9, -1)
        row.meta:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    end
    row.name:SetPoint("RIGHT", row.chev, "LEFT", -10, 0)
    row.meta:SetPoint("RIGHT", row.chev, "LEFT", -10, 0)
    head:SetScript("OnClick", function(_, button)
        local boss = row.boss
        if button == "RightButton" then
            for _, spell in ipairs(boss.spells or {}) do warmSpell(spell) end
            Kit.Menu(head, {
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
            return
        end
        self.open[boss] = not self.open[boss] or nil
        self:Refresh()
        if self.onToggle then self.onToggle() end
    end)
    local body = CreateFrame("Frame", nil, row)
    body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
    body.bg = Kit.Fill(body, C.field, 0.55)
    if wide then
        row.pathBody = body:CreateTexture(nil, "BORDER", nil, 2)
        row.pathBody:SetWidth(2)
        row.pathBody:SetPoint("TOP", row.portrait, "BOTTOM", 0, 0)
        row.pathBody:SetPoint("BOTTOM", body, "BOTTOM", 0, -3)
        row.pathBody:SetColorTexture(RGB(C.borderDim))
    end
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

local function bossMatches(boss, filter)
    return filter == "" or boss.n:lower():find(filter, 1, true) ~= nil
end

function BossList:Body(row, boss)
    local byName = bossMatches(boss, self.filter)
    local body = row.body
    local wide = self.wide
    local inset = wide and 56 or 14
    local width = math.max(1, self.scroll.content:GetWidth() - inset - 14)
    local y = 12
    for _, s in ipairs(row.spellRows) do s:Hide() end
    for _, l in ipairs(row.loot) do l:Hide() end
    if row.unlock then row.unlock:Hide() end
    if byName and (boss.tip or boss.secret) then
        if not row.unlock then
            row.unlock = Kit.Text(body, "small", C.text)
            row.unlock:SetJustifyH("LEFT")
            row.unlock:SetWordWrap(true)
            row.unlock:SetSpacing(2)
        end
        row.unlock:ClearAllPoints()
        row.unlock:SetPoint("TOPLEFT", inset, -y)
        row.unlock:SetWidth(width)
        local tip = boss.tip
        if boss.secret then
            local unlock = "Resurrect Sonya Darkhallow after defeating her to open the way to Umbrinoth."
            tip = tip and (unlock .. "\n" .. tip) or unlock
        end
        row.unlock:SetText(tip)
        row.unlock:Show()
        y = y + math.ceil(row.unlock:GetStringHeight()) + 10
    end
    if boss.spells and #boss.spells > 0 and byName then
        row.abilityTitle:ClearAllPoints()
        row.abilityTitle:SetPoint("TOPLEFT", inset, -y)
        row.abilityTitle:Show()
        y = y + 18
        local textWidth = math.max(1, width - (wide and 36 or 30))
        for i, spell in ipairs(boss.spells) do
            self.visibleSpells[spell] = true
            warmSpell(spell)
            local s = row.spellRows[i]
            if not s then
                s = spellRow(body, wide)
                row.spellRows[i] = s
            end
            s.icon:SetSpell(spell)
            s.name:SetWidth(textWidth)
            s.name:SetText(C_Spell.GetSpellName(spell) or ("#" .. spell))
            local nameHeight = math.ceil(s.name:GetStringHeight())
            local h = math.max(24, nameHeight + 8)
            if wide then
                local desc = C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spell) or ""
                if type(desc) ~= "string" then desc = "" end
                s.desc:SetWidth(textWidth)
                s.desc:SetText(desc)
                local descHeight = desc ~= "" and math.ceil(s.desc:GetStringHeight()) or 0
                h = math.max(32, nameHeight + 7 + descHeight) + 8
            end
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
    local items = {}
    for i, itemID in ipairs(boss.loot) do
        if byName or itemMatches(itemID, self.filter) then items[#items + 1] = { itemID, boss.odds and boss.odds[i] } end
    end
    if wide then
        local cols = width > 560 and 2 or 1
        local colW = (width - (cols - 1) * 16) / cols
        for i, entry in ipairs(items) do
            local r = row.loot[i]
            if not r then
                r = lootRow(body)
                row.loot[i] = r
            end
            local col, line = (i - 1) % cols, math.floor((i - 1) / cols)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", inset + col * (colW + 16), -(y + line * 38))
            r:SetWidth(colW)
            r:SetItem(entry[1], entry[2])
            r:Show()
        end
        y = y + math.ceil(#items / cols) * 38 + 10
    else
        local perRow = math.max(1, math.floor((width + GAP) / (ICON + GAP)))
        for i, entry in ipairs(items) do
            local b = row.loot[i]
            if not b then
                b = lootIcon(body)
                row.loot[i] = b
            end
            local col, line = (i - 1) % perRow, math.floor((i - 1) / perRow)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", inset + col * (ICON + GAP), -(y + line * (ICON + GAP)))
            b:SetItem(entry[1])
            Runs.PaintMark(b.star, entry[1])
            local chance = entry[2]
            b.odds:SetText(chance and (chance > 0 and chance < 1 and "<1%" or math.floor(chance + 0.5) .. "%") or "")
            b.oddsBack:SetShown(entry[2] and true or false)
            b:Show()
        end
        y = y + math.ceil(#items / perRow) * (ICON + GAP) + 10
    end
    body:SetHeight(y)
    return y
end

function BossList:Refresh()
    wipe(self.visibleSpells)
    self.rows:Reset()
    wipe(self.pendingLoot)
    local d = self.dungeon
    if not d then return end
    self.offsets = {}
    self.heads:Reset()
    local y = 0
    local nextBoss = nil
    local lastFloor
    local floorHeads = false
    local shownBefore, lastShown
    -- trash drops sit above the bosses, apart from the boss path
    local bosses = d.lootRows or d.bosses
    local trashShown, bossHead = false, false
    for _, b in ipairs(d.bosses) do
        local ok = bossMatches(b, self.filter)
        if not ok then for _, itemID in ipairs(b.loot) do if itemMatches(itemID, self.filter) then ok = true break end end end
        if ok then lastShown = b end
    end
    for _, boss in ipairs(bosses) do
        local matches = bossMatches(boss, self.filter)
        if not matches then
            for _, itemID in ipairs(boss.loot) do
                if itemMatches(itemID, self.filter) then matches = true break end
            end
        end
        if matches and trashShown and not boss.trash and not bossHead then
            -- a heading between the trash drops and the bosses
            bossHead = true
            local h = self.heads:Get()
            h:SetPoint("TOPLEFT", 0, -(y + 2))
            h:SetPoint("RIGHT", self.scroll.content, "RIGHT")
            h.text:SetText(L.BOSSES)
            y = y + 32
        end
        if matches and boss.trash then trashShown = true end
        if matches and floorHeads and boss.f ~= lastFloor then
            lastFloor = boss.f
            local h = self.heads:Get()
            h:SetPoint("TOPLEFT", 0, -y)
            h:SetPoint("RIGHT", self.scroll.content, "RIGHT")
            h.text:SetText(FDJ.FloorLabel(d, boss.f))
            y = y + 30
        end
        if matches then
            local row = self.rows:Get()
            row.boss = boss
            self.offsets[boss] = y
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("RIGHT", self.scroll.content, "RIGHT")
            row.portrait:SetCreature(boss.face, boss.icon)
            local dead = Runs.Killed(boss)
            row.portrait.face:SetDesaturated(dead)
            row.check:SetShown(dead)
            local isNext = boss == nextBoss
            local diff = not boss.trash and Kit.Difficulty(boss.lv)
            local head = row.head
            if head.strip then
                -- the left edge is the boss's level against yours; the ring and the wash are its state
                local tone = dead and C.good or (boss.trash and C.border) or (boss.rare and TAG_RARE) or C.accent
                local wash = dead and 0.05 or (boss.trash and 0) or (isNext and 0.13) or 0.07
                head.strip:SetColorTexture(RGB(dead and C.good or diff or C.border, dead and 0.7 or 0.95))
                local washed = false
                if wash > 0 and head.glow.SetGradient and CreateColor then
                    washed = pcall(head.glow.SetGradient, head.glow, "HORIZONTAL", CreateColor(tone[1], tone[2], tone[3], wash), CreateColor(tone[1], tone[2], tone[3], 0))
                end
                head.glow:SetAlpha(1)
                head.glow:SetShown(washed and true or false)
                row.portrait.ring:SetVertexColor(tone[1], tone[2], tone[3], dead and 0.7 or (boss.trash and 1 or 0.9))
                row.mark:SetShown(dead)
            else
                row.portrait.ring:SetVertexColor(RGB(boss.trash and C.borderDim or (boss.rare and C.info or C.border)))
            end
            row.head:SetAlpha(dead and 0.6 or 1)
            if row.num then
                local lv = boss.lv and not boss.trash and (FDJ.Paint(dead and C.dim or diff or C.text, boss.lv) .. "  ") or ""
                row.name:SetText(lv .. FDJ.Paint(dead and "muted" or "white", boss.n))
                row.num:SetShown(not boss.trash)
                row.num.text:SetText(boss.trash and "" or boss.index)
                local nc = dead and C.good or (isNext and C.accent or C.edge or C.border)
                row.num.dot:SetVertexColor(RGB(nc))
                row.num.text:SetTextColor(RGB((dead or isNext) and C.shadow or C.white))
                -- the path: from the boss before to this one, and on to the next
                local prevDead = shownBefore and Runs.Killed(shownBefore)
                local pc = (prevDead and dead) and C.good or C.borderDim
                row.pathUp:SetColorTexture(RGB(pc, (prevDead and dead) and 0.7 or 1))
                row.pathUp:SetShown(shownBefore ~= nil and not boss.trash)
                row.pathDown:SetColorTexture(RGB(dead and C.good or C.borderDim, dead and 0.7 or 1))
                row.pathDown:SetShown(boss ~= lastShown and not boss.trash)
                if not boss.trash then shownBefore = boss end
            else
                row.name:SetText(boss.trash and boss.n or (FDJ.Paint("dim", boss.index .. ".") .. "  " .. boss.n))
            end
            row.name:SetTone(dead and C.muted or C.white)
            local bits = {}
            if self.wide then
                -- tags lead the meta line as plain tinted words, as on the quest cards
                if dead then bits[#bits + 1] = FDJ.Paint("good", L.KILLED_THIS_RUN) end
                if boss.rare then bits[#bits + 1] = FDJ.Paint(dead and "dim" or TAG_RARE, L.RARE)
                elseif not boss.trash then bits[#bits + 1] = L.TAG_BOSS end
            elseif boss.lv then
                local c = GetQuestDifficultyColor and GetQuestDifficultyColor(boss.lv)
                local lvText = L.LEVEL .. " " .. boss.lv
                if c and not dead then
                    lvText = ("|T%sui-dot:8:8:0:0:64:64:0:64:0:64:%d:%d:%d|t  %s"):format(FDJ.media, math.floor(c.r * 255), math.floor(c.g * 255), math.floor(c.b * 255), lvText)
                end
                bits[#bits + 1] = lvText
            end
            if boss.rare and not self.wide then bits[#bits + 1] = FDJ.Paint("info", L.RARE) end
            if boss.sourceLabel then bits[#bits + 1] = boss.sourceLabel
            elseif boss.reward then bits[#bits + 1] = "Quest rewards"
            elseif boss.secret then bits[#bits + 1] = "Secret encounter"
            elseif boss.unverified then bits[#bits + 1] = "Possible raid items"
            elseif boss.uncertain then bits[#bits + 1] = "Reported loot"
            elseif boss.trash then bits[#bits + 1] = d.raid and "From any enemy in the raid" or "From any enemy in the dungeon" end
            if #boss.loot > 0 then
                local items = #boss.loot == 1 and "1 item" or L.ITEMS_N:format(#boss.loot)
                bits[#bits + 1] = self.wide and FDJ.Paint(dead and "muted" or "text", items) or items
            end
            local wished = 0
            for _, item in ipairs(boss.loot) do if Runs.IsWished(item) then wished = wished + 1 end end
            if wished > 0 then bits[#bits + 1] = FDJ.Paint("amber", L.WISHED_N:format(wished)) end
            row.meta:SetText(table.concat(bits, self.wide and CARD_DOT or FDJ.Paint("dim", DOT)))
            -- the loot reads left to right in drop order, closed off from the chevron by a hairline
            local shownLoot = math.min(#boss.loot, #row.lootIcons)
            local edge = shownLoot > 0 and row.div or row.chev
            for i, b in ipairs(row.lootIcons) do
                local itemID = i <= shownLoot and boss.loot[shownLoot - i + 1]
                if itemID then
                    b:SetItem(itemID)
                    Runs.PaintMark(b.star, itemID)
                    b:ClearAllPoints()
                    b:SetPoint("RIGHT", edge, "LEFT", i == 1 and -12 or -4, 0)
                    b:Show()
                    edge = b
                else
                    b:Hide()
                end
            end
            if row.div then row.div:SetShown(shownLoot > 0) end
            if self.wide then
                row.name:SetPoint("RIGHT", edge, "LEFT", -10, 0)
                row.meta:SetPoint("RIGHT", edge, "LEFT", -10, 0)
            end
            local open = self.open[boss] or self.filter ~= ""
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
            -- the path runs on through an open boss's details to the next row
            if row.pathBody then row.pathBody:SetShown(open and boss ~= lastShown and not boss.trash) end
            y = y + height + (self.wide and 3 or 0)
        end
    end
    -- the same quiet close as the quest list
    if self.wide and FDJ.QuestList and FDJ.QuestList.Footer then y = FDJ.QuestList.Footer(self, y) end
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
